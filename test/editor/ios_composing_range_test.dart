import 'package:flutter/widgets.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_test/flutter_test.dart';

import '../common/utils/quill_test_app.dart';

void main() {
  testWidgets(
    'an iOS caret move inside marked text keeps the composing range',
    (tester) async {
      final controller = QuillController.basic();
      final focus = FocusNode();
      addTearDown(controller.dispose);
      addTearDown(focus.dispose);
      await tester.pumpWidget(
        QuillTestApp.withScaffold(
          QuillEditor.basic(controller: controller, focusNode: focus),
        ),
      );
      await tester.pumpAndSettle();
      focus.requestFocus();
      await tester.pump();
      expect(tester.testTextInput.hasAnyClients, isTrue);

      // Quill's document includes the trailing newline. Only the two kana
      // following the prefix are being composed.
      const marked = TextEditingValue(
        text: 'aなた\n',
        selection: TextSelection.collapsed(offset: 3),
        composing: TextRange(start: 1, end: 3),
      );
      tester.testTextInput.updateEditingValue(marked);
      await tester.pump();

      Future<TextEditingValue> moveCaret(int offset) async {
        tester.testTextInput.log.clear();
        controller.updateSelection(
          TextSelection.collapsed(offset: offset),
          ChangeSource.local,
        );
        await tester.pump();
        final write = tester.testTextInput.log.singleWhere(
          (call) => call.method == 'TextInput.setEditingState',
        );
        return TextEditingValue.fromJSON(
          Map<String, dynamic>.from(write.arguments as Map),
        );
      }

      final inside = await moveCaret(2);
      expect(inside.text, marked.text);
      expect(inside.selection, const TextSelection.collapsed(offset: 2));
      expect(inside.composing, marked.composing);

      final outside = await moveCaret(0);
      expect(outside.composing, TextRange.empty);
      final backInside = await moveCaret(2);
      expect(backInside.composing, TextRange.empty);

      tester.testTextInput.updateEditingValue(marked);
      await tester.pump();
      tester.testTextInput.log.clear();
      controller.replaceText(
        1,
        2,
        '別字',
        const TextSelection.collapsed(offset: 2),
      );
      await tester.pump();
      final replacement = tester.testTextInput.editingState!;
      expect(replacement['text'], 'a別字\n');
      expect(replacement['composingBase'], -1);
      expect(replacement['composingExtent'], -1);
      focus.unfocus();
      await tester.pumpAndSettle();
    },
    variant: const TargetPlatformVariant({TargetPlatform.iOS}),
  );
}
