import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_quill/quill_delta.dart';
import 'package:flutter_quill/src/controller/clipboard/quill_controller_paste.dart';
import 'package:flutter_quill/src/controller/clipboard/quill_controller_rich_paste.dart';
import 'package:test/test.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  group('copy', () {
    const testDocumentContents = 'data';
    late QuillController controller;

    setUp(() {
      controller = QuillController.basic()
        ..compose(
          Delta()..insert(testDocumentContents),
          const TextSelection.collapsed(offset: 0),
          ChangeSource.local,
        );
    });

    test(
      'should prioritize delta from onDeltaPaste callback over parsed delta when pasting Delta',
      () async {
        var returnComposedDelta = true;

        controller = QuillController.basic(
          config: QuillControllerConfig(
            clipboardConfig: QuillClipboardConfig(
              onRichTextPaste: (delta, isExternal) async {
                if (returnComposedDelta) {
                  return delta.compose(Delta()..insert('composed delta\n'));
                }
                return null;
              },
            ),
          ),
        );

        final initialDelta = Delta()..insert('plain text\n', {'bold': true});

        expect(
          await controller.getDeltaToPaste(initialDelta),
          initialDelta.compose(Delta()..insert('composed delta\n')),
        );

        returnComposedDelta = false;

        final secondDelta = Delta()..insert('plain text\n', {'bold': true});

        expect(await controller.getDeltaToPaste(secondDelta), secondDelta);
      },
    );

    test('clipboardSelection empty', () {
      expect(
        controller.clipboardSelection(true),
        false,
        reason: 'No effect when no selection',
      );
      expect(controller.clipboardSelection(false), false);
    });

    test('clipboardSelection', () {
      controller
        ..replaceText(0, 4, 'bold plain italic', null)
        ..formatText(0, 4, Attribute.bold)
        ..formatText(11, 17, Attribute.italic)
        ..updateSelection(
          const TextSelection(baseOffset: 2, extentOffset: 14),
          ChangeSource.local,
        );
      //
      expect(controller.clipboardSelection(true), true);
      expect(
        controller.document.length,
        18,
        reason: 'Copy does not change the document',
      );
      expect(controller.clipboardSelection(false), true);
      expect(controller.document.length, 6, reason: 'Cut changes the document');
      //
      controller
        ..readOnly = true
        ..updateSelection(
          const TextSelection(baseOffset: 2, extentOffset: 4),
          ChangeSource.local,
        );
      expect(controller.selection.isCollapsed, false);
      expect(controller.clipboardSelection(true), true);
      expect(controller.document.length, 6);
      expect(controller.clipboardSelection(false), false);
      expect(
        controller.document.length,
        6,
        reason: 'Cut not permitted on readOnly document',
      );
    });
  });

  bool pasteUsingPlainOrDelta(
    QuillController controller,
    String? clipboardText,
  ) => controller.pastePlainTextOrDelta(
    clipboardText,
    pasteDelta: controller.pasteDelta,
    pastePlainText: controller.pastePlainText,
  );

  group('paste', () {
    test('Plain', () async {
      final controller = QuillController.basic()
        ..compose(
          Delta()..insert('[]'),
          const TextSelection.collapsed(offset: 0),
          ChangeSource.local,
        )
        ..updateSelection(
          const TextSelection.collapsed(offset: 1),
          ChangeSource.local,
        );
      //
      expect(controller.document.toPlainText(), '[]\n');
      expect(pasteUsingPlainOrDelta(controller, 'insert'), true);
      expect(controller.document.toPlainText(), '[insert]\n');
    });

    test('Plain lines', () async {
      final controller = QuillController.basic()
        ..compose(
          Delta()..insert('[]'),
          const TextSelection.collapsed(offset: 0),
          ChangeSource.local,
        )
        ..updateSelection(
          const TextSelection.collapsed(offset: 1),
          ChangeSource.local,
        );
      //
      expect(controller.document.toPlainText(), '[]\n');
      expect(pasteUsingPlainOrDelta(controller, '1\n2\n3\n'), true);
      expect(controller.document.toPlainText(), '[1\n2\n3\n]\n');
    });

    test('Paste from external', () async {
      final source = QuillController.basic()
        ..compose(
          Delta()..insert('Plain text'),
          const TextSelection.collapsed(offset: 0),
          ChangeSource.local,
        )
        ..updateSelection(
          const TextSelection(baseOffset: 4, extentOffset: 8),
          ChangeSource.local,
        );
      assert(source.clipboardSelection(true));
      expect(source.pastePlainText, 'n te');
      //
      final controller = QuillController.basic()
        ..compose(
          Delta()..insert('[]'),
          const TextSelection.collapsed(offset: 0),
          ChangeSource.local,
        )
        ..updateSelection(
          const TextSelection.collapsed(offset: 1),
          ChangeSource.local,
        );
      //
      expect(
        pasteUsingPlainOrDelta(controller, 'insert'),
        true,
        reason: 'External paste',
      );
      expect(controller.document.toPlainText(), '[insert]\n');
    });

    test('Delta simple', () async {
      final source = QuillController.basic()
        ..compose(
          Delta()..insert('Plain text'),
          const TextSelection.collapsed(offset: 0),
          ChangeSource.local,
        )
        ..formatText(6, 8, Attribute.bold)
        ..updateSelection(
          const TextSelection(baseOffset: 4, extentOffset: 8),
          ChangeSource.local,
        );
      assert(source.clipboardSelection(true));
      expect(source.pastePlainText, 'n te');
      expect(
        source.pasteDelta,
        Delta()
          ..insert('n ')
          ..insert('te', {'bold': true}),
      );
      //
      final controller = QuillController.basic()
        ..compose(
          Delta()..insert('[]'),
          const TextSelection.collapsed(offset: 0),
          ChangeSource.local,
        )
        ..updateSelection(
          const TextSelection.collapsed(offset: 1),
          ChangeSource.local,
        );
      //
      expect(
        pasteUsingPlainOrDelta(controller, 'n te'),
        true,
        reason: 'Internal paste',
      );
      expect(controller.document.toPlainText(), '[n te]\n');
      expect(
        controller.document.toDelta(),
        Delta()
          ..insert('[n ')
          ..insert('te', {'bold': true})
          ..insert(']\n'),
      );
      expect(controller.selection, const TextSelection.collapsed(offset: 5));
    });

    group('Delta ending at the end of a line', () {
      QuillController bulletList() => QuillController(
        document: Document.fromDelta(
          Delta()
            ..insert('Item 1')
            ..insert('\n', {'list': 'bullet'})
            ..insert('Item 2')
            ..insert('\n', {'list': 'bullet'})
            ..insert('Item 3')
            ..insert('\n', {'list': 'bullet'}),
        ),
        selection: const TextSelection.collapsed(offset: 0),
      );

      test('keeps the block attributes of the last line', () {
        const plainSelection = 'Item 1\nItem 2\nItem 3';
        final source = bulletList()
          ..updateSelection(
            const TextSelection(baseOffset: 0, extentOffset: 20),
            ChangeSource.local,
          );
        assert(source.clipboardSelection(true));
        expect(source.pastePlainText, plainSelection);
        final listItems = Delta()
          ..insert('Item 1')
          ..insert('\n', {'list': 'bullet'})
          ..insert('Item 2')
          ..insert('\n', {'list': 'bullet'})
          ..insert('Item 3')
          ..insert('\n', {'list': 'bullet'});
        expect(source.pasteDelta, listItems);
        //
        final controller = QuillController.basic();
        expect(
          pasteUsingPlainOrDelta(controller, plainSelection),
          true,
          reason: 'Internal paste',
        );
        expect(controller.document.toDelta(), listItems..insert('\n'));
      });

      test('does not add the newline for a single line', () {
        final source = bulletList()
          ..updateSelection(
            const TextSelection(baseOffset: 7, extentOffset: 13),
            ChangeSource.local,
          );
        assert(source.clipboardSelection(true));
        expect(source.pasteDelta, Delta()..insert('Item 2'));
      });

      test('does not add the newline of a plain paragraph', () {
        final source = QuillController.basic()
          ..compose(
            Delta()..insert('ABC\nDEF'),
            const TextSelection.collapsed(offset: 0),
            ChangeSource.local,
          )
          ..formatText(0, 0, Attribute.ul)
          ..updateSelection(
            const TextSelection(baseOffset: 0, extentOffset: 7),
            ChangeSource.local,
          );
        assert(source.clipboardSelection(true));
        expect(
          source.pasteDelta,
          Delta()
            ..insert('ABC')
            ..insert('\n', {'list': 'bullet'})
            ..insert('DEF'),
        );
      });
    });

    test('Delta multi line', () async {
      const blockAttribute = Attribute.ol;
      const plainSelection = 'BC\nDEF\nGHI\nJK';
      final source = QuillController.basic()
        ..compose(
          Delta()..insert('ABC\nDEF\nGHI\nJKL'),
          const TextSelection.collapsed(offset: 0),
          ChangeSource.local,
        )
        ..formatText(1, 1, Attribute.underline) // ABC with B underlined
        ..formatText(4, 0, blockAttribute) // 1. DEF with E in italic
        ..formatText(5, 1, Attribute.italic)
        ..formatText(8, 0, blockAttribute) // 2. GHI with H as inline code
        ..formatText(9, 1, Attribute.inlineCode)
        ..formatText(13, 1, Attribute.strikeThrough) // JKL with K strikethrough
        ..updateSelection(
          const TextSelection(baseOffset: 1, extentOffset: 14),
          ChangeSource.local,
        );
      //
      assert(source.clipboardSelection(true));
      expect(source.pastePlainText, plainSelection);
      expect(
        source.pasteDelta,
        Delta()
          ..insert('B', {'underline': true})
          ..insert('C\nD')
          ..insert('E', {'italic': true})
          ..insert('F')
          ..insert('\n', {'list': 'ordered'})
          ..insert('G')
          ..insert('H', {'code': true})
          ..insert('I')
          ..insert('\n', {'list': 'ordered'})
          ..insert('J')
          ..insert('K', {'strike': true}),
      );
      //
      final controller = QuillController.basic()
        ..compose(
          Delta()..insert('[]'),
          const TextSelection.collapsed(offset: 0),
          ChangeSource.local,
        )
        ..updateSelection(
          const TextSelection.collapsed(offset: 1),
          ChangeSource.local,
        );
      //
      expect(
        pasteUsingPlainOrDelta(controller, plainSelection),
        true,
        reason: 'Internal paste',
      );
      expect(controller.document.toPlainText(), '[$plainSelection]\n');
      expect(
        controller.document.toDelta(),
        Delta()
          ..insert('[')
          ..insert('B', {'underline': true})
          ..insert('C\nD')
          ..insert('E', {'italic': true})
          ..insert('F')
          ..insert('\n', {'list': 'ordered'})
          ..insert('G')
          ..insert('H', {'code': true})
          ..insert('I')
          ..insert('\n', {'list': 'ordered'})
          ..insert('J')
          ..insert('K', {'strike': true})
          ..insert(']\n'),
      );
      expect(controller.selection, const TextSelection.collapsed(offset: 14));
    });

    // A document holding 'one two three', with 'two' selected.
    QuillController selectTwo() => QuillController.basic()
      ..compose(
        Delta()..insert('one two three'),
        const TextSelection.collapsed(offset: 0),
        ChangeSource.local,
      )
      ..updateSelection(
        const TextSelection(baseOffset: 4, extentOffset: 7),
        ChangeSource.local,
      );

    // Copies [text] in an editor, which is what an internal paste pastes.
    void copyInEditor(String text) {
      final source = QuillController.basic()
        ..compose(
          Delta()..insert(text),
          const TextSelection.collapsed(offset: 0),
          ChangeSource.local,
        )
        ..updateSelection(
          TextSelection(baseOffset: 0, extentOffset: text.length),
          ChangeSource.local,
        );
      expect(source.clipboardSelection(true), true);
    }

    test('Plain over a selection', () async {
      final controller = selectTwo();
      expect(
        controller.pastePlainTextOrDelta(
          'ab',
          pastePlainText: '',
          pasteDelta: Delta(),
        ),
        true,
        reason: 'External paste',
      );
      expect(controller.document.toPlainText(), 'one ab three\n');
      expect(controller.selection, const TextSelection.collapsed(offset: 6));
    });

    test('Delta over a selection', () async {
      // Copies shorter than the selection, as long as it, and longer.
      for (final copied in ['ab', 'abc', 'abcde']) {
        copyInEditor(copied);
        final controller = selectTwo();
        expect(
          pasteUsingPlainOrDelta(controller, copied),
          true,
          reason: 'Internal paste',
        );
        expect(controller.document.toPlainText(), 'one $copied three\n');
        expect(
          controller.selection,
          TextSelection.collapsed(offset: 4 + copied.length),
          reason: 'The caret goes right after the pasted "$copied"',
        );
      }
    });

    test('Delta ignores a toggled style', () async {
      copyInEditor('ab');
      final controller = QuillController.basic()
        ..compose(
          Delta()..insert('[]'),
          const TextSelection.collapsed(offset: 0),
          ChangeSource.local,
        )
        ..updateSelection(
          const TextSelection.collapsed(offset: 1),
          ChangeSource.local,
        )
        ..formatSelection(Attribute.bold);
      //
      expect(
        pasteUsingPlainOrDelta(controller, 'ab'),
        true,
        reason: 'Internal paste',
      );
      expect(controller.document.toDelta(), Delta()..insert('[ab]\n'));
    });
  });
}
