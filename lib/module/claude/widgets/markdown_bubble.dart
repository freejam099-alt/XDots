import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_highlighter/flutter_highlighter.dart';
import 'package:flutter_highlighter/themes/atom-one-dark.dart';
import 'package:flutter_highlighter/themes/atom-one-light.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:url_launcher/url_launcher.dart';

import '../../../utils/extension_string.dart';
import '../app_theme.dart';

TextStyle _body(AppColors c) => TextStyle(
      fontFamily: AppDims.fontFamily,
      fontSize: AppDims.chatFontSize,
      height: AppDims.chatLineHeight,
      color: c.textPrimary,
    );

/// Cek murah (tanpa regex) apakah teks benar-benar butuh parser markdown.
/// Mayoritas token streaming adalah prosa polos — jalur cepat ini menghindari
/// parse ulang O(n²) tiap 45 ms saat AI menulis.
bool _needsMarkdown(String s) {
  if (s.isEmpty) return false;
  for (int i = 0; i < s.length; i++) {
    final int code = s.codeUnitAt(i);
    if (code == 0x23 || // #
        code == 0x2A || // * (bold / bullet)
        code == 0x60 || // `
        code == 0x5B || // [
        code == 0x7C || // |
        code == 0x3E || // >
        code == 0x7E || // ~
        code == 0x5F) {
      // _
      return true;
    }
    if (code == 0x2D && i > 0 && s.codeUnitAt(i - 1) == 0x0A) return true;
  }
  return s.startsWith('- ');
}

bool _isListLine(String t) {
  if (t.length < 2) return false;
  final int c0 = t.codeUnitAt(0);
  if ((c0 == 0x2D || c0 == 0x2A || c0 == 0x2B) && t.codeUnitAt(1) == 0x20) {
    return true;
  }
  int i = 0;
  while (i < t.length && i < 4) {
    final int d = t.codeUnitAt(i);
    if (d < 0x30 || d > 0x39) break;
    i++;
  }
  if (i == 0 || i + 1 >= t.length) return false;
  final int m = t.codeUnitAt(i);
  return (m == 0x2E || m == 0x29) && t.codeUnitAt(i + 1) == 0x20;
}

/// Pecah teks markdown menjadi blok (dipisah baris kosong) tanpa memotong
/// blok kode berpagar maupun daftar yang memakai baris kosong. Blok yang
/// sudah selesai tidak berubah saat teks bertambah, sehingga hasil render
/// per blok bisa di-cache dan hanya blok paling akhir yang di-parse ulang.
@visibleForTesting
List<String> splitMarkdownBlocks(String text) {
  if (text.isEmpty) return const <String>[];
  final List<String> out = <String>[];
  final int n = text.length;
  int i = 0;
  int start = -1;
  int breakAt = -1;
  bool inFence = false;
  String fence = '';
  bool blockIsList = false;
  while (i < n) {
    final int eol = text.indexOf('\n', i);
    final int lineEnd = eol < 0 ? n : eol;
    final int next = eol < 0 ? n : eol + 1;
    final String line = text.substring(i, lineEnd);
    final String t = line.trimLeft();
    final bool blank = t.trimRight().isEmpty;
    if (!inFence && blank) {
      if (start >= 0 && breakAt < 0) breakAt = i;
    } else {
      if (start < 0) {
        start = i;
        blockIsList = _isListLine(t);
      } else if (breakAt >= 0) {
        final bool keep = blockIsList &&
            (_isListLine(t) || line.startsWith('  ') || line.startsWith('\t'));
        if (keep) {
          breakAt = -1;
        } else {
          out.add(text.substring(start, breakAt));
          start = i;
          breakAt = -1;
          blockIsList = _isListLine(t);
        }
      }
      if (inFence) {
        if (t.startsWith(fence)) inFence = false;
      } else if (t.startsWith('```') || t.startsWith('~~~')) {
        inFence = true;
        fence = t.substring(0, 3);
      }
    }
    i = next;
  }
  if (start >= 0) {
    out.add(text.substring(start, breakAt >= 0 ? breakAt : n));
  }
  return out;
}

class _Rendered {
  final String text;
  final Widget widget;
  const _Rendered(this.text, this.widget);
}

