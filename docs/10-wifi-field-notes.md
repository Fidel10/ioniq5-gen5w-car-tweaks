# Wi-Fi field notes — the traps that cost us a day

Status: **car-observed** on a 2021 IONIQ 5 Gen5W (EU `260128`,
kernel `4.1.27-abl`, BCM4359 FullMAC). These are the mistakes that made
the AP fail repeatedly, and the order that works. Read this before
touching the AP.

## 0. Verify the daemon build before any AP test

The old binary uses the **ConnMan tether** and ignores `ap-up.sh`. Its log
is unmistakable:

```
CarPlay AP failed: Error setting wifi SSID:
Method "SetProperty" ... net.connman.Technology doesn't exist
technologies after tether failure: /net/connman/technology/cellular
app_info=1
```

The AP-capable build logs instead:

```
AP: starting wpa_supplicant AP mode (... MHz, no ConnMan)
```

Check before touching anything:

```sh
md5sum /rw_data/wifi/wifi_daemon        # must be the AP-capable build
systemctl list-timers --all --no-pager | grep -E 'revert|recover'
```

Stop and reset every `*-revert`/`recover` transient unit; a rollback can
put the old binary back without anyone noticing. If the log says
ConnMan, the test is meaningless: the binary is old.

**Do not `cat > wifi_daemon` while it is running**: Linux returns
`Text file busy` (ETXTBSY) and the md5 stays old. Write to
`wifi_daemon.new`, then `mv -f wifi_daemon.new wifi_daemon` (the running
process keeps the old inode) and `systemctl restart wifi-daemon`.

## 9. Confirmed on 2026-12-01: the 2.4 GHz AP beacons

- SSID `IONIQ5-CarPlay` was visible from ~10 m (kitchen) on **2.4 GHz
  channel 6 / 2437 MHz**.
- Working combination: daemon build `ed8d5fb3…` (AP-capable, not the old
  ConnMan tether), `ap-up.sh` with `killall` + `/proc` (no `pkill`),
  `iw dev wlan0 set type __ap` while down, full vendor AP config and `-O`.
- The 1-minute test AP **stayed up**: the client revert did not complete
  and SSH stayed down. Recover with the card's **Desligar AP** or a head
  unit reboot; the config is `mode=client` on disk.

## 10. 5 GHz confirmation plan (needs a 149-capable phone)

Not yet confirmed on this car **after** the `killall` fix. The previous
5745 MHz attempt failed before that fix, with the client supplicant still
holding the driver (`Could not configure driver mode`). The AP firmware
only beacons **149,153,157,161,165**; a phone whose 5 GHz list stops at
108 cannot see it.

To confirm:

1. Use a phone that lists **149 or 165** in its 5 GHz scan.
2. Set `carplay_band=5` and `carplay_channel=149` in
   `/rw_data/wifi/config.conf`.
3. Start the AP (or `ap-test-5g.sh`): expect `AP-ENABLED`, `iw dev wlan0
   info` = `type AP` and `channel 149` (5745 MHz), AP address
   `10.10.0.1`.
4. Connect the phone to `IONIQ5-CarPlay` / the configured psk; it should
   get `10.10.0.x`. No NAT/internet by design.

If it still fails, read `ap.log` for the exact stage:
`Could not configure driver mode` (supplicant owner), `Bad Channel`
(firmware table), or `Failed to start AP functionality` (channel/config).

The Omada EAP653 (EU) cannot host this test: its 5 GHz
`radioSetting5g.channelRange` is **5180–5700** (ch36–140) and has **no
5745/149**. Only the car's vendor firmware beacons 149–165; use the car
AP (or an AP with UNII-3) to test a phone.

## 1. The client supplicant must be dead before the AP starts

Symptom in `wpa_supplicant.log`:

```
nl80211: Could not configure driver mode
wlan0: Failed to initialize driver interface
Failed to add interface wlan0
```

Cause: the **client** `wpa_supplicant` is still alive and owns `wlan0`.
The AP supplicant cannot switch the driver mode.

Pitfall: **the Debian busybox-static we ship has no `pkill`**
(`/rw_data/wifi/bin/busybox pkill` → `pkill: applet not found`). A kill
line based on it silently does nothing. The vendor busybox also lacks it.
Use `killall` plus a `/proc` sweep:

```sh
killall wpa_supplicant 2>/dev/null
for p in /proc/[0-9]*; do
    [ -r "$p/cmdline" ] || continue
    tr '\0' ' ' < "$p/cmdline" 2>/dev/null | grep -q wpa_supplicant &&
        kill -9 "${p#/proc/}" 2>/dev/null
done
sleep 1
pidof wpa_supplicant   # must be empty
```

Do not trust a pid file alone: the daemon/OEM can restart the station
instance between the kill and the AP launch.

