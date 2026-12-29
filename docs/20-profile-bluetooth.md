# Per-profile Bluetooth authorization (Paulo / Cláudia / Convidado)

Status: **car-validated 2026-12-12** on the owner's IONIQ 5 Gen5W
(`260128`). Bluetooth pairing and Android Auto are restricted to the phone
belonging to the active car profile.

## Native mechanism: `vbtd` already stores pairings per profile

The factory Bluetooth daemon (`vbtd`, Broadcom BSA) keeps one device store
per car profile:

```
/app/data/vbt/0/VBTDevices.json   # guest profile
/app/data/vbt/1/VBTDevices.json   # profile 1
/app/data/vbt/2/VBTDevices.json   # profile 2
```

Each file contains:

- `"User Profile Driver ID"` — the profile it belongs to (`0`, `1`, `2`).
- `"Paired Device List"` — per device: `Device Address`, `Device Name`,
  `Link Key`, and `"is Blocked"`.
- `"Auto Connect Priority List"` — the order in which paired phones are
  tried.
- `"Last Connected Device"`.

The live file is `/app/data/vbt/VBTDevices.json`; `vbtd` swaps it when the
car profile changes. This is the mechanism behind the native behaviour “each
profile remembers its own phones”.

The same driver ID is exposed on the session bus:

```sh
dbus-send --session --print-reply \
  --dest=org.bluez.Adapter.Adapter.v2_0_lge1 \
  /lge1 org.bluez.Adapter.Adapter.v2_0.GetUserProfileDriverId
# method return ... int32 1
```

The user-profile service itself is `com.lge.hkmc.tms.userprofile`
(`UserProfileManager`, object `/pcs`), with signal-only interfaces under
`com.lge.car.profilemanager.*`. It does **not** offer a public
“connect this phone” method; authorization is done through the `vbtd`
device/adapter D-Bus methods below.

## Mapping used on this car

| Driver ID | Profile | Authorized phone | Blocked phone |
|---|---|---|---|
| `1` | Paulo | OnePlus 8T | Pixel 8a |
| `2` | Cláudia | Pixel 8a | OnePlus 8T |
| `0` | Convidado | none of the personal phones | OnePlus 8T + Pixel 8a |

Real Bluetooth addresses and Android Auto/WPP serials are **not stored in
this repository**. They live on the unit in
`/rw_data/aa/profile-bt.conf`; `scripts/aa/profile-bt.conf.sample` documents
the format. The persistent `VBTDevices.json` files (with the `is Blocked`
flags set) are backed up in `/rw_data/aa/backup/`.

## Enforcement script

`scripts/aa/aa-profile-bt.sh`:

1. Reads `GetUserProfileDriverId()`.
2. For profile `1` or `2`: unblocks the allowed device, sets it first in
   `setAutoConnectPriorityListAttribute`, blocks and disconnects the other
   phone (`setBlockedAttribute`,
   `setBlockHfpConnectionAttribute`, `setBlockAvConnectionAttribute`,
   `DisconnectSPP`, `Disconnect`).
3. For profile `0`: blocks both personal phones.
4. Writes the allowed AA/WPP serial to `/run/aa_allowed_serial` (`none` for
   the guest profile).
5. Remembers the last driver ID in `/run/aa_profile_driver_id` and logs to
   `/rw_data/aa/profile-bt.log`.

It runs:

- on every `aa-on.sh` start (`--force`);
- from `aa-watch.sh` every 4 s (no-op when the profile and device state are
  already correct).

## AA/WPP guard

The `aa_spp_bridge_ap` binary (source in `scripts/aa/aa_spp_bridge_ap.c`)
adds two protections:

- It ignores SPP opens and WPP frames while a TCP `:5277` (`:149D`) session
  is already established. A second SPP open used to trigger a fresh
  `WifiVersionRequest`/`WifiStartRequest` and made the active phone drop and
  reconnect (the “AA falls every few seconds” symptom).
- It rejects a `WifiVersionResponse` whose serial does not match
  `/run/aa_allowed_serial`, so the non-active profile's phone cannot start
  an AA session even if it reaches the SPP tap.

`carplay_max_sta=1` in `/rw_data/wifi/config.conf` keeps the AP to a single
station, which also prevents two phones from fighting over the AP.

## Configuration

