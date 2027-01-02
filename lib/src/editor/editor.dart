import 'dart:math' as math;

import 'package:flutter/cupertino.dart'
    show CupertinoTheme, cupertinoTextSelectionControls;
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../common/utils/platform.dart';
import '../controller/quill_controller.dart';
import '../document/attribute.dart';
import '../document/document.dart';
import '../document/nodes/container.dart' as container_node;
import '../document/nodes/leaf.dart';
import 'config/editor_config.dart';
import 'embed/embed_editor_builder.dart';
import 'raw_editor/config/raw_editor_config.dart';
import 'raw_editor/raw_editor.dart';
import 'widgets/box.dart';
import 'widgets/cursor.dart';
import 'widgets/delegate.dart';
import 'widgets/float_cursor.dart';
import 'widgets/text/text_selection.dart';

/// Base interface for editable render objects.
abstract class RenderAbstractEditor implements TextLayoutMetrics {
  TextSelection selectWordAtPosition(TextPosition position);

  TextSelection selectLineAtPosition(TextPosition position);

  /// Returns preferred line height at specified `position` in text.
  double preferredLineHeight(TextPosition position);

  /// Returns [Rect] for caret in local coordinates
  ///
  /// Useful to enforce visibility of full caret at given position
  Rect getLocalRectForCaret(TextPosition position);

  /// Returns the local coordinates of the endpoints of the given selection.
  ///
  /// If the selection is collapsed (and therefore occupies a single point), the
  /// returned list is of length one. Otherwise, the selection is not collapsed
  /// and the returned list is of length two. In this case, however, the two
  /// points might actually be co-located (e.g., because of a bidirectional
  /// selection that contains some text but whose ends meet in the middle).
  TextPosition getPositionForOffset(Offset offset);

  /// Returns the local coordinates of the endpoints of the given selection.
  ///
  /// If the selection is collapsed (and therefore occupies a single point), the
  /// returned list is of length one. Otherwise, the selection is not collapsed
  /// and the returned list is of length two. In this case, however, the two
  /// points might actually be co-located (e.g., because of a bidirectional
  /// selection that contains some text but whose ends meet in the middle).
  List<TextSelectionPoint> getEndpointsForSelection(
    TextSelection textSelection,
  );

  /// Sets the screen position of the floating cursor and the text position
  /// closest to the cursor.
  /// `resetLerpValue` drives the size of the floating cursor.
  /// See [EditorState.floatingCursorResetController].
  void setFloatingCursor(
    FloatingCursorDragState dragState,
    Offset lastBoundedOffset,
    TextPosition lastTextPosition, {
    double? resetLerpValue,
  });

  /// If [ignorePointer] is false (the default) then this method is called by
  /// the internal gesture recognizer's [TapGestureRecognizer.onTapDown]
  /// callback.
  ///
  /// When [ignorePointer] is true, an ancestor widget must respond to tap
  /// down events by calling this method.
  void handleTapDown(TapDownDetails details);

  /// Selects the set words of a paragraph in a given range of global positions.
  ///
  /// The first and last endpoints of the selection will always be at the
  /// beginning and end of a word respectively.
  ///
  /// {@macro flutter.rendering.editable.select}
  void selectWordsInRange(Offset from, Offset to, SelectionChangedCause cause);

  /// Move the selection to the beginning or end of a word.
  ///
  /// {@macro flutter.rendering.editable.select}
  void selectWordEdge(SelectionChangedCause cause);

  ///
  /// Returns the new selection. Note that the returned value may not be
  /// yet reflected in the latest widget state.
  ///
  /// Returns null if no change occurred.
  TextSelection? selectPositionAt({
    required Offset from,
    required SelectionChangedCause cause,
    Offset? to,
  });

  /// Select a word around the location of the last tap down.
  ///
  /// {@macro flutter.rendering.editable.select}
  void selectWord(SelectionChangedCause cause);

  /// Move selection to the location of the last tap down.
  ///
  /// {@template flutter.rendering.editable.select}
  /// This method is mainly used to translate user inputs in global positions
  /// into a [TextSelection]. When used in conjunction with a [EditableText],
  /// the selection change is fed back into [TextEditingController.selection].
  ///
  /// If you have a [TextEditingController], it's generally easier to
  /// programmatically manipulate its `value` or `selection` directly.
  /// {@endtemplate}
  void selectPosition({required SelectionChangedCause cause});
}

class QuillEditor extends StatefulWidget {
  /// Quick start guide:
  ///
  /// Instantiate a controller:
  /// ```dart
  /// QuillController _controller = QuillController.basic();
  /// ```
  ///
  /// Connect the controller to the `QuillEditor` and `QuillSimpleToolbar` widgets.
  ///
  /// ```dart
  /// QuillSimpleToolbar(
  ///   controller: _controller,
  /// ),
  /// Expanded(
  ///   child: QuillEditor.basic(
  ///     controller: _controller,
  ///   ),
  /// ),
  /// ```
  ///
  QuillEditor({
    required this.focusNode,
    required this.scrollController,
    required this.controller,
    this.config = const QuillEditorConfig(),
    super.key,
  }) {
    // Store editor config in the controller to pass them to the document to
    // support search within embed objects https://github.com/singerdmx/flutter-quill/pull/2090.
    // For internal use only, should not be exposed as a public API.
    controller.editorConfig = config;
  }

  factory QuillEditor.basic({
    required QuillController controller,
    Key? key,
    QuillEditorConfig config = const QuillEditorConfig(),
    FocusNode? focusNode,
    ScrollController? scrollController,
  }) {
    return QuillEditor(
      key: key,
      scrollController: scrollController ?? ScrollController(),
      focusNode: focusNode ?? FocusNode(),
      controller: controller,
      config: config,
    );
  }

  /// Controller object which establishes a link between a rich text document
  /// and this editor.
  final QuillController controller;

  /// The configurations for the editor widget.
  final QuillEditorConfig config;

  /// Controls whether this editor has keyboard focus.
  final FocusNode focusNode;

  /// The [ScrollController] to use when vertically scrolling the contents.
  final ScrollController scrollController;

  @override
  QuillEditorState createState() => QuillEditorState();
}

