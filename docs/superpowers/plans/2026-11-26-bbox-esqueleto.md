# Bbox — Esqueleto (primeira fatia) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** App Flutter "Bbox" que adiciona uma lista M3U, mostra canais ao vivo por categoria e toca no player, navegável por teclado/controle, compilando para Windows e Android/Android TV.

**Architecture:** Núcleo puro e testado (`core/m3u_parser.dart`, `core/storage.dart`) + estado em Riverpod (`app/providers.dart`) + três telas (onboarding, live, player) com navegação `Navigator` simples. Foco por controle remoto concentrado num widget `FocusableTile`.

**Tech Stack:** Flutter 3.50 (stable) · Dart 3.14 · `flutter_riverpod` · `media_kit` + `media_kit_video` + `media_kit_libs_video` · `http` · `path_provider` · `file_picker`.

**Spec:** `docs/superpowers/specs/2026-11-26-bbox-esqueleto-design.md`

**Comandos:** rodar no Windows a partir de `C:\dev\bbox` (`flutter` está em `C:\dev\flutter\bin`). Do WSL: `cmd.exe /c "cd /d C:\dev\bbox && flutter <args>"`.

## Global Constraints
- Nome exibido: `Bbox`; package Dart: `bbox`; applicationId/org: `com.bbox.app` (org `com.bbox`).
- Tema escuro, cor de destaque `#2F6BFF`, logo em texto `bbox`; marca só em `lib/app/brand.dart` e `lib/app/theme.dart`.
- Nenhuma lista, URL, marca ou asset de terceiros embutido.
- Todo elemento interativo alcançável por setas + Enter, com foco visível.
- Plataformas: `windows`, `android` apenas.

## Review Focus
- M3U com BOM, `\r\n` e linhas em branco → parseia igual a um arquivo limpo (teste na Task 2).
- `#EXTINF` sem `group-title` ou com vírgula dentro de atributo/nome → canal vai para "Outros"; nome é o texto após a **última vírgula fora de aspas** (Task 2).
- Link que responde HTML/404 ou lista sem `#EXTINF` → mensagem clara, nada é salvo (Task 4).
- Lista grande (10 000 canais) → parse < 1 s e lista com rolagem virtualizada (Task 2 teste de desempenho; Task 5 usa `ListView.builder`).
- Logo que falha ao carregar ou canal que não abre → placeholder com inicial / mensagem no player, app não trava (Tasks 5 e 6).

---

### Task 1: Projeto, dependências, marca e tema

**Files:**
- Create (via `flutter create`): projeto em `C:\dev\bbox`
- Create: `lib/app/brand.dart`, `lib/app/theme.dart`, `lib/main.dart` (substitui o gerado)
- Test: `test/smoke_test.dart`

**Interfaces:**
- Produces: `class Brand { static const name = 'Bbox'; static const logoText = 'bbox'; static const accent = Color(0xFF2F6BFF); }`; `ThemeData buildTheme()`; `class BboxApp extends StatelessWidget` (em `lib/main.dart`, com `home:` provisório).

- [ ] **Step 1:** `flutter create --org com.bbox --project-name bbox --platforms windows,android .` em `C:\dev\bbox` (pasta já contém `docs/`).
- [ ] **Step 2:** `flutter pub add flutter_riverpod media_kit media_kit_video media_kit_libs_video http path_provider file_picker`.
- [ ] **Step 3: teste** `smoke_test.dart`: `pumpWidget(ProviderScope(child: BboxApp()))` → `find.text('bbox')` encontra 1 widget; `Theme.of(ctx).colorScheme.primary == Brand.accent`; `brightness == Brightness.dark`.
- [ ] **Step 4:** rodar `flutter test test/smoke_test.dart` → FAIL.
- [ ] **Step 5:** implementar `brand.dart`, `theme.dart` (`ColorScheme.fromSeed(seedColor: Brand.accent, brightness: dark)` com `primary` forçado para `Brand.accent`; `focusColor` = accent), `main.dart` (`MediaKit.ensureInitialized()` antes de `runApp`; `title: Brand.name`).
- [ ] **Step 6:** `flutter test` → PASS; `flutter analyze` → sem erros.
- [ ] **Step 7:** `git init`, `.gitignore` padrão do Flutter, commit `chore: cria projeto Bbox com marca e tema`.

