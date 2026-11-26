# Bbox — Filmes e séries, Etapa 1: duas listas + tela Listas — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Lista de Canais e lista de Filmes e séries salvas separadamente, tela Listas para atualizar/trocar/remover, abas no topo, migração sem perda.

**Architecture:** `PlaylistKind {channels, vod}`; `Storage` com um arquivo por tipo e migração do `playlist.json`; `playlistsProvider` (family por tipo) com `playlistProvider` = canais (mantém todos os usos atuais) e `vodPlaylistProvider`. Casca de navegação `MainShell` com abas.

**Tech Stack:** Flutter 3.50 · Riverpod 3 (`AsyncNotifierProvider.family`) · arquivos JSON.

**Spec:** `docs/superpowers/specs/2026-11-26-bbox-filmes-series-design.md` (Etapa 1)

## Global Constraints
- Abas: `Ao vivo` · `Filmes` · `Séries` · `Listas`.
- Arquivos: `playlist_channels.json`, `playlist_vod.json`; `playlist.json` antigo migra para Canais (lido, regravado no novo nome, apagado).
- Atualizar nunca roda sozinho ao abrir o app.
- Guia (EPG) só na lista de Canais; campo de guia só aparece ao adicionar Canais.
- Remover pede confirmação; remover Canais apaga também o guia e o último canal.
- Tudo navegável por controle remoto.

## Review Focus
- Usuário com `playlist.json` antigo (com `epgUrl`) abre a versão nova → vê os mesmos canais e o guia continua (Task 1).
- Atualizar lista de link que agora falha (404) → mensagem e lista anterior mantida (Task 2).
- Atualizar lista mantém o `epgUrl` digitado pelo usuário quando a lista nova não traz `url-tvg` (Task 2).
- Remover só a lista de filmes não mexe em canais, guia nem último canal (Tasks 1–2).
- Sem nenhuma lista → boas-vindas; só com lista de filmes → abre direto em Filmes, Ao vivo mostra aviso para adicionar canais (Task 4).

---

### Task 1: Storage por tipo + migração
**Files:** Modify `lib/core/storage.dart`, `test/fakes.dart`; Test `test/storage_test.dart`
**Produces:** `enum PlaylistKind { channels, vod }`; `Storage.loadPlaylist([PlaylistKind kind = PlaylistKind.channels])`, `savePlaylist(SavedPlaylist p, [PlaylistKind kind = .channels])`, `removePlaylist(PlaylistKind kind)` (canais: apaga também `epg.json` e `last_channel.txt`). `clear()` apaga tudo. `MemoryStorage` igual, com `Map<PlaylistKind, SavedPlaylist?>` mantendo o campo `playlist` como atalho de canais.
- [ ] Testes: ida e volta por tipo e independência; `playlist.json` antigo é lido como canais, regravado como `playlist_channels.json` e o antigo some; remover vod mantém canais/guia/último canal; remover canais apaga guia e último canal.
- [ ] RED → implementar → GREEN → commit `feat(listas): armazenamento por tipo e migração`.

### Task 2: Providers por tipo + atualizar
**Files:** Modify `lib/app/providers.dart`, `lib/core/playlist_loader.dart` (nada), Test `test/playlists_provider_test.dart`
**Produces:** `final playlistsProvider = AsyncNotifierProvider.family<PlaylistNotifier, SavedPlaylist?, PlaylistKind>(PlaylistNotifier.new)`; `final playlistProvider = playlistsProvider(PlaylistKind.channels)`; `final vodPlaylistProvider = playlistsProvider(PlaylistKind.vod)`. `PlaylistNotifier(this.kind)`; métodos existentes mantidos (`addFromUrl`, `addFromFile`, `setEpgUrl`, `remove` → `removePlaylist(kind)`), novo `Future<void> reload()` — só para origem link (`source` começa com http); baixa de novo, mantém `epgUrl` atual se a lista nova não trouxer, lança `PlaylistLoadException` e mantém a anterior em falha. `bool get isFile` em `SavedPlaylist` (origem não-http).
- [ ] Testes: add vod não altera canais; `reload` sucesso troca canais e atualiza `updatedAt`; `reload` 404 lança e mantém; `reload` preserva `epgUrl` digitado; `remove` vod mantém canais.
- [ ] RED → GREEN → suíte inteira verde → commit `feat(listas): estado por tipo e atualizar`.

### Task 3: Tela de adicionar por tipo
**Files:** Modify `lib/features/onboarding/add_playlist_screen.dart`; Test `test/add_playlist_screen_test.dart`
**Produces:** `AddPlaylistScreen({PlaylistKind kind = PlaylistKind.channels, bool popOnDone = false})` — título `Lista de canais` / `Lista de filmes e séries`; campo de guia só em canais; `popOnDone` fecha a tela ao concluir (uso a partir da tela Listas).
- [ ] Testes: vod sem campo de guia e salva em `vod`; `popOnDone` fecha.
- [ ] RED → GREEN → commit `feat(listas): adicionar lista por tipo`.

### Task 4: Abas, boas-vindas e tela Listas
**Files:** Create `lib/app/main_shell.dart`, `lib/features/lists/lists_screen.dart`, `lib/features/onboarding/welcome_screen.dart`, `lib/features/vod/vod_placeholder.dart`; Modify `lib/app/home_gate.dart`, `lib/features/live/live_screen.dart` (remove "Trocar lista"; sem lista de canais → aviso com botão para adicionar); Tests `test/main_shell_test.dart`, `test/lists_screen_test.dart`, ajustes em `test/add_playlist_screen_test.dart`/`live_screen_test.dart`
**Produces:**
- `HomeGate`: nenhuma lista → `WelcomeScreen` (botões `Adicionar lista de canais`, `Adicionar lista de filmes e séries`); senão `MainShell(initialTab: canais ? 0 : 1)`.
- `MainShell`: barra de abas (FocusableTile) + conteúdo; ↑ do conteúdo chega às abas; aba Filmes/Séries → `VodPlaceholder(kind: movies|series)`: sem lista vod → `Adicione uma lista de filmes e séries` + botão; com lista → `N títulos na lista — o acervo chega na próxima etapa`.
- `ListsScreen`: um cartão por tipo: título, origem (`link` ou `arquivo`), `N itens`, `atualizada dd/MM HH:mm`; botões `Atualizar` (link) / `Importar de novo` (arquivo, abre seletor), `Trocar` (abre AddPlaylistScreen com popOnDone), `Remover` (confirmação `Remover a lista de …?`). Sem lista: botão `Adicionar`. Erro de atualizar aparece no cartão.
- [ ] Testes: boas-vindas sem listas; só vod → abre na aba Filmes e Ao vivo mostra aviso; abas trocam conteúdo por toque e por setas; Listas mostra contagens; Remover vod com confirmação mantém canais; Atualizar com erro mostra mensagem.
- [ ] RED → GREEN → `analyze` limpo → `flutter build windows --release` → commit `feat(listas): abas, boas-vindas e tela Listas`.
