# Manual — gerar builds e atualizar a TV Box

Os scripts ficam na raiz do projeto (`C:\dev\bbox`) e rodam no **WSL (Ubuntu)**.
Eles chamam o Flutter e o `adb` do Windows, então não é preciso instalar nada
no Ubuntu além do que já existe.

```bash
cd /mnt/c/dev/bbox
```

## 1. Antes de uma versão nova

1. Suba a versão em **dois lugares** (um teste confere que estão iguais):
   - `pubspec.yaml` → `version: 1.2.0+3`
     - `1.2.0` é a versão que aparece para as pessoas;
     - o número depois do `+` é o **código** — tem que ser **maior** que o da
       versão instalada na TV, senão o Android recusa a atualização.
   - `lib/features/lists/lists_screen.dart` → `const kAppVersion = '1.2.0';`
2. Rode os testes: `./run.sh test`

## 2. Gerar os builds — `./gerar_builds.sh`

```bash
./gerar_builds.sh                  # Windows, TV Box e celular
./gerar_builds.sh tvbox            # só a TV Box
./gerar_builds.sh windows celular  # escolha quais
```

Os arquivos ficam em `C:\dev\bbox\plataformas` (fora do git), com a versão no nome:

```
plataformas\
  windows\   Borgertflix-1.2.0-windows.zip      zip para copiar/enviar
             Borgertflix-1.2.0\Borgertflix.exe    mesma coisa já descompactada
  tvbox\     Borgertflix-1.2.0-tvbox.apk        32 bits (armeabi-v7a): Falcon Prime e TV Box comuns
  celular\   Borgertflix-1.2.0-celular.apk      64 bits (arm64-v8a): celulares e TV Box mais novas
```

- Versões antigas continuam na pasta (o nome muda a cada versão).
- O script para se a versão do `pubspec.yaml` e a do Sobre forem diferentes.
- Leva uns 4–5 minutos para as três plataformas.

**Windows:** descompacte o zip em qualquer pasta e abra `Borgertflix.exe`.

**Celular:** copie o APK para o celular e abra (o Android pede para permitir
"instalar apps desconhecidos" na primeira vez).

## 3. Atualizar a Falcon Prime — `./atualizar_falcon.sh`

```bash
./atualizar_falcon.sh            # instala o APK mais novo de plataformas\tvbox
./atualizar_falcon.sh --build    # gera o APK da TV Box antes e já instala
./atualizar_falcon.sh --ip 192.168.1.20   # se souber o IP
```

O que ele faz:
1. Conecta na Falcon pelo ADB de rede. O IP muda com o DHCP: o script lembra o
   último (`plataformas\.falcon_ip`) e, se não responder, procura na rede
   `192.168.1.x` o aparelho "Falcon Prime" (~20 s).
2. Instala **por cima** (`adb install -r`): listas, perfis, favoritos e
   histórico continuam.
3. Mostra a versão antes → depois e abre o app na TV.

Erros comuns:
- *"não achei a Falcon Prime"* — TV desligada, em outra rede, ou a depuração
  ADB foi desligada (Configurações → Opções do desenvolvedor → Depuração ADB).
  Na primeira conexão de um computador novo a TV pede para **permitir** a depuração.
- *"a TV já tem uma versão mais nova"* — suba o número depois do `+`.
- *"assinado com outra chave"* — o APK não foi gerado com a chave de release
  (veja abaixo). Não desinstale à toa: desinstalar apaga os dados do app na TV.

## 4. Chave de assinatura (importante)

- Chave: `C:\dev\bbox-keys\borgert-release.jks` · senhas em
  `C:\dev\bbox\android\key.properties` (cópia em `C:\dev\bbox-keys\key.properties.bak`).
- Nenhum dos dois vai para o git. **Guarde um backup da pasta `C:\dev\bbox-keys`.**
  Sem ela, novos APKs não instalam por cima dos já instalados.
- Sem o `key.properties` o build sai com a chave de debug; o
  `gerar_builds.sh` avisa e pergunta antes.

## Resumo do dia a dia

```bash
# 1. subir versão (pubspec.yaml + kAppVersion)  2. testar
./run.sh test
# 3. gerar tudo
./gerar_builds.sh
# 4. atualizar a TV
./atualizar_falcon.sh
```
