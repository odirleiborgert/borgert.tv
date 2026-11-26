import 'package:material_ui/material_ui.dart';

import '../../core/channel.dart';

/// Provisório até a Task 6.
class PlayerScreen extends StatelessWidget {
  const PlayerScreen({super.key, required this.channels, required this.initialIndex});
  final List<Channel> channels;
  final int initialIndex;
  @override
  Widget build(BuildContext context) =>
      Scaffold(body: Center(child: Text(channels[initialIndex].name)));
}
