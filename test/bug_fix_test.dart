import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_quill/internal.dart';
import 'package:flutter_quill/quill_delta.dart';
import 'package:flutter_quill_test/flutter_quill_test.dart';
import 'package:flutter_test/flutter_test.dart';

import 'common/utils/quill_test_app.dart';
import 'editor/editor_config_utils.dart';

void main() {
  group('Bug fix', () {
    group('1266 - QuillToolbar.basic() custom buttons do not have correct fill'
        'color set', () {
      testWidgets('fillColor of custom buttons and builtin buttons match', (
        tester,
      ) async {
        const tooltip = 'custom button';

        final controller = QuillController.basic();

        await tester.pumpWidget(
          MaterialApp(
            localizationsDelegates:
                FlutterQuillLocalizations.localizationsDelegates,
            home: Scaffold(
              body: QuillSimpleToolbar(
                controller: controller,
                config: const QuillSimpleToolbarConfig(
                  showRedo: false,
                  customButtons: [
                    QuillToolbarCustomButtonOptions(tooltip: tooltip),
                  ],
                ),
              ),
            ),
          ),
        );

        final builtinFinder = find.descendant(
          of: find.byType(QuillToolbarHistoryButton),
          matching: find.byType(QuillToolbarIconButton),
          matchRoot: true,
        );
        expect(builtinFinder, findsOneWidget);

        final customFinder = find.descendant(
          of: find.byType(QuillSimpleToolbar),
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is QuillToolbarIconButton && widget.tooltip == tooltip,
          ),
          matchRoot: true,
        );
        expect(customFinder, findsOneWidget);
      });
    });

    group('1189 - The provided text position is not in the current node', () {
      late QuillController controller;
      late QuillEditor editor;

      setUp(() {
        controller = QuillController.basic();
        editor = QuillEditor.basic(controller: controller);
      });

      tearDown(() {
        controller.dispose();
      });

      testWidgets('Refocus editor after controller clears document', (
        tester,
      ) async {
        await tester.pumpWidget(MaterialApp(home: Column(children: [editor])));
        await tester.quillEnterText(find.byType(QuillEditor), 'test\n');

        editor.focusNode.unfocus();
        await tester.pump();
        controller.clear();
        editor.focusNode.requestFocus();
        await tester.pump();
        expect(tester.takeException(), isNull);
      });

      testWidgets('Refocus editor after removing block attribute', (
        tester,
      ) async {
        await tester.pumpWidget(MaterialApp(home: Column(children: [editor])));
        await tester.quillEnterText(find.byType(QuillEditor), 'test\n');

        controller.formatSelection(Attribute.ul);
        editor.focusNode.unfocus();
        await tester.pump();
        controller.formatSelection(const ListAttribute(null));
        editor.focusNode.requestFocus();
        await tester.pump();
        expect(tester.takeException(), isNull);
      });

      testWidgets('Tap checkbox in unfocused editor', (tester) async {
        await tester.pumpWidget(MaterialApp(home: Column(children: [editor])));
        await tester.quillEnterText(find.byType(QuillEditor), 'test\n');

        controller.formatSelection(Attribute.unchecked);
        editor.focusNode.unfocus();
        await tester.pump();
        await tester.tap(find.byType(QuillCheckboxPoint));
        expect(tester.takeException(), isNull);
      });
    });
  });

  group('1742 - Disable context menu after selection for desktop platform', () {
    late QuillController controller;

    setUp(() {
      controller = QuillController.basic();
    });

    tearDown(() {
      controller.dispose();
    });

    for (final device in [PointerDeviceKind.mouse, PointerDeviceKind.touch]) {
      testWidgets(
        '1742 - Disable context menu after selection for desktop platform $device',
        (tester) async {
          await tester.pumpWidget(
            MaterialApp(
              home: QuillEditor(
                focusNode: FocusNode(),
                scrollController: ScrollController(),
                controller: controller,
                config: const QuillEditorConfig(autoFocus: true, expands: true),
              ),
            ),
          );
          if (device == PointerDeviceKind.mouse) {
            expect(find.byType(AdaptiveTextSelectionToolbar), findsNothing);
            // Long press to show menu
            await tester.longPress(find.byType(QuillEditor), kind: device);
            await tester.pumpAndSettle();

            // Verify custom widget not shows
            expect(find.byType(AdaptiveTextSelectionToolbar), findsNothing);

            await tester.tap(
              find.byType(QuillEditor),
              buttons: kSecondaryButton,
              kind: device,
            );
            await tester.pumpAndSettle();
            while (find
                .byType(AdaptiveTextSelectionToolbar)
                .evaluate()
                .isEmpty) {
              await tester.pumpAndSettle();
            }

            // Verify custom widget shows
            expect(find.byType(AdaptiveTextSelectionToolbar), findsAny);
          } else {
            // Long press to show menu
            await tester.longPress(find.byType(QuillEditor), kind: device);
            await tester.pumpAndSettle();

            // Verify custom widget shows
            expect(find.byType(AdaptiveTextSelectionToolbar), findsAny);
          }
        },
      );
    }
  });
  group(
    "2521 - QuillEditor doesn't respect the system keyboard brightness by default on iOS",
    () {
      test('keyboardAppearance defaults to null', () {
        expect(const QuillEditorConfig().keyboardAppearance, null);
        expect(createFakeRawEditorConfig().keyboardAppearance, null);
      });

      testWidgets('uses the keyboardAppearance from the config if not null', (
        tester,
      ) async {
        for (final keyboardAppearanceValue in {
          Brightness.dark,
          Brightness.light,
        }) {
          final key = GlobalKey<QuillRawEditorState>();
          await tester.pumpWidget(
            QuillTestApp.home(
              QuillRawEditor(
                key: key,
                config: createFakeRawEditorConfig(
                  keyboardAppearance: keyboardAppearanceValue,
                ),
                controller: QuillController.basic(),
              ),
            ),
          );

          final keyboardAppearance = key.currentState
              ?.createKeyboardAppearance();

          expect(keyboardAppearance, keyboardAppearanceValue);
        }
      });

      testWidgets(
        'uses the keyboardAppearance from the ThemeData if not declared in the config',
        (tester) async {
          for (final keyboardAppearanceValue in {
            Brightness.dark,
            Brightness.light,
          }) {
            final key = GlobalKey<QuillRawEditorState>();
            await tester.pumpWidget(
              QuillTestApp.home(
                CupertinoTheme(
                  data: CupertinoThemeData(brightness: keyboardAppearanceValue),
                  child: Theme(
                    data: ThemeData(brightness: keyboardAppearanceValue),
                    child: QuillRawEditor(
                      key: key,
                      config: createFakeRawEditorConfig(
                        keyboardAppearance: null,
                      ),
                      controller: QuillController.basic(),
                    ),
                  ),
                ),
              ),
            );

            final keyboardAppearance = key.currentState
                ?.createKeyboardAppearance();

            expect(keyboardAppearance, keyboardAppearanceValue);
          }
        },
      );
    },
  );

  group('2401 - Context menu remains visible after a paste', () {
    testWidgets('Paste closes the menu as soon as it is tapped', (
      tester,
    ) async {
      final pasteResult = Completer<bool>();
      final controller = QuillController(
        document: Document()..insert(0, 'Hello'),
        selection: const TextSelection.collapsed(offset: 0),
        config: QuillControllerConfig(
          clipboardConfig: QuillClipboardConfig(
            onClipboardPaste: () => pasteResult.future,
          ),
        ),
      );
      final focusNode = FocusNode();
      final scrollController = ScrollController();
      addTearDown(() {
        controller.dispose();
        focusNode.dispose();
        scrollController.dispose();
      });
      await tester.pumpWidget(
        MaterialApp(
          home: QuillEditor(
            focusNode: focusNode,
            scrollController: scrollController,
            controller: controller,
            config: const QuillEditorConfig(autoFocus: true, expands: true),
          ),
        ),
      );
      await tester.longPress(find.byType(QuillEditor));
      await tester.pumpAndSettle();
      expect(find.byType(AdaptiveTextSelectionToolbar), findsAny);

      final paste = tester
          .state<QuillRawEditorState>(find.byType(QuillRawEditor))
          .pasteText(SelectionChangedCause.toolbar);
      await tester.pumpAndSettle();
      expect(find.byType(AdaptiveTextSelectionToolbar), findsNothing);

      pasteResult.complete(true);
      await tester.pumpAndSettle();
      await paste;
    });

    testWidgets('Paste keeps the selection handles when it pastes nothing', (
      tester,
    ) async {
      final controller = QuillController(
        document: Document()..insert(0, 'Hello world'),
        selection: const TextSelection.collapsed(offset: 0),
        config: QuillControllerConfig(
          clipboardConfig: QuillClipboardConfig(
            onClipboardPaste: () async => true,
          ),
        ),
      );
      final focusNode = FocusNode();
      final scrollController = ScrollController();
      addTearDown(() {
        controller.dispose();
        focusNode.dispose();
        scrollController.dispose();
      });
      await tester.pumpWidget(
        MaterialApp(
          home: QuillEditor(
            focusNode: focusNode,
            scrollController: scrollController,
            controller: controller,
            config: const QuillEditorConfig(autoFocus: true, expands: true),
          ),
        ),
      );
      await tester.longPressAt(
        tester.getTopLeft(find.byType(QuillEditor)) + const Offset(12, 10),
      );
      await tester.pumpAndSettle();
      // The handle widget's class is private, so match its type name.
      final handles = find.byWidgetPredicate(
        (widget) =>
            widget.runtimeType.toString() == '_TextSelectionHandleOverlay',
      );
      expect(
        controller.selection,
        const TextSelection(baseOffset: 0, extentOffset: 5),
      );
      expect(handles, findsNWidgets(2));

      await tester
          .state<QuillRawEditorState>(find.byType(QuillRawEditor))
          .pasteText(SelectionChangedCause.toolbar);
      await tester.pumpAndSettle();

      expect(find.byType(AdaptiveTextSelectionToolbar), findsNothing);
      expect(
        controller.selection,
        const TextSelection(baseOffset: 0, extentOffset: 5),
      );
      expect(handles, findsNWidgets(2));
    });
  });

  group('The editor can be removed before its context menu is shown', () {
    Future<Offset> pumpEditorAndFindPointRightOfText(
      WidgetTester tester,
    ) async {
      final controller = await _pumpEditor(tester, const [
        {'insert': 'alpha bravo\n'},
      ]);
      final renderEditor = _getRenderEditor(tester);
      // A point to the right of the end of the line. A word selection at this
      // point selects no text and leaves only the caret.
      return renderEditor.localToGlobal(
        renderEditor
                .getLocalRectForCaret(
                  TextPosition(
                    offset: controller.document.toPlainText().length - 1,
                  ),
                )
                .centerLeft +
            const Offset(200, 0),
      );
    }

    testWidgets('after a double tap', (tester) async {
      final pointRightOfText = await pumpEditorAndFindPointRightOfText(tester);
      await tester.tapAt(pointRightOfText);
      await tester.pump(const Duration(milliseconds: 50));
      // The second tap does not change the selection, so it does not request a
      // frame. The code that shows the toolbar therefore runs in the next
      // frame, which removes the editor.
      await tester.tapAt(pointRightOfText);
      await tester.pumpWidget(const SizedBox());

      expect(tester.takeException(), isNull);
    });

    testWidgets('after a right click', (tester) async {
      final pointRightOfText = await pumpEditorAndFindPointRightOfText(tester);
      await tester.tapAt(
        pointRightOfText,
        buttons: kSecondaryButton,
        kind: PointerDeviceKind.mouse,
      );
      await tester.pumpWidget(const SizedBox());

      expect(tester.takeException(), isNull);
    });
  });

  group('Selection handles stay on their line wherever they are touched', () {
    // One line in each format. Each line is short enough to fit in the width
    // of the test screen.
    const documentJson = [
      {'insert': 'Heading alpha bravo'},
      {
        'insert': '\n',
        'attributes': {'header': 1},
      },
      {'insert': 'First paragraph charlie delta'},
      {'insert': '\n'},
      {'insert': 'Second paragraph echo foxtrot'},
      {'insert': '\n'},
      {'insert': 'Bullet golf hotel india'},
      {
        'insert': '\n',
        'attributes': {'list': 'bullet'},
      },
      {'insert': 'Last paragraph juliet kilo'},
      {'insert': '\n'},
    ];
    const formatNamesByLine = {0: 'heading', 2: 'paragraph', 3: 'bullet'};

    for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
      for (final MapEntry(key: line, value: formatName)
          in formatNamesByLine.entries) {
        for (final isStart in [true, false]) {
          final startOrEnd = isStart ? 'start' : 'end';
          testWidgets(
            '${platform.name}: the $startOrEnd handle of a word on the '
            '$formatName line, dragged horizontally from different points of '
            'its touch area',
            (tester) async {
              debugDefaultTargetPlatformOverride = platform;
              try {
                // Positions from near the top to near the bottom of the touch
                // area.
                for (final heightFraction in [0.05, 0.25, 0.5, 0.75, 0.95]) {
                  final controller = await _pumpEditor(tester, documentJson);
                  final before = await _selectMiddleWord(
                    tester,
                    controller,
                    line,
                  );
                  final touchArea = _getSelectionHandleTouchArea(
                    tester,
                    isStart: isStart,
                  );
                  await tester.timedDragFrom(
                    Offset(
                      touchArea.center.dx,
                      touchArea.top + touchArea.height * heightFraction,
                    ),
                    Offset(isStart ? -100 : 100, 0),
                    const Duration(milliseconds: 500),
                  );
                  await tester.pumpAndSettle();

                  _expectDraggedEndMovedOnLine(
                    controller,
                    before,
                    isStart: isStart,
                    line: line,
                    reason:
                        'touched at $heightFraction of the height of the '
                        'touch area',
                  );
                }
              } finally {
                debugDefaultTargetPlatformOverride = null;
              }
            },
          );
        }
      }
    }

    for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
      for (final isStart in [true, false]) {
        testWidgets('${platform.name}: the ${isStart ? 'start' : 'end'} handle '
            'of a word on a right-to-left line, dragged horizontally from '
            'different points of its touch area', (tester) async {
          debugDefaultTargetPlatformOverride = platform;
          try {
            for (final heightFraction in [0.05, 0.25, 0.5, 0.75, 0.95]) {
              final controller = await _pumpEditor(tester, const [
                {'insert': 'First line\n'},
                {'insert': 'אבג דהו זחט יכל'},
                {
                  'insert': '\n',
                  'attributes': {'direction': 'rtl', 'align': 'right'},
                },
                {'insert': 'Next line\n'},
              ]);
              final before = await _selectMiddleWord(
                tester,
                controller,
                1,
                wordPattern: RegExp(r'\S+'),
              );
              final touchArea = _getSelectionHandleTouchArea(
                tester,
                isStart: isStart,
              );
              await tester.timedDragFrom(
                Offset(
                  touchArea.center.dx,
                  touchArea.top + touchArea.height * heightFraction,
                ),
                Offset(isStart ? 60 : -60, 0),
                const Duration(milliseconds: 500),
              );
              await tester.pumpAndSettle();

              _expectDraggedEndMovedOnLine(
                controller,
                before,
                isStart: isStart,
                line: 1,
                reason:
                    'touched at $heightFraction of the height of the '
                    'touch area',
              );
            }
          } finally {
            debugDefaultTargetPlatformOverride = null;
          }
        });
      }
    }

    testWidgets('a horizontal drag with small vertical movements stays on its '
        'line', (tester) async {
      for (final verticalMovementInLines in [-0.8, 0.8]) {
        final controller = await _pumpEditor(tester, documentJson);
        final before = await _selectMiddleWord(tester, controller, 2);
        final lineHeight = _getRenderEditor(
          tester,
        ).preferredLineHeight(TextPosition(offset: before.end));
        final touchArea = _getSelectionHandleTouchArea(tester, isStart: false);
        await tester.timedDragFrom(
          touchArea.center,
          Offset(100, verticalMovementInLines * lineHeight),
          const Duration(milliseconds: 500),
        );
        await tester.pumpAndSettle();

        _expectDraggedEndMovedOnLine(
          controller,
          before,
          isStart: false,
          line: 2,
          reason: 'vertical movement of $verticalMovementInLines line heights',
        );
      }
    });

    testWidgets('dragging the end handle down from a heading moves it to the '
        'next line, although the two lines have different heights', (
      tester,
    ) async {
      final controller = await _pumpEditor(tester, documentJson);
      await _selectMiddleWord(tester, controller, 0);
      final renderEditor = _getRenderEditor(tester);
      double getLocalLineMiddleY(int line) => renderEditor
          .getLocalRectForCaret(
            TextPosition(offset: _getLineStart(controller, line)),
          )
          .center
          .dy;
      final touchArea = _getSelectionHandleTouchArea(tester, isStart: false);
      // To a quarter of a line below the middle of the next line.
      await tester.timedDragFrom(
        touchArea.center,
        Offset(0, 1.25 * (getLocalLineMiddleY(1) - getLocalLineMiddleY(0))),
        const Duration(milliseconds: 500),
      );
      await tester.pumpAndSettle();

      expect(_getLineIndex(controller, controller.selection.end - 1), 1);
    });
  });

  group(
    'Selection handles move onto an embed as soon as a drag reaches it',
    () {
      const documentJson = [
        {'insert': 'alpha bravo charlie\n'},
        {
          'insert': {_TallEmbedBuilder.type: ''},
        },
        {'insert': '\ndelta echo foxtrot\ngolf hotel india\n'},
      ];

      // `flutter_quill_extensions` shows images and videos inline, as part of
      // a line of text. By default, other embeds are shown as separate blocks.
      for (final (expanded, embedDescription) in [
        (false, 'an inline embed'),
        (true, 'a block embed'),
      ]) {
        for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
          testWidgets(
            '${platform.name}: the end handle moves onto $embedDescription '
            'below it, and then to the line after the embed',
            (tester) async {
              debugDefaultTargetPlatformOverride = platform;
              try {
                final controller = await _pumpEditor(
                  tester,
                  documentJson,
                  embedBuilders: [_TallEmbedBuilder(expanded: expanded)],
                );
                final before = await _selectMiddleWord(tester, controller, 0);
                final embedRect = tester.getRect(
                  find.byKey(_TallEmbedBuilder.boxKey),
                );
                final embedOffset = _getLineStart(controller, 1);

                // To a quarter of the embed's height below its top.
                await tester.timedDragFrom(
                  _getSelectionHandleTouchArea(tester, isStart: false).center,
                  Offset(
                    0,
                    embedRect.top +
                        embedRect.height / 4 -
                        _getLineMiddleAtHandle(
                          tester,
                          controller,
                          isStart: false,
                        ).dy,
                  ),
                  const Duration(milliseconds: 500),
                );
                await tester.pumpAndSettle();

                expect(controller.selection.start, before.start);
                expect(
                  controller.selection.end,
                  inInclusiveRange(embedOffset, embedOffset + 1),
                );

                // From the embed to a quarter of a line below the middle of the
                // next line.
                final renderEditor = _getRenderEditor(tester);
                final nextLineStart = TextPosition(
                  offset: _getLineStart(controller, 2),
                );
                final nextLineMiddleY = renderEditor
                    .localToGlobal(
                      renderEditor.getLocalRectForCaret(nextLineStart).center,
                    )
                    .dy;
                await tester.timedDragFrom(
                  _getSelectionHandleTouchArea(tester, isStart: false).center,
                  Offset(
                    0,
                    nextLineMiddleY +
                        renderEditor.preferredLineHeight(nextLineStart) / 4 -
                        _getLineMiddleAtHandle(
                          tester,
                          controller,
                          isStart: false,
                        ).dy,
                  ),
                  const Duration(milliseconds: 500),
                );
                await tester.pumpAndSettle();

                expect(controller.selection.start, before.start);
                expect(_getLineIndex(controller, controller.selection.end), 2);
              } finally {
                debugDefaultTargetPlatformOverride = null;
              }
            },
          );

          testWidgets(
            '${platform.name}: the start handle moves onto $embedDescription '
            'above it',
            (tester) async {
              debugDefaultTargetPlatformOverride = platform;
              try {
                final controller = await _pumpEditor(
                  tester,
                  documentJson,
                  embedBuilders: [_TallEmbedBuilder(expanded: expanded)],
                );
                final before = await _selectMiddleWord(tester, controller, 2);
                final embedRect = tester.getRect(
                  find.byKey(_TallEmbedBuilder.boxKey),
                );
                final embedOffset = _getLineStart(controller, 1);

                // To a quarter of the embed's height above its bottom.
                await tester.timedDragFrom(
                  _getSelectionHandleTouchArea(tester, isStart: true).center,
                  Offset(
                    0,
                    embedRect.bottom -
                        embedRect.height / 4 -
                        _getLineMiddleAtHandle(
                          tester,
                          controller,
                          isStart: true,
                        ).dy,
                  ),
                  const Duration(milliseconds: 500),
                );
                await tester.pumpAndSettle();

                expect(controller.selection.end, before.end);
                expect(
                  controller.selection.start,
                  inInclusiveRange(embedOffset, embedOffset + 1),
                );
              } finally {
                debugDefaultTargetPlatformOverride = null;
              }
            },
          );
        }
      }
    },
  );

  group('Gestures in the touch area of a selection handle', () {
    // Long enough for the editor to scroll.
    final documentJson = [
      for (var i = 1; i <= 40; i++) {'insert': 'Line $i alpha bravo charlie\n'},
    ];
    const platforms = TargetPlatformVariant({
      TargetPlatform.android,
      TargetPlatform.iOS,
    });

    testWidgets('a drag down that starts just below the drawn handle moves '
        'the handle instead of scrolling the editor', (tester) async {
      final controller = await _pumpEditor(tester, documentJson);
      final before = await _selectMiddleWord(tester, controller, 4);
      final touchArea = _getSelectionHandleTouchArea(tester, isStart: false);
      await tester.timedDragFrom(
        Offset(touchArea.center.dx, touchArea.bottom - 3),
        const Offset(0, 60),
        const Duration(milliseconds: 500),
      );
      await tester.pumpAndSettle();

      expect(controller.selection.start, before.start);
      expect(
        _getLineIndex(controller, controller.selection.end - 1),
        greaterThan(4),
      );
    });

    testWidgets('a long press just below the drawn handle, followed by a '
        'drag, moves the handle instead of selecting a word', (tester) async {
      final controller = await _pumpEditor(tester, documentJson);
      final before = await _selectMiddleWord(tester, controller, 4);
      final touchArea = _getSelectionHandleTouchArea(tester, isStart: false);
      final gesture = await tester.startGesture(
        Offset(touchArea.center.dx, touchArea.bottom - 3),
      );
      // Longer than the delay after which the editor detects a long press.
      await tester.pump(const Duration(milliseconds: 800));
      for (var i = 0; i < 10; i++) {
        await gesture.moveBy(const Offset(10, 0));
        await tester.pump(const Duration(milliseconds: 30));
      }
      await gesture.up();
      await tester.pumpAndSettle();

      _expectDraggedEndMovedOnLine(controller, before, isStart: false, line: 4);
    });

    // "bravo" is selected. "alpha" and "charlie" are next to its handles.
    for (final (isStart, word) in [(false, 'charlie'), (true, 'alpha')]) {
      for (final gestureName in ['tap', 'double tap', 'long press']) {
        testWidgets('a $gestureName on "$word" in the touch area of the '
            "${isStart ? 'start' : 'end'} handle, on the selected line, is "
            'handled by the editor', (tester) async {
          final controller = await _pumpEditor(tester, documentJson);
          await _selectMiddleWord(tester, controller, 4);
          final renderEditor = _getRenderEditor(tester);
          final text = controller.document.toPlainText();
          final wordStart = text.indexOf(word, _getLineStart(controller, 4));
          // A point a quarter of the way into the letter of `word` that is
          // nearest to the selection, so that it is inside the word and not
          // on its edge. Vertically, it is in the middle of the line.
          final letterOffset = isStart
              ? wordStart + word.length - 1
              : wordStart;
          final [left, right] = renderEditor.getEndpointsForSelection(
            TextSelection(
              baseOffset: letterOffset,
              extentOffset: letterOffset + 1,
            ),
          );
          final lineHeight = renderEditor.preferredLineHeight(
            TextPosition(offset: letterOffset),
          );
          final gesturePoint = renderEditor.localToGlobal(
            Offset(
              left.point.dx + (right.point.dx - left.point.dx) / 4,
              left.point.dy - lineHeight / 2,
            ),
          );
          expect(
            _getSelectionHandleTouchArea(
              tester,
              isStart: isStart,
            ).contains(gesturePoint),
            isTrue,
          );

          switch (gestureName) {
            case 'tap':
              await tester.tapAt(gesturePoint);
            case 'double tap':
              await tester.tapAt(gesturePoint);
              await tester.pump(const Duration(milliseconds: 50));
              await tester.tapAt(gesturePoint);
            default:
              await tester.longPressAt(gesturePoint);
          }
          await tester.pumpAndSettle();

          final selection = controller.selection;
          if (gestureName == 'tap') {
            expect(selection.isCollapsed, isTrue);
            expect(
              selection.start,
              inInclusiveRange(wordStart, wordStart + word.length),
            );
          } else {
            expect(
              (selection.start, selection.end),
              (wordStart, wordStart + word.length),
            );
          }
        });
      }
    }

    testWidgets('a stylus drags a selection handle as a finger does, and the '
        'handles stay', (tester) async {
      final controller = await _pumpEditor(tester, documentJson);
      final before = await _selectMiddleWord(tester, controller, 4);
      final gesture = await _beginDraggingHandle(
        tester,
        isStart: false,
        kind: PointerDeviceKind.stylus,
      );

      _expectDraggedEndMovedOnLine(controller, before, isStart: false, line: 4);
      // `_getSelectionHandleTouchArea` also checks that both handles are
      // still shown.
      _getSelectionHandleTouchArea(tester, isStart: false);
      await gesture.up();
    }, variant: platforms);

    testWidgets('a touch on a selection handle is not a tap outside the '
        'editor', (tester) async {
      var tapsOutside = 0;
      final controller = await _pumpEditor(
        tester,
        documentJson,
        onTapOutside: (_, _) => tapsOutside++,
      );
      await _selectMiddleWord(tester, controller, 4);
      final gesture = await _beginDraggingHandle(tester, isStart: false);
      await gesture.up();
      await tester.pumpAndSettle();

      expect(tapsOutside, 0);
    }, variant: platforms);
  });

  group('The magnifier shows the line that is being selected', () {
    const documentJson = [
      {
        'insert':
            'First line alpha bravo charlie\nSecond line delta echo foxtrot\n'
            '\nFourth line golf hotel india\n',
      },
    ];
    const platforms = TargetPlatformVariant({
      TargetPlatform.android,
      TargetPlatform.iOS,
    });

    testWidgets(
      'dragging a handle magnifies the middle of its line, wherever the handle '
      'is touched',
      (tester) async {
        for (final isStart in [true, false]) {
          for (final heightFraction in [0.05, 0.5, 0.95]) {
            final reason =
                '${isStart ? 'start' : 'end'} handle touched at '
                '$heightFraction of the height of its touch area';
            final magnifierPoints = <Offset>[];
            final controller = await _pumpEditor(
              tester,
              documentJson,
              quillMagnifierBuilder: _createRecordingMagnifierBuilder(
                magnifierPoints,
              ),
            );
            await _selectMiddleWord(tester, controller, 1);
            final gesture = await _beginDraggingHandle(
              tester,
              isStart: isStart,
              heightFraction: heightFraction,
            );

            expect(magnifierPoints, isNotEmpty, reason: reason);
            expect(
              magnifierPoints.last.dy,
              moreOrLessEquals(
                _getLineMiddleY(tester, controller, 1),
                epsilon: 0.5,
              ),
              reason: reason,
            );
            final lineEnds = _getLineEnds(tester, controller, 1);
            expect(
              magnifierPoints.last.dx,
              inInclusiveRange(lineEnds.left, lineEnds.right),
              reason: reason,
            );

            await gesture.up();
            await tester.pumpAndSettle();
            expect(find.byType(QuillMagnifier), findsNothing, reason: reason);
          }
        }
      },
      variant: platforms,
    );

    testWidgets(
      'the magnifier follows the end of the selection to the next line',
      (tester) async {
        final magnifierPoints = <Offset>[];
        final controller = await _pumpEditor(
          tester,
          documentJson,
          quillMagnifierBuilder: _createRecordingMagnifierBuilder(
            magnifierPoints,
          ),
        );
        await _selectMiddleWord(tester, controller, 0);
        final gesture = await _beginDraggingHandle(tester, isStart: false);
        final distanceToNextLine =
            _getLineMiddleY(tester, controller, 1) -
            _getLineMiddleY(tester, controller, 0);
        await gesture.moveBy(Offset(0, 1.25 * distanceToNextLine));
        await tester.pump(const Duration(milliseconds: 16));

        expect(_getLineIndex(controller, controller.selection.end - 1), 1);
        expect(
          magnifierPoints.last.dy,
          moreOrLessEquals(
            _getLineMiddleY(tester, controller, 1),
            epsilon: 0.5,
          ),
        );
        await gesture.up();
      },
      variant: platforms,
    );

    testWidgets(
      'a drag after a long press magnifies the line under the finger, '
      'between the ends of that line',
      (tester) async {
        final magnifierPoints = <Offset>[];
        final controller = await _pumpEditor(
          tester,
          documentJson,
          quillMagnifierBuilder: _createRecordingMagnifierBuilder(
            magnifierPoints,
          ),
        );
        final longPressPoint = Offset(
          _getLineEnds(tester, controller, 0).left + 50,
          _getLineMiddleY(tester, controller, 0),
        );
        // A point slightly below the middle of the next line, to the right of
        // the end of its text.
        final pointAfterDrag = Offset(
          longPressPoint.dx + 600,
          _getLineMiddleY(tester, controller, 1) + 5,
        );
        final gesture = await tester.startGesture(longPressPoint);
        // Longer than the delay after which the editor detects a long press.
        await tester.pump(const Duration(milliseconds: 600));
        for (var i = 1; i <= 4; i++) {
          await gesture.moveTo(
            Offset.lerp(longPressPoint, pointAfterDrag, i / 4)!,
          );
          await tester.pump(const Duration(milliseconds: 16));
        }

        expect(
          magnifierPoints.last.dy,
          moreOrLessEquals(
            _getLineMiddleY(tester, controller, 1),
            epsilon: 0.5,
          ),
        );
        expect(
          magnifierPoints.last.dx,
          moreOrLessEquals(
            _getLineEnds(tester, controller, 1).right,
            epsilon: 0.5,
          ),
        );
        await gesture.up();
        await tester.pumpAndSettle();
      },
      variant: platforms,
    );

    testWidgets('on the first line, the magnifier stays inside the screen and '
        'still magnifies that line', (tester) async {
      final magnifierPoints = <Offset>[];
      final controller = await _pumpEditor(
        tester,
        documentJson,
        quillMagnifierBuilder: _createRecordingMagnifierBuilder(
          magnifierPoints,
        ),
      );
      await _selectMiddleWord(tester, controller, 0);
      final gesture = await _beginDraggingHandle(tester, isStart: false);

      final magnifier = find.byType(RawMagnifier);
      final magnifierRect = tester.getRect(magnifier);
      final screenRect =
          Offset.zero & tester.view.physicalSize / tester.view.devicePixelRatio;
      expect(
        magnifierRect.left >= screenRect.left &&
            magnifierRect.top >= screenRect.top &&
            magnifierRect.right <= screenRect.right &&
            magnifierRect.bottom <= screenRect.bottom,
        isTrue,
        reason: '$magnifierRect is not inside $screenRect',
      );
      expect(
        magnifierPoints.last.dy,
        moreOrLessEquals(_getLineMiddleY(tester, controller, 0), epsilon: 0.5),
      );
      expect(
        magnifierRect.center +
            tester.widget<RawMagnifier>(magnifier).focalPointOffset,
        offsetMoreOrLessEquals(magnifierPoints.last, epsilon: 0.5),
      );
      await gesture.up();
    }, variant: platforms);

    testWidgets('the magnifier stays inside a root overlay that is smaller '
        'than the screen, and still magnifies the selected line', (
      tester,
    ) async {
      final magnifierPoints = <Offset>[];
      final controller = await _pumpEditor(
        tester,
        [
          {'insert': 'alpha bravo charlie\n'},
        ],
        quillMagnifierBuilder: _createRecordingMagnifierBuilder(
          magnifierPoints,
        ),
        // So narrow that each word is on a line of its own, which ends near
        // the right edge of the overlay.
        appBuilder: (context, child) => Align(
          alignment: Alignment.topLeft,
          child: SizedBox(width: 150, height: 400, child: child),
        ),
      );
      await _selectMiddleWord(tester, controller, 0);
      final gesture = await _beginDraggingHandle(tester, isStart: false);

      final overlayRect = tester.getRect(find.byType(Overlay).first);
      final magnifier = find.byType(RawMagnifier);
      final magnifierRect = tester.getRect(magnifier);
      expect(
        magnifierRect.left >= overlayRect.left &&
            magnifierRect.top >= overlayRect.top &&
            magnifierRect.right <= overlayRect.right &&
            magnifierRect.bottom <= overlayRect.bottom,
        isTrue,
        reason: '$magnifierRect is not inside $overlayRect',
      );
      expect(
        magnifierRect.center +
            tester.widget<RawMagnifier>(magnifier).focalPointOffset,
        offsetMoreOrLessEquals(magnifierPoints.last, epsilon: 0.5),
      );
      await gesture.up();
    }, variant: platforms);

    testWidgets('dragging onto an empty line magnifies it', (tester) async {
      final magnifierPoints = <Offset>[];
      final controller = await _pumpEditor(
        tester,
        documentJson,
        quillMagnifierBuilder: _createRecordingMagnifierBuilder(
          magnifierPoints,
        ),
      );
      await _selectMiddleWord(tester, controller, 1);
      final gesture = await _beginDraggingHandle(tester, isStart: false);
      final distanceToNextLine =
          _getLineMiddleY(tester, controller, 2) -
          _getLineMiddleY(tester, controller, 1);
      await gesture.moveBy(Offset(0, 1.25 * distanceToNextLine));
      await tester.pump(const Duration(milliseconds: 16));

      expect(tester.takeException(), isNull);
      expect(controller.selection.end, _getLineStart(controller, 2));
      expect(
        magnifierPoints.last.dy,
        moreOrLessEquals(_getLineMiddleY(tester, controller, 2), epsilon: 0.5),
      );
      await gesture.up();
    }, variant: platforms);

    testWidgets(
      'on a line with text in both directions, the magnifier follows the '
      'handle over the text in the other direction',
      (tester) async {
        const lineText = 'abc defg אבגד הוזח';
        // A paragraph, and an item of a list. The editor shows a list as a
        // block of lines.
        for (final lineAttributes in [
          null,
          {'list': 'bullet'},
        ]) {
          final reason = lineAttributes == null ? 'paragraph' : 'list item';
          final magnifierPoints = <Offset>[];
          final controller = await _pumpEditor(
            tester,
            [
              {'insert': lineText},
              {
                'insert': '\n',
                if (lineAttributes != null) 'attributes': lineAttributes,
              },
            ],
            quillMagnifierBuilder: _createRecordingMagnifierBuilder(
              magnifierPoints,
            ),
          );
          await _selectMiddleWord(tester, controller, 0);
          // The middle of the Hebrew text, between its left and right ends.
          // The ends are measured from the carets between its letters.
          final hebrewStart = lineText.indexOf('א');
          final hebrewCaretXs = [
            for (var offset = hebrewStart; offset <= lineText.length; offset++)
              _getCaretCenter(tester, offset).dx,
          ];
          final hebrewMiddleX =
              (hebrewCaretXs.reduce(math.min) +
                  hebrewCaretXs.reduce(math.max)) /
              2;
          // A dragged end moves as far as the finger, from the middle of its
          // line at the handle.
          final distanceToHebrewMiddle =
              hebrewMiddleX -
              _getLineMiddleAtHandle(tester, controller, isStart: false).dx;
          final gesture = await tester.startGesture(
            _getSelectionHandleTouchArea(tester, isStart: false).center,
          );
          for (var i = 0; i < 5; i++) {
            await gesture.moveBy(Offset(distanceToHebrewMiddle / 5, 0));
            await tester.pump(const Duration(milliseconds: 16));
          }

          expect(
            controller.selection.end,
            greaterThan(hebrewStart),
            reason: reason,
          );
          expect(
            magnifierPoints.last.dx,
            moreOrLessEquals(hebrewMiddleX, epsilon: 0.5),
            reason: reason,
          );
          await gesture.up();
          await tester.pumpAndSettle();
        }
      },
      variant: platforms,
    );

    testWidgets('the magnifier is hidden while the selected line is outside '
        'the visible part of the editor', (tester) async {
      final controller = await _pumpEditor(
        tester,
        [
          {'insert': 'alpha bravo charlie\n'},
          {
            'insert': {_TallEmbedBuilder.type: ''},
          },
          {'insert': '\ndelta echo foxtrot\n'},
        ],
        embedBuilders: [const _TallEmbedBuilder(expanded: false)],
        quillMagnifierBuilder: defaultQuillMagnifierBuilder,
        editorHeight: 150,
      );
      await _selectMiddleWord(tester, controller, 0);
      final gesture = await _beginDraggingHandle(tester, isStart: false);
      expect(find.byType(QuillMagnifier), findsOneWidget);

      // To a quarter of the embed's height below its top. The caret of the
      // embed's line is at the bottom of that line, which is below the visible
      // part of the editor.
      final embedRect = tester.getRect(find.byKey(_TallEmbedBuilder.boxKey));
      await gesture.moveBy(
        Offset(
          0,
          embedRect.top +
              embedRect.height / 4 -
              _getLineMiddleAtHandle(tester, controller, isStart: false).dy,
        ),
      );
      await tester.pump();

      expect(
        controller.selection.end,
        inInclusiveRange(
          _getLineStart(controller, 1),
          _getLineStart(controller, 1) + 1,
        ),
      );
      expect(find.byType(QuillMagnifier), findsNothing);
      await gesture.up();
    }, variant: platforms);

    testWidgets(
      'the magnifier is hidden while the selected line is scrolled out of view '
      'by a scroll view around an editor that does not scroll itself',
      (tester) async {
        final magnifierPoints = <Offset>[];
        final outerScrollController = ScrollController();
        addTearDown(outerScrollController.dispose);
        final controller = await _pumpEditor(
          tester,
          [
            {
              'insert':
                  '${[for (var i = 1; i <= 40; i++) 'Line $i alpha bravo'].join('\n')}\n',
            },
          ],
          quillMagnifierBuilder: _createRecordingMagnifierBuilder(
            magnifierPoints,
          ),
          withAppBar: true,
          outerScrollController: outerScrollController,
        );
        outerScrollController.jumpTo(200);
        await tester.pumpAndSettle();
        // The first line that is fully visible below the app bar.
        final scrollViewTop = tester
            .getRect(find.byType(SingleChildScrollView))
            .top;
        final lineHeight = _getRenderEditor(
          tester,
        ).preferredLineHeight(const TextPosition(offset: 0));
        var line = 0;
        while (_getLineMiddleY(tester, controller, line) <
            scrollViewTop + lineHeight) {
          line++;
        }
        await _selectMiddleWord(tester, controller, line);
        final gesture = await _beginDraggingHandle(tester, isStart: true);
        expect(find.byType(QuillMagnifier), findsOneWidget);

        // Up, over the app bar. The lines there are scrolled out of view.
        for (var i = 0; i < 20; i++) {
          await gesture.moveBy(const Offset(0, -4));
          await tester.pump(const Duration(milliseconds: 16));
        }

        expect(
          controller.selection.start,
          lessThan(_getLineStart(controller, line)),
        );
        expect(
          magnifierPoints.where((point) => point.dy < scrollViewTop),
          isEmpty,
        );
        await gesture.up();
        await tester.pumpAndSettle();
      },
      variant: platforms,
    );

    testWidgets('the magnifier is removed together with the editor', (
      tester,
    ) async {
      final controller = await _pumpEditor(
        tester,
        documentJson,
        quillMagnifierBuilder: defaultQuillMagnifierBuilder,
      );
      await _selectMiddleWord(tester, controller, 1);
      final gesture = await _beginDraggingHandle(tester, isStart: false);
      expect(find.byType(QuillMagnifier), findsOneWidget);

      // The same app, but without the editor.
      await tester.pumpWidget(QuillTestApp.withScaffold(const SizedBox()));
      await tester.pump();

      expect(find.byType(QuillMagnifier), findsNothing);
      expect(tester.takeException(), isNull);
      await gesture.up();
    }, variant: platforms);

    testWidgets('the magnifier is shown above an app bar, not inside the '
        'editor', (tester) async {
      final controller = await _pumpEditor(
        tester,
        documentJson,
        quillMagnifierBuilder: defaultQuillMagnifierBuilder,
        withAppBar: true,
      );
      await _selectMiddleWord(tester, controller, 0);
      final gesture = await _beginDraggingHandle(tester, isStart: false);

      expect(find.byType(QuillMagnifier), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(QuillEditor),
          matching: find.byType(QuillMagnifier),
        ),
        findsNothing,
      );
      expect(
        tester.getRect(find.byType(RawMagnifier)).top,
        lessThan(tester.getRect(find.byType(AppBar)).bottom),
      );
      await gesture.up();
    }, variant: platforms);

    testWidgets('the magnifier is removed when a mouse drag ends', (
      tester,
    ) async {
      final controller = await _pumpEditor(
        tester,
        documentJson,
        quillMagnifierBuilder: defaultQuillMagnifierBuilder,
      );
      final gesture = await tester.startGesture(
        Offset(
          _getLineEnds(tester, controller, 0).left + 2,
          _getLineMiddleY(tester, controller, 0),
        ),
        kind: PointerDeviceKind.mouse,
      );
      for (var i = 0; i < 10; i++) {
        await gesture.moveBy(const Offset(15, 0));
        await tester.pump(const Duration(milliseconds: 30));
      }
      // The editor handles mouse drag updates after a short delay. Wait until
      // that delay has passed.
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(QuillMagnifier), findsOneWidget);

      await gesture.up();
      await tester.pumpAndSettle();

      expect(find.byType(QuillMagnifier), findsNothing);
    }, variant: platforms);
  });

  group('Selection handles hide outside the visible part of the editor', () {
    testWidgets('when the line of a handle scrolls below the editor', (
      tester,
    ) async {
      final (:controller, :scrollController) = await _pumpEditorWithMenu(
        tester,
        _createLinesJson(100),
      );
      scrollController.jumpTo(800);
      await tester.pumpAndSettle();
      final editorRect = tester.getRect(find.byType(QuillEditor));
      // The last line whose middle is at least 30 px above the bottom of the
      // editor.
      final line =
          _getFirstLineBelow(tester, controller, editorRect.bottom - 30) - 1;
      await _longPressWord(tester, controller, line: line);
      expect(_getSelectionHandleState(tester, isStart: false).opacity, 1);

      scrollController.jumpTo(800 - 80);
      await tester.pumpAndSettle();

      expect(_getRenderEditor(tester).selectionEndInViewport.value, isFalse);
      expect(_getSelectionHandleState(tester, isStart: false).opacity, 0);
    });

    testWidgets(
      'and then do not take the taps on the widgets below the editor',
      (tester) async {
        var barTapCount = 0;
        final (:controller, :scrollController) = await _pumpEditorWithMenu(
          tester,
          _createLinesJson(100),
          isBarBelow: true,
          onBarTap: () => barTapCount++,
        );
        scrollController.jumpTo(800);
        await tester.pumpAndSettle();
        final editorRect = tester.getRect(find.byType(QuillEditor));
        // The last line whose middle is at least 30 px above the bottom of the
        // editor.
        final line =
            _getFirstLineBelow(tester, controller, editorRect.bottom - 30) - 1;
        await _longPressWord(tester, controller, line: line);
        final handleCenterX = _getSelectionHandleState(
          tester,
          isStart: true,
        ).drawnRect.center.dx;
        scrollController.jumpTo(800 - 80);
        await tester.pumpAndSettle();
        expect(
          _getRenderEditor(tester).selectionStartInViewport.value,
          isFalse,
        );

        // The place where a handle at the bottom edge of the editor would
        // receive touches.
        await tester.tapAt(Offset(handleCenterX, editorRect.bottom + 10));
        await tester.pumpAndSettle();

        expect(barTapCount, 1);
      },
    );

    for (final (platform, isBarBelow) in [
      (TargetPlatform.android, false),
      (TargetPlatform.iOS, false),
      (TargetPlatform.android, true),
    ]) {
      testWidgets(
        'and are not drawn over the bar ${isBarBelow ? 'below' : 'above'} the '
        'editor during a fast scroll',
        (tester) async {
          final (:controller, :scrollController) = await _pumpEditorWithMenu(
            tester,
            _createLinesJson(100),
            isBarBelow: isBarBelow,
          );
          if (isBarBelow) {
            scrollController.jumpTo(800);
            await tester.pumpAndSettle();
          }
          final editorRect = tester.getRect(find.byType(QuillEditor));
          // A line whose middle is at least 30 px from the edge. The scroll
          // moves the line out through that edge.
          final line = isBarBelow
              ? _getFirstLineBelow(tester, controller, editorRect.bottom - 30) -
                    1
              : _getFirstLineBelow(tester, controller, editorRect.top + 30);
          await _selectWord(tester, controller, line: line);
          final lineText = find
              .descendant(
                of: find.byType(QuillEditor),
                matching: find.byType(RichText),
              )
              .at(line);
          final barRect = tester.getRect(find.byWidget(_toolbarRow));

          // 48 px in each frame of 16 ms is the speed of a fast fling.
          for (var frame = 0; frame < 10; frame++) {
            scrollController.jumpTo(
              scrollController.offset + (isBarBelow ? -48 : 48),
            );
            await tester.pump(const Duration(milliseconds: 16));
            final lineTop = tester.getRect(lineText).top;
            if (lineTop >= editorRect.top && lineTop <= editorRect.bottom) {
              continue;
            }
            for (final isStart in [true, false]) {
              final handle = _getSelectionHandleState(tester, isStart: isStart);
              expect(
                handle.isShown &&
                    handle.opacity > 0 &&
                    handle.drawnRect.overlaps(barRect),
                isFalse,
                reason: 'frame $frame',
              );
            }
          }
        },
        variant: TargetPlatformVariant.only(platform),
      );
    }

    // An item of a ListView is a repaint boundary. The list therefore does not
    // paint the editor again when it scrolls.
    for (final isListView in [false, true]) {
      testWidgets(
        'when a ${isListView ? 'ListView' : 'SingleChildScrollView'} around '
        'the editor moves their line out of view',
        (tester) async {
          final outerScrollController = ScrollController();
          addTearDown(outerScrollController.dispose);
          final (:controller, scrollController: _) = await _pumpEditorWithMenu(
            tester,
            _createLinesJson(100),
            outerScrollController: outerScrollController,
            isInListView: isListView,
          );
          outerScrollController.jumpTo(400);
          await tester.pumpAndSettle();
          final viewportTop = tester.getRect(find.byType(Scrollable)).top;
          // The first line whose middle is at least 30 px below the top of the
          // scroll view.
          final line = _getFirstLineBelow(tester, controller, viewportTop + 30);
          await _longPressWord(tester, controller, line: line);
          expect(_getSelectionHandleState(tester, isStart: true).opacity, 1);

          outerScrollController.jumpTo(400 + 80);
          await tester.pumpAndSettle();

          expect(
            _getRenderEditor(tester).selectionStartInViewport.value,
            isFalse,
          );
          expect(_getSelectionHandleState(tester, isStart: true).opacity, 0);
        },
      );
    }
  });

  testWidgets(
    'Selection handles hide when a pinned app bar covers their line',
    (tester) async {
      final outerScrollController = ScrollController();
      addTearDown(outerScrollController.dispose);
      final (:controller, scrollController: _) =
          await _pumpEditorUnderPinnedAppBar(tester, outerScrollController);
      await _longPressWord(tester, controller, line: 3);
      expect(_getSelectionHandleState(tester, isStart: true).opacity, 1);

      // Scrolls the middle of the line to 30 px below the top of the screen.
      // There, the line is under the app bar. The app bar stays 56 px tall.
      outerScrollController.jumpTo(
        _getCaretCenter(tester, controller.selection.start).dy - 30,
      );
      await tester.pumpAndSettle();
      expect(
        tester.getRect(find.byType(AppBar)).bottom,
        greaterThan(_getCaretCenter(tester, controller.selection.start).dy),
      );

      expect(_getRenderEditor(tester).selectionStartInViewport.value, isFalse);
      expect(_getSelectionHandleState(tester, isStart: true).opacity, 0);
    },
  );

  for (final (name, scrollDirection, reverse) in [
    ('at the bottom of a reversed scroll view', Axis.vertical, true),
    ('at the left of a horizontal scroll view', Axis.horizontal, false),
  ]) {
    testWidgets('Selection handles hide when a pinned header $name covers '
        'their line', (tester) async {
      final outerScrollController = ScrollController();
      addTearDown(outerScrollController.dispose);
      final isHorizontal = scrollDirection == Axis.horizontal;
      final (:controller, scrollController: _) = await _pumpEditorInScreen(
        tester,
        _createLinesJson(30),
        config: const QuillEditorConfig(
          padding: EdgeInsets.all(16),
          scrollable: false,
        ),
        buildScreen: (editor) => Scaffold(
          body: CustomScrollView(
            controller: outerScrollController,
            scrollDirection: scrollDirection,
            reverse: reverse,
            slivers: [
              SliverPersistentHeader(
                pinned: true,
                delegate: _PinnedHeaderDelegate(),
              ),
              SliverToBoxAdapter(
                child: isHorizontal
                    ? SizedBox(width: 700, child: editor)
                    : editor,
              ),
              const SliverToBoxAdapter(
                child: SizedBox(height: 2000, width: 2000),
              ),
            ],
          ),
        ),
      );
      final headerFinder = find.descendant(
        of: find.byType(SliverPersistentHeader),
        matching: find.byType(ColoredBox),
      );
      final line = isHorizontal
          ? 4
          : _getFirstLineBelow(tester, controller, 300);
      await _longPressWord(tester, controller, line: line);
      final renderEditor = _getRenderEditor(tester);
      expect(renderEditor.selectionStartInViewport.value, isTrue);

      // Moves the middle of the word 20 px into the header.
      final wordMiddle = _getCaretCenter(tester, controller.selection.start);
      final headerRect = tester.getRect(headerFinder);
      outerScrollController.jumpTo(
        isHorizontal
            ? wordMiddle.dx - (headerRect.right - 20)
            : headerRect.top + 20 - wordMiddle.dy,
      );
      await tester.pumpAndSettle();

      expect(
        headerRect.contains(
          _getCaretCenter(tester, controller.selection.start),
        ),
        isTrue,
      );
      expect(renderEditor.selectionStartInViewport.value, isFalse);
    });
  }

  testWidgets(
    'Selection handles hide at the edge that a pinned header covers when the '
    'header is in the part of a scroll view that grows upward',
    (tester) async {
      final outerScrollController = ScrollController();
      addTearDown(outerScrollController.dispose);
      final centerKey = UniqueKey();
      final (:controller, scrollController: _) = await _pumpEditorInScreen(
        tester,
        _createLinesJson(60),
        config: const QuillEditorConfig(
          padding: EdgeInsets.all(16),
          scrollable: false,
        ),
        buildScreen: (editor) => Scaffold(
          body: CustomScrollView(
            controller: outerScrollController,
            center: centerKey,
            anchor: 0.9,
            slivers: [
              SliverToBoxAdapter(child: editor),
              SliverPersistentHeader(
                pinned: true,
                delegate: _PinnedHeaderDelegate(),
              ),
              SliverToBoxAdapter(
                key: centerKey,
                child: const SizedBox(height: 2000),
              ),
            ],
          ),
        ),
      );
      // The header moves to the bottom of the screen and stays there.
      outerScrollController.jumpTo(-100);
      await tester.pumpAndSettle();
      final headerRect = tester.getRect(find.byType(ColoredBox).last);

      await _longPressWord(
        tester,
        controller,
        line: _getFirstLineBelow(tester, controller, 30),
      );
      // A line near the top of the screen, far from the header.
      expect(_getRenderEditor(tester).selectionStartInViewport.value, isTrue);

      await _longPressWord(
        tester,
        controller,
        line: _getFirstLineBelow(tester, controller, headerRect.top - 60),
      );
      expect(_getRenderEditor(tester).selectionStartInViewport.value, isTrue);
      // Moves the selected line under the header.
      outerScrollController.jumpTo(-100 - 80);
      await tester.pumpAndSettle();
      expect(
        headerRect.contains(
          _getCaretCenter(tester, controller.selection.start),
        ),
        isTrue,
      );
      expect(_getRenderEditor(tester).selectionStartInViewport.value, isFalse);
    },
  );

  testWidgets(
    'Selection handles hide when a pinned app bar starts to cover their line',
    (tester) async {
      final outerScrollController = ScrollController();
      addTearDown(outerScrollController.dispose);
      final (
        :controller,
        scrollController: _,
      ) = await _pumpEditorUnderSmallPinnedAppBar(
        tester,
        outerScrollController,
      );
      await _longPressWord(tester, controller, line: 0);
      expect(_getSelectionHandleState(tester, isStart: true).isShown, isTrue);

      // Moves the middle of the word 5 px under the bottom of the app bar. The
      // list has then scrolled by less than the height of the app bar.
      final appBarBottom = tester.getRect(find.byType(AppBar)).bottom;
      outerScrollController.jumpTo(
        _getCaretCenter(tester, controller.selection.start).dy -
            (appBarBottom - 5),
      );
      await tester.pumpAndSettle();
      expect(outerScrollController.offset, lessThan(appBarBottom));
      expect(
        _getCaretCenter(tester, controller.selection.start).dy,
        lessThan(appBarBottom),
      );

      expect(_getRenderEditor(tester).selectionStartInViewport.value, isFalse);
      expect(_getSelectionHandleState(tester, isStart: true).isShown, isFalse);
    },
  );

  testWidgets(
    'Selection handles hide when a pinned header in a SliverMainAxisGroup '
    'covers their line',
    (tester) async {
      final outerScrollController = ScrollController();
      addTearDown(outerScrollController.dispose);
      final (:controller, scrollController: _) = await _pumpEditorInSliverGroup(
        tester,
        outerScrollController,
      );
      await _longPressWord(
        tester,
        controller,
        line: _getFirstLineBelow(tester, controller, 300),
      );
      expect(_getSelectionHandleState(tester, isStart: true).isShown, isTrue);

      // Moves the middle of the word 20 px into the header. The header stays at
      // the top of the screen.
      final headerHeight = tester
          .getRect(
            find.descendant(
              of: find.byType(SliverPersistentHeader),
              matching: find.byType(ColoredBox),
            ),
          )
          .height;
      outerScrollController.jumpTo(
        _getCaretCenter(tester, controller.selection.start).dy -
            (headerHeight - 20),
      );
      await tester.pumpAndSettle();
      expect(
        tester
            .getRect(
              find.descendant(
                of: find.byType(SliverPersistentHeader),
                matching: find.byType(ColoredBox),
              ),
            )
            .contains(_getCaretCenter(tester, controller.selection.start)),
        isTrue,
      );

      expect(_getRenderEditor(tester).selectionStartInViewport.value, isFalse);
      expect(_getSelectionHandleState(tester, isStart: true).isShown, isFalse);
    },
  );

  testWidgets(
    'Selection handles stay shown in an editor inside a pinned header below '
    'another pinned header',
    (tester) async {
      final outerScrollController = ScrollController();
      addTearDown(outerScrollController.dispose);
      final (:controller, scrollController: _) =
          await _pumpEditorInPinnedHeader(tester, outerScrollController);
      await _longPressWord(tester, controller, line: 0);
      expect(_getSelectionHandleState(tester, isStart: true).isShown, isTrue);

      // Both headers stay at the top of the screen. The word stays below the
      // app bar.
      outerScrollController.jumpTo(500);
      await tester.pumpAndSettle();
      expect(
        _getCaretCenter(tester, controller.selection.start).dy,
        greaterThan(tester.getRect(find.byType(AppBar)).bottom),
      );

      expect(_getRenderEditor(tester).selectionStartInViewport.value, isTrue);
      expect(_getSelectionHandleState(tester, isStart: true).isShown, isTrue);
    },
  );

  testWidgets(
    'Selection handles stay shown in a horizontal scroll view with a pinned '
    'header inside a vertical scroll view',
    (tester) async {
      final innerScrollController = ScrollController();
      addTearDown(innerScrollController.dispose);
      final (
        :controller,
        scrollController: _,
      ) = await _pumpEditorInHorizontalScrollView(
        tester,
        innerScrollController,
      );
      await _longPressWord(tester, controller, line: 0);
      expect(_getSelectionHandleState(tester, isStart: true).isShown, isTrue);

      // The horizontal scroll view moves under its header. The header then
      // covers the left part of the scroll view. The word is not in that part.
      innerScrollController.jumpTo(30);
      await tester.pumpAndSettle();
      expect(
        _getCaretCenter(tester, controller.selection.start).dx,
        greaterThan(
          tester
              .getRect(
                find.descendant(
                  of: find.byType(SliverPersistentHeader),
                  matching: find.byType(ColoredBox),
                ),
              )
              .right,
        ),
      );

      expect(_getRenderEditor(tester).selectionStartInViewport.value, isTrue);
      expect(_getSelectionHandleState(tester, isStart: true).isShown, isTrue);
    },
  );

  group('The menu of a caret stays until the caret or the text changes', () {
    testWidgets('when the editor updates its overlay without a change', (
      tester,
    ) async {
      final (:controller, scrollController: _) = await _pumpEditorWithMenu(
        tester,
        const [
          {'insert': '\n'},
        ],
        placeholder: 'Start writing your notes',
      );
      await tester.longPressAt(_getCaretCenter(tester, 0));
      await tester.pumpAndSettle();
      expect(find.byType(AdaptiveTextSelectionToolbar), findsOneWidget);

      // On a phone, the keyboard that appears after the long press makes the
      // editor update its overlay. A notification of the controller without a
      // change does the same.
      controller.updateSelection(controller.selection, ChangeSource.local);
      await tester.pumpAndSettle();
      expect(find.byType(AdaptiveTextSelectionToolbar), findsOneWidget);

      controller.replaceText(
        0,
        0,
        'a',
        const TextSelection.collapsed(offset: 1),
      );
      await tester.pumpAndSettle();
      expect(find.byType(AdaptiveTextSelectionToolbar), findsNothing);
    });

    testWidgets(
      'when a long press on an empty editor moves a little before it ends',
      (tester) async {
        await _pumpEditorWithMenu(tester, const [
          {'insert': '\n'},
        ], placeholder: 'Start writing your notes');
        // A point on the second word of the placeholder.
        final gesture = await tester.startGesture(
          _getCaretCenter(tester, 0) + const Offset(60, 0),
        );
        await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
        await gesture.moveBy(const Offset(2, 0));
        await tester.pump();
        // The last move comes in the same frame as the end of the long press.
        await gesture.moveBy(const Offset(2, 0));
        await gesture.up();
        await tester.pumpAndSettle();

        expect(find.byType(AdaptiveTextSelectionToolbar), findsOneWidget);
      },
    );
    testWidgets('and closes when a format is chosen for the next text', (
      tester,
    ) async {
      final (:controller, scrollController: _) = await _pumpEditorWithMenu(
        tester,
        _createLinesJson(3),
      );
      final lineEnd = controller.document.toPlainText().indexOf('\n');
      // A point to the right of the end of the first line. A long press there
      // leaves only the caret.
      await tester.longPressAt(
        Offset(
          tester.getRect(find.byType(QuillEditor)).right - 30,
          _getCaretCenter(tester, lineEnd).dy,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(AdaptiveTextSelectionToolbar), findsOneWidget);

      // What a format button of a toolbar does.
      controller.formatSelection(Attribute.bold);
      await tester.pumpAndSettle();

      expect(find.byType(AdaptiveTextSelectionToolbar), findsNothing);
    });

    testWidgets('and moves with its caret when a line above it gets taller', (
      tester,
    ) async {
      final (:controller, scrollController: _) = await _pumpEditorWithMenu(
        tester,
        _createLinesJson(3),
      );
      final lineEnd = controller.document.toPlainText().indexOf(
        '\n',
        _getLineStart(controller, 1),
      );
      // A point to the right of the end of the second line. A long press there
      // leaves only the caret.
      await tester.longPressAt(
        Offset(
          tester.getRect(find.byType(QuillEditor)).right - 30,
          _getCaretCenter(tester, lineEnd).dy,
        ),
      );
      await tester.pumpAndSettle();
      expect(
        (controller.selection.isCollapsed, controller.selection.extentOffset),
        (true, lineEnd),
      );
      final menuRectBefore = _getMenuRect(tester);

      // A change from another user. It does not choose a style for the next
      // text.
      controller.compose(
        Delta()
          ..retain(controller.document.toPlainText().indexOf('\n'))
          ..retain(1, Attribute.h1.toJson()),
        controller.selection,
        ChangeSource.remote,
      );
      await tester.pumpAndSettle();
      final keptMenuRect = _getMenuRect(tester);
      // The menu as it is placed when it is shown again.
      tester.state<QuillRawEditorState>(find.byType(QuillRawEditor))
        ..hideToolbar(false)
        ..showToolbar();
      await tester.pumpAndSettle();

      expect(keptMenuRect, isNot(menuRectBefore));
      expect(keptMenuRect, _getMenuRect(tester));
    });
  });

  testWidgets('The menu moves with its text when the layout moves the editor', (
    tester,
  ) async {
    final isAppBarShown = ValueNotifier(true);
    addTearDown(isAppBarShown.dispose);
    final (
      :controller,
      scrollController: _,
    ) = await _pumpEditorBelowHidableAppBar(
      tester,
      _createLinesJson(30),
      isAppBarShown,
    );
    await _longPressWord(tester, controller, line: 4);
    final menuRectBefore = _getMenuRect(tester);
    final wordMiddleBefore = _getCaretCenter(
      tester,
      controller.selection.start,
    ).dy;

    // Hiding the app bar moves the editor up without any change of the
    // controller.
    isAppBarShown.value = false;
    await tester.pumpAndSettle();

    final wordShift =
        _getCaretCenter(tester, controller.selection.start).dy -
        wordMiddleBefore;
    expect(wordShift, lessThan(0));
    expect(
      _getMenuRect(tester).top,
      moreOrLessEquals(menuRectBefore.top + wordShift),
    );
  });

  testWidgets('The menu of a selection is placed at its text in an editor that '
      'a widget around it scales', (tester) async {
    final editorScale = ValueNotifier<double>(1);
    addTearDown(editorScale.dispose);
    final (:controller, :scrollController) = await _pumpScaledEditor(
      tester,
      editorScale,
    );
    Future<double> getGapBetweenMenuAndWord(int line) async {
      await _longPressWord(tester, controller, line: line);
      final renderEditor = _getRenderEditor(tester);
      final wordTop = renderEditor
          .localToGlobal(
            renderEditor
                .getLocalRectForCaret(
                  TextPosition(offset: controller.selection.start),
                )
                .topLeft,
          )
          .dy;
      final gap = wordTop - _getMenuRect(tester).bottom;
      controller.updateSelection(
        const TextSelection.collapsed(offset: 0),
        ChangeSource.local,
      );
      await tester.pumpAndSettle();
      return gap;
    }

    final unscaledGap = await getGapBetweenMenuAndWord(8);

    editorScale.value = 0.75;
    await tester.pumpAndSettle();

    // Line 43 is in the lowest quarter of the visible part of the editor.
    for (final line in [8, 43]) {
      expect(
        await getGapBetweenMenuAndWord(line),
        moreOrLessEquals(unscaledGap),
        reason: 'line $line',
      );
    }

    // Line 58 is in the last quarter of the document. There, a position in the
    // editor is larger than the scaled height of the editor.
    scrollController.jumpTo(scrollController.position.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(await getGapBetweenMenuAndWord(58), moreOrLessEquals(unscaledGap));
  });

  testWidgets(
    'The menu of a selection of several lines is placed at the middle '
    'of an editor that a widget around it scales',
    (tester) async {
      final editorScale = ValueNotifier<double>(0.75);
      addTearDown(editorScale.dispose);
      final (:controller, scrollController: _) = await _pumpScaledEditor(
        tester,
        editorScale,
      );
      controller.updateSelection(
        TextSelection(
          baseOffset: _getLineStart(controller, 4),
          extentOffset: _getLineStart(controller, 7),
        ),
        ChangeSource.local,
      );
      await tester.pumpAndSettle();

      tester
          .state<QuillRawEditorState>(find.byType(QuillRawEditor))
          .showToolbar();
      await tester.pumpAndSettle();

      expect(
        _getMenuRect(tester).center.dx,
        moreOrLessEquals(
          tester.getRect(find.byType(QuillEditor)).center.dx,
          epsilon: 1,
        ),
      );
    },
  );

  testWidgets(
    'The buttons of the menu work near the bottom of an editor that a widget '
    'around it scales from its center',
    (tester) async {
      final (:controller, scrollController: _) = await _pumpEditorInScreen(
        tester,
        _createLinesJson(40),
        buildScreen: (editor) => Transform.scale(scale: 0.5, child: editor),
      );
      await _longPressWord(tester, controller, line: 29);

      await tester.tap(find.text('Select all'));
      await tester.pumpAndSettle();

      expect(
        controller.selection,
        TextSelection(
          baseOffset: 0,
          extentOffset: controller.document.length - 1,
        ),
      );
    },
  );

  testWidgets(
    'The menu of a selection stays in a scroll view around the editor while '
    'only a small part of the editor is in view',
    (tester) async {
      final outerScrollController = ScrollController();
      addTearDown(outerScrollController.dispose);
      // Without a Scaffold, a scroll view around the editor does not hide the
      // menu.
      final (:controller, scrollController: _) = await _pumpEditorInScreen(
        tester,
        _createLinesJson(10),
        config: const QuillEditorConfig(
          padding: EdgeInsets.all(16),
          scrollable: false,
        ),
        buildScreen: (editor) => Material(
          child: Column(
            children: [
              _toolbarRow,
              Expanded(
                child: SingleChildScrollView(
                  controller: outerScrollController,
                  child: Column(
                    children: [editor, const SizedBox(height: 3000)],
                  ),
                ),
              ),
            ],
          ),
        ),
      );
      await _longPressWord(tester, controller, line: 4);

      // Only 30 px of the editor stay in view.
      outerScrollController.jumpTo(_getRenderEditor(tester).size.height - 30);
      await tester.pumpAndSettle();

      expect(
        _getMenuRect(tester).top,
        greaterThanOrEqualTo(
          tester.getBottomLeft(find.byWidget(_toolbarRow)).dy,
        ),
      );
    },
  );

  testWidgets(
    'The menu causes no error while a ListView keeps the editor alive out of '
    'view, and is shown again when the editor scrolls into view',
    (tester) async {
      final outerScrollController = ScrollController();
      addTearDown(outerScrollController.dispose);
      final (:controller, scrollController: _) = await _pumpEditorInScreen(
        tester,
        _createLinesJson(10),
        config: const QuillEditorConfig(
          padding: EdgeInsets.all(16),
          scrollable: false,
        ),
        buildScreen: (editor) => Scaffold(
          appBar: AppBar(title: const Text('Notes')),
          body: ListView(
            controller: outerScrollController,
            children: [
              editor,
              for (var item = 0; item < 30; item++) const SizedBox(height: 300),
            ],
          ),
        ),
      );
      if (defaultTargetPlatform == TargetPlatform.android) {
        await _longPressWord(tester, controller, line: 4);
      } else {
        await _selectAndRightClickWord(tester, controller, line: 4);
      }
      final menuRectBefore = _getMenuRect(tester);

      // Far enough for the list to keep the editor only because it has focus.
      outerScrollController.jumpTo(5000);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // A change of the selection there builds the menu again.
      final selection = controller.selection;
      controller.updateSelection(
        selection.copyWith(extentOffset: selection.extentOffset + 1),
        ChangeSource.local,
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      controller.updateSelection(selection, ChangeSource.local);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      outerScrollController.jumpTo(0);
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(_getMenuRect(tester), menuRectBefore);
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.android,
      TargetPlatform.linux,
    }),
  );

  testWidgets('A context menu of the app that is placed with a Positioned '
      'widget is shown where the app places it', (tester) async {
    late Offset menuAnchor;
    final (:controller, scrollController: _) = await _pumpEditorInScreen(
      tester,
      _createLinesJson(30),
      config: QuillEditorConfig(
        padding: const EdgeInsets.all(16),
        contextMenuBuilder: (context, state) {
          menuAnchor = state.contextMenuAnchors.primaryAnchor;
          return Positioned(
            left: menuAnchor.dx,
            top: menuAnchor.dy,
            child: const Material(child: Text('Custom menu')),
          );
        },
      ),
      buildScreen: (editor) => Scaffold(
        appBar: AppBar(title: const Text('Notes')),
        body: editor,
      ),
    );

    await _longPressWord(tester, controller, line: 4);

    expect(tester.takeException(), isNull);
    expect(tester.getTopLeft(find.text('Custom menu')), menuAnchor);
  });

  group('A context menu opened with a right click', () {
    testWidgets(
      'opens at the pointer, as in a TextField',
      (tester) async {
        // The place where the menu of a TextField opens, measured from the
        // pointer. The field first selects the same word in the same way.
        final textFieldController = TextEditingController(
          text: [
            for (var line = 1; line <= 30; line++)
              'Line $line alpha bravo charlie',
          ].join('\n'),
        );
        final textFieldFocusNode = FocusNode();
        addTearDown(textFieldController.dispose);
        addTearDown(textFieldFocusNode.dispose);
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              appBar: AppBar(title: const Text('Notes')),
              body: TextField(
                controller: textFieldController,
                focusNode: textFieldFocusNode,
                maxLines: null,
                expands: true,
              ),
            ),
          ),
        );
        // With the caret at the start, the field does not scroll to its end
        // when it gets focus.
        textFieldController.selection = const TextSelection.collapsed(
          offset: 0,
        );
        textFieldFocusNode.requestFocus();
        await tester.pumpAndSettle();
        final renderEditable = tester
            .state<EditableTextState>(find.byType(EditableText))
            .renderEditable;
        Offset getTextFieldCaretCenter(int offset) =>
            renderEditable.localToGlobal(
              renderEditable
                  .getLocalRectForCaret(TextPosition(offset: offset))
                  .center,
            );
        final textFieldWordStart = textFieldController.text.indexOf(
          'bravo',
          textFieldController.text.indexOf('Line 5 '),
        );
        await _doubleClickAt(
          tester,
          getTextFieldCaretCenter(textFieldWordStart + 2),
        );
        final textFieldPointer = getTextFieldCaretCenter(
          textFieldWordStart + 1,
        );
        await _rightClickAt(tester, textFieldPointer);
        final textFieldMenuOffset =
            _getMenuRect(tester).topLeft - textFieldPointer;

        final (:controller, scrollController: _) = await _pumpEditorWithMenu(
          tester,
          _createLinesJson(30),
        );
        final wordStart = await _selectAndRightClickWord(
          tester,
          controller,
          line: 4,
        );

        expect(
          (controller.selection.start, controller.selection.end),
          (wordStart, wordStart + 5),
        );
        expect(
          _getMenuRect(tester).topLeft - _getCaretCenter(tester, wordStart + 1),
          offsetMoreOrLessEquals(textFieldMenuOffset),
        );
      },
      variant: TargetPlatformVariant.desktop(),
    );

    testWidgets(
      'opens again at the pointer while it is shown',
      (tester) async {
        final (:controller, scrollController: _) = await _pumpEditorWithMenu(
          tester,
          _createLinesJson(30),
        );
        final wordStart = _getWordStart(controller, line: 4);
        await _doubleClickAt(tester, _getCaretCenter(tester, wordStart + 2));
        final firstPointer = _getCaretCenter(tester, wordStart + 4);
        await _rightClickAt(tester, firstPointer);
        final menuOffset = _getMenuRect(tester).topLeft - firstPointer;

        // The menu spreads to the right of the pointer and down. A click to the
        // left of the first click is therefore on the text, not on the menu.
        final secondPointer = _getCaretCenter(tester, wordStart + 1);
        await _rightClickAt(tester, secondPointer);

        expect(
          (controller.selection.start, controller.selection.end),
          (wordStart, wordStart + 5),
        );
        expect(
          _getMenuRect(tester).topLeft - secondPointer,
          offsetMoreOrLessEquals(menuOffset),
        );
      },
      variant: TargetPlatformVariant.desktop(),
    );

    testWidgets(
      'stays at the clicked text when the layout moves the editor and the '
      'menu is built again',
      (tester) async {
        final isAppBarShown = ValueNotifier(true);
        addTearDown(isAppBarShown.dispose);
        final (
          :controller,
          :scrollController,
        ) = await _pumpEditorBelowHidableAppBar(
          tester,
          _createLinesJson(60),
          isAppBarShown,
        );
        final wordStart = await _selectAndRightClickWord(
          tester,
          controller,
          line: 4,
        );
        final menuOffset =
            _getMenuRect(tester).topLeft -
            _getCaretCenter(tester, wordStart + 1);

        isAppBarShown.value = false;
        await tester.pumpAndSettle();
        // A scroll of the editor builds the menu again.
        scrollController.jumpTo(10);
        await tester.pumpAndSettle();

        expect(
          _getMenuRect(tester).topLeft - _getCaretCenter(tester, wordStart + 1),
          offsetMoreOrLessEquals(menuOffset),
        );
      },
      variant: TargetPlatformVariant.desktop(),
    );

    testWidgets(
      'stays in the editor when the clicked text scrolls up out of view',
      (tester) async {
        final (:controller, :scrollController) = await _pumpEditorWithMenu(
          tester,
          _createLinesJson(60),
        );
        await _selectAndRightClickWord(tester, controller, line: 4);

        scrollController.jumpTo(300);
        await tester.pumpAndSettle();

        expect(
          _getMenuRect(tester).top,
          greaterThanOrEqualTo(tester.getRect(find.byType(QuillEditor)).top),
        );
      },
      variant: TargetPlatformVariant.desktop(),
    );

    for (final (name, isInListView) in [
      ('SingleChildScrollView', false),
      ('ListView', true),
    ]) {
      testWidgets(
        'stays in the editor when a $name around it scrolls the clicked text '
        'out of view',
        (tester) async {
          final outerScrollController = ScrollController();
          addTearDown(outerScrollController.dispose);
          final (:controller, scrollController: _) = await _pumpEditorWithMenu(
            tester,
            _createLinesJson(60),
            outerScrollController: outerScrollController,
            isInListView: isInListView,
          );
          await _selectAndRightClickWord(tester, controller, line: 4);

          final scrollView = find.byType(
            isInListView ? ListView : SingleChildScrollView,
          );
          final mouse = TestPointer(2, PointerDeviceKind.mouse);
          await tester.sendEventToBinding(
            mouse.hover(tester.getCenter(scrollView)),
          );
          await tester.sendEventToBinding(mouse.scroll(const Offset(0, 300)));
          await tester.pumpAndSettle();

          expect(outerScrollController.offset, 300);
          expect(
            _getMenuRect(tester).top,
            greaterThanOrEqualTo(tester.getTopLeft(scrollView).dy),
          );
        },
        variant: TargetPlatformVariant.desktop(),
      );
    }

    for (final (name, isInListView) in [
      ('SingleChildScrollView', false),
      ('ListView', true),
    ]) {
      testWidgets(
        'stays in a $name around the editor while only a small part of the '
        'editor is in view, and is not shown while no part of it is',
        (tester) async {
          final outerScrollController = ScrollController();
          addTearDown(outerScrollController.dispose);
          final (:controller, scrollController: _) = await _pumpEditorInScreen(
            tester,
            _createLinesJson(10),
            config: const QuillEditorConfig(
              padding: EdgeInsets.all(16),
              scrollable: false,
            ),
            buildScreen: (editor) => Scaffold(
              appBar: AppBar(title: const Text('Notes')),
              body: isInListView
                  ? ListView(
                      controller: outerScrollController,
                      children: [editor, const SizedBox(height: 3000)],
                    )
                  : SingleChildScrollView(
                      controller: outerScrollController,
                      child: Column(
                        children: [editor, const SizedBox(height: 3000)],
                      ),
                    ),
            ),
          );
          await _selectAndRightClickWord(tester, controller, line: 4);
          final menuRectBefore = _getMenuRect(tester);
          final scrollViewTop = tester.getTopLeft(find.byType(Scrollable)).dy;
          final editorHeight = _getRenderEditor(tester).size.height;

          // Only 30 px of the editor stay in view.
          outerScrollController.jumpTo(editorHeight - 30);
          await tester.pumpAndSettle();
          expect(
            _getMenuRect(tester).top,
            greaterThanOrEqualTo(scrollViewTop - 0.01),
          );

          outerScrollController.jumpTo(editorHeight + 100);
          await tester.pumpAndSettle();
          expect(find.byType(AdaptiveTextSelectionToolbar), findsNothing);

          outerScrollController.jumpTo(0);
          await tester.pumpAndSettle();
          expect(_getMenuRect(tester), menuRectBefore);
        },
        variant: TargetPlatformVariant.desktop(),
      );
    }

    testWidgets(
      'stays in a ListView around an editor that scrolls itself when the '
      'ListView scrolls the clicked text out of view',
      (tester) async {
        final outerScrollController = ScrollController();
        addTearDown(outerScrollController.dispose);
        final (:controller, scrollController: _) = await _pumpEditorInScreen(
          tester,
          _createLinesJson(60),
          buildScreen: (editor) => Scaffold(
            appBar: AppBar(title: const Text('Notes')),
            body: ListView(
              controller: outerScrollController,
              children: [
                SizedBox(height: 400, child: editor),
                const SizedBox(height: 600),
              ],
            ),
          ),
        );
        await _selectAndRightClickWord(tester, controller, line: 4);

        outerScrollController.jumpTo(300);
        await tester.pumpAndSettle();

        expect(
          _getMenuRect(tester).top,
          greaterThanOrEqualTo(
            tester.getTopLeft(find.byType(ListView)).dy - 0.01,
          ),
        );
      },
      variant: TargetPlatformVariant.desktop(),
    );

    testWidgets(
      'stays below a pinned app bar that covers the clicked text',
      (tester) async {
        final outerScrollController = ScrollController();
        addTearDown(outerScrollController.dispose);
        final (:controller, scrollController: _) =
            await _pumpEditorUnderPinnedAppBar(tester, outerScrollController);
        final wordStart = await _selectAndRightClickWord(
          tester,
          controller,
          line: 4,
        );

        // Scrolls the middle of the line to 30 px below the top of the screen.
        // There, the line is under the app bar. The app bar stays 56 px tall.
        outerScrollController.jumpTo(
          _getCaretCenter(tester, wordStart).dy - 30,
        );
        await tester.pumpAndSettle();
        final appBarBottom = tester.getRect(find.byType(AppBar)).bottom;
        expect(_getCaretCenter(tester, wordStart).dy, lessThan(appBarBottom));

        expect(
          _getMenuRect(tester).top,
          greaterThanOrEqualTo(appBarBottom - 0.01),
        );
      },
      variant: TargetPlatformVariant.desktop(),
    );

    testWidgets(
      'stays below a pinned app bar that starts to cover the clicked text',
      (tester) async {
        final outerScrollController = ScrollController();
        addTearDown(outerScrollController.dispose);
        final (
          :controller,
          scrollController: _,
        ) = await _pumpEditorUnderSmallPinnedAppBar(
          tester,
          outerScrollController,
        );
        final wordStart = await _selectAndRightClickWord(
          tester,
          controller,
          line: 0,
        );

        // Moves the middle of the word 5 px under the bottom of the app bar.
        // The list has then scrolled by less than the height of the app bar.
        final appBarBottom = tester.getRect(find.byType(AppBar)).bottom;
        outerScrollController.jumpTo(
          _getCaretCenter(tester, wordStart).dy - (appBarBottom - 5),
        );
        await tester.pumpAndSettle();
        expect(outerScrollController.offset, lessThan(appBarBottom));
        expect(_getCaretCenter(tester, wordStart).dy, lessThan(appBarBottom));

        expect(
          _getMenuRect(tester).top,
          greaterThanOrEqualTo(appBarBottom - 0.01),
        );
      },
      variant: TargetPlatformVariant.desktop(),
    );

    testWidgets(
      'stays below a pinned header in a SliverMainAxisGroup that covers the '
      'clicked text',
      (tester) async {
        final outerScrollController = ScrollController();
        addTearDown(outerScrollController.dispose);
        final (:controller, scrollController: _) =
            await _pumpEditorInSliverGroup(tester, outerScrollController);
        final wordStart = await _selectAndRightClickWord(
          tester,
          controller,
          line: _getFirstLineBelow(tester, controller, 300),
        );

        // Moves the middle of the word 20 px into the header. The header stays
        // at the top of the screen.
        final headerFinder = find.descendant(
          of: find.byType(SliverPersistentHeader),
          matching: find.byType(ColoredBox),
        );
        outerScrollController.jumpTo(
          _getCaretCenter(tester, wordStart).dy -
              (tester.getRect(headerFinder).height - 20),
        );
        await tester.pumpAndSettle();
        final headerRect = tester.getRect(headerFinder);
        expect(headerRect.contains(_getCaretCenter(tester, wordStart)), isTrue);

        expect(
          _getMenuRect(tester).top,
          greaterThanOrEqualTo(headerRect.bottom - 0.01),
        );
      },
      variant: TargetPlatformVariant.desktop(),
    );

    testWidgets(
      'opens at the pointer in an editor inside a pinned header below another '
      'pinned header',
      (tester) async {
        final outerScrollController = ScrollController();
        addTearDown(outerScrollController.dispose);
        final (:controller, scrollController: _) =
            await _pumpEditorInPinnedHeader(tester, outerScrollController);
        Future<Offset> getMenuOffsetAfterRightClick() async {
          final wordStart = await _selectAndRightClickWord(
            tester,
            controller,
            line: 0,
          );
          return _getMenuRect(tester).topLeft -
              _getCaretCenter(tester, wordStart + 1);
        }

        final menuOffsetBeforeScroll = await getMenuOffsetAfterRightClick();
        // Both headers stay at the top of the screen.
        outerScrollController.jumpTo(500);
        await tester.pumpAndSettle();

        expect(await getMenuOffsetAfterRightClick(), menuOffsetBeforeScroll);
      },
      variant: TargetPlatformVariant.desktop(),
    );

    testWidgets(
      'stays at the clicked text in a horizontal scroll view with a pinned '
      'header inside a vertical scroll view',
      (tester) async {
        final innerScrollController = ScrollController();
        addTearDown(innerScrollController.dispose);
        final (
          :controller,
          scrollController: _,
        ) = await _pumpEditorInHorizontalScrollView(
          tester,
          innerScrollController,
        );
        final wordStart = await _selectAndRightClickWord(
          tester,
          controller,
          line: 0,
        );
        final menuOffset =
            _getMenuRect(tester).topLeft -
            _getCaretCenter(tester, wordStart + 1);

        // The horizontal scroll view moves under its header. The header then
        // covers the left part of the scroll view. The word is not in that
        // part.
        innerScrollController.jumpTo(30);
        await tester.pumpAndSettle();

        expect(
          _getMenuRect(tester).topLeft - _getCaretCenter(tester, wordStart + 1),
          menuOffset,
        );
      },
      variant: TargetPlatformVariant.desktop(),
    );

    testWidgets(
      'stays beside a header pinned at the left that covers the clicked text',
      (tester) async {
        final innerScrollController = ScrollController();
        addTearDown(innerScrollController.dispose);
        final (
          :controller,
          scrollController: _,
        ) = await _pumpEditorInHorizontalScrollView(
          tester,
          innerScrollController,
        );
        final wordStart = await _selectAndRightClickWord(
          tester,
          controller,
          line: 0,
        );
        final headerRect = tester.getRect(
          find.descendant(
            of: find.byType(SliverPersistentHeader),
            matching: find.byType(ColoredBox),
          ),
        );

        // Moves the clicked text under the header, 40 px from its left edge.
        innerScrollController.jumpTo(
          _getCaretCenter(tester, wordStart + 1).dx - headerRect.left - 40,
        );
        await tester.pumpAndSettle();

        expect(
          _getCaretCenter(tester, wordStart + 1).dx,
          lessThan(headerRect.right),
        );
        expect(
          _getMenuRect(tester).left,
          greaterThanOrEqualTo(headerRect.right - 0.01),
        );
      },
      variant: TargetPlatformVariant.desktop(),
    );

    testWidgets(
      'opens at the pointer in an editor that a widget around it scales',
      (tester) async {
        final editorScale = ValueNotifier<double>(1);
        addTearDown(editorScale.dispose);
        final (:controller, scrollController: _) = await _pumpScaledEditor(
          tester,
          editorScale,
        );
        Future<Offset> getMenuOffsetAfterRightClick(int line) async {
          final wordStart = await _selectAndRightClickWord(
            tester,
            controller,
            line: line,
          );
          return _getMenuRect(tester).topLeft -
              _getCaretCenter(tester, wordStart + 1);
        }

        final unscaledMenuOffset = await getMenuOffsetAfterRightClick(4);

        editorScale.value = 0.75;
        await tester.pumpAndSettle();

        // Line 43 is in the lowest quarter of the visible part of the editor.
        for (final line in [4, 43]) {
          expect(
            await getMenuOffsetAfterRightClick(line),
            offsetMoreOrLessEquals(unscaledMenuOffset, epsilon: 0.01),
            reason: 'line $line',
          );
        }
      },
      variant: TargetPlatformVariant.desktop(),
    );

    testWidgets(
      'keeps its size and its place when the scale of the editor changes',
      (tester) async {
        final editorScale = ValueNotifier<double>(0.75);
        addTearDown(editorScale.dispose);
        final (:controller, scrollController: _) = await _pumpScaledEditor(
          tester,
          editorScale,
        );
        final wordStart = await _selectAndRightClickWord(
          tester,
          controller,
          line: 4,
        );
        final menuSize = _getMenuRect(tester).size;
        final menuOffset =
            _getMenuRect(tester).topLeft -
            _getCaretCenter(tester, wordStart + 1);

        editorScale.value = 1;
        await tester.pumpAndSettle();

        final menuRect = _getMenuRect(tester);
        expect(menuRect.width, moreOrLessEquals(menuSize.width));
        expect(menuRect.height, moreOrLessEquals(menuSize.height));
        expect(
          menuRect.topLeft - _getCaretCenter(tester, wordStart + 1),
          offsetMoreOrLessEquals(menuOffset, epsilon: 0.01),
        );
      },
      variant: TargetPlatformVariant.desktop(),
    );

    testWidgets('does not move the menu that a later long press opens', (
      tester,
    ) async {
      final (:controller, scrollController: _) = await _pumpEditorWithMenu(
        tester,
        _createLinesJson(30),
      );
      await _longPressWord(tester, controller, line: 4);
      final menuRectBefore = _getMenuRect(tester);
      controller.updateSelection(
        const TextSelection.collapsed(offset: 0),
        ChangeSource.local,
      );
      await tester.pumpAndSettle();

      await _rightClickAt(
        tester,
        _getCaretCenter(tester, _getLineStart(controller, 9) + 2),
      );
      controller.updateSelection(
        const TextSelection.collapsed(offset: 0),
        ChangeSource.local,
      );
      await tester.pumpAndSettle();
      await _longPressWord(tester, controller, line: 4);

      expect(_getMenuRect(tester), menuRectBefore);
    });
  });

  group('A right click', () {
    testWidgets(
      'outside the selection selects the word under the pointer on macOS and '
      'iOS, as in a TextField',
      (tester) async {
        final (:controller, scrollController: _) = await _pumpEditorWithMenu(
          tester,
          _createLinesJson(30),
        );
        final selectedWordStart = _getWordStart(controller, line: 4);
        await _doubleClickAt(
          tester,
          _getCaretCenter(tester, selectedWordStart + 2),
        );
        final clickedWordStart = _getWordStart(
          controller,
          line: 9,
          word: 'alpha',
        );
        await _rightClickAt(
          tester,
          _getCaretCenter(tester, clickedWordStart + 2),
        );

        // On Windows and Linux, a TextField keeps the selection.
        final expectedWordStart = switch (defaultTargetPlatform) {
          TargetPlatform.macOS || TargetPlatform.iOS => clickedWordStart,
          _ => selectedWordStart,
        };
        expect(
          (controller.selection.start, controller.selection.end),
          (expectedWordStart, expectedWordStart + 5),
        );
      },
      variant: const TargetPlatformVariant({
        TargetPlatform.macOS,
        TargetPlatform.iOS,
        TargetPlatform.windows,
        TargetPlatform.linux,
      }),
    );

    testWidgets(
      'with nothing selected selects the word under the pointer on macOS and '
      'iOS, as in a TextField',
      (tester) async {
        final (:controller, scrollController: _) = await _pumpEditorWithMenu(
          tester,
          _createLinesJson(30),
        );
        final wordStart = _getWordStart(controller, line: 4);

        await _rightClickAt(tester, _getCaretCenter(tester, wordStart + 2));

        expect(
          (controller.selection.start, controller.selection.end),
          (wordStart, wordStart + 5),
        );
      },
      variant: const TargetPlatformVariant({
        TargetPlatform.macOS,
        TargetPlatform.iOS,
      }),
    );

    testWidgets(
      'causes no error when the editor is removed in the same frame',
      (tester) async {
        final isEditorShown = ValueNotifier(true);
        addTearDown(isEditorShown.dispose);
        await _pumpEditorInScreen(
          tester,
          _createLinesJson(3),
          buildScreen: (editor) => Scaffold(
            body: ValueListenableBuilder<bool>(
              valueListenable: isEditorShown,
              builder: (context, isShown, child) =>
                  isShown ? child! : const SizedBox(),
              child: editor,
            ),
          ),
        );

        final gesture = await tester.startGesture(
          _getCaretCenter(tester, 2),
          buttons: kSecondaryMouseButton,
          kind: PointerDeviceKind.mouse,
        );
        await gesture.up();
        isEditorShown.value = false;
        await tester.pump(kDoubleTapTimeout);

        expect(tester.takeException(), isNull);
      },
      variant: TargetPlatformVariant.desktop(),
    );
  });

  group('A long press on an empty editor', () {
    testWidgets('keeps the style chosen for the next text', (tester) async {
      final (:controller, scrollController: _) = await _pumpEditorWithMenu(
        tester,
        const [
          {'insert': '\n'},
        ],
        placeholder: 'Start writing your notes',
      );
      controller.formatSelection(Attribute.bold);
      expect(controller.toggledStyle.containsKey(Attribute.bold.key), isTrue);

      await tester.longPressAt(
        _getCaretCenter(tester, 0) + const Offset(60, 0),
      );
      await tester.pumpAndSettle();

      expect(find.byType(AdaptiveTextSelectionToolbar), findsOneWidget);
      expect(controller.toggledStyle.containsKey(Attribute.bold.key), isTrue);
    });
  });

  group('The menu below a selection does not cover its handles', () {
    // A status bar and no app bar. The menu therefore has no room above the
    // first line and is placed below it.
    void setUpStatusBar(WidgetTester tester) {
      tester.view.padding = FakeViewPadding(
        top: 24 * tester.view.devicePixelRatio,
      );
      addTearDown(tester.view.resetPadding);
    }

    for (final (lineCount, textScaleFactor) in [(1, 2.3), (2, 1.0), (3, 1.0)]) {
      testWidgets('when the text has $lineCount line(s) at a text scale of '
          '$textScaleFactor', (tester) async {
        setUpStatusBar(tester);
        tester.platformDispatcher.textScaleFactorTestValue = textScaleFactor;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final (:controller, scrollController: _) = await _pumpEditorWithMenu(
          tester,
          _createLinesJson(lineCount),
          withAppBar: false,
          isBarBelow: true,
        );
        await _longPressWord(tester, controller, line: 0);

        final menuRect = _getMenuRect(tester);
        for (final isStart in [true, false]) {
          final handleRect = _getSelectionHandleState(
            tester,
            isStart: isStart,
          ).drawnRect;
          expect(menuRect.top, greaterThan(handleRect.top));
          // Flutter places the menu 20 px below the line. A handle is 22 px
          // tall. The two therefore overlap by 2 px.
          expect(
            menuRect.top,
            greaterThanOrEqualTo(handleRect.bottom - 2 - 0.01),
          );
        }
      });
    }

    testWidgets('and the menu stays in the editor after Select all', (
      tester,
    ) async {
      setUpStatusBar(tester);
      final (:controller, scrollController: _) = await _pumpEditorWithMenu(
        tester,
        _createLinesJson(100),
        withAppBar: false,
        isBarBelow: true,
      );
      await _longPressWord(tester, controller, line: 0);
      await tester.tap(find.text('Select all'));
      await tester.pumpAndSettle();

      expect(
        controller.selection,
        TextSelection(
          baseOffset: 0,
          extentOffset: controller.document.length - 1,
        ),
      );
      final editorRect = tester.getRect(find.byType(QuillEditor));
      final menuRect = _getMenuRect(tester);
      expect(menuRect.top, greaterThanOrEqualTo(editorRect.top));
      expect(menuRect.bottom, lessThanOrEqualTo(editorRect.bottom));
    });
  });

  group('The menu hides while the editor scrolls', () {
    testWidgets(
      'and is shown again when the scroll ends with the selection in view',
      (tester) async {
        final (:controller, scrollController: _) = await _pumpEditorWithMenu(
          tester,
          _createLinesJson(100),
        );
        await _longPressWord(tester, controller, line: 5);
        expect(find.byType(AdaptiveTextSelectionToolbar), findsOneWidget);

        final gesture = await tester.startGesture(
          tester.getCenter(find.byType(QuillEditor)),
        );
        await gesture.moveBy(const Offset(0, -20));
        await gesture.moveBy(const Offset(0, -20));
        await tester.pump();
        expect(find.byType(AdaptiveTextSelectionToolbar), findsNothing);

        await gesture.up();
        await tester.pumpAndSettle();
        expect(find.byType(AdaptiveTextSelectionToolbar), findsOneWidget);
      },
    );

    testWidgets(
      'and is shown again when a later scroll brings the selection into view',
      (tester) async {
        final (:controller, :scrollController) = await _pumpEditorWithMenu(
          tester,
          _createLinesJson(100),
        );
        await _longPressWord(tester, controller, line: 5);
        expect(find.byType(AdaptiveTextSelectionToolbar), findsOneWidget);

        scrollController.jumpTo(1000);
        await tester.pumpAndSettle();
        expect(find.byType(AdaptiveTextSelectionToolbar), findsNothing);

        scrollController.jumpTo(0);
        await tester.pumpAndSettle();
        expect(find.byType(AdaptiveTextSelectionToolbar), findsOneWidget);
      },
    );

    testWidgets('and is shown again for a caret', (tester) async {
      final (:controller, :scrollController) = await _pumpEditorWithMenu(
        tester,
        _createLinesJson(100),
      );
      final lineEnd = controller.document.toPlainText().indexOf('\n');
      // A point to the right of the end of the first line. A long press there
      // leaves only the caret.
      await tester.longPressAt(
        Offset(
          tester.getRect(find.byType(QuillEditor)).right - 30,
          _getCaretCenter(tester, lineEnd).dy,
        ),
      );
      await tester.pumpAndSettle();
      expect(
        (controller.selection.isCollapsed, controller.selection.extentOffset),
        (true, lineEnd),
      );
      expect(find.byType(AdaptiveTextSelectionToolbar), findsOneWidget);

      scrollController.jumpTo(10);
      await tester.pumpAndSettle();

      expect(find.byType(AdaptiveTextSelectionToolbar), findsOneWidget);
    });

    testWidgets('but not while a scroll view inside an embed scrolls', (
      tester,
    ) async {
      final (:controller, scrollController: _) = await _pumpEditorWithMenu(
        tester,
        const [
          {'insert': 'Line 1 alpha bravo charlie\n'},
          {
            'insert': {_ScrollingEmbedBuilder.embedKey: ''},
          },
          {'insert': '\nLine 3 alpha bravo charlie\n'},
        ],
        embedBuilders: [_ScrollingEmbedBuilder()],
      );
      await _longPressWord(tester, controller, line: 0);
      expect(find.byType(AdaptiveTextSelectionToolbar), findsOneWidget);

      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(_ScrollingEmbed)),
      );
      await gesture.moveBy(const Offset(-30, 0));
      await gesture.moveBy(const Offset(-30, 0));
      await tester.pump();
      expect(find.byType(AdaptiveTextSelectionToolbar), findsOneWidget);

      await gesture.up();
      await tester.pumpAndSettle();
      expect(find.byType(AdaptiveTextSelectionToolbar), findsOneWidget);
    });

    testWidgets('and is not shown again after the selection changes', (
      tester,
    ) async {
      final (:controller, :scrollController) = await _pumpEditorWithMenu(
        tester,
        _createLinesJson(100),
      );
      await _longPressWord(tester, controller, line: 5);
      expect(find.byType(AdaptiveTextSelectionToolbar), findsOneWidget);

      scrollController.jumpTo(1000);
      await tester.pumpAndSettle();
      controller.updateSelection(
        TextSelection(
          baseOffset: controller.selection.start,
          extentOffset: controller.selection.end + 1,
        ),
        ChangeSource.local,
      );
      await tester.pumpAndSettle();
      scrollController.jumpTo(0);
      await tester.pumpAndSettle();

      expect(find.byType(AdaptiveTextSelectionToolbar), findsNothing);
    });

    // A change that makes the editor scroll closes the menu. An example is a
    // paste near the bottom of the editor. The scroll must not show the menu
    // again.
    const platforms = TargetPlatformVariant({
      TargetPlatform.android,
      TargetPlatform.iOS,
    });

    testWidgets('and is not shown again after Cut', (tester) async {
      final (:controller, scrollController: _) = await _pumpEditorWithMenu(
        tester,
        _createLinesJson(100),
      );
      await _selectWord(tester, controller, line: 5);
      await tester.tap(find.text(_getSelectAllLabel()));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Cut'));
      await tester.pumpAndSettle();

      expect(controller.document.toPlainText(), '\n');
      expect(find.byType(AdaptiveTextSelectionToolbar), findsNothing);
    }, variant: platforms);

    testWidgets('and is not shown again after Paste', (tester) async {
      _setUpPlainTextClipboard(
        tester,
        [for (var line = 1; line <= 8; line++) 'Pasted $line'].join('\n'),
      );
      final (:controller, :scrollController) = await _pumpEditorWithMenu(
        tester,
        _createLinesJson(100),
      );
      await _openCaretMenuNearBottom(tester, controller);

      await tester.tap(find.text('Paste'));
      await tester.pumpAndSettle();

      expect(controller.document.toPlainText(), contains('Pasted 8'));
      expect(scrollController.offset, greaterThan(0));
      expect(find.byType(AdaptiveTextSelectionToolbar), findsNothing);
    }, variant: platforms);

    testWidgets('and is not shown again after typing', (tester) async {
      final (:controller, :scrollController) = await _pumpEditorWithMenu(
        tester,
        _createLinesJson(100),
      );
      final caretOffset = await _openCaretMenuNearBottom(tester, controller);

      // The keyboard adds three new lines at the caret.
      tester.testTextInput.updateEditingValue(
        TextEditingValue(
          text: controller.document.toPlainText().replaceRange(
            caretOffset,
            caretOffset,
            '\n\n\n',
          ),
          selection: TextSelection.collapsed(offset: caretOffset + 3),
        ),
      );
      await tester.pumpAndSettle();

      expect(controller.selection.extentOffset, caretOffset + 3);
      expect(scrollController.offset, greaterThan(0));
      expect(find.byType(AdaptiveTextSelectionToolbar), findsNothing);
    }, variant: platforms);

    testWidgets(
      'and is not shown again after a format is chosen for the next text',
      (tester) async {
        final (:controller, :scrollController) = await _pumpEditorWithMenu(
          tester,
          _createLinesJson(100),
        );
        await _openCaretMenuNearBottom(tester, controller, margin: 20);

        // This is what the heading button of the toolbar does. The heading
        // makes the line taller. The editor then scrolls to show the caret.
        controller.formatSelection(Attribute.h1);
        await tester.pumpAndSettle();

        expect(scrollController.offset, greaterThan(0));
        expect(find.byType(AdaptiveTextSelectionToolbar), findsNothing);
      },
      variant: platforms,
    );

    testWidgets(
      'and is not shown again after a format is chosen during the scroll',
      (tester) async {
        final (:controller, scrollController: _) = await _pumpEditorWithMenu(
          tester,
          _createLinesJson(100),
        );
        final lineEnd = controller.document.toPlainText().indexOf(
          '\n',
          _getWordStart(controller, line: 5),
        );
        // A point to the right of the end of the line. A long press there
        // leaves only the caret.
        await tester.longPressAt(
          Offset(
            tester.getRect(find.byType(QuillEditor)).right - 30,
            _getCaretCenter(tester, lineEnd).dy,
          ),
        );
        await tester.pumpAndSettle();
        expect(
          (controller.selection.isCollapsed, controller.selection.extentOffset),
          (true, lineEnd),
        );
        expect(find.byType(AdaptiveTextSelectionToolbar), findsOneWidget);

        final gesture = await tester.startGesture(
          tester.getCenter(find.byType(QuillEditor)),
        );
        await gesture.moveBy(const Offset(0, -20));
        await gesture.moveBy(const Offset(0, -20));
        await tester.pump();
        expect(find.byType(AdaptiveTextSelectionToolbar), findsNothing);
        // What the bold button of the toolbar does.
        controller.formatSelection(Attribute.bold);
        await gesture.up();
        await tester.pumpAndSettle();

        expect(
          controller.toggledStyle.attributes,
          contains(Attribute.bold.key),
        );
        expect(find.byType(AdaptiveTextSelectionToolbar), findsNothing);
      },
      variant: platforms,
    );

    testWidgets('and is not shown again after Escape', (tester) async {
      final (:controller, scrollController: _) = await _pumpEditorWithMenu(
        tester,
        _createLinesJson(100),
      );
      await _selectWord(tester, controller, line: 5);

      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(QuillEditor)),
      );
      await gesture.moveBy(const Offset(0, -20));
      await gesture.moveBy(const Offset(0, -20));
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await gesture.up();
      await tester.pumpAndSettle();

      expect(find.byType(AdaptiveTextSelectionToolbar), findsNothing);
    }, variant: platforms);

    testWidgets('and is shown after Select all', (tester) async {
      final (:controller, :scrollController) = await _pumpEditorWithMenu(
        tester,
        _createLinesJson(100),
      );
      scrollController.jumpTo(600);
      await tester.pumpAndSettle();
      await _selectWord(
        tester,
        controller,
        line: _getFirstLineBelow(
          tester,
          controller,
          tester.getCenter(find.byType(QuillEditor)).dy,
        ),
      );

      // Select all scrolls the editor to the start of the document.
      await tester.tap(find.text(_getSelectAllLabel()));
      await tester.pumpAndSettle();

      expect(scrollController.offset, 0);
      expect(find.byType(AdaptiveTextSelectionToolbar), findsOneWidget);
    }, variant: platforms);
  });

  group('The menu hides while a scroll view around the editor scrolls', () {
    for (final isListView in [false, true]) {
      final scrollViewName = isListView ? 'ListView' : 'SingleChildScrollView';

      testWidgets(
        'and is shown again when the scroll of a $scrollViewName ends with '
        'the selection in view',
        (tester) async {
          final outerScrollController = ScrollController();
          addTearDown(outerScrollController.dispose);
          final (:controller, scrollController: _) = await _pumpEditorWithMenu(
            tester,
            _createLinesJson(100),
            outerScrollController: outerScrollController,
            isInListView: isListView,
          );
          await _longPressWord(tester, controller, line: 5);
          expect(find.byType(AdaptiveTextSelectionToolbar), findsOneWidget);

          final gesture = await tester.startGesture(
            tester.getCenter(find.byType(Scrollable)),
          );
          await gesture.moveBy(const Offset(0, -20));
          await gesture.moveBy(const Offset(0, -20));
          await tester.pump();
          expect(find.byType(AdaptiveTextSelectionToolbar), findsNothing);

          await gesture.up();
          await tester.pumpAndSettle();
          expect(find.byType(AdaptiveTextSelectionToolbar), findsOneWidget);
        },
      );

      testWidgets(
        'and is shown again when a later scroll of a $scrollViewName brings '
        'the selection into view',
        (tester) async {
          final outerScrollController = ScrollController();
          addTearDown(outerScrollController.dispose);
          final (:controller, scrollController: _) = await _pumpEditorWithMenu(
            tester,
            _createLinesJson(100),
            outerScrollController: outerScrollController,
            isInListView: isListView,
          );
          await _longPressWord(tester, controller, line: 5);
          expect(find.byType(AdaptiveTextSelectionToolbar), findsOneWidget);

          outerScrollController.jumpTo(1000);
          await tester.pumpAndSettle();
          expect(find.byType(AdaptiveTextSelectionToolbar), findsNothing);

          outerScrollController.jumpTo(0);
          await tester.pumpAndSettle();
          expect(find.byType(AdaptiveTextSelectionToolbar), findsOneWidget);
        },
      );
    }
  });

  group('Cut and Copy with nothing selected', () {
    testWidgets('are not in the menu', (tester) async {
      await _pumpEditorWithMenu(tester, const [
        {'insert': '\n'},
      ]);
      await tester.longPressAt(_getCaretCenter(tester, 0));
      await tester.pumpAndSettle();

      expect(find.text('Select all'), findsOneWidget);
      expect(find.text('Cut'), findsNothing);
      expect(find.text('Copy'), findsNothing);
    });

    testWidgets('are in the menu of a selected word', (tester) async {
      final (:controller, scrollController: _) = await _pumpEditorWithMenu(
        tester,
        _createLinesJson(3),
      );
      await _longPressWord(tester, controller, line: 1);

      expect(find.text('Cut'), findsOneWidget);
      expect(find.text('Copy'), findsOneWidget);
    });

    for (final isCopy in [true, false]) {
      testWidgets(
        'keep the clipboard and the copied content (${isCopy ? 'Copy' : 'Cut'})',
        (tester) async {
          String? clipboardText;
          tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            SystemChannels.platform,
            (call) async {
              if (call.method == 'Clipboard.setData') {
                clipboardText = (call.arguments as Map)['text'] as String?;
              }
              return null;
            },
          );
          addTearDown(
            () => tester.binding.defaultBinaryMessenger
                .setMockMethodCallHandler(SystemChannels.platform, null),
          );
          final controller = QuillController(
            document: Document.fromJson(const [
              {'insert': 'Plain '},
              {
                'insert': 'bold',
                'attributes': {'bold': true},
              },
              {'insert': ' text\n'},
            ]),
            selection: const TextSelection(baseOffset: 4, extentOffset: 8),
          );
          addTearDown(controller.dispose);
          expect(controller.clipboardSelection(true), isTrue);
          expect(clipboardText, 'n bo');
          final copiedDelta = controller.pasteDelta;

          controller.updateSelection(
            const TextSelection.collapsed(offset: 2),
            ChangeSource.local,
          );
          expect(controller.clipboardSelection(isCopy), isFalse);

          expect(clipboardText, 'n bo');
          expect(controller.pastePlainText, 'n bo');
          expect(controller.pasteDelta, copiedDelta);
          expect(controller.document.toPlainText(), 'Plain bold text\n');
        },
      );
    }
  });

  group('Home and End on a line with text in both directions', () {
    const platforms = TargetPlatformVariant({
      TargetPlatform.linux,
      TargetPlatform.windows,
    });

    for (final (name, lineText, lineAttributes) in [
      ('left-to-right line', 'abc defg אבגד הוזח', <String, Object>{}),
      (
        'right-to-left line',
        'אבגד הוזח abc defg',
        <String, Object>{'direction': 'rtl'},
      ),
      (
        'line with one direction only',
        'abc defg hijk lmno',
        <String, Object>{},
      ),
    ]) {
      testWidgets('move the caret to the ends of a $name', (tester) async {
        final (:controller, scrollController: _) = await _pumpEditorWithMenu(
          tester,
          [
            {'insert': lineText},
            {
              'insert': '\n',
              if (lineAttributes.isNotEmpty) 'attributes': lineAttributes,
            },
            {'insert': 'Next line\n'},
          ],
        );
        for (final caretOffset in [0, 2, 12, 16]) {
          for (final (key, expectedOffset) in [
            (LogicalKeyboardKey.end, lineText.length),
            (LogicalKeyboardKey.home, 0),
          ]) {
            controller.updateSelection(
              TextSelection.collapsed(offset: caretOffset),
              ChangeSource.local,
            );
            await tester.pumpAndSettle();
            await tester.sendKeyEvent(key);
            await tester.pumpAndSettle();
            expect(
              controller.selection.isCollapsed,
              isTrue,
              reason: '$key from $caretOffset',
            );
            expect(
              controller.selection.extentOffset,
              expectedOffset,
              reason: '$key from $caretOffset',
            );
          }
        }
        expect(
          _getRenderEditor(
            tester,
          ).selectLineAtPosition(const TextPosition(offset: 2)),
          TextSelection(baseOffset: 0, extentOffset: lineText.length),
        );
      }, variant: platforms);
    }

    testWidgets('move the caret to the ends of each part of a line that '
        'wraps', (tester) async {
      // An editor narrow enough for the line to wrap inside its right-to-left
      // text.
      tester.view.physicalSize = Size(
        260 * tester.view.devicePixelRatio,
        600 * tester.view.devicePixelRatio,
      );
      addTearDown(tester.view.resetPhysicalSize);
      const lineText = 'abc defg אבגד הוזח';
      final (:controller, scrollController: _) = await _pumpEditorWithMenu(
        tester,
        const [
          {'insert': '$lineText\n'},
        ],
      );
      // The ends of each part of the line after the text engine wraps it.
      final paragraph = tester.renderObject<RenderParagraph>(
        find
            .descendant(
              of: find.byType(QuillEditor),
              matching: find.byType(RichText),
            )
            .first,
      );
      final painter = TextPainter(
        text: paragraph.text,
        textAlign: paragraph.textAlign,
        textDirection: paragraph.textDirection,
        textScaler: paragraph.textScaler,
        locale: paragraph.locale,
        strutStyle: paragraph.strutStyle,
        textWidthBasis: paragraph.textWidthBasis,
        textHeightBehavior: paragraph.textHeightBehavior,
      )..layout(maxWidth: paragraph.constraints.maxWidth);
      addTearDown(painter.dispose);
      expect(painter.computeLineMetrics(), hasLength(2));

      for (var caretOffset = 0; caretOffset <= lineText.length; caretOffset++) {
        final lineRange = painter.getLineBoundary(
          TextPosition(offset: caretOffset),
        );
        for (final (key, expectedOffset) in [
          (LogicalKeyboardKey.end, lineRange.end),
          (LogicalKeyboardKey.home, lineRange.start),
        ]) {
          controller.updateSelection(
            TextSelection.collapsed(offset: caretOffset),
            ChangeSource.local,
          );
          await tester.pumpAndSettle();
          await tester.sendKeyEvent(key);
          await tester.pumpAndSettle();
          expect(
            controller.selection.extentOffset,
            expectedOffset,
            reason: '$key from $caretOffset',
          );
        }
      }
    }, variant: platforms);

    testWidgets('do not move the caret on an empty line', (tester) async {
      final (:controller, scrollController: _) = await _pumpEditorWithMenu(
        tester,
        const [
          {'insert': 'First line\n\nThird line\n'},
        ],
      );
      for (final key in [LogicalKeyboardKey.end, LogicalKeyboardKey.home]) {
        controller.updateSelection(
          const TextSelection.collapsed(offset: 11),
          ChangeSource.local,
        );
        await tester.pumpAndSettle();
        await tester.sendKeyEvent(key);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(
          (controller.selection.isCollapsed, controller.selection.extentOffset),
          (true, 11),
        );
      }
    }, variant: platforms);

    group(
      '2808 - RenderEditor selection geometry handles invalid and stale offsets safely',
      () {
        testWidgets(
          'returns empty endpoints for invalid sentinel and clamps stale oversized offsets',
          (tester) async {
            final controller = await _pumpEditor(tester, const [
              {'insert': 'First paragraph\n\nLast paragraph\n'},
            ]);
            final renderEditor = _getRenderEditor(tester);

            // Invalid selection sentinel (-1) must produce no endpoints.
            expect(
              renderEditor.getEndpointsForSelection(
                const TextSelection.collapsed(offset: -1),
              ),
              isEmpty,
            );

            // Valid normal and empty-line selections still produce endpoints.
            expect(
              renderEditor.getEndpointsForSelection(
                const TextSelection.collapsed(offset: 5),
              ),
              hasLength(1),
            );
            expect(
              renderEditor.getEndpointsForSelection(
                const TextSelection.collapsed(offset: 16),
              ),
              hasLength(1),
            );
            expect(
              renderEditor.getEndpointsForSelection(
                const TextSelection(baseOffset: 0, extentOffset: 20),
              ),
              hasLength(2),
            );

            // Stale oversized offset matches clamped selection at document end - 1.
            final staleEndpoints = renderEditor.getEndpointsForSelection(
              const TextSelection(baseOffset: 0, extentOffset: 999),
            );
            final validEndpoints = renderEditor.getEndpointsForSelection(
              TextSelection(
                baseOffset: 0,
                extentOffset: controller.document.length - 1,
              ),
            );
            expect(
              staleEndpoints.map((point) => point.point),
              orderedEquals(validEndpoints.map((point) => point.point)),
            );

            expect(
              () => renderEditor.preferredLineHeight(
                const TextPosition(offset: -10),
              ),
              returnsNormally,
            );
            expect(
              () => renderEditor.getTextPositionAbove(
                const TextPosition(offset: -5),
              ),
              returnsNormally,
            );
            expect(
              () => renderEditor.getTextPositionBelow(
                const TextPosition(offset: 999),
              ),
              returnsNormally,
            );
            final lineBox = renderEditor.childAtPosition(
              const TextPosition(offset: -84),
            );
            expect(
              lineBox
                  .globalToLocalPosition(const TextPosition(offset: -84))
                  .offset,
              0,
            );
            expect(
              () => lineBox.getLocalRectForCaret(
                const TextPosition(offset: -8),
              ),
              returnsNormally,
            );
            expect(tester.takeException(), isNull);
          },
        );

        testWidgets('painting selection across an empty line does not throw', (
          tester,
        ) async {
          final controller = await _pumpEditor(tester, const [
            {'insert': 'First\n\nSecond\n'},
          ]);
          controller.updateSelection(
            const TextSelection(baseOffset: 0, extentOffset: 10),
            ChangeSource.local,
          );
          await tester.pump();
          expect(tester.takeException(), isNull);

          controller.updateSelection(
            const TextSelection.collapsed(offset: 6),
            ChangeSource.local,
          );
          await tester.pump();
          expect(tester.takeException(), isNull);
        });

        testWidgets(
          'selection waits for newly inserted list line to be laid out',
          (tester) async {
            final controller = await _pumpEditor(tester, const [
              {'insert': 'First'},
              {
                'insert': '\n',
                'attributes': {'list': 'bullet'},
              },
              {'insert': 'Second'},
              {
                'insert': '\n',
                'attributes': {'list': 'bullet'},
              },
            ]);
            final renderEditor = _getRenderEditor(tester);
            expect(
              renderEditor.getEndpointsForSelection(
                const TextSelection(baseOffset: 0, extentOffset: 8),
              ),
              hasLength(2),
            );

            // Add a new list line without pumping the editor rebuild.
            controller.replaceText(
              3,
              0,
              '\n',
              const TextSelection.collapsed(offset: 4),
            );
            const expanded = TextSelection(baseOffset: 0, extentOffset: 4);
            const collapsed = TextSelection.collapsed(offset: 4);
            expect(renderEditor.getEndpointsForSelection(expanded), isEmpty);
            expect(renderEditor.getEndpointsForSelection(collapsed), isEmpty);

            await tester.pump();
            expect(
              renderEditor.getEndpointsForSelection(expanded),
              hasLength(2),
            );
            expect(
              renderEditor.getEndpointsForSelection(collapsed),
              hasLength(1),
            );
            expect(tester.takeException(), isNull);
          },
        );
      },
    );
  });
}