### Task 2: Parser M3U

**Files:**
- Create: `lib/core/channel.dart`, `lib/core/m3u_parser.dart`
- Test: `test/m3u_parser_test.dart`

**Interfaces:**
- Produces:
  - `class Channel { final int number; final String name; final String url; final String group; final String? logo; final String? tvgId; final String? userAgent; final String? referrer; Map<String,dynamic> toJson(); factory Channel.fromJson(Map<String,dynamic>); }` (igualdade por valor)
  - `List<Channel> parseM3u(String content)` — lança `M3uFormatException` se não houver nenhum `#EXTINF` com URL.
  - `const kDefaultGroup = 'Outros';`

- [ ] **Step 1: testes** (`m3u_parser_test.dart`):
  - `parseia atributos`: entrada com `tvg-id="a" tvg-logo="http://l/x.png" group-title="Esportes",Canal 1\nhttp://s/1.m3u8` → `Channel(number:1, name:'Canal 1', url:'http://s/1.m3u8', group:'Esportes', logo:'http://l/x.png', tvgId:'a')`.
  - `BOM, CRLF e linhas em branco`: mesmo conteúdo com `\uFEFF`, `\r\n` e linhas vazias → resultado idêntico.
  - `sem group-title vai para Outros`.
  - `vírgula dentro de atributo`: `group-title="Filmes, Séries",Nome` → group `Filmes, Séries`, name `Nome`.
  - `EXTVLCOPT`: `#EXTVLCOPT:http-user-agent=UA` e `#EXTVLCOPT:http-referrer=R` antes da URL → `userAgent:'UA'`, `referrer:'R'`.
  - `numera em ordem a partir de 1`.
  - `ignora EXTINF sem URL`.
  - `lança M3uFormatException para HTML` (`<html>...`).
  - `desempenho`: 10 000 entradas geradas → `parseM3u` termina em < 1000 ms (Stopwatch).
- [ ] **Step 2:** `flutter test test/m3u_parser_test.dart` → FAIL.
- [ ] **Step 3:** implementar. Atributos com regex `([\w-]+)="([^"]*)"`; nome = texto após a última vírgula **fora de aspas** na linha `#EXTINF`; URL = próxima linha não vazia que não começa com `#`.
- [ ] **Step 4:** testes → PASS.
- [ ] **Step 5:** commit `feat: parser de listas M3U`.

### Task 3: Armazenamento local

**Files:**
- Create: `lib/core/storage.dart`
- Test: `test/storage_test.dart`

**Interfaces:**
- Consumes: `Channel` (Task 2).
- Produces:
  - `class SavedPlaylist { final String source; /* URL ou caminho */ final List<Channel> channels; final DateTime updatedAt; toJson/fromJson }`
  - `class Storage { Storage(Directory dir); Future<SavedPlaylist?> loadPlaylist(); Future<void> savePlaylist(SavedPlaylist p); Future<String?> loadLastChannelUrl(); Future<void> saveLastChannelUrl(String url); Future<void> clear(); }`
  - Arquivos: `playlist.json`, `last_channel.txt` dentro de `dir`.

- [ ] **Step 1: testes** com `Directory.systemTemp.createTempSync()`: ida e volta de `savePlaylist`/`loadPlaylist` preserva canais; `loadPlaylist` sem arquivo → `null`; JSON corrompido → `null` (não lança); último canal ida e volta; `clear()` remove ambos.
- [ ] **Step 2:** rodar → FAIL.
- [ ] **Step 3:** implementar; escrita atômica (grava `*.tmp` e `rename`).
- [ ] **Step 4:** rodar → PASS.
- [ ] **Step 5:** commit `feat: armazenamento local de lista e último canal`.

