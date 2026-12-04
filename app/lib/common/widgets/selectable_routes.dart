import 'package:material_ui/material_ui.dart';

/// Provides a selection area for each route so Select all stays on that screen.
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
  // Selection can take focus on pointer input without adding an extra Tab stop.
  final _focusNode = FocusNode(skipTraversal: true);

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SelectionArea(focusNode: _focusNode, child: widget.child);
  }
}
