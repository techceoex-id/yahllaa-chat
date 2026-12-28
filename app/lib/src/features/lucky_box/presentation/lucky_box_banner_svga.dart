import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_svga/flutter_svga.dart';
import 'package:general/src/core/cache/image_cache_manager.dart';
import 'package:general/src/core/constants/end_points.dart';
import 'package:general/src/core/language/app_language.dart';
import 'package:general/src/features/animated_media/cache/svga_movie_cache.dart';

/// Banner Lucky Box dari file SVGA yang diunggah di panel. Key/value pada extra data menentukan slot:
/// nilai `avatar` diisi foto pengirim, nilai `text` diisi nama pengirim (contoh: `head` => `avatar`, `Text1` => `text`).
class LuckyBoxBannerSvga extends StatefulWidget {
  final String url;
  final String senderName;
  final String senderImage;
  final Map<String, dynamic> keyMap;
  final double width;
  final double? height;
  final Widget fallback;

  const LuckyBoxBannerSvga({
    super.key,
    required this.url,
    required this.senderName,
    required this.senderImage,
    required this.keyMap,
    required this.width,
    this.height,
    required this.fallback,
  });

  @override
  State<LuckyBoxBannerSvga> createState() => _LuckyBoxBannerSvgaState();
}

class _LuckyBoxBannerSvgaState extends State<LuckyBoxBannerSvga> with SingleTickerProviderStateMixin {
  late final SVGAAnimationController _controller;
  MovieEntity? _movie;
  double? _aspectRatio;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _controller = SVGAAnimationController(vsync: this);
    _load();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  String _displayName(String raw) {
    final name = raw.trim();
    if (name.isEmpty) return '';
    final chars = name.characters;
    if (chars.length <= 16) return name;
    return '${chars.take(16)}...';
  }

  Future<ui.Image?> _loadCircleAvatar(String rawUrl) async {
    if (rawUrl.trim().isEmpty) return null;
    try {
      final file = await AssetCacheManager().getCachedAsset(EndPoints.getImage(rawUrl.trim()));
      if (file == null) return null;
      final bytes = await file.readAsBytes();
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      codec.dispose();
      final src = frame.image;
      final side = math.min(src.width, src.height).toDouble();
      if (side <= 0) return null;
      const size = 128;
      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder);
      final dst = ui.Rect.fromLTWH(0, 0, size.toDouble(), size.toDouble());
      canvas.clipPath(ui.Path()..addOval(dst));
      canvas.drawImageRect(
        src,
        ui.Rect.fromLTWH((src.width - side) / 2, (src.height - side) / 2, side, side),
        dst,
        ui.Paint()..filterQuality = ui.FilterQuality.medium,
      );
      return recorder.endRecording().toImage(size, size);
    } catch (_) {
      return null;
    }
  }

  Future<void> _load() async {
    try {
      final movie = await SvgaMovieCache.instance.loadFromUrl(EndPoints.getImage(widget.url));
      if (!mounted) return;
      if (movie == null) {
        setState(() => _failed = true);
        return;
      }
      _controller.videoItem = movie;
      final params = movie.params;
      if (params.viewBoxWidth > 0 && params.viewBoxHeight > 0) {
        _aspectRatio = params.viewBoxWidth / params.viewBoxHeight;
      }

      final avatarKeys = widget.keyMap.entries
          .where((e) => e.value.toString().trim().toLowerCase() == 'avatar')
          .map((e) => e.key)
          .toList();
      final textKeys = widget.keyMap.entries
          .where((e) => e.value.toString().trim().toLowerCase() == 'text')
          .map((e) => e.key)
          .toList();

      if (avatarKeys.isNotEmpty) {
        final avatar = await _loadCircleAvatar(widget.senderImage);
        if (!mounted) return;
        if (avatar != null) {
          for (final key in avatarKeys) {
            movie.dynamicItem.setImage(avatar, key);
          }
        } else if (widget.senderImage.trim().isNotEmpty) {
          final url = EndPoints.getImage(widget.senderImage.trim());
          for (final key in avatarKeys) {
            try {
              await movie.dynamicItem.setImageWithUrl(url, key);
            } catch (_) {}
          }
        }
      }

      final name = _displayName(widget.senderName);
      if (textKeys.isNotEmpty && name.isNotEmpty) {
        final painter = TextPainter(
          text: TextSpan(
            text: name,
            style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Colors.white),
          ),
          textAlign: TextAlign.center,
          textDirection: AppLanguage.isRtl ? TextDirection.rtl : TextDirection.ltr,
          maxLines: 1,
          ellipsis: '…',
        )..layout(maxWidth: 260);
        for (final key in textKeys) {
          movie.dynamicItem.setText(painter, key);
        }
      }

      if (!mounted) return;
      setState(() => _movie = movie);
      _controller.repeat();
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final movie = _movie;
    if (_failed || movie == null) return widget.fallback;
    final image = SVGAImage(_controller, fit: BoxFit.contain);
    final height = widget.height;
    if (height != null) {
      return SizedBox(width: widget.width, height: height, child: image);
    }
    final aspect = _aspectRatio;
    if (aspect != null && aspect > 0) {
      return SizedBox(width: widget.width, child: AspectRatio(aspectRatio: aspect, child: image));
    }
    return SizedBox(width: widget.width, height: 90, child: image);
  }
}
