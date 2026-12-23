import 'dart:io' show Platform;

import 'package:utd_media_client/utd_media_client.dart';

/// How much video work this device can be asked to do. Conservative: the cost of a guess that is too low is a slightly softer picture, the cost of one that is too high is a phone that
/// overheats and drops frames. Four cores or fewer is [weak], eight or more is [strong], everything else (and everything unrecognised) is [mid]. Desktop is [strong].
enum UTDStreamDeviceClass {
  weak,
  mid,
  strong;

  /// Set by the app when it knows the device better than a core count does. `null` (the default) means [detect] decides.
  static UTDStreamDeviceClass? override;

  /// The class of this device; read at every call, so an [override] set later is honoured on the next connect.
  static UTDStreamDeviceClass detect() {
    final forced = override;
    if (forced != null) return forced;
    if (!Platform.isAndroid && !Platform.isIOS) return UTDStreamDeviceClass.strong;
    final cores = Platform.numberOfProcessors;
    if (cores <= 4) return UTDStreamDeviceClass.weak;
    if (cores >= 8) return UTDStreamDeviceClass.strong;
    return UTDStreamDeviceClass.mid;
  }
}

/// The video tier of a live stream (16:9). The numbers are those of the live kit 4.0.3.
enum UTDStreamVideoQuality {
  /// The tier follows the device: [low] on a [UTDStreamDeviceClass.weak] device, [sd] on the others.
  auto,

  /// 360p (640x360), 500 kbps, 20 fps.
  low,

  /// 540p (960x540), 900 kbps, 20 fps.
  sd,

  /// 720p (1280x720), 1.4 Mbps, 24 fps. Opt-in.
  hd,

  /// 1080p (1920x1080), 2.5 Mbps, 24 fps. Opt-in and heavy.
  fullHd,
}

/// Builds a video processor (beauty, filters) for a camera track the SDK creates itself; `entitled` says whether the app has activated video effects (a processor built without it must pass the picture through).
typedef UTDVideoProcessorFactory = TrackProcessor<VideoProcessorOptions>? Function(bool entitled);

/// The video options of a live stream: the tier, the codec, and the hooks for the camera. Opt-in: a [UTDRoom] without it keeps the options it always had.
///
/// `UTDRoom(videoOptions: UTDVideoOptions(quality: UTDStreamVideoQuality.sd))`. [roomOptions] gives the media client options this describes: adaptive stream and dynacast on, the front camera at
/// the tier (the capture rate capped to the tier's too), the publish encoding following the tier, simulcast layers under it, H.264 (hardware) with VP8 as the backup codec.
class UTDVideoOptions {
  UTDVideoOptions({
    this.quality = UTDStreamVideoQuality.auto,
    this.codec = 'h264',
    this.backupCodec = 'vp8',
    this.adaptiveStream = true,
    this.dynacast = true,
    this.cameraPosition = CameraPosition.front,
    this.processorFactory,
    this.videoEffectsEntitled = false,
    this.pauseVideoInBackground = true,
    this.inPictureInPicture,
  });

  final UTDStreamVideoQuality quality;
  final String codec;
  final String backupCodec;
  final bool adaptiveStream;
  final bool dynacast;
  final CameraPosition cameraPosition;

  /// See [UTDVideoProcessorFactory]. Called once for each [roomOptions] (one camera creation setting).
  final UTDVideoProcessorFactory? processorFactory;

  /// Passed to [processorFactory].
  final bool videoEffectsEntitled;

  /// While the app is in the background the remote video is switched off (audio is never touched), and switched on again when it comes back: the picture nobody sees is not downloaded or decoded.
  /// Set it false to keep the video running in the background.
  final bool pauseVideoInBackground;

  /// Tells whether the app is in picture-in-picture: that window keeps showing the video, so it is not paused (entering picture-in-picture passes through `paused`).
  final bool Function()? inPictureInPicture;

