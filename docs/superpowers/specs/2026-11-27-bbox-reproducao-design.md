# Bbox — Ajustes de reprodução — design

Aprovado em 2026-11-27 ("aprovo e pode seguir direto"). Execução: modo direto, uma revisão final.

## Intenção
Dar controle sobre como os vídeos tocam: atraso do ao vivo, enquadramento, aparência das legendas, volume equilibrado e velocidade em filmes/séries.

## Objetivos
1. Nova seção **Reprodução** em Ajustes, logo depois de Guia de programação. Cada ajuste é uma linha com as opções em botões (controle remoto).
   1. **Ao vivo com baixa latência**: `Desligado` (padrão) / `Equilibrado` / `Agressivo`. Só no player de canais.
   2. **Imagem**: `Original` (padrão, com faixas pretas) / `Preencher a tela` (corta bordas). Canais e filmes/séries.
   3. **Legendas**: tamanho `Pequena` / `Média` (padrão) / `Grande` / `Muito grande`; cor `Branca` (padrão) / `Amarela`; fundo `Sem fundo` / `Contorno` (padrão) / `Faixa escura`; frase de exemplo com a aparência escolhida.
   4. **Volume equilibrado**: `Desligado` (padrão) / `Ligado`. Todos os players.
2. **Velocidade** no player de filmes/séries: botão `Velocidade` ao lado de Áudio/Legendas com `0,75×`, `1×`, `1,25×`, `1,5×`, `2×`; volta a 1× a cada vídeo.
3. Ajustes valem para a casa toda (arquivo compartilhado `playback.json`) e na próxima abertura do player.

## Não-objetivos
Ajustes por perfil; aplicar no meio do vídeo; legendas externas (OpenSubtitles); super-resolução.

## Anti-objetivos
Copiar parâmetros de outro app; quebrar o player quando o mpv recusar uma opção (ignorar e seguir).

## Restrições
media_kit 1.2 (opções via `NativePlayer.setProperty`; legendas desenhadas pelo `media_kit_video` com `SubtitleViewConfiguration`). mpv não carrega em testes de widget: a tradução ajustes → opções é função pura testada; a aplicação no player é verificada por compilação.

## Decisões (minhas)
- Opções do mpv: Equilibrado = `cache-secs=4`, `demuxer-readahead-secs=4`; Agressivo = `profile=low-latency`, `cache-secs=1`, `demuxer-readahead-secs=1`, `demuxer-lavf-o=fflags=+nobuffer`; volume = `af=lavfi=[dynaudnorm=f=250:g=9]`.
- Preencher = `BoxFit.cover` no `Video`.
- Legendas: tamanhos 24/32/42/54; amarela `#FFE14D`; contorno = sombras pretas; faixa = fundo preto 60%.

## Deixado para quem constrói
Layout das linhas, ícone da seção.
