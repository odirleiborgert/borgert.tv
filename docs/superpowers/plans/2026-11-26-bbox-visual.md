# Bbox — Visual e identidade — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Visual estilo Netflix com identidade verde-água: tokens e escala de TV, foco animado, barra de abas, tela de busca, destaque grande aleatório, cartões 16:9 no Continuar, ficha com fundo em tela cheia, ícone e banner.

**Architecture:** Tokens em `lib/app/brand.dart` (cores, raios, durações) e `theme.dart` (tema + transição de página). Escala em `lib/app/ui_scale.dart` (`UiScale` + detecção de TV por canal nativo). Peças em `lib/widgets/` (foco, brilho, backdrop). Destaque: `lib/app/hero_provider.dart` + `lib/features/vod/hero_banner.dart`. Busca: `lib/features/vod/search_screen.dart`. Ícone: script Flutter que renderiza o PNG + `flutter_launcher_icons`.

**Tech Stack:** Flutter 3.50 · Riverpod 3 · `flutter_launcher_icons` (dev) · Kotlin `MethodChannel` (Android).

**Spec:** `docs/superpowers/specs/2026-11-26-bbox-visual-design.md`

## Global Constraints
- Paleta: fundo `#0A0D12`, superfície `#141922`, superfície elevada `#1C232E`, texto `#FFFFFF`, secundário `#A9B4C2`, desativado `#5C6675`, acento `#00D9A3`, acento escuro `#0077B6`, texto sobre acento `#04121C`.
- Ícone: "b" minúsculo pesado sobre quadrado arredondado em degradê `#00D9A3` → `#0077B6`; PNG 1024; banner Android TV 320×180.
- Sem vermelho, sem "N", sem pacotes de UI/animação de terceiros.
- Animações 150–250 ms; nada contínuo pesado; sem blur em listas.
- Escala TV: Android TV/leanback (canal nativo `bbox/device`, método `isTv`) e largura ≥ 1200, **ou** largura ≥ 1600.
- Destaque: aleatório por abertura do app entre títulos da aba com backdrop; prioriza cache do TMDB; no máx. 10 consultas; sem backdrop → capa com nome grande. `▶ Assistir` = botão principal da ficha (Continuar/versão/T1·E1); `ⓘ Mais informações` abre a ficha; foco inicial em `▶ Assistir`.
- Busca: lupa na barra de abas (Filmes/Séries) → `SearchScreen` (campo com foco + grade; Esc volta).
- Destaque rola com as fileiras; barra de abas por cima, transparente sobre o destaque e escura após rolar.
- Continuar: cartões 16:9 com backdrop do TMDB (sem consultas extras), sem backdrop → cartão com nome.
- Fluxos e regras existentes não mudam; testes ajustados só onde o layout mudou.

## Review Focus
- Lista sem nenhum título com backdrop (TMDB sem chave/fora) → destaque com capa de nome, sem travar nem fazer mais de 10 consultas (Task 5).
- Controle remoto: ↑ do destaque chega às abas, ↓ chega à primeira fileira, a lupa é alcançável (Tasks 4–5).
- Celular em retrato (largura ~400): destaque e textos cabem sem estouro (Tasks 5–7).
- TV 1280 de largura com leanback → escala TV; Windows 1280 → escala normal (Task 1).
- Foco animado não estoura as fileiras (altura das fileiras comporta a capa crescida) (Tasks 2, 6).

---

### Task 1: Tokens, tema e escala
**Files:** Modify `lib/app/brand.dart`, `lib/app/theme.dart`, `lib/main.dart`; Create `lib/app/ui_scale.dart`, `android/app/src/main/kotlin/**/MainActivity.kt` (canal); Test `test/ui_scale_test.dart`, `test/theme_test.dart`
**Produces:** `Brand` com as cores da paleta (`accent`, `accentDark`, `onAccent`, `background`, `surface`, `surfaceHigh`, `textSecondary`, `textDisabled`), `Brand.radius = 8`, `Brand.fast = 150ms`, `Brand.normal = 220ms`; `BrandLogo` em verde-água peso 900. `buildTheme()` com a paleta, botões (Filled = acento/onAccent, Outlined/Text brancos), diálogos em `surfaceHigh`, `pageTransitionsTheme` com fade+subida (`FadeUpwardsPageTransitionsBuilder` próprio, 220 ms). `class UiScale { final double factor; bool get isTv; static UiScale of(BuildContext) }` via `InheritedWidget` `UiScaleScope`; `UiScale resolve({required double width, required bool tvDevice})` → 1.0 / 1.35 (tv); `Future<bool> detectTvDevice()` (canal `bbox/device`, `isTv`; erro/sem canal → false). `BboxApp` envolve com `UiScaleScope` (lê largura do `MediaQuery`).
- [ ] Testes: `resolve(1280, tv:true).isTv`; `resolve(1280, tv:false)` normal; `resolve(1920, tv:false).isTv`; tema usa `#00D9A3` como primary e fundo `#0A0D12`; `UiScale.of` sem scope → 1.0.
- [ ] RED → GREEN → suíte verde → commit `feat(visual): tokens, tema e escala de TV`.

