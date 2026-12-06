import 'package:atk/common/theme/atk_palette.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/gestures.dart' show HitTestResult, kSecondaryMouseButton;
import 'package:flutter/rendering.dart' show RenderEditable, SelectedContent;
import 'package:flutter/services.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:material_ui/material_ui.dart';

/// Describes what [SelectableRouteController.copySelectionOrAll] copied.
enum CopyResultKind { none, selection, all }

/// Exposes route- or dialog-scoped Select All and Copy actions to descendants
/// (for example, Admin Panel toolbar/menu actions and modal quick-copy buttons).
class SelectableRouteController extends InheritedWidget {
  const SelectableRouteController({
    super.key,
    required this.selectAll,
    required this.copySelectionOrAll,
    required this.copyAll,
    required this.hasSelection,
    required super.child,
  });

  final VoidCallback selectAll;
  final Future<CopyResultKind> Function() copySelectionOrAll;
  final Future<bool> Function() copyAll;
  final bool Function() hasSelection;

  static SelectableRouteController? maybeOf(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<SelectableRouteController>();
  }

  @override
  bool updateShouldNotify(SelectableRouteController oldWidget) => false;
}

/// Provides a selection area for each route so Select, Select all, Copy, Cut,
/// Paste, and right-click context menus work across the entire screen
/// (including immediately on load, after switching tabs, and after closing
/// dialogs) while keeping focused text inputs scoped to their field.
class SelectablePageRoute<T> extends MaterialPageRoute<T> {
  SelectablePageRoute({
    super.settings,
    required WidgetBuilder builder,
  }) : super(builder: (_) => _RouteSelection(child: Builder(builder: builder)));
}

