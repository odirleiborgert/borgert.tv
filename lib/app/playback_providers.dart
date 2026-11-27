import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/playback_prefs.dart';
import 'providers.dart';

/// Ajustes de reprodução (arquivo compartilhado entre perfis).
final playbackPrefsProvider =
    AsyncNotifierProvider<PlaybackPrefsNotifier, PlaybackPrefs>(
      PlaybackPrefsNotifier.new,
    );

class PlaybackPrefsNotifier extends AsyncNotifier<PlaybackPrefs> {
  @override
  Future<PlaybackPrefs> build() async =>
      (await ref.read(storageProvider.future)).loadPlayback();

  Future<void> change(PlaybackPrefs Function(PlaybackPrefs) edit) async {
    final next = edit(state.value ?? await future);
    state = AsyncData(next);
    await (await ref.read(storageProvider.future)).savePlayback(next);
  }
}