### Task 2: Foco, brilho e backdrop
**Files:** Modify `lib/widgets/focusable_tile.dart`; Create `lib/widgets/shimmer.dart`, `lib/widgets/backdrop_image.dart`; Test `test/focusable_tile_test.dart`
**Produces:** `FocusableTile({…, double focusScale = 1.03, BorderRadius? radius, bool showBackground = true})` — foco: escala animada (`Brand.fast`), borda acento 2 px (3 px na TV), sombra; `selected` com fundo branco 6 %. `Shimmer({required double width, required double height, BorderRadius? radius})` (brilho em loop leve, só enquanto visível). `BackdropImage({required String? url, required Widget fallback, Alignment fadeFrom})` — imagem com fade-in e degradês (esquerda + base) para o fundo.
- [ ] Testes: foco aplica `focusScale` (AnimatedScale.scale) e sem foco 1.0; Enter/toque chamam `onSelect` (mantido); `BackdropImage` sem url mostra `fallback`.
- [ ] RED → GREEN → commit `feat(visual): foco animado, brilho e fundo`.

### Task 3: Ícone e banner
**Files:** Create `tool/render_icon_test.dart` (renderiza o ícone e o banner em PNG via `flutter test tool/…`), `assets/icon/icon.png`, `assets/icon/icon_foreground.png`, `assets/icon/banner.png`; Modify `pubspec.yaml` (`flutter_launcher_icons` dev + config), `android/app/src/main/AndroidManifest.xml` (`android:banner`, `LEANBACK_LAUNCHER`, `uses-feature leanback/touchscreen required=false`), `windows/runner/resources/app_icon.ico` (gerado)
**Produces:** ícone 1024 (degradê + "b"), foreground adaptativo (só o "b" com margem), fundo adaptativo `#00D9A3`; banner 320×180 (degradê + "bbox"); `dart run flutter_launcher_icons` gera Windows/Android.
- [ ] Verificação: PNGs existem com os tamanhos certos (o script confere); `flutter build windows --release` passa; manifesto com leanback.
- [ ] Commit `feat(visual): ícone e banner do Bbox`.

### Task 4: Barra de abas e tela de busca
**Files:** Modify `lib/app/main_shell.dart`; Create `lib/features/vod/search_screen.dart`, `lib/app/shell_providers.dart`; Modify `lib/features/vod/vod_browse_screen.dart` (tira o campo); Tests `test/main_shell_test.dart`, `test/search_screen_test.dart`, `test/vod_browse_test.dart`
**Produces:** `MainShell`: `Stack` com conteúdo de tela cheia e barra por cima; barra = `BrandLogo` + abas em texto (ativa branca com sublinhado acento, demais `textSecondary`) + lupa (`Icons.search`, só em Filmes/Séries, tooltip `Buscar`); abas Ao vivo/Listas: conteúdo com recuo do topo e barra com fundo; Filmes/Séries: barra transparente até `topBarSolidProvider` (`StateProvider<bool>` alimentado pela rolagem do browse, > 40 px) ficar true. `SearchScreen({required VodSection section})`: campo `Buscar filmes`/`Buscar séries` com foco, grade de capas, `Nada com esse nome. Tente uma parte do nome.`, Esc volta, ↓ do campo vai à grade.
- [ ] Testes: abas e lupa alcançáveis pelo controle (↑/→/Enter); lupa abre busca; busca filtra sem acento; ↓ do campo e Enter abre a ficha; Esc volta; Ao vivo não mostra lupa.
- [ ] RED → GREEN → commit `feat(visual): barra de abas e busca`.

