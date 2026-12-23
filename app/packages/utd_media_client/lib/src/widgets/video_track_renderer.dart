// Copyright 2026 UTD Software Solutions.
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//     http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.

import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import 'package:flutter_webrtc/flutter_webrtc.dart' as rtc;

import '../events.dart';
import '../extensions.dart';
import '../internal/events.dart';
import '../logger.dart';
import '../managers/event.dart';
import '../support/platform.dart';
import '../track/local/local.dart';
import '../track/local/video.dart';
import '../track/options.dart';
import '../types/other.dart';

enum VideoViewMirrorMode {
  auto,
  off,
  mirror,
}

enum VideoRenderMode {
  auto,
  texture,
  platformView,
}

enum VideoViewFit {
  contain,
  cover,
}

extension VideoViewFitExt on VideoViewFit {
  rtc.RTCVideoViewObjectFit toRTCType() {
    if (this == VideoViewFit.cover) {
      return rtc.RTCVideoViewObjectFit.RTCVideoViewObjectFitCover;
    }
    return rtc.RTCVideoViewObjectFit.RTCVideoViewObjectFitContain;
  }
}

/// Widget that renders a [VideoTrack].
class VideoTrackRenderer extends StatefulWidget {
  final VideoTrack track;
  final VideoViewFit fit;
  final VideoViewMirrorMode mirrorMode;
  final VideoRenderMode renderMode;
  final rtc.RTCVideoRenderer? cachedRenderer;
  final bool autoDisposeRenderer;

  /// wrap the video view in a Center widget (if [fit] is [VideoViewFit.contain])
  final bool autoCenter;

  const VideoTrackRenderer(
    this.track, {
    this.fit = VideoViewFit.contain,
    this.mirrorMode = VideoViewMirrorMode.auto,
    this.renderMode = VideoRenderMode.texture,
    this.autoDisposeRenderer = true,
    this.cachedRenderer,
    this.autoCenter = true,
    Key? key,
  }) : super(key: key);

  @override
  State<StatefulWidget> createState() => _VideoTrackRendererState();
}

class _VideoTrackRendererState extends State<VideoTrackRenderer> {
  rtc.VideoRenderer? _renderer;
  // for flutter web only.
  bool _rendererReadyForWeb = false;
  double? _aspectRatio;
  EventsListener<TrackEvent>? _listener;
  // Used to compute visibility information
  late GlobalKey _internalKey;

  Future<rtc.VideoRenderer> _initializeRenderer() async {
    if (lkPlatformIs(PlatformType.iOS) && widget.renderMode == VideoRenderMode.platformView) {
      return Null as Future<rtc.VideoRenderer>;
    }
    if (_renderer == null) {
      _renderer = rtc.RTCVideoRenderer();
      await _renderer!.initialize();
    }
    await _attach();
    return _renderer!;
  }

  void setZoom(double zoomFactor) async {
    final videoTrack = _renderer?.srcObject!.getVideoTracks().first;
    if (videoTrack == null) return;
    await rtc.Helper.setZoom(videoTrack, zoomFactor);
  }

  void onViewFinderTap(TapDownDetails details, BoxConstraints constraints) {
    final videoTrack = _renderer?.srcObject!.getVideoTracks().first;
    if (videoTrack == null) return;

    final point = Point<double>(
      details.localPosition.dx / constraints.maxWidth,
      details.localPosition.dy / constraints.maxHeight,
    );

    // Don't wait here as it will slow down the UI unnecessarily.
    //
    // 🔴 …but DO catch. On Android these land in `CameraUtils.setFocusPoint`, which
    // dereferences the device orientation enum: before the orientation manager is
    // attached it is null and the call throws
    // `NullPointerException: 'int java.lang.Enum.ordinal()' on a null object
    // reference`. Unawaited, that reaches the zone as an unhandled async error —
    // observed four times in one second on a preview tap (2026-09-22), because every
    // tap fires it again. Focus/exposure are a convenience: a handset that refuses
    // them must not spill errors into the app's error handler.
    unawaited(
      rtc.Helper.setFocusPoint(videoTrack, point).catchError(
        (e) => logger.fine('setFocusPoint not applied: $e'),
      ),
    );
    unawaited(
      rtc.Helper.setExposurePoint(videoTrack, point).catchError(
        (e) => logger.fine('setExposurePoint not applied: $e'),
      ),
    );
  }