  /// [quality] with [UTDStreamVideoQuality.auto] resolved against the device.
  UTDStreamVideoQuality get resolved {
    if (quality != UTDStreamVideoQuality.auto) return quality;
    return switch (UTDStreamDeviceClass.detect()) {
      UTDStreamDeviceClass.weak => UTDStreamVideoQuality.low,
      UTDStreamDeviceClass.mid || UTDStreamDeviceClass.strong => UTDStreamVideoQuality.sd,
    };
  }

  /// The capture and encoding preset of the tier.
  VideoParameters get parameters => switch (resolved) {
        UTDStreamVideoQuality.auto => throw StateError('unreachable: resolved'),
        UTDStreamVideoQuality.low => const VideoParameters(
            description: 'utd_h360_169',
            dimensions: VideoDimensions(640, 360),
            encoding: VideoEncoding(maxFramerate: 20, maxBitrate: 500 * 1000),
          ),
        UTDStreamVideoQuality.sd => const VideoParameters(
            description: 'utd_h540_169',
            dimensions: VideoDimensions(960, 540),
            encoding: VideoEncoding(maxFramerate: 20, maxBitrate: 900 * 1000),
          ),
        UTDStreamVideoQuality.hd => const VideoParameters(
            description: 'utd_h720_169',
            dimensions: VideoDimensions(1280, 720),
            encoding: VideoEncoding(maxFramerate: 24, maxBitrate: 1400 * 1000),
          ),
        UTDStreamVideoQuality.fullHd => const VideoParameters(
            description: 'utd_h1080_169',
            dimensions: VideoDimensions(1920, 1080),
            encoding: VideoEncoding(maxFramerate: 24, maxBitrate: 2500 * 1000),
          ),
      };

  /// The layers published under the tier's own encoding, so that the server can give a small tile a small picture. [UTDStreamVideoQuality.low] is 360p already, so it has the 180p layer only.
  List<VideoParameters> get simulcastLayers {
    const l180 = VideoParameters(
      description: 'utd_h180_169',
      dimensions: VideoDimensions(320, 180),
      encoding: VideoEncoding(maxFramerate: 15, maxBitrate: 120 * 1000),
    );
    const l360 = VideoParameters(
      description: 'utd_h360_169',
      dimensions: VideoDimensions(640, 360),
      encoding: VideoEncoding(maxFramerate: 20, maxBitrate: 400 * 1000),
    );
    return resolved == UTDStreamVideoQuality.low ? const [l180] : const [l180, l360];
  }

  /// The tier one step down, for shedding load when the connection degrades; [UTDStreamVideoQuality.low] is the floor.
  UTDStreamVideoQuality get lower => switch (resolved) {
        UTDStreamVideoQuality.fullHd => UTDStreamVideoQuality.hd,
        UTDStreamVideoQuality.hd => UTDStreamVideoQuality.sd,
        _ => UTDStreamVideoQuality.low,
      };

  /// The media client options these video options describe.
  RoomOptions roomOptions() {
    final p = parameters;
    return RoomOptions(
      adaptiveStream: adaptiveStream,
      dynacast: dynacast,
      defaultCameraCaptureOptions: CameraCaptureOptions(
        cameraPosition: cameraPosition,
        params: p,
        // the CAPTURE rate is capped too: a camera that makes 30 fps for an encoder that keeps 20 is work paid for twice
        maxFrameRate: p.encoding!.maxFramerate.toDouble(),
        processor: processorFactory?.call(videoEffectsEntitled),
        // with effects the camera must not fall to ~16 fps in a dim room (Android; no effect elsewhere)
        frameRateMode: processorFactory == null ? CameraFrameRateMode.auto : CameraFrameRateMode.balanced,
      ),
      defaultVideoPublishOptions: VideoPublishOptions(
        videoEncoding: p.encoding,
        videoSimulcastLayers: simulcastLayers,
        videoCodec: codec,
        backupVideoCodec: BackupVideoCodec(enabled: true, codec: backupCodec),
      ),
    );
  }
}