/// Dialogs have their own selection region, separate from the page underneath.
Future<T?> showSelectableDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
}) {
  return showDialog<T>(
    context: context,
    builder: (_) => _RouteSelection(child: Builder(builder: builder)),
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
  OverlayEntry? _menuEntry;
  bool _focusCheckScheduled = false;
  bool _suppressNativeToolbar = false;

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addListener(_scheduleFocusSync);
    HardwareKeyboard.instance.addHandler(_handleHardwareKey);
    _scheduleFocusSync();
  }

  @override
  void deactivate() {
    _hideContextMenu();
    super.deactivate();
  }

  @override
  void dispose() {
    _hideContextMenu();
    HardwareKeyboard.instance.removeHandler(_handleHardwareKey);
    FocusManager.instance.removeListener(_scheduleFocusSync);
    _focusNode.dispose();
    super.dispose();
  }

  bool _handleHardwareKey(KeyEvent event) {
    if (_menuEntry != null &&
        event is KeyDownEvent &&
        event.logicalKey == LogicalKeyboardKey.escape) {
      _hideContextMenu();
      return true;
    }
    return false;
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

  bool _hitsEditableText(Offset globalPosition) {
    final view = View.maybeOf(context);
    if (view == null) return false;
    final hitTestResult = HitTestResult();
    WidgetsBinding.instance.hitTestInView(
      hitTestResult,
      globalPosition,
      view.viewId,
    );
    for (final entry in hitTestResult.path) {
      if (entry.target is RenderEditable) return true;
    }
    return false;
  }

  void _hideContextMenu() {
    _menuEntry?.remove();
    _menuEntry = null;
  }

  void _selectAllFromKeyboard() {
    _hideContextMenu();
    final editor = _focusedEditableText();
    if (editor != null) {
      editor.selectAll(SelectionChangedCause.keyboard);
      return;
    }
    _selectAllPage();
  }

  void _selectAllPage() {
    _hideContextMenu();
    _focusNode.requestFocus();
    _selectionKey.currentState?.selectableRegion.selectAll(
      SelectionChangedCause.keyboard,
    );
  }

  void _copyOrCutFromKeyboard({required bool isCut}) {
    _hideContextMenu();
    final editor = _focusedEditableText();
    if (editor != null) {
      if (editor.widget.obscureText) return;
      final value = editor.textEditingValue;
      final selection = value.selection;
      if (!selection.isValid || selection.isCollapsed) return;
      final selected = selection.textInside(value.text);
      if (selected.isEmpty) return;
      Clipboard.setData(ClipboardData(text: selected));
      if (isCut && !editor.widget.readOnly) {
        final nextText =
            selection.textBefore(value.text) + selection.textAfter(value.text);
        editor.userUpdateTextEditingValue(
          TextEditingValue(
            text: nextText,
            selection: TextSelection.collapsed(offset: selection.start),
          ),
          SelectionChangedCause.keyboard,
        );
      }
      return;
    }
    final text = _selectedContent?.plainText;
    if (text != null && text.isNotEmpty) {
      Clipboard.setData(ClipboardData(text: text));
    }
  }

  Future<bool> _copyAllPage() async {
    _hideContextMenu();
    _focusNode.requestFocus();
    final region = _selectionKey.currentState?.selectableRegion;
    if (region == null) return false;
    region.selectAll(SelectionChangedCause.keyboard);
    var text = _selectedContent?.plainText;
    if (text == null || text.isEmpty) {
      await Future<void>.delayed(Duration.zero);
      text = _selectedContent?.plainText;
    }
    if (text != null && text.isNotEmpty) {
      await Clipboard.setData(ClipboardData(text: text));
      return true;
    }
    return false;
  }

  Future<CopyResultKind> _copySelectionOrAll() async {
    _hideContextMenu();
    final editor = _focusedEditableText();
    if (editor != null && !editor.widget.obscureText) {
      final value = editor.textEditingValue;
      if (value.selection.isValid && !value.selection.isCollapsed) {
        final selected = value.selection.textInside(value.text);
        if (selected.isNotEmpty) {
          await Clipboard.setData(ClipboardData(text: selected));
          return CopyResultKind.selection;
        }
      }
    }
    final selected = _selectedContent?.plainText;
    if (selected != null && selected.isNotEmpty) {
      await Clipboard.setData(ClipboardData(text: selected));
      return CopyResultKind.selection;
    }
    final copiedAll = await _copyAllPage();
    return copiedAll ? CopyResultKind.all : CopyResultKind.none;
  }

  bool _hasCurrentSelection() {
    final text = _selectedContent?.plainText;
    return text != null && text.isNotEmpty;
  }

  void _showCopiedFeedback(String message) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          duration: const Duration(seconds: 2),
        ),
      );
  }

  void _cutEditorSelection(EditableTextState editor) {
    if (editor.widget.obscureText || editor.widget.readOnly) return;
    final value = editor.textEditingValue;
    final selection = value.selection;
    if (!selection.isValid || selection.isCollapsed) return;
    final selected = selection.textInside(value.text);
    if (selected.isEmpty) return;
    Clipboard.setData(ClipboardData(text: selected));
    final nextText =
        selection.textBefore(value.text) + selection.textAfter(value.text);
    editor.userUpdateTextEditingValue(
      TextEditingValue(
        text: nextText,
        selection: TextSelection.collapsed(offset: selection.start),
      ),
      SelectionChangedCause.toolbar,
    );
  }

  void _copyEditorSelection(EditableTextState editor) {
    if (editor.widget.obscureText) return;
    final value = editor.textEditingValue;
    final selection = value.selection;
    if (!selection.isValid || selection.isCollapsed) return;
    final selected = selection.textInside(value.text);
    if (selected.isEmpty) return;
    Clipboard.setData(ClipboardData(text: selected));
  }

  void _handlePointerDown(PointerDownEvent event) {
    if ((event.buttons & kSecondaryMouseButton) == 0) {
      return;
    }
    if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
    final hitEditable = _hitsEditableText(event.position);
    final editorSnapshot = _focusedEditableText();
    _suppressNativeToolbar = true;
    final position = event.position;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _suppressNativeToolbar = false;
      if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
      _selectionKey.currentState?.selectableRegion.hideToolbar();
      final activeEditor = hitEditable
          ? (_focusedEditableText() ?? editorSnapshot)
          : editorSnapshot;
      if (activeEditor != null && activeEditor.mounted) {
        activeEditor.hideToolbar();
      }
      _openContextMenuAt(
        position,
        focusedEditor: activeEditor,
        inEditableField: hitEditable && activeEditor != null && activeEditor.mounted,
      );
    });
  }

  void _openContextMenuAt(
    Offset globalPosition, {
    EditableTextState? focusedEditor,
    bool inEditableField = false,
  }) {
    _hideContextMenu();
    final overlay = Overlay.maybeOf(context);
    if (overlay == null) return;

    final selectedSnapshot = _selectedContent?.plainText ?? '';
    final editor = focusedEditor ?? _focusedEditableText();
    final editorMounted = editor != null && editor.mounted;
    final canPaste = editorMounted && !editor.widget.readOnly;
    final isApple =
        defaultTargetPlatform == TargetPlatform.macOS ||
        defaultTargetPlatform == TargetPlatform.iOS;
    final mod = isApple ? '⌘' : 'Ctrl+';

    final List<_ContextMenuAction> items;
    if (inEditableField && editorMounted) {
      final value = editor.textEditingValue;
      final hasFieldSelection =
          value.selection.isValid && !value.selection.isCollapsed;
      final canCopyField = !editor.widget.obscureText && hasFieldSelection;
      final canCutField = canCopyField && !editor.widget.readOnly;
      items = <_ContextMenuAction>[
        _ContextMenuAction(
          label: 'Cut',
          icon: LucideIcons.scissors,
          shortcut: '${mod}X',
          enabled: canCutField,
          onTap: () {
            _hideContextMenu();
            if (editor.mounted) {
              editor.widget.focusNode.requestFocus();
              _cutEditorSelection(editor);
            }
          },
        ),
        _ContextMenuAction(
          label: 'Copy',
          icon: LucideIcons.copy,
          shortcut: '${mod}C',
          enabled: canCopyField,
          onTap: () {
            _hideContextMenu();
            if (editor.mounted) {
              _copyEditorSelection(editor);
              _showCopiedFeedback('Copied selected text.');
            }
          },
        ),
        _ContextMenuAction(
          label: 'Paste',
          icon: LucideIcons.clipboardPaste,
          shortcut: '${mod}V',
          enabled: canPaste,
          onTap: () {
            _hideContextMenu();
            if (editor.mounted) {
              editor.widget.focusNode.requestFocus();
              editor.pasteText(SelectionChangedCause.toolbar);
            }
          },
        ),
        _ContextMenuAction(
          label: 'Select all',
          icon: LucideIcons.textSelect,
          shortcut: '${mod}A',
          enabled: value.text.isNotEmpty,
          onTap: () {
            _hideContextMenu();
            if (editor.mounted) {
              editor.widget.focusNode.requestFocus();
              editor.selectAll(SelectionChangedCause.toolbar);
            }
          },
        ),
      ];
    } else {
      items = <_ContextMenuAction>[
        _ContextMenuAction(
          label: 'Copy',
          icon: LucideIcons.copy,
          shortcut: '${mod}C',
          enabled: selectedSnapshot.isNotEmpty,
          onTap: () {
            _hideContextMenu();
            final currentText = _selectedContent?.plainText;
            final text = (currentText != null && currentText.isNotEmpty)
                ? currentText
                : selectedSnapshot;
            if (text.isNotEmpty) {
              Clipboard.setData(ClipboardData(text: text));
              _showCopiedFeedback('Copied selected content.');
            }
          },
        ),
        _ContextMenuAction(
          label: 'Select all',
          icon: LucideIcons.textSelect,
          shortcut: '${mod}A',
          enabled: true,
          onTap: _selectAllPage,
        ),
        _ContextMenuAction(
          label: 'Copy all',
          icon: LucideIcons.clipboardCopy,
          enabled: true,
          onTap: () async {
            final ok = await _copyAllPage();
            if (ok) {
              _showCopiedFeedback('Copied all page text & icons.');
            }
          },
        ),
        if (canPaste)
          _ContextMenuAction(
            label: 'Paste',
            icon: LucideIcons.clipboardPaste,
            shortcut: '${mod}V',
            enabled: true,
            onTap: () {
              _hideContextMenu();
              if (editor.mounted) {
                editor.widget.focusNode.requestFocus();
                editor.pasteText(SelectionChangedCause.toolbar);
              }
            },
          ),
      ];
    }

    _menuEntry = OverlayEntry(
      builder: (overlayContext) => _FloatingSelectionMenu(
        position: globalPosition,
        actions: items,
        onDismiss: _hideContextMenu,
      ),
    );
    overlay.insert(_menuEntry!);
  }

  Widget _buildSelectionToolbar(
    BuildContext context,
    SelectableRegionState selectableRegionState,
  ) {
    if (_suppressNativeToolbar) {
      return const SizedBox.shrink();
    }
    final hasText = _hasCurrentSelection();
    final buttonItems = <ContextMenuButtonItem>[
      if (hasText)
        ContextMenuButtonItem(
          type: ContextMenuButtonType.copy,
          onPressed: () {
            final text = _selectedContent?.plainText;
            if (text != null && text.isNotEmpty) {
              Clipboard.setData(ClipboardData(text: text));
            }
            selectableRegionState.hideToolbar();
            _showCopiedFeedback('Copied selected content.');
          },
        ),
      ContextMenuButtonItem(
        type: ContextMenuButtonType.selectAll,
        onPressed: () {
          selectableRegionState.selectAll(SelectionChangedCause.toolbar);
        },
      ),
      ContextMenuButtonItem(
        label: 'Copy all',
        onPressed: () async {
          selectableRegionState.hideToolbar();
          final ok = await _copyAllPage();
          if (ok) {
            _showCopiedFeedback('Copied all page text & icons.');
          }
        },
      ),
    ];
    return AdaptiveTextSelectionToolbar.buttonItems(
      anchors: selectableRegionState.contextMenuAnchors,
      buttonItems: buttonItems,
    );
  }

  @override
  Widget build(BuildContext context) {
    return SelectableRouteController(
      selectAll: _selectAllPage,
      copySelectionOrAll: _copySelectionOrAll,
      copyAll: _copyAllPage,
      hasSelection: _hasCurrentSelection,
      child: Shortcuts(
        shortcuts: const <ShortcutActivator, Intent>{
          SingleActivator(LogicalKeyboardKey.keyA, control: true):
              SelectAllTextIntent(SelectionChangedCause.keyboard),
          SingleActivator(LogicalKeyboardKey.keyA, meta: true):
              SelectAllTextIntent(SelectionChangedCause.keyboard),
          SingleActivator(LogicalKeyboardKey.keyC, control: true):
              CopySelectionTextIntent.copy,
          SingleActivator(LogicalKeyboardKey.keyC, meta: true):
              CopySelectionTextIntent.copy,
          SingleActivator(LogicalKeyboardKey.keyX, control: true):
              CopySelectionTextIntent.cut(SelectionChangedCause.keyboard),
          SingleActivator(LogicalKeyboardKey.keyX, meta: true):
              CopySelectionTextIntent.cut(SelectionChangedCause.keyboard),
        },
        child: Actions(
          actions: <Type, Action<Intent>>{
            SelectAllTextIntent: CallbackAction<SelectAllTextIntent>(
              onInvoke: (_) {
                _selectAllFromKeyboard();
                return null;
              },
            ),
            CopySelectionTextIntent: CallbackAction<CopySelectionTextIntent>(
              onInvoke: (intent) {
                _copyOrCutFromKeyboard(isCut: intent.collapseSelection);
                return null;
              },
            ),
          },
          child: Listener(
            behavior: HitTestBehavior.translucent,
            onPointerDown: _handlePointerDown,
            child: SelectionArea(
              key: _selectionKey,
              focusNode: _focusNode,
              contextMenuBuilder: _buildSelectionToolbar,
              onSelectionChanged: (content) => _selectedContent = content,
              child: widget.child,
            ),
          ),
        ),
      ),
    );
  }
}