### Task 5: Destaque grande
**Files:** Create `lib/app/hero_provider.dart`, `lib/features/vod/hero_banner.dart`; Modify `lib/core/vod/tmdb.dart` (`TmdbInfo? cached(String key)` síncrono após carga; `Future<void> ready()`), `lib/features/vod/vod_browse_screen.dart`, `lib/features/vod/details_screen.dart` (extrai a ação principal para reutilizar); Tests `test/hero_provider_test.dart`, `test/vod_browse_test.dart`
**Produces:** `randomProvider = Provider<Random>`; `heroProvider = FutureProvider.family<HeroPick?, VodSection>` — `HeroPick { VodMovie? movie; VodSeries? series; TmdbInfo? info; }`; sorteio estável (não autoDispose), prioriza `cached` com backdrop, depois até 10 consultas; nenhum → primeiro sorteado sem info. `HeroBanner(pick)`: backdrop `BackdropImage`, título (peso 900), linha de dados, sinopse (3 linhas), `▶ Assistir`/`▶ Continuar` (autofoco) e `ⓘ Mais informações`; altura ~62 % da tela (celular: 52 %, mín. 320). Ação principal compartilhada com a ficha: `playMain(context, ref, movie|series)`. Browse: lista vertical com destaque como 1º item, depois Continuar, Favoritos e grupos; rolagem alimenta `topBarSolidProvider`.
- [ ] Testes (provider): prioriza cache com backdrop sem nenhuma consulta; sem cache faz ≤ 10 consultas e para no primeiro com backdrop; nenhum backdrop → pick sem info; mesmo resultado em leituras seguidas. (Tela): destaque mostra o título e `ⓘ Mais informações` abre a ficha; `▶ Assistir` toca (com progresso → `▶ Continuar` com startAt); foco inicial em Assistir; ↓ chega à primeira capa.
- [ ] RED → GREEN → commit `feat(visual): destaque grande`.

### Task 6: Capas e cartões do Continuar
**Files:** Modify `lib/features/vod/poster_card.dart`, `lib/features/vod/vod_browse_screen.dart`; Test `test/vod_browse_test.dart`
**Produces:** `PosterCard` com foco 1.08, raio `Brand.radius`, brilho enquanto a imagem carrega, capa-com-nome na paleta (degradê `surfaceHigh`→`accentDark` sutil); `WideCard` 16:9 (backdrop do TMDB via `movieInfoProvider/seriesInfoProvider` já usados, sem consultas extras; sem backdrop → nome), barra de progresso acento, legenda `T1 · E03`; fileiras com altura para a capa crescida; títulos de fileira peso 700.
- [ ] Testes: Continuar usa `WideCard`; demais fileiras `PosterCard`; testes atuais do Continuar (Enter toca, Delete remove) continuam.
- [ ] RED → GREEN → commit `feat(visual): capas e cartões do continuar`.

### Task 7: Ficha com fundo em tela cheia
**Files:** Modify `lib/features/vod/details_screen.dart`; Test `test/details_screen_test.dart`
**Produces:** `BackdropImage` em tela cheia, sem pôster lateral (celular: pôster pequeno acima do título se não houver backdrop), título 900, dados em `textSecondary`, botões no estilo novo (primário acento), temporadas como pílulas, episódios com número grande + título + barra/✓.
- [ ] Testes atuais da ficha passam (textos mantidos); sem backdrop mostra capa com nome.
- [ ] RED (se algum teste novo) → GREEN → commit `feat(visual): ficha em tela cheia`.

### Task 8: Demais telas
**Files:** Modify `lib/features/live/live_screen.dart`, `lib/features/lists/lists_screen.dart`, `lib/features/onboarding/welcome_screen.dart`, `lib/features/onboarding/add_playlist_screen.dart`, `lib/features/player/*.dart`, `lib/features/epg/*.dart` (cores fixas → tokens)
**Produces:** nenhuma cor fixa fora de `brand.dart` (exceto preto do vídeo e branco de texto); boas-vindas com logo grande e ícone; cartões de Listas em `surface` com raio.
- [ ] Verificação: `grep` de `Color(0x` fora de `brand.dart`/`tool/` vazio; suíte verde; `analyze`; `flutter build windows --release`.
- [ ] Commit `feat(visual): demais telas na nova identidade`.
