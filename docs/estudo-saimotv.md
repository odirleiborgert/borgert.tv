# Estudo funcional — Saimo TV para Windows 3.4.0

Documento de referência para construir um app próprio. Descreve **o que** o Saimo faz e **como** está organizado. Não contém código deles.

**Método:** análise estática dos binários (`Saimo TV.exe`, `saimo-torrent.exe`): textos da interface, nomes de módulos, URLs, chaves de configuração e bibliotecas embutidas. O app **não foi executado**. Tudo o que está aqui foi observado nos binários, exceto o que está marcado como *(inferência)*.

---

## 1. Arquitetura

| Peça | Tecnologia | Papel |
|---|---|---|
| `Saimo TV.exe` | Rust · egui 0.36 / eframe · winit · glow (OpenGL) · ureq + rustls · serde_json · image | App inteiro: interface, listas, EPG, addons, conta, Connect |
| `libmpv-2.dll` | mpv (código aberto) | Reprodução de vídeo e áudio, decodificação por hardware, filtros |
| `saimo-torrent.exe` | Rust · **librqbit 9.1** · tokio · axum | Motor de torrent separado, que serve o vídeo por HTTP local para o mpv |
| `vulkan-1.dll`, `mesa/` | Vulkan loader · Mesa (OpenGL por software) | Alternativa para PCs com driver ruim (o "modo seguro") |

Módulos internos do app, pelos nomes dos arquivos `.rs` que aparecem no binário:

```
main, tela/{aovivo, video, grade, ficha, paginas, perfis, topo, janelas, apoie, icones}
listas, minhas_listas, minhas_listas_tela, xtream, epg, eventos, vod, acervo_lista,
categorias_vod, classificar, info_titulos, midia, mpv, legenda/estilo_legenda,
addons, debrid, motor_torrent, progresso, perfis, conta, sincronia,
connect/{mod, ws, hls, historico}, controle, qr, proxy, brilho, tema, acessibilidade,
fonte_preferida, fontes_desativadas, remocoes, estatisticas, telemetria, atualizacao
```

---

## 2. Navegação (abas do topo)

**Início · Ao vivo · On Demand · Rádios**, além de Buscar, Favoritos, Eventos e Ajustes.

IDs internos das telas: `inicio, perfis, perfis-gerenciar, ondemand, explorar, eventos, radios, favoritos, buscar, ajustes, boas-vindas, conta, conta-senha, minhas-listas, aovivo, aovivo-busca`.

### 2.1 Boas-vindas (primeira execução)
"Bem-vindo ao Saimo! Para começar, adicione uma lista M3U, endereços do Saimo ou configure seus Addons Stremio e Debrid."

### 2.2 Início
- Saudação por horário ("Bom dia / Boa tarde / Boa noite — O que vamos assistir?").
- Fileiras horizontais: **Continue assistindo**, Filmes e Séries em alta e populares (TMDB), Lançamentos, Animes, Doramas, Novelas, Infantil, Minisséries verticais ("um minuto por episódio"), **Ao vivo agora**, **TV Aberta**.
- Clique abre a ficha. Botão direito ou `S` favorita. As setas andam pelas fileiras.

### 2.3 Ao vivo
- Lista de canais por categoria, busca (`Ctrl+F`) e número direto (0–9).
- Player com overlay: canal anterior/próximo (PgUp/PgDn, ↑/↓), lista (`L`), **guia** (`G`), **multi tela com 2 canais lado a lado** (`D`, e `T` troca o foco do som).
- Selo "AO VIVO", "SINTONIZANDO…", "Sem programação publicada".
- Lembra o último canal (`ultimo-canal.txt`).

### 2.4 Guia de programação (EPG)
- Mostra a programação por canal ("Montando o guia…"). Agrupa em "Começa em breve / Hoje mais tarde / Amanhã / Próximos dias".
- Fontes: EPG da lista (`epg.json`, `tvg-id`) e, como alternativa, **raspagem de meuguia.tv e guiadetv.com** *(inferência: raspagem de HTML, pelas tags `<h2> <h3> li` junto dos nomes desses sites)*.

