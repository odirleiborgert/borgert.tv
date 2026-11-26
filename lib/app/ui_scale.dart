import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Tamanhos maiores na TV (vista de longe) e ajuste para celular.
class UiScale {
  const UiScale._(this.factor, this.isTv, this.isPhone);

  static const normal = UiScale._(1.0, false, false);

  final double factor;
  final bool isTv;
  final bool isPhone;

  double call(double v) => v * factor;

  /// TV: aparelho Android TV com tela ≥ 1200, ou qualquer tela ≥ 1600.
  static UiScale resolve({required double width, required bool tvDevice}) {
    if ((tvDevice && width >= 1200) || width >= 1600) {
      return const UiScale._(1.35, true, false);
    }
    if (width < 600) return const UiScale._(1.0, false, true);
    return normal;
  }

  static UiScale of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<UiScaleScope>()?.scale ??
      normal;
}

class UiScaleScope extends InheritedWidget {
  const UiScaleScope({super.key, required this.scale, required super.child});
  final UiScale scale;

  @override
  bool updateShouldNotify(UiScaleScope old) =>
      old.scale.factor != scale.factor || old.scale.isPhone != scale.isPhone;
}

const _device = MethodChannel('bbox/device');

/// Android TV / TV Box (canal nativo). Fora do Android ou com erro: false.
Future<bool> detectTvDevice() async {
  try {
    return await _device.invokeMethod<bool>('isTv') ?? false;
  } catch (_) {
    return false;
  }
}