/// Builds and shows a focused [QuillEditor] for [documentJson], without a
/// context menu. The context menu would otherwise cover part of the touch area
/// of a selection handle.
///
/// If [withAppBar] is `true`, an [AppBar] is shown above the editor. If
/// [editorHeight] is given, the editor has that height and is at the top of
/// the screen. If [outerScrollController] is given, the editor does not scroll
/// itself. Instead, it is inside a [SingleChildScrollView] that
/// [outerScrollController] scrolls. If [appBuilder] is given, it wraps the
/// app's [Navigator], as [MaterialApp.builder] does. [onTapOutside] is passed
/// to the editor's configuration.
Future<QuillController> _pumpEditor(
  WidgetTester tester,
  List<Map<String, Object>> documentJson, {
  Iterable<EmbedBuilder>? embedBuilders,
  QuillMagnifierBuilder? quillMagnifierBuilder,
  bool withAppBar = false,
  double? editorHeight,
  ScrollController? outerScrollController,
  TransitionBuilder? appBuilder,
  void Function(PointerDownEvent event, FocusNode focusNode)? onTapOutside,
}) async {
  final controller = QuillController(
    document: Document.fromJson(documentJson),
    selection: const TextSelection.collapsed(offset: 0),
  );
  final focusNode = FocusNode();
  final scrollController = ScrollController();
  addTearDown(controller.dispose);
  addTearDown(focusNode.dispose);
  addTearDown(scrollController.dispose);
  final quillEditor = QuillEditor(
    controller: controller,
    focusNode: focusNode,
    scrollController: scrollController,
    config: QuillEditorConfig(
      padding: const EdgeInsets.all(16),
      scrollable: outerScrollController == null,
      contextMenuBuilder: (_, _) => const SizedBox.shrink(),
      embedBuilders: embedBuilders,
      quillMagnifierBuilder: quillMagnifierBuilder,
      onTapOutside: onTapOutside,
    ),
  );
  final editor = outerScrollController == null
      ? quillEditor
      : SingleChildScrollView(
          controller: outerScrollController,
          child: quillEditor,
        );
  final body = editorHeight == null
      ? editor
      : Column(
          children: [
            SizedBox(
              height: editorHeight,
              width: double.infinity,
              child: editor,
            ),
          ],
        );
  // Remove any earlier editor first, so that each call of this function
  // creates a new editor.
  await tester.pumpWidget(const SizedBox());
  await tester.pumpWidget(
    withAppBar
        ? QuillTestApp.home(
            Scaffold(
              appBar: AppBar(title: const Text('Notes')),
              body: body,
            ),
            builder: appBuilder,
          )
        : QuillTestApp.withScaffold(body, builder: appBuilder),
  );
  focusNode.requestFocus();
  await tester.pumpAndSettle();
  return controller;
}

