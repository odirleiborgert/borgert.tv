/// Um canal de uma lista M3U.
class Channel {
  const Channel({
    required this.number,
    required this.name,
    required this.url,
    required this.group,
    this.logo,
    this.tvgId,
    this.userAgent,
    this.referrer,
    this.drm = false,
  });

  final int number;
  final String name;
  final String url;
  final String group;
  final String? logo;
  final String? tvgId;
  final String? userAgent;
  final String? referrer;

  /// A lista avisou que o vídeo é protegido (#KODIPROP com chave): não toca.
  final bool drm;

  Map<String, dynamic> toJson() => {
    'number': number,
    'name': name,
    'url': url,
    'group': group,
    if (logo != null) 'logo': logo,
    if (tvgId != null) 'tvgId': tvgId,
    if (userAgent != null) 'userAgent': userAgent,
    if (referrer != null) 'referrer': referrer,
    if (drm) 'drm': true,
  };

  factory Channel.fromJson(Map<String, dynamic> j) => Channel(
    number: j['number'] as int,
    name: j['name'] as String,
    url: j['url'] as String,
    group: j['group'] as String,
    logo: j['logo'] as String?,
    tvgId: j['tvgId'] as String?,
    userAgent: j['userAgent'] as String?,
    referrer: j['referrer'] as String?,
    drm: j['drm'] as bool? ?? false,
  );

  @override
  bool operator ==(Object other) =>
      other is Channel &&
      other.number == number &&
      other.name == name &&
      other.url == url &&
      other.group == group &&
      other.logo == logo &&
      other.tvgId == tvgId &&
      other.userAgent == userAgent &&
      other.referrer == referrer &&
      other.drm == drm;

  @override
  int get hashCode => Object.hash(
    number,
    name,
    url,
    group,
    logo,
    tvgId,
    userAgent,
    referrer,
    drm,
  );

  @override
  String toString() => 'Channel($number, $name, $url, $group)';
}