  void disposeRenderer() {
    try {
      // Invalidate every in-flight attach first: without this, an attach that is
      // mid-await resumes after the teardown and re-attaches a track to a renderer
      // that is about to be disposed (the `trackDispose() track is null` line in the
      // field capture is that ordering, seen from the native side).
      _attachEpoch++;
      _renderer?.onResize = null;
      _renderer?.srcObject = null;
      unawaited(_renderer?.dispose());
      _renderer = null;
    } catch (e) {
      logger.warning('Got error disposing renderer: $e');
    }
  }

  @override
  void initState() {
    super.initState();
    if (widget.cachedRenderer != null) {
      _renderer = widget.cachedRenderer;
    }
    _internalKey = widget.track.addViewKey();
    if (kIsWeb) {
      unawaited(() async {
        await _initializeRenderer();
        if (!mounted) return;
        setState(() => _rendererReadyForWeb = true);
      }());
    }
  }

  @override
  void dispose() {
    widget.track.removeViewKey(_internalKey);
    unawaited(_listener?.dispose());
    if (widget.autoDisposeRenderer) {
      disposeRenderer();
    }
    super.dispose();
  }

  /// Monotonic attach generation — the single arbiter of who may write the
  /// renderer's track.
  ///
  /// 🔴 [_attach] awaits in the middle, and five call sites write `srcObject`
  /// (here, the stream-updated listener, `didUpdateWidget`, the iOS platform-view
  /// callback and [disposeRenderer]). Overlapping attaches therefore resumed out of
  /// order and the LOSER of the race wrote last. Captured on a live room
  /// (2026-09-22): `setVideoTrack → null` twice, `trackDispose() track is null`,
  /// the track re-attached, then cleared again **16 ms later** — the camera came
  /// back black for the remote side until the whole session was torn down.
  ///
  /// Every write now carries the generation it was issued under and is dropped if a
  /// newer attach (or a dispose) has since started.
  int _attachEpoch = 0;

  /// The one place that writes the renderer's track. Stale writers are dropped.
  void _setSrcObject(rtc.MediaStream? stream, int epoch) {
    if (epoch != _attachEpoch) {
      logger.fine('VideoTrackRenderer: dropped stale srcObject write (epoch $epoch)');
      return;
    }
    _renderer?.srcObject = stream;
  }

  Future<void> _attach() async {
    final epoch = ++_attachEpoch;
    // Attach first so the first frame is not held behind the listener teardown,
    // then drop the previous listener before wiring the new one — an old listener
    // that outlives its attach is a writer nobody is tracking.
    _setSrcObject(widget.track.mediaStream, epoch);
    final previous = _listener;
    _listener = null;
    await previous?.dispose();
    if (epoch != _attachEpoch) return; // a newer attach won while we awaited
    _listener = widget.track.createListener()
      ..on<TrackStreamUpdatedEvent>((event) {
        if (!mounted) return;
        _setSrcObject(event.stream, epoch);
      })
      ..on<LocalTrackOptionsUpdatedEvent>((event) {
        if (!mounted) return;
        // force recompute of mirror mode
        setState(() {});
      });
    _renderer?.onResize = () {
      if (mounted) {
        setState(() {
          _aspectRatio = (_renderer as rtc.RTCVideoRenderer?)?.videoValue.aspectRatio;
        });
      }
    };
  }

  @override
  void didUpdateWidget(covariant VideoTrackRenderer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.track != oldWidget.track) {
      oldWidget.track.removeViewKey(_internalKey);
      _internalKey = widget.track.addViewKey();
      unawaited(() async {
        await _attach();
      }());
    }

