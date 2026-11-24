import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import 'markdown_bubble.dart';

/// Menampilkan teks AI yang sedang mengalir dengan reveal halus.
///
/// Token datang dalam gumpalan tidak beraturan (flush tiap ~33 ms). Widget
/// ini memisahkan kedatangan dari tampilan: sebuah [Ticker] memajukan jumlah
/// karakter yang terlihat di setiap frame dengan kecepatan adaptif terhadap
/// backlog, jadi teks mengalir rata di 60/120 fps, tidak per-gumpalan.
/// Rendering memakai [MarkdownBubble] yang meng-cache blok selesai, sehingga
/// biaya per frame hanya blok terakhir (tidak O(n²) dan tidak ada loncatan
/// format di panjang tertentu).
class StreamingMarkdown extends StatefulWidget {
  final ValueListenable<String> source;

  /// Dipanggil setelah frame yang menambah teks (dipakai auto-scroll).
  final VoidCallback? onFrame;

  const StreamingMarkdown({
    super.key,
    required this.source,
    this.onFrame,
  });

  @override
  State<StreamingMarkdown> createState() => _StreamingMarkdownState();
}

class _StreamingMarkdownState extends State<StreamingMarkdown>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  Duration _last = Duration.zero;
  double _shown = 0;
  int _shownInt = 0;
  String _target = '';

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick);
    _target = widget.source.value;
    widget.source.addListener(_onSource);
    if (_target.isNotEmpty) _ticker.start();
  }

  @override
  void didUpdateWidget(covariant StreamingMarkdown oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.source != widget.source) {
      oldWidget.source.removeListener(_onSource);
      widget.source.addListener(_onSource);
      _onSource();
    }
  }

  void _onSource() {
    _target = widget.source.value;
    if (_shown > _target.length) {
      // Buffer di-reset / dipangkas: jangan menampilkan lebih dari target.
      _shown = _target.length.toDouble();
      _shownInt = _target.length;
      if (mounted) setState(() {});
    }
    if (_shownInt < _target.length && !_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    }
  }

  void _onTick(Duration elapsed) {
    final double dt =
        ((elapsed - _last).inMicroseconds / 1e6).clamp(0.0, 0.05).toDouble();
    _last = elapsed;
    final int len = _target.length;
    final double backlog = len - _shown;
    if (backlog <= 0) {
      _ticker.stop();
      return;
    }
    // Karakter/detik: makin besar backlog makin cepat mengejar (konstanta
    // waktu ~125 ms), dengan lantai agar ekor kalimat tetap selesai.
    final double rate = (backlog * 8).clamp(40.0, 6000.0).toDouble();
    _shown = math.min(len.toDouble(), _shown + rate * dt);
    int next = _shown.floor();
    if (next > 0 && next < len) {
      final int unit = _target.codeUnitAt(next - 1);
      if (unit >= 0xD800 && unit <= 0xDBFF) next -= 1; // jangan belah emoji
    }
    if (next == _shownInt) return;
    setState(() => _shownInt = next);
    final VoidCallback? cb = widget.onFrame;
    if (cb != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) cb();
      });
    }
  }

  @override
  void dispose() {
    widget.source.removeListener(_onSource);
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final String visible = _shownInt >= _target.length
        ? _target
        : _target.substring(0, _shownInt);
    return MarkdownBubble(text: visible, streaming: true);
  }
}
