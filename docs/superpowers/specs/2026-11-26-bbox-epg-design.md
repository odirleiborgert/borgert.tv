# Bbox — Guia de programação (EPG) — design

Aprovado em 2026-11-26.

## Intenção
Mostrar o que passa agora e a seguir em cada canal e a programação do dia, como o Saimo (estudo §2.4), no layout "Agora/A seguir + lista do canal" (opção A). Precisa funcionar em TV Box fraca, celular e Windows.

## Objetivos
- Fonte: `url-tvg`/`x-tvg-url` do cabeçalho `#EXTM3U`; senão endereço XMLTV informado pelo usuário (campo opcional ao adicionar lista + botão "Guia" no Ao vivo).
- `.xml` e `.xml.gz`; download em segundo plano ao abrir se o guia tiver mais de 12 h ou se o endereço mudou.
- Leitura fora da thread da UI (isolate); guarda só canais da lista, janela de agora−2 h a agora+48 h, em `epg.json`.
- Ligação canal↔guia: `tvg-id` exato → `tvg-id` sem sufixo `@…` → nome normalizado (minúsculas, sem acentos, sem "HD/SD/FHD/4K", sem "(480p)", sem prefixo "XX -"/"XX:", só letras e números).
- Horários XMLTV (`YYYYMMDDhhmmss ±hhmm`) convertidos para o fuso do aparelho.
- UI: linha do canal com programa atual, barra de progresso, horário e "a seguir"; tecla G / botão abre a programação do dia do canal (atual destacado "AO VIVO"); banner do player com atual/próximo; canal sem guia → "Sem programação".

## Fora
Grade de horários, lembretes, catch-up, raspagem de sites de guia.

## Anti-objetivos
- Travar a UI ao ler guias grandes.
- Endereços de guia de terceiros embutidos no app.

## Abordagem
Um caminho: parser XMLTV por eventos (`package:xml`, `parseEvents`) dentro de `compute`, resultado compacto em JSON. Alternativa descartada: SQLite — exagero para ~1 dia de programação de algumas centenas de canais; JSON segue o padrão do projeto.

## Deixado para quem constrói
Visual fino do painel de programação, textos de status do guia.