### 2.5 Eventos (esportes)
"Os jogos nos canais da lista, com o placar ao vivo. A agenda se atualiza a cada três minutos." Fontes: API pública da ESPN (`site.api.espn.com/apis/site/v2/sports/`) e `eventos-extra.json` do servidor deles. Cruza cada jogo com os canais da sua lista.

### 2.6 On Demand (acervo)
- Filmes, Séries, Animes, Doramas, Novelas, Infantil.
- Grade com filtros: gênero, ano, **classificação indicativa** (Livre/10/12/14/16), nota mínima. Ordenação: Mais novos, A–Z, Populares, Mais bem avaliados.
- Origem: lista VOD (M3U/Xtream) e/ou **addons Stremio + TMDB**.
- Mostra só o que dá para assistir ("Aparece aqui só o que dá para assistir neste app").

### 2.7 Ficha do título
Capa, sinopse, elenco, direção, criação, roteiro e produção (TMDB). Botões: **Assistir, Ver episódios, Fontes (Addons), Continuar, Favoritar**. Para séries: temporadas e episódios, marcação de **visto** e "Próximo episódio em N s".

### 2.8 Rádios
Lista de rádios ao vivo que **continua tocando enquanto você navega**. Agrupadas por palavra-chave do nome: Rock, Notícias e esporte, Gospel e católicas, Clássica e jazz. Seção "Ouvidas por último".

### 2.9 Busca
Resultados conforme você digita, unificando canais, lista VOD, TMDB e addons ("Buscar filmes, séries, canais…").

### 2.10 Perfis
"Quem está assistindo?" Até **10 perfis**, cada um com avatar (gato, cachorro, raposa, panda, astronauta…), favoritos, progresso e recentes próprios. Listas e ajustes são compartilhados.
**Perfil Kids:** só até 12 anos e nada adulto. Sair dele, ou abrir os Ajustes, pede um **código de 4 dígitos**.

### 2.11 Ajustes
| Seção | Conteúdo |
|---|---|
| Listas e conteúdo | Endereços (canais, filmes e séries), Minhas listas, Addons e Debrid |
| Reprodução | Preencher a tela, Super Resolução (upscaling), Áudio Inteligente, Zero Delay, velocidade |
| Legendas | Idioma, tamanho, cor, posição e fundo |
| Aparência e acessibilidade | Tamanho da tela, negrito, **foco reforçado** (contorno amarelo para controle remoto), cor do tema (Violeta, Laranja, Rosa…), brilho. Tem pré-visualização e só aplica ao confirmar |
| Perfis e estatísticas | Trocar e gerenciar perfis, "Seu tempo no Saimo", séries favoritas com episódio novo |
| Saimo Connect | Celulares autorizados, esquecer celulares |
| Aplicativo | Atualização, atalhos, tela cheia |
| Controle parental | Bloqueio de conteúdo adulto com senha de 4 dígitos (vem com uma "senha de fábrica") |
| Conta Saimo | Entrar, sincronizar, sair |

---

## 3. Player (sobre o mpv)

- Controles: pausar (Espaço), ±10 s (←/→), volume (+/−), mudo (M), tela cheia (F/F11), **janelinha por cima de tudo** (P), manter à frente, próximo episódio (N), episódios (E).
- Menu: **Qualidade** (Automática ou fixa), **idioma do áudio**, **legendas** (as da faixa + **OpenSubtitles** via `opensubtitles-v3.strem.io`), **sincronia da legenda** (−2 s a +2 s).
- **Pular abertura, recapitulação, créditos e prévia**, usando `api.theintrodb.org` (`intro, recap, preview, start_ms, end_ms`).
- **Escolha de fonte**: quando há várias, a seta → passa para a próxima. Lembra a fonte preferida (`fonte_preferida`).
- Recursos de imagem e som (opções do mpv):
  - Zero Delay: `low-latency`, `cache-secs`, `demuxer-readahead-secs`, `demuxer-lavf-o-flags=+nobuffer`. Perfis "Equilibrado" e "Agressivo".
  - Áudio Inteligente: `lavfi=[dynaudnorm=f=150:g=15:m=12:p=0.95]`.
  - Decodificação: `hwdec` (`d3d11va-copy`, `auto-copy-safe`, ou `no` no modo seguro). `demuxer-max-bytes=64MiB`, `network-timeout`, User-Agent de Chrome.
  - Preencher: `panscan`. Super Resolução até 4K, via shaders *(inferência)*.
