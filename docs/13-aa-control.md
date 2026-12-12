# 13 — Controlo opt-in do AA (boot + AP)

Objectivo: arrancar o wireless AA com o carro, sem depender de passos
manuais. O perfil validado é **AP**: o carro sobe `IONIQ5-CarPlay` em
`10.10.0.1` (ch149/5745), o relay ouve `5277`, o core em `5278`, e o telemóvel
junta-se ao AP e arranca o AA.

## Boot

- `aa-boot.service` está enabled e é **inerte sem** `/rw_data/aa/boot_aa`.
- Com o marker, corre `aa-on.sh --boot`: instala o `vbtd` patchado se preciso,
  arranca relay/bridge, abre 5277 e **sobe o AP automaticamente**.
- `AA_WATCHDOG_SECONDS=0` por defeito no boot: o AP **não cai sozinho**. Para
  um teste com auto-retorno, define `AA_WATCHDOG_SECONDS=300` no ambiente do
  serviço; o watchdog só regressa a cliente se não houver `accept from`.

## Comandos

```sh
rw_data/aa/bin/aa-status.sh
rw_data/aa/bin/aa-on.sh          # manual: stack + AP (watchdog off)
rw_data/aa/bin/aa-on.sh --boot   # boot: stack + AP (watchdog off via env)
rw_data/aa/bin/aa-off.sh         # AP off/cliente, helpers parados, vbtd stock
rw_data/aa/bin/aa-off.sh --restore-lib
rw_data/aa/bin/aa-tile-remove.sh # remove o tile AA do menu e restaura o QML
```

`aa-http` é o cliente HTTP mínimo (o carro não tem `wget`/`curl`):
`POST /carplay/start`, `POST /mode?value=client`, `GET /status`.

## Tile removido

O tile AA do menu principal foi retirado a pedido do owner; o backup do QML
está em `/rw_data/tweaks/QHMI_HomeScreenMain_Advanced.before-aatile.qml` e o
componente em `AaTile.removed.qml`. Com AP-on por defeito, o tile deixa de ser
necessário. Para voltar a usar, recuperar o ficheiro do histórico do repo.

## pull-all

Marker `pull_all` no stick → `scripts/usb/pull-all.sh` cria um tar por
partição em `pull-all-out/` (read-only, exclui media/mapas).

## Applied 2026-12-12

- `/rw_data/aa/boot_aa` present; `aa-boot.service` enabled; `aa-boot.sh` now
  runs `aa-on.sh --boot` (AP on boot, watchdog 0). The car was left in client
  mode; the AP will start on the next boot. To return to IOT, use the UI
  “Desligar AP” or `aa-off.sh`.
- The AA menu tile was removed and the QML restored; 0 `AaTile` references.
- The HUD test shim is installed as a runtime bind mount (transparent when
  `/run/om_hud_own` is absent); it resets on reboot.
