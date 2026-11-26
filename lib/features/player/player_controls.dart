import 'package:material_ui/material_ui.dart';

/// Botões do player para mouse e toque (celular).
class PlayerControls extends StatelessWidget {
  const PlayerControls({
    super.key,
    required this.onBack,
    required this.onPrevious,
    required this.onNext,
    required this.onList,
    required this.onFullscreen,
  });

  final VoidCallback onBack;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final VoidCallback onList;
  final VoidCallback onFullscreen;

  @override
  Widget build(BuildContext context) {
    // Fora da ordem de foco: o controle remoto usa as teclas, não estes botões.
    return ExcludeFocus(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: 'Voltar',
            onPressed: onBack,
            icon: const Icon(Icons.arrow_back),
          ),
          IconButton(
            tooltip: 'Canal anterior',
            onPressed: onPrevious,
            icon: const Icon(Icons.keyboard_arrow_up),
          ),
          IconButton(
            tooltip: 'Próximo canal',
            onPressed: onNext,
            icon: const Icon(Icons.keyboard_arrow_down),
          ),
          IconButton(
            tooltip: 'Lista de canais',
            onPressed: onList,
            icon: const Icon(Icons.list),
          ),
          IconButton(
            tooltip: 'Tela cheia',
            onPressed: onFullscreen,
            icon: const Icon(Icons.fullscreen),
          ),
        ],
      ),
    );
  }
}
