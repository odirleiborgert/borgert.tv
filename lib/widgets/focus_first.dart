import 'package:material_ui/material_ui.dart';

/// Como `autofocus`, mas para o primeiro item focável dentro de [child]:
/// só age se nada estiver focado ainda.
class FocusFirst extends StatefulWidget {
  const FocusFirst({super.key, required this.child});
  final Widget child;

  @override
  State<FocusFirst> createState() => _FocusFirstState();
}

class _FocusFirstState extends State<FocusFirst> {
  final _node = FocusNode(skipTraversal: true, canRequestFocus: false);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final current = FocusManager.instance.primaryFocus;
      if (current != null && current is! FocusScopeNode) return;
      final first = _node.traversalDescendants.firstOrNull;
      first?.requestFocus();
    });
  }

  @override
  void dispose() {
    _node.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      Focus(focusNode: _node, child: widget.child);
}
