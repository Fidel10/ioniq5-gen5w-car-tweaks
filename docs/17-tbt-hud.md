# 17 — TBT no HUD/cluster (Android Auto)

> Nota: “HDA” aqui é interpretado como **HUD** (head-up display) / cluster.
> Se querias dizer Highway Driving Assist, é outro assunto.

## O que já se sabe

O HUD e o cluster do IONIQ 5 (3D-High / `canDBGen >= 2`) são alimentados
pelos mesmos frames de navegação que o AppNavi envia ao MICOM. O
LocalPaperAI (`iap2-bridge/src/hud.rs`) já escreve esses frames em
**`/dev/ttyS1`** e validou o HUD num IONIQ 6 `260128` com CarPlay:

| Conteúdo | ID 3D-High | Formato (resumo) |
|---|---|---|
| Manobra / distância / modo | `0x4CC` | `[mode, 00, 00, arrow, metres LE, 00, 00]` (far/near) |
| Barra de aproximação | `0x640` | `[metres LE, 00, 00, FF, FF, FF, bar]` |
| Destino / ETA | `0x4E8` | `[tenths<<4|unit, ETA h, ETA m, arrow, distance LE, 60, 00]` |
| Texto (rua/destino) | TP `0x6E7` | MICOM ISO-TP `AA 04 03 ...`; `F0` rua, `F4 00` destino |

No Inster/2D os equivalentes são `0x115`, `0x123`, `0x1E7`, TP `0x49B`
(distâncias big-endian). O NDG confirma a tradução 2D→3D-High em
`features/can-tx/3D-HIGH-TX.md`; a parte 3D-High é **teoria** no NDG, mas o
LocalPaperAI validou o HUD com estes IDs no IONIQ 6.

## Caminho AA → HUD

O AA não entrega TBT como frames CAN. O NDG resolve com:

1. **`aa_nav.so`** injetado no `AppProjection` (ptrace, RAM-only) que
   intercepta o `NavigationStatusEndpoint` (GOT `0x29eb38`, criado em
   `CAndroidAutoMain::initOptionalServices` `0x4b1b0`) e faz o parse dos
   protobufs de navegação (`0x8003..0x8007`).
2. Um **follower** que traduz a manobra/distância/ETA para os frames do
   cluster/HUD e os envia ao MICOM (`SetCANMicomRecv`/CANService) ou escreve
   diretamente no `/dev/ttyS1` como o `hud.rs`.
3. Um “own” flag/shim para o nav OEM não sobrescrever os nossos frames
   enquanto o AA guia; o `hud.rs` reenvia `0x4CC`/`0x4E8` a cada 200 ms.

O código do parser AA (`aa_nav_shim.c`, `aa_nav_parse.h`) e o follower
(`tooling/modules/aa-cluster-tbt`, `tooling/modules/can-tx`) são públicos no
NDG (GPL-3.0-or-later). O `hud.rs` é AGPL no LocalPaperAI. Podemos adaptar
com atribuição, mas não copiar sem verificar compatibilidade AGPL/GPL.

## Plano de teste (quando o carro voltar)

1. **Demo HUD parked**: confirmar `/dev/ttyS1`, permissões/SMACK e escrever
   um conjunto estático `0x4CC`/`0x640`/`0x4E8` (ex.: “direita 250 m”) com
   clear no fim. É reversível e não precisa de AA.
2. **Sniff OEM**: com o nav OEM a guiar, confirmar os IDs/bytes 3D-High no
   MICOM (o UART não aparece no can1); comparar com `hud.rs`.
3. **Extração AA**: compilar/injetar o parser do NDG no `AppProjection` e
   confirmar os campos (manobra, distância, ETA) num session AA parado.
   Atenção: o nosso perfil tem a `liblinux` patchada; testar a coexistência,
   ou fazer a injeção numa sessão só para TBT.
4. **Follower**: traduzir para 3D-High e escrever no `/dev/ttyS1`; clear em
   stop/disconnect; manter o nav OEM suprimido enquanto guia.
5. **Drive test** em estrada conhecida; validar setas, barra, rua, destino,
   ETA; reverter tudo no fim.

## Riscos

- 3D-High é teoria no NDG; o HUD do IONIQ 5 pode ter diferenças em relação ao
  IONIQ 6 do LocalPaperAI.
- Escrever no `/dev/ttyS1`/MICOM pode afetar cluster/HUD; usar clear frames e
  um botão de pânico.
- Coexistência com a `liblinux` patchada do rastalr não está testada; o NDG
  avisa para não misturar com o injetor do receiver.
- Não há 360 camera no nosso carro; o risco de câmara preta não se aplica.

## Update 2026-12-12 — the missing HUD filter exists

LocalPaperAI commit `a6653606` adds **`libhudshim.so`** (VM-verified):

- It wraps `write()` inside **`micommanager_userspace`** and drops the built-in
  AppNavi's cluster/HUD frames while `/run/om_hud_own` is fresh (< 3 s).
