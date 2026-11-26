# Bbox — Filmes e séries, Etapa 3: continuar assistindo e favoritos — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Progresso salvo, fileiras Continuar assistindo e Favoritos, ficha com Continuar/Favoritar e episódios marcados, próximo episódio automático, Limpar histórico.

**Architecture:** Núcleo puro em `lib/core/vod/watch_history.dart` (modelo, regra de "visto", próximo episódio, itens do Continuar) e `favorites.dart`; persistência no `Storage` (`progress.json`, `favorites_vod.json`); estado em `lib/app/watch_providers.dart`; telas existentes ganham as fileiras e botões; player de filmes recebe posição inicial, salva progresso e conta o próximo episódio.

**Tech Stack:** Flutter 3.50 · Riverpod 3 · media_kit (`Media(start:)`, `stream.completed`).

**Spec:** `docs/superpowers/specs/2026-11-26-bbox-filmes-series-design.md` (Etapa 3 + decisões)

## Global Constraints
- Chave: filme = `VodMovie.key` (nome limpo + ano); episódio = `VodEpisode.key` (`serie|S01E03`); série = `VodSeries.key`. URL guardada só como reserva.
- Visto: posição ≥ 90 % da duração **ou** faltando < 2 min. Progresso < 30 s não entra no Continuar.
- Gravação: a cada ~10 s tocando, ao pausar e ao sair do player.
- Progresso e favoritos sobrevivem a Atualizar/Trocar/Remover a lista; só `Limpar histórico` (Listas, com confirmação) apaga o progresso. Favoritos saem só desfavoritando.
- Série no Continuar aponta para o próximo episódio após o último visto (vira de temporada); some ao terminar o último episódio ou se removida.
- Fileiras no topo de Filmes e de Séries: `Continuar assistindo` (mais recente primeiro), depois `Favoritos`. Remover do Continuar: tecla Delete/Backspace/menu ou clique longo → `Remover de Continuar assistindo?`.
- Ficha: `Continuar 05:12` (quando há progresso), `Assistir do início`, `Favoritar` / `Favorito` (tecla S também); episódios: `✓` visto, barra de progresso em andamento.
- Fim do episódio: `Próximo episódio em 10 s` com `Cancelar` e `Assistir agora`; tecla N vai direto para o próximo.
- Próximo episódio e Continuar usam a versão preferida do título (`preferredVersionProvider` + `orderSources`).

## Review Focus
- Série com episódios só de algumas temporadas (buracos: T1E1, T1E3, T2E1) → próximo é o seguinte que existe na lista (Task 1).
- Lista trocada e o título sumiu → não aparece no Continuar, mas o progresso volta se o título voltar (Tasks 1, 2).
- Filme visto até o fim → sai do Continuar; revisto do início → volta ao Continuar (Task 1).
- Item removido do Continuar e assistido de novo depois → volta à fileira (Task 1).
- Gravações muito frequentes do progresso não travam a UI nem corrompem o arquivo (Task 2).

---

### Task 1: Histórico e favoritos (núcleo)
**Files:** Create `lib/core/vod/watch_history.dart`, `lib/core/vod/favorites.dart`; Modify `lib/core/storage.dart`, `test/fakes.dart`; Test `test/watch_history_test.dart`
**Produces:**
- `class WatchEntry { final String key; final Duration position; final Duration duration; final DateTime updatedAt; final String url; final String? seriesKey; bool get watched; double get fraction; toJson/fromJson }`; `bool isWatched(Duration position, Duration duration)`.
- `class WatchHistory { final Map<String, WatchEntry> entries; final Map<String, DateTime> dismissed; WatchEntry? operator [](String key); WatchHistory record(WatchEntry e); WatchHistory dismiss(String key, DateTime at); toJson/fromJson; static const empty }`.
- `VodEpisode? nextEpisodeAfter(VodSeries s, VodEpisode ep)`; `({VodEpisode episode, WatchEntry? resume})? seriesTarget(VodSeries s, WatchHistory h)` — episódio do último registro: em andamento → ele (com resume); visto → o seguinte (sem resume); sem seguinte → null.
- `sealed class ContinueItem` → `ContinueMovie(VodMovie movie, WatchEntry entry)`, `ContinueSeries(VodSeries series, VodEpisode episode, WatchEntry? resume, DateTime updatedAt)`; `List<ContinueMovie> continueMovies(VodCatalog c, WatchHistory h)`, `List<ContinueSeries> continueSeries(VodCatalog c, WatchHistory h)` — mais recente primeiro; ignora < 30 s, vistos (filme), dispensados depois do último registro e chaves fora do catálogo.
- `class Favorites { final List<String> keys; /* mais recente primeiro */ bool contains(String key); Favorites toggle(String key); toJson/fromJson }`.
- Storage: `loadWatchHistory/saveWatchHistory` (`progress.json`), `loadFavorites/saveFavorites` (`favorites_vod.json`); `clear()` apaga também esses.
- [ ] Testes: regra de visto (90 %, < 2 min, duração 0 = não visto); próximo episódio com buracos e virada de temporada; série em andamento → mesmo episódio com resume; visto → próximo; último visto → fora; filme visto → fora; dispensado → fora até novo registro; chave fora do catálogo → fora mas mantida no histórico; ordem mais recente primeiro; favoritos toggle e ordem; ida e volta JSON e Storage.
- [ ] RED → GREEN → commit `feat(vod): histórico e favoritos`.

