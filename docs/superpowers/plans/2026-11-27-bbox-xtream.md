# Listas Xtream Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Aceitar login Xtream (servidor/usuário/senha) para canais, filmes e séries, com episódios sob demanda.

**Architecture:** `lib/core/xtream.dart` fala com `player_api.php` e devolve `Channel`s (o modelo que listas já usam). Séries viram itens-marcador (`url: xtream-series:<id>`) que o catálogo transforma em `VodSeries` sem episódios; episódios baixados ficam num arquivo compartilhado e entram no catálogo como itens `<série> S01E02`. A UI ganha o seletor M3U/Xtream e a ficha da série busca episódios ao abrir.

**Tech Stack:** Flutter 3.50, Riverpod 3.5, `package:http` + `package:http/testing`.

**Spec:** `docs/superpowers/specs/2026-11-27-bbox-xtream-design.md`

## Global Constraints
- Nunca mostrar a senha (erros, Listas, logs).
- Mensagens: `Usuário ou senha incorretos`, `Não consegui falar com o servidor`, `Esse servidor não parece Xtream`, `Não consegui carregar os episódios`.
- Tempo limite 30 s; 60 s para `get_vod_streams` e `get_series`.
- JSON grande (> 512 KiB) decodificado com `compute`.
- Formato salvo antigo continua lendo; nenhum pacote novo.
- Testes rodam com `./run.sh test`; formatar com `dart format lib test`.

## Review Focus
1. Servidor respondendo JSON com campos como string em vez de número (`"num":"12"`, `"stream_id":"5"`, `"season":"1"`) → aceitar ambos.
2. `get_series_info` com `episodes` vindo como lista em vez de mapa, ou temporadas vazias → não quebrar; série sem episódios mostra o erro/vazio.
3. Categoria desconhecida (`category_id` sem nome) → grupo `Outros`.
4. Atualizar lista Xtream com rede fora → mantém a lista anterior e mostra a mensagem.
5. Senha com caracteres especiais (`@`, `/`, `#`) → URLs de stream e de API codificadas corretamente.

---

### Task 1: Cliente Xtream

**Files:**
- Create: `lib/core/xtream.dart`
- Test: `test/xtream_test.dart`

**Interfaces:**
- Produces:
  - `class XtreamLogin { server, username, password; toJson(); fromJson(); String get label /* 'Xtream: host · usuário' */; }`
  - `String normalizeXtreamServer(String input)` (lança `PlaylistLoadException('O servidor precisa ser um endereço, ex.: http://servidor:8080')` se vazio/inválido)
  - `const kXtreamSeriesScheme = 'xtream-series:'`
  - `class XtreamClient(http.Client)` com:
    - `Future<LoadedPlaylist> live(XtreamLogin l)` — canais + `epgUrl` do xmltv
    - `Future<LoadedPlaylist> vod(XtreamLogin l)` — filmes + marcadores de série (`Channel(name: nome, url: 'xtream-series:<id>', group, logo: cover)`)
    - `Future<List<Channel>> episodes(XtreamLogin l, String seriesId, String seriesName)` — `Channel(name: '$seriesName S01E02', url, group: '', logo)`
  - Todas validam login antes (`player_api.php` sem action → `user_info.auth == 1`), exceto `episodes`.

