# Modo magro para testar o AA (2026-12-19)

Objetivo: testar se as quedas/solucos do AA são causados por **carga/logging
do carro** — DLT (1 MB/10 s), `aa-watch` (loop 2 s, snapshots, resets de 15 s,
telemetria 10 s, `aa-profile` 4 s), keepalive do `aa-on.sh` (5 s) e, opcional,
a navegação nativa `AppNavi` (~23% CPU) — sem recolher mais logs que dizem
sempre o mesmo (`PingNotResponse`/`session-drop`).

O que fica **ligado**: `wifi_daemon`/AP `IONIQ5-AA`, `aa_relay`,
`aa_spp_bridge_ap`, `AppProjection`, `vbtd`, telefone/AA, `aa-boot`.
O que é **parado**: `aa-watch.service` (disabled), `dlt-system`/`dlt-receive`
e `dlt-convert`, `auditd` (syscall logging), a **offline trace do DLT**
(`OfflineTraceFileSize/MaxSize = 0` em `/rw_data/dlt/dlt.conf`; o daemon
`dlt.service` fica vivo porque `AppProjection`/`AppNavi`/`AppHome` dependem
dele), loop keepalive (`/rw_data/aa/keepalive.pid`), shim EV (`boot_ev`
removido; EV fica off), opcionalmente `AppNavi` com `SIGSTOP`. O marcador `/rw_data/aa/lean` faz o `aa-on.sh` saltar o keepalive
também em `--boot`/`--prep`; `aa-lean.sh off` remove-o.
Nota: a raiz está `ro`; o `aa-lean.sh` faz `remount,rw /`, `systemctl stop` +
`disable`, `sync` e volta a `ro` (o `disable --now` falhava).

## Uso (no carro, root, AP/AA já no ar)

```sh
/rw_data/aa/bin/aa-lean.sh on --freeze-nav   # ou sem --freeze-nav
/rw_data/aa/bin/aa-lean.sh status
```

`--freeze-nav` congela o `AppNavi` (navegação nativa/cluster) — usa só o Maps
via AA. É reversível com `SIGCONT`. Se precisares da navegação nativa, não uses
a flag.

## Teste

1. EV off, `aa-lean.sh on`, telefone **fora do USB do carro**, só Maps via AA
   (sem navegação nativa se usaste `--freeze-nav`).
2. Mesma autoestrada; anota os primeiros 20 min (quedas) e os soluços.
3. Não reinicies o carro a meio; se reiniciares, o `aa-boot` volta a subir o
   keepalive (o `aa-watch`/DLT continuam disabled); corre `aa-lean.sh on`
   outra vez.
4. Se ficar estável → o problema era carga/logging/logging-watchdog/nav;
   repor um de cada vez (DLT, `aa-watch`, keepalive, `AppNavi`) para saber
   qual. Se continuar a cair → é o stack AA/AP/telefone; repor logs e olhar
   `PingNotResponse`/`aa_relay`/`AppProjection`/`bcmdhd`.

## Repor

```sh
/rw_data/aa/bin/aa-lean.sh off
```

Reativa os serviços guardados em `/rw_data/aa/lean.state`, faz `SIGCONT` ao
`AppNavi` se estiver congelado e corre `aa-on.sh --prep` (relay/bridge/
keepalive/ListenSPP; o AP fica). O EV fica off até decisão; `boot_ev` não é
reposto.

## Notas

- O DLT pode ser usado pelo sistema LG/OTA; para o teste fica parado e
  `lean.sh off` volta a ativá-lo. Se o carro estranhar sem DLT, repõe logo.
- O `aa-lean.sh` não altera o AP nem o telefone; corre-o com o AA já ligado.
- Logs: `/rw_data/aa/lean.log`, estado `/rw_data/aa/lean.state`.
