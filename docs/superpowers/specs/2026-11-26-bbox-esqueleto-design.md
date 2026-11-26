# Bbox — esqueleto (primeira fatia) — design

Aprovado em 2026-11-26.

## Intenção
App de IPTV próprio, chamado **Bbox**, com identidade própria. É um player: toca as listas do próprio usuário. Começa pelo Windows e chega a celular, TV Box e Android TV com o mesmo código. Referência funcional: `docs/estudo-saimotv.md` (estudo do Saimo TV; nada de código deles é reutilizado).

## Objetivos desta fatia
- Adicionar uma lista M3U por link ou arquivo.
- Tela "Ao vivo": categorias e canais (logo, nome, número).
- Player em tela cheia: ↑/↓ e PgUp/PgDn trocam canal, `L` mostra a lista, `F`/F11 alterna tela cheia, Esc volta.
- Lembrar a lista e o último canal.
- Uso completo com teclado, mouse e controle remoto (foco sempre visível).
- Compila para Windows e Android (celular, TV Box e Android TV com `leanback` e banner).

## Fora desta fatia
EPG, VOD, Xtream, perfis, controle parental, conta e sincronização, Connect, rádios, eventos, multi tela.

## Anti-objetivos
- Nenhuma lista, canal ou endpoint de terceiros embutido. Nada de marca, URLs ou assets do Saimo.
- Navegação que só funcione com mouse.

## Abordagem
Flutter + `media_kit` (mpv), escolha já decidida. Alternativa considerada: Rust + egui, como o Saimo, descartada por não atender TV e celular.

Escolhas técnicas (minhas):
- Estado: **Riverpod**. Bloc daria mais cerimônia sem ganho neste tamanho.
- Persistência: **JSON em arquivos** no diretório de suporte do app (`path_provider`).
- Rede: `http`. Seleção de arquivo: `file_picker`.
- Foco por controle remoto: widgets `Focus`/`FocusTraversalGroup` nativos, com um componente de item focável único que desenha o destaque.

## Identidade inicial
- Tema escuro, destaque azul elétrico `#2F6BFF`, logo em texto "bbox".
- Tudo centralizado em `lib/app/theme.dart` e `lib/app/brand.dart`.
- Identificador: `com.bbox.app` (provisório; trocar se houver domínio).

## Local
`C:\dev\bbox` (o build Windows precisa rodar no Windows).

## Estrutura proposta
```
lib/
  main.dart                 init media_kit, ProviderScope
  app/  brand.dart theme.dart router (navegação simples por Navigator)
  core/ m3u_parser.dart     parser puro e testado
        storage.dart        leitura/escrita JSON
  features/
    onboarding/             tela de adicionar lista
    live/                   categorias + canais
    player/                 player + overlay
  widgets/focusable_tile.dart
test/  m3u_parser_test.dart, storage_test.dart
```

## Deixado para quem constrói
Detalhes visuais finos, mensagens de erro e cache de logos.