### Task 4: Estado (Riverpod) e tela de adicionar lista

**Files:**
- Create: `lib/app/providers.dart`, `lib/core/playlist_loader.dart`, `lib/features/onboarding/add_playlist_screen.dart`, `lib/widgets/focusable_tile.dart`
- Modify: `lib/main.dart` (home decide entre onboarding e live)
- Test: `test/playlist_loader_test.dart`, `test/add_playlist_screen_test.dart`

**Interfaces:**
- Consumes: `parseM3u`, `Storage`, `SavedPlaylist`.
- Produces:
  - `class PlaylistLoader { PlaylistLoader(http.Client client); Future<List<Channel>> fromUrl(String url); Future<List<Channel>> fromFile(String path); }` — lança `PlaylistLoadException(String message)` com mensagens: `'O link precisa começar com http:// ou https://'`, `'Não consegui baixar essa lista'` (status ≠ 200 / erro de rede), `'Isso não parece uma lista M3U'` (`M3uFormatException`).
  - `final storageProvider = FutureProvider<Storage>` (usa `getApplicationSupportDirectory()`; sobrescrevível em teste).
  - `final playlistProvider = AsyncNotifierProvider<PlaylistNotifier, SavedPlaylist?>` com `Future<void> addFromUrl(String)`, `Future<void> addFromFile(String)`, `Future<void> remove()`.
  - `class FocusableTile extends StatelessWidget { FocusableTile({required Widget child, required VoidCallback onSelect, bool autofocus = false, VoidCallback? onFocused}) }` — Enter/Select/Espaço/clique chamam `onSelect`; foco desenha borda 2px `Brand.accent` + escala 1.03.

- [ ] **Step 1: testes** `playlist_loader_test.dart` com `MockClient`: 200 + M3U válido → canais; 404 → mensagem de download; 200 + HTML → mensagem "não parece"; `ftp://x` → mensagem de link.
- [ ] **Step 2: teste** `add_playlist_screen_test.dart`: digitar link + Enter no botão "Adicionar lista" com loader falso que lança → mensagem de erro visível e `playlistProvider` continua `null`; com sucesso → navega para `LiveScreen` (placeholder até Task 5).
- [ ] **Step 3:** rodar → FAIL.
- [ ] **Step 4:** implementar. Tela: logo `bbox`, campo "Link da lista (M3U)", botões "Adicionar lista" e "Escolher arquivo" (`file_picker`, extensões `m3u`,`m3u8`), indicador "Lendo a lista…". Campo e botões com `autofocus` no campo e ordem de foco vertical.
- [ ] **Step 5:** rodar → PASS.
- [ ] **Step 6:** commit `feat: adicionar lista M3U por link ou arquivo`.

### Task 5: Tela Ao vivo

**Files:**
- Create: `lib/features/live/live_screen.dart`, `lib/features/live/channel_logo.dart`
- Test: `test/live_screen_test.dart`

**Interfaces:**
- Consumes: `playlistProvider`, `FocusableTile`, `Channel`.
- Produces: `class LiveScreen extends ConsumerWidget`; `List<String> groupsOf(List<Channel>)` (ordem de primeira aparição, "Todos" no início). Abrir canal: `Navigator.push(PlayerScreen(channels: visible, initialIndex: i))` (Task 6).

- [ ] **Step 1: testes**: com 3 canais em 2 grupos → coluna esquerda mostra `Todos`, `Esportes`, `Notícias`; seta ↓ move foco entre canais; seta → / ← alterna entre coluna de grupos e de canais; selecionar grupo filtra; `ChannelLogo` com URL que falha mostra a inicial do nome.
- [ ] **Step 2:** rodar → FAIL.
- [ ] **Step 3:** implementar: duas colunas (`FocusTraversalGroup` cada), canais em `ListView.builder` com número, logo (`Image.network` + `errorBuilder`), nome; topo com logo `bbox` e botão "Trocar lista" (chama `remove()` e volta ao onboarding). Último canal salvo recebe `autofocus`.
- [ ] **Step 4:** rodar → PASS.
- [ ] **Step 5:** commit `feat: tela ao vivo com categorias e canais`.

