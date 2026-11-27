# Bbox — Ao vivo: lista com prévia — design

Aprovado em 2026-11-27 (mockups no navegador: escolhida a "A · Lista com prévia"; desenho aprovado: "aprovado, pode seguir no modo direto"). Execução: modo direto, uma revisão final.

## Intenção
O usuário quer melhorar o layout e a organização do Ao vivo. Escolheu três colunas — categorias, canais, prévia do canal em foco — o jeito mais comum dos apps de IPTV para TV.

## Objetivos
1. **Categorias** (coluna estreita): ★ Favoritos, Recentes, categorias da lista e `Todos` **no fim**, cada uma com a contagem de canais (`Esportes 42`). A escolhida tem barrinha verde-água à esquerda.
2. **Canais** (meio): número, logo, nome, ★ e o programa de agora com barra de progresso. Sem a linha "a seguir" e sem horários (vão para a prévia). Sem guia: só número, logo, nome e ★.
3. **Prévia** (direita) do canal em foco:
   - vídeo pequeno com selo `AO VIVO`; o vídeo começa quando o foco fica **1 s** parado no canal; toca com som; OK abre em tela cheia como hoje.
   - para quando sai do Ao vivo, abre o player, a busca ou qualquer diálogo (rota não está no topo).
   - canal que não abre: logo grande no lugar do vídeo, sem mensagem.
   - nome do programa, `canal · 14:00–16:30 · faltam 1h45` (`faltam 25 min`), barra de progresso, sinopse, `A seguir` com os próximos 3 programas (`16:30  Seleção SporTV`).
   - sem guia/sem dados: logo grande, nome do canal e `Sem programação`.
4. **Barra do topo**: a lupa (`Buscar canais`) e o `Guia` saem da linha própria do Ao vivo e vão para a barra de abas, como a lupa de Filmes/Séries.
5. **Celular em pé** (ou largura < 900): sem a coluna de prévia.
6. Controle remoto: ←/→ entre categorias e canais; atalhos de hoje continuam (S, números, G, Ctrl+F).

## Não-objetivos
Guia em grade; prévia configurável; mudar o player.

## Anti-objetivos
Abrir vários streams ao rolar a lista; prévia tocando por trás do player; travar a lista no TV Box.

## Restrições
Flutter 3.50, Riverpod 3.5, media_kit (não carrega em testes de widget: o vídeo da prévia é substituível por provider). Testes atuais continuam, com ajuste justificado onde o layout muda.

## Abordagens
- **Escolhida: A · Lista com prévia** (usuário).
- Descartadas pelo usuário: B · Guia em grade; C · Fileiras como em Filmes.

## Deixado para quem constrói
Larguras exatas, tamanhos de fonte, animação de entrada da prévia.
