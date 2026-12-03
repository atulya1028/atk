import 'package:material_ui/material_ui.dart';

/// Invokes [onResume] whenever the browser tab or app window regains focus so
/// direct PostgreSQL updates, inserts, and deletes reflect immediately across
/// Patient, Doctor, and Admin portals.
class LiveSyncObserver extends StatefulWidget {
  const LiveSyncObserver({
    super.key,
    required this.onResume,
    required this.child,
  });

  final VoidCallback onResume;
  final Widget child;

  @override
  State<LiveSyncObserver> createState() => _LiveSyncObserverState();
}

class _LiveSyncObserverState extends State<LiveSyncObserver>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      widget.onResume();
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