- [ ] **Step 1: Testes** (`MockClient` roteando por `action`):
  - `normaliza servidor`: `'meu.tv:8080/'`→`'http://meu.tv:8080'`; `'https://x.tv/player_api.php?username=a'`→`'https://x.tv'`; `'http://x.tv:80/get.php?u=1'`→`'http://x.tv:80'`; `''` lança.
  - `live mapeia canais`: categorias `[{category_id:"1",category_name:"Esportes"}]`, streams `[{num:"3",name:"ESPN",stream_id:"77",stream_icon:"http://l/e.png",epg_channel_id:"espn.br",category_id:"1"},{name:"Sem cat",stream_id:9,category_id:"99"}]` → `number 3`, `url 'http://s:8080/live/u/p/77.ts'`, `group 'Esportes'`, `tvgId 'espn.br'`, logo; segundo com `group 'Outros'` e número 2 (ordem); `epgUrl 'http://s:8080/xmltv.php?username=u&password=p'`.
  - `vod mapeia filmes e séries`: movie `{name:"Filme (2020)",stream_id:5,container_extension:"mkv",stream_icon:..,category_id:"2"}` → `url .../movie/u/p/5.mkv`; sem extensão → `.mp4`; série `{name:"Série X",series_id:"40",cover:"http://c",category_id:"3"}` → `url 'xtream-series:40'`, grupo da categoria de séries.
  - `episodes mapeia temporadas`: `episodes: {"1":[{id:"100",episode_num:"2",season:"1",container_extension:"mp4"}],"2":[...]}` e também a forma lista `[[...]]` → nomes `Série X S01E02`, `url .../series/u/p/100.mp4`.
  - `auth 0 → Usuário ou senha incorretos`; `HTTP 500 / exceção → Não consegui falar com o servidor`; `HTML → Esse servidor não parece Xtream`.
  - `senha com caracteres especiais`: senha `'a@b/c#'` → URL de stream com `a%40b%2Fc%23` e query da API com a senha codificada; mensagens de erro não contêm a senha.
- [ ] **Step 2:** `./run.sh test test/xtream_test.dart` → FAIL (arquivo não existe).
- [ ] **Step 3:** Implementar. Campos numéricos aceitam `int` ou `String`. Segmentos de caminho com `Uri.encodeComponent`.
- [ ] **Step 4:** `./run.sh test test/xtream_test.dart` → PASS.
- [ ] **Step 5:** Commit `feat(xtream): cliente da API Xtream`.

### Task 2: Guardar login, episódios e catálogo

**Files:**
- Modify: `lib/core/storage.dart` (`SavedPlaylist.xtream`, `loadXtreamEpisodes`/`saveXtreamEpisodes`, `removePlaylist(vod)` apaga episódios)
- Modify: `lib/core/vod/vod_catalog.dart` (`VodSeries.xtreamId`, marcadores)
- Modify: `test/fakes.dart` (`MemoryStorage.xtreamEpisodes`)
- Test: `test/storage_test.dart`, `test/vod_catalog_test.dart`

**Interfaces:**
- Produces:
  - `SavedPlaylist({..., XtreamLogin? xtream})`, `copyWith` mantém `xtream`, `isFile == false` quando `xtream != null`; JSON `'xtream': {...}` opcional.
  - `Future<Map<String, List<Channel>>> Storage.loadXtreamEpisodes()` / `Future<void> saveXtreamEpisodes(Map<String, List<Channel>>)` em `${dir}/xtream_episodes.json` (compartilhado).
  - `VodSeries.xtreamId` (`String?`); `buildCatalog(items)`: item com url `xtream-series:<id>` cria/une a série `normalizeKey(parseTitle(name).name)` com `xtreamId`, grupo e logo, sem episódios; episódios `'<nome> S01E02'` entram na mesma série.
- [ ] **Step 1: Testes**: `SavedPlaylist com xtream ida e volta` (JSON antigo sem campo → `xtream == null`); `episódios xtream ida e volta`; `remover vod apaga episódios`; catálogo: `marcador vira série sem episódios com xtreamId`; `marcador + episódios formam uma série com temporadas` (grupo/logo do marcador vencem); `marcador não vira filme`.
- [ ] **Step 2:** rodar → FAIL. **Step 3:** implementar. **Step 4:** `./run.sh test` → PASS.
- [ ] **Step 5:** Commit `feat(xtream): login salvo, episódios guardados e séries no catálogo`.

### Task 3: Providers

**Files:**
- Modify: `lib/app/providers.dart` (`xtreamClientProvider`, `PlaylistNotifier.addXtream`, `reload` Xtream, `remove`)
- Modify: `lib/app/vod_providers.dart` (`xtreamEpisodesProvider`, catálogo une episódios, `seriesWithEpisodes`)
- Test: `test/xtream_providers_test.dart`

