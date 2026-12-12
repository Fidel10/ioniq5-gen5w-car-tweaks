# 19 — EV routing in Google Maps (battery % on arrival)

Goal: Google Maps on Android Auto treats the IONIQ 5 as a native EV — arrival
SoC, charging stops and (where possible) charge-time estimates.

## What Maps needs on the wire

1. The head unit advertises **FuelType ELECTRIC** and the car's connectors
   (Type 2 / CCS2) in the AA service discovery.
2. It advertises and answers **sensor 23** (`VehicleEnergyModel` v1.2).
3. It sends a `SensorBatch` (message `0x8003`) whose **field 23** carries the
   energy model every few seconds: usable capacity, live remaining energy,
   mass, road load, charge curves, outside temperature.
4. The sensor list is exchanged **once per phone connection**; the shim must
   be loaded before the phone connects (otherwise replug/toggle AA).

## Implementations found

### cohaolain/ndg — `ev-model` (best fit for our car)

- GPL-3.0; public code: `tooling/modules/ev-model/ev_aa_model_shim.c`,
  `build_ev_aa_model.sh`, `arm.sh`, QML page, and
  `tooling/modules/android-auto/native/ndg_inject.c`.
- **`libreceiver-lib.so` sha256 `124796e1…` is exactly our file.** The shim
  was validated against the same library: it swaps 5 pointers (SensorType
  validator, `handleSensorRequest`, discovery vtable, D0/D1), advertises
  sensor 23, and sends the energy model every 5 s.
- RAM-only: injects into the running `AppProjection` with `ndg_inject` (no
  restart, no rootfs edits), disarms in place, reboot reverts.
- SoC from session D-Bus `/PhevInterface get_bat_state`; capacity from CAN
  `0x56D` when `ndg_canrx` has it, else `EV_AA_CAPACITY_WH` (default 49000,
  the Inster). `EV_AA_CURVE=auto` only sends the Inster charge tables; on
  another car Maps shows charge time as unknown.
- Status: **SoC in Maps works on-car on the Inster**; the corrected charge
  model (field 8.1 curves) is fixed but **not yet on-car**. Our car has not
  been tested.
- Our adaptation: load before AA connects, set the real pack capacity, use
  `EV_AA_CURVE=0` first (arrival SoC + charge stops without invented charge
  times), then add an IONIQ 5 curve when we have our own charge data.

### willemcvu/egmp-aa-ev-feat — on-car verified, US 2022 IONIQ 5

- No licence file → **reference/docs only, do not copy code**.
- Exactly the feature: arrival %, charging stops, realistic charge times,
  preconditioning; verified on a 2022 IONIQ 5 US, Gen5W `260507`, with
  NEMESIS + Leafia v1.0.5. Not EU `260128`; different AA library/recipes.
- Its `docs/ENERGY-MODEL.md`, `reference/vehicle_energy_model.proto` and
  charge-history data are useful protocol/physics facts for our own model.

### Open-HMG/projection-ev-routing — HMG-API mod

- AGPL-3.0; the same feature as an HMG-API memory mod, **not tested on a car**
  at publication; supports Ioniq 5 US `260507/260903` and Ioniq 6 US `260903`.
- Good reference for per-build recipes and the HMG-API hook points; not a
  drop-in for EU `260128`.

### LocalPaperAI/addioCable — CarPlay EV routing

- `docs/TODO-EV-ROUTING.md`: **TODO, not implemented**. Apple Maps EV routing
  needs iAP2 vehicle identity + EV subscription; separate from the AA path.

## Plan for our car (EU IONIQ 5, 260128)

1. Build NDG's `ev_aa_model.so` (GPL-3.0; keep attribution). Verify the
   `libreceiver-lib` hash and the 5 pointer slots on our file.
2. Set `EV_AA_CAPACITY_WH` from our BMS/usable capacity (do not use the
   Inster 49 kWh default); read SoC from `/PhevInterface`.
3. Start the shim **before** the phone connects; then connect AA, open Maps,
   set an EV route and check:
   - Maps shows the car as EV / battery % on arrival;
   - charging stops and range;
   - `ev_aa_model.log` shows `SENSOR 23 ADVERTISED`, `PHONE REQUESTED
     sensor 23`, `ENERGY MODEL SENT`;
   - no MICOM/CAN TX, no `micommanager` restart, camera untouched.
4. Add an IONIQ 5 charge curve only after collecting our own DC sessions;
   until then leave charge time unknown rather than wrong.
5. Preconditioning from Maps is a separate CAN-TX feature; do not enable it
   in the same first test.

## 2026-12-12 updates

- Open-HMG/projection-ev-routing PR #57 (open) moves the
  `SensorSource.shutdown` hook back to lookup by name/shape on HMG-API 2.0:
  on 2.0 the declared-point branch was refused, so the EV senders only stopped
  at session end. Our NDG C shim already handles `SensorSource` destruction
  and logs “session ended; sent N model(s); sender idle”.
- PR #53 merged the shared AA/CarPlay EV model (one model, learned capacity,
  charge curve, relay state) but is explicitly **off-car** so far.
- PR #52 (open) fixes the KitKat `IBCMListener` descriptor and `out byte[]`
  callbacks for the Java EV mod. We do not use that path; the NDG C shim is
  independent.

## Licence

- NDG is GPL-3.0; this repo is AGPL-3.0. GPLv3 code can be combined into an
  AGPLv3 work, but keep the attribution and the GPL notice; do not relicense
  NDG code as AGPL-only.
- `egmp-aa-ev-feat` has no licence: use only its published facts, not code.
