# Bbox — Filmes e séries, Etapa 2: acervo, ficha e player de VOD — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Abas Filmes e Séries com fileiras de capas, busca, ficha com dados do TMDB, temporadas/episódios, escolha de versão e player com barra de tempo.

**Architecture:** Núcleo puro em `lib/core/vod/` (limpeza de nomes, montagem do catálogo a partir da lista, cliente TMDB com cache e fila). Estado em `lib/app/vod_providers.dart`. Telas em `lib/features/vod/`. Player existente ganha modo VOD.

**Tech Stack:** Flutter 3.50 · Riverpod 3 · `http` · media_kit · TMDB API v3 (Bearer token via `--dart-define-from-file=secrets.json`, chave `TMDB_TOKEN`).

**Spec:** `docs/superpowers/specs/2026-11-26-bbox-filmes-series-design.md` (Etapa 2 + decisões)

## Global Constraints
- Episódio: `S01E01`, `S01 E01`, `S1E1`, `S01.E01`, `T01E01`, `1x01` (sem diferenciar maiúsculas); senão filme.
- Limpeza: remove `[...]`, `(...)` exceto ano, `Dublado/Legendado/Dual/Dub/Leg/Nacional`, `4K/UHD/FHD/HD/SD/1080p/720p/480p/H265/HEVC`, separadores `| - _ .` sobrando; ano `19xx/20xx`.
- Versões do mesmo título = um item com várias fontes; rótulo da fonte: `Dublado`, `Legendado`, `4K`… (combinados, ex.: `Dublado · 4K`); sem marcador → `Original`. Ordem: última escolhida → Dublado → Legendado → resto.
- TMDB: `language=pt-BR`; máx. 4 requisições simultâneas; cache `tmdb_cache.json` inclusive "não encontrado"; escolha: primeiro resultado com ano igual (±1), senão o mais popular. Sem `TMDB_TOKEN` → só dados da lista.
- Imagens: `https://image.tmdb.org/t/p/w342` (pôster), `w780` (fundo).
- Crédito: `Este produto usa a API do TMDB, mas não é endossado nem certificado pelo TMDB.` na tela Listas.
- Tudo por controle remoto; listas grandes fora da UI.

## Review Focus
- Lista com 20 000 itens → catálogo montado em < 2 s, fora da UI (Task 2).
- Título que o TMDB não acha → capa da lista ou capa com nome; não busca de novo (Task 3).
- TMDB fora do ar/429 → acervo continua com dados da lista, sem travar (Task 3).
- Série com episódios em grupos diferentes ou fora de ordem → temporadas e episódios ordenados (Task 2).
- Filme sem ano e nomes com acentos/caixa diferente → mesma chave (Task 1).

---

### Task 1: Limpeza de nomes
**Files:** Create `lib/core/vod/title_parser.dart`; Test `test/title_parser_test.dart`
**Produces:** `class ParsedTitle { final String name; /* limpo, para exibir */ final int? year; final int? season; final int? episode; final List<String> tags; /* Dublado, Legendado, 4K… */ bool get isEpisode; String get key; /* normalizado: minúsculas, sem acentos, só [a-z0-9 ] + '|ano' */ }`; `ParsedTitle parseTitle(String raw)`; `String versionLabel(List<String> tags)`.
- [ ] Testes: `'Sintel (2010) [Dublado] 4K'` → name `Sintel`, year 2010, tags `[Dublado, 4K]`, label `Dublado · 4K`; `'Breaking Bad S01 E03 Legendado'` → name `Breaking Bad`, season 1, episode 3; `'Dark 2x05'`, `'Lost T01E01'`, `'The Office S1E1'`, `'Friends.S02.E10.720p'`; `'Matrix'` → label `Original`; `'Ação Total'` e `'acao total'` mesma `key`.
- [ ] RED → GREEN → commit `feat(vod): limpeza de nomes`.