RenderEditor _getRenderEditor(WidgetTester tester) => tester
    .state<QuillEditorState>(find.byType(QuillEditor))
    .editableTextKey
    .currentState!
    .renderEditor;

/// Returns the middle of the caret at [offset], in global coordinates.
///
/// The x comes from a collapsed selection. `RenderEditor.getLocalRectForCaret`
/// ignores the line's horizontal offset.
Offset _getCaretCenter(WidgetTester tester, int offset) {
  final renderEditor = _getRenderEditor(tester);
  final position = TextPosition(offset: offset);
  return renderEditor.localToGlobal(
    Offset(
      renderEditor
          .getEndpointsForSelection(TextSelection.fromPosition(position))
          .first
          .point
          .dx,
      renderEditor.getLocalRectForCaret(position).center.dy,
    ),
  );
}

int _getLineStart(QuillController controller, int line) {
  final text = controller.document.toPlainText();
  return [0, for (final newline in '\n'.allMatches(text)) newline.end][line];
}

int _getLineIndex(QuillController controller, int offset) => '\n'
    .allMatches(controller.document.toPlainText().substring(0, offset))
    .length;

/// Selects the middle word of [line] with the usual gesture of the platform.
/// This is a long press, or a double tap on iOS, where a long press only moves
/// the caret. Selecting the word in code would not show the selection
/// handles.
///
/// [wordPattern] finds the words of the line. By default, it finds runs of
/// Latin letters.
Future<TextSelection> _selectMiddleWord(
  WidgetTester tester,
  QuillController controller,
  int line, {
  RegExp? wordPattern,
}) async {
  final lineStart = _getLineStart(controller, line);
  final text = controller.document.toPlainText();
  final wordMatches = (wordPattern ?? RegExp('[A-Za-z]+'))
      .allMatches(text.substring(lineStart, text.indexOf('\n', lineStart)))
      .toList();
  final middleWordMatch = wordMatches[wordMatches.length ~/ 2];
  final wordCenter = _getCaretCenter(
    tester,
    lineStart + (middleWordMatch.start + middleWordMatch.end) ~/ 2,
  );
  if (defaultTargetPlatform == TargetPlatform.iOS) {
    await tester.tapAt(wordCenter);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tapAt(wordCenter);
  } else {
    await tester.longPressAt(wordCenter);
  }
  await tester.pumpAndSettle();
  expect(
    (controller.selection.start, controller.selection.end),
    (lineStart + middleWordMatch.start, lineStart + middleWordMatch.end),
  );
  return controller.selection;
}