**Interfaces:**
- Consumes: Task 1 e 2.
- Produces:
  - `final xtreamClientProvider = Provider<XtreamClient>(...)`
  - `Future<void> PlaylistNotifier.addXtream(XtreamLogin login, {String? epgUrl})` — normaliza o servidor; carrega `live` ou `vod` conforme `kind`, salva; depois, se a outra lista estiver vazia (`ref.read(playlistsProvider(outro).future) == null`), carrega e salva a outra também (erro na outra é ignorado). `epgUrl` digitado vence o xmltv.
  - `reload()` com `xtream` recarrega pela API (mantém `epgUrl` atual, como hoje).
  - `final xtreamEpisodesProvider = AsyncNotifierProvider<XtreamEpisodesNotifier, Map<String, List<Channel>>>` com `Future<void> refresh(VodSeries s)` (busca `episodes`, grava; falha relança `PlaylistLoadException('Não consegui carregar os episódios')`) e `clear()`; `PlaylistNotifier.remove()` do vod chama `clear()`.
  - `vodCatalogProvider` monta com `[...playlist.channels, ...episódios.values.expand]`.
  - `Future<VodSeries> seriesWithEpisodes(Ref|WidgetRef via ProviderContainer c, VodSeries s)` em `vod_providers.dart`: se `s.xtreamId == null` devolve `s`; senão `refresh` (engole erro se já houver episódios; relança se não houver) e devolve `c.read(vodCatalogProvider.future)…seriesByKey(s.key) ?? s`.
- [ ] **Step 1: Testes**: `addXtream em canais preenche canais e filmes vazios`; `addXtream não troca filmes já existentes`; `guia digitado vence xmltv`; `login errado não salva nada`; `reload xtream com rede fora mantém lista` (Review Focus 4); `refresh de série guarda episódios e catálogo mostra temporadas`; `refresh falhando sem episódios lança; com episódios guardados seriesWithEpisodes devolve os guardados`; `remover vod limpa episódios`.
- [ ] **Step 2:** FAIL. **Step 3:** implementar. **Step 4:** `./run.sh test` → PASS.
- [ ] **Step 5:** Commit `feat(xtream): adicionar, atualizar e episódios sob demanda`.

### Task 4: Telas

**Files:**
- Modify: `lib/features/onboarding/add_playlist_screen.dart` (seletor `Link M3U` / `Login Xtream`; campos `Servidor`, `Usuário`, `Senha`; botão `Entrar`)
- Modify: `lib/features/lists/lists_screen.dart` (rótulo `Xtream: host · usuário`, `Atualizar`)
- Modify: `lib/features/vod/details_screen.dart` (série lê do catálogo; ao abrir com `xtreamId` chama `refresh`; carregando `Carregando episódios…`; erro + `Tentar de novo`; sem temporadas não quebra)
- Modify: `lib/features/vod/play.dart` (`playSeries` usa `seriesWithEpisodes`; sem episódios → SnackBar `Não consegui carregar os episódios`)
- Modify: `lib/features/vod/hero_banner.dart` (sem temporadas não mostra contagem)
- Test: `test/add_playlist_screen_test.dart`, `test/lists_screen_test.dart`, `test/details_screen_test.dart`

- [ ] **Step 1: Testes**: `login Xtream adiciona canais` (troca para Login Xtream, preenche, Entrar → canais salvos; campo Senha `obscureText`); `erro de senha aparece`; `Listas mostra Xtream sem a senha`; `ficha de série Xtream busca episódios e lista temporadas`; `ficha mostra erro e Tentar de novo busca outra vez`.
- [ ] **Step 2:** FAIL. **Step 3:** implementar (seletor como dois `FocusableTile`/botões em linha, navegáveis por setas; campos com o mesmo `Shortcuts` ↑/↓ dos atuais). **Step 4:** `./run.sh test` e `./run.sh analyze` → PASS / sem problemas.
- [ ] **Step 5:** Commit `feat(xtream): login nas telas e episódios na ficha`; `./run.sh build windows --release`.