### Task 2: Catálogo
**Files:** Create `lib/core/vod/vod_catalog.dart`; Test `test/vod_catalog_test.dart`
**Produces:** `class VodSource { final String url; final String label; final String? logo; final String? userAgent; final String? referrer; }`; `class VodMovie { final String key; final String name; final int? year; final String group; final String? logo; final List<VodSource> sources; }`; `class VodEpisode { final int season; final int episode; final List<VodSource> sources; String get key; /* serieKey|S01E03 */ }`; `class VodSeries { final String key; final String name; final String group; final String? logo; final Map<int, List<VodEpisode>> seasons; /* ordenados */ }`; `class VodCatalog { final List<VodMovie> movies; final List<VodSeries> series; List<String> movieGroups; List<String> seriesGroups; List<T> search<T>(...) }` — `VodCatalog buildCatalog(List<Channel> items)`; `Future<VodCatalog> buildCatalogAsync(List<Channel>)` (compute acima de 3000 itens). Busca: `List<VodMovie> searchMovies(String q)`, `List<VodSeries> searchSeries(String q)` por `key` contendo o termo normalizado.
- [ ] Testes: versões viram um filme com 2 fontes; episódios de grupos diferentes vão para a mesma série; temporadas/episódios ordenados; mesmo episódio em 2 versões = 1 episódio com 2 fontes; grupos na ordem de aparição; busca sem acento; 20 000 itens < 2000 ms.
- [ ] RED → GREEN → commit `feat(vod): catálogo de filmes e séries`.

### Task 3: TMDB
**Files:** Create `lib/core/vod/tmdb.dart`; Modify `lib/core/storage.dart` (`loadTmdbCache`/`saveTmdbCache`); Tests `test/tmdb_test.dart`
**Produces:** `class TmdbInfo { final int id; final String title; final String? overview; final String? posterPath; final String? backdropPath; final double? rating; final int? year; final int? runtime; final List<String> genres; final List<String> cast; final List<String> crew; /* direção/criação */ toJson/fromJson; String? posterUrl; String? backdropUrl }`; `class TmdbEpisodeInfo { final String? name; final String? overview; }`; `class TmdbClient { TmdbClient(http.Client c, String token); Future<TmdbInfo?> movie(String name, int? year); Future<TmdbInfo?> tv(String name, int? year); Future<Map<int, TmdbEpisodeInfo>> season(int tvId, int season); }` — busca + detalhes com `append_to_response=credits`; `class TmdbRepository { TmdbRepository(TmdbClient? client, Storage storage); Future<TmdbInfo?> movie(VodMovie m); Future<TmdbInfo?> series(VodSeries s); Future<Map<int,TmdbEpisodeInfo>> season(VodSeries s, int n); }` — cache em memória + `tmdb_cache.json` (gravação adiada ~2 s), "não encontrado" guardado, fila com no máximo 4 em voo, erro de rede → null sem guardar.
- [ ] Testes (MockClient): escolhe resultado pelo ano; sem ano pega o mais popular; sem resultado → null e segunda chamada não faz requisição; 500 → null e segunda chamada tenta de novo; nunca mais de 4 requisições simultâneas (20 chamadas); cliente nulo (sem token) → null sem requisições; cache sobrevive a novo repositório com o mesmo Storage.
- [ ] RED → GREEN → commit `feat(vod): TMDB com cache e fila`.

### Task 4: Estado do acervo
**Files:** Create `lib/app/vod_providers.dart`; Test `test/vod_providers_test.dart`
**Produces:** `final tmdbTokenProvider = Provider<String>((_) => const String.fromEnvironment('TMDB_TOKEN'))`; `final vodCatalogProvider = FutureProvider<VodCatalog?>` (observa `vodPlaylistProvider`); `final tmdbRepositoryProvider = FutureProvider<TmdbRepository>`; `final movieInfoProvider = FutureProvider.family<TmdbInfo?, String /*movie key*/>`; `final seriesInfoProvider = FutureProvider.family<TmdbInfo?, String>`; `final seasonInfoProvider = FutureProvider.family<Map<int,TmdbEpisodeInfo>, (String, int)>`; `final preferredVersionProvider = NotifierProvider<…, Map<String,String>>` (título → rótulo, salvo em `vod_prefs.json`).
- [ ] Testes: catálogo nulo sem lista vod; catálogo reconstruído quando a lista muda; `movieInfoProvider` sem token → null; versão preferida salva e lida.
- [ ] RED → GREEN → commit `feat(vod): estado do acervo`.

