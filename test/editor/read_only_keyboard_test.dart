import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_test/flutter_test.dart';

Future<QuillController> pumpEditor(
  WidgetTester tester, {
  required bool readOnly,
  List<Map<String, Object>>? delta,
  QuillEditorConfig config = const QuillEditorConfig(),
}) async {
  final document = Document.fromJson(
    delta ??
        [
          {'insert': 'טקסט לבדיקה\n'},
        ],
  );
  final controller = QuillController(
    document: document,
    selection: TextSelection(
      baseOffset: 0,
      extentOffset: (document.length - 1).clamp(0, 4),
    ),
    readOnly: readOnly,
  );
  final focusNode = FocusNode();
  final scrollController = ScrollController();
  addTearDown(controller.dispose);
  addTearDown(focusNode.dispose);
  addTearDown(scrollController.dispose);
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: FlutterQuillLocalizations.localizationsDelegates,
      home: Scaffold(
        body: QuillEditor(
          controller: controller,
          focusNode: focusNode,
          scrollController: scrollController,
          config: config,
        ),
      ),
    ),
  );
  focusNode.requestFocus();
  await tester.pump();
  expect(focusNode.hasFocus, isTrue);
  return controller;
}

Future<void> shortcut(
  WidgetTester tester,
  LogicalKeyboardKey key, {
  bool shift = false,
}) async {
  await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
  if (shift) await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
  await tester.sendKeyEvent(key);
  if (shift) await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  await tester.pump();
}

void main() {
  final formattingShortcuts = <(String, LogicalKeyboardKey, bool)>[
    ('bold', LogicalKeyboardKey.keyB, false),
    ('blockquote', LogicalKeyboardKey.keyB, true),
    ('italic', LogicalKeyboardKey.keyI, false),
    ('underline', LogicalKeyboardKey.keyU, false),
    ('strike through', LogicalKeyboardKey.keyS, true),
    ('inline code', LogicalKeyboardKey.backquote, false),
    ('unordered list', LogicalKeyboardKey.keyL, true),
    ('ordered list', LogicalKeyboardKey.keyO, true),
    ('checklist', LogicalKeyboardKey.keyC, true),
    ('indent', LogicalKeyboardKey.keyM, false),
    ('header', LogicalKeyboardKey.digit1, false),
  ];

  for (final readOnly in [true, false]) {
    for (final (name, key, shift) in formattingShortcuts) {
      testWidgets('$name respects readOnly=$readOnly', (tester) async {
        final controller = await pumpEditor(tester, readOnly: readOnly);
        final before = controller.document.toDelta();
        await shortcut(tester, key, shift: shift);
        expect(
          controller.document.toDelta(),
          readOnly ? equals(before) : isNot(equals(before)),
        );
        await tester.pumpWidget(const SizedBox.shrink());
      });
    }

    for (final selected in [false, true]) {
      testWidgets('Tab in a list: readOnly=$readOnly, selected=$selected', (
        tester,
      ) async {
        final controller = await pumpEditor(
          tester,
          readOnly: readOnly,
          delta: [
            {'insert': 'טקסט לבדיקה'},
            {
              'insert': '\n',
              'attributes': {'list': 'bullet'},
            },
          ],
        );
        if (!selected) {
          controller.updateSelection(
            const TextSelection.collapsed(offset: 2),
            ChangeSource.local,
          );
          await tester.pump();
        }
        final before = controller.document.toDelta();
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        expect(
          controller.document.toDelta(),
          readOnly ? equals(before) : isNot(equals(before)),
        );
        await tester.pumpWidget(const SizedBox.shrink());
      });
    }

    testWidgets('link shortcut respects readOnly=$readOnly', (tester) async {
      final controller = await pumpEditor(tester, readOnly: readOnly);
      final before = controller.document.toDelta();
      await shortcut(tester, LogicalKeyboardKey.keyK);
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), readOnly ? findsNothing : findsOneWidget);
      expect(controller.document.toDelta(), before);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('undo and redo respect readOnly=$readOnly', (tester) async {
      final controller = await pumpEditor(tester, readOnly: false);
      final initial = controller.document.toDelta();
      controller
        ..formatSelection(Attribute.bold)
        ..readOnly = readOnly;
      await tester.pump();
      final formatted = controller.document.toDelta();
      expect(controller.hasUndo, isTrue);
      await shortcut(tester, LogicalKeyboardKey.keyZ);
      expect(controller.document.toDelta(), readOnly ? formatted : initial);
      if (readOnly) controller.undo();
      await tester.pump();
      expect(controller.hasRedo, isTrue);
      await shortcut(tester, LogicalKeyboardKey.keyY);
      expect(controller.document.toDelta(), readOnly ? initial : formatted);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('space shortcuts respect readOnly=$readOnly', (tester) async {
      var called = false;
      final controller = await pumpEditor(
        tester,
        readOnly: readOnly,
        delta: [
          {'insert': '-\n'},
        ],
        config: QuillEditorConfig(
          spaceShortcutEvents: [
            SpaceShortcutEvent(
              character: '-',
              handler: (node, controller) {
                called = true;
                controller.formatSelection(Attribute.ul);
                return true;
              },
            ),
          ],
        ),
      );
      controller.updateSelection(
        const TextSelection.collapsed(offset: 1),
        ChangeSource.local,
      );
      await tester.pump();
      final before = controller.document.toDelta();
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
      expect(called, !readOnly);
      expect(
        controller.document.toDelta(),
        readOnly ? equals(before) : isNot(equals(before)),
      );
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets('read-only selection, navigation and copy remain available', (
    tester,
  ) async {
    final controller = await pumpEditor(tester, readOnly: true);
    final before = controller.document.toDelta();
    await shortcut(tester, LogicalKeyboardKey.keyC);
    expect(controller.pastePlainText, 'טקסט');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(controller.selection.isCollapsed, isTrue);
    await shortcut(tester, LogicalKeyboardKey.keyA);
    expect(controller.selection.start, 0);
    expect(controller.selection.end, greaterThan(4));
    expect(controller.document.toDelta(), before);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
