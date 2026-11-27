import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/parental_providers.dart';
import '../../core/parental.dart';

/// Pede a senha de 4 dígitos; null se cancelou.
Future<String?> askPin(BuildContext context, {required String title}) =>
    showDialog<String>(
      context: context,
      builder: (_) => _PinDialog(title: title, create: false),
    );

/// Cria uma senha nova (digitar e confirmar); null se cancelou.
Future<String?> createPin(
  BuildContext context, {
  String title = 'Nova senha',
}) => showDialog<String>(
  context: context,
  builder: (_) => _PinDialog(title: title, create: true),
);

/// Sem controle parental: true. Com: pede a senha e avisa se errar.
Future<bool> confirmParentalPin(
  BuildContext context,
  WidgetRef ref, {
  required String title,
}) async {
  final parental = await ref.read(parentalProvider.future);
  if (!parental.enabled) return true;
  if (!context.mounted) return false;
  final pin = await askPin(context, title: title);
  if (pin == null) return false;
  if (parental.check(pin)) return true;
  if (context.mounted) showWrongPin(context);
  return false;
}

void showWrongPin(BuildContext context) =>
    ScaffoldMessenger.maybeOf(context)
        ?.showSnackBar(const SnackBar(content: Text('Senha incorreta')));

class _PinDialog extends StatefulWidget {
  const _PinDialog({required this.title, required this.create});
  final String title;
  final bool create;

  @override
  State<_PinDialog> createState() => _PinDialogState();
}

class _PinDialogState extends State<_PinDialog> {
  final _pin = TextEditingController();
  final _again = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _pin.dispose();
    _again.dispose();
    super.dispose();
  }

  void _confirm() {
    if (!isValidPin(_pin.text)) {
      setState(() => _error = 'A senha tem 4 números');
      return;
    }
    if (widget.create && _again.text != _pin.text) {
      setState(() => _error = 'As senhas não conferem');
      return;
    }
    Navigator.pop(context, _pin.text);
  }

  Widget _field(
    TextEditingController c,
    String label, {
    bool first = false,
    bool next = false,
  }) => Shortcuts(
    shortcuts: const {
      SingleActivator(LogicalKeyboardKey.arrowDown): NextFocusIntent(),
      SingleActivator(LogicalKeyboardKey.arrowUp): PreviousFocusIntent(),
    },
    child: TextField(
      controller: c,
      autofocus: first,
      obscureText: true,
      autocorrect: false,
      enableSuggestions: false,
      maxLength: 4,
      keyboardType: TextInputType.number,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      // Criando: OK no primeiro campo vai para a confirmação.
      textInputAction: next ? TextInputAction.next : TextInputAction.done,
      // (com .next o próprio campo já passa o foco adiante)
      onSubmitted: next ? null : (_) => _confirm(),
      decoration: InputDecoration(labelText: label, counterText: ''),
    ),
  );

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: SizedBox(
      width: 320,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (widget.create) ...[
            _field(_pin, 'Nova senha', first: true, next: true),
            const SizedBox(height: 8),
            _field(_again, 'Confirme a senha'),
          ] else
            _field(_pin, 'Digite a senha', first: true),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ],
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancelar'),
      ),
      FilledButton(onPressed: _confirm, child: const Text('Confirmar')),
    ],
  );
}