class QuillEditorState extends State<QuillEditor>
    implements EditorTextSelectionGestureDetectorBuilderDelegate {
  late GlobalKey<EditorState> _editorKey;
  late EditorTextSelectionGestureDetectorBuilder
  _selectionGestureDetectorBuilder;

  QuillController get controller => widget.controller;

  @Deprecated('Use config instead')
  QuillEditorConfig get configurations => widget.config;
  QuillEditorConfig get config => widget.config;

  /// {@macro drag_offset_notifier}
  final dragOffsetNotifier = isMobileApp ? ValueNotifier<Offset?>(null) : null;

  @override
  void initState() {
    super.initState();
    _editorKey = config.editorKey ?? GlobalKey<EditorState>();
    _selectionGestureDetectorBuilder =
        _QuillEditorSelectionGestureDetectorBuilder(
          this,
          config.detectWordBoundary,
        );

    final focusNode = widget.focusNode;

    if (config.autoFocus) {
      focusNode.requestFocus();
    }

    // Hide toolbar when the editor loses focus.
    focusNode.addListener(() {
      if (!focusNode.hasFocus) {
        _editorKey.currentState?.hideToolbar();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final selectionTheme =
        config.textSelectionThemeData ?? TextSelectionTheme.of(context);

    TextSelectionControls textSelectionControls;
    bool paintCursorAboveText;
    bool cursorOpacityAnimates;
    Offset? cursorOffset;
    Color? cursorColor;
    Color selectionColor;
    Radius? cursorRadius;

    if (theme.isCupertino) {
      final cupertinoTheme = CupertinoTheme.of(context);
      textSelectionControls = cupertinoTextSelectionControls;
      paintCursorAboveText = true;
      cursorOpacityAnimates = true;
      cursorColor ??= selectionTheme.cursorColor ?? cupertinoTheme.primaryColor;
      selectionColor =
          selectionTheme.selectionColor ??
          cupertinoTheme.primaryColor.withValues(alpha: 0.40);
      cursorRadius ??= const Radius.circular(2);
      cursorOffset = Offset(
        iOSHorizontalOffset / MediaQuery.devicePixelRatioOf(context),
        0,
      );
    } else {
      textSelectionControls = materialTextSelectionControls;
      paintCursorAboveText = false;
      cursorOpacityAnimates = false;
      cursorColor ??= selectionTheme.cursorColor ?? theme.colorScheme.primary;
      selectionColor =
          selectionTheme.selectionColor ??
          theme.colorScheme.primary.withValues(alpha: 0.40);
    }

    final showSelectionToolbar =
        config.enableInteractiveSelection && config.enableSelectionToolbar;

    final child = QuillRawEditor(
      key: _editorKey,
      controller: controller,
      dragOffsetNotifier: dragOffsetNotifier,
      config: QuillRawEditorConfig(
        characterShortcutEvents: widget.config.characterShortcutEvents,
        spaceShortcutEvents: widget.config.spaceShortcutEvents,
        onKeyPressed: widget.config.onKeyPressed,
        customLeadingBuilder: widget.config.customLeadingBlockBuilder,
        showCodeBlockLineNumbers: widget.config.showCodeBlockLineNumbers,
        focusNode: widget.focusNode,
        scrollController: widget.scrollController,
        scrollable: config.scrollable,
        enableAlwaysIndentOnTab: config.enableAlwaysIndentOnTab,
        scrollBottomInset: config.scrollBottomInset,
        padding: config.padding,
        readOnly: controller.readOnly,
        checkBoxReadOnly: config.checkBoxReadOnly,
        disableClipboard: config.disableClipboard,
        placeholder: config.placeholder,
        onLaunchUrl: config.onLaunchUrl,
        contextMenuBuilder: showSelectionToolbar
            ? (config.contextMenuBuilder ??
                  QuillRawEditorConfig.defaultContextMenuBuilder)
            : null,
        showSelectionHandles: isMobile,
        showCursor: config.showCursor ?? true,
        cursorStyle: CursorStyle(
          color: cursorColor,
          backgroundColor: Colors.grey,
          width: 2,
          radius: cursorRadius,
          offset: cursorOffset,
          paintAboveText: config.paintCursorAboveText ?? paintCursorAboveText,
          opacityAnimates: cursorOpacityAnimates,
        ),
        textCapitalization: config.textCapitalization,
        minHeight: config.minHeight,
        maxHeight: config.maxHeight,
        maxContentWidth: config.maxContentWidth,
        customStyles: config.customStyles,
        expands: config.expands,
        autoFocus: config.autoFocus,
        selectionColor: selectionColor,
        selectionCtrls: config.textSelectionControls ?? textSelectionControls,
        keyboardAppearance: config.keyboardAppearance,
        enableInteractiveSelection: config.enableInteractiveSelection,
        scrollPhysics: config.scrollPhysics,
        embedBuilder: _getEmbedBuilder,
        textSpanBuilder: config.textSpanBuilder,
        quillMagnifierBuilder: config.quillMagnifierBuilder,
        linkActionPickerDelegate: config.linkActionPickerDelegate,
        customStyleBuilder: config.customStyleBuilder,
        customRecognizerBuilder: config.customRecognizerBuilder,
        floatingCursorDisabled: config.floatingCursorDisabled,
        customShortcuts: config.customShortcuts,
        customActions: config.customActions,
        customLinkPrefixes: config.customLinkPrefixes,
        transformLink: config.transformLink,
        onTapOutsideEnabled: config.onTapOutsideEnabled,
        onTapOutside: config.onTapOutside,
        dialogTheme: config.dialogTheme,
        contentInsertionConfiguration: config.contentInsertionConfiguration,
        enableScribble: config.enableScribble,
        onScribbleActivated: config.onScribbleActivated,
        scribbleAreaInsets: config.scribbleAreaInsets,
        readOnlyMouseCursor: config.readOnlyMouseCursor,
        textInputAction: config.textInputAction,
        onPerformAction: config.onPerformAction,
      ),
    );

    final editor = selectionEnabled
        ? _selectionGestureDetectorBuilder.build(
            behavior: HitTestBehavior.translucent,
            detectWordBoundary: config.detectWordBoundary,
            child: child,
            dragOffsetNotifier: dragOffsetNotifier,
            quillMagnifierBuilder: config.quillMagnifierBuilder,
          )
        : child;

    if (kIsWeb) {
      // Intercept RawKeyEvent on Web to prevent it from propagating to parents
      // that might interfere with the editor key behavior, such as
      // SingleChildScrollView. Thanks to @wliumelb for the workaround.
      // See issue https://github.com/singerdmx/flutter-quill/issues/304
      return KeyboardListener(
        onKeyEvent: (_) {},
        focusNode: FocusNode(
          onKeyEvent: (node, event) => KeyEventResult.skipRemainingHandlers,
        ),
        child: editor,
      );
    }

    return editor;
  }

  EmbedBuilder _getEmbedBuilder(Embed node) {
    final builders = config.embedBuilders;

    if (builders != null) {
      for (final builder in builders) {
        if (builder.key == node.value.type) {
          return builder;
        }
      }
    }

    final unknownEmbedBuilder = config.unknownEmbedBuilder;
    if (unknownEmbedBuilder != null) {
      return unknownEmbedBuilder;
    }

    throw UnimplementedError(
      'Embeddable type "${node.value.type}" is not supported by supplied '
      'embed builders. You must pass your own builder function to '
      'embedBuilders property of QuillEditor or QuillField widgets or '
      'specify an unknownEmbedBuilder.',
    );
  }

  @override
  GlobalKey<EditorState> get editableTextKey => _editorKey;

  @override
  bool get forcePressEnabled => false;

  @override
  bool get selectionEnabled => config.enableInteractiveSelection;

  /// Throws [StateError] if [_editorKey] is not connected to [QuillRawEditor] correctly.
  ///
  /// See also: [Flutter currentState docs](https://github.com/flutter/flutter/blob/b8211b3d941f2dcaa2db22e4572b74ede620cced/packages/flutter/lib/src/widgets/framework.dart#L179-L181)
  EditorState get _requireEditorCurrentState {
    final currentState = _editorKey.currentState;
    if (currentState == null) {
      throw StateError(
        'The $EditorState is null, ensure the $_editorKey is associated correctly with $QuillRawEditor.',
      );
    }
    return currentState;
  }

  void _requestKeyboard() {
    _requireEditorCurrentState.requestKeyboard();
  }
}

class _QuillEditorSelectionGestureDetectorBuilder
    extends EditorTextSelectionGestureDetectorBuilder {
  _QuillEditorSelectionGestureDetectorBuilder(
    this._state,
    this._detectWordBoundary,
  ) : super(delegate: _state, detectWordBoundary: _detectWordBoundary);

  final QuillEditorState _state;
  final bool _detectWordBoundary;

  @override
  void onForcePressStart(ForcePressDetails details) {
    super.onForcePressStart(details);
    if (delegate.selectionEnabled && shouldShowSelectionToolbar) {
      editor!.showToolbar();
    }
  }

  @override
  void onForcePressEnd(ForcePressDetails details) {}

  @override
  void onSingleLongTapMoveUpdate(LongPressMoveUpdateDetails details) {
    if (_state.config.onSingleLongTapMoveUpdate != null) {
      if (renderEditor != null &&
          _state.config.onSingleLongTapMoveUpdate!(
            details,
            renderEditor!.getPositionForOffset,
          )) {
        return;
      }
    }
    if (!delegate.selectionEnabled) {
      return;
    }

    if (Theme.of(_state.context).isCupertino) {
      renderEditor!.selectPositionAt(
        from: details.globalPosition,
        cause: SelectionChangedCause.longPress,
      );
    } else {
      renderEditor!.selectWordsInRange(
        details.globalPosition - details.offsetFromOrigin,
        details.globalPosition,
        SelectionChangedCause.longPress,
      );
    }
  }

  bool _isPositionSelected(TapUpDetails details) {
    if (_state.controller.document.isEmpty()) {
      return false;
    }
    final pos = renderEditor!.getPositionForOffset(details.globalPosition);
    final result = editor!.widget.controller.document.querySegmentLeafNode(
      pos.offset,
    );
    final line = result.line;
    if (line == null) {
      return false;
    }
    final segmentLeaf = result.leaf;
    if (segmentLeaf == null && line.length == 1) {
      editor!.widget.controller.updateSelection(
        TextSelection.collapsed(offset: pos.offset),
        ChangeSource.local,
      );
      return true;
    }
    return false;
  }

  @override
  void onTapDown(TapDownDetails details) {
    if (_state.config.onTapDown != null) {
      if (renderEditor != null &&
          _state.config.onTapDown!(
            details,
            renderEditor!.getPositionForOffset,
          )) {
        return;
      }
    }
    super.onTapDown(details);
  }

  bool isShiftClick(PointerDeviceKind deviceKind) {
    final pressed = HardwareKeyboard.instance.logicalKeysPressed;
    return deviceKind == PointerDeviceKind.mouse &&
        (pressed.contains(LogicalKeyboardKey.shiftLeft) ||
            pressed.contains(LogicalKeyboardKey.shiftRight));
  }

  @override
  void onSingleTapUp(TapUpDetails details) {
    if (_state.config.onTapUp != null &&
        renderEditor != null &&
        _state.config.onTapUp!(details, renderEditor!.getPositionForOffset)) {
      return;
    }

    editor!.hideToolbar();

    try {
      if (delegate.selectionEnabled && !_isPositionSelected(details)) {
        if (isAppleOS || isDesktop) {
          // added isDesktop() to enable extend selection in Windows platform
          switch (details.kind) {
            case PointerDeviceKind.mouse:
            case PointerDeviceKind.stylus:
            case PointerDeviceKind.invertedStylus:
              // Precise devices should place the cursor at a precise position.
              // If `Shift` key is pressed then
              // extend current selection instead.
              if (isShiftClick(details.kind)) {
                renderEditor!
                  ..extendSelection(
                    details.globalPosition,
                    cause: SelectionChangedCause.tap,
                  )
                  ..onSelectionCompleted();
              } else {
                renderEditor!
                  ..selectPosition(cause: SelectionChangedCause.tap)
                  ..onSelectionCompleted();
              }

              break;
            case PointerDeviceKind.touch:
            case PointerDeviceKind.unknown:
              // On macOS/iOS/iPadOS a touch tap places the cursor at the edge
              // of the word.
              if (_detectWordBoundary) {
                renderEditor!
                  ..selectWordEdge(SelectionChangedCause.tap)
                  ..onSelectionCompleted();
              } else {
                renderEditor!
                  ..selectPosition(cause: SelectionChangedCause.tap)
                  ..onSelectionCompleted();
              }
              break;
            case PointerDeviceKind.trackpad:
              // TODO: Handle this case.
              break;
          }
        } else {
          renderEditor!
            ..selectPosition(cause: SelectionChangedCause.tap)
            ..onSelectionCompleted();
        }
      }
    } finally {
      _state._requestKeyboard();
    }
  }

  /// onSingleTapUp for mouse right click
  @override
  void onSecondarySingleTapUp(TapUpDetails details) {
    if (delegate.selectionEnabled && renderEditor != null) {
      if (isAppleOS && !_isOnSelection(details.globalPosition)) {
        // On macOS and iOS, a right click outside the selection selects the
        // word under the pointer. A TextField does the same. The menu then acts
        // on that word.
        renderEditor!.selectWordsInRange(
          details.globalPosition,
          null,
          SelectionChangedCause.tap,
        );
      } else if (renderEditor!.selection.isCollapsed) {
        renderEditor!.selectPositionAt(
          from: details.globalPosition,
          cause: SelectionChangedCause.longPress,
        );
      }
    }

    if (renderEditor?._hasFocus == false) {
      _state._requestKeyboard();
      SchedulerBinding.instance.addPostFrameCallback((_) {
        super.onSecondarySingleTapUp(details);
      });
      SchedulerBinding.instance.scheduleFrame();
    } else {
      super.onSecondarySingleTapUp(details);
    }
  }

  // Whether [globalPosition] is on the selection or at the caret. Flutter's
  // TextSelectionGestureDetectorBuilder makes the same check for a right click.
  bool _isOnSelection(Offset globalPosition) {
    final offset = renderEditor!.getPositionForOffset(globalPosition).offset;
    final selection = renderEditor!.selection;
    return selection.start <= offset && offset <= selection.end;
  }

  @override
  void onSingleLongTapStart(LongPressStartDetails details) {
    if (_state.config.onSingleLongTapStart != null) {
      if (renderEditor != null &&
          _state.config.onSingleLongTapStart!(
            details,
            renderEditor!.getPositionForOffset,
          )) {
        return;
      }
    }

    if (delegate.selectionEnabled) {
      if (Theme.of(_state.context).isCupertino) {
        renderEditor!.selectPositionAt(
          from: details.globalPosition,
          cause: SelectionChangedCause.longPress,
        );
      } else {
        renderEditor!.selectWord(SelectionChangedCause.longPress);
        Feedback.forLongPress(_state.context);
      }
    }
  }

  @override
  void onSingleLongTapEnd(LongPressEndDetails details) {
    if (_state.config.onSingleLongTapEnd != null) {
      if (renderEditor != null) {
        if (_state.config.onSingleLongTapEnd!(
          details,
          renderEditor!.getPositionForOffset,
        )) {
          return;
        }

        if (delegate.selectionEnabled) {
          renderEditor!.onSelectionCompleted();
        }
      }
    }
    super.onSingleLongTapEnd(details);
  }
}

/// Signature for the callback that reports when the user changes the selection
/// (including the cursor location).
///
/// Used by [RenderEditor.onSelectionChanged].
typedef TextSelectionChangedHandler =
    void Function(TextSelection selection, SelectionChangedCause cause);

/// Signature for the callback that reports when a selection action is actually
/// completed and ratified. Completion is defined as when the user input has
/// concluded for an entire selection action. For simple taps and keyboard input
/// events that change the selection, this callback is invoked immediately
/// following the TextSelectionChangedHandler. For long taps, the selection is
/// considered complete at the up event of a long tap. For drag selections, the
/// selection completes once the drag/pan event ends or is interrupted.
///
/// Used by [RenderEditor.onSelectionCompleted].
typedef TextSelectionCompletedHandler = void Function();

// The padding applied to text field. Used to determine the bounds when
// moving the floating cursor.
const EdgeInsets _kFloatingCursorAddedMargin = EdgeInsets.fromLTRB(4, 4, 4, 5);

// The additional size on the x and y axis with which to expand the prototype
// cursor to render the floating cursor in pixels.
const EdgeInsets _kFloatingCaretSizeIncrease = EdgeInsets.symmetric(
  horizontal: 0.5,
  vertical: 1,
);

/// Displays a document as a vertical list of document segments (lines
/// and blocks).
///
/// Children of [RenderEditor] must be instances of [RenderEditableBox].
class RenderEditor extends RenderEditableContainerBox
    with RelayoutWhenSystemFontsChangeMixin
    implements RenderAbstractEditor {
  RenderEditor({
    required this.document,
    required super.textDirection,
    required this._hasFocus,
    required this.selection,
    required this.scrollable,
    required this._startHandleLayerLink,
    required this._endHandleLayerLink,
    required super.padding,
    required this._cursorController,
    required this.onSelectionChanged,
    required this.onSelectionCompleted,
    required super.scrollBottomInset,
    required this.floatingCursorDisabled,
    ViewportOffset? offset,
    super.children,
    EdgeInsets floatingCursorAddedMargin = const EdgeInsets.fromLTRB(
      4,
      4,
      4,
      5,
    ),
    this._maxContentWidth,
  }) : _extendSelectionOrigin = selection,
       super(container: document.root);

  final CursorCont _cursorController;
  final bool floatingCursorDisabled;
  final bool scrollable;

  Document document;
  TextSelection selection;
  bool _hasFocus = false;
  LayerLink _startHandleLayerLink;
  LayerLink _endHandleLayerLink;

  /// Called when the selection changes.
  TextSelectionChangedHandler onSelectionChanged;
  TextSelectionCompletedHandler onSelectionCompleted;
  final ValueNotifier<bool> _selectionStartInViewport = ValueNotifier<bool>(
    true,
  );

  ValueListenable<bool> get selectionStartInViewport =>
      _selectionStartInViewport;

  ValueListenable<bool> get selectionEndInViewport => _selectionEndInViewport;
  final ValueNotifier<bool> _selectionEndInViewport = ValueNotifier<bool>(true);

  /// Returns the part of the screen where this editor can be seen, in local
  /// coordinates. This part is inside every scroll view around the editor. It
  /// does not include the part under a pinned header. Returns null when no
  /// scroll view is around the editor.
  ///
  /// The selection handles and the context menu stay inside this part.
  @internal
  Rect? getVisibleViewportRect() {
    Rect? visibleViewportRect;
    var viewport = RenderAbstractViewport.maybeOf(parent);
    while (viewport is RenderBox) {
      final viewportBox = viewport as RenderBox;
      if (!viewportBox.hasSize) {
        return null;
      }
      final viewportRect = MatrixUtils.transformRect(
        viewportBox.getTransformTo(this),
        _getUncoveredRect(viewportBox),
      );
      visibleViewportRect = visibleViewportRect == null
          ? viewportRect
          : _getRectInside(visibleViewportRect, viewportRect);
      viewport = RenderAbstractViewport.maybeOf(viewportBox.parent);
    }
    return visibleViewportRect;
  }

  // Returns the part of this editor that can be seen, in local coordinates.
  // When no part can be seen, the result has no area. It then lies on the edge
  // of the visible part that is closest to this editor.
  Rect _getVisibleRect() {
    final editorRect = Offset.zero & size;
    final viewportRect = getVisibleViewportRect();
    return viewportRect == null
        ? editorRect
        : _getRectInside(editorRect, viewportRect);
  }

  // Returns [rect] with each edge moved inside [bounds]. When the two do not
  // overlap, the result has no area. It then lies on the edge of [bounds] that
  // is closest to [rect].
  Rect _getRectInside(Rect rect, Rect bounds) => Rect.fromLTRB(
    rect.left.clamp(bounds.left, bounds.right),
    rect.top.clamp(bounds.top, bounds.bottom),
    rect.right.clamp(bounds.left, bounds.right),
    rect.bottom.clamp(bounds.top, bounds.bottom),
  );

  // Returns the part of [viewport] that no pinned header before this box
  // covers. An example of such a header is a pinned SliverAppBar. Headers
  // inside a SliverMainAxisGroup count too. The result is in the coordinates of
  // [viewport].
  Rect _getUncoveredRect(RenderBox viewport) {
    final viewportRect = Offset.zero & viewport.size;
    if (viewport is! RenderViewportBase) {
      return viewportRect;
    }
    SliverConstraints? constraints;
    var coveredExtent = 0.0;
    for (
      RenderObject? node = this;
      node != null && node != viewport;
      node = node.parent
    ) {
      if (node is RenderAbstractViewport) {
        // The slivers found so far belong to a scroll view inside [viewport].
        // Its covered part is removed when that scroll view is handled.
        constraints = null;
        coveredExtent = 0;
        continue;
      }
      if (node is! RenderSliver) {
        continue;
      }
      constraints = node.constraints;
      if (constraints.overlap <= 0) {
        continue;
      }
      // The overlap is measured from where the sliver starts in the layout.
      // That place is where the sliver starts to paint, minus its paint origin.
      // It is not the edge of the viewport while a pinned header above the
      // sliver still shrinks.
      final sliverRect = MatrixUtils.transformRect(
        node.getTransformTo(viewport),
        node.paintBounds,
      );
      final sliverStart = switch (applyGrowthDirectionToAxisDirection(
        constraints.axisDirection,
        constraints.growthDirection,
      )) {
        AxisDirection.down => sliverRect.top,
        AxisDirection.up => viewportRect.bottom - sliverRect.bottom,
        AxisDirection.right => sliverRect.left,
        AxisDirection.left => viewportRect.right - sliverRect.right,
      };
      coveredExtent = math.max(
        coveredExtent,
        sliverStart - (node.geometry?.paintOrigin ?? 0) + constraints.overlap,
      );
    }
    if (constraints == null || coveredExtent <= 0) {
      return viewportRect;
    }
    coveredExtent = math.min(
      coveredExtent,
      viewport.axis == Axis.vertical ? viewportRect.height : viewportRect.width,
    );
    return switch (applyGrowthDirectionToAxisDirection(
      constraints.axisDirection,
      constraints.growthDirection,
    )) {
      AxisDirection.down => EdgeInsets.only(top: coveredExtent),
      AxisDirection.up => EdgeInsets.only(bottom: coveredExtent),
      AxisDirection.right => EdgeInsets.only(left: coveredExtent),
      AxisDirection.left => EdgeInsets.only(right: coveredExtent),
    }.deflateRect(viewportRect);
  }

  void _updateSelectionExtentsVisibility(Rect visibleRegion) {
    final startPosition = TextPosition(
      offset: selection.start,
      affinity: selection.affinity,
    );
    final startOffset = _getOffsetForCaret(startPosition);
    // TODO(justinmc): https://github.com/flutter/flutter/issues/31495
    // Check if the selection is visible with an approximation because a
    // difference between rounded and unrounded values causes the caret to be
    // reported as having a slightly (< 0.5) negative y offset. This rounding
    // happens in paragraph.cc's layout and TextPainer's
    // _applyFloatingPointHack. Ideally, the rounding mismatch will be fixed and
    // this can be changed to be a strict check instead of an approximation.
    const visibleRegionSlop = 0.5;
    _selectionStartInViewport.value = visibleRegion
        .inflate(visibleRegionSlop)
        .contains(startOffset);

    final endPosition = TextPosition(
      offset: selection.end,
      affinity: selection.affinity,
    );
    final endOffset = _getOffsetForCaret(endPosition);
    _selectionEndInViewport.value = visibleRegion
        .inflate(visibleRegionSlop)
        .contains(endOffset);
  }

  // returns offset relative to this at which the caret will be painted
  // given a global TextPosition
  int _clampLocalOffset(
    RenderEditableBox child,
    int globalOffset, {
    bool useDocumentOffset = false,
  }) {
    final base =
        useDocumentOffset ? child.container.documentOffset : child.container.offset;
    final maxOffset = math.max(0, child.container.length - 1);
    return (globalOffset - base).clamp(0, maxOffset);
  }

  Offset _getOffsetForCaret(TextPosition position) {
    final child = childAtPosition(position);
    final childPosition = TextPosition(
      offset: _clampLocalOffset(child, position.offset, useDocumentOffset: true),
      affinity: position.affinity,
    );
    final boxParentData = child.parentData as BoxParentData;
    final localOffsetForCaret = child.getOffsetForCaret(childPosition);
    return boxParentData.offset + localOffsetForCaret;
  }

  void setDocument(Document doc) {
    if (document == doc) {
      return;
    }
    document = doc;
    markNeedsLayout();
  }

  void setHasFocus(bool h) {
    if (_hasFocus == h) {
      return;
    }
    _hasFocus = h;
    markNeedsSemanticsUpdate();
  }

  ViewportOffset? get offset => _offset;
  ViewportOffset? _offset;

  set offset(ViewportOffset? value) {
    if (_offset == value) return;
    if (attached) _offset?.removeListener(markNeedsPaint);
    _offset = value;
    if (attached) _offset?.addListener(markNeedsPaint);
    markNeedsLayout();
  }

  void setSelection(TextSelection t) {
    if (selection == t) {
      return;
    }
    selection = t;
    markNeedsPaint();

    if (!_shiftPressed && !_isDragging) {
      // Only update extend selection origin if Shift key is not pressed and
      // user is not dragging selection.
      _extendSelectionOrigin = selection;
    }
  }

  bool get _shiftPressed =>
      HardwareKeyboard.instance.logicalKeysPressed.contains(
        LogicalKeyboardKey.shiftLeft,
      ) ||
      HardwareKeyboard.instance.logicalKeysPressed.contains(
        LogicalKeyboardKey.shiftRight,
      );

  void setStartHandleLayerLink(LayerLink value) {
    if (_startHandleLayerLink == value) {
      return;
    }
    _startHandleLayerLink = value;
    markNeedsPaint();
  }

  void setEndHandleLayerLink(LayerLink value) {
    if (_endHandleLayerLink == value) {
      return;
    }
    _endHandleLayerLink = value;
    markNeedsPaint();
  }

  void setScrollBottomInset(double value) {
    if (scrollBottomInset == value) {
      return;
    }
    scrollBottomInset = value;
    markNeedsPaint();
  }

  double? _maxContentWidth;

  set maxContentWidth(double? value) {
    if (_maxContentWidth == value) return;
    _maxContentWidth = value;
    markNeedsLayout();
  }

  @override
  List<TextSelectionPoint> getEndpointsForSelection(
    TextSelection textSelection,
  ) {
    if (firstChild == null || !textSelection.isValid) {
      return const <TextSelectionPoint>[];
    }
    final maxOffset = math.max(0, container.length - 1);
    textSelection = textSelection.copyWith(
      baseOffset: textSelection.baseOffset.clamp(0, maxOffset),
      extentOffset: textSelection.extentOffset.clamp(0, maxOffset),
    );
    if (textSelection.isCollapsed) {
      final child = _matchingChildAtPosition(textSelection.extent);
      if (child == null) return const <TextSelectionPoint>[];
      final point = child.getBaseEndpointForSelection(
        localSelection(child.container, textSelection, true),
      );
      if (point == null) return const <TextSelectionPoint>[];
      return <TextSelectionPoint>[
        TextSelectionPoint(
          point.point + (child.parentData as BoxParentData).offset,
          point.direction,
        ),
      ];
    }

    final baseChild = _matchingChildAtPosition(
      TextPosition(offset: textSelection.start),
    );
    if (baseChild == null) return const <TextSelectionPoint>[];

    final baseParentData = baseChild.parentData as BoxParentData;
    final baseSelection = localSelection(
      baseChild.container,
      textSelection,
      true,
    );
    final basePoint = baseChild.getBaseEndpointForSelection(baseSelection);
    if (basePoint == null) return const <TextSelectionPoint>[];
    final globalBasePoint = TextSelectionPoint(
      basePoint.point + baseParentData.offset,
      basePoint.direction,
    );

    final extentChild = _matchingChildAtPosition(
      TextPosition(offset: textSelection.end),
    );
    if (extentChild == null) return const <TextSelectionPoint>[];

    final extentParentData = extentChild.parentData as BoxParentData;
    final extentSelection = localSelection(
      extentChild.container,
      textSelection,
      true,
    );
    final extentPoint = extentChild.getExtentEndpointForSelection(
      extentSelection,
    );
    if (extentPoint == null) return const <TextSelectionPoint>[];
    final globalExtentPoint = TextSelectionPoint(
      extentPoint.point + extentParentData.offset,
      extentPoint.direction,
    );

    return <TextSelectionPoint>[globalBasePoint, globalExtentPoint];
  }

  Offset? _lastTapDownPosition;

  /// The position of the last secondary tap down, such as a right click. It is
  /// in local coordinates. It is null before the first such tap and after a
  /// primary tap down.
  ///
  /// The context menu opens at this position.
  /// [RenderEditable.lastSecondaryTapDownPosition] is a global position
  /// instead. A local position keeps the menu at the clicked text when the
  /// layout moves the editor.
  @internal
  Offset? get lastSecondaryTapDownLocalPosition =>
      _lastSecondaryTapDownLocalPosition;
  Offset? _lastSecondaryTapDownLocalPosition;

  // Used on Desktop (mouse and keyboard enabled platforms) as base offset
  // for extending selection, either with combination of `Shift` + Click or
  // by dragging
  TextSelection? _extendSelectionOrigin;

  @override
  void handleTapDown(TapDownDetails details) {
    _lastTapDownPosition = details.globalPosition;
    // A menu that a primary gesture opens belongs at the selection. An example
    // of such a gesture is a long press. Flutter's RenderEditable keeps the
    // place of the earlier right click instead.
    _lastSecondaryTapDownLocalPosition = null;
  }

  /// Tracks the position of a secondary tap, such as a right click. The context
  /// menu then opens there, as with [RenderEditable.handleSecondaryTapDown].
  void handleSecondaryTapDown(TapDownDetails details) {
    _lastSecondaryTapDownLocalPosition = globalToLocal(details.globalPosition);
  }

  bool _isDragging = false;

  void handleDragStart(DragStartDetails details) {
    _isDragging = true;

    final newSelection = selectPositionAt(
      from: details.globalPosition,
      cause: SelectionChangedCause.drag,
    );

    if (newSelection == null) return;
    // Make sure to remember the origin for extend selection.
    _extendSelectionOrigin = newSelection;
  }

  void handleDragEnd(DragEndDetails details) {
    _isDragging = false;
    onSelectionCompleted();
  }

  @override
  void selectWordsInRange(
    Offset from,
    Offset? to,
    SelectionChangedCause cause,
  ) {
    final firstPosition = getPositionForOffset(from);
    final firstWord = selectWordAtPosition(firstPosition);
    final lastWord = to == null
        ? firstWord
        : selectWordAtPosition(getPositionForOffset(to));

    _handleSelectionChange(
      TextSelection(
        baseOffset: firstWord.base.offset,
        extentOffset: lastWord.extent.offset,
        affinity: firstWord.affinity,
      ),
      cause,
    );
  }

  void _handleSelectionChange(
    TextSelection nextSelection,
    SelectionChangedCause cause,
  ) {
    final focusingEmpty =
        nextSelection.baseOffset == 0 &&
        nextSelection.extentOffset == 0 &&
        !_hasFocus;
    if (nextSelection == selection &&
        cause != SelectionChangedCause.keyboard &&
        !focusingEmpty) {
      return;
    }
    onSelectionChanged(nextSelection, cause);
  }

  /// Extends current selection to the position closest to specified offset.
  void extendSelection(Offset to, {required SelectionChangedCause cause}) {
    /// The below logic does not exactly match the native version because
    /// we do not allow swapping of base and extent positions.
    assert(_extendSelectionOrigin != null);
    final position = getPositionForOffset(to);

    if (position.offset < _extendSelectionOrigin!.baseOffset) {
      _handleSelectionChange(
        TextSelection(
          baseOffset: position.offset,
          extentOffset: _extendSelectionOrigin!.extentOffset,
          affinity: selection.affinity,
        ),
        cause,
      );
    } else if (position.offset > _extendSelectionOrigin!.extentOffset) {
      _handleSelectionChange(
        TextSelection(
          baseOffset: _extendSelectionOrigin!.baseOffset,
          extentOffset: position.offset,
          affinity: selection.affinity,
        ),
        cause,
      );
    }
  }

  @override
  void selectWordEdge(SelectionChangedCause cause) {
    assert(_lastTapDownPosition != null);
    final position = getPositionForOffset(_lastTapDownPosition!);
    final child = childAtPosition(position);
    final nodeOffset = child.container.offset;
    final localPosition = TextPosition(
      offset: _clampLocalOffset(child, position.offset),
      affinity: position.affinity,
    );
    final localWord = child.getWordBoundary(localPosition);
    final word = TextRange(
      start: localWord.start + nodeOffset,
      end: localWord.end + nodeOffset,
    );

    // Don't change selection if the selected word is a placeholder.
    if (child.container.style.attributes.containsKey(
      Attribute.placeholder.key,
    )) {
      return;
    }

    if (position.offset - word.start <= 1 && word.end != position.offset) {
      _handleSelectionChange(
        TextSelection.collapsed(offset: word.start),
        cause,
      );
    } else {
      _handleSelectionChange(
        TextSelection.collapsed(
          offset: word.end,
          affinity: TextAffinity.upstream,
        ),
        cause,
      );
    }
  }

  @override
  TextSelection? selectPositionAt({
    required Offset from,
    required SelectionChangedCause cause,
    Offset? to,
  }) {
    final fromPosition = getPositionForOffset(from);
    final toPosition = to == null ? null : getPositionForOffset(to);

    var baseOffset = fromPosition.offset;
    var extentOffset = fromPosition.offset;
    if (toPosition != null) {
      baseOffset = math.min(fromPosition.offset, toPosition.offset);
      extentOffset = math.max(fromPosition.offset, toPosition.offset);
    }

    final newSelection = TextSelection(
      baseOffset: baseOffset,
      extentOffset: extentOffset,
      affinity: fromPosition.affinity,
    );

    // Call [onSelectionChanged] only when the selection actually changed.
    _handleSelectionChange(newSelection, cause);
    return newSelection;
  }

  @override
  void selectWord(SelectionChangedCause cause) {
    selectWordsInRange(_lastTapDownPosition!, null, cause);
  }

  @override
  void selectPosition({required SelectionChangedCause cause}) {
    selectPositionAt(from: _lastTapDownPosition!, cause: cause);
  }

  @override
  TextSelection selectWordAtPosition(TextPosition position) {
    final word = getWordBoundary(position);
    // When long-pressing past the end of the text, we want a collapsed cursor.
    if (position.offset >= word.end) {
      return TextSelection.fromPosition(position);
    }
    return TextSelection(baseOffset: word.start, extentOffset: word.end);
  }

  @override
  TextSelection selectLineAtPosition(TextPosition position) {
    final line = getLineAtOffset(position);

    // When long-pressing past the end of the text, we want a collapsed cursor.
    if (position.offset >= line.end) {
      return TextSelection.fromPosition(position);
    }
    return TextSelection(baseOffset: line.start, extentOffset: line.end);
  }

  @override
  void performLayout() {
    assert(() {
      if (!scrollable || !constraints.hasBoundedHeight) return true;
      throw FlutterError.fromParts(<DiagnosticsNode>[
        ErrorSummary(
          'RenderEditableContainerBox must have '
          'unlimited space along its main axis when it is scrollable.',
        ),
        ErrorDescription(
          'RenderEditableContainerBox does not clip or'
          ' resize its children, so it must be '
          'placed in a parent that does not constrain the main '
          'axis.',
        ),
        ErrorHint(
          'You probably want to put the RenderEditableContainerBox inside a '
          'RenderViewport with a matching main axis or disable the '
          'scrollable property.',
        ),
      ]);
    }());
    assert(() {
      if (constraints.hasBoundedWidth) return true;
      throw FlutterError.fromParts(<DiagnosticsNode>[
        ErrorSummary(
          'RenderEditableContainerBox must have a bounded'
          ' constraint for its cross axis.',
        ),
        ErrorDescription(
          'RenderEditableContainerBox forces its children to '
          "expand to fit the RenderEditableContainerBox's container, "
          'so it must be placed in a parent that constrains the cross '
          'axis to a finite dimension.',
        ),
      ]);
    }());

    resolvePadding();
    assert(resolvedPadding != null);

    var mainAxisExtent = resolvedPadding!.top;
    var child = firstChild;
    final innerConstraints = BoxConstraints.tightFor(
      width: math.min(
        _maxContentWidth ?? double.infinity,
        constraints.maxWidth,
      ),
    ).deflate(resolvedPadding!);
    final leftOffset = _maxContentWidth == null
        ? 0.0
        : math.max((constraints.maxWidth - _maxContentWidth!) / 2, 0);
    while (child != null) {
      child.layout(innerConstraints, parentUsesSize: true);
      final childParentData = child.parentData as EditableContainerParentData
        ..offset = Offset(resolvedPadding!.left + leftOffset, mainAxisExtent);
      mainAxisExtent += child.size.height;
      assert(child.parentData == childParentData);
      child = childParentData.nextSibling;
    }
    mainAxisExtent += resolvedPadding!.bottom;
    size = constraints.constrain(Size(constraints.maxWidth, mainAxisExtent));

    assert(size.isFinite);
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (_hasFocus &&
        _cursorController.show.value &&
        !_cursorController.style.paintAboveText) {
      _paintFloatingCursor(context, offset);
    }
    defaultPaint(context, offset);
    final visibleRect = _getVisibleRect();
    final endpoints = getEndpointsForSelection(selection);
    if (endpoints.isNotEmpty) {
      _updateSelectionExtentsVisibility(visibleRect);
      _paintHandleLayers(context, endpoints, visibleRect);
    } else {
      _selectionStartInViewport.value = false;
      _selectionEndInViewport.value = false;
    }

    if (_hasFocus &&
        _cursorController.show.value &&
        _cursorController.style.paintAboveText) {
      _paintFloatingCursor(context, offset);
    }
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    return defaultHitTestChildren(result, position: position);
  }

  // A handle is shown only while its text is in the visible part of the editor.
  // Without its leader layer, the handle is not drawn and gets no touches. It
  // then never appears over the widgets around the editor.
  void _paintHandleLayers(
    PaintingContext context,
    List<TextSelectionPoint> endpoints,
    Rect visibleRect,
  ) {
    if (endpoints.isEmpty) return;
    var startPoint = endpoints[0].point;
    startPoint = Offset(
      startPoint.dx.clamp(visibleRect.left, visibleRect.right),
      startPoint.dy.clamp(visibleRect.top, visibleRect.bottom),
    );
    if (_selectionStartInViewport.value) {
      context.pushLayer(
        LeaderLayer(link: _startHandleLayerLink, offset: startPoint),
        super.paint,
        Offset.zero,
      );
    }
    if (endpoints.length == 2) {
      var endPoint = endpoints[1].point;
      endPoint = Offset(
        endPoint.dx.clamp(visibleRect.left, visibleRect.right),
        endPoint.dy.clamp(visibleRect.top, visibleRect.bottom),
      );
      if (_selectionEndInViewport.value) {
        context.pushLayer(
          LeaderLayer(link: _endHandleLayerLink, offset: endPoint),
          super.paint,
          Offset.zero,
        );
      }
    }
  }

  @override
  double preferredLineHeight(TextPosition position) {
    if (firstChild == null) return 0;
    final child = childAtPosition(position);
    return child.preferredLineHeight(
      TextPosition(offset: _clampLocalOffset(child, position.offset)),
    );
  }

  @override
  TextPosition getPositionForOffset(Offset offset) {
    if (firstChild == null) return const TextPosition(offset: 0);
    final local = globalToLocal(offset);
    final child = childAtOffset(local);

    final parentData = child.parentData as BoxParentData;
    final localOffset = local - parentData.offset;
    final localPosition = child.getPositionForOffset(localOffset);
    return TextPosition(
      offset: localPosition.offset + child.container.offset,
      affinity: localPosition.affinity,
    );
  }

  /// Returns the y-offset of the editor at which [selection] is visible.
  ///
  /// The offset is the distance from the top of the editor and is the minimum
  /// from the current scroll position until [selection] becomes visible.
  /// Returns null if [selection] is already visible.
  ///
  /// Finds the closest scroll offset that fully reveals the editing cursor.
  ///
  /// The `scrollOffset` parameter represents current scroll offset in the
  /// parent viewport.
  ///
  /// The `offsetInViewport` parameter represents the editor's vertical offset
  /// in the parent viewport. This value should normally be 0.0 if this editor
  /// is the only child of the viewport or if it's the topmost child. Otherwise
  /// it should be a positive value equal to total height of all siblings of
  /// this editor from above it.
  ///
  /// Returns `null` if the cursor is currently visible.
  double? getOffsetToRevealCursor(
    double viewportHeight,
    double scrollOffset,
    double offsetInViewport,
  ) {
    // Endpoints coordinates represents lower left or lower right corner of
    // the selection. If we want to scroll up to reveal the caret we need to
    // adjust the dy value by the height of the line. We also add a small margin
    // so that the caret is not too close to the edge of the viewport.
    final endpoints = getEndpointsForSelection(selection);
    if (endpoints.isEmpty) {
      return null;
    }

    // when we drag the right handle, we should get the last point
    TextSelectionPoint endpoint;
    if (selection.isCollapsed) {
      endpoint = endpoints.first;
    } else {
      if (selection is DragTextSelection) {
        endpoint = (selection as DragTextSelection).first
            ? endpoints.first
            : endpoints.last;
      } else {
        endpoint = endpoints.first;
      }
    }

    // Collapsed selection => caret
    final child = childAtPosition(selection.extent);
    const kMargin = 8.0;

    final caretTop =
        endpoint.point.dy -
        child.preferredLineHeight(
          TextPosition(
            offset: _clampLocalOffset(
              child,
              selection.extentOffset,
              useDocumentOffset: true,
            ),
          ),
        ) -
        kMargin +
        offsetInViewport +
        scrollBottomInset;
    final caretBottom =
        endpoint.point.dy + kMargin + offsetInViewport + scrollBottomInset;
    double? dy;
    if (caretTop < scrollOffset) {
      dy = caretTop;
    } else if (caretBottom > scrollOffset + viewportHeight) {
      dy = caretBottom - viewportHeight;
    }
    if (dy == null) {
      return null;
    }
    // Clamping to 0.0 so that the content does not jump unnecessarily.
    return math.max(dy, 0);
  }

  @override
  Rect getLocalRectForCaret(TextPosition position) {
    if (firstChild == null) return Rect.zero;
    final targetChild = childAtPosition(position);
    final localPosition = targetChild.globalToLocalPosition(position);

    final childLocalRect = targetChild.getLocalRectForCaret(localPosition);

    final boxParentData = targetChild.parentData as BoxParentData;
    return childLocalRect.shift(Offset(0, boxParentData.offset.dy));
  }

  // Start floating cursor

  FloatingCursorPainter get _floatingCursorPainter => FloatingCursorPainter(
    floatingCursorRect: _floatingCursorRect,
    style: _cursorController.style,
  );

  bool _floatingCursorOn = false;
  Rect? _floatingCursorRect;

  TextPosition get floatingCursorTextPosition => _floatingCursorTextPosition;
  late TextPosition _floatingCursorTextPosition;

  // The relative origin in relation to the distance the user has theoretically
  // dragged the floating cursor offscreen.
  // This value is used to account for the difference
  // in the rendering position and the raw offset value.
  Offset _relativeOrigin = Offset.zero;
  Offset? _previousOffset;
  bool _resetOriginOnLeft = false;
  bool _resetOriginOnRight = false;
  bool _resetOriginOnTop = false;
  bool _resetOriginOnBottom = false;

  /// Returns the position within the editor closest to the raw cursor offset.
  Offset calculateBoundedFloatingCursorOffset(
    Offset rawCursorOffset,
    double preferredLineHeight,
  ) {
    var deltaPosition = Offset.zero;
    const topBound = 4.0; // _kFloatingCursorAddedMargin.top is 4.0
    final bottomBound =
        size.height - preferredLineHeight + _kFloatingCursorAddedMargin.bottom;
    const leftBound = 4.0; // _kFloatingCursorAddedMargin.left is 4.0
    final rightBound = size.width - _kFloatingCursorAddedMargin.right;

    if (_previousOffset != null) {
      deltaPosition = rawCursorOffset - _previousOffset!;
    }

    // If the raw cursor offset has gone off an edge,
    // we want to reset the relative origin of
    // the dragging when the user drags back into the field.
    if (_resetOriginOnLeft && deltaPosition.dx > 0) {
      _relativeOrigin = Offset(
        rawCursorOffset.dx - leftBound,
        _relativeOrigin.dy,
      );
      _resetOriginOnLeft = false;
    } else if (_resetOriginOnRight && deltaPosition.dx < 0) {
      _relativeOrigin = Offset(
        rawCursorOffset.dx - rightBound,
        _relativeOrigin.dy,
      );
      _resetOriginOnRight = false;
    }
    if (_resetOriginOnTop && deltaPosition.dy > 0) {
      _relativeOrigin = Offset(
        _relativeOrigin.dx,
        rawCursorOffset.dy - topBound,
      );
      _resetOriginOnTop = false;
    } else if (_resetOriginOnBottom && deltaPosition.dy < 0) {
      _relativeOrigin = Offset(
        _relativeOrigin.dx,
        rawCursorOffset.dy - bottomBound,
      );
      _resetOriginOnBottom = false;
    }

    final currentX = rawCursorOffset.dx - _relativeOrigin.dx;
    final currentY = rawCursorOffset.dy - _relativeOrigin.dy;
    final double adjustedX = math.min(
      math.max(currentX, leftBound),
      rightBound,
    );
    final double adjustedY = math.min(
      math.max(currentY, topBound),
      bottomBound,
    );
    final adjustedOffset = Offset(adjustedX, adjustedY);

    if (currentX < leftBound && deltaPosition.dx < 0) {
      _resetOriginOnLeft = true;
    } else if (currentX > rightBound && deltaPosition.dx > 0) {
      _resetOriginOnRight = true;
    }
    if (currentY < topBound && deltaPosition.dy < 0) {
      _resetOriginOnTop = true;
    } else if (currentY > bottomBound && deltaPosition.dy > 0) {
      _resetOriginOnBottom = true;
    }

    _previousOffset = rawCursorOffset;

    return adjustedOffset;
  }

  @override
  void setFloatingCursor(
    FloatingCursorDragState dragState,
    Offset boundedOffset,
    TextPosition textPosition, {
    double? resetLerpValue,
  }) {
    if (floatingCursorDisabled) return;

    if (dragState == FloatingCursorDragState.Start) {
      _relativeOrigin = Offset.zero;
      _previousOffset = null;
      _resetOriginOnBottom = false;
      _resetOriginOnTop = false;
      _resetOriginOnRight = false;
      _resetOriginOnBottom = false;
    }
    _floatingCursorOn = dragState != FloatingCursorDragState.End;
    if (_floatingCursorOn) {
      _floatingCursorTextPosition = textPosition;
      final sizeAdjustment = resetLerpValue != null
          ? EdgeInsets.lerp(
              _kFloatingCaretSizeIncrease,
              EdgeInsets.zero,
              resetLerpValue,
            )!
          : _kFloatingCaretSizeIncrease;
      final child = childAtPosition(textPosition);
      final caretPrototype = child.getCaretPrototype(
        child.globalToLocalPosition(textPosition),
      );
      _floatingCursorRect = sizeAdjustment
          .inflateRect(caretPrototype)
          .shift(boundedOffset);
      _cursorController.setFloatingCursorTextPosition(
        _floatingCursorTextPosition,
      );
    } else {
      _floatingCursorRect = null;
      _cursorController.setFloatingCursorTextPosition(null);
    }
    markNeedsPaint();
  }

  void _paintFloatingCursor(PaintingContext context, Offset offset) {
    _floatingCursorPainter.paint(context.canvas);
  }

  // End floating cursor

  // Start TextLayoutMetrics implementation

  /// Return a [TextSelection] containing the line of the given [TextPosition].
  @override
  TextSelection getLineAtOffset(TextPosition position) {
    final child = childAtPosition(position);
    final nodeOffset = child.container.offset;
    final localPosition = TextPosition(
      offset: _clampLocalOffset(child, position.offset),
      affinity: position.affinity,
    );
    final localLineRange = child.getLineBoundary(localPosition);
    final line = TextRange(
      start: localLineRange.start + nodeOffset,
      end: localLineRange.end + nodeOffset,
    );
    return TextSelection(baseOffset: line.start, extentOffset: line.end);
  }

  @override
  TextRange getWordBoundary(TextPosition position) {
    final child = childAtPosition(position);
    final nodeOffset = child.container.offset;
    final localPosition = TextPosition(
      offset: _clampLocalOffset(child, position.offset),
      affinity: position.affinity,
    );
    final localWord = child.getWordBoundary(localPosition);
    return TextRange(
      start: localWord.start + nodeOffset,
      end: localWord.end + nodeOffset,
    );
  }

  /// Returns the TextPosition after moving by the vertical offset.
  TextPosition getTextPositionMoveVertical(
    TextPosition position,
    double verticalOffset,
  ) {
    final caretOfs = localToGlobal(_getOffsetForCaret(position));
    return getPositionForOffset(caretOfs.translate(0, verticalOffset));
  }

  /// Returns the TextPosition above the given offset into the text.
  ///
  /// If the offset is already on the first line, the offset of the first
  /// character will be returned.
  @override
  TextPosition getTextPositionAbove(TextPosition position) {
    final child = childAtPosition(position);
    final localPosition = TextPosition(
      offset: _clampLocalOffset(child, position.offset, useDocumentOffset: true),
    );

    var newPosition = child.getPositionAbove(localPosition);

    if (newPosition == null) {
      // There was no text above in the current child, check the direct
      // sibling.
      final sibling = childBefore(child);
      if (sibling == null) {
        // reached beginning of the document, move to the
        // first character
        newPosition = const TextPosition(offset: 0);
      } else {
        final caretOffset = child.getOffsetForCaret(localPosition);
        final testPosition = TextPosition(offset: sibling.container.length - 1);
        final testOffset = sibling.getOffsetForCaret(testPosition);
        final finalOffset = Offset(caretOffset.dx, testOffset.dy);
        final siblingPosition = sibling.getPositionForOffset(finalOffset);
        newPosition = TextPosition(
          offset: sibling.container.documentOffset + siblingPosition.offset,
        );
      }
    } else {
      newPosition = TextPosition(
        offset: child.container.documentOffset + newPosition.offset,
      );
    }
    return newPosition;
  }

  /// Returns the TextPosition below the given offset into the text.
  ///
  /// If the offset is already on the last line, the offset of the last
  /// character will be returned.
  @override
  TextPosition getTextPositionBelow(TextPosition position) {
    final child = childAtPosition(position);
    final localPosition = TextPosition(
      offset: _clampLocalOffset(child, position.offset, useDocumentOffset: true),
    );

    var newPosition = child.getPositionBelow(localPosition);

    if (newPosition == null) {
      // There was no text below in the current child, check the direct sibling.
      final sibling = childAfter(child);
      if (sibling == null) {
        // reached end of the document, move to the
        // last character
        newPosition = TextPosition(offset: document.length - 1);
      } else {
        final caretOffset = child.getOffsetForCaret(localPosition);
        const testPosition = TextPosition(offset: 0);
        final testOffset = sibling.getOffsetForCaret(testPosition);
        final finalOffset = Offset(caretOffset.dx, testOffset.dy);
        final siblingPosition = sibling.getPositionForOffset(finalOffset);
        newPosition = TextPosition(
          offset: sibling.container.documentOffset + siblingPosition.offset,
        );
      }
    } else {
      newPosition = TextPosition(
        offset: child.container.documentOffset + newPosition.offset,
      );
    }
    return newPosition;
  }

  // End TextLayoutMetrics implementation

  QuillVerticalCaretMovementRun startVerticalCaretMovement(
    TextPosition startPosition,
  ) {
    return QuillVerticalCaretMovementRun._(this, startPosition);
  }

  @override
  void systemFontsDidChange() {
    super.systemFontsDidChange();
    markNeedsLayout();
  }
}

class QuillVerticalCaretMovementRun implements Iterator<TextPosition> {
  QuillVerticalCaretMovementRun._(this._editor, this._currentTextPosition);

  TextPosition _currentTextPosition;

  final RenderEditor _editor;

  @override
  TextPosition get current {
    return _currentTextPosition;
  }

  @override
  bool moveNext() {
    _currentTextPosition = _editor.getTextPositionBelow(_currentTextPosition);
    return true;
  }

  bool movePrevious() {
    _currentTextPosition = _editor.getTextPositionAbove(_currentTextPosition);
    return true;
  }

  void moveVertical(double verticalOffset) {
    _currentTextPosition = _editor.getTextPositionMoveVertical(
      _currentTextPosition,
      verticalOffset,
    );
  }
}

class EditableContainerParentData
    extends ContainerBoxParentData<RenderEditableBox> {}

/// Multi-child render box of editable content.
///
/// Common ancestor for [RenderEditor] and [RenderEditableTextBlock].
class RenderEditableContainerBox extends RenderBox
    with
        ContainerRenderObjectMixin<
          RenderEditableBox,
          EditableContainerParentData
        >,
        RenderBoxContainerDefaultsMixin<
          RenderEditableBox,
          EditableContainerParentData
        > {
  RenderEditableContainerBox({
    required this._container,
    required this.textDirection,
    required this.scrollBottomInset,
    required EdgeInsetsGeometry padding,
    List<RenderEditableBox>? children,
  }) : assert(padding.isNonNegative),
       _padding = padding {
    addAll(children);
  }

  container_node.QuillContainer _container;
  TextDirection textDirection;
  EdgeInsetsGeometry _padding;
  double scrollBottomInset;
  EdgeInsets? _resolvedPadding;

  container_node.QuillContainer get container => _container;

  void setContainer(container_node.QuillContainer c) {
    if (_container == c) {
      return;
    }
    _container = c;
    markNeedsLayout();
  }

  EdgeInsetsGeometry getPadding() => _padding;

  void setPadding(EdgeInsetsGeometry value) {
    assert(value.isNonNegative);
    if (_padding == value) {
      return;
    }
    _padding = value;
    _markNeedsPaddingResolution();
  }

  EdgeInsets? get resolvedPadding => _resolvedPadding;

  void resolvePadding() {
    if (_resolvedPadding != null) {
      return;
    }
    _resolvedPadding = _padding.resolve(textDirection);
    _resolvedPadding = _resolvedPadding!.copyWith(left: _resolvedPadding!.left);

    assert(_resolvedPadding!.isNonNegative);
  }

  RenderEditableBox? _matchingChildAtPosition(TextPosition position) {
    if (firstChild == null || container.length == 0) return null;
    final offset = position.offset.clamp(0, container.length - 1);
    final target = container.queryChild(offset, false).node;
    var child = firstChild;
    while (child != null) {
      if (identical(child.container, target) && child.hasSize) return child;
      child = childAfter(child);
    }
    return null;
  }

  RenderEditableBox childAtPosition(TextPosition position) {
    final exact = _matchingChildAtPosition(position);
    if (exact != null) return exact;

    // The document may have changed before its render children are rebuilt.
    // For mandatory geometry APIs, pick the nearest surviving child range,
    // not an unrelated first or last line. Selection endpoints use exact
    // matches only and are skipped while layout is stale.
    final offset = position.offset.clamp(0, math.max(0, container.length - 1));
    RenderEditableBox? nearest;
    num distance = 0x7fffffff;
    var child = firstChild;
    while (child != null) {
      final node = child.container;
      if (identical(node.parent, container) && node.length > 0) {
        final start = node.offset;
        final end = start + node.length - 1;
        final gap = (offset - offset.clamp(start, end)).abs();
        if (gap < distance) {
          distance = gap;
          nearest = child;
        }
      }
      child = childAfter(child);
    }
    return nearest ?? (throw StateError('RenderEditor has no matching child'));
  }

  void _markNeedsPaddingResolution() {
    _resolvedPadding = null;
    markNeedsLayout();
  }

  /// Returns child of this container located at the specified local `offset`.
  ///
  /// If `offset` is above this container (offset.dy is negative) returns
  /// the first child. Likewise, if `offset` is below this container then
  /// returns the last child.
  RenderEditableBox childAtOffset(Offset offset) {
    assert(firstChild != null);
    resolvePadding();

    if (offset.dy <= _resolvedPadding!.top) {
      return firstChild!;
    }
    if (offset.dy >= size.height - _resolvedPadding!.bottom) {
      return lastChild!;
    }

    var child = firstChild;
    final dx = -offset.dx;
    var dy = _resolvedPadding!.top;
    while (child != null) {
      if (child.size.contains(offset.translate(dx, -dy))) {
        return child;
      }
      dy += child.size.height;
      child = childAfter(child);
    }

    // this case possible, when editor not scrollable,
    // but minHeight > content height and tap was under content
    return lastChild!;
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is EditableContainerParentData) {
      return;
    }

    child.parentData = EditableContainerParentData();
  }

  @override
  void performLayout() {
    assert(constraints.hasBoundedWidth);
    resolvePadding();
    assert(_resolvedPadding != null);

    var mainAxisExtent = _resolvedPadding!.top;
    var child = firstChild;
    final innerConstraints = BoxConstraints.tightFor(
      width: constraints.maxWidth,
    ).deflate(_resolvedPadding!);
    while (child != null) {
      child.layout(innerConstraints, parentUsesSize: true);
      final childParentData = (child.parentData as EditableContainerParentData)
        ..offset = Offset(_resolvedPadding!.left, mainAxisExtent);
      mainAxisExtent += child.size.height;
      assert(child.parentData == childParentData);
      child = childParentData.nextSibling;
    }
    mainAxisExtent += _resolvedPadding!.bottom;
    size = constraints.constrain(Size(constraints.maxWidth, mainAxisExtent));

    assert(size.isFinite);
  }

  double _getIntrinsicCrossAxis(double Function(RenderBox child) childSize) {
    var extent = 0.0;
    var child = firstChild;
    while (child != null) {
      extent = math.max(extent, childSize(child));
      final childParentData = child.parentData as EditableContainerParentData;
      child = childParentData.nextSibling;
    }
    return extent;
  }

  double _getIntrinsicMainAxis(double Function(RenderBox child) childSize) {
    var extent = 0.0;
    var child = firstChild;
    while (child != null) {
      extent += childSize(child);
      final childParentData = child.parentData as EditableContainerParentData;
      child = childParentData.nextSibling;
    }
    return extent;
  }

  @override
  double computeMinIntrinsicWidth(double height) {
    resolvePadding();
    return _getIntrinsicCrossAxis((child) {
      final childHeight = math.max<double>(
        0,
        height - _resolvedPadding!.top + _resolvedPadding!.bottom,
      );
      return child.getMinIntrinsicWidth(childHeight) +
          _resolvedPadding!.left +
          _resolvedPadding!.right;
    });
  }

  @override
  double computeMaxIntrinsicWidth(double height) {
    resolvePadding();
    return _getIntrinsicCrossAxis((child) {
      final childHeight = math.max<double>(
        0,
        height - _resolvedPadding!.top + _resolvedPadding!.bottom,
      );
      return child.getMaxIntrinsicWidth(childHeight) +
          _resolvedPadding!.left +
          _resolvedPadding!.right;
    });
  }

  @override
  double computeMinIntrinsicHeight(double width) {
    resolvePadding();
    return _getIntrinsicMainAxis((child) {
      final childWidth = math.max<double>(
        0,
        width - _resolvedPadding!.left + _resolvedPadding!.right,
      );
      return child.getMinIntrinsicHeight(childWidth) +
          _resolvedPadding!.top +
          _resolvedPadding!.bottom;
    });
  }

  @override
  double computeMaxIntrinsicHeight(double width) {
    resolvePadding();
    return _getIntrinsicMainAxis((child) {
      final childWidth = math.max<double>(
        0,
        width - _resolvedPadding!.left + _resolvedPadding!.right,
      );
      return child.getMaxIntrinsicHeight(childWidth) +
          _resolvedPadding!.top +
          _resolvedPadding!.bottom;
    });
  }

  @override
  double computeDistanceToActualBaseline(TextBaseline baseline) {
    resolvePadding();
    return defaultComputeDistanceToFirstActualBaseline(baseline)! +
        _resolvedPadding!.top;
  }
}
