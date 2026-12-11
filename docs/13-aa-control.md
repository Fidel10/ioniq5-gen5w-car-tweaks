# 13 — Controlo opt-in do AA (boot unit + USB)

Objectivo: poder armar/desarmar o AA wireless **sem** deixar nada a forçar AA
no dia a dia. O mecanismo é **opt-in por marker**: sem
`/rw_data/aa/boot_aa`, nada corre.

## Instalação (uma vez, no carro)

```sh
sh scripts/aa/install-aa-control.sh
```

Instala:
- `/rw_data/aa/bin/aa-ap-toggle.sh`
- `/rw_data/aa/bin/aa-boot.sh`
- `/etc/systemd/system/aa-boot.service` (enabled; **inerte** sem o marker)

Remover tudo:
```sh
sh scripts/aa/install-aa-control.sh --remove
```

## Comandos

```sh
rw_data/aa/bin/aa-ap-toggle.sh on      # arma AA no boot, ListenSPP + AP
rw_data/aa/bin/aa-ap-toggle.sh off     # desarma, StopListenSPP, volta a cliente (IOT)
rw_data/aa/bin/aa-ap-toggle.sh status  # modo, IP, SSID, SSH, marker, 5288
```

`on` faz:
1. cria `/rw_data/aa/boot_aa`;
2. pede ao daemon `mode=carplay` (AP `IONIQ5-CarPlay`, ch149);
3. abre **TCP 5277** para a sub-rede do AP (`aa-fw-5277.sh`);
4. chama `ListenSPP` para o UUID do AA.

`off` faz:
1. remove o marker;
2. `StopListenSPP`;
3. pede `mode=client` (volta à IOT) e fecha as regras 5277;
4. se existir um tap antigo, corre `aa-tap-down.sh`.

## USB (sem SSH)

No root do stick, copiar `scripts/aa/usb/payload.sh` e **um** marker:
- `aa_enable_ap` — arma AA + AP;
- `aa_disable_ap` — desarma e volta a cliente;
- `aa_status` — só lê o estado.

O resultado fica em `aa_result.txt` no stick. O runner de USB do carro
(tweaks/SINON) executa o `payload.sh` como root.

## SSH no AP

O dropbear está em `0.0.0.0:2222` e o firewall aceita 2222 no `wlan0`.
Com o AP ligado, de um cliente do AP:

```sh
ssh car@10.10.0.1 -p 2222
```

## Vigilância de repos

Foi criada uma automação diária (09:00, Europe/Lisbon) que consulta:
`bRANC9/hkg_SCOURGE`, `nickles-lee/hkg_SCOURGE`,
`LocalPaperAI/ioniq6-carplay`, `f-io/LIVI`,
`NecktiedHummingbird/ioniq-5-Reverse-Engineering`,
`MurzzZ/gen5w_l-s5w_l`. Só avisa quando o HEAD muda.

## Estado actual

O marker **não existe**: o carro está stock e **não anuncia AA**. O unit
`aa-boot` pode estar instalado mas não faz nada até `aa-ap-toggle.sh on`.

## pull-all (snapshot read-only para USB)

Marker `pull_all` no stick → `scripts/usb/pull-all.sh` (instalado em
`/rw_data/aa/bin/pull-all.sh`) cria **um tar por partição montada** em
`pull-all-out/`, com manifest, tamanhos e sha256. Exclui media, `navi_data`,
`mnt-backup`, `lost+found` e cores; não escreve nada no carro. Para análise
offline ou backup antes de experiências.

## Repos vigiados

A automação diária (09:00) consulta: `bRANC9/hkg_SCOURGE`,
`nickles-lee/hkg_SCOURGE`, `LocalPaperAI/ioniq6-carplay`,
`rastalr/gen5w-wireless-aa`, `cohaolain/ndg`, `f-io/LIVI`,
`NecktiedHummingbird/ioniq-5-Reverse-Engineering`, `MurzzZ/gen5w_l-s5w_l`.

## AA on/off/status (AP mode)

Installed helpers in `/rw_data/aa/bin`:

```sh
aa-on.sh                 # patched lib/vbtd + relay + bridge + 5277 + AP + 5 min watchdog
aa-on.sh --boot          # same, but only if /rw_data/aa/boot_aa exists
aa-off.sh                # stop helpers, firewall off, client mode, stock vbtd
aa-off.sh --restore-lib  # also restore the stock liblinux-head-unit.so
aa-status.sh             # mode/IP/lib/vbtd/pids/listeners/firewall/marker
```

`aa-http` is the tiny HTTP client used because the car has no `wget`/`curl`;
it talks to the wifi daemon on `127.0.0.1:8090` (`POST /carplay/start`,
`POST /mode?value=client`).

The optional watchdog is `AA_WATCHDOG_SECONDS`; manual `aa-on.sh` leaves it at 0, `--boot` uses 300 s and only returns to client if no `accept from` appears. Boot opt-in: `touch /rw_data/aa/boot_aa` and reboot; `aa-boot.service` is
already enabled and will run `aa-on.sh --boot`. Remove the marker to disable.
Do not enable it while you need IOT/SSH: AP mode owns `wlan0`.

## Main-menu AA tile

`reference/qml/AaTile.qml` is a 306×249 main-menu tile with a Canvas
Android-Auto steering-wheel mark and no label. It polls
`http://127.0.0.1:8090/status`; tapping toggles
`POST /carplay/start` / `POST /mode?value=client`. It is installed in
`/app/share/AppHomeScreen/qml_eco3.0/component/AaTile.qml` and inserted into
the first page of `QHMI_HomeScreenMain_Advanced.qml` at `firstEmptySlot(4)`
(backup: `/rw_data/tweaks/QHMI_HomeScreenMain_Advanced.before-aatile.qml`).

The tile only toggles AP. For the relay/bridge/patched vbtd to be ready
without starting AP, `aa-boot.service` runs `aa-on.sh --prep` at boot when
`/rw_data/aa/boot_aa` exists. The tile then starts AP on demand.