- Tolera falhas: "a fonte não abriu em 14 s", "a transmissão terminou", troca automática de fonte.

---

## 4. Fontes de conteúdo

1. **Lista M3U** por link ou arquivo, até **10 listas** ("Minhas listas"), com usuário e senha opcionais. Suporta `#EXTINF`, `tvg-id`, `tvg-name`, `tvg-logo`, `group-title`, `tvg-type`, `#EXTGRP`, `#EXTVLCOPT:http-referrer/user-agent` e `#KODIPROP` com DRM ClearKey (`inputstream.adaptive.license_key`).
2. **Xtream Codes**: `player_api.php?username=&password=` com `get_live_categories`, `get_live_streams`, VOD e séries, além de `get.php`. Valida `user_info.auth`, `exp_date` ("Essa conta venceu") e status.
3. **"Endereços do Saimo"**: listas **pré-preenchidas** pelo próprio Saimo (canais e filmes/séries). Também há uma lista remota `fontes-desativadas.json` para desligar fontes à distância.
4. **Addons Stremio** (`/manifest.json`: `id, name, resources, catalogs, types, idPrefixes, behaviorHints`), instalados por URL ou QR Code. Rejeita os plugins JS do Nuvio. Nenhum vem pré-instalado.
5. **Debrid**: TorBox, Real-Debrid, AllDebrid, Premiumize. Transforma um torrent ou magnet em link HTTP direto.
6. **Torrent local** via `saimo-torrent.exe` (CLI: `--pasta --porta --limite-mb 8192`, imprime `PRONTO` quando pronto). Baixa enquanto toca e serve por HTTP local.
7. **TMDB** para metadados e capas (`api.themoviedb.org/3`, `image.tmdb.org`), com cache TMDB↔IMDb.

---

## 5. Persistência local (`%APPDATA%\SaimoTV`)

Arquivos de texto e JSON simples, sem banco de dados:

| Arquivo | Conteúdo |
|---|---|
| `favoritos.txt`, `favoritos-vod.txt` | Favoritos de canais e de VOD |
| `progresso-quando.json` / `progresso` | Ponto onde parou e quando |
| `novos-episodios.json` | Séries favoritas com episódio novo |
| `ultimo-canal.txt`, `categorias.txt`, `indice.json` | Estado do ao vivo |
| `epg.json`, `guia-tabelas.txt`, `fonte-canal.json` | Cache do guia e mapa canal↔fonte |
| `saimo_addons_v1.json`, `saimo_addons_obras.json` | Addons instalados e cache de títulos |
| `tmdb-imdb-cache.json` | Cache de IDs |
| `legenda.txt`, `legenda-idioma.txt`, `brilho.txt`, `audio_inteligente.txt`, `zero_delay.txt`, `panscan`/`upscaling.txt` | Preferências |
| `connect-id.txt`, `connect-celulares.txt` | Identidade e celulares autorizados no Connect |
| `conta.json` | Sessão da conta Saimo |
| `estatisticas.json` | Tempo assistido |
| `boas-vindas.txt`, `inicio.txt`, `inicio-anterior.txt`, `falhas.txt` | Primeira execução, diagnóstico de inicialização e travamentos |

Arquivos com nomes semelhantes que mudam por perfil (`perfis.rs`, struct `Estado`) guardam favoritos e progresso de cada perfil.

---

## 6. Conta Saimo (sincronização na nuvem)

API em `https://conta.saimo-tv.com.br` (pode ser trocada pela variável `SAIMO_CONTA_API`):

- `POST /v1/senha/entrar`, `/v1/senha/cadastrar`: e-mail e senha (8 ou mais caracteres).
- `/v1/tv/pedir` → `aparelhoCodigo`, `expiraEm`, `intervalo`, e `/v1/tv/estado` → `aprovado | vencido`: **login na TV por QR Code ou código**, aprovado pelo celular (como o "device flow" da Netflix).
- `/v1/dados`: sincroniza perfis, progresso, favoritos, listas e addons. `/v1/sair`.
- A conta é **opcional**. Sem ela, tudo fica só no computador.

