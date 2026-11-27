# Bbox — Perfis — design curto

Aprovado em 2026-11-26 (conversa). Execução: modo direto, uma revisão final.

## Intenção
Separar o **Continuar assistindo** (e o resto do que é pessoal) de cada pessoa da casa. Perfil Kids e código de 4 dígitos ficam para depois.

## Decidido
- **Por perfil:** progresso/Continuar assistindo, favoritos de filmes e séries, favoritos e recentes de canais, último canal, versão preferida por título.
- **Compartilhado:** listas de canais e de filmes, guia, cache do TMDB.
- **"Quem está assistindo?"** ao abrir o app quando houver 2+ perfis; cartões grandes navegáveis pelo controle. Com 1 perfil: não aparece, tudo como hoje.
- **Perfil:** nome + avatar entre 12 desenhos do próprio app (ícones em círculos coloridos; sem arte de fora). Até 10 perfis.
- **Gerenciar** (botão na tela de perfis e item na aba Listas): criar, renomear, trocar avatar, apagar (com confirmação; nunca o último).
- **Trocar:** avatar no canto da barra de abas volta para "Quem está assistindo?" (só aparece com 2+ perfis).
- **Quem já usa:** os dados atuais viram o perfil "Principal", sem perder nada.

## Não-objetivos
Perfil Kids, código/PIN, sincronização, estatísticas, foto de avatar.

## Abordagens
- **Escolhida:** pasta por perfil com os mesmos arquivos de hoje; compartilhados ficam na pasta principal. Código e testes atuais continuam; só muda a pasta.
- Descartadas: um arquivo com todos os perfis; marcar o perfil dentro dos arquivos atuais — ambas reescreveriam histórico e favoritos.

## Decisões minhas
- O perfil "Principal" usa a própria pasta principal (sem migração de arquivos: zero risco para quem já usa). Os outros usam `profiles/<id>/`.
- Apagar um perfil apaga só os arquivos pessoais dele.
- Trocar de perfil grava antes o progresso pendente do perfil atual.
- Cada estado pessoal grava no armazenamento do perfil de onde veio (nunca no do perfil novo).
