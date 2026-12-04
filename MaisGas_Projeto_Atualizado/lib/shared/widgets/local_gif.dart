import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Decodes sequentially, respecting every original frame duration.
class LocalGif extends StatefulWidget {
  const LocalGif({
    super.key,
    required this.asset,
    this.repeat = true,
    this.onEnd,
  });
  final String asset;
  final bool repeat;
  final VoidCallback? onEnd;
  static final Map<String, Future<ByteData>> _bytes = {};
  static Future<ByteData> preload(String asset) =>
      _bytes.putIfAbsent(asset, () => rootBundle.load(asset));
  @override
  State<LocalGif> createState() => _LocalGifState();
}

class _LocalGifState extends State<LocalGif> with WidgetsBindingObserver {
  ui.Codec? _codec;
  ui.Image? _frame;
  Timer? _timer;
  int _count = 0;
  bool _foreground = true;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  Future<void> _load() async {
    try {
      final bytes = await LocalGif.preload(widget.asset);
      final codec = await ui.instantiateImageCodec(
        bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
      );
      if (!mounted) {
        codec.dispose();
        return;
      }
      _codec = codec;
      await _next();
    } catch (error) {
      debugPrint('GIF indisponível: $error');
      if (mounted) widget.onEnd?.call();
    }
  }

  Future<void> _next() async {
    final codec = _codec;
    if (!mounted || codec == null || !_foreground) return;
    if (_count == codec.frameCount && !widget.repeat) {
      widget.onEnd?.call();
      return;
    }
    final info = await codec.getNextFrame();
    if (!mounted) {
      info.image.dispose();
      return;
    }
    final previous = _frame;
    setState(() {
      _frame = info.image;
      _count++;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => previous?.dispose());
    if (_foreground) _timer = Timer(info.duration, _next);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _timer?.cancel();
    if (_foreground) _timer = Timer(Duration.zero, _next);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _codec?.dispose();
    _frame?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RawImage(
    image: _frame,
    fit: BoxFit.contain,
    width: double.infinity,
    height: double.infinity,
    filterQuality: FilterQuality.high,
  );
}