/// Returns the touch area of the start or end selection handle. The touch area
/// is larger than the handle that is drawn.
Rect _getSelectionHandleTouchArea(
  WidgetTester tester, {
  required bool isStart,
}) {
  final handles = find.byWidgetPredicate(
    (widget) => widget.runtimeType.toString() == '_TextSelectionHandleOverlay',
  );
  expect(handles, findsNWidgets(2));
  return tester.getRect(
    find
        .descendant(
          of: handles.at(isStart ? 0 : 1),
          matching: find.byType(GestureDetector),
        )
        .first,
  );
}

/// Returns the middle of the line at the start or end of the selection, in
/// global coordinates. When that handle is dragged, the selection moves from
/// this point, wherever the finger is placed on the handle.
Offset _getLineMiddleAtHandle(
  WidgetTester tester,
  QuillController controller, {
  required bool isStart,
}) {
  final renderEditor = _getRenderEditor(tester);
  final selection = controller.selection;
  final endpoints = renderEditor.getEndpointsForSelection(selection);
  final lineHeight = renderEditor.preferredLineHeight(
    TextPosition(offset: isStart ? selection.start : selection.end),
  );
  return renderEditor.localToGlobal(
    (isStart ? endpoints.first : endpoints.last).point.translate(
      0,
      -lineHeight / 2,
    ),
  );
}