### Task 2: Estado
**Files:** Create `lib/app/watch_providers.dart`; Test `test/watch_providers_test.dart`
**Produces:** `watchHistoryProvider = AsyncNotifierProvider<WatchHistoryNotifier, WatchHistory>` com `record({key, position, duration, url, seriesKey})`, `dismiss(key)`, `clear()`; `favoritesProvider = AsyncNotifierProvider<FavoritesNotifier, Favorites>` com `toggle(key)`; `continueMoviesProvider`, `continueSeriesProvider` (FutureProvider, catálogo × histórico); `favoriteMoviesProvider`, `favoriteSeriesProvider`. Gravação no disco agrupada (no máx. 1 a cada 2 s; `flush()` imediato).
- [ ] Testes: record atualiza estado e grava; 50 records seguidos → poucas gravações e o último valor salvo; dismiss esconde do continuar; clear zera; toggle favorito persiste; continue/favoritos cruzam com o catálogo.
- [ ] RED → GREEN → commit `feat(vod): estado do histórico e favoritos`.

### Task 3: Fileiras Continuar e Favoritos
**Files:** Modify `lib/features/vod/vod_browse_screen.dart`, `lib/features/vod/poster_card.dart` (barra de progresso opcional, `onRemove`), `lib/features/lists/lists_screen.dart` (`Limpar histórico`); Test `test/vod_browse_test.dart`, `test/lists_screen_test.dart`
**Produces:** no topo (sem busca): `Continuar assistindo` (cartão com barra de progresso; série mostra `T1 · E03` abaixo do nome; Enter toca direto do ponto) e `Favoritos` (abre a ficha). Remover via Delete/Backspace/contextMenu/clique longo com confirmação. Listas: botão `Limpar histórico` → `Apagar o histórico de filmes e séries?`.
- [ ] Testes: fileiras aparecem com dados e somem sem; Enter no Continuar chama o player com posição inicial; Delete + confirmar remove; Limpar histórico com confirmação zera.
- [ ] RED → GREEN → commit `feat(vod): fileiras continuar e favoritos`.

### Task 4: Ficha com Continuar e Favoritar
**Files:** Modify `lib/features/vod/details_screen.dart`; Test `test/details_screen_test.dart`
**Produces:** filme: `Continuar 05:12` (autofoco quando há progresso) + `Assistir do início`; série: `Continuar T1 · E03` apontando para `seriesTarget`; `Favoritar`/`Favorito` e tecla S; episódios com `✓` ou barra de progresso; `Playable` recebe `progressKey`, `seriesKey`, `startAt`, `next` (próximo episódio já com a versão preferida).
- [ ] Testes: Continuar aparece e toca com startAt; Assistir do início toca do zero; favoritar por botão e por S; episódio visto mostra ✓; Continuar da série aponta para o próximo episódio.
- [ ] RED → GREEN → commit `feat(vod): ficha com continuar e favoritos`.

### Task 5: Player salva progresso e passa ao próximo
**Files:** Modify `lib/features/player/playable.dart`, `lib/features/player/player_keys.dart`; Create `lib/features/player/next_episode_overlay.dart`; Tests `test/next_episode_test.dart`, `test/player_keys_test.dart`
**Produces:** `Playable { …, String? progressKey, String? seriesKey, Duration startAt, Playable? next }`; player abre em `startAt` (`Media(start:)`), grava progresso (10 s, pausa, saída); `PlayerAction.nextEpisode` ← N; `NextEpisodeOverlay({required String title, required VoidCallback onPlay, required VoidCallback onCancel, int seconds = 10})` com `Próximo episódio em N s`, `Cancelar`, `Assistir agora`, chama `onPlay` ao zerar; ao terminar (`completed`) com `next` → overlay; sem `next` → volta.
- [ ] Testes: overlay conta 10→0 e chama onPlay; Cancelar não chama; Enter em `Assistir agora` chama na hora; `actionForVod(keyN) == nextEpisode`.
- [ ] RED → GREEN → `analyze` → `flutter build windows --release` → commit `feat(vod): progresso e próximo episódio no player`.
