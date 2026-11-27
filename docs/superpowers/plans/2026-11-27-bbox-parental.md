# Controle parental e Kids Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Bloqueio de conteúdo adulto com senha e perfil infantil.

**Architecture:** `lib/core/parental.dart` decide o que cada regra permite; `lib/app/parental_providers.dart` calcula a regra do momento (perfil infantil / bloqueio / liberado) e expõe canais filtrados; `vodCatalogProvider` passa a devolver o catálogo filtrado (o bruto vira `rawVodCatalogProvider`). Telas trocam `playlistProvider…channels` por `channelsProvider`.

**Tech Stack:** Flutter 3.50, Riverpod 3.5.

**Spec:** `docs/superpowers/specs/2026-11-27-bbox-parental-design.md`

## Global Constraints
- Palavras de adulto e infantis exatamente como na spec, comparadas com `normalizeKey` (sem acento/caixa) — `+18`/`18+` comparados no texto em minúsculas.
- Senha: 4 dígitos, `obscureText`, `parental.json` na pasta principal.
- Textos: `Controle parental`, `Ligar`, `Desligar`, `Trocar senha`, `Mostrar conteúdo adulto`, `Esconder conteúdo adulto`, `Perfil infantil`, `Senha incorreta`, `As senhas não conferem`, `Digite a senha`.
- `./run.sh test`, `./run.sh analyze`, `dart format lib test`.

## Review Focus
1. Canal adulto como favorito ou recente → some das categorias ★ Favoritos/Recentes com bloqueio ativo.
2. Número direto de um canal adulto → "Canal N não existe" (também no player).
3. Filme adulto no Continuar assistindo ou no destaque → não aparece.
4. Trocar de perfil com adulto liberado → volta a bloquear.
5. Grupo com palavra no meio ("Filmes Hot", "XXX 24h", "Adultos +18") e falsos positivos óbvios ("Hotel Transilvânia" como nome de filme não importa — a regra olha o grupo; grupo "Hotelaria" não deve bater em `hot`: palavras inteiras).

---

### Task 1: Regras e dados

**Files:** Create `lib/core/parental.dart`; Modify `lib/core/profiles.dart` (`Profile.kids`, `add(name, avatar, {kids})`, `update(..., kids)`), `lib/core/storage.dart` (`loadParental`/`saveParental`), `test/fakes.dart`; Test `test/parental_test.dart`, `test/profiles_test.dart`, `test/storage_test.dart`.

**Produces:**
- `bool isAdultGroup(String group)`, `bool isKidsGroup(String group)`, `bool isKidsChannel(Channel c)` — palavras inteiras.
- `enum ContentRule { all, noAdult, kidsOnly }`
- `List<Channel> filterChannels(List<Channel> all, ContentRule r)`; `VodCatalog filterCatalog(VodCatalog c, ContentRule r)` (mesma instância quando `all`).
- `class ParentalSettings { final String? pinHash; bool get enabled; static ParentalSettings off; ParentalSettings withPin(String pin); bool check(String pin); toJson/fromJson }`, `String hashPin(String pin)`, `bool isValidPin(String s)` (exatamente 4 dígitos).
- `Storage.loadParental()` / `saveParental(ParentalSettings)` em `${dir}/parental.json`; `Storage.clearParental()` não é necessário (desligar = salvar `off`).

- [ ] Testes: `adulto reconhece palavras inteiras` ("Adultos", "XXX 24h", "Filmes Hot", "+18 Filmes", "Canais 18+" → true; "Hotelaria", "Filmes", "Sexta" → false); `infantil reconhece` ("Infantil", "Desenhos", "Kids", "Animação" → true; "Ação" → false); `canal infantil pelo nome` ("Gloob", "Cartoon Network" em grupo "Variedades" → true); `filterChannels` nas três regras (kidsOnly tira adulto mesmo que nome bata); `filterCatalog` filtra filmes e séries e grupos; `senha` (isValidPin "1234" true, "123", "12a4", "12345" false; withPin/check; hash ≠ pin; JSON ida e volta; JSON vazio = off); `perfil kids` (JSON antigo sem campo = false; add/update com kids); storage `parental ida e volta; sem arquivo = off`.
- [ ] RED → implementar → GREEN (`./run.sh test`) → commit `feat(parental): regras, senha e perfil infantil no modelo`.

### Task 2: Providers

**Files:** Create `lib/app/parental_providers.dart`; Modify `lib/app/vod_providers.dart`, `lib/app/channel_providers.dart`, `lib/app/profile_providers.dart` (`add`/`edit` com `kids`); Test `test/parental_providers_test.dart`.

**Produces:**
- `parentalProvider` AsyncNotifier<ParentalSettings>: `Future<void> enable(String pin)`, `Future<bool> disable(String pin)`, `Future<bool> changePin(String old, String next)`, `bool check(String pin)`.
- `adultUnlockedProvider` Notifier<bool>: `bool unlock(String pin)` (precisa do parental carregado), `void lock()`; volta a `false` quando `effectiveProfileIdProvider` muda.
- `activeProfileIsKidsProvider` Provider<bool>.
- `contentRuleProvider` Provider<ContentRule>: kids → `kidsOnly`; senão bloqueio ligado e não liberado → `noAdult`; senão `all`. Enquanto o parental carrega: `noAdult` se não souber (seguro).
- `channelsProvider` FutureProvider<List<Channel>> filtrado; `favoriteChannelsProvider`/`recentChannelListProvider` usam ele.
- `rawVodCatalogProvider` (o atual) e `vodCatalogProvider` = `filterCatalog(raw, regra)`.
- [ ] Testes: `bloqueio esconde canais adultos de canais, favoritos e recentes`; `unlock com senha certa libera; errada não`; `trocar de perfil volta a bloquear`; `perfil kids só vê infantil mesmo liberado`; `catálogo filtrado esconde filme adulto do Continuar e favoritos`; `disable/changePin exigem a senha`; `sem bloqueio tudo aparece`.
- [ ] RED → GREEN → commit `feat(parental): regra do momento, canais e catálogo filtrados`.

### Task 3: Telas

**Files:** Create `lib/features/parental/pin_dialog.dart` (`Future<String?> askPin(BuildContext, {required String title})`, `Future<String?> createPin(BuildContext)`), `lib/features/parental/parental_card.dart`; Modify `lists_screen.dart` (cartão), `live_screen.dart`, `channel_search_screen.dart`, `player_screen.dart` (usar `channelsProvider`), `profiles_manage_screen.dart` (checkbox `Perfil infantil`), `profile_picker_screen.dart` (Gerenciar pede senha), `main_shell.dart` (sem Listas para kids; Trocar perfil pede senha); Test `test/parental_ui_test.dart`.

- [ ] Testes: `ligar cria senha e mostra categorias ocultas`; `senhas diferentes avisam`; `mostrar conteúdo adulto pede senha`; `Ao vivo esconde categoria adulta e número direto avisa`; `perfil infantil: sem aba Listas e Trocar perfil pede senha`; `diálogo de perfil marca Perfil infantil`; `Gerenciar perfis pede senha quando há senha`.
- [ ] RED → GREEN; `./run.sh analyze` limpo → commit `feat(parental): controle parental e perfil infantil nas telas`; `./run.sh build windows --release`.