/// Builds a tall box for an embed, either inline or as a block.
class _TallEmbedBuilder extends EmbedBuilder {
  const _TallEmbedBuilder({required this.expanded});

  static const type = 'tall';
  static const boxKey = ValueKey('tall-embed');

  @override
  final bool expanded;

  @override
  String get key => type;

  @override
  Widget build(BuildContext context, EmbedContext embedContext) =>
      const SizedBox(key: boxKey, width: 160, height: 200);
}

/// Checks that the dragged end of [before] has moved away from the other end
/// and is still on [line], and that the other end has not changed.
void _expectDraggedEndMovedOnLine(
  QuillController controller,
  TextSelection before, {
  required bool isStart,
  required int line,
  String? reason,
}) {
  final after = controller.selection;
  if (isStart) {
    expect(after.end, before.end, reason: reason);
    expect(after.start, lessThan(before.start), reason: reason);
    expect(_getLineIndex(controller, after.start), line, reason: reason);
  } else {
    expect(after.start, before.start, reason: reason);
    expect(after.end, greaterThan(before.end), reason: reason);
    expect(_getLineIndex(controller, after.end - 1), line, reason: reason);
  }
}

/// A magnifier builder that adds each point it receives to [magnifierPoints].
QuillMagnifierBuilder _createRecordingMagnifierBuilder(
  List<Offset> magnifierPoints,
) => (point) {
  magnifierPoints.add(point);
  return defaultQuillMagnifierBuilder(point);
};

