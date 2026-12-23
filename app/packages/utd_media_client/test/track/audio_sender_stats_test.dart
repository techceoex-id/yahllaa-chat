import 'package:flutter_test/flutter_test.dart';
import 'package:utd_media_client/src/stats/stats.dart';
import 'package:utd_media_client/src/track/local/audio.dart';

/// `packetsLost`, `jitter` and `roundTripTime` are NOT fields of `outbound-rtp`
/// — they are what the REMOTE end reports about what it received, and live in
/// the linked `remote-inbound-rtp` entry. Reading them off `outbound-rtp`
/// returned null every time, and the caller turned that null into a zero: every
/// speaker looked like a perfect uplink no matter how bad their connection was.
/// Measured on production before the fix: 802,417 quality reports, round-trip
/// time null in ALL of them, and loss reported as 0.0000 throughout.
void main() {
  const outboundId = 'OT01A';
  const remoteId = 'RIN01A';

  Map<String, dynamic> outbound({String? linkedRemoteId}) => {
        'packetsSent': 1000,
        'bytesSent': 64000,
        if (linkedRemoteId != null) 'remoteId': linkedRemoteId,
        // Deliberately present-and-wrong here: some stacks echo these on the
        // outbound entry with stale or zero values, and reading them from here
        // is precisely the bug.
      };

  Map<String, dynamic> remoteInbound() => {
        'packetsLost': 37,
        'jitter': 0.021,
        'roundTripTime': 0.184,
      };

  test('uplink loss, jitter and RTT come from the remote-inbound report', () {
    final stats = AudioSenderStats(outboundId, 0);

    applyRemoteInboundAudioStats(
      stats,
      outbound: outbound(linkedRemoteId: remoteId),
      lookupById: (id) => id == remoteId ? remoteInbound() : null,
    );

    expect(stats.packetsLost, 37);
    expect(stats.jitter, 0.021);
    expect(stats.roundTripTime, 0.184,
        reason: 'RTT was null in every production report before this');
  });

  test('with no linked remote report the values stay NULL, not zero', () {
    final stats = AudioSenderStats(outboundId, 0);

    // The first seconds of a publish, before the remote end has reported back.
    applyRemoteInboundAudioStats(
      stats,
      outbound: outbound(),
      lookupById: (_) => null,
    );

    // Null means "not known yet". A zero here would be a claim of a perfect
    // uplink on no evidence — the exact failure this fix removes.
    expect(stats.packetsLost, isNull);
    expect(stats.jitter, isNull);
    expect(stats.roundTripTime, isNull);
  });

  test('a dangling remoteId does not fabricate values', () {
    final stats = AudioSenderStats(outboundId, 0);

    applyRemoteInboundAudioStats(
      stats,
      outbound: outbound(linkedRemoteId: 'MISSING'),
      lookupById: (id) => id == remoteId ? remoteInbound() : null,
    );

    expect(stats.packetsLost, isNull);
    expect(stats.roundTripTime, isNull);
  });
}
