# Bbox — Favoritos, recentes, busca e número direto nos canais — design curto

Aprovado em 2026-11-26 (conversa). Execução: modo direto, uma revisão final.

## Intenção
Chegar rápido ao canal desejado no Ao vivo, principalmente pelo controle remoto (inspirado no Saimo: favoritos, busca Ctrl+F, número 0–9).

## Decidido
- **Favoritos:** `S`, tecla de menu do controle ou clique longo marcam/desmarcam (lista e player). ★ ao lado do nome. Chave = nome limpo do canal (`normalizeKey`), sobrevive a Atualizar/Trocar a lista.
- **Categorias no topo da coluna:** `★ Favoritos` e `Recentes` (últimos 20 assistidos, mais recente primeiro), só quando houver itens. No player, ↑/↓ andam dentro da categoria de onde o canal foi aberto.
- **Busca:** lupa no topo do Ao vivo ou `Ctrl+F` → campo que filtra por nome (sem acento) ou número; ↓ vai aos resultados; Enter abre.
- **Número direto:** dígitos (teclado/controle) mostram `123` na tela; após 1,5 s sem nova tecla abre o canal com esse número (lista e player). Número inexistente → aviso `Canal 123 não existe`.

## Não-objetivos
Perfis, sincronização, ordenar favoritos manualmente, busca unificada com filmes.

## Abordagens
- **Escolhida:** categorias virtuais na coluna existente — o controle já percorre essa coluna; mantém o layout de lista do Ao vivo.
- Descartada: fileira de favoritos no topo (quebra o layout de lista).

## Decisões minhas
- Remover a lista de canais não apaga favoritos/recentes (como em filmes/séries).
- Recentes registrados quando o canal sintoniza (mesmo ponto do "último canal").
- Número digitado no player que não está na categoria atual: o player passa a usar "Todos" e sintoniza o canal.
