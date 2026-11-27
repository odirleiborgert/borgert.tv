# Ajustes de reprodução Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Seção Reprodução em Ajustes (latência, imagem, legendas, volume) aplicada nos players, e velocidade no player de filmes/séries.

**Architecture:** `lib/core/playback_prefs.dart` (modelo, JSON, `mpvOptions`, `subtitleStyle`); `Storage.loadPlayback/savePlayback`; `playbackPrefsProvider`; seção em `lists_screen.dart`; players aplicam no `initState` antes de abrir.

**Tech Stack:** Flutter 3.50, Riverpod 3.5, media_kit 1.2.

**Spec:** `docs/superpowers/specs/2026-11-27-bbox-reproducao-design.md`

## Global Constraints
- Textos e valores exatamente como na spec.
- Falha ao aplicar opção do mpv é ignorada.
- `./run.sh test`, `./run.sh analyze`, `dart format lib test`.

## Review Focus
1. Arquivo `playback.json` corrompido ou com valor desconhecido → padrões.
2. Prévia do Ao vivo também respeita imagem/volume (não latência agressiva? usa a mesma do ao vivo).
3. Mudar ajuste com player aberto → vale na próxima abertura, sem erro.
4. Velocidade volta a 1× no próximo episódio.
5. Seção navegável por controle (←/↑/↓ seguem as regras da aba).

---

### Task 1: Modelo, armazenamento e provider
**Files:** Create `lib/core/playback_prefs.dart`, `lib/app/playback_providers.dart`; Modify `lib/core/storage.dart`, `test/fakes.dart`; Test `test/playback_prefs_test.dart`.
**Produces:** `enum LiveLatency {off, balanced, aggressive}`, `enum SubSize {small, medium, large, xlarge}`, `enum SubColor {white, yellow}`, `enum SubBackground {none, outline, box}`; `class PlaybackPrefs {latency, fill, subSize, subColor, subBackground, normalizeAudio; copyWith; toJson; fromJson; static defaults}`; `Map<String,String> mpvOptions(PlaybackPrefs p, {required bool live})`; `TextStyle subtitleStyle(PlaybackPrefs p)`; `BoxFit videoFit(PlaybackPrefs p)`; `Future<void> applyMpvOptions(Player player, Map<String,String> o)`; `playbackPrefsProvider` AsyncNotifier com `Future<void> update(PlaybackPrefs Function(PlaybackPrefs) f)`.
- [ ] Testes: JSON ida e volta; JSON vazio/valor desconhecido → padrões; `mpvOptions` para cada combinação (live/não live); `subtitleStyle` tamanho/cor/fundo; storage ida e volta e arquivo corrompido; provider update grava.
- [ ] RED → GREEN → commit `feat(reproducao): ajustes de reprodução no modelo`.

### Task 2: Telas e players
**Files:** Modify `lib/features/lists/lists_screen.dart` (seção `Reprodução`), `lib/features/player/player_screen.dart`, `lib/features/player/playable.dart`, `lib/features/live/live_preview.dart`, `lib/features/player/vod_controls.dart` (botão Velocidade); Test `test/lists_screen_test.dart`, `test/vod_controls_test.dart`.
- [ ] Testes: `Reprodução mostra os ajustes e escolher grava`; `exemplo de legenda acompanha o tamanho`; `Velocidade escolhe e chama onSpeed`; `menu tem Reprodução depois do Guia`.
- [ ] RED → GREEN; analyze → commit `feat(reproducao): seção Reprodução e velocidade no player`; build Windows.
