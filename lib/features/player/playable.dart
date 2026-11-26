import 'package:material_ui/material_ui.dart';

import '../../core/vod/vod_catalog.dart';

/// Algo tocável de filmes e séries.
class Playable {
  const Playable({required this.title, this.subtitle, required this.source});
  final String title;
  final String? subtitle;
  final VodSource source;
}

Future<void> openVodPlayer(BuildContext context, Playable item) => Navigator.of(
  context,
).push(MaterialPageRoute<void>(builder: (_) => VodPlayerScreen(item: item)));

/// Provisório até a Task 7.
class VodPlayerScreen extends StatelessWidget {
  const VodPlayerScreen({super.key, required this.item});
  final Playable item;
  @override
  Widget build(BuildContext context) =>
      Scaffold(body: Center(child: Text(item.title)));
}
