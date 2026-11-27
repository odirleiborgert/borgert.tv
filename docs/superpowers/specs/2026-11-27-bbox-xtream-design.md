# Bbox — Listas Xtream — design

Pedido em 2026-11-27 ("Listas Xtream"); o usuário delegou as decisões ("pode decidir você e seguir direto"). Execução: modo direto, uma revisão final.

## Intenção
A maioria dos provedores IPTV entrega um **login Xtream** (servidor, usuário, senha) em vez de — ou além de — um link M3U. O Bbox deve aceitar esse login e trazer canais, filmes e séries com as categorias do provedor, além do guia, sem o usuário precisar descobrir links.

## Objetivos
1. Na tela de adicionar lista (canais ou filmes e séries), escolher entre **Link M3U** (como hoje) e **Login Xtream** (campos Servidor, Usuário, Senha — senha oculta).
2. Com o login:
   - **Canais:** `player_api.php?action=get_live_streams` + `get_live_categories` → canais com nome, logo (`stream_icon`), grupo (nome da categoria), `tvgId` (`epg_channel_id`), número (`num`, ou a ordem). URL `{servidor}/live/{usuário}/{senha}/{stream_id}.ts`.
   - **Guia:** `{servidor}/xmltv.php?username=…&password=…` quando o usuário não digitar outro.
   - **Filmes:** `get_vod_streams` + `get_vod_categories` → `{servidor}/movie/{usuário}/{senha}/{stream_id}.{container_extension}` (sem extensão → `mp4`).
   - **Séries:** `get_series` + `get_series_categories` → a série aparece na grade com capa (`cover`) e grupo, **sem episódios**. Ao abrir a ficha (ou dar ▶ Assistir no destaque), `get_series_info&series_id=` traz temporadas e episódios: `{servidor}/series/{usuário}/{senha}/{id}.{container_extension}`.
3. **Um login preenche as duas listas:** adicionando pela tela de canais (ou de filmes e séries), preenche aquela e **também a outra, se ela estiver vazia**. Lista já existente na outra não é trocada.
4. **Atualizar** (tela Listas) baixa tudo de novo pelo login. Episódios já baixados continuam guardados (são renovados quando a série é aberta).
5. **Episódios guardados** num arquivo compartilhado (`xtream_episodes.json`, por id de série) — assim Continuar assistindo, próximo episódio e "visto" funcionam depois de fechar o app, mesmo sem internet para a ficha.
6. Mensagens amigáveis: "Usuário ou senha incorretos" (`user_info.auth` ≠ 1), "Não consegui falar com o servidor" (rede/tempo/HTTP ≠ 200), "Esse servidor não parece Xtream" (resposta que não é o JSON esperado), "Não consegui carregar os episódios" (ficha da série; com "Tentar de novo").
7. Servidor digitado de forma solta é aceito: sem `http://` (assume `http://`), com barra no fim, com `/player_api.php` ou `/get.php?…` colado (fica só esquema+host+porta).
8. Tela Listas mostra `Xtream: <host> · <usuário>` (nunca a senha).

## Não-objetivos
- Várias listas ao mesmo tempo (continua uma por tipo).
- Data de vencimento da assinatura, conexões ativas, catch-up/timeshift, EPG curto (`get_short_epg`).
- Bloqueio de categorias adultas (fica para o controle parental).
- Escolher formato de saída (`.m3u8`) — usa `.ts`.

## Anti-objetivos
- Mostrar ou registrar a senha em textos de erro, logs, Listas ou URL exibida.
- Travar a interface com listas grandes (dezenas de milhares de filmes): decodificar JSON grande fora da UI.
- Baixar episódios de todas as séries de uma vez.
- Quebrar listas M3U ou dados já salvos.

## Restrições
- Flutter 3.50, Riverpod 3, `package:http` (já usado); testes com `MockClient` de `package:http/testing`; sem novos pacotes.
- A senha fica no arquivo da lista, no aparelho, como os links M3U já ficam (que costumam levar usuário e senha).
- Formato salvo antigo continua lendo (campo novo opcional).
- Tempo limite: 30 s por chamada (60 s para `get_vod_streams`/`get_series`).

## Abordagens
- **Escolhida: API Xtream (`player_api.php`)** — categorias com nome, capas, séries com episódios sob demanda; funciona em provedores que bloqueiam o `get.php`.
- Descartada: montar o link `get.php?…&type=m3u_plus` e reaproveitar o leitor M3U — mais simples, mas muitos provedores bloqueiam/limitam esse link e mandam séries incompletas.
- Descartada: baixar episódios de todas as séries ao adicionar — milhares de chamadas, lento e pode bloquear a conta.

## Decisões (minhas, para conferir)
- Séries do Xtream entram no catálogo como itens "série sem episódios" (`VodSeries.xtreamId`); episódios guardados viram itens normais do catálogo com o nome `<série> S01E02`, então ficha, Continuar, próximo episódio e progresso reaproveitam o código atual.
- Abrir a ficha sempre tenta renovar os episódios; se falhar e já houver episódios guardados, mostra os guardados sem erro.
- Remover a lista de filmes e séries apaga os episódios guardados.
- No destaque, série Xtream sem episódios guardados não mostra "N temporadas".
- `▶ Assistir` de uma série sem episódios: busca antes; se não vier nada, aviso "Não consegui carregar os episódios".

## Deixado para quem constrói
Layout exato do seletor M3U/Xtream (deve ser navegável por controle), nomes internos, como mesclar os episódios no catálogo, decodificação em isolate.