## 2. 5 GHz: the firmware has no ch36–48 for AP

The FullMAC AP channel table is **1–13 + 149,153,157,161,165**.
`wl chanspec 36/20` → `Bad Channel`; `iw`/wpa_supplicant then fail with
`Failed to start AP functionality`. There is no ch36–48 for beaconing,
even though the car can **associate as a client** to an AP beacons there
(the client only follows the AP, it does not need IR).

The sequence that beacons on ch149:

```sh
killall wpa_supplicant
ip link set wlan0 down
wl -i wlan0 country PT                 # vendor country is a real lever
wl -i wlan0 chanspec 149/20            # while DOWN
iw dev wlan0 set type __ap             # while DOWN; "wl ap 1" does nothing
ip link set wlan0 up
ip addr add 10.10.0.1/24 dev wlan0     # address BEFORE the supplicant
wpa_supplicant -Dnl80211 -iwlan0 -c ap.conf -O/var/run/wpa_supplicant_ap
```

- `wl ap 1` is a **no-op** (the type stays managed). Do not use it.
- The address goes on **before** the supplicant; doing it afterwards was
  one of the failures.
- The regdomain (`iw reg get` = `country 00`) is **not** the blocker for
  a primed ch149 AP; the vendor chanspec makes the firmware beacon. The
  CRDA stand-in (`regd`) is rejected with `SET_REG EINVAL` on 4.1 and is
  not required for this.

## 3. Use the full vendor AP config, not a minimal one

A minimal `network={ ssid, psk, mode=2, frequency }` is not enough for
the vendor supplicant. Mirror the vendor block:

```ini
ctrl_interface=/var/run/wpa_supplicant_ap
ctrl_interface_group=0
update_config=0
ap_scan=2
beacon_int=100
max_num_sta=2
app_info=0
carplay_name="<NAME>"
carplay_id="..."          # omit the line entirely if empty
manufacturer="Hyundai"
model_name="<MODEL>"
model_number="260128"
device_name="<NAME>"
network={
    ssid="<SSID>"
    mode=2
    frequency=2437        # or 5745 for ch149
    key_mgmt=WPA-PSK
    proto=RSN
    pairwise=CCMP
    group=CCMP
    psk="<PSK>"
    auth_alg=OPEN
    ignore_broadcast_ssid=0
}
```

- An **empty `carplay_id=` is a parser error** that kills the whole
  config; omit the key.
- Launch with `-O` (override the control interface for every interface);
  without it a recreated `wlan0` loses the socket.
- `-P` is not written on the foreground path; use `$!` if a pid file is
  needed.
- 5 GHz uses `-Dnl80211`; 2.4 GHz can use `-Dnl80211,wext`.
- The `ap_scan=2` warning is expected; it is not the failure.
- Do **not** use ConnMan tethering: this vendor build answers
  `Method "SetProperty" ... doesn't exist` once its wifi technology is
  disabled.

## 4. Readiness: prove the AP, do not trust a summary

Accept either `AP-ENABLED` **or** `iw dev wlan0 info` showing
`type AP` **and** the SSID. `ap_active` from a status JSON is not proof;
the UI can say "Ligado" while the interface is `managed`.

## 5. Phones and channels

The head unit's AP is 149–165 only. Phones whose 5 GHz scan list stops at
**108** (common in some EU/market configurations) will never see it.
Check the phone first. If it lacks 149, the only usable AP is
**2.4 GHz channel 6**. Do not spend another day on 5 GHz for that phone.

## 6. Testing without stranding the car

- `systemctl restart wifi-daemon` kills the service cgroup, including
  dropbear/SSH. Never do it in the foreground of a store script that
  needs to report back.
- Schedule the whole test in a transient unit, outside that cgroup:

  ```sh
  systemd-run --unit=ap-test --on-active=2 /bin/sh /tmp/ap-test-run.sh
  ```

  The run script should restart the daemon, start the AP, log
  `iw`/`ip`/`ap.log`, hold ~4 min, then `POST /mode?value=client` and
  restart the daemon.
- Keep `recover` (v3) and `reboot-headunit` on the PEN. A real
  `systemctl reboot`/`reboot -f` is needed when the daemon is wedged in
  an apply; a power cycle of the car does not always reboot the head
  unit.

## 7. Client addressing

The car has **no DHCP client**. The static address must match the SSID's
VLAN. A leftover AP address such as `10.10.0.1` makes "has an IP" true
and the daemon skips the configured address; flush any address that is
not `static_ip` before applying the profile.

## 8. One-line preflight

```sh
pidof wpa_supplicant || echo "no station owner (good)"
iw dev wlan0 info | grep -E 'ssid|type'
ip -4 addr show wlan0 | grep inet
grep -E '^carplay_(band|channel|ssid|psk|hidden|id)=' /rw_data/wifi/config.conf
```
