# 12 — AA wireless no carro: o que ficou provado (2026-12-05)

**Estado:** transporte Bluetooth + WPP **provados em carro**; falta o **TCP/TLS 5288**.

## O que funciona

1. **SDP/servidor do vendor:** `ListenSPP` no objecto
   `org.bluez.Adapter.Adapter.v2_0_lge1`, path `/lge1`,
   interface `org.bluez.Adapter.Adapter.v2_0`:
   ```sh
   dbus-send --session --dest=org.bluez.Adapter.Adapter.v2_0_lge1 \
     /lge1 org.bluez.Adapter.Adapter.v2_0.ListenSPP \
     string:"4DE17A00-52CB-11E6-BDF4-0800200C9A66" string:"Android Auto"
   ```
   O vendor publica o record e abre o RFCOMM num canal **escolhido por ele**
   (no nosso carro, **canal 3**; o canal 8 do shim era recusado com `DM`).

2. **O telemóvel vê o AA:** SDP `SERVICE_SEARCH_ATTR_REQ` → resposta com
   `Android Auto` + `PROTOCOL_RFCOMM`; diala o canal 3; o carro responde **UA**
   (`RFCOMM port opened`) e cria o objecto D-Bus
   `/dev_<MAC>/serial_4de17a00…` com `status=connected`.

3. **WPP:** com o tap no `vbtd` (patch `cave.s`, sha stock `55e21d07…` →
   `7be16555…`), o RX chega a `/run/iap2bt/rx`; o `UIPC_Ioctl(RX_READY=8)`
   é o que faz o BSA entregar os dados. O telemóvel envia
   `WifiStartResponse` (id 7), `WifiInfoRequest` (id 2) e `WifiConnectStatus`
   (id 6).
   - Framing observado: **o length NÃO conta o message id** (`00 00 00 02` =
     InfoRequest vazio).
   - Responder com `WifiInfoResponse` (id 3, numeração "guide") pelo TX do tap
     faz o telemóvel **entrar no AP** (`10.10.0.15/.22/.45`) e **arrancar o AA**.

4. **Resultado visível:** notificação “A ligar ao Android Auto” e, no fim,
   página vermelha de erro — porque `10.10.0.1:5288` **não tem listener**.

## Cadeia do vendor (liblinux-head-unit.so)

- `CAndroidAutoMain::setWifiConnectionInfo(path, WifiInfo)`
  → `DeviceManager::setWifiConnectionInfo(wifiInfo)`
  → `DeviceManager::startBluetoothConnection(path)`
  → `RfcommManager::start(path)`
  → `BluetoothConnection::startReadingMessages(path)`
  (abre o path `O_RDONLY`/`O_WRONLY`, arranca a thread de leitura).
- No `StartResponse`: `DeviceManager::sendStartWifiResponse` →
  `DeviceManager::startTcpConnection(path)`.
- `startTcpConnection` **cria o `TcpServer` na hora** (`new 0x118`,
  `TcpServer::TcpServer(callback)`, guardado em `DeviceManager+0x30`) e chama
  `TcpServer::start(ip, port)` → bind ao **5288**, TLS com os certificados do
  firmware (`Android-Auto-Developer` + CA Google).
- Pré-condições: `mWifiService` (`DeviceManager+0x79`) = 1, `DeviceInfo`
  encontrado por `getDeviceInfoWithRfcommSocketPath(path)`, e o
  `RfcommManager` com o `WifiInfo` preenchido.

## Porque o vendor não arranca sozinho

- `PersistenceInterface::GetSupportWirelessAA()` (e `CP`/`Wireless`) são
  **stubs `xor eax,eax; ret`** no `vbtd-51`: devolvem sempre **0**. O
  `ProjectionDeviceStateManager` nunca considera o AA como wireless.
- `SetProjectionConnectionState(addr, type, wire, status)`:
  - `status=3` guarda `address` e `wire=1`;
  - `type` ficou **0** nos testes (não chega para o vendor tratar a sessão).
- Serviço D-Bus do `AppProjection`:
  `com.lge.hkmc.avn.appprojection` (`/com/lge/hkmc/avn/appprojection`).
  `goToPPScreen` responde; `askPPBTAddress`, `ANDAUTO_CONNECT_REQ` e
  `askDetectUSB` devolvem `0`.
  Os métodos `RegisterRequest`/`BluetoothRequest`/`BluetoothResponse`
  (`a(ii)`) **não são invocáveis externamente**: um cliente libdbus com a
  assinatura correta recebe sempre
  `UnknownMethod ... (signature 'a(ii)')`.

## Artefactos usados

- Tap: `vbtd-51` patchado `7be16555…` (cave de 817 B) por **bind-mount** de
  `/tmp/vbtd-51.tap`; FIFOs `/run/iap2bt/{rx,tx}`; labels SMACK copiados do
  stock (`execute=App::bluetooth`, `access=_`).
- Responder WPP: frames de 1028 B (`u16 ch, u16 len, 1024 payload`) escritos
  em `/run/iap2bt/tx`; o canal UIPC observado foi **11**.
- `libaa_bootstrap.so` (backport do SPP record) sha `a8bc0c94…` — usado antes
  de se perceber que o `ListenSPP` do vendor é o caminho certo.
- Cliente `btreq` (libdbus) para `a(ii)` — serviu para provar que os métodos
  não são invocáveis.
- Backups de pareamentos: `vbt-pre-aa-*.tar.gz` (2 dispositivos).

## Próximo gate

