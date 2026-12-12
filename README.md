# IONIQ 5 Gen5W — car-specific WiFi, battery, climate and Home Assistant tweaks

[![License: AGPL-3.0-only](https://img.shields.io/badge/License-AGPL--3.0--only-blue.svg)](LICENSE)
[![Upstream: SCOURGE](https://img.shields.io/badge/upstream-nickles--lee%2Fhkg__SCOURGE-informational.svg)](https://github.com/nickles-lee/hkg_SCOURGE)

A **curated, car-specific derivative** of
[SCOURGE](https://github.com/nickles-lee/hkg_SCOURGE): it documents and
shares the work done on one 2021 IONIQ 5 Gen5W head unit (European `260128`
firmware, `5w.master.fumo.75`). It is not a fork of the upstream history and
not a replacement for it.

> **Origin — start here.** Everything below builds on
> **[nickles-lee/hkg_SCOURGE](https://github.com/nickles-lee/hkg_SCOURGE)**:
> the packages, build system, payloads and runbooks come from there. Read
> the upstream README, `docs/06-run-stuff.md` and `docs/07-packages.md`
> before using anything in this repository. This repository only adds the
> car-specific WiFi, battery, climate and Home Assistant work on top; see
> [`NOTICE`](NOTICE) for the full attribution and [`FORK.md`](FORK.md) if
> you want to publish your own derivative.

This is **not** a jailbreak guide, **not** a firmware image, and **not** a
copy of the OEM rootfs. It contains documentation, first-party reference
code, scripts and Home Assistant examples. Read
[`NOTICE`](NOTICE) and the upstream project first.

> **Status honesty.** Every item below is marked as car-validated,
> offline-validated or WIP. The owner's car is a single vehicle; your
> firmware, trim, APs and network will differ.
>
> **Security.** Do not post secrets, logs or personal data in issues. Report
> security problems privately as described in [`SECURITY.md`](SECURITY.md).

---

## Screenshots

Captured on the car with `weston-screenshooter` and downscaled to 1280x480.
Owner SSID, IP addresses, the SSH command, the timezone setting and the
profile avatar are blurred; metadata was stripped. See
[`docs/images/README.md`](docs/images/README.md) for the capture and
redaction method. The renders include the OEM theme and icons, which remain
the property of their owners.

![WiFi page](docs/images/wifi-page.png)

*WiFi summary tab: SSID, IP addresses and SSH command blurred.*

![Battery page](docs/images/battery-page.png)

*Battery page: SoC, minimum cell temperature, signed drive/regen gauge,
charging, heater/V2L and the status footer.*

![Tweaks page](docs/images/tweaks-page.png)

*Tweaks page after the layout fixes; the timezone is blurred.*

![Home tiles](docs/images/home-tiles.png)

*Home screen with the Charge Port, Bateria and Clima tiles; Clima shows INT
(driver set) and EXT (ambient) inside the standard tile square.*

## What this repository is

- **Documentation** of the problems, diagnosis and fixes:
  - [WiFi: WPA2/WPA3 handshake failure, static IP, single-owner daemon,
    5 GHz client/AP, UI, fast reconnect](docs/01-wifi.md)
  - [Battery page, I-CAN signals, gauge, charging, V2L and limitations](docs/02-battery.md)
  - [Charge Port button → Home Assistant webhook → smart plug](docs/03-home-assistant.md)
  - [Interior/exterior temperature tile](docs/04-climate.md)
  - [Sensor/state catalogue and what is not available](docs/05-sensors.md)
  - [Android Auto findings: the factory stack is present](docs/06-aa.md)
  - [Per-profile Bluetooth and AA authorization (Paulo/Cláudia/Convidado)](docs/20-profile-bluetooth.md)
  - [Install, backup and rollback notes](docs/07-install.md)
  - [Prior art: reviews of related Gen5W AA and VM research](docs/08-prior-art.md)
  - [EV routing in Google Maps: what exists and the plan for our car](docs/19-ev-routing.md)
  - [Slow UI: measure processes, memory and QML caches](docs/09-performance.md)
  - [Wi-Fi field notes: the traps that cost us a day](docs/10-wifi-field-notes.md)
- **Reference code** (first-party files, sanitised):
  - `reference/qml/` — `WifiPage.qml`, `BatteryPage.qml`, `ClimateTile.qml`,
    `TweaksPage.qml`
  - `reference/daemon/` — `wifi_daemon.c`, `battery_daemon.c`
  - `reference/systemd/` — service units
- **Scripts and examples**:
  - `scripts/install-wifi-ui.sh`, `scripts/wifi-always-on.sh`
  - `scripts/wifi-5g.sh`, `scripts/wifi-ap-on.sh`, `scripts/wifi-ap-off.sh`
  - `scripts/install-wifi-page.sh`, `scripts/install-battery-page.sh`
  - `scripts/add-climate-tile.py`
  - `scripts/install-door-hook.sh`, `scripts/install-ui-fixes.sh`
  - `scripts/rw-data-inventory.sh` (read-only disk inventory)
  - `scripts/system-inventory.sh` (read-only process/UI snapshot)
  - `scripts/home-assistant/charge-door.yaml`
  - `scripts/config/wifi.txt.sample`

Everything is **sanitised**: owner SSIDs, PSKs, LAN IPs, MACs, webhook IDs, HA
tokens and entity IDs are placeholders. Replace them with your own values.
The only literal credentials are the upstream product default account
(`car`/`electric`), which is a documented factory default, not a secret —
change it on your unit. The code is a reference to drop into the upstream
package layout; it is not a standalone build.

---

## Status matrix

| Area | State | Notes |
|---|---|---|
| WiFi UI (tabs, scan, Ping, Log) | **Car-validated** | New page installed; tabs visible; Ping/Log/Redes working |
| WiFi daemon (single owner, static IP, boot_off=0) | **Car-validated** | `wpa_state=COMPLETED`, internet, SSH; no ConnMan WiFi |
| WiFi fast reconnect + BSSID pin | **Car-validated** | retry 15 s, boot grace 20 s, `scan_ssid=1`, pin to the stronger AP |
| Scan with BSSID/freq + IP presets | **Car-validated** | `/scan` tested; join-with-IP exercised end-to-end on a second (5 GHz) SSID |
| 5 GHz client (dedicated SSID, same VLAN) | **Car-validated** | 5200 MHz, same static IP, 117–195 Mbit/s vs 65–72 on 2.4 GHz |
| 5 GHz AP mode | **Car-validated (2.4 + 5 GHz ch149)** | 2.4 GHz ch6 and 5 GHz ch149 (5745 MHz); phone 780 Mbps / `10.10.0.22`; AP stop resets the interface to station (ap-down). Re-validated 2026-12-01 end-to-end after the ConnMan-off daemon fix: `AP-ENABLED`, endpoint written, phone joined, **Desligar AP** clean and client back on IOT/50.228 |
| Battery page + gauge + instant power | **Car-validated** | negative regen, peak/regen, capacity, charge/V2L, conditioning/winter |
| Battery daemon + charge-door hook | **Car-validated** | `/chargedoor` tests, hook fired, HA webhooks triggered |
| Charge Port → HA → plug | **Car-validated** | webhook + automation + physical plug confirmed |
| Climate tile (INT/EXT) | **Car-validated (visual)** | driver set temp + exterior; no measured cabin sensor |
| Sensor catalogue | **Car-observed / derived** | names/IDs from the owner's firmware; not every bit layout validated |
| Android Auto | **Working on our car (2026-12-11, wireless, AP mode); boot autostart fixed in repo** | The rastalr profile (liblinux patch → core `:5278`, relay `:5277`, WPP via the vbtd tap) ran a full session: phone joined `IONIQ5-CarPlay`, relay accepted `10.10.0.45`, TLS until AP off. The recurring no-AA-after-power-cycle was a **systemd ordering cycle** in `aa-boot.service` plus a cold-boot vbtd race; fixed in `81406fa` (`After=multi-user.target`, D-Bus wait, ListenSPP keepalive, AP retry). Redeploy + reboot pending. See `docs/16`. |
| HUD TBT | **Root cause found; demo updated, car test pending** | Cluster worked, windshield HUD stayed blank because the first demo omitted the **`F2` maneuver list on ISO-TP `0x6E7`** and **`0x63E`** turn distance; the HUD ignores the cluster `0x4CC` arrow. Updated `scripts/aa/hud_demo.c` sends `F0`/`F4 00`/`F2`, `0x63E`, `0x640`, `0x4E8` and `F1`, with 310 ms ISO-TP pacing. No `libhudshim`/micommanager restart (that caused the camera failure); see `docs/17`. |
| EV routing in Google Maps | **Available via NDG `ev-model`; adaptation pending** | NDG (GPL-3.0) injects a `VehicleEnergyModel` (sensor 23) into `AppProjection`; its validated `libreceiver-lib` sha256 `124796e1…` **matches our car**. SoC/arrival % works on-car on the Inster; our car and the charge curve are untested. `willemcvu/egmp-aa-ev-feat` is on-car proven but US `260507`/NEMESIS and unlicensed; `Open-HMG/projection-ev-routing` is AGPL, untested, US builds. See `docs/19`. |

---

## The short version of what was needed

1. **Root and own the head unit** with the upstream SCOURGE tooling. All
   work was done on the owner's car, parked, with backups and rollback.
2. **WiFi**: the OEM ConnMan/supplicant stack fought our link. The car must
   own `wlan0` (`connmanctl disable wifi`, stop the OEM supervisor, run our
   own `wpa_supplicant -O`), use a **WPA2-PSK** SSID (a WPA2/WPA3 mixed SSID
   stalled in `4WAY_HANDSHAKE`), and apply a **static IPv4 address** because
   there is no DHCP client in the payload. Boot starts with the radio on
   (`boot_off=0`), the watchdog retries every 15 s, and the driver is pinned
   to the AP with the best signal at the parking spot. A dedicated **5 GHz
   SSID on the same VLAN** kept the same static address and gave ~2–3× the
   throughput of 2.4 GHz; the AP mode is also 5 GHz (`carplay_band=5`,
   channel 149, 5745 MHz).
3. **Battery**: one of the head unit's CAN interfaces (`can0`/`can1`,
   depending on enumeration; this car used `can1`) is I-CAN. `0x2FC` gives
   SoC and the
   **minimum** cell temperature; `0x326` gives cable/charging state. The
   useful heater number is `pwrInstantHeat + pwrInstantBattery` (kW), not
   `heatBatteryPercent`. A new page adds a signed drive/regen gauge,
   charging/target/time, capacity, low-SOC, V2L and conditioning/winter.
4. **Home Assistant**: the Charge Port tile calls
   `/chargedoor/toggle`; the battery daemon confirms the command in
   `door_finish()` and POSTs to two HA webhooks. HA turns a smart plug on/off.
   The car stores only webhook URLs (no HA token), and the webhooks are
   protected by their unguessable IDs.
5. **Climate tile**: `INT` is the driver's set temperature
   (`appClimateModel.levelDriver`), `EXT` is the ambient temperature
   (`ambienTemp`). The car does not expose a measured cabin temperature.
6. **AA**: the factory stack is present (`CAndroidAutoInterface`,
   `DeviceManager`, `RfcommManager`, AA SPP UUID) and its hashes match the
   referenced research build. Wired and wireless AA sessions are still
   unvalidated; wireless needs SPP/AP/cold-start work with rollback. The
   radio supports AP+STA (BCM4359, `wl apsta=1`).

---

## Quick start

1. Read [`docs/07-install.md`](docs/07-install.md).
2. Start from a rooted head unit with the upstream SCOURGE packages.
3. Replace every placeholder (`<YOUR_SSID>`, `192.168.1.x`, `<HA_IP>`,
   `switch.your_plug`, webhook IDs, BSSIDs).
4. Build and install the daemon/UI with your own tooling, keeping backups.
5. Test one change at a time; keep a USB pen with rollback scripts.

---

## Attribution and licence

This work is based on **SCOURGE** by
[nickles-lee](https://github.com/nickles-lee/hkg_SCOURGE) and the SCOURGE
contributors. The upstream project, its packages, runbooks and tests made
this possible. See [`NOTICE`](NOTICE) and [`FORK.md`](FORK.md).

The VM/security research of
[JaredReabow/ioniq-5-Reverse-Engineering](https://github.com/JaredReabow/ioniq-5-Reverse-Engineering)
and the Gen5W AA notes of
[MurzzZ/gen5w_l-s5w_l](https://github.com/MurzzZ/gen5w_l-s5w_l) were used as
prior art; see [`docs/06-aa.md`](docs/06-aa.md) and
[`docs/08-prior-art.md`](docs/08-prior-art.md).

Licensed under **AGPL-3.0-only**; see [`LICENSE`](LICENSE). The `LICENSE`
file keeps the upstream "or any later version" preamble; [`NOTICE`](NOTICE)
explains why this derivative is distributed under version 3 only.

No firmware images, OEM binaries, OEM-derived dumps, personal data or
secrets are included. The upstream product default account is not treated
as a secret; change it on your unit.
