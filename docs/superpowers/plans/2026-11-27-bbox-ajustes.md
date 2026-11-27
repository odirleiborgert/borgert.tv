# Aba Ajustes Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Trocar a coluna de cartões da aba Listas por "Ajustes" com menu lateral de seções.

**Architecture:** O corpo do diálogo do Guia vira `EpgSettingsPanel` (usado no diálogo e na seção). `ListsScreen` vira o menu + conteúdo (`SettingsSection`), reaproveitando `_ListCard`, `ParentalCard`, histórico e perfis.

**Tech Stack:** Flutter 3.50, Riverpod 3.5.

**Spec:** `docs/superpowers/specs/2026-11-27-bbox-ajustes-design.md`

## Global Constraints
- Textos: `Ajustes`, `Minhas listas`, `Guia de programação`, `Perfis`, `Controle parental`, `Histórico`, `Sobre`, `● em dia`, `● atualizada há N dias`/`há 1 dia`, `infantil`, `Gerenciar perfis`, `N no Continuar assistindo`, `Versão 1.0.0`, `Adicione uma lista de canais para usar o guia.`
- Data relativa usa `clockProvider`.
- `./run.sh test`, `./run.sh analyze`, `dart format lib test`.

## Review Focus
1. Mover o foco pelo menu com ↓ rápido → conteúdo troca sem erro e o foco não pula para o conteúdo.
2. Do conteúdo, ← volta ao menu na seção certa.
3. Celular: voltar da seção retorna ao menu.
4. Perfil infantil com perfil único: aba Ajustes aparece e Gerenciar perfis segue com senha.
5. Lista removida/adicionada com a seção aberta → seção atualiza.

---

### Task 1: Painel do Guia
**Files:** Modify `lib/features/epg/epg_settings_dialog.dart` (`class EpgSettingsPanel extends ConsumerStatefulWidget { const EpgSettingsPanel({bool autofocus = false}); }`; diálogo = `AlertDialog(title, content: EpgSettingsPanel(autofocus: true), actions: [Cancelar])`).
- [ ] Testes atuais do diálogo continuam passando (`live_screen_test`, `lists_screen_test`). Commit `refactor(guia): painel reaproveitável`.

### Task 2: Ajustes
**Files:** Modify `lib/features/lists/lists_screen.dart`, `lib/app/main_shell.dart` (aba `Ajustes`); Test `test/lists_screen_test.dart`, `test/main_shell_test.dart`, `test/parental_ui_test.dart`, `test/profiles_ui_test.dart`.
- [ ] Testes: `menu com as seções e Minhas listas aberta`; `foco no menu troca a seção`; `selo em dia e atualizada há N dias`; `Guia na seção mostra o endereço`; `Perfis mostra os perfis e o selo infantil`; `Histórico conta o Continuar e limpa`; `Sobre mostra a versão`; `celular: menu em tela cheia e seção abre por cima`; `← do conteúdo volta ao menu`; ajustes nos testes que tocavam direto em Perfis/Limpar histórico/Ligar e na aba `Listas`.
- [ ] RED → GREEN; analyze limpo → commit `feat(ajustes): aba Ajustes com menu lateral`; `./run.sh build windows --release`.