### Task 5: Abas Filmes e Séries
**Files:** Create `lib/features/vod/vod_browse_screen.dart`, `lib/features/vod/poster_card.dart`; Modify `lib/app/main_shell.dart`, `lib/features/lists/lists_screen.dart` (crédito TMDB); remover `vod_placeholder.dart` (mantém o aviso "Adicione uma lista de filmes e séries"); Test `test/vod_browse_test.dart`
**Produces:** `VodBrowseScreen({required VodSection section})` — campo `Buscar filmes` / `Buscar séries` no topo; sem busca: uma fileira horizontal por grupo (até 30 capas + cartão `Ver todos` que abre grade do grupo); com busca: grade de resultados; `PosterCard` (FocusableTile; imagem do TMDB quando carregada, senão `logo` da lista, senão capa com nome; título e ano embaixo; pede o TMDB só quando construído).
- [ ] Testes: fileiras por grupo; busca filtra; capa sem TMDB mostra o nome; Enter na capa abre a ficha; sem lista → aviso.
- [ ] RED → GREEN → commit `feat(vod): abas Filmes e Séries`.

### Task 6: Ficha
**Files:** Create `lib/features/vod/details_screen.dart`; Test `test/details_screen_test.dart`
**Produces:** `MovieDetailsScreen({required VodMovie movie})`, `SeriesDetailsScreen({required VodSeries series})` — fundo, pôster, título, ano, gêneros, ★ nota, duração, sinopse, `Elenco:`, `Direção:`/`Criação:`; botão `Assistir` (uma versão → toca; várias → diálogo `Escolha a versão` com a preferida em foco, e salva a escolha); série: seletor de temporada (`Temporada N`) e lista de episódios `E03 · <título TMDB ou "Episódio 3">` com sinopse curta; Esc volta.
- [ ] Testes: dados do TMDB aparecem; sem TMDB mostra nome/ano da lista; versão única não abre diálogo; várias versões abrem diálogo e salvam a preferida; trocar temporada troca episódios.
- [ ] RED → GREEN → commit `feat(vod): ficha de filmes e séries`.

### Task 7: Player em modo VOD
**Files:** Modify `lib/features/player/player_screen.dart`, `lib/features/player/player_keys.dart`; Create `lib/features/player/vod_controls.dart`, `lib/features/player/playable.dart`; Tests `test/player_keys_test.dart`, `test/vod_controls_test.dart`
**Produces:** `class Playable { final String title; final String? subtitle; final VodSource source; }`; `VodPlayerScreen({required Playable item})` (usa o mesmo núcleo do player); `PlayerAction.seekBack/seekForward` ← ←/→ e `mediaRewind/mediaFastForward`; `VodControls({position, duration, onSeek, audioTracks, subtitleTracks, onAudio, onSubtitle})` com barra de tempo `05:12 / 1:32:10` e botões `Áudio`/`Legendas`. No modo VOD: ↑/↓ não trocam canal; ←/→ ±10 s; Esc volta à ficha.
- [ ] Testes: `actionForVod(arrowLeft) == seekBack`; formato de tempo (`5:12`, `1:32:10`); `VodControls` mostra posição/duração e chama `onSeek`.
- [ ] RED → GREEN → `analyze` → `flutter build windows --release` (com `secrets.json`) → commit `feat(vod): player de filmes e séries`.