    if ([BrowserType.safari, BrowserType.firefox].contains(lkBrowser()) && oldWidget.key != widget.key) {
      _renderer?.srcObject = widget.track.mediaStream;
    }
  }

  Widget _videoViewForWeb() => !_rendererReadyForWeb
      ? Container()
      : Builder(
          key: _internalKey,
          builder: (ctx) {
            // let it render before notifying build
            WidgetsBindingCompatible.instance?.addPostFrameCallback((timeStamp) {
              widget.track.onVideoViewBuild?.call(_internalKey);
            });
            return rtc.RTCVideoView(
              _renderer! as rtc.RTCVideoRenderer,
              mirror: _shouldMirror(),
              filterQuality: FilterQuality.medium,
              objectFit: widget.fit.toRTCType(),
            );
          },
        );

  Widget _videoRendererView() {
    if (lkPlatformIs(PlatformType.iOS) && widget.renderMode == VideoRenderMode.platformView) {
      return rtc.RTCVideoPlatFormView(
        mirror: _shouldMirror(),
        objectFit: widget.fit.toRTCType(),
        onViewReady: (controller) async {
          _renderer = controller;
          // (no direct srcObject write here — [_attach] performs it under the
          // current generation; the extra assignment was the second of the two
          // `setVideoTrack` calls seen per attach in the field capture.)
          await _attach();
        },
      );
    }
    return rtc.RTCVideoView(
      _renderer! as rtc.RTCVideoRenderer,
      mirror: _shouldMirror(),
      filterQuality: FilterQuality.medium,
      objectFit: widget.fit.toRTCType(),
    );
  }

  Widget _videoViewForNative() => FutureBuilder(
      future: _initializeRenderer(),
      builder: (context, snapshot) {
        if ((snapshot.hasData && _renderer != null) ||
            (lkPlatformIs(PlatformType.iOS) && widget.renderMode == VideoRenderMode.platformView)) {
          return Builder(
            key: _internalKey,
            builder: (ctx) {
              // let it render before notifying build
              WidgetsBindingCompatible.instance?.addPostFrameCallback((timeStamp) {
                widget.track.onVideoViewBuild?.call(_internalKey);
              });

              if (!lkPlatformIsMobile() || widget.track is! LocalVideoTrack) {
                return _videoRendererView();
              }
              return LayoutBuilder(
                builder: (BuildContext context, BoxConstraints constraints) {
                  return GestureDetector(
                    onScaleStart: (details) {},
                    onScaleUpdate: (details) {
                      if (details.scale != 1.0) {
                        setZoom(details.scale);
                      }
                    },
                    onTapDown: (TapDownDetails details) => onViewFinderTap(details, constraints),
                    child: _videoRendererView(),
                  );
                },
              );
            },
          );
        }
        return Container();
      });

  // FutureBuilder will cause flickering for flutter web. so using
  // different rendering methods for web and native.
  @override
  Widget build(BuildContext context) {
    final child = kIsWeb ? _videoViewForWeb() : _videoViewForNative();

    if (widget.fit == VideoViewFit.cover) {
      return child;
    }

    final videoView = LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        if (!constraints.hasBoundedWidth && !constraints.hasBoundedHeight) {
          return child;
        }
        if (_aspectRatio == null) {
          return child;
        }

        bool fixHeight;
        if (!constraints.hasBoundedWidth) {
          fixHeight = true;
        } else if (!constraints.hasBoundedHeight) {
          fixHeight = false;
        } else {
          // both width and height are bound, figure out which to fix based on aspect ratios
          final constraintsAspectRatio = constraints.maxWidth / constraints.maxHeight;
          fixHeight = constraintsAspectRatio > _aspectRatio!;
        }
        final double width;
        final double height;
        if (fixHeight) {
          height = constraints.maxHeight;
          width = height * _aspectRatio!;
        } else {
          width = constraints.maxWidth;
          height = width / _aspectRatio!;
        }
        return SizedBox(width: width, height: height, child: child);
      },
    );

    if (widget.autoCenter) {
      return Center(child: videoView);
    } else {
      return videoView;
    }
  }

  bool _shouldMirror() {
    // off for screen share
    if (widget.track.source == TrackSource.screenShareVideo) return false;
    // on
    if (widget.mirrorMode == VideoViewMirrorMode.mirror) return true;
    // auto
    if (widget.mirrorMode == VideoViewMirrorMode.auto) {
      final track = widget.track;
      if (track is LocalVideoTrack) {
        final settings = track.mediaStreamTrack.getSettings();
        final facingMode = settings['facingMode'];
        if (facingMode != null) {
          return facingMode == 'user';
        }
        final options = track.currentOptions;
        if (options is CameraCaptureOptions) {
          // mirror if front camera
          return options.cameraPosition == CameraPosition.front;
        }
      }
    }
    // default to false
    return false;
  }
}