1. **Injeção no `AppProjection`** (ptrace/gdb ou shim) para chamar
   `setWifiConnectionInfo(path, WifiInfo)` / `startTcpConnection(path)` com o
   **socket path RFCOMM** e o `WifiInfo` corretos; se abrir o 5288, o AA
   completa com o stack nativo.
2. **Servidor TLS nosso** no 5288 com os certificados do firmware (mais
   pesado: sessão, vídeo, áudio, touch).
3. Perceber o enum `ProjectionType` / a flag `SupportWirelessAA` para o
   vendor tratar a sessão sem injeção.

## Resolved by the same-unit reference (2026-12-09)

`rastalr/gen5w-wireless-aa` (same 2024 IONIQ 5 Gen5W, AGPL-3.0) reports a
validated wireless AA session and resolves the gate above:

- the stock core's `TcpServer` is started on **`0.0.0.0:5278`** by patching
  `liblinux-head-unit.so` (base SHA `110481…`, which **matches our car**);
- `aa_relay` listens on **`:5277`** and connects on accept to `:5278`;
- the phone gets `<AP>:5277` in the WPP response, does the plaintext version
  exchange and then TLS (core is TLS client, phone is TLS server);
- WPP uses the same `vbtd` SPP tap (`7be16555…`) + `aa_spp_bridge`;
- the AP there is `10.42.0.1` ch36; ours is `10.10.0.1` ch149, so the relay
  and WPP port must be re-pointed, not the rest.

Update 2026-12-10: the reference now has a reproducible **connectable**
`vbtd` tap (`459d9147…` = `7be16555…` + 6 bytes at `0x6ff5fd`) and documents
its AppProjection hook/hashes. Our `AppProjection` SHA
(`8f0096bc…`) and stock `vbtd-51` (`55e21d07…`) match the project, so the
same build inputs apply; only the stock binaries need to be pulled from the
car before building.

## NDG (Inster) — independent working AA by RAM-only injection

`cohaolain/ndg` (Inster, 260128) reports a working wireless AA session with a
different mechanism from rastalr:

- a guarded **ptrace injector** loads `ndg_aa_native.so` into `AppProjection`
  (no liblinux patch on disk); it cold-starts the factory receiver;
- the WPP `WifiVersionResponse` returned **-8** because the HU sent
  `CHANNELS_5GHZ_ONLY` with no channel list; NDG appends field 4 = `[5745]`
  to the HU→phone frame and the phone answers **status 0**;
- the vbtd SPP tap feeds a **PTY** into `DeviceManager::startBluetoothConnection`;
  the factory `TcpServer :5288` opens;
- it runs its own DHCP (busybox `udhcpd`), and **holds `:5288` for 180 s**
  after the phone closes RFCOMM, because the hand-over to Wi-Fi happens after
  SPP drops; closing early was their bug;
- a RAM-only DPI patch (200/160/240) changes the AA layout size.

This confirms the same transport chain we documented and gives a second,
RAM-only path. NDG was relicensed on 2026-12-10 as **GPL-3.0-or-later** (old
clone `aba3f100` is obsolete; current HEAD `9878095b`); code reuse is possible
under GPLv3, but check compatibility with our AGPL-3.0 first. Also useful: its `features/ui-pages-port/README`
documents the Settings-tile + bind-mounted grid + `Loader` pattern for adding
pages without restarting AppHomeScreen.

## Field integration pitfalls (rastalr, 2026-12-11)

The reference now documents three stacked failures that mimic one AA bug; check
them in this order:

1. **SDP/AA record after vbtd is up.** `ListenSPP` from an `LD_PRELOAD`
   constructor is lost when vbtd finishes initialising; re-issue it from an
   external keepalive on every vbtd PID change (our `aa-ap-toggle.sh` already
   does this after boot).
2. **The firewall must accept TCP 5277 from the AP subnet.** Stock `INPUT` is
   `DROP`; the phone can join the AP and say "Connected via Android Auto"
   while no TCP session reaches the relay. The core on `127.0.0.1:5278` needs
   no inbound rule. Our `scripts/aa/aa-fw-5277.sh` adds an `AA_RELAY_5277`
   chain (only `10.10.0.0/24 -> tcp/5277`) and `aa-ap-toggle.sh on` calls it.
3. **A black screen is usually the UI, not AA.** `AppHomeScreen` can crash on a
   null QML engine and Weston can abort on a pixman assert; transport can be
   fully up. Check `pidof AppHomeScreen`, Weston and surface `4010` first.

Also from the same field report:

- **Do not use a full `ApplicationLauncher` restart for install/restore.** It
  has blacked the 360 camera on stock cars that have one; **our car has no 360
  camera, so that specific symptom does not apply**, but a targeted
  **AppProjection-only restart (app ID 110)** is still the safer, less invasive
  path (it keeps AppCamera/AppHomeScreen/Weston alive). If the car has a normal
  rear camera, confirm it still works after the trial. Surface `4010` is the
  playerengine/GStreamer identity; do not invent a replacement.
- **Install the patched vbtd as a real file at `/tmp/vbtd`** (copy → chsmack →
  atomic mv), not as a bind mount over `/app/bin/vbtd-51`: the systemd service
  has a private mount namespace and may not see the bind mount.
- **The validated `liblinux-head-unit.so` is MD5 `9236fb6e…` (659456 bytes);
  the current source tree does not reproduce it bit-for-bit.** Our local build
  `0b30f9aa…` is a new build and must be validated on the car; do not present
  it as the validated artifact.
- **Do not combine the rastalr lib patch with a native injector (NDG/MurzzZ).**
  Two APs on `wlan0` and the patched `vbtd`/lib make the byte-guarded hooks
  refuse by design.
