import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/back_to_exit.dart';
import '../../app/brand.dart';
import '../../app/profile_providers.dart';
import '../../app/ui_scale.dart';
import '../../widgets/focusable_tile.dart';
import '../parental/pin_dialog.dart';
import 'profile_avatar.dart';
import 'profiles_manage_screen.dart';

/// "Quem está assistindo?" — aparece ao abrir com 2 ou mais perfis.
class ProfilePickerScreen extends ConsumerStatefulWidget {
  const ProfilePickerScreen({super.key});

  @override
  ConsumerState<ProfilePickerScreen> createState() =>
      _ProfilePickerScreenState();
}

class _ProfilePickerScreenState extends ConsumerState<ProfilePickerScreen> {
  /// Tela de abertura: voltar não fecha o app de primeira.
  final _backToExit = BackToExit();

  @override
  void dispose() {
    _backToExit.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scale = UiScale.of(context);
    final profiles = ref.watch(profilesProvider).value?.profiles ?? const [];
    final size = scale(scale.isPhone ? 88 : 120);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _backToExit.press(context);
      },
      child: Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: EdgeInsets.all(scale(24)),
              child: FocusTraversalGroup(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Quem está assistindo?',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: scale(scale.isPhone ? 26 : 36),
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    SizedBox(height: scale(32)),
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: scale(20),
                      runSpacing: scale(20),
                      children: [
                        for (var i = 0; i < profiles.length; i++)
                          FocusableTile(
                            autofocus: i == 0,
                            focusScale: 1.08,
                            showBackground: false,
                            onSelect: () => ref
                                .read(activeProfileProvider.notifier)
                                .select(profiles[i].id),
                            child: Padding(
                              padding: EdgeInsets.all(scale(8)),
                              child: SizedBox(
                                width: size,
                                child: Column(
                                  children: [
                                    ProfileAvatar(
                                      avatar: profiles[i].avatar,
                                      size: size,
                                    ),
                                    SizedBox(height: scale(10)),
                                    Text(
                                      profiles[i].name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      textAlign: TextAlign.center,
                                      style: TextStyle(fontSize: scale(16)),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                    SizedBox(height: scale(36)),
                    OutlinedButton.icon(
                      onPressed: () async {
                        if (!await confirmParentalPin(
                              context,
                              ref,
                              title: 'Gerenciar perfis',
                            ) ||
                            !context.mounted) {
                          return;
                        }
                        await Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const ProfilesManageScreen(),
                          ),
                        );
                      },
                      icon: const Icon(Icons.edit),
                      label: const Text('Gerenciar perfis'),
                    ),
                    SizedBox(height: scale(8)),
                    Text(
                      'Cada perfil tem seu Continuar assistindo e seus favoritos.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Brand.textSecondary,
                        fontSize: scale(13),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
