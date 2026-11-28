# Pular abertura, legendas online, troca de versão, guia em grade e filtros — design

Aprovado em 2026-11-28 ("faça o item 1, 2, 3, 4 e 5... pode fazer"). Decisões tomadas por mim.

## 1. Pular abertura, resumo e créditos (filmes e séries)
- Fonte: TheIntroDB, API v2 pública sem chave: `GET https://api.theintrodb.org/v2/media?tmdb_id=<id>[&season=&episode=]` → `intro|recap|credits|preview: [{start_ms, end_ms}]` (`start_ms` null = início, `end_ms` null = fim).
- O id vem do TMDB que o app já usa (cache). Sem TMDB/sem dados: nada aparece.
- Durante abertura/resumo/prévia aparece o botão **Pular abertura / Pular resumo / Pular prévia** no canto inferior direito; **OK** do controle pula enquanto o botão está na tela.
- Créditos: série com próximo episódio → aparece o aviso "Próximo episódio em 10 s" já no começo dos créditos (Cancelar continua assistindo os créditos). Filme → botão **Pular créditos** encerra (conta como visto).
- Novo ajuste em Reprodução: **Pular abertura e resumo**: `Mostrar botão` (padrão) / `Pular sozinho` / `Desligado`.

## 2. Legendas da internet e sincronia
- Fonte: addon público OpenSubtitles do Stremio (`opensubtitles-v3.strem.io/subtitles/{movie|series}/<imdb>[:T:E].json`), entrega em UTF-8. Precisa do id IMDb, obtido do TMDB (`external_ids`, guardado no cache).
- Botão **Legendas** passa a listar: Desligadas, as faixas do arquivo e depois "Português (Brasil) · online 1…", "Português · online", "Inglês · online", "Espanhol · online" (até 4 por idioma). Busca uma vez ao abrir o vídeo.
- Botão **Sincronia** (aparece com legenda ligada): −3 s a +3 s, de 0,5 em 0,5 s (`sub-delay` do mpv). Volta a 0 a cada vídeo.

## 3. Troca de versão
- Filme/episódio que não abre (erro ou 20 s sem imagem) passa sozinho para a próxima versão (ordem: Dublado → Legendado → demais), com aviso "Dublado não abriu — tentando Legendado". Todas falharam → mensagem atual.
- Versão que funcionou depois de uma falha vira a preferida do título (o próximo episódio já usa).
- Botão **Versão** no player quando há mais de uma: troca na hora, no mesmo ponto do vídeo.

## 4. Guia em grade
- O botão **Guia** do Ao vivo abre a grade (antes abria só a configuração, que agora é o botão "Configurar guia" dentro da grade).
- Linhas = canais com guia (padrão: todos; seletor de categoria e ★ Favoritos no topo); colunas = tempo, de 30 min atrás até 12 h à frente, régua de meia em meia hora e linha vermelha do "agora".
- Controle remoto: ↑/↓ troca de canal mantendo o horário, ←/→ anda pelos programas; OK no programa no ar abre o canal; em programa futuro/passado mostra o detalhe (horário e sinopse). Seletor de categoria no topo.

## 5. Filtros e ordem no acervo
- Botão **Filtrar** (ícone) na barra de Filmes e Séries abre a tela **Explorar** com grade de capas.
- Ordem: `A–Z`, `Mais novos` (ano), `Mais bem avaliados` (nota do TMDB).
- Filtros: Categoria (grupos da lista), Gênero (TMDB), Ano (décadas), Nota mínima (6+, 7+, 8+). Cada um abre uma lista para o controle; "Limpar filtros".
- Gênero e nota usam só os dados do TMDB já guardados no aparelho; título ainda sem dados fica de fora quando esses filtros estão ligados (aviso discreto com a contagem).

## Não-objetivos
Enviar marcações para o TheIntroDB, login no OpenSubtitles, legenda de arquivo local, gravação/lembretes no guia, ordenação "adicionados recentemente".
