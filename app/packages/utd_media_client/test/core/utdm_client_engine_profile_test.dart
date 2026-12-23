import 'package:flutter_test/flutter_test.dart';
import 'package:utd_media_client/src/utdm_client.dart';

/// The native engine is built once per process and only the FIRST
/// initialize decides its audio profile. flutter_webrtc initializes it
/// implicitly (no options → call profile) on the first native call of any
/// kind, so a media-profile request that arrives after that is silently
/// unappliable — the room then sounds like a phone call with no later fix
/// possible. This pins the detection so that failure is loud, not silent.
void main() {
  bool mismatch({required bool init, bool? applied, required bool wantsMedia}) =>
      UtdmClient.profileCannotBeApplied(
        engineInitialized: init,
        engineProfileIsMedia: applied,
        wantsMedia: wantsMedia,
      );

  test('a fresh engine accepts any profile', () {
    expect(mismatch(init: false, wantsMedia: true), isFalse);
    expect(mismatch(init: false, wantsMedia: false), isFalse);
  });

  test('an engine initialized implicitly (no options) is a CALL engine — '
      'a later media request cannot be applied', () {
    expect(mismatch(init: true, applied: null, wantsMedia: true), isTrue);
  });

  test('an implicitly initialized engine asked for the call profile is fine',
      () {
    expect(mismatch(init: true, applied: null, wantsMedia: false), isFalse);
  });

  test('re-initializing with the SAME profile is a harmless no-op', () {
    expect(mismatch(init: true, applied: true, wantsMedia: true), isFalse);
    expect(mismatch(init: true, applied: false, wantsMedia: false), isFalse);
  });

  test('a call-profile engine cannot be turned into a media one, and vice versa',
      () {
    expect(mismatch(init: true, applied: false, wantsMedia: true), isTrue);
    expect(mismatch(init: true, applied: true, wantsMedia: false), isTrue);
  });
}
