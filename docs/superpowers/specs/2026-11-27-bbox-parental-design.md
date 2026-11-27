# Bbox — Controle parental e perfil Kids — design

Aprovado em 2026-11-27 (conversa: "aprovado, pode seguir no modo direto"). Execução: modo direto, uma revisão final.

## Intenção
Fechar o escopo da primeira versão: esconder conteúdo adulto da casa com uma senha e ter perfis infantis que só veem conteúdo infantil.

## Objetivos
1. **Controle parental (casa toda)** em Listas → cartão `Controle parental`:
   - Desligado: botão `Ligar` → cria senha de 4 dígitos (digitar e confirmar). Sem senha de fábrica.
   - Ligado: mostra `N categorias ocultas` e os nomes reconhecidos; botões `Mostrar conteúdo adulto` (pede senha; libera até fechar o app ou trocar de perfil) / `Esconder conteúdo adulto`, `Trocar senha` (pede a atual), `Desligar` (pede a senha).
   - Com o bloqueio ativo, categorias adultas somem de tudo: Ao vivo (categorias, Todos, busca, número direto, favoritos, recentes, player), Filmes, Séries, destaque, Continuar assistindo, favoritos e busca de VOD.
   - Adulto = nome da categoria (grupo) contém, sem acento/caixa, uma das palavras: `adulto`, `adultos`, `adult`, `xxx`, `+18`, `18+`, `hot`, `sexy`, `erotico`, `porn`, `playboy`, `sexo`.
2. **Perfil infantil**: opção `Perfil infantil` no diálogo de criar/editar perfil.
   - Só vê categorias infantis: nome do grupo contém `infantil`, `kids`, `kid`, `crianca`, `criancas`, `desenho`, `desenhos`, `animacao`, `animacoes`, `cartoon`, `cartoons`, `infantis`. Ao vivo também aceita canais cujo nome contém `discovery kids`, `gloob`, `cartoon`, `nick`, `disney`, `boomerang`, `baby`, `tooncast`, `zoomoo`.
   - Adulto nunca aparece (mesmo com a senha liberada).
   - A aba `Listas` some.
   - `Trocar perfil` pede a senha, se o controle parental tiver senha.
3. Com senha criada, `Gerenciar perfis` pede a senha (senão a criança desmarca o próprio perfil infantil).
4. Senha guardada em `parental.json` na pasta principal, embaralhada (hash simples com sal fixo; não é criptografia).

## Não-objetivos
Recuperar senha esquecida; escolher categorias à mão; senha por perfil; classificação etária do TMDB; bloquear a escolha de perfil na tela "Quem está assistindo?".

## Anti-objetivos
- Conteúdo adulto aparecer em qualquer lugar com bloqueio ativo ou em perfil infantil.
- Senha visível em texto (campo com `obscureText`).
- Liberação valer depois de trocar de perfil ou reabrir o app.

## Restrições
Flutter 3.50, Riverpod 3.5, sem pacotes novos. Perfis antigos sem o campo = não infantis. Arquivo antigo sem `parental.json` = desligado.

## Abordagens
- **Escolhida:** filtrar na fonte — um provider de canais filtrados e o catálogo de VOD filtrado; telas leem a versão filtrada. Um ponto de verdade, difícil vazar.
- Descartada: esconder em cada tela — muitos pontos (busca, número, favoritos, destaque), fácil esquecer um.
- Descartada: pedir senha ao abrir a categoria — o nome e as capas continuariam visíveis.

## Deixado para quem constrói
Hash exato, layout do cartão e do diálogo de senha, nomes internos.