On the unit:

```sh
cp /rw_data/aa/profile-bt.conf.sample /rw_data/aa/profile-bt.conf
vi /rw_data/aa/profile-bt.conf
```

```sh
# profile 1
PAULO_MAC="AA:BB:CC:DD:EE:01"
PAULO_SERIAL="SERIAL1"
# profile 2
CLAUDIA_MAC="AA:BB:CC:DD:EE:02"
CLAUDIA_SERIAL="SERIAL2"
```

`PAULO_SERIAL`/`CLAUDIA_SERIAL` are the values in the phone's
`WifiVersionResponse`; the bridge logs them in `/rw_data/aa/aa_spp.log` when
it rejects a device.

## Checking

```sh
/rw_data/aa/bin/aa-profile-bt.sh --status
/rw_data/aa/bin/aa-status.sh        # includes the profile block
tail -20 /rw_data/aa/profile-bt.log
```

Expected on profile 1:

```
driver_id=1 (1=profile A, 2=profile B, 0=guest)
allowed_serial=...
profile1 (AA:BB:...): connected=yes blocked=no
profile2 (CC:DD:...): connected=no  blocked=yes
```

## Limitations

- The car profile is selected **manually** in the head unit; the car does not
  infer the driver from the phone. Enforcement happens within one watchdog
  tick (~4 s) after the switch.
- A blocked phone stays paired (so it can be re-enabled from the UI); it just
  cannot connect or auto-connect.
- The guest profile only blocks the two personal phones. It still allows
  other devices paired to the guest profile.
- The AP is limited to one station (`max_sta=1`), but it is not MAC
  allowlisted: an unauthorized phone may still take the single AP slot. The
  WPP serial check stops it from starting AA, but the slot is not reserved.
- The WPP serial is phone-specific. Replacing a phone requires updating
  `profile-bt.conf`.

## Rollback

```sh
# stop enforcing
rm -f /rw_data/aa/profile-bt.conf
# and/or disable the watchdog hook:
# remove the aa-profile-bt.sh call from /rw_data/aa/bin/aa-watch.sh
```

The original `VBTDevices.json` files are in `/rw_data/aa/backup/`; restore a
profile file over `/app/data/vbt/<id>/VBTDevices.json` and reboot to return
to the previous device lists.

## 2026-12-17 — switching profile drops the active AA session

- `aa-profile-bt.sh` calls `aa-on.sh --prep` when `changed=1` (after
  blocking/disconnecting the previous phone, writing the new allowed serial
  and allowing/connecting the new phone) so the previous phone's active AA
  TCP/Wi-Fi session is closed.  `aa-on.sh` calls `aa-profile-bt.sh --force`
  with `AA_NO_SESSION_RESET=1` from `register_spp` to avoid recursion.
- `aa-on.sh --prep` restarts relay/bridge (closing the old TCP session) and
  keeps the AP up.  The keepalive PID in `keepalive.pid` is the background
  subshell (`$!`), not the main shell (`$$`), so `--prep` does not kill an
  in-progress `aa-on.sh --boot`.
- Tested 2026-12-16 19:11:44 UTC: switching profile 2 -> 1 logged
  `profile changed: resetting AA transport...`, stopped relay/bridge and
  expelled the previous phone.  The new profile's phone was not present;
  its entry remains to test.

## 2026-12-29 — per-profile phone enforcement removed (manual AA selection)

The owner moved to a Galaxy S24 Ultra and wants to choose the Android Auto
phone manually on the phone itself. The per-profile enforcement is disabled
for now:
- `aa-on.sh` and `aa-watch.sh` no longer call `aa-profile-bt.sh`; the script is
  left in `/rw_data/aa/bin` for later but is non-executable.
- `/run/aa_allowed_serial` is removed; `aa_spp_bridge_ap` allows any phone
  serial (the serial gate only exists while that file is written).
- `aa-profile-bt.sh` no longer blocks/disconnects the Pixel or connects a
  chosen phone; all paired devices (OnePlus 8T, Pixel 8a, S24 Ultra) are
  unblocked via `vbtd`.
- `AutoConnectable` remains false (the car does not page phones); the phone
  selected by the user initiates AA. Car profiles (Paulo/Cláudia/Guest) are
  untouched and the `profile-bt.conf` mapping stays local for later.
