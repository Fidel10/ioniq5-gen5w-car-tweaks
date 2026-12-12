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

## Perfis e Bluetooth

`aa-profile-bt.sh` (chamado no `aa-on.sh` e a cada 4 s pelo `aa-watch.sh`)
autoriza só o telemóvel do perfil ativo:

```sh
/rw_data/aa/bin/aa-profile-bt.sh --status
/rw_data/aa/bin/aa-profile-bt.sh --force
```

O mapa telemóvel↔perfil fica em `/rw_data/aa/profile-bt.conf` (fora do git;
sample em `scripts/aa/profile-bt.conf.sample`). Detalhes e limitações em
[`docs/20-profile-bluetooth.md`](20-profile-bluetooth.md).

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
- The HUD test shim was installed as a runtime bind mount; LocalPaperAI has
  since disabled `libhudshim` by default (`f3dd1ff2`) because the
  micommanager restart cascade breaks the rear camera. Do not re-enable it;
  the HUD path now uses direct `0x63E` + `F2` frames.
- **Recurring boot failure fixed in repo (`81406fa`)**: `aa-boot.service` had
  a systemd ordering cycle with `wifi-daemon.service` (`After=multi-user.target`)
  and was deleted from every boot transaction. The unit now declares
  `After=multi-user.target ...`; `aa-on.sh` waits for the vbtd D-Bus adapter,
  starts a ListenSPP/bridge keepalive, retries the cold-boot 5 GHz AP and
  re-applies the `:5277` firewall. **Redeploy `aa-boot.service` and
  `aa-on.sh`, then reboot to validate.**
- Repos watched: bRANC9/hkg_SCOURGE, nickles-lee/hkg_SCOURGE,
  LocalPaperAI/ioniq6-carplay (now `addioCable-HyundaiCarplay`),
  LocalPaperAI/hey-ioniq, rastalr/gen5w-wireless-aa, cohaolain/ndg,
  willemcvu/egmp-aa-ev-feat, Open-HMG/projection-ev-routing, f-io/LIVI,
  JaredReabow/ioniq-5-Reverse-Engineering, MurzzZ/gen5w_l-s5w_l.
