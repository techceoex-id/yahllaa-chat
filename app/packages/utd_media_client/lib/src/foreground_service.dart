import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// What the foreground-service notification says and looks like. Every field is the app's to choose.
@immutable
class UtdmForegroundServiceConfig {
  const UtdmForegroundServiceConfig({
    this.title = 'Voice room',
    this.text = 'Your microphone is on',
    this.iconName,
    this.channelId,
    this.channelName,
    this.notificationId,
    this.microphone = true,
    this.wakeLockTimeout,
  });

  /// First line of the notification.
  final String title;

  /// Second line of the notification.
  final String text;

  /// The name of a drawable or mipmap resource of YOUR app (`ic_stat_room`), used as the small icon; null: the launcher icon.
  final String? iconName;

  /// The notification channel id and its user-visible name (the channel is low importance: no sound, no pop-up).
  final String? channelId;
  final String? channelName;

  /// The notification id, when it must not collide with one of yours.
  final int? notificationId;

  /// True (default): the service is of type `microphone|mediaPlayback`. False: `mediaPlayback` only, for a listener who is not on
  /// the microphone (Android 14 then needs no `RECORD_AUDIO`). Calling [UtdmForegroundService.start] again on a running service
  /// switches the type inside it, which is how a listener who takes the microphone is handled when the app is in the foreground.
  final bool microphone;

  /// How long the service may hold its wake lock (a safety net: it is released with the service). Null: 11 hours. [Duration.zero]: no
  /// timeout. Calling [UtdmForegroundService.start] again restarts it.
  final Duration? wakeLockTimeout;

  Map<String, Object?> toMap() => <String, Object?>{
        'title': title,
        'text': text,
        if (iconName != null) 'iconName': iconName,
        if (channelId != null) 'channelId': channelId,
        if (channelName != null) 'channelName': channelName,
        if (notificationId != null) 'notificationId': notificationId,
        if (!microphone) 'microphone': false,
        if (wakeLockTimeout != null) 'wakeLockMs': wakeLockTimeout!.inMilliseconds,
      };
}

/// An Android foreground service that keeps the app's microphone alive while the user speaks.
///
/// Since Android 9 the system silences the microphone of an app in the background that has no foreground service, and since
/// Android 14 the service has to be of the `microphone` type and the app must hold `FOREGROUND_SERVICE_MICROPHONE` (the plugin's
/// manifest declares both). Without it a user who goes to another app for a few seconds comes back to a dead microphone and
/// muted playback. On every other platform these calls do nothing and answer false.
///
/// Start it from the foreground (the user just took the microphone): Android 14 refuses to start a `microphone` service from the
/// background, and it also needs `RECORD_AUDIO` granted.
class UtdmForegroundService {
  UtdmForegroundService._();

  /// Test seam.
  @visibleForTesting
  static MethodChannel channel = const MethodChannel('utd_media_client/foreground_service');

  /// Test seam: pretend to be on Android.
  @visibleForTesting
  static bool? debugIsAndroid;

  static bool get _android => debugIsAndroid ?? (!kIsWeb && Platform.isAndroid);

  static final StreamController<bool> _refused = StreamController<bool>.broadcast();
  static bool _handlerSet = false;

  /// Fires when Android refused the microphone type of the service (no `RECORD_AUDIO`, or a switch from the background). The value is
  /// true when the service is still running as a `mediaPlayback` service (a listener keeps hearing the room), false when it stopped.
  /// The app takes the user off the microphone.
  static Stream<bool> get microphoneRefused {
    _ensureHandler();
    return _refused.stream;
  }

  static void _ensureHandler() {
    if (_handlerSet) return;
    try {
      channel.setMethodCallHandler(handleNativeCall);
      _handlerSet = true;
    } catch (_) {
      // no Flutter binding yet (a plain Dart test): the next call tries again
    }
  }

  /// The native side's calls into Dart (public for tests).
  @visibleForTesting
  static Future<dynamic> handleNativeCall(MethodCall call) async {
    if (call.method == 'microphoneRefused') {
      final args = call.arguments;
      _refused.add(args is Map ? args['running'] == true : false);
    }
    return null;
  }

  /// Starts the service with [config]; calling it again updates the notification. True when it started.
  static Future<bool> start([UtdmForegroundServiceConfig config = const UtdmForegroundServiceConfig()]) async {
    if (!_android) return false;
    _ensureHandler();
    try {
      return await channel.invokeMethod<bool>('start', config.toMap()) ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// Arms the request the service sends when the app's task is removed (Android: a swipe away from the recent apps): one `POST` to
  /// [url] (https only) with `Authorization: Bearer [bearer]` and no body.
  ///
  /// When the task is removed the system destroys the Flutter engine and, about 150 ms later, kills the process, so nothing written
  /// in Dart can run in time. The service is the one part that is still alive: when a request is armed it stays up for at most 3
  /// seconds after the removal, sends it, and stops. Arm it once the user is in the room and again every time the bearer is renewed
  /// (a replaced request is the newest one); disarm it when the user leaves on purpose. Android only; on iOS and everywhere else it
  /// does nothing and answers false (the system gives an iOS app no such moment: the server's own timeout of about 20 seconds
  /// applies). True means the service REGISTERED the request (it says nothing about whether the request will reach the engine; that is only known
  /// after the removal). There is a single slot: arming again replaces the request. The bearer is kept in the memory of the service only.
  static Future<bool> armLeave({required String url, required String bearer}) async {
    if (!_android || bearer.isEmpty) return false;
    final uri = Uri.tryParse(url);
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) return false;
    try {
      return await channel.invokeMethod<bool>('armLeave', <String, Object?>{'url': url, 'bearer': bearer}) ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// Disarms it (the user left the room normally). Safe to call when nothing is armed.
  static Future<void> disarmLeave() async {
    if (!_android) return;
    try {
      await channel.invokeMethod<void>('disarmLeave');
    } on PlatformException {
      // already gone
    } on MissingPluginException {
      // no plugin: nothing armed
    }
  }

  /// Stops the service and removes the notification. Safe to call when it is not running.
  static Future<void> stop() async {
    if (!_android) return;
    try {
      await channel.invokeMethod<void>('stop');
    } on PlatformException {
      // already gone
    } on MissingPluginException {
      // no plugin: nothing to stop
    }
  }

  /// Whether the service reports running.
  static Future<bool> get isRunning async {
    if (!_android) return false;
    try {
      return await channel.invokeMethod<bool>('isRunning') ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }
}
