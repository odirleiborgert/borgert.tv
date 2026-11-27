import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'storage.dart';

/// Perfil que usa a pasta principal (quem já usava o app continua nele).
const kMainProfileId = 'main';
const kMaxProfiles = 10;
const kAvatarCount = 12;
const kMaxProfileName = 20;

class Profile {
  const Profile({
    required this.id,
    required this.name,
    required this.avatar,
    this.kids = false,
  });
  final String id;
  final String name;

  /// Perfil infantil: só vê conteúdo infantil.
  final bool kids;

  /// Índice do desenho (0..kAvatarCount-1).
  final int avatar;

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'avatar': avatar,
    if (kids) 'kids': true,
  };

  factory Profile.fromJson(Map<String, dynamic> j) => Profile(
    id: j['id'] as String,
    name: j['name'] as String,
    avatar: ((j['avatar'] as num?)?.toInt() ?? 0) % kAvatarCount,
    kids: j['kids'] == true,
  );
}

String? _cleanName(String name) {
  final n = name.trim();
  if (n.isEmpty) return null;
  return n.length > kMaxProfileName ? n.substring(0, kMaxProfileName) : n;
}

class ProfileList {
  const ProfileList(this.profiles);
  final List<Profile> profiles;

  static const initial = ProfileList([
    Profile(id: kMainProfileId, name: 'Principal', avatar: 0),
  ]);

  Profile? byId(String id) {
    for (final p in profiles) {
      if (p.id == id) return p;
    }
    return null;
  }

  /// Novo perfil; null se o nome é vazio ou já há [kMaxProfiles].
  ProfileList? add(String name, int avatar, {bool kids = false}) {
    final n = _cleanName(name);
    if (n == null || profiles.length >= kMaxProfiles) return null;
    final rnd = Random();
    String id;
    do {
      id =
          'p${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}'
          '${rnd.nextInt(1 << 20).toRadixString(36)}';
    } while (byId(id) != null);
    return ProfileList([
      ...profiles,
      Profile(id: id, name: n, avatar: avatar % kAvatarCount, kids: kids),
    ]);
  }

  /// Muda nome/avatar/infantil; nome vazio mantém o anterior.
  ProfileList update(String id, {String? name, int? avatar, bool? kids}) =>
      ProfileList([
        for (final p in profiles)
          if (p.id == id)
            Profile(
              id: p.id,
              name: (name == null ? null : _cleanName(name)) ?? p.name,
              avatar: (avatar ?? p.avatar) % kAvatarCount,
              kids: kids ?? p.kids,
            )
          else
            p,
      ]);

  /// Apaga; o último perfil nunca sai.
  ProfileList remove(String id) => profiles.length <= 1
      ? this
      : ProfileList([
          for (final p in profiles)
            if (p.id != id) p,
        ]);

  List<Map<String, dynamic>> toJson() => [for (final p in profiles) p.toJson()];

  factory ProfileList.fromJson(Object? j) {
    final list = [
      for (final p in j as List) Profile.fromJson(p as Map<String, dynamic>),
    ];
    return list.isEmpty ? initial : ProfileList(list);
  }
}

/// Pasta dos dados pessoais do perfil.
Directory profileDirFor(Directory base, String id) =>
    id == kMainProfileId ? base : Directory('${base.path}/profiles/$id');

/// Lista de perfis em `profiles.json` na pasta principal.
class ProfileStore {
  ProfileStore(this.base);
  final Directory base;

  File get _file => File('${base.path}/profiles.json');

  Future<ProfileList> load() async {
    try {
      if (!await _file.exists()) return ProfileList.initial;
      return ProfileList.fromJson(jsonDecode(await _file.readAsString()));
    } catch (_) {
      return ProfileList.initial;
    }
  }

  /// Apaga os dados pessoais do perfil (listas e guia ficam).
  Future<void> deleteData(String id) =>
      Storage(base, profileDir: profileDirFor(base, id)).deleteProfileData();

  Future<void> save(ProfileList l) async {
    await base.create(recursive: true);
    final tmp = File('${_file.path}.tmp');
    await tmp.writeAsString(jsonEncode(l.toJson()), flush: true);
    await tmp.rename(_file.path);
  }
}