---

## 7. Saimo Connect (controle pelo celular)

- Servidor HTTP e **WebSocket** embutido no PC (porta configurável por `SAIMO_CONNECT_PORTA`, desligável com `SAIMO_SEM_CONNECT`).
- Descoberta na rede local *(inferência: mDNS ou multicast, pelas referências a 5353 e "multicast")*.
- Rotas observadas: `/api/addons`, `/info`, `/hls`, além de uma página HTML para configurar addons e Debrid pelo celular.
- Mensagens: `sync, getState, tune, play, pause, playMedia, playVod, volume, brilho, favorito, settings, guide, letter…`.
- **Pareamento**: cada celular novo precisa que você clique em "Permitir" no PC. A lista fica em `connect-celulares.txt`.
- **Som no celular**: o PC reempacota o áudio em HLS (`/hls`, `saimo-connect-pts`) para o celular tocar.

---

## 8. Infraestrutura deles (para você substituir pela sua)

| Função | Endpoint deles |
|---|---|
| Atualização | `github.com/SaimoTV/saimo-downloads/releases/latest/download/versao.json` (`versao, arquivos, sha256, notas, tag`). Abre o download no navegador |
| Usuários online e telemetria | `saimo-tv.pages.dev/api/online/v1`, `saimo-tv.pages.dev/telemetria.json` (configuração remota) |
| Eventos extras | `saimo-tv.pages.dev/eventos-extra.json` |
| Fontes desligadas à distância | `saimo-tv.pages.dev/fontes-desativadas.json` |
| Conta | `conta.saimo-tv.com.br` |

Hospedagem: Cloudflare Pages e GitHub Releases. É barato e simples de replicar com a sua própria infraestrutura.

---

## 9. Robustez e instalação (vale copiar a ideia)

- Detecta falha ao abrir a janela e entra em **modo seguro em níveis** (Mesa/OpenGL por software, `hwdec=no`).
- Mensagens claras para erros comuns: DLL bloqueada, ZIP não extraído, falta o VC++ Redistributable.
- Instala em `%LOCALAPPDATA%\Programs` (sem admin), com desinstalador que pergunta antes de apagar os dados.
- Tratamento de pânico: "Essa tela teve um problema e foi fechada. Já anotamos o erro."

---

## 10. Pontos de atenção para o seu produto

- **Modelo "player"**: o Saimo se apresenta como um player que "não traz nenhum canal, filme ou série". O usuário adiciona as próprias listas. Mas ele também vem com "Endereços do Saimo" pré-preenchidos e com suporte a addons de torrent e Debrid. Essas são justamente as partes juridicamente sensíveis. Para o seu app, recomendo manter o modelo de player puro (M3U e Xtream do próprio usuário) ou trabalhar com conteúdo licenciado, e não embutir listas de terceiros.
- **Não reutilize** os endpoints, chaves Pix, nomes ou marca do Saimo.
- **TMDB** exige atribuição e uma chave de API sua. A OpenSubtitles também tem termos de uso próprios.

---

## 11. Escopo sugerido para a primeira versão (MVP) do seu app

1. Listas M3U e Xtream (até N listas) + guia XMLTV.
2. Ao vivo com lista, guia, favoritos e último canal.
3. VOD com grade, ficha (TMDB), "continuar assistindo" e episódios.
4. Player mpv com qualidade, áudio, legendas e baixa latência.
5. Perfis + Kids + controle parental.
6. Navegação 100% por teclado e controle remoto (foco visível), que é essencial para a versão de TV.

Para depois: conta e sincronização, controle pelo celular, rádios, eventos esportivos, multi tela, pular abertura.

## Perguntas em aberto (não respondidas pela análise estática)
- Formato exato dos arquivos de progresso e favoritos (precisaria rodar o app no Windows).
- Mecanismo exato de descoberta do Connect (mDNS × broadcast UDP).
- Quais URLs vêm nos "Endereços do Saimo" (não aparecem em texto puro, provavelmente montadas em tempo de execução). Também não são necessárias para o seu projeto.