- It is loaded by a temporary bind mount over `libdlt.so.2.17.0`; the shim
  then forwards everything except the nav IDs:
  - 3Gen (IONIQ 5/6/EV6): `0x4CC`, `0x4E8`, `0x63E`, `0x640`, `0x641`,
    `0x642`, TP `0x6E7`, `0x680`, `0x681`;
  - 2D/Inster: `0x115`, `0x123`, `0x1E7`, TP `0x49B`.
- `hud.rs` touches `/run/om_hud_own` every second while guiding; our AA
  follower can do the same, so the filter is **independent of CarPlay**.
- Template `hudshim_up` checks hashes of the DLT and shim, stages the shim,
  bind-mounts it, and restarts `micommanager_userspace` only if it does not
  map in 15 s.

NDG PR #1 (`b691ed3`, merged `1b32be7`): fixes the 3D-High
`0x115 -> 0x4CC` translation in `CANService to3g()` (LocalPaperAI
contribution; tests added). So the 3D-High frame path is now corrected, even
though it remains theory on a 3D-High car.

NDG PR #2 (`9092ee2`, merged `1c09ae2`): accepts the **260319** hashes in
the AA in-process hooks (`AppProjection`, `liblinux`, `libreceiver`, `vbtd`);
260128 remains supported. Our car is 260128; **do not update to 260319** until
the rastalr lib patch is rebuilt/validated there. NDG's hooks are 73/73
byte-guard identical, but not yet phone-tested on 260319.

### Revised HUD plan

1. Demo HUD parked: bind `libhudshim.so` into `micommanager_userspace`, write a
   static 3D-High demo to `/dev/ttyS1`, touch `/run/om_hud_own`, then clear.
   This validates HUD + filter without AA.
2. Extract AA nav data (NDG `aa_nav.so` + parser). Our **patched liblinux**
   makes NDG's hash gate refuse; either verify the landmarks with the patched
   lib and relax only that gate, or run the extractor in a stock-lib session.
3. Write the 3D-High frames from the AA record to `/dev/ttyS1` while touching
   the own flag; use `hud.rs` formats (far/near, LE distances, TP 0x6E7).
4. Drive test, then revert filter + clear frames.

The HUD path no longer depends on CANService/allowlist; it uses the same
MICOM UART as the factory nav, with the LocalPaperAI filter suppressing the
factory nav frames.

## Test 2026-12-12 — cluster yes, HUD no

With the car parked (0 km/h), writing 3D-High frames to `/dev/ttyS1`:

- **Cluster reacted**: destination name `HUD DEMO`, checkered flag and ETA
  `12:30` appeared; the top status row showed the navigation icons. This
  validates the 3D-High frame format and the MICOM UART path.
- **HUD did not show TBT**: it kept only the speed-limit sign (HUD is on).
  Repeating with `0x63E`/`0x640`/`0x4E8` and a route-start/active/far/near
  sequence changed nothing on the HUD.
- Installed LocalPaperAI's **`libhudshim.so`** (built for glibc 2.25) over
  `libdlt.so.2.17.0` in `micommanager_userspace` (pid 12300); real libdlt copy
  at `/rw_data/om/mm/libdlt.real.so`, shim at
  `/rw_data/om/mm/libhudshim.so`. With `/run/om_hud_own` fresh the shim
  filters AppNavi frames; the HUD still showed only the speed limit. Shim is
  transparent when the flag is absent; the bind mount resets on reboot.
- Conclusion (superseded by the root-cause section below): the cluster path is
  solved; the HUD does **not** need a different display state. It needs the
  `F2` maneuver list and `0x63E` turn distance, which the first demo omitted.

## Root cause of "cluster yes, HUD no" (found 2026-12-12)

