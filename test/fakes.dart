import 'dart:io';

import 'package:bbox/core/channel.dart';
import 'package:bbox/core/epg/epg_guide.dart';
import 'package:bbox/core/storage.dart';

/// Storage em memória: testes de widget não podem fazer IO real.
class MemoryStorage extends Storage {
  MemoryStorage() : super(Directory('unused'));
  SavedPlaylist? playlist;
  String? lastChannelUrl;
  EpgGuide? epg;

  @override
  Future<SavedPlaylist?> loadPlaylist() async => playlist;
  @override
  Future<void> savePlaylist(SavedPlaylist p) async => playlist = p;
  @override
  Future<String?> loadLastChannelUrl() async => lastChannelUrl;
  @override
  Future<void> saveLastChannelUrl(String url) async => lastChannelUrl = url;
  @override
  Future<EpgGuide?> loadEpg() async => epg;
  @override
  Future<void> saveEpg(EpgGuide g) async => epg = g;
  @override
  Future<void> clear() async {
    playlist = null;
    lastChannelUrl = null;
    epg = null;
  }
}

const sampleChannels = [
  Channel(number: 1, name: 'Esporte 1', url: 'http://e1', group: 'Esportes'),
  Channel(number: 2, name: 'Jornal', url: 'http://n1', group: 'Notícias', logo: 'http://falha/logo.png'),
  Channel(number: 3, name: 'Esporte 2', url: 'http://e2', group: 'Esportes'),
];
