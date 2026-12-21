import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_quill_test/flutter_quill_test.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late QuillController controller;

  setUp(() {
    controller = QuillController.basic();
  });

  tearDown(() {
    controller.dispose();
  });

  Future<void> pumpEditor(
    WidgetTester tester, {
    required TextDirection appDirection,
    TextDirection? editorDirection,
    String text = '',
  }) async {
    if (text.isNotEmpty) {
      controller.document.insert(0, text);
      controller.updateSelection(
        const TextSelection.collapsed(offset: 0),
        ChangeSource.local,
      );
    }
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates:
            FlutterQuillLocalizations.localizationsDelegates,
        home: Directionality(
          textDirection: appDirection,
          child: Scaffold(
            body: QuillEditor.basic(
              controller: controller,
              config: QuillEditorConfig(textDirection: editorDirection),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  RenderEditor renderEditorOf(WidgetTester tester) => tester
      .state<QuillRawEditorState>(find.byType(QuillRawEditor))
      .renderEditor;

  group('QuillEditorConfig.textDirection', () {
    testWidgets('follows the app direction when it is null', (tester) async {
      await pumpEditor(tester, appDirection: TextDirection.rtl);
      expect(renderEditorOf(tester).textDirection, TextDirection.rtl);

      await pumpEditor(tester, appDirection: TextDirection.ltr);
      expect(renderEditorOf(tester).textDirection, TextDirection.ltr);
    });

    testWidgets('overrides the app direction', (tester) async {
      await pumpEditor(
        tester,
        appDirection: TextDirection.ltr,
        editorDirection: TextDirection.rtl,
      );
      expect(renderEditorOf(tester).textDirection, TextDirection.rtl);

      await pumpEditor(
        tester,
        appDirection: TextDirection.rtl,
        editorDirection: TextDirection.ltr,
      );
      expect(renderEditorOf(tester).textDirection, TextDirection.ltr);
    });

    testWidgets('lays out Arabic content from the right in an LTR app', (
      tester,
    ) async {
      await pumpEditor(
        tester,
        appDirection: TextDirection.ltr,
        editorDirection: TextDirection.rtl,
        text: 'مرحبا بالعالم',
      );

      final renderEditor = renderEditorOf(tester);
      expect(renderEditor.textDirection, TextDirection.rtl);

      final caret = renderEditor.getLocalRectForCaret(
        const TextPosition(offset: 0),
      );
      expect(caret.left, greaterThan(renderEditor.size.width / 2));

    });
  });
}