Comparing our `scripts/aa/hud_demo.c` against LocalPaperAI's `hud.rs` and
`JacobPantuso/numen-docs` ([`docs/cluster-and-hud.md`](https://github.com/JacobPantuso/numen-docs/blob/main/docs/cluster-and-hud.md)) reveals why the cluster
rendered `HUD DEMO` while the windshield HUD showed nothing:

1. **The windshield HUD ignores `0x4CC`'s cluster arrow.** As `numen-docs`
   states: *"The HUD ignores the cluster arrow and displays nothing without an
   `F2` message"*, and takes its turn distance from **`0x63E` only**.
2. **Missing `F2` maneuver list on `0x6E7`:** our first `hud_demo.c` only sent
   `F4 00` (destination name) on ISO-TP `0x6E7`. It never sent:
   - `F0 <UTF-16LE street> 00 00` (street name),
   - `F2 00 00` (`BLANK_LIST`), followed **≥ 300 ms later** (`TP_GAP`) by
   - `F2 <count> <code1> <code2> <code3> <UTF-16LE street> 00 00 00`
     (`text_list`, where `code1..3` are the HUD maneuver codes such as `0x43`
     right, `0x46` left, `0x71` destination).
3. **ISO-TP pacing (`TP_GAP = 300 ms`):** MICOM performs the ISO-TP
   segmentation on CAN itself; sending two `0x6E7` ISO-TP messages back-to-back
   without a ~300 ms gap garbles or drops the second one. Also, text/list
   ISO-TP messages must be sent **on change**, not spammed every second.
4. **Why NDG's stock `CANService` only drives the cluster:** `ndg_cantx.c`
   translates `0x115 -> 0x4CC`, `0x123 -> 0x640`, `0x1E7 -> 0x4E8`, and
   `0x49B -> 0x6E7` (`F0`/`F4 00` only — its `tp_ok()` rejects `0xF2`), and
   never sends `0x63E` or `F2`. So NDG's `aa_nav.so` + stock `CANService` gives
   **cluster** TBT on 3D-High; adding `0x63E` + `F2` on `0x6E7` (as in
   `hud.rs`) is what lights up the **windshield HUD**.
5. **No `libhudshim.so` / no `micommanager` restart needed:** LocalPaperAI
   disabled `libhudshim.so` by default (`f3dd1ff2`) because restarting
   `micommanager_userspace` triggers a systemd `Requires=` cascade (which is
   what broke the rear camera until a cold shutdown). Re-sending `0x4CC` and
   `0x4E8` every 200 ms (`REFRESH_FAST`) is safe and requires no shim.

`scripts/aa/hud_demo.c` is now updated with `F0`, `BLANK_LIST` + `F2`, 300 ms
ISO-TP pacing, `0x63E` turn distances, `F1` lane guidance (`0x680`/`0x681`),
and a full clear sequence, with zero dependency on `libhudshim.so`.


### Updated demo and next test

`scripts/aa/hud_demo.c` now sends the missing pieces (compiled as a static
binary; no `libhudshim.so`, no micommanager restart):

```sh
gcc -O2 -static -o /tmp/hud_demo scripts/aa/hud_demo.c
# on the car, parked, HUD on:
/tmp/hud_demo /dev/ttyS1 15
```

It writes `0x4CC`/`0x63E`/`0x640`/`0x4E8`, paces `F4 00`, `F0`,
`F2 00 00` and the `F2` maneuver list by 310 ms on `0x6E7`, and sends the
`F1` lane graphic on `0x680`/`0x681`. Expected: the **cluster and the
windshield HUD** show the right turn, distance, bar, street, destination and
ETA; `clear_hud()` removes everything on exit. If the HUD still ignores it,
compare the OEM nav's `F2`/`0x63E` bytes while it guides (the HUD setting
must be on).

## 2026-12-17 — status

- `hud_demo` static frames (`F2` on `0x6E7` + `0x63E` + `0x640`/`0x4E8`,
  `F1` lanes, 310 ms TP pacing) are ready for the windshield-HUD test.
  Cluster frames were validated earlier; the windshield HUD is still
  unconfirmed.
- The live AA→HUD follower is not implemented.  It needs AA navigation
  extraction (NDG `aa_nav.so` via `ndg_inject`, or
  `Open-HMG/projection-tbt` PR #13/#16) and an `F2`/`0x63E`/`F1` writer on
  `/dev/ttyS1`.
- addioCable roundabout/LHT opcodes (`0x60..0x6B`, `0xC0+k`, `mode=code`,
  `0x63E`) remain compatible.  No `libhudshim`/`micommanager` restart (rear
  camera).
- `f-io/LIVI` `f590fc33` (BT pairing/AVRCP) is a separate head-unit project;
  no impact.  `LocalPaperAI/ioniq6-carplay` `32c17d70` is the renamed
  addioCable BluetoothHMI switcher + loopback; the AA adaptation idea is in
  `docs/16`.

## 2027-01-02 — live AA TBT via NavigationStatusCallback shim (validated)

- `hud_demo` static validated on the windshield HUD: right arrow 250 m
  projected on glass + 670 m to destination in cluster; no `libhudshim`,
  no `micommanager` restart.
- Live AA: `tbt_aa.so` injected into `AppProjection` enables
  `NavigationStatusService` (`CAndroidAutoMain::setInstanceINavigationStatusServiceCB`
  with a crash-proof dummy `INavigationStatusServiceCB`) and hooks the
  `NavigationStatusCallback` vtable (`navigationStatusCallback`,
  `navigationNextTurnCallback`, `navigationNextTurnDistanceCallback`).
  It forwards `S/T/D` over `/tmp/aa_tbt.sock` to `aa-tbt-follow`, which
  writes the validated Gen3 frames (`0x4CC`/`0x4E8`/`0x63E`/`0x640`,
  `F0`/`F2`/`F1` on `0x6E7`) to `/dev/ttyS1`.
- Confirmed live: `turn side=1 event=4 road='Estr. da Praia'`,
  `dist=209..211 time=30..29` (basic PDK 1.5 NavigationStatus events).
- `aa-tbt-ensure.sh` re-injects both `tbt_aa.so` and `ev_aa_model.so`
  after an `AppProjection` restart (AP<->client) and restarts
  `ev-soc-follow` if needed; started by `aa-on.sh`, stopped by `aa-off.sh`.
- Next: GAL 1.6 upgrade (`0x8006`/`0x8007`/`0x8003`) for destination/ETA,
  lanes and multi-step preview; preconditioning is still unimplemented
  (EV model is energy model only).
