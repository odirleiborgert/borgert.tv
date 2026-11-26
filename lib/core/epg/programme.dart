/// Um programa do guia. Horários sempre em UTC.
class Programme {
  const Programme({
    required this.start,
    required this.stop,
    required this.title,
    this.description,
  });

  final DateTime start;
  final DateTime stop;
  final String title;
  final String? description;

  Map<String, dynamic> toJson() => {
        's': start.millisecondsSinceEpoch,
        'e': stop.millisecondsSinceEpoch,
        't': title,
        if (description != null) 'd': description,
      };

  factory Programme.fromJson(Map<String, dynamic> j) => Programme(
        start: DateTime.fromMillisecondsSinceEpoch(j['s'] as int, isUtc: true),
        stop: DateTime.fromMillisecondsSinceEpoch(j['e'] as int, isUtc: true),
        title: j['t'] as String,
        description: j['d'] as String?,
      );

  @override
  bool operator ==(Object other) =>
      other is Programme &&
      other.start == start &&
      other.stop == stop &&
      other.title == title &&
      other.description == description;

  @override
  int get hashCode => Object.hash(start, stop, title, description);

  @override
  String toString() => 'Programme($title, $start–$stop)';
}
