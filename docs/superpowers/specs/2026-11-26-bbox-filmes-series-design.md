# Bbox — Filmes e séries — design

Aprovado em 2026-11-26. Entrega em 3 etapas; cada etapa tem plano próprio e fica funcionando antes da próxima.

## Intenção
Área de filmes e séries no Bbox, no espírito do "On Demand" do Saimo (estudo §2.6–2.7): capas em fileiras, ficha com dados do TMDB, temporadas/episódios, continuar de onde parou, favoritos. Funciona em Windows, celular, TV Box e Android TV (controle remoto em tudo).

## Decisões do usuário
- **Listas separadas:** uma de canais e uma de filmes e séries (não separar automaticamente uma lista mista).
- **Listas salvas:** ao adicionar (link) ou importar (arquivo), o conteúdo é copiado para o aparelho e sobrevive a fechar o app, apagar o arquivo ou o link cair.
- **TMDB:** sim, para capas, sinopse, elenco, direção, gênero, nota, duração.
- **Formato dos episódios:** o mais comum (códigos no nome), sem amostra da lista real.
- **Execução:** 3 etapas, modo direto, uma revisão final por etapa.
- **Versões do mesmo título** (Dublado/Legendado/4K…): **um item só** com várias fontes; a versão é escolhida na ficha/Assistir; o Bbox lembra a última versão escolhida por título e a usa no próximo episódio e no Continuar.
- **Identidade de progresso e favoritos:** chave = nome limpo + ano (filme) ou nome limpo da série + SxxEyy (episódio); URL só como reserva. Sobrevive a Atualizar/Trocar/Remover a lista; só "Limpar histórico" apaga.
- **Séries no Continuar assistindo:** a série fica na fileira apontando para o **próximo episódio** após o último visto (vira de temporada sozinha); sai só ao terminar o último episódio ou se removida.

## Objetivos

### Etapa 1 — Duas listas + tela "Listas"
- Dois espaços: **Canais** e **Filmes e séries**; cada um com origem link ou arquivo, conteúdo salvo, data de atualização.
- Tela **Listas**: por lista, nome/origem, quantidade de itens, data; ações **Atualizar** (link: baixa de novo; arquivo: escolher o arquivo de novo), **Trocar**, **Remover** (com confirmação).
- Atualizar nunca acontece sozinho ao abrir o app.
- **Migração:** quem já tem a lista atual (`playlist.json`) continua com ela como lista de **Canais**, sem perder o endereço do guia nem o último canal.
- Navegação principal ganha abas no topo: **Ao vivo · Filmes · Séries · Listas** (Filmes/Séries mostram aviso "Adicione uma lista de filmes e séries" até a Etapa 2).
- O guia (EPG) continua ligado à lista de Canais.
- Primeira execução sem nenhuma lista: tela de boas-vindas permite adicionar qualquer uma das duas.

### Etapa 2 — Acervo, ficha e player de VOD
- Classificação por nome: episódio se casar `S01E01`, `S01 E01`, `S1E1`, `T01E01`, `1x01` (maiúsc./minúsc., com ou sem espaços/pontos); senão filme. Nome da série = texto antes do código, limpo.
- Limpeza de nome para busca: remove `[...]`, `(...)` exceto ano, `Dublado/Legendado/Dual/DUB/LEG`, `4K/FHD/HD/SD/1080p/720p/H265`, separadores `| - _ .` sobrando; extrai ano `19xx/20xx`.
- Abas **Filmes** e **Séries**: fileiras por `group-title` (capas horizontais, carregamento sob demanda), fileira "Em alta" não; busca por nome dentro do acervo.
- **TMDB:** busca `search/movie` ou `search/tv` com nome+ano, idioma `pt-BR`; detalhes com elenco (até 8), direção/criação, gêneros, nota, duração, sinopse, pôster, fundo. Resultado em cache local por título (inclusive "não encontrado", para não repetir). No máximo 4 requisições simultâneas; busca dispara quando a capa aparece na tela ou a ficha abre.
- Sem resultado no TMDB: usa `tvg-logo` da lista; sem logo, capa gerada com o nome.
- Chave do TMDB embutida no build (`--dart-define=TMDB_KEY=...`); sem chave, o acervo funciona só com dados da lista. Crédito "Este produto usa a API do TMDB" visível na tela Listas/Sobre.
- **Ficha:** pôster, título, ano, gêneros, nota, duração, sinopse, elenco, direção; botões Assistir / Continuar / Favoritar (Continuar e Favoritar ativos na Etapa 3). Série: seletor de temporada e lista de episódios (do M3U; título/sinopse do episódio vêm do TMDB quando houver).
- **Player de VOD** (reaproveita o player atual em modo filme): barra de tempo, ←/→ ±10 s, Espaço pausa, seleção de faixa de áudio e legenda embutidas, Esc volta à ficha. Canais ao vivo continuam como hoje.

### Etapa 3 — Continuar e favoritos
- Progresso salvo a cada ~10 s e ao sair (`progress.json`: chave do título/episódio → posição, duração, atualizado em, url de reserva).
- Estado por série: último episódio visto e próximo episódio; "Limpar histórico" em Listas. Visto ao passar de 90 % ou faltando menos de 2 min.
- Fileira **Continuar assistindo** no topo de Filmes e de Séries (mais recente primeiro; remove com botão/tecla).
- Ficha mostra "Continuar 05:12" e marca episódios vistos ✓ / em andamento ▓.
- Fim do episódio: contagem "Próximo episódio em 10 s" com cancelar; N passa direto.
- Favoritos de filmes e séries (`S` ou botão), fileira **Favoritos**; separados dos canais; chave = nome limpo (+ ano).

## Fora
Xtream Codes, addons Stremio, torrent/Debrid, legendas externas (OpenSubtitles), perfis, sincronização na nuvem, várias listas por tipo (estrutura deve permitir no futuro), "Em alta" do TMDB fora da lista.

## Anti-objetivos
- Disparar milhares de buscas no TMDB ao abrir uma lista grande.
- Travar a UI com listas de VOD grandes (dezenas de milhares de itens).
- Perder a lista de canais existente na atualização.
- Embutir listas ou conteúdo de terceiros.

## Restrições
- Flutter 3.50, Riverpod 3, media_kit; mesmo padrão de arquivos JSON locais e fila de gravação do `Storage`.
- Tudo navegável por controle remoto com foco visível.

## Abordagens
- **Escolhida:** mesmo leitor M3U, classificação por nome, agrupamento de episódios por nome de série, TMDB sob demanda com cache, progresso em arquivo próprio.
- Descartada: classificar pelo `group-title` — cada provedor escreve de um jeito.
- Descartada: SQLite — exagero para o tamanho atual; JSON segue o padrão do projeto.
- Descartada: buscar TMDB de toda a lista em segundo plano — milhares de requisições, limite de uso.

## Decisões minhas (para conferir)
- Arquivos separados por lista (`playlist_channels.json`, `playlist_vod.json`); `playlist.json` antigo migra para Canais na primeira leitura.
- Leitura de listas grandes e classificação fora da UI (`compute`).
- Escolha do resultado do TMDB: primeiro resultado com ano igual (±1); sem ano, o mais popular.
- Fontes de um item ordenadas: última escolhida → Dublado → Legendado → demais.

## Deixado para quem constrói
Visual fino das capas e da ficha, tamanho das fileiras, textos de estado vazio, política exata de cache de imagens.
