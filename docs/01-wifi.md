# WiFi: WPA2/WPA3 handshake, static IP, single-owner daemon and fast reconnect

Status: **car-validated** on a 2021 IONIQ 5 Gen5W (EU `260128`,
`5w.master.fumo.75`), including joining a second SSID (5 GHz) with a new
static profile. All IPs/SSIDs below are examples; replace them.

## TL;DR — 5 GHz on this car

- The radio supports 5 GHz in client and AP mode. A dedicated 5 GHz SSID
  (`band=2` in Omada, VLAN 20, WPA2-PSK) connected at **5200 MHz** with the
  **same static IP** and **~2–3× the throughput** of 2.4 GHz.
- The car has **no DHCP client** in the payload: every network needs a
  matching `static_ip` / `static_gw` / `static_mask` in
  `/rw_data/wifi/config.conf`.
- The USB `/import` path accepts `ssid`, `psk` and `carplay_*`, but **not**
  `static_ip`. A 5 GHz import therefore keeps the old address — if it is
  from another subnet the car associates but gets no usable IP.
- `POST /client/join?ssid=…&psk=…&ip=…&gw=…&mask=…` is the supported way:
  it saves the profile and applies the static address.
- AP mode works on **both bands**: 2.4 GHz channel 6 and 5 GHz **channel
  149 (5745 MHz)**, the only 5 GHz AP channels this firmware beacons.
  Confirmed with a phone at **780 Mbps / 10.10.0.22**; see
  [AP mode](#ap-mode-5-ghz-hot-spot). Starting it drops the client link
  and SSH.

## Symptoms

- The car associated to the home SSID but never obtained an address.
- `wpa_cli status` stayed in `wpa_state=4WAY_HANDSHAKE` (or repeatedly
  `SCANNING`) while the AP showed the client as connected.
- The OEM WiFi stack (ConnMan + `supplicantmanager`) fought our link:
  disconnects, power-save latency, routes rewritten, and unreliable SSH.
- After a reboot the radio was sometimes off and needed a manual toggle.
- When it did connect, it could take a minute or more, especially when
  coming home with a weak signal.

## Root causes

1. **Mixed WPA2/WPA3 (SAE) security.** The main SSID was configured as
   WPA2/WPA3 mixed with PMF. The head unit's supplicant stalled in the
   4-way handshake. A pure **WPA2-PSK/AES** SSID on an isolated IoT VLAN
   (a placeholder `<IOT_SSID>`, not the mixed main SSID) connected
   immediately. Confirm the SSID settings in the controller: `versionPsk`
   (2 = WPA2, 4 = SAE/mixed) and `pmfMode`.
2. **Two managers.** The OEM ConnMan and its supervisor wanted to own
   `wlan0`; our daemon also wanted it. The fix is single ownership, not
   more retries: disable ConnMan WiFi, stop the OEM supervisor, run our
   own `wpa_supplicant -O`, and apply addressing ourselves.
3. **No DHCP client in the payload.** The head unit has no `udhcpc` /
   `dhcpcd`. The daemon must apply a **static IPv4 address, mask and
   gateway**. Joining a new network therefore needs the subnet too.
4. **No default route.** If the interface already had an address but no
   default route, only the local subnet worked (`ping gateway` OK,
   everything else failed). The watchdog must ensure the route, not only
   the address.
5. **Two APs, one SSID.** The scan list has one row per **BSSID**, not per
   SSID. Marking rows by SSID makes both APs look "connected". The car is
   associated to exactly one BSSID. Pin the BSSID with the best signal at
   the parking spot if the controller's AP lock is not enough.
6. **Signal.** A parked car at -79 dBm will always associate more slowly
   than one at -60 dBm. Rain and AP placement matter. No software trick
   fixes weak RF.

## What the working design does

### Single owner

- `connmanctl disable wifi`
- stop `supplicantmanager.service` and `supplicantmanager.path`
- run `wpa_supplicant` with our control socket (`-O`) and no ConnMan DBus
- keep power save off (`iw dev wlan0 set power_save off`)
- re-add the firewall rules for SSH, the daemon HTTP port and ICMP on
  every watchdog cycle (OEM rules do not survive reboots)
- cap `daemon.log`, `wpa_supplicant.log` and `ssh.log` at **1 MiB** each,
  truncating in place (the systemd unit, wpa_supplicant and dropbear keep
  their descriptors open; a rename would leak the space on the 1.2 GB
  `/rw_data` partition)

> **Never enable ConnMan WiFi after setup.** Do **not** run
> `connmanctl enable wifi` and do **not** set `[WiFi] Enable=true` in
> `/var/lib/connman/settings`. ConnMan then owns `wlan0` with its own
> supplicant; the daemon talks to that instance instead of ours and the
> network is rejected (`client: supplicant rejected the network '…'`).
> The car associates but stays without an IP. Keep `[WiFi] Enable=false`.

Reference: `reference/daemon/wifi_daemon.c`, service unit in
`reference/systemd/wifi-daemon.service`.

### Addressing

- `static_ip`, `static_mask`, `static_gw` live in the daemon config
  (`/rw_data/wifi/config.conf`).
- The daemon applies them after association; there is no DHCP.
- The address must belong to the SSID's VLAN/subnet. If it does not, the
  car associates but has no usable IP — there is no DHCP fallback.
- The route is `default via <static_gw> dev wlan0`.
- If the interface has a stale or wrong address, flush it before applying
  the configured one. Do not skip the route when an address already exists.

### Boot and reconnect

- `boot_off=0`, `wlan_on=1`, `mode=client`: the radio starts on and the
  client mode is applied at boot.
- Watchdog re-apply: **15 s** instead of 65 s when not associated.
- Supplicant boot grace: **20 s** (the OEM stack had 90 s; that was a
  minute of unnecessary waiting on this unit).
- `scan_ssid=1` is set for every network; harmless for visible SSIDs and
  required for hidden ones.
- Optional BSSID pin: `client_bssid=<AP BSSID>` in the config. This avoids
  scanning the weaker AP and roaming. Clear it when the car moves or when
  joining another network (the join endpoint clears it).
- Power save stays off; it adds 0.5–2.5 s to every packet on this radio.

### UI

![WiFi page](images/wifi-page.png)

*WiFi summary tab on the car; SSID, IP addresses, the SSH command and the profile avatar are blurred.*

`reference/qml/WifiPage.qml` is a full replacement page:

- Tabs: **WiFi | Redes | Ping | SSH | Log**
- WiFi: compact summary (on/off, SSID, signal + bar, SSH/port), connect /
  disconnect / band buttons.
- Access Point: 5 GHz hot-spot card (state, SSID/psk, band, channel,
  clients, **Ligar/Desligar AP**). Starting it drops the client link/SSH;
  stopping returns to client mode.
- Redes: scan with SSID, security, dBm, percentage, frequency and BSSID
  suffix; only the **current BSSID** is marked "ligado"; tap a network to
  open the password dialog with an on-screen keyboard.
- Join dialog: **LAN 1.x**, **IoT 2.x**, **Atual** presets. The selected
  address/gateway is sent to `/client/join` and applied by the daemon; the
  BSSID pin is cleared for the new network. The page preselects the 2.x
  preset for the SSID set in the optional `iotSsid` property; leave it empty
  to always start on 1.x. **Car-validated** on a second SSID (5 GHz) in a
  different VLAN: the join applies the new static profile end-to-end.
- Ping: several targets (internet, router, second subnet), raw output.
- Log: full-width console with Daemon/WPA/SSH sources.
- SSH: switch, port, command, USB key import.

The page is installed under
`/app/share/AppHomeScreen/qml_eco3.0/HomeScreen/WifiPage.qml` and needs the
upstream `WifiButton`/`WifiSwitch`/`QText` components. The OEM `Advanced.qml`
only needs the page instance; do not redistribute the OEM file.

### Daemon API

- `GET /status` — connection, IP, signal, SSH, scan/join state.
- `GET /scan` — networks with `ssid`, `bssid`, `freq`, `signal`, `security`.
- `POST /wlan?on=0|1` — radio.
- `POST /client/connect`, `/client/disconnect`.
- `POST /client/band?value=2.4|5` — band preference (BSSID placeholders in
  the reference code; set your own AP BSSIDs).
- `POST /client/join?ssid=…&psk=…[&ip=…&gw=…&mask=…]` — join and apply the
  static profile. This is the only join path that persists `static_ip`.
- `POST /mode?value=client|carplay|off` — switch mode directly.
- `POST /carplay/start` / `POST /carplay/stop` — AP (wpa_supplicant + udhcpd).
- `POST /store/run?name=…` — run a script from the PEN `store/` directory.
- `GET /ping?host=…` — 2-packet ping from the car.
- `GET /logs?source=daemon|wpa|ssh` — live console.

## 5 GHz: controller side (Omada) and measured result

### What changed

A second SSID was added on the same VLAN 20 as the working 2.4 GHz IoT
network. Same subnet, same static IP, only the band changed.

| | IoT 2.4 GHz | Dedicated 5 GHz |
|---|---|---|
| Controller `band` | `1` | `2` |
| Frequency seen by the car | 2462 MHz | **5200 MHz** (ch 36) |
| Live signal | −68…−72 dBm | −73…−76 dBm |
| `tx bitrate` on the car | 65–72 Mbit/s | **117–195 Mbit/s** |
| IP / gateway | `192.168.2.228/24`, `192.168.2.1` | same (VLAN 20) |

The 5 GHz link is a few dB weaker at the parking spot but still ~2–3×
faster on this radio. The car stayed reachable on the same address, so SSH
and the page did not need any change.

### `band` values (measured, not guessed)

Omada controller **6.3.0.112** uses:

| `band` | Meaning |
|---|---|
| `1` | 2.4 GHz only |
| `2` | 5 GHz only |
| `3` | 2.4 + 5 GHz |

This was confirmed from the car, not from the UI label: `band=1` produced
2462 MHz, `band=2` produced 5200 MHz, `band=3` is the existing dual-band
SSID. Do not assume `1` means "the first/5 GHz band".

### Create or change the SSID through the API

The controller exposes `/{omadacId}/api/v2/sites/{site}/setting/wlans/{group}/ssids`
with the session cookie plus a `Csrf-Token` header.

- `POST` creates, `GET` lists, `DELETE /{ssidId}` removes.
- `PUT /{ssidId}` returns `{"errorCode":-1600,"msg":"Unsupported request path."}`.
  To change a field, **delete and recreate** the SSID (same name/VLAN/psk).

Minimal body that worked (WPA2-PSK/AES, 5 GHz, VLAN 20):

```json
{
  "name": "<SSID>",
  "ssidEnable": true,
  "chooseDevices": 1,
  "apGroupNum": 0,
  "apNum": 0,
  "band": 2,
  "guestNetEnable": false,
  "security": 3,
  "broadcast": true,
  "vlanEnable": true,
  "vlanId": 20,
  "portalEnable": false,
  "accessEnable": false,
  "rateLimit": { "downLimitEnable": false, "upLimitEnable": false },
  "ssidRateLimit": { "downLimitEnable": false, "upLimitEnable": false },
  "pskSetting": {
    "versionPsk": 2,
    "encryptionPsk": 3,
    "gikRekeyPskEnable": false,
    "securityKey": "<PSK>"
  },
  "wlanScheduleEnable": false,
  "macFilterEnable": false,
  "rateAndBeaconCtrl": {
    "rate2gCtrlEnable": false,
    "rate5gCtrlEnable": false,
    "manageRateControl2gEnable": false,
    "manageRateControl5gEnable": false
  },
  "enable11r": false,
  "pmfMode": 3,
  "multiCastSetting": {
    "multiCastEnable": true,
    "channelUtil": 100,
    "arpCastEnable": true,
    "ipv6CastEnable": true,
    "filterEnable": false
  },
  "mloEnable": false,
  "hidePwd": false,
  "deviceType": 1
}
```

For a VLAN-tagged SSID also copy the working `vlanSetting` object from an
existing SSID on the same VLAN (`mode: 1`, `customConfig.lanNetworkId`, the
VLAN in `lanNetworkVlanIds` and `bridgeVlan`, plus `currentVlanId`). The
flat `vlanEnable`/`vlanId` alone was not enough on this controller.

`versionPsk: 2` + `encryptionPsk: 3` is WPA2-PSK/AES; `pmfMode: 3` disables
PMF. Mixed WPA2/WPA3 (`versionPsk: 4`) is what stalled the car's supplicant
in the first place — do not use it here.

### Prove it is really on 5 GHz before touching the car

```sh
# on the head unit
iw dev wlan0 scan 2>/dev/null \
  | grep -B8 'SSID: <SSID>' \
  | grep -E '^BSS|freq:|signal:'
```

Expect `freq: 5xxx` (5200 for channel 40, 5745 for channel 149). If the SSID is not in the scan,
the AP has not picked up the WLAN profile yet; wait and rescan. A join
attempt against an SSID that is not yet advertised is what leaves the car
in a "connected, no IP" loop.

## 5 GHz: car side — what is needed to connect

1. **Same VLAN/subnet as the static profile.** The car has no DHCP client,
   so `static_ip` must be valid on the SSID's VLAN. Keeping the 5 GHz SSID
   on VLAN 20 avoided touching the address at all.
2. **Put the profile in `/rw_data/wifi/config.conf`** (source of truth):

   ```ini
   ssid=<SSID>
   psk=<PSK>
   static_ip=192.168.2.228
   static_mask=255.255.255.0
   static_gw=192.168.2.1
   ```

3. **Apply it with `/client/join`.** The UI path is *Redes → tap the SSID →
   password + IP/GW → join*. From a shell (the car has no curl/wget/nc;
   bash `/dev/tcp` works):

   ```sh
   exec 3<>/dev/tcp/127.0.0.1/8090
   printf 'POST /client/join?ssid=%s&psk=%s&ip=%s&gw=%s&mask=%s HTTP/1.0\r\n\r\n' \
     "<SSID>" "<PSK>" "192.168.2.228" "192.168.2.1" "255.255.255.0" >&3
   head -1 <&3
   ```

   The join endpoint saves `ssid`, `psk` and the static address, clears the
   BSSID pin and reconnects.

4. **Verify the link, address and route:**

   ```sh
   iw dev wlan0 link            # SSID + "freq: 5200"
   ip -4 addr show wlan0        # 192.168.2.228/24
   ip route                     # default via 192.168.2.1 dev wlan0
   ping -c2 192.168.2.1
   ping -c2 1.1.1.1
   grep -E '^(ssid|static_ip|static_gw)=' /rw_data/wifi/config.conf
   ```

5. **Persistence.** The join rewrites `config.conf`; boot uses `mode=client`,
   `wlan_on=1`, `boot_off=0`. Reboot keeps the 5 GHz profile.

### The import trap (important)

The USB `/import` parser in `wifi_daemon.c` understands `ssid`, `psk`,
`carplay_*`, `ssh`, `mode`, … but **not `static_ip`**. Importing a 5 GHz
`wifi.txt` therefore leaves the previous static address in place. If the
new SSID is on another subnet, the car associates to the AP but cannot use
the address: "connected, no IP".

### “Connected but no IP” checklist

- `iw dev wlan0 link` shows the 5 GHz SSID, but `ip -4 addr show wlan0` is
  empty or shows an address from the wrong subnet.
- `config.conf` still has the old `static_ip` (the import trap above).
- The SSID is not yet advertised (scan does not list it) and the daemon
  keeps retrying.
- Fix: set the correct `static_ip`/`static_gw` and re-run `/client/join`.

### Recovery scripts on the PEN (`store/`)

In the repo:

| Script | Use |
|---|---|
| `scripts/wifi-5g.sh` | template: join a 5 GHz SSID and apply its static IP/GW |
| `scripts/wifi-ap-on.sh` | start the 5 GHz AP |
| `scripts/wifi-ap-off.sh` | stop the AP and return to client mode |

On this car's PEN, the site-specific helpers are `wifi-status.sh`,
`wifi-5g-iot.sh` (join the 5 GHz SSID with the known address) and
`wifi-iot-static.sh` (back to the 2.4 GHz SSID).

The Scripts page runs them with `/bin/sh`; each script re-executes itself
with `/bin/bash` because it needs `/dev/tcp` to talk to the daemon.

There is **no automatic fallback to the previous SSID**: after a join the
daemon keeps the new profile even if it cannot apply an address. Keep the
page or a script reachable before changing networks.

## AP mode (5 GHz hot-spot)

The WiFi page has an **Access Point** card with the live state, SSID, psk,
band, channel, client count and a **Ligar/Desligar AP** button.

- Start: `POST /carplay/start`; stop: `POST /mode?value=client` (the
  card's *Desligar AP*).
- The daemon runs a **plain AP without ConnMan**:
  - `/rw_data/wifi/ap-up.sh` stops ConnMan/OEM and every supplicant. For
    5 GHz it primes the **vendor chanspec while the interface is down**:
    `wl country PT`, `wl chanspec 149/20`, then `iw dev wlan0 set type
    __ap` (also down; `wl ap 1` is a no-op). It assigns `10.10.0.1/24`
    and only afterwards starts `wpa_supplicant` (`mode=2`,
    `frequency=5745`, full vendor config, `-O`). The *IP-before-supplicant*
    order is what actually beacons on this unit.
  - 2.4 GHz uses channel 6 and skips the vendor prime.
  - `busybox udhcpd` serves `10.10.0.10–50`; `ap-down.sh` kills the AP
    supplicant/udhcpd and flushes the interface.
- **The FullMAC firmware only beacons 5 GHz on 149,153,157,161,165.**
  There is no ch36–48 in its AP channel table (`wl chanspec 36/20` →
  `Bad Channel`); ch36–48 remain usable in **client** mode because there
  the car merely follows an AP that already beacons (it did 5200 MHz on
  the Omada AP). In AP mode those channels fail with
  `Failed to start AP functionality`.
- The regdomain is **not** what makes the AP beacon. On kernel 4.1 the
  CRDA stand-in is rejected (`NL80211_CMD_SET_REG` → `EINVAL`) and
  `iw reg get` may stay `country 00`, yet **ch149 beacons anyway** once
  the vendor chanspec is primed. (Car-observed on a Gen5W, 2026-11-30:
  ch149/5745, `SCOURGE-AA`, `10.42.0.1`, DHCP lease.)
- **Confirmed on this car (2026-12-01):** 2.4 GHz channel 6 and 5 GHz
  channel 149. A phone connected at **780 Mbps**, IP `10.10.0.22`,
  signal −32 dB.
- Do **not** use ConnMan tethering (`connmanctl tether wifi on`): after
  client mode disabled its WiFi technology, this vendor build answers
  `Method "SetProperty" ... doesn't exist` and the AP never starts.
- **Starting the AP disconnects the client link and drops SSH.** The card
  keeps working on screen; *Desligar AP* kills the AP, but the client
  return is handled by `ap-down.sh`, which puts the interface back to
  station type (`ip link down; iw dev wlan0 set type managed; ip link
  up`) before the station supplicant starts. A reboot remains the
  fallback. Keep `wifi-ap-off`/`recover` on the PEN.
- The AP has no NAT to the car's cellular modem (traffic policy): a phone
  can connect and use local services, but there is no internet through it.

## Diagnosing

On the car (SSH):

```sh
wpa_cli -p /var/run/wpa_supplicant -i wlan0 status
wpa_cli -p /var/run/wpa_supplicant -i wlan0 signal
wpa_cli -p /var/run/wpa_supplicant -i wlan0 scan_results
iw dev wlan0 link                       # SSID + freq (5xxx for 5 GHz)
iw dev wlan0 info                       # mode/channel (AP mode too)
ip -4 addr show wlan0
ip route
ping -c2 <gateway>
ping -c2 1.1.1.1
ping -c2 google.com
tail -40 /rw_data/wifi/daemon.log
```

The cap truncates the file in place, so `tail` right after a cap can
temporarily show nothing; retry once the daemon logs again.

On a host (SSH tunnel to the car's localhost API):

```sh
ssh -N -L 18090:127.0.0.1:8090 car@<CAR_IP>
curl http://127.0.0.1:18090/status
curl http://127.0.0.1:18090/scan
```

Notes:

- `iw dev wlan0 link` can print `Not connected` on this driver/firmware even
  while `wpa_cli` reports `COMPLETED` and traffic flows. Trust `wpa_cli`,
  `ip` and real pings.
- `signal` is RSSI in dBm (negative; -79 is weak, -60 is good). The scan
  list may show a few dBm better than the live link.
- If the gateway pings but nothing outside does: missing default route or
  DNS. If `1.1.1.1` works but names do not: DNS. If the second subnet does
  not work: inter-VLAN routing/firewall.

## Tuning at home

- Prefer the AP with the best RSSI at the parking spot; pin its BSSID.
- Keep the controller's AP lock and the BSSID pin consistent.
- **5 GHz is the better default here** when the live signal is about
  −75 dBm or better: this car negotiated 117–195 Mbit/s at −73…−76 dBm,
  versus 65–72 Mbit/s on 2.4 GHz at −68…−72 dBm. Use 2.4 GHz for range or
  when 5 GHz drops below roughly −80 dBm.
- Keep channel 149/5745 clear (the only 5 GHz AP band this
  firmware beacons); the 2.4 GHz fallback is channel 6.
- If both APs are around -80 dBm, a mesh node or AP closer to the car is the
  real fix.
- Keep `boot_off=0` so the car reconnects in the background while it is on.

## Install and rollback

The upstream package (or a pen payload) builds the daemon and copies the
page. Keep backups:

- `/rw_data/wifi/wifi_daemon.before-*`
- `/rw_data/wifi/WifiPage.before-*`
- `/rw_data/wifi/config.conf.before-*`

A daemon restart drops WiFi for a few seconds and cuts SSH; use a local
watchdog that restores the previous daemon if `wpa_state` is not
`COMPLETED` with an IP after ~50 s. The page update only restarts
AppHomeScreen and does not drop WiFi.

Do not expose the daemon's write endpoints (preheat, door, join) to the LAN;
it binds to `127.0.0.1` for a reason.
