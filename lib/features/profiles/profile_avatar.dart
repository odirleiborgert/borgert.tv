import 'package:material_ui/material_ui.dart';

import '../../core/profiles.dart';

const _icons = <IconData>[
  Icons.pets,
  Icons.rocket_launch,
  Icons.sports_esports,
  Icons.music_note,
  Icons.local_florist,
  Icons.sports_soccer,
  Icons.star,
  Icons.emoji_nature,
  Icons.palette,
  Icons.wb_sunny,
  Icons.directions_bike,
  Icons.icecream,
];

const _colors = <List<Color>>[
  [Color(0xFF00D9A3), Color(0xFF0077B6)],
  [Color(0xFF7B61FF), Color(0xFF3A1C9E)],
  [Color(0xFFFF8A3D), Color(0xFFC2410C)],
  [Color(0xFF38BDF8), Color(0xFF1D4ED8)],
  [Color(0xFFF472B6), Color(0xFFBE185D)],
  [Color(0xFF4ADE80), Color(0xFF15803D)],
  [Color(0xFFFACC15), Color(0xFFCA8A04)],
  [Color(0xFF2DD4BF), Color(0xFF0F766E)],
  [Color(0xFFA78BFA), Color(0xFF6D28D9)],
  [Color(0xFFFB923C), Color(0xFFEA580C)],
  [Color(0xFF60A5FA), Color(0xFF4338CA)],
  [Color(0xFFF9A8D4), Color(0xFFDB2777)],
];

/// Desenho do perfil: ícone sobre quadrado arredondado colorido.
class ProfileAvatar extends StatelessWidget {
  const ProfileAvatar({super.key, required this.avatar, this.size = 96});
  final int avatar;
  final double size;

  @override
  Widget build(BuildContext context) {
    final i = avatar % kAvatarCount;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * 0.18),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: _colors[i],
        ),
      ),
      child: Icon(_icons[i], size: size * 0.55, color: Colors.white),
    );
  }
}
