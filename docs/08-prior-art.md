# Prior art: reviews of related Gen5W research

Repository:
[JaredReabow/ioniq-5-Reverse-Engineering](https://github.com/JaredReabow/ioniq-5-Reverse-Engineering)

> Update 2026-12-12: the repository is **JaredReabow/ioniq-5-Reverse-Engineering**
> (upstream, 16 stars); `NecktiedHummingbird/...` is an older **fork** (Oct 28,
> last push Nov 3). The review below was made against the fork; upstream now has
> Nov 16 commits (a bRANC9 PR and a public-history privacy rewrite), so refresh
> the review against upstream before relying on it.

The first review covers what `ioniq-5-Reverse-Engineering` added to the
work documented here; the second covers `MurzzZ/gen5w_l-s5w_l`. No code was
copied; the public snapshots have no explicit licence file, so treat them as
reference documentation only.

## What it is

- Research notes and tooling for a 2021 UK IONIQ 5 Gen5W head unit, aimed
  at running the **authentic vendor firmware unmodified in QEMU**.
- It uses the official EU `260128` package as a local analysis input and
  reaches an authentic Home screen in the VM. Navigation/compositing,
  audio, persistence and the full micom/CAN contract are still open.
- A large security register (kernel, ConnMan, oFono, Broadcom BSA, AppFUMO,
  SMACK, AppLauncher), plus a public sanitised snapshot. The 1.6 TB working
  tree, raw diagnostic exports and OEM binaries are not published.

## Useful confirmations

- The installed/owner's unit evidence and the `260128` target match the
  same firmware family used here.
- The AU manual lists **Android Auto/CarPlay as USB-cable** functions;
  wireless support is undocumented. That is a statement about the manual,
  not about the binaries: the hash check in `docs/06-aa.md` shows the AA
  stack is present.
- `vbtd` is Broadcom BSA. Their SDP work is a **security audit** of the SDP
  parser (CVE-2017-0785/13255/13256), not an SDP record/profile dump: no
  SPP record, no RFCOMM channel, no `InterfaceName`.
- ConnMan CVE findings (DHCPv6 DOMAIN_LIST, DHCPv4 underflow) reinforce the
  decision here to avoid ConnMan for the car's WiFi/DHCP. The design uses a
  single-owner supplicant and a static address.
- The serial-console note (root getty on `ttyS2`, gated by a temp file;
  `secure_console=1` removes the tty) is consistent with the warning here
  never to write `secure_console=0` on this platform.
- The AppHomeScreen show-gate analysis and the QEMU/IVI-window-manager work
  are useful if you ever want an offline UI testbed. They are not a
  packaged, standalone VM.

## What it does not add

- No new CAN IDs, DBC, bit layouts, battery/12 V/SOH decodes or vehicle
  signal contract; their own handover says the data-bearing micom/CAN
  contract is still being reconstructed.
- No Android Auto implementation or published AA code from that project;
  its public conclusion about the projection stack is superseded by the
  binary hash check in `docs/06-aa.md`.
- No SPP/AA transport was published there.
- No ready-to-use offline QML test harness (the published VM scripts are
  historical and refer to the private 1.6 TB work tree).

## MurzzZ/gen5w_l-s5w_l

Repository:
[MurzzZ/gen5w_l-s5w_l](https://github.com/MurzzZ/gen5w_l-s5w_l)

Documentation-only research (no source, installer or modules) of cluster
navigation output and wireless Android Auto on a Gen5W Linux QLe build. Its
fingerprint appendix matches this car's `AppProjection`,
`liblinux-head-unit.so`, `libreceiver-lib.so`, `iAP2Service-2.0`, `AppSetup`
and `vbtd-51` exactly; that is the evidence behind `docs/06-aa.md`.

It describes SPP/RFCOMM, native `DeviceManager`, a manual ConnMan AP role,
cold AA initialisation and MICOM cluster frames, with staged validation and
rollback advice. It reports AA/CP navigation output and wireless AA video,
touch and controls on that build, but audio, long drives, sleep/wake, every
phone/app and other firmwares are unverified, and no code is published. It
is used as a map, not as a ready patch.

## Thanks

The VM, AppHomeScreen, micom and security research in that project is
substantial and helped frame the VM/platform conclusions here. It is
credited as prior art; this repository does not redistribute its files.

## LocalPaperAI/ioniq6-carplay (wireless CarPlay, working)

[LocalPaperAI/ioniq6-carplay](https://github.com/LocalPaperAI/ioniq6-carplay)
— active (pushed 2026-12-06), same Gen5W `260128` family (IONIQ 6), rooted,
no dongle. It builds on the `ioniq5-mods` iap2-bridge share and LIVI.

What it confirms, directly useful here:

- **Runtime patched `vbtd` by bind-mount + FIFO tap** (the same `cave.s`
  approach) for the SPP RX/TX path; the phone's iAP2 bootstrap runs from a
  userspace bridge.
- **5 GHz AP on ch149** (`IONIQ6-CarPlay`) and the receiver is the car's own
  `AppProjection` (AirPlay), not a replacement.
- **SSH over the AP works**: from an AP client,
  `ssh -p 2222 <user>@<unit-AP-IP>` (their runs: `192.168.68.150:2222`;
  upstream documents `10.42.0.1`). It also has a USB `disable-ap`/`enable-ap`
  control that toggles AP vs stock without SSH, and a preflight that checks
  stock `vbtd`/framework hashes before touching anything.
- Its `docs/RUNBOOK.md` notes that `com.lge.hkmc.avn.appprojection` exposes
  only `AAConnectState`/`AOAPState` signals (no now-playing channel), and
  that Bluetooth metadata goes through
  `com.lge.hkmc.avn.BluetoothHMI.interface` — consistent with our AA
  findings in `docs/12`.

It does **not** implement Android Auto. Licence: repository says
`NOASSERTION`; vendored components are GPL-3.0-or-later. Treat it as
reference/integration experience; do not copy code without a licence check.

## rastalr/gen5w-wireless-aa (working wireless AA on the same unit)

[rastalr/gen5w-wireless-aa](https://github.com/rastalr/gen5w-wireless-aa) —
AGPL-3.0 (the `scripts/vbtd/` part is GPL-3.0-or-later), published
2026-12-09 for a **2024 EU IONIQ 5 Gen5W (S5W_L)**, the same unit family as
ours. It reports a validated 15-minute pure no-USB wireless AA session
(video, audio, input).

Its key facts line up with ours exactly:

- Stock `liblinux-head-unit.so` base SHA-256
  `11048155923138422fa3028017172761d6b40810d344d697e87669336ec95267`
  **matches our car's file**; stock `vbtd-51` SHA `55e21d07…` also matches.
- The signed `AppProjection` is not patched. Only `liblinux-head-unit.so` is
  patched: a cave at `DeviceManager::start` creates/starts the AA `TcpServer`
  on `0.0.0.0:5278`, a timer hook re-creates it, `DeviceManager::shutdown`
  is NOPed, init is made re-entrant, `DeviceType NONE` is mapped to
  `WIRELESS`, and a CID stub keeps the phone id.
- `aa_relay` listens on `:5277` and connects to `127.0.0.1:5278` only when
  the phone connects (connect-on-accept; an early connect makes the stock
  transport see `EAGAIN` and die). The phone speaks plaintext AA version
  exchange, then TLS with the **core as TLS client and the phone as TLS
  server** — no custom certificates on the car.
- WPP comes from the same `vbtd` SPP tap (`7be16555…`) plus
  `aa_spp_bridge`; the bridge reads the AP SSID/PSK and announces
  `<AP-IP>:5277` (their AP is `10.42.0.1`, channel 36).
- `wifi1b` owns the AP; `aa-pure-ap.service` starts AP + relay at boot and a
  watchdog returns to client if no relay session appears in 5 minutes.

Our adaptation: keep our AP (`10.10.0.1`, ch149) and wifi daemon, but use
the patched lib, `aa_relay` `:5277 -> :5278`, and announce `10.10.0.1:5277`
in the WPP response. The repo's `:5278` core port is the piece our earlier
`:5288` work was missing.

Update 2026-12-10: the project now states the validated target as a 2024 EU
IONIQ 5 `NE_E.EUR.S5W_L.001.001.260128` (same `260128` build; the model prefix
differs from ours but the vendor hashes match). It also publishes the
**AppProjection** hash (`8f0096bc…`, identical to our file), the
`+0x91bb0` AppProjection hook notes, and a reproducible build for the
**connectable tap `459d9147…`** (`7be16555…` plus a 6-byte delta at
`0x6ff5fd`), via `scripts/vbtd/build_connectable.py`. That removes the
"car backup only" gap for the SPP tap; we still need to pull our stock
`vbtd-51` from the car to build it.

## cohaolain/ndg (Inster; our UI and transport as reference)

[cohaolain/ndg](https://github.com/cohaolain/ndg) — "open add-ons for
Hyundai/Kia Gen5W head units", developed on an **Inster, 260128**. It is
RAM-only (tmpfs, bind mounts, in-process patches) and ships no vendor files.
The repository was first published without a licence, then **rewritten**
(force-push) on 2026-12-10: the old clone `aba3f100` is obsolete; the current
HEAD is `b8ff1bb` (2026-12-11; two docs-only commits after the rewrite),
with **GPL-3.0-or-later** in `LICENSE.md`, expanded linked
credits, `docs/research` removed and date-stamped evidence files renamed. The
AA/UI technical content is otherwise the same (dates stripped, private paths
replaced). The new docs add direct links to the **`ndg-stick` main-build artifact**
under GitHub Actions, so a ready-to-copy stick can now be downloaded without
building. Code reuse is now possible under GPLv3 (copyleft) — check
compatibility with this repo's AGPL-3.0 before copying.

It explicitly credits this project:

- `features/aa-wireless/README.md` calls Fidel10/SCOURGE the **validated
  transport method** and our `docs/12-aa-wireless-findings.md` "the proven
  chain"; our repo is cloned under `extras/ioniq5-gen5w-car-tweaks/`.
- `features/ui-pages-port/README.md` is literally **"Fidel10 HomeScreen pages
  → our gui=1 AppHomeScreen hub, RAM-only"**: it ports Battery/Power, Speed,
  Climate, Wi-Fi/SSH, Tweaks, Payloads and Info into a Settings-grid tile +
  bind-mounted grid file + `Loader` pages in `/tmp/.ndg_hs/`.

Its AA result is an independent, **RAM-only alternative** to the rastalr
lib patch: a guarded ptrace injector loads `ndg_aa_native.so` into
`AppProjection`, drives the factory receiver, fixes the WPP `-8` status by
appending the 5 GHz channel list (5745), bridges SPP through the `vbtd` tap
into a PTY, runs its own DHCP, and holds `:5288` open for 180 s after the
phone drops RFCOMM. It reports wireless AA working on 2026-12-08 (video,
touch, audio) and adds a DPI patch. The README's feature table still says
"in progress"; the on-car section is the current status.

## LocalPaperAI/hey-ioniq — offline local LLM voice co-pilot (2026-12-12)

[LocalPaperAI/hey-ioniq](https://github.com/LocalPaperAI/hey-ioniq) — GPL-3.0,
IONIQ 6 `260128`. It is the first real "LLM in the car" implementation we
found, but it is a **tiny constrained voice co-pilot**, not a general agent:

- Whisper tiny STT + **Qwen3-0.6B-Q4_K_M** (llama.cpp) + MBROLA TTS, all
  offline; static musl C11 daemon, **SSE4.2 only (0 AVX)** on the Atom A3930.
- 18 MB core in `/rw_data`; 422 MB model weights stay on USB and load with
  `--load-mode none`; lazy load, `nice 15`, auto-unload after 90 s, and a
  `MemAvailable < 580 MB` guard so OEM/AA/CarPlay are not starved.
- Native 1920×720 **eco3.0 QtQuick app/HUD** (`HeyIoniqApp.qml`), Home tile
  `99004`; it coexists with `luce`/`ioniqApp`/`addioCable`.
- It is the **head-unit screen**, not the windshield HUD. Useful for the
  earlier "local LLM" discussion: the viable path is a sub-1B model +
  constrained tools + strict resource stewardship, not a general agent.

## 2026-12-12 repo updates (camera/HUD/AA)

- LocalPaperAI renamed the CarPlay project to **`addioCable-HyundaiCarplay`**
  and shipped `f3dd1ff2` **disabling `libhudshim` by default**: the
  `micommanager_userspace` restart cascades through systemd and broke the rear
  camera. This matches our field failure; do not re-enable the shim.
- The HUD TBT fix is therefore **not** the shim: send `0x63E` plus the `F2`
  maneuver list on ISO-TP `0x6E7` (and `F0`/`F4 00`), as in LocalPaperAI
  `hud.rs` / `JacobPantuso/numen-docs`. See `docs/17`.
- NDG issue #3 (`cheesedasher`, AU 2022 IONIQ 5, fw `240710`) is a
  **usb2root fork-bomb** report, not HUD TBT. NDG merged PR #1
  (`0x115→0x4CC` 3D-High) and PR #2 (260319 hashes); 260128 remains supported
  and our car must stay on 260128 until the rastalr lib is rebuilt there.
- rastalr added camera-safe restart/4010 ownership notes and AP-side TCP 5277
  guidance; relevant to our AA boot hardening.

## 2026-12-12 later check (repo refresh)

- **LocalPaperAI/addioCable-HyundaiCarplay** (the renamed `ioniq6-carplay`):
  `981c7fa1` fixes default 12.3-inch display scaling, walk-away reconnect and
  wired CarPlay coexistence; `9b9ae8d6` hardens the bridge, C shims, FIFO
  queues and USB deploy/install safety. `libhudshim` remains disabled by
  default; not an AA implementation.
- **rastalr/gen5w-wireless-aa**: `657627a7` documents wifi1b 1 MiB
  copytruncate log rotation, the ARP fallback for `ap_clients`, the AP-side
  TCP 5277 rule, and the client-mode restart hazard (a remote
  `systemctl restart wifi1b-daemon` took ~5 minutes to reassociate; activate
  by reboot or from AP mode). `baabaf7c` records the camera-safe path: a
  targeted `AppProjection` restart (app ID 110) did not black the 360 camera,
  while a stock `ApplicationLauncher` restart did; factory surface 4010 is the
  playerengine identity, not a camera ID.
- **cohaolain/ndg**: `09a4b430` adds an early single-instance lock because a
  plug burst can exec `payload.sh` several times (issue #3, usb2root launcher;
  ~9 concurrent runs). `b13b3e99` makes CAN recording a standard receive-only
  tool, on by default, with a free-space pause floor and a bounded wait for the
  head-unit clock before naming the session. Neither is HUD TBT.
- **Open-HMG/projection-ev-routing**: PR #57 (open, 2026-12-11) changes the
  EV mod's `SensorSource.shutdown` hook to be found by name on HMG-API 2.0
  too; on 2.0 the declared-point branch was refused, so senders ran until the
  session ended. PR #53 merged the shared AA/CarPlay EV model (off-car only);
  PR #52 (open) fixes the KitKat `IBCMListener` descriptor and `out byte[]`
  callbacks. Relevant to EV models in general; our NDG C shim is independent
  and already logs/cleans up at `SensorSource` destruction.
- **LocalPaperAI/hey-ioniq**: v0.2 adds Goldmont SSSE3/SSE4.1 SIMD kernels,
  LFM2.5-350M with zero GBNF and warm Whisper Q4_0; still a constrained
  offline voice co-pilot, not a general agent.
- **nickles-lee/hkg_SCOURGE**: only VM documentation commits (2026-12-08); no
  new AA/payload code. **JaredReabow/ioniq-5-Reverse-Engineering**: unchanged
  since the 2026-11-16 privacy rewrite + bRANC9 PR merge.
  **willemcvu/egmp-aa-ev-feat**: unchanged since 2026-10-29.
  **f-io/LIVI** and **MurzzZ/gen5w_l-s5w_l**: dependency/firmware and initial
  documentation commits, not relevant to our current AA/HUD/EV work.

