import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Tamanhos maiores na TV (vista de longe) e ajuste para celular.
class UiScale {
  const UiScale._(
    this.factor,
    this.isTv,
    this.isPhone, {
    this.tvDevice = false,
  });

  static const normal = UiScale._(1.0, false, false);

  final double factor;

  /// Tela grande vista de longe (tamanhos maiores).
  final bool isTv;
  final bool isPhone;

  /// O aparelho é uma Android TV / TV Box, qualquer que seja o tamanho da
  /// tela (a Falcon Prime desenha em 960×540): controle remoto e teclado da
  /// TV, que flutua por cima da tela.
  final bool tvDevice;

  double call(double v) => v * factor;

  /// Margem lateral do conteúdo (destaque, fileiras, detalhes). No celular é
  /// estreita, alinhada com o logotipo e as abas da barra.
  double get edge => isPhone ? 16 : call(40);

  /// Altura da barra do topo (sem a barra de status). No celular são duas
  /// linhas: logotipo e botões em cima, abas embaixo.
  double get topBar => isPhone ? 2 * kPhoneBarRow : call(64);

  /// TV: aparelho Android TV com tela ≥ 1200, ou qualquer tela ≥ 1600.
  static UiScale resolve({required double width, required bool tvDevice}) {
    if ((tvDevice && width >= 1200) || width >= 1600) {
      return UiScale._(1.35, true, false, tvDevice: tvDevice);
    }
    if (width < 600) return UiScale._(1.0, false, true, tvDevice: tvDevice);
    return tvDevice
        ? const UiScale._(1.0, false, false, tvDevice: true)
        : normal;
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
      old.scale.factor != scale.factor ||
      old.scale.isPhone != scale.isPhone ||
      old.scale.tvDevice != scale.tvDevice;
}

/// Altura de cada linha da barra do topo no celular.
const kPhoneBarRow = 46.0;

const _device = MethodChannel('bbox/device');

/// Android TV / TV Box (canal nativo). Fora do Android ou com erro: false.
Future<bool> detectTvDevice() async {
  try {
    return await _device.invokeMethod<bool>('isTv') ?? false;
  } catch (_) {
    return false;
  }
}
