import 'package:flutter/rendering.dart' show SelectedContent;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Provides a selection area for each route so Select all and Copy work across
/// the entire screen (including immediately on load, after switching tabs, and
/// after closing dialogs) while keeping focused text inputs scoped to their field.
class SelectablePageRoute<T> extends MaterialPageRoute<T> {
  SelectablePageRoute({
    super.settings,
    required WidgetBuilder builder,
  }) : super(builder: (context) => _RouteSelection(child: builder(context)));
}

/// Dialogs have their own selection region, separate from the page underneath.
Future<T?> showSelectableDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
}) {
  return showDialog<T>(
    context: context,
    builder: (context) => _RouteSelection(child: builder(context)),
  );
}

class _RouteSelection extends StatefulWidget {
  const _RouteSelection({required this.child});

  final Widget child;

  @override
  State<_RouteSelection> createState() => _RouteSelectionState();
}

class _RouteSelectionState extends State<_RouteSelection> {
  // Selection holds focus for immediate Ctrl/Cmd+A & C without adding a Tab stop.
  final _focusNode = FocusNode(skipTraversal: true);
  final _selectionKey = GlobalKey<SelectionAreaState>();
  SelectedContent? _selectedContent;
  bool _focusCheckScheduled = false;

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addListener(_scheduleFocusSync);
    _scheduleFocusSync();
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_scheduleFocusSync);
    _focusNode.dispose();
    super.dispose();
  }

  void _scheduleFocusSync() {
    if (_focusCheckScheduled) return;
    _focusCheckScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _focusCheckScheduled = false;
      if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
      final scope = FocusScope.of(context);
      final primary = FocusManager.instance.primaryFocus;
      final alreadyInThisRoute =
          primary != null &&
          primary != scope &&
          primary.enclosingScope == scope;
      if (!alreadyInThisRoute) {
        _focusNode.requestFocus();
      }
    });
  }

  EditableTextState? _focusedEditableText() {
    final primaryContext = FocusManager.instance.primaryFocus?.context;
    if (primaryContext == null) return null;
    if (primaryContext is StatefulElement &&
        primaryContext.state is EditableTextState) {
      return primaryContext.state as EditableTextState;
    }
    return primaryContext.findAncestorStateOfType<EditableTextState>();
  }

  void _selectAll() {
    final editor = _focusedEditableText();
    if (editor != null) {
      editor.selectAll(SelectionChangedCause.keyboard);
      return;
    }
    _focusNode.requestFocus();
    _selectionKey.currentState?.selectableRegion.selectAll(
      SelectionChangedCause.keyboard,
    );
  }

  void _copySelection() {
    final editor = _focusedEditableText();
    if (editor != null) {
      if (editor.widget.obscureText) return;
      final value = editor.textEditingValue;
      final selected = value.selection.isValid && !value.selection.isCollapsed
          ? value.selection.textInside(value.text)
          : '';
      if (selected.isNotEmpty) {
        Clipboard.setData(ClipboardData(text: selected));
      }
      return;
    }
    final text = _selectedContent?.plainText;
    if (text != null && text.isNotEmpty) {
      Clipboard.setData(ClipboardData(text: text));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Shortcuts(
      shortcuts: const <ShortcutActivator, Intent>{
        SingleActivator(LogicalKeyboardKey.keyA, control: true):
            SelectAllTextIntent(SelectionChangedCause.keyboard),
        SingleActivator(LogicalKeyboardKey.keyA, meta: true):
            SelectAllTextIntent(SelectionChangedCause.keyboard),
        SingleActivator(LogicalKeyboardKey.keyC, control: true):
            CopySelectionTextIntent.copy,
        SingleActivator(LogicalKeyboardKey.keyC, meta: true):
            CopySelectionTextIntent.copy,
      },
      child: Actions(
        actions: <Type, Action<Intent>>{
          SelectAllTextIntent: CallbackAction<SelectAllTextIntent>(
            onInvoke: (_) {
              _selectAll();
              return null;
            },
          ),
          CopySelectionTextIntent: CallbackAction<CopySelectionTextIntent>(
            onInvoke: (_) {
              _copySelection();
              return null;
            },
          ),
        },
        child: SelectionArea(
          key: _selectionKey,
          focusNode: _focusNode,
          onSelectionChanged: (content) => _selectedContent = content,
          child: widget.child,
        ),
      ),
    );
  }
}
