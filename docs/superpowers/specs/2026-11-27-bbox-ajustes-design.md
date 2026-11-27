# Bbox — Aba Ajustes (menu lateral) — design

Aprovado em 2026-11-27 (mockups no navegador: escolhida a "A · Menu lateral"; desenho aprovado: "aprovado, pode seguir direto"). Execução: modo direto, uma revisão final.

## Intenção
A aba Listas virou uma coluna longa de cartões (listas, histórico, perfis, controle parental). O usuário quer organizá-la; escolheu menu lateral de seções, como os Ajustes da TV.

## Objetivos
1. A aba passa a se chamar **Ajustes** (continua escondida no perfil infantil com 2+ perfis).
2. Menu à esquerda com 6 seções, conteúdo da seção à direita:
   1. **Minhas listas** — cartões Canais e Filmes e séries como hoje (origem, quantidade, data, Atualizar/Importar de novo, Trocar, Remover) + selo: `● em dia` (verde, atualizada nas últimas 24 h) ou `● atualizada há N dias` (amarelo; "há 1 dia"); lista de arquivo sem selo.
   2. **Guia de programação** — o conteúdo do diálogo do Guia (texto, campo `Endereço do guia`, estado, `Atualizar agora`, `Salvar e atualizar`); sem lista de canais: `Adicione uma lista de canais para usar o guia.` O botão Guia do Ao vivo continua abrindo o diálogo.
   3. **Perfis** — perfis com desenho, nome e selo `infantil`; botão `Gerenciar perfis` (pede senha se houver controle parental).
   4. **Controle parental** — o cartão atual.
   5. **Histórico** — `N no Continuar assistindo` (filmes + séries) e `Limpar histórico` com a confirmação atual.
   6. **Sobre** — `Bbox`, `Versão 1.0.0` e o aviso do TMDB.
3. Controle remoto: ↑/↓ no menu; o conteúdo **acompanha o foco** (sem OK); → entra no conteúdo; ← volta ao menu. Abre em Minhas listas.
4. Celular (largura < 600): o menu ocupa a tela; tocar numa seção abre a seção em tela cheia (com voltar).

## Não-objetivos
Novos ajustes (player, legendas); mudar o comportamento dos cartões existentes.

## Anti-objetivos
Foco preso no conteúdo sem voltar ao menu; perder alguma função que existia na aba Listas.

## Restrições
Flutter 3.50, Riverpod 3.5; testes atuais continuam, com ajuste justificado onde a navegação muda (tocar na seção antes).

## Abordagens
- **Escolhida: A · Menu lateral** (usuário).
- Descartadas pelo usuário: B · Grade de blocos; C · Seções agrupadas numa tela.

## Deixado para quem constrói
Ícones das seções, larguras, espaçamentos.
