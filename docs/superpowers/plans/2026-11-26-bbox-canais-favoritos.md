# Bbox — Favoritos, recentes, busca e número direto (canais) — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Favoritos e recentes de canais como categorias, busca de canais e número direto.

**Architecture:** Núcleo em `lib/core/channel_prefs.dart` (chave, recentes, busca, entrada de número); `Storage` grava `favorites_channels.json`/`recent_channels.json`; estado em `lib/app/channel_providers.dart`; UI em `live_screen.dart`, `channel_search_screen.dart`, `channel_number_overlay.dart` e no `player_screen.dart`.

**Tech Stack:** Flutter 3.50 · Riverpod 3.

**Spec:** `docs/superpowers/specs/2026-11-26-bbox-canais-favoritos-design.md`

## Global Constraints
- Chave do canal = `normalizeKey(name)` (vazio → url).
- Recentes: máx. 20, mais recente primeiro, sem repetição.
- Categorias: `★ Favoritos`, `Recentes` antes de `Todos`, só com itens.
- Favoritar: `S`, `contextMenu`, clique longo; ★ no nome.
- Busca: lupa (tooltip `Buscar canais`) e `Ctrl+F`; campo `Buscar canais`; nome sem acento ou número (prefixo).
- Número: dígitos 0–9 (e numpad); mostra o número; 1,5 s depois abre; inexistente → `Canal N não existe`.

## Review Focus
- Lista atualizada com URLs novas → favoritos continuam (chave pelo nome) (Task 1).
- Dois canais com o mesmo nome (ex.: "Globo" SP e RJ) → favoritar um marca os dois; aceitável e visível (Task 1).
- Número digitado rápido (3 dígitos) → só abre uma vez, no fim (Tasks 1, 3).
- Busca com TextField: `S` e dígitos digitados no campo não favoritam nem abrem canal (Task 3).
- Favoritos vazios depois de desmarcar o último → categoria some e a seleção volta a `Todos` (Task 3).

---

### Task 1: Núcleo e armazenamento
**Files:** Create `lib/core/channel_prefs.dart`; Modify `lib/core/storage.dart`, `test/fakes.dart`; Test `test/channel_prefs_test.dart`
**Produces:** `String channelKey(Channel c)`; `class RecentChannels { final List<String> keys; RecentChannels touch(String key); static const empty; toJson/fromJson }` (máx. 20); `List<Channel> searchChannels(List<Channel> all, String q)`; `List<Channel> channelsForKeys(List<Channel> all, List<String> keys)` (ordem das chaves, primeiro canal de cada chave); `class NumberEntry { String digits; NumberEntry add(String d) /* máx. 4 */; int? get number; }`; Storage `loadChannelFavorites/saveChannelFavorites` (`Favorites`), `loadRecentChannels/saveRecentChannels`.
- [ ] Testes: chave ignora acento/caixa; touch move ao topo, sem repetição, corta em 20; busca por nome sem acento e por número; channelsForKeys respeita ordem e ignora chaves sumidas; NumberEntry limita 4 dígitos; ida e volta Storage.
- [ ] RED → GREEN → commit `feat(canais): favoritos, recentes e busca (núcleo)`.

### Task 2: Estado
**Files:** Create `lib/app/channel_providers.dart`; Test `test/channel_providers_test.dart`
**Produces:** `channelFavoritesProvider` (AsyncNotifier<Favorites>, `toggle(Channel)`), `recentChannelsProvider` (AsyncNotifier<RecentChannels>, `touch(Channel)`), `favoriteChannelsProvider`, `recentChannelListProvider` (FutureProvider<List<Channel>> cruzando com `playlistProvider`).
- [ ] Testes: toggle persiste e lista; touch persiste e ordena; listas seguem a playlist atual.
- [ ] RED → GREEN → commit `feat(canais): estado de favoritos e recentes`.

### Task 3: Ao vivo
**Files:** Modify `lib/features/live/live_screen.dart`; Create `lib/features/live/channel_search_screen.dart`, `lib/features/live/channel_number_overlay.dart`; Tests `test/live_screen_test.dart`, `test/channel_search_test.dart`
**Produces:** categorias virtuais; ★; S/menu/clique longo; lupa + Ctrl+F → `ChannelSearchScreen` (abre o player com os resultados); `ChannelNumberOverlay` + entrada de número (Timer 1,5 s) abrindo o canal na lista "Todos"; aviso inexistente (SnackBar).
- [ ] Testes: S favorita e categoria aparece; abrir pela categoria passa só favoritos ao player; desmarcar o último volta a Todos; Ctrl+F abre busca, filtra, Enter abre player; dígitos 1,2 → após 1,5 s abre o canal 12 (ou aviso); S digitado no campo de busca não favorita.
- [ ] RED → GREEN → commit `feat(canais): categorias, busca e número no Ao vivo`.

### Task 4: Player
**Files:** Modify `lib/features/player/player_screen.dart`, `lib/features/player/player_keys.dart`; Test `test/player_keys_test.dart`
**Produces:** ao sintonizar → `recentChannelsProvider.touch`; `S`/menu → favorito com aviso `★ Adicionado aos favoritos`/`Removido dos favoritos`; dígitos → `ChannelNumberOverlay` e sintoniza (troca para a lista completa se preciso); `PlayerAction.favorite`.
- [ ] Testes: `actionFor(keyS) == favorite`, `actionFor(contextMenu) == favorite`; `digitOf(key)` para 0–9 e numpad.
- [ ] RED → GREEN → analyze → build Windows → commit `feat(canais): favoritos, recentes e número no player`.