/// Renderer markdown gaya Le Chat (mesin flutter_markdown).
/// Dioptimalkan untuk streaming: teks dipecah per blok, blok yang sudah
/// selesai di-cache (tidak di-parse ulang), prosa polos pakai Text, dan
/// syntax highlighting ditunda sampai teks selesai.
class MarkdownBubble extends StatefulWidget {
  final String text;

  /// Saat streaming, blok kode dirender polos (tanpa HighlightView yang berat).
  final bool streaming;

  const MarkdownBubble({
    super.key,
    required this.text,
    this.streaming = false,
  });

  @override
  State<MarkdownBubble> createState() => _MarkdownBubbleState();
}

class _MarkdownBubbleState extends State<MarkdownBubble> {
  MarkdownStyleSheet? _sheet;
  Brightness? _sheetBrightness;
  Color? _sheetAccent;
  final List<_Rendered> _cache = <_Rendered>[];
  bool _cacheStreaming = false;

  MarkdownStyleSheet _styleSheet(AppColors c) {
    final bool same = _sheet != null &&
        _sheetBrightness == c.brightness &&
        _sheetAccent == c.accent;
    if (same) return _sheet!;
    _sheetBrightness = c.brightness;
    _sheetAccent = c.accent;
    _cache.clear();

    // Tipografi gaya Le Chat: rapi, jarak lega, heading tebal, kode oranye.
    final TextStyle body = _body(c).copyWith(fontSize: 15, height: 1.55);
    final TextStyle heading =
        body.copyWith(fontWeight: FontWeight.w700, color: c.textTitle);
    return _sheet = MarkdownStyleSheet(
      p: body,
      pPadding: const EdgeInsets.only(bottom: 8),
      h1: heading.copyWith(fontSize: 22),
      h1Padding: const EdgeInsets.only(top: 12, bottom: 6),
      h2: heading.copyWith(fontSize: 19),
      h2Padding: const EdgeInsets.only(top: 10, bottom: 5),
      h3: heading.copyWith(fontSize: 17),
      h3Padding: const EdgeInsets.only(top: 8, bottom: 4),
      h4: heading.copyWith(fontSize: 16),
      h4Padding: const EdgeInsets.only(top: 6, bottom: 4),
      h5: heading.copyWith(fontSize: 15),
      h6: heading.copyWith(fontSize: 14),
      em: body.copyWith(fontStyle: FontStyle.italic),
      strong: body.copyWith(fontWeight: FontWeight.w700),
      del: body.copyWith(decoration: TextDecoration.lineThrough),
      listBullet: body,
      listIndent: 18,
      listBulletPadding: const EdgeInsets.only(right: 6),
      a: body.copyWith(
        color: c.accent,
        decoration: TextDecoration.underline,
      ),
      code: body.copyWith(
        fontSize: 13,
        fontFamily: AppDims.codeFontFamily,
        color: c.accent,
        backgroundColor: c.surfaceSoft,
      ),
      codeblockDecoration: BoxDecoration(
        color: c.brightness == Brightness.light
            ? atomOneLightTheme['root']?.backgroundColor
            : atomOneDarkTheme['root']?.backgroundColor,
        borderRadius: BorderRadius.circular(14),
      ),
      blockquote: body.copyWith(color: c.textMuted),
      blockquoteDecoration: BoxDecoration(
        color: c.surfaceSoft,
        borderRadius: BorderRadius.circular(8),
        border: Border(left: BorderSide(color: c.accent, width: 3)),
      ),
      blockSpacing: 8,
      tableHead: body.copyWith(fontWeight: FontWeight.w700),
      tableBody: body,
      tableBorder: TableBorder.all(
        color: c.textMuted.withOpacity(0.25),
        width: 1,
      ),
      tableCellsPadding:
          const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    );
  }

