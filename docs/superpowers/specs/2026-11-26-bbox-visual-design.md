# Bbox — Visual e identidade — design

Aprovado em 2026-11-26 (conversa). Execução: modo direto, uma revisão final.

## Intenção
Dar ao Bbox uma cara própria e familiar: **estilo Netflix**, "que todos estão acostumados", com identidade **verde-água** — sem parecer cópia da Netflix (nada de vermelho, nada de logo/fontes deles). Vale para Windows, celular, TV Box e Android TV; na TV tudo é usado por controle remoto a ~3 m.

## Decisões do usuário
- **Estilo:** Netflix — fundo escuro, fileiras de capas, capa em foco cresce.
- **Topo de Filmes e Séries:** opção **A · Destaque grande** — título com imagem de fundo (backdrop do TMDB), título, linha de dados (ano · gêneros · ★ nota · duração), sinopse curta e botões `▶ Assistir` e `ⓘ Mais informações`; fileiras logo abaixo, começando por `Continuar assistindo`.
- **Título do destaque:** **aleatório da lista**, entre os que têm imagem de fundo no TMDB; muda a cada abertura do app (não troca sozinho durante o uso).
- **Cor de identidade:** **verde-água `#00D9A3`** no logo, foco, botões principais e barras de progresso; texto sobre o verde em quase-preto `#04121C`.
- **Ícone:** "b" minúsculo, peso pesado, sobre quadrado arredondado em degradê verde-água `#00D9A3` → azul `#0077B6`.
- Aprovou também (proposta minha): fundo quase preto com cinzas neutros; ficha com fundo em tela cheia escurecido para o lado do texto; animações curtas; Ao vivo mantém o layout de lista e só ganha cores/animações; ícone real no Windows e Android + banner da Android TV.

## Objetivos
1. **Tokens de identidade** num lugar só (`lib/app/brand.dart` + `theme.dart`): cores, raios, espaçamentos, tipografia, durações de animação. Trocar a marca continua sendo editar esses arquivos.
2. **Escala para TV:** tamanhos (texto, capas, espaçamento, borda de foco) crescem em telas grandes vistas de longe. Regra: largura lógica ≥ 1200 e dispositivo Android TV/leanback, ou largura ≥ 1600 → escala TV. Celular em retrato: capas menores, destaque mais baixo.
3. **Peças reutilizáveis:**
   - **Item focável:** cresce (~1,08 nas capas, ~1,03 em linhas) com sombra e borda verde-água ao focar; mesmo comportamento de teclado/controle/mouse/toque do `FocusableTile` atual (que ele substitui ou evolui).
   - **Destaque (hero):** imagem de fundo com degradês (esquerda e base) para o texto, entra com fade.
   - **Fundo da ficha:** backdrop em tela cheia com degradê.
   - **Brilho de carregamento:** capas/hero sem imagem ainda mostram um brilho passando; sem imagem nenhuma, a capa com nome atual (agora em verde-água/cinza).
   - **Transição entre telas:** fade + leve subida (~200 ms).
4. **Telas:**
   - **Barra de abas no topo** estilo Netflix: logo `bbox` em verde-água, abas em texto (ativa em branco com sublinhado, demais esmaecidas), ícone de busca; transparente sobre o destaque em Filmes/Séries.
   - **Filmes e Séries:** destaque grande + fileiras; a busca vira ícone na barra/acima das fileiras (continua acessível por controle e teclado).
   - **Continuar assistindo:** cartões horizontais (16:9, backdrop) com barra de progresso, como a Netflix; demais fileiras com capas verticais.
   - **Ficha:** fundo em tela cheia, título grande, linha de dados, sinopse, elenco/direção, botões (Continuar / Assistir do início / Favoritar) no novo estilo; temporadas e episódios em lista com miniatura quando houver.
   - **Ao vivo, Listas, boas-vindas, adicionar lista, player, diálogos:** mesmas cores, tipografia, foco e animações; layout atual mantido.
5. **Ícone e banner:** ícone gerado pelo projeto (sem arte externa) em PNG 1024 px; ícone do Windows (`app_icon.ico`), ícones adaptativos do Android e banner 320×180 da Android TV gerados a partir dele.