/// Begins dragging the start or end handle, and keeps the finger on the
/// screen. The finger starts at [heightFraction] of the height of the handle's
/// touch area. It then moves along the line, away from the other handle, far
/// enough for the drag to be recognized. [kind] is the kind of pointer that
/// drags, such as a stylus instead of a finger.
Future<TestGesture> _beginDraggingHandle(
  WidgetTester tester, {
  required bool isStart,
  double heightFraction = 0.5,
  PointerDeviceKind kind = PointerDeviceKind.touch,
}) async {
  final touchArea = _getSelectionHandleTouchArea(tester, isStart: isStart);
  final gesture = await tester.startGesture(
    Offset(
      touchArea.center.dx,
      touchArea.top + touchArea.height * heightFraction,
    ),
    kind: kind,
  );
  for (var i = 0; i < 5; i++) {
    await gesture.moveBy(Offset(isStart ? -10 : 10, 0));
    await tester.pump(const Duration(milliseconds: 16));
  }
  return gesture;
}

/// Returns the vertical middle of [line], in global coordinates. It is
/// measured from the caret at the start of the line.
double _getLineMiddleY(
  WidgetTester tester,
  QuillController controller,
  int line,
) {
  final renderEditor = _getRenderEditor(tester);
  final position = TextPosition(offset: _getLineStart(controller, line));
  final caretBottom = renderEditor
      .getEndpointsForSelection(TextSelection.fromPosition(position))
      .first
      .point;
  return renderEditor
      .localToGlobal(
        caretBottom.translate(
          0,
          -renderEditor.preferredLineHeight(position) / 2,
        ),
      )
      .dy;
}

