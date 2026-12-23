import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart' as rtc;
import 'package:logging/logging.dart';
import 'package:utd_media_client/src/core/engine.dart';
import 'package:utd_media_client/src/core/transport.dart';
import 'package:utd_media_client/src/logger.dart';
import 'package:utd_media_client/src/options.dart';
import 'package:utd_media_client/src/utdm_client.dart';

import '../mock/peerconnection_mock.dart';

/// While the publisher waits for the answer to its offer (`have-local-offer`), every later negotiation only waits behind it. An
/// answer that never comes (it was sent on a signal socket that was dying during a resume) used to hang every publish until the
/// user left. The offer now has a deadline, and one that is missed is reported once, so the engine can reconnect.
void main() {
  const timeout = Duration(milliseconds: 80);
  late MockPeerConnection pc;
  late Transport transport;
  late List<rtc.RTCSessionDescription> offers;
  late int timeouts;

  setUp(() async {
    Transport.negotiationTimeouts = 0;
    pc = MockPeerConnection();
    transport = await Transport.create(
      (config, [constraints = const <String, dynamic>{}]) async => pc,
      connectOptions: const ConnectOptions(),
      negotiationTimeout: timeout,
    );
    offers = [];
    timeouts = 0;
    transport.onOffer = offers.add;
    transport.onNegotiationTimeout = () => timeouts++;
  });
  tearDown(() async {
    await transport.dispose();
  });

  test('an offer that is never answered is reported once, and counted', () async {
    await transport.createAndSendOffer();
    expect(offers, hasLength(1));
    expect(await pc.getSignalingState(), rtc.RTCSignalingState.RTCSignalingStateHaveLocalOffer);

    await Future<void>.delayed(timeout + const Duration(milliseconds: 60));
    expect(timeouts, 1);
    expect(Transport.negotiationTimeouts, 1);
    expect(UtdmClient.negotiationTimeouts, 1);

    await Future<void>.delayed(timeout * 3);
    expect(timeouts, 1, reason: 'one report per unanswered offer: the watchdog does not re-arm itself');
  });

  test('a later negotiation behind the unanswered offer sends nothing and starts no second timer', () async {
    await transport.createAndSendOffer();
    await transport.createAndSendOffer();
    await transport.createAndSendOffer();
    expect(offers, hasLength(1), reason: 'behind an unanswered offer a negotiation only waits (renegotiate)');
    expect(transport.renegotiate, isTrue);

    await Future<void>.delayed(timeout + const Duration(milliseconds: 60));
    await Future<void>.delayed(timeout * 2);
    expect(timeouts, 1, reason: 'exactly one report, whatever piled up behind the offer');
  });

  test('an answer in time cancels it', () async {
    await transport.createAndSendOffer();
    await transport.setRemoteDescription(rtc.RTCSessionDescription('v=0', 'answer'));
    await Future<void>.delayed(timeout * 3);
    expect(timeouts, 0);
    expect(Transport.negotiationTimeouts, 0);
  });

  test('disposing the transport before the deadline reports nothing', () async {
    await transport.createAndSendOffer();
    await transport.dispose();
    await Future<void>.delayed(timeout * 3);
    expect(timeouts, 0);
  });

  test('the default deadline is six seconds', () {
    expect(Transport.defaultNegotiationTimeout, const Duration(seconds: 6));
  });

  group('what the engine does with the report', () {
    test('a full reconnect, once, when nothing else is going on', () {
      expect(Engine.shouldReconnectForNegotiationTimeout(isReconnecting: false, isClosed: false), isTrue);
    });

    test('never when a reconnect is already running (its own schedule owns the recovery), nor when closed', () {
      expect(Engine.shouldReconnectForNegotiationTimeout(isReconnecting: true, isClosed: false), isFalse);
      expect(Engine.shouldReconnectForNegotiationTimeout(isReconnecting: false, isClosed: true), isFalse);
    });
  });

  test('setLoggingLevel does not throw when hierarchical logging is off', () {
    hierarchicalLoggingEnabled = false;
    setLoggingLevel(LoggerLevel.kALL);
    expect(logger.level, Level.ALL);
    setLoggingLevel(LoggerLevel.kWARNING);
    expect(logger.level, Level.WARNING);
  });
}