  Widget _renderBlock(String block, AppColors c, MarkdownStyleSheet sheet) {
    // Jalur cepat: prosa tanpa konstruksi markdown -> Text biasa,
    // parser flutter_markdown tidak dipanggil sama sekali.
    if (!_needsMarkdown(block)) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(
          block.trimRight(),
          style: _body(c).copyWith(fontSize: 15, height: 1.55),
        ),
      );
    }
    return MarkdownBody(
      data: block,
      selectable: false,
      styleSheet: sheet,
      builders: {'code': _MuseCodeBuilder(streaming: widget.streaming)},
      onTapLink: (text, href, title) {
        if (href == null) return;
        final Uri? uri = Uri.tryParse(href);
        if (uri == null) return;
        launchUrl(uri, mode: LaunchMode.externalApplication);
      },
      imageBuilder: (uri, title, alt) {
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: Image.network(
              uri.toString(),
              fit: BoxFit.cover,
              errorBuilder: (context, error, stackTrace) {
                return Container(
                  height: 120,
                  color: c.surfaceSoft,
                  child: Center(
                    child:
                        Icon(Icons.broken_image_outlined, color: c.textMuted),
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppColors c = AppColors.of(context);
    final MarkdownStyleSheet sheet = _styleSheet(c);
    if (_cacheStreaming != widget.streaming) {
      _cache.clear();
      _cacheStreaming = widget.streaming;
    }
    final List<String> blocks = splitMarkdownBlocks(widget.text);
    if (blocks.isEmpty) return const SizedBox.shrink();

    final List<Widget> children = <Widget>[];
    for (int i = 0; i < blocks.length; i++) {
      final String b = blocks[i];
      if (i < _cache.length && _cache[i].text == b) {
        // Blok selesai: pakai widget yang sama, Flutter melewati rebuild-nya.
        children.add(_cache[i].widget);
        continue;
      }
      final Widget w = _renderBlock(b, c, sheet);
      if (i < _cache.length) {
        _cache[i] = _Rendered(b, w);
      } else {
        _cache.add(_Rendered(b, w));
      }
      children.add(w);
    }
    if (_cache.length > blocks.length) {
      _cache.removeRange(blocks.length, _cache.length);
    }
    if (children.length == 1) return children.first;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: children,
    );
  }
}

class _MuseCodeBuilder extends MarkdownElementBuilder {
  final bool streaming;
  _MuseCodeBuilder({this.streaming = false});

  @override
  Widget? visitElementAfter(md.Element element, TextStyle? preferredStyle) {
    return _CodeBlock(
      code: element.textContent,
      inline: !element.textContent.contains('\n'),
      language: _languageOf(element),
      streaming: streaming,
    );
  }

  String _languageOf(md.Element element) {
    if (element.attributes['class'] != null) {
      final String lg = element.attributes['class'] as String;
      if (lg.length > 9) return lg.substring(9);
    }
    return '';
  }
}

class _CodeBlock extends StatelessWidget {
  final String code;
  final bool inline;
  final String language;
  final bool streaming;
  const _CodeBlock({
    required this.code,
    required this.inline,
    required this.language,
    this.streaming = false,
  });

  @override
  Widget build(BuildContext context) {
    final AppColors c = AppColors.of(context);
    if (inline) {
      return Text.rich(
        TextSpan(
            text: code,
            style: TextStyle(
              fontSize: 14,
              fontFamily: AppDims.codeFontFamily,
              backgroundColor: c.surfaceSoft,
              color: c.textPrimary,
            )),
      );
    }
    final bool isLight = c.brightness == Brightness.light;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(
        color: isLight
            ? atomOneLightTheme['root']?.backgroundColor
            : atomOneDarkTheme['root']?.backgroundColor,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Stack(
        children: [
          if (streaming)
            // HighlightView melakukan tokenize regex tiap frame: terlalu berat
            // saat teks masih mengalir. Tampilkan monospace polos dulu.
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                code,
                style: TextStyle(
                  fontSize: 14,
                  fontFamily: AppDims.codeFontFamily,
                  color: c.textPrimary,
                ),
              ),
            )
          else
            HighlightView(
              code,
              language: language,
              theme: isLight ? atomOneLightTheme : atomOneDarkTheme,
              padding: const EdgeInsets.all(12),
              textStyle: const TextStyle(
                  fontSize: 14, fontFamily: AppDims.codeFontFamily),
            ),
          Positioned(
            right: 6,
            top: 6,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => code.toClipboard(),
              child: Padding(
                padding: const EdgeInsets.all(6),
                child: Icon(Icons.copy_outlined, size: 16, color: c.textMuted),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