/// Returns the left and right ends of the text of [line], in global
/// coordinates. The line must not be empty, and its text must fit on one line
/// on the screen.
({double left, double right}) _getLineEnds(
  WidgetTester tester,
  QuillController controller,
  int line,
) {
  final renderEditor = _getRenderEditor(tester);
  final lineStart = _getLineStart(controller, line);
  final [left, right] = renderEditor.getEndpointsForSelection(
    TextSelection(
      baseOffset: lineStart,
      extentOffset: controller.document.toPlainText().indexOf('\n', lineStart),
    ),
  );
  return (
    left: renderEditor.localToGlobal(left.point).dx,
    right: renderEditor.localToGlobal(right.point).dx,
  );
}

/// A bar as tall as a row of the toolbar.
const _toolbarRow = SizedBox(
  height: 48,
  width: double.infinity,
  child: ColoredBox(color: Colors.blue),
);

/// Creates a document of [lineCount] lines of the same short text.
List<Map<String, Object>> _createLinesJson(int lineCount) => [
  {
    'insert':
        '${[for (var line = 1; line <= lineCount; line++) 'Line $line alpha bravo charlie'].join('\n')}\n',
  },
];

/// Builds and shows an editor with the default context menu, as in the example
/// app. The editor is below an app bar and next to a bar as tall as a toolbar
/// row.
///
/// With [outerScrollController], the editor does not scroll itself. It is then
/// in a [ListView] when [isInListView] is true, and in a
/// [SingleChildScrollView] otherwise. [onBarTap] is called when the bar is
/// tapped.
Future<({QuillController controller, ScrollController scrollController})>
_pumpEditorWithMenu(
  WidgetTester tester,
  List<Map<String, Object>> documentJson, {
  bool withAppBar = true,
  bool isBarBelow = false,
  ScrollController? outerScrollController,
  bool isInListView = false,
  String? placeholder,
  VoidCallback? onBarTap,
  List<EmbedBuilder> embedBuilders = const [],
}) {
  final bar = GestureDetector(onTap: onBarTap, child: _toolbarRow);
  return _pumpEditorInScreen(
    tester,
    documentJson,
    config: QuillEditorConfig(
      padding: const EdgeInsets.all(16),
      scrollable: outerScrollController == null,
      placeholder: placeholder,
      embedBuilders: embedBuilders,
    ),
    buildScreen: (editor) => Scaffold(
      appBar: withAppBar ? AppBar(title: const Text('Notes')) : null,
      body: SafeArea(
        child: Column(
          children: [
            if (!isBarBelow) bar,
            Expanded(
              child: outerScrollController == null
                  ? editor
                  : isInListView
                  ? ListView(
                      controller: outerScrollController,
                      children: [editor],
                    )
                  : SingleChildScrollView(
                      controller: outerScrollController,
                      child: editor,
                    ),
            ),
            if (isBarBelow) bar,
          ],
        ),
      ),
    ),
  );
}