class _ContextMenuAction {
  const _ContextMenuAction({
    required this.label,
    required this.icon,
    required this.enabled,
    required this.onTap,
    this.shortcut,
  });

  final String label;
  final IconData icon;
  final bool enabled;
  final VoidCallback onTap;
  final String? shortcut;
}

class _FloatingSelectionMenu extends StatefulWidget {
  const _FloatingSelectionMenu({
    required this.position,
    required this.actions,
    required this.onDismiss,
  });

  final Offset position;
  final List<_ContextMenuAction> actions;
  final VoidCallback onDismiss;

  @override
  State<_FloatingSelectionMenu> createState() => _FloatingSelectionMenuState();
}

class _FloatingSelectionMenuState extends State<_FloatingSelectionMenu> {
  final ValueNotifier<int?> _hoveredIndex = ValueNotifier<int?>(null);

  @override
  void dispose() {
    _hoveredIndex.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const menuWidth = 212.0;
    final estimatedHeight = widget.actions.length * 40.0 + 16.0;
    final screen = MediaQuery.sizeOf(context);
    const margin = 12.0;
    final left = widget.position.dx.clamp(
      margin,
      (screen.width - menuWidth - margin).clamp(margin, double.infinity),
    );
    final top = widget.position.dy.clamp(
      margin,
      (screen.height - estimatedHeight - margin).clamp(margin, double.infinity),
    );

    return Stack(
      children: [
        Positioned.fill(
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: (_) => widget.onDismiss(),
          ),
        ),
        Positioned(
          left: left,
          top: top,
          child: TextFieldTapRegion(
            child: TapRegion(
              groupId: SelectableRegion,
              child: Material(
              color: Colors.transparent,
              child: Container(
                key: const ValueKey('atk_selection_context_menu'),
                width: menuWidth,
                padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 6),
                decoration: BoxDecoration(
                  color: AtkPalette.surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AtkPalette.outline),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x220F172A),
                      blurRadius: 24,
                      offset: Offset(0, 10),
                    ),
                    BoxShadow(
                      color: Color(0x0D0F172A),
                      blurRadius: 6,
                      offset: Offset(0, 2),
                    ),
                  ],
                ),
                child: ValueListenableBuilder<int?>(
                  valueListenable: _hoveredIndex,
                  builder: (context, hovered, _) => Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = 0; i < widget.actions.length; i++)
                        _buildItem(widget.actions[i], i, hovered == i),
                    ],
                  ),
                ),
              ),
            ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildItem(_ContextMenuAction action, int index, bool isHovered) {
    final fg = action.enabled ? AtkPalette.ink : AtkPalette.subtle;
    final iconColor = action.enabled ? AtkPalette.brand : AtkPalette.subtle;
    return MouseRegion(
      cursor: action.enabled ? SystemMouseCursors.click : MouseCursor.defer,
      onEnter: (_) {
        if (action.enabled) _hoveredIndex.value = index;
      },
      onExit: (_) {
        if (_hoveredIndex.value == index) _hoveredIndex.value = null;
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: action.enabled ? action.onTap : null,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          decoration: BoxDecoration(
            color: isHovered && action.enabled
                ? AtkPalette.brandTint
                : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
          ),
          child: Row(
            children: [
              Icon(action.icon, size: 15, color: iconColor),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  action.label,
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: fg,
                  ),
                ),
              ),
              if (action.shortcut != null)
                Text(
                  action.shortcut!,
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: AtkPalette.subtle,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
