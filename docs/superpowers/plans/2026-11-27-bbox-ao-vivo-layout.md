# Ao vivo: lista com prévia Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Ao vivo em três colunas — categorias com contagem, canais com programa de agora, prévia do canal em foco com vídeo.

**Architecture:** `lib/features/live/live_preview.dart` traz `LivePreview` (vídeo após 1 s + informações do guia) e `livePreviewVideoProvider` (vídeo mpv; testes trocam). `LiveScreen` passa a guardar o canal focado e montar as três colunas; lupa e Guia vão para a barra de `MainShell`.

**Tech Stack:** Flutter 3.50, Riverpod 3.5, media_kit.

**Spec:** `docs/superpowers/specs/2026-11-27-bbox-ao-vivo-layout-design.md`

## Global Constraints
- Prévia começa após 1 s de foco parado; para quando a rota não é a do topo.
- Textos: `AO VIVO`, `faltam 1h45`/`faltam 25 min`, `A seguir`, `Sem programação`, `Buscar canais`, `Guia`.
- Sem prévia em celular em pé ou largura < 900.
- `./run.sh test`, `./run.sh analyze`, `dart format lib test`.

## Review Focus
1. Descer a lista rápido segurando ↓ → nenhum vídeo começa até parar 1 s.
2. Abrir o player pela lista → a prévia some antes (não tocam dois streams).
3. Canal sem programação no guia, ou guia com programa já terminado → prévia não quebra.
4. Trocar de categoria → prévia acompanha o canal focado (não fica um canal que não está na lista sem motivo).
5. Lista vazia na categoria → coluna de prévia vazia/sem erro.

---

### Task 1: Prévia

**Files:** Create `lib/features/live/live_preview.dart`; Modify `lib/core/epg/epg_guide.dart` (`List<Programme> upcomingFor(String url, DateTime now, int n)`); Test `test/live_preview_test.dart`, `test/epg_guide_test.dart`.

**Produces:**
- `final livePreviewVideoProvider = Provider<Widget Function(Channel channel, VoidCallback onError)>` — padrão: vídeo mpv do canal (com headers), chama `onError` se falhar/15 s sem imagem.
- `class LivePreview extends ConsumerStatefulWidget { const LivePreview({required Channel? channel}); }`
- `String remainingLabel(Duration d)` → `faltam 1h45` / `faltam 25 min` / `faltam 1 min` (mínimo 1).

- [ ] Testes: `upcomingFor devolve os próximos n depois do atual`; `remainingLabel`; `vídeo só depois de 1 s parado` (troca de canal antes de 1 s reinicia a espera); `mostra programa, horário, faltam, sinopse e A seguir`; `sem guia: logo, nome e Sem programação`; `rota coberta para o vídeo` (push de outra rota → vídeo sai); `erro no vídeo mostra a logo`.
- [ ] RED → GREEN → commit `feat(ao-vivo): prévia do canal com vídeo e programação`.

### Task 2: Três colunas e barra do topo

**Files:** Modify `lib/features/live/live_screen.dart`, `lib/app/main_shell.dart`; Test `test/live_screen_test.dart`, `test/main_shell_test.dart`.

- [ ] Testes: `categorias com contagem e Todos no fim`; `canal focado aparece na prévia e acompanha o foco`; `sem prévia em largura estreita`; `abrir o canal tira a prévia` (Review Focus 2); `barra do topo no Ao vivo tem Buscar canais e Guia`; ajustar `lupa abre a busca` / `botão Guia…` / `diálogo do guia…` para a barra (via MainShell) e `linha do canal mostra o programa atual` para a nova linha.
- [ ] RED → GREEN; analyze limpo → commit `feat(ao-vivo): categorias, canais e prévia em três colunas`; `./run.sh build windows --release`.
