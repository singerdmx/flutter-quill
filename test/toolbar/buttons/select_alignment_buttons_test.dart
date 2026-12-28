import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../common/utils/quill_test_app.dart';

void main() {
  testWidgets(
    'QuillSimpleToolbar applies the options of the alignment buttons',
    (tester) async {
      final controller = QuillController.basic();
      addTearDown(controller.dispose);

      var pressed = 0;
      await tester.pumpWidget(
        QuillTestApp.withScaffold(
          QuillSimpleToolbar(
            controller: controller,
            config: QuillSimpleToolbarConfig(
              showAlignmentButtons: true,
              buttonOptions: QuillSimpleToolbarButtonOptions(
                selectAlignmentButtons:
                    QuillToolbarSelectAlignmentButtonOptions(
                      iconSize: 30,
                      iconButtonFactor: 2,
                      iconTheme: const QuillIconTheme(
                        iconButtonUnselectedData: IconButtonData(
                          color: Colors.red,
                        ),
                      ),
                      afterButtonPressed: () => pressed++,
                    ),
              ),
            ),
          ),
        ),
      );

      for (final icon in [
        Icons.format_align_left,
        Icons.format_align_center,
        Icons.format_align_right,
        Icons.format_align_justify,
      ]) {
        final button = tester.widget<IconButton>(
          find.widgetWithIcon(IconButton, icon),
        );
        expect(tester.widget<Icon>(find.byIcon(icon)).size, 60);
        expect(button.color, Colors.red);
      }

      await tester.tap(find.byIcon(Icons.format_align_center));
      expect(pressed, 1);
    },
  );
}