/// Builds and shows an editor of 60 lines below a pinned app bar. The editor
/// does not scroll itself. It is inside a scroll view that uses
/// [outerScrollController].
Future<({QuillController controller, ScrollController scrollController})>
_pumpEditorUnderPinnedAppBar(
  WidgetTester tester,
  ScrollController outerScrollController,
) => _pumpEditorInScreen(
  tester,
  _createLinesJson(60),
  config: const QuillEditorConfig(
    padding: EdgeInsets.all(16),
    scrollable: false,
  ),
  buildScreen: (editor) => Scaffold(
    body: CustomScrollView(
      controller: outerScrollController,
      slivers: [
        const SliverAppBar(
          pinned: true,
          expandedHeight: 150,
          title: Text('Notes'),
        ),
        SliverToBoxAdapter(child: editor),
      ],
    ),
  ),
);

/// Builds and shows an editor of 60 lines below a pinned app bar of the
/// smallest height. The editor does not scroll itself. It is inside a scroll
/// view that uses [outerScrollController].
Future<({QuillController controller, ScrollController scrollController})>
_pumpEditorUnderSmallPinnedAppBar(
  WidgetTester tester,
  ScrollController outerScrollController,
) => _pumpEditorInScreen(
  tester,
  _createLinesJson(60),
  config: const QuillEditorConfig(
    padding: EdgeInsets.all(16),
    scrollable: false,
  ),
  buildScreen: (editor) => Scaffold(
    body: CustomScrollView(
      controller: outerScrollController,
      slivers: [
        const SliverAppBar(pinned: true, title: Text('Notes')),
        SliverToBoxAdapter(child: editor),
      ],
    ),
  ),
);

/// Builds and shows an editor of 60 lines below a pinned header. Both are in a
/// [SliverMainAxisGroup]. The editor does not scroll itself. It is inside a
/// scroll view that uses [outerScrollController].
Future<({QuillController controller, ScrollController scrollController})>
_pumpEditorInSliverGroup(
  WidgetTester tester,
  ScrollController outerScrollController,
) => _pumpEditorInScreen(
  tester,
  _createLinesJson(60),
  config: const QuillEditorConfig(
    padding: EdgeInsets.all(16),
    scrollable: false,
  ),
  buildScreen: (editor) => Scaffold(
    body: CustomScrollView(
      controller: outerScrollController,
      slivers: [
        const SliverToBoxAdapter(child: SizedBox(height: 40)),
        SliverMainAxisGroup(
          slivers: [
            SliverPersistentHeader(
              pinned: true,
              delegate: _PinnedHeaderDelegate(),
            ),
            SliverToBoxAdapter(child: editor),
          ],
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 2000)),
      ],
    ),
  ),
);

/// Builds and shows an editor of 2 lines in a pinned header below a pinned app
/// bar. The editor does not scroll itself. It is inside a scroll view that uses
/// [outerScrollController].
Future<({QuillController controller, ScrollController scrollController})>
_pumpEditorInPinnedHeader(
  WidgetTester tester,
  ScrollController outerScrollController,
) => _pumpEditorInScreen(
  tester,
  _createLinesJson(2),
  config: const QuillEditorConfig(
    padding: EdgeInsets.all(16),
    scrollable: false,
  ),
  buildScreen: (editor) => Scaffold(
    body: CustomScrollView(
      controller: outerScrollController,
      slivers: [
        const SliverAppBar(pinned: true, title: Text('Notes')),
        SliverPersistentHeader(
          pinned: true,
          delegate: _EditorHeaderDelegate(editor),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 2000)),
      ],
    ),
  ),
);

/// Builds and shows an editor of 6 lines after a header in a horizontal scroll
/// view. The header is pinned at the left. The horizontal scroll view uses
/// [innerScrollController] and is inside a vertical scroll view. The editor
/// does not scroll itself.
Future<({QuillController controller, ScrollController scrollController})>
_pumpEditorInHorizontalScrollView(
  WidgetTester tester,
  ScrollController innerScrollController,
) => _pumpEditorInScreen(
  tester,
  _createLinesJson(6),
  config: const QuillEditorConfig(
    padding: EdgeInsets.all(16),
    scrollable: false,
  ),
  buildScreen: (editor) => Scaffold(
    body: CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: SizedBox(
            height: 400,
            child: CustomScrollView(
              controller: innerScrollController,
              scrollDirection: Axis.horizontal,
              slivers: [
                SliverPersistentHeader(
                  pinned: true,
                  delegate: _PinnedHeaderDelegate(),
                ),
                SliverToBoxAdapter(child: SizedBox(width: 600, child: editor)),
                const SliverToBoxAdapter(child: SizedBox(width: 2000)),
              ],
            ),
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 2000)),
      ],
    ),
  ),
);

/// Builds and shows an editor below an app bar that is shown while
/// [isAppBarShown] is true. A test can then move the editor without any change
/// of its controller.
Future<({QuillController controller, ScrollController scrollController})>
_pumpEditorBelowHidableAppBar(
  WidgetTester tester,
  List<Map<String, Object>> documentJson,
  ValueNotifier<bool> isAppBarShown,
) => _pumpEditorInScreen(
  tester,
  documentJson,
  buildScreen: (editor) => ValueListenableBuilder<bool>(
    valueListenable: isAppBarShown,
    builder: (context, isShown, child) => Scaffold(
      appBar: isShown ? AppBar(title: const Text('Notes')) : null,
      body: child,
    ),
    child: editor,
  ),
);

/// Builds and shows an editor of 60 lines that a widget scales by [editorScale]
/// from its top-left corner. The view is tall enough for each tested menu to
/// fit where it is placed.
Future<({QuillController controller, ScrollController scrollController})>
_pumpScaledEditor(WidgetTester tester, ValueNotifier<double> editorScale) {
  tester.view.physicalSize = Size(
    800 * tester.view.devicePixelRatio,
    1000 * tester.view.devicePixelRatio,
  );
  addTearDown(tester.view.resetPhysicalSize);
  return _pumpEditorInScreen(
    tester,
    _createLinesJson(60),
    buildScreen: (editor) => ValueListenableBuilder<double>(
      valueListenable: editorScale,
      builder: (context, scale, child) => Transform.scale(
        scale: scale,
        alignment: Alignment.topLeft,
        child: child,
      ),
      child: editor,
    ),
  );
}

/// Builds and shows an editor with the default context menu inside the widgets
/// that [buildScreen] places around it, and gives the editor focus.
Future<({QuillController controller, ScrollController scrollController})>
_pumpEditorInScreen(
  WidgetTester tester,
  List<Map<String, Object>> documentJson, {
  required Widget Function(Widget editor) buildScreen,
  QuillEditorConfig config = const QuillEditorConfig(
    padding: EdgeInsets.all(16),
  ),
}) async {
  final controller = QuillController(
    document: Document.fromJson(documentJson),
    selection: const TextSelection.collapsed(offset: 0),
  );
  final focusNode = FocusNode();
  final scrollController = ScrollController();
  addTearDown(controller.dispose);
  addTearDown(focusNode.dispose);
  addTearDown(scrollController.dispose);
  await tester.pumpWidget(
    QuillTestApp.home(
      buildScreen(
        QuillEditor(
          controller: controller,
          focusNode: focusNode,
          scrollController: scrollController,
          config: config,
        ),
      ),
    ),
  );
  focusNode.requestFocus();
  await tester.pumpAndSettle();
  return (controller: controller, scrollController: scrollController);
}

/// Returns the offset at which [word] first occurs on [line] or after it.
int _getWordStart(
  QuillController controller, {
  required int line,
  String word = 'bravo',
}) => controller.document.toPlainText().indexOf(
  word,
  _getLineStart(controller, line),
);

/// Returns the first line whose middle is not above [y], in global
/// coordinates.
int _getFirstLineBelow(
  WidgetTester tester,
  QuillController controller,
  double y,
) {
  var line = 0;
  while (_getCaretCenter(tester, _getLineStart(controller, line)).dy < y) {
    line++;
  }
  return line;
}

/// Selects [word] on [line] with a long press.
Future<void> _longPressWord(
  WidgetTester tester,
  QuillController controller, {
  required int line,
  String word = 'bravo',
}) async {
  final wordStart = _getWordStart(controller, line: line, word: word);
  await tester.longPressAt(
    _getCaretCenter(tester, wordStart + word.length ~/ 2),
  );
  await tester.pumpAndSettle();
  expect(
    (controller.selection.start, controller.selection.end),
    (wordStart, wordStart + word.length),
  );
}

/// Selects [word] on [line] as a user does. On Android, a long press selects
/// it. On iOS, a double tap selects it, because a long press there only places
/// the caret.
Future<void> _selectWord(
  WidgetTester tester,
  QuillController controller, {
  required int line,
  String word = 'bravo',
}) async {
  if (defaultTargetPlatform != TargetPlatform.iOS) {
    await _longPressWord(tester, controller, line: line, word: word);
    return;
  }
  final wordStart = _getWordStart(controller, line: line, word: word);
  final wordMiddle = _getCaretCenter(tester, wordStart + word.length ~/ 2);
  await tester.tapAt(wordMiddle);
  await tester.pump(const Duration(milliseconds: 50));
  await tester.tapAt(wordMiddle);
  await tester.pumpAndSettle();
  expect(
    (controller.selection.start, controller.selection.end),
    (wordStart, wordStart + word.length),
  );
}

/// Returns three values for the start or end selection handle: its opacity, the
/// rectangle in which it is drawn and whether it is shown at all. The rectangle
/// is in global coordinates.
({double opacity, Rect drawnRect, bool isShown}) _getSelectionHandleState(
  WidgetTester tester, {
  required bool isStart,
}) {
  final handles = find.byWidgetPredicate(
    (widget) => widget.runtimeType.toString() == '_TextSelectionHandleOverlay',
  );
  expect(handles, findsNWidgets(2));
  final handle = handles.at(isStart ? 0 : 1);
  return (
    opacity: tester
        .widget<FadeTransition>(
          find.descendant(of: handle, matching: find.byType(FadeTransition)),
        )
        .opacity
        .value,
    drawnRect: tester.getRect(
      find.descendant(of: handle, matching: find.byType(CustomPaint)).first,
    ),
    // A handle is shown only while the editor paints the layer that it
    // follows.
    isShown:
        tester
            .renderObject<RenderFollowerLayer>(
              find.descendant(
                of: handle,
                matching: find.byType(CompositedTransformFollower),
              ),
            )
            .link
            .leader !=
        null,
  );
}

/// Returns the rectangle that holds the buttons of the context menu, in global
/// coordinates.
Rect _getMenuRect(WidgetTester tester) {
  final buttons = find.byWidgetPredicate(
    (widget) =>
        widget is TextSelectionToolbarTextButton ||
        widget is CupertinoTextSelectionToolbarButton ||
        widget is DesktopTextSelectionToolbarButton ||
        widget is CupertinoDesktopTextSelectionToolbarButton,
  );
  expect(buttons, findsWidgets);
  return [
    for (final button in buttons.evaluate())
      tester.getRect(find.byWidget(button.widget)),
  ].reduce((rect, other) => rect.expandToInclude(other));
}

/// Double-clicks at [position] with a mouse. It then waits until a later click
/// can no longer be part of the double click.
Future<void> _doubleClickAt(WidgetTester tester, Offset position) async {
  await tester.tapAt(position, kind: PointerDeviceKind.mouse);
  await tester.pump(const Duration(milliseconds: 50));
  await tester.tapAt(position, kind: PointerDeviceKind.mouse);
  await tester.pump(kDoubleTapTimeout);
  await tester.pumpAndSettle();
}

/// Clicks at [position] with the secondary mouse button, as a right click. It
/// then waits until a later click can no longer be part of a double click.
Future<void> _rightClickAt(WidgetTester tester, Offset position) async {
  await tester.tapAt(
    position,
    buttons: kSecondaryMouseButton,
    kind: PointerDeviceKind.mouse,
  );
  await tester.pump(kDoubleTapTimeout);
  await tester.pumpAndSettle();
}

/// Selects "bravo" on [line] with a double click. It then right-clicks the word
/// after its first character. Returns the offset at which the word starts.
Future<int> _selectAndRightClickWord(
  WidgetTester tester,
  QuillController controller, {
  required int line,
}) async {
  final wordStart = _getWordStart(controller, line: line);
  await _doubleClickAt(tester, _getCaretCenter(tester, wordStart + 2));
  await _rightClickAt(tester, _getCaretCenter(tester, wordStart + 1));
  return wordStart;
}

/// Opens the menu of a caret with a long press and returns the offset of the
/// caret. The long press is to the right of the last line whose middle is at
/// least [margin] above the bottom of the editor.
Future<int> _openCaretMenuNearBottom(
  WidgetTester tester,
  QuillController controller, {
  double margin = 40,
}) async {
  final editorRect = tester.getRect(find.byType(QuillEditor));
  final line =
      _getFirstLineBelow(tester, controller, editorRect.bottom - margin) - 1;
  final lineEnd = _getLineStart(controller, line + 1) - 1;
  await tester.longPressAt(
    Offset(editorRect.right - 30, _getCaretCenter(tester, lineEnd).dy),
  );
  await tester.pumpAndSettle();
  expect(
    (controller.selection.isCollapsed, controller.selection.extentOffset),
    (true, lineEnd),
  );
  expect(find.byType(AdaptiveTextSelectionToolbar), findsOneWidget);
  return lineEnd;
}

/// Returns the label of the Select all button of the default context menu.
String _getSelectAllLabel() =>
    defaultTargetPlatform == TargetPlatform.iOS ? 'Select All' : 'Select all';

/// Makes the system clipboard hold [text] and no rich content until the end
/// of the test.
void _setUpPlainTextClipboard(WidgetTester tester, String text) {
  ClipboardServiceProvider.setInstance(_PlainTextClipboardService());
  addTearDown(ClipboardServiceProvider.setInstanceToDefault);
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    SystemChannels.platform,
    (call) async => switch (call.method) {
      'Clipboard.getData' => {'text': text},
      'Clipboard.hasStrings' => {'value': true},
      _ => null,
    },
  );
  addTearDown(
    () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      null,
    ),
  );
}

/// A clipboard service without rich content. A paste then uses the plain text
/// of the system clipboard.
class _PlainTextClipboardService extends ClipboardService {
  @override
  Future<String?> getHtmlText() async => null;

  @override
  Future<String?> getHtmlFile() async => null;

  @override
  Future<String?> getMarkdownFile() async => null;

  @override
  Future<Uint8List?> getImageFile() async => null;

  @override
  Future<Uint8List?> getGifFile() async => null;

  @override
  Future<void> copyImage(Uint8List imageBytes) async {}
}

/// A header of 80 px that stays in view when it is pinned.
class _PinnedHeaderDelegate extends SliverPersistentHeaderDelegate {
  @override
  double get minExtent => 80;

  @override
  double get maxExtent => 80;

  @override
  bool shouldRebuild(_PinnedHeaderDelegate oldDelegate) => false;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) => const SizedBox.expand(child: ColoredBox(color: Colors.blue));
}

/// A header of 120 px that holds [editor] and stays in view when it is pinned.
class _EditorHeaderDelegate extends SliverPersistentHeaderDelegate {
  _EditorHeaderDelegate(this.editor);

  final Widget editor;

  @override
  double get minExtent => 120;

  @override
  double get maxExtent => 120;

  @override
  bool shouldRebuild(_EditorHeaderDelegate oldDelegate) =>
      editor != oldDelegate.editor;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) => SizedBox.expand(
    child: ColoredBox(color: Colors.white, child: editor),
  );
}

/// A block embed that holds a horizontal list with its own scroll view.
class _ScrollingEmbedBuilder extends EmbedBuilder {
  static const embedKey = 'scrolling';

  @override
  String get key => embedKey;

  @override
  Widget build(BuildContext context, EmbedContext embedContext) =>
      const _ScrollingEmbed();
}

class _ScrollingEmbed extends StatelessWidget {
  const _ScrollingEmbed();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 60,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          for (var item = 0; item < 30; item++)
            SizedBox(
              width: 50,
              child: ColoredBox(color: item.isEven ? Colors.red : Colors.green),
            ),
        ],
      ),
    );
  }
}
