import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../app/brand.dart';
import '../../core/channel.dart';
import '../../core/channel_prefs.dart';

/// Número sendo digitado, grande no canto da tela.
class ChannelNumberOverlay extends StatelessWidget {
  const ChannelNumberOverlay({super.key, required this.digits});
  final String digits;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 10),
    decoration: BoxDecoration(
      color: Brand.surfaceHigh.withValues(alpha: 0.95),
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: Brand.accent, width: 2),
    ),
    child: Text(
      digits,
      style: const TextStyle(
        fontSize: 44,
        fontWeight: FontWeight.w900,
        color: Brand.accent,
      ),
    ),
  );
}

/// Junta os dígitos e, 1,5 s após o último, avisa o número completo.
class NumberEntryController extends ChangeNotifier {
  NumberEntryController({required this.onNumber});
  final void Function(int number) onNumber;

  static const wait = Duration(milliseconds: 1500);

  NumberEntry _entry = const NumberEntry();
  Timer? _timer;

  String get digits => _entry.digits;
  bool get active => _entry.digits.isNotEmpty;

  /// Descarta o número sem abrir nada (outra tela foi aberta).
  void cancel() {
    if (!active) return;
    _timer?.cancel();
    _entry = const NumberEntry();
    notifyListeners();
  }

  /// Abre já o número digitado (Enter/OK), sem esperar.
  void confirm() {
    final n = _entry.number;
    cancel();
    if (n != null) onNumber(n);
  }

  void add(String digit) {
    _entry = _entry.add(digit);
    _timer?.cancel();
    _timer = Timer(wait, () {
      final n = _entry.number;
      _entry = const NumberEntry();
      notifyListeners();
      if (n != null) onNumber(n);
    });
    notifyListeners();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}

/// Canal com o número na lista; null se não existir.
Channel? channelByNumber(List<Channel> all, int number) {
  for (final c in all) {
    if (c.number == number) return c;
  }
  return null;
}
