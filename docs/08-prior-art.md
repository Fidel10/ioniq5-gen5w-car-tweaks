# Prior art: reviews of related Gen5W research

Repository:
[NecktiedHummingbird/ioniq-5-Reverse-Engineering](https://github.com/NecktiedHummingbird/ioniq-5-Reverse-Engineering)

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