## Não-objetivos
- Mudar fluxos, regras de negócio ou navegação por controle já testados.
- Fileira "Em alta"/conteúdo de fora da lista; trailers em autoplay no destaque.
- Tema claro.
- Publicar nas lojas (só os arquivos de ícone/banner).

## Anti-objetivos
- Parecer cópia da Netflix: vermelho, fonte Netflix Sans, "N", textos ou layout pixel a pixel deles.
- Animações que travem o TV Box (nada contínuo e pesado; nada de blur ao vivo em listas grandes).
- Foco invisível ou ambíguo na TV.
- Destaque que dispara buscas no TMDB para a lista inteira.

## Restrições
- Flutter 3.50, Material de `package:material_ui`, Riverpod 3; sem pacotes de UI/animação de terceiros. Permitido como dependência de desenvolvimento: `flutter_launcher_icons`.
- Testes existentes continuam passando (textos e comportamentos de foco podem ter ajuste mínimo quando o layout mudar, com justificativa).
- Destaque: escolher entre títulos que **já têm** dados do TMDB em cache/memória ou buscar poucos candidatos (no máx. ~10 consultas) — nunca a lista toda.
- Imagens: pôster `w342`, backdrop `w780` (destaque/ficha podem usar `w1280` na escala TV).
- Remoto: ↑ do destaque chega à barra de abas; ↓ do destaque chega à primeira fileira; foco inicial em `▶ Assistir` do destaque.

## Abordagens
- **Escolhida:** base visual própria — tokens + poucas peças reutilizáveis — aplicada às telas atuais. Mantém lógica, navegação por controle e testes.
- Descartada: pacote pronto de componentes/animações — visual alheio, peso no TV Box, as animações necessárias são simples.
- Descartada: refazer as telas do zero — perderia navegação por controle e ~190 testes.
- Descartada (por ora): ícone de designer — pode substituir o PNG gerado depois sem mexer no código.

## Decisões minhas (para conferir)
- Destaque: sorteia entre filmes (aba Filmes) ou séries (aba Séries) da lista; prioriza títulos já no cache do TMDB com backdrop; se nenhum, consulta até 10 candidatos sorteados; sem nenhum backdrop, usa a capa com nome em grande (não quebra).
- O sorteio é guardado por abertura do app (trocar de aba e voltar mantém o mesmo título).
- Tipografia: fonte padrão do sistema, títulos em peso 800 com espaçamento levemente negativo (sem baixar fontes).
- Paleta: fundo `#0A0D12`, superfície `#141922`, superfície elevada `#1C232E`, texto `#FFFFFF` / secundário `#A9B4C2` / desativado `#5C6675`, acento `#00D9A3`, acento escuro `#0077B6`.

- **`▶ Assistir` do destaque** faz o mesmo que o botão principal da ficha: com progresso vira `▶ Continuar` (filme: do ponto; série: episódio do Continuar); sem progresso toca do início (série: T1·E1); várias versões → diálogo `Escolha a versão` como hoje. `ⓘ Mais informações` abre a ficha. Reaproveita `play.dart`/regras da ficha.
- **Busca:** ícone de lupa na barra de abas (Filmes/Séries) abre uma **tela de busca** própria (campo com foco + grade de resultados; Esc volta). Os testes de busca passam a abrir essa tela.
- **Rolagem:** o destaque é o primeiro item da lista vertical e **rola junto** com as fileiras (como a Netflix); a barra de abas fica por cima, transparente sobre o destaque e com fundo escuro depois que o conteúdo rola.
- **Cartões do Continuar (16:9):** usam o backdrop do filme/série já obtido do TMDB (sem consultas extras por episódio); sem backdrop, cartão 16:9 com nome no estilo da capa-com-nome.
- **Detecção de Android TV:** canal nativo próprio no `MainActivity` (checa `FEATURE_LEANBACK`/modo TV) — não é pacote de terceiros; no Windows/sem canal vale a regra de largura.

## Deixado para quem constrói
Valores finos de tamanho/escala, curvas de animação, layout exato do celular, desenho da capa-com-nome, miniaturas de episódio (usar `still_path` do TMDB se for barato), como gerar o PNG do ícone (ex.: renderizar um widget num script/teste Flutter).
