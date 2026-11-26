import 'package:material_ui/material_ui.dart';

import '../../core/vod/vod_catalog.dart';

/// Provisório até a Task 6.
class MovieDetailsScreen extends StatelessWidget {
  const MovieDetailsScreen({super.key, required this.movie});
  final VodMovie movie;
  @override
  Widget build(BuildContext context) =>
      Scaffold(body: Center(child: Text(movie.name)));
}

/// Provisório até a Task 6.
class SeriesDetailsScreen extends StatelessWidget {
  const SeriesDetailsScreen({super.key, required this.series});
  final VodSeries series;
  @override
  Widget build(BuildContext context) =>
      Scaffold(body: Center(child: Text(series.name)));
}
