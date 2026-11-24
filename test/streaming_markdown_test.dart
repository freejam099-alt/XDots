import 'package:chat_bot/module/claude/app_theme.dart';
import 'package:chat_bot/module/claude/widgets/markdown_bubble.dart';
import 'package:chat_bot/module/claude/widgets/streaming_markdown.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('splitMarkdownBlocks', () {
    test('memecah paragraf dan daftar di baris kosong', () {
      expect(
        splitMarkdownBlocks('Para one\n\nPara two\n\n- a\n- b'),
        <String>['Para one\n', 'Para two\n', '- a\n- b'],
      );
    });

    test('tidak memotong blok kode berpagar', () {
      expect(
        splitMarkdownBlocks('Intro\n\n```dart\nline1\n\nline2\n```\n\nOutro'),
        <String>['Intro\n', '```dart\nline1\n\nline2\n```\n', 'Outro'],
      );
    });

    test('daftar dengan baris kosong antar item tetap satu blok', () {
      expect(
        splitMarkdownBlocks('1. a\n\n2. b\n\nAfter'),
        <String>['1. a\n\n2. b\n', 'After'],
      );
    });

    test('kosong dan baris kosong di ujung', () {
      expect(splitMarkdownBlocks(''), isEmpty);
      expect(splitMarkdownBlocks('a\n\n\n'), <String>['a\n']);
    });

    test('blok selesai stabil saat teks bertambah', () {
      final List<String> before = splitMarkdownBlocks('Satu\n\nDua sedang');
      final List<String> after =
          splitMarkdownBlocks('Satu\n\nDua sedang ditulis');
      expect(before.first, after.first);
      expect(after.length, 2);
    });
  });

  testWidgets('StreamingMarkdown mengungkap teks bertahap sampai penuh',
      (WidgetTester tester) async {
    final ValueNotifier<String> source = ValueNotifier<String>('');
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(
        extensions: const <ThemeExtension<dynamic>>[AppColors.light],
      ),
      home: Scaffold(body: StreamingMarkdown(source: source)),
    ));

    source.value = 'Halo dunia ini adalah teks streaming';
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    expect(find.textContaining('streaming'), findsNothing);

    for (int i = 0; i < 80; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.textContaining('streaming'), findsOneWidget);
  });
}