### Task 6: Player

**Files:**
- Create: `lib/features/player/player_screen.dart`, `lib/features/player/player_keys.dart`
- Test: `test/player_keys_test.dart`

**Interfaces:**
- Consumes: `Channel`, `Storage.saveLastChannelUrl`.
- Produces:
  - `enum PlayerAction { next, previous, toggleList, toggleFullscreen, back, togglePause, mute }`
  - `PlayerAction? actionFor(LogicalKeyboardKey key)` — ↑/PgUp→previous, ↓/PgDn→next, `L`→toggleList, `F`/F11→toggleFullscreen, Esc/GoBack→back, Espaço/MediaPlayPause→togglePause, `M`→mute.
  - `int wrapIndex(int i, int length)` (circular).
  - `class PlayerScreen extends StatefulWidget { PlayerScreen({required List<Channel> channels, required int initialIndex}) }`

- [ ] **Step 1: testes** `player_keys_test.dart`: cada tecla acima → ação esperada; tecla `A` → `null`; `wrapIndex(-1, 5) == 4`, `wrapIndex(5, 5) == 0`.
- [ ] **Step 2:** rodar → FAIL.
- [ ] **Step 3:** implementar `player_keys.dart`; depois `PlayerScreen` com `Player()` + `VideoController` do media_kit; `Media(url, httpHeaders: {'User-Agent':..., 'Referer':...})` quando presentes; overlay com número+nome do canal por 3 s ao trocar; lista lateral com `L`; tela cheia no Windows via `media_kit_video` `defaultEnterNativeFullscreen`/`defaultExitNativeFullscreen`; se `player.stream.error` emitir ou não houver primeiro frame em 15 s → texto "Este canal não abriu" e continua navegável; salva último canal ao abrir; `dispose` libera o player.
- [ ] **Step 4:** `flutter test` → PASS (todos).
- [ ] **Step 5: verificação manual Windows:** `flutter run -d windows`, adicionar uma lista M3U de teste do próprio usuário, abrir canal, trocar com ↑/↓, `L`, `F`, Esc.
- [ ] **Step 6:** commit `feat: player com troca de canal por teclado`.

### Task 7: Android / Android TV e builds

**Files:**
- Modify: `android/app/src/main/AndroidManifest.xml`, `android/app/build.gradle(.kts)` (minSdk 21)
- Create: `android/app/src/main/res/drawable/banner.png` (320×180, fundo `#0B0F1A`, texto "bbox" em `#2F6BFF`)

- [ ] **Step 1:** manifest: `<uses-feature android:name="android.software.leanback" android:required="false"/>`, `<uses-feature android:name="android.hardware.touchscreen" android:required="false"/>`, `android:banner="@drawable/banner"` na `<application>`, `<category android:name="android.intent.category.LEANBACK_LAUNCHER"/>` no intent-filter principal, permissão `INTERNET`, `android:usesCleartextTraffic="true"` (listas IPTV costumam ser http), `android:label="Bbox"`.
- [ ] **Step 2:** gerar banner (script Python/PIL fora do projeto ou desenhado à mão).
- [ ] **Step 3:** `flutter build apk --release` → gera `build/app/outputs/flutter-apk/app-release.apk`.
- [ ] **Step 4:** `flutter build windows --release` → gera `build/windows/x64/runner/Release/bbox.exe`.
- [ ] **Step 5:** `flutter test` e `flutter analyze` limpos.
- [ ] **Step 6:** commit `feat: suporte a Android TV e builds de release`.
