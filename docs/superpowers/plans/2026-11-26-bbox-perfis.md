# Bbox — Perfis — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Perfis com dados pessoais separados por pasta e tela "Quem está assistindo?".

**Architecture:** `lib/core/profiles.dart` (modelo + `ProfileStore` em `profiles.json` na pasta principal); `Storage` ganha `profileDir` para os arquivos pessoais; `lib/app/profile_providers.dart` escolhe o perfil ativo e `storageProvider` passa a depender dele; estados pessoais assistem (`watch`) o armazenamento e gravam no da origem. UI em `lib/features/profiles/`.

**Tech Stack:** Flutter 3.50 · Riverpod 3.

**Spec:** `docs/superpowers/specs/2026-11-26-bbox-perfis-design.md`

## Global Constraints
- Máx. 10 perfis; 12 avatares (`kAvatarCount = 12`); nome obrigatório (aparado, até 20 caracteres).
- Perfil `main` ("Principal") = pasta principal; outros `profiles/<id>/`.
- Pessoais: `progress.json`, `favorites_vod.json`, `favorites_channels.json`, `recent_channels.json`, `last_channel.txt`, `vod_prefs.json`.
- Textos: `Quem está assistindo?`, `Gerenciar perfis`, `Adicionar perfil`, `Apagar perfil`, `Trocar perfil` (tooltip do avatar), `Perfis` (item da aba Listas).

## Review Focus
- Trocar de perfil com progresso pendente (debounce 2 s) → grava no perfil antigo, não no novo (Task 2).
- Apagar o perfil ativo → volta para "Quem está assistindo?" (ou segue com o único restante) (Tasks 2, 3).
- `profiles.json` corrompido/ausente → um perfil "Principal"; nada some (Task 1).
- Usuário atual (sem `profiles.json`) → continua vendo o mesmo histórico (Task 1).
- Listas/guia/TMDB não recarregam nem somem ao trocar de perfil (Task 2).

---

### Task 1: Núcleo
**Files:** Create `lib/core/profiles.dart`; Modify `lib/core/storage.dart`; Test `test/profiles_test.dart`
**Produces:** `class Profile {id, name, avatar}`; `class ProfileList { profiles; add(name, avatar) (null se cheio); update(id, {name, avatar}); remove(id) (não remove o último); byId }`, `ProfileList.initial` = [Principal/main/0]; `ProfileStore(Directory base) load()/save()`; `Directory profileDirFor(Directory base, String id)`; `Storage(dir, {Directory? profileDir})`; `Storage.deleteProfileData()`.
- [ ] Testes: add até 10; nome vazio rejeitado; remove nunca o último; store ida e volta; arquivo corrompido → initial; dois Storages: listas compartilhadas, histórico separado; `main` lê arquivos legados; deleteProfileData apaga só pessoais.
- [ ] RED → GREEN → commit `feat(perfis): modelo e armazenamento por perfil`.

### Task 2: Estado
**Files:** Create `lib/app/profile_providers.dart`; Modify `lib/app/providers.dart`, `watch_providers.dart`, `channel_providers.dart`, `vod_providers.dart`; Test `test/profile_providers_test.dart`
**Produces:** `baseDirProvider` (FutureProvider<Directory>), `profilesProvider` (AsyncNotifier<ProfileList>: `add`, `edit`, `remove`), `activeProfileProvider` (Notifier<String?>: `select(id)` grava progresso pendente antes, `signOut()`); `storageProvider` = Storage(base, profileDir do ativo ou main).
- [ ] Testes (pasta temporária): histórico separado entre perfis; progresso pendente vai ao perfil antigo; lista de canais compartilhada e não recarrega; remover ativo → ativo null.
- [ ] RED → GREEN → commit `feat(perfis): perfil ativo e dados pessoais por perfil`.

### Task 3: Telas
**Files:** Create `lib/features/profiles/profile_avatar.dart`, `profile_picker_screen.dart`, `profiles_manage_screen.dart`; Modify `lib/app/home_gate.dart`, `lib/app/main_shell.dart`, `lib/features/lists/lists_screen.dart`; Test `test/profiles_ui_test.dart`
**Produces:** `ProfileAvatar(avatar, size)`; picker (foco no 1º, Enter escolhe); gerenciar (adicionar/editar/apagar com confirmação); HomeGate mostra picker com 2+ perfis e nenhum ativo; avatar `Trocar perfil` na barra (2+ perfis); item `Perfis` na aba Listas.
- [ ] Testes: 1 perfil → sem picker; 2 perfis → picker, escolher abre abas; avatar volta ao picker; adicionar/renomear/apagar; não apaga o último.
- [ ] RED → GREEN → analyze → build Windows → commit `feat(perfis): quem está assistindo e gerenciar perfis`.
