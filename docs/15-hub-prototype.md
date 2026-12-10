# 15 — Hub prototype (sidebar + segmented control)

Preview: `design/screenshots/hub-prototype.png`
Source: `reference/qml/HubPrototype.qml`

Pattern taken from the Inster/ADAS dashboard video (2026-12-10): grouped
left sidebar, active item in green, segmented controls, a dense but grouped
Battery dashboard, and a single quiet footer line. **Only the UI pattern is
borrowed**; no Inster CAN data or vendor code.

## What is already real

- Sidebar groups `DRIVE`, `PHONE`, `TWEAKS`, `DATA`, selected state and Close.
- `Battery / Motor` segmented control.
- `Last 2.5 min / Charge curve` segmented control and two Canvas modes.
- Animated gauge/graph values (demo timer), one-line footer.
- 1280×480, dark theme, tokens from `DESIGN.md`.

## What is still demo

- Values are synthetic (41%, -69.3 kW, 49.0 kWh, etc.).
- Uses standard `Text`, not the OEM `QText`/`../component` imports; on the car,
  swap the text component and re-check the sizes/fonts.
- Other sidebar items show a placeholder panel; real pages are not embedded.

## Render locally

```sh
sh scripts/render-hub-preview.sh
```

Requires `qmlscene` (Qt 5) and uses the software backend; writes
`design/screenshots/hub-prototype.png`. No car, OEM libs or daemon needed.

## Integration plan (weekend, car online)

1. Back up the target QML and copy `HubPrototype.qml` into
   `/app/share/AppHomeScreen/qml_eco3.0/HomeScreen/`.
2. Add one entry point, whichever is already installed:
   - a `Hub` button in `TweaksPage.qml`, or
   - a `ScourgeAppsPage` tile that loads the page.
3. Replace demo values with the battery daemon (HTTP/JSON) first; then migrate
   Wi-Fi/Projection, Speed/Climate, AA and Logs one page at a time.
4. Keep AA opt-in untouched: this is UI only, no `boot_aa`, no `vbtd` changes.
5. Run the Impeccable critique on a car screenshot before calling it done.

## Risks

- Qt 5.4 on the car: `Canvas`, `Text`, `Repeater`, `MouseArea` are safe;
  `lineHeight` was removed from the prototype for that reason.
- OEM `QText` scaling may change the layout; test at 1280×480.
- Touch targets: sidebar rows are 27 px high in the mock; use ≥48 px rows for
  the final in-car version, or a scrollable list.
- Never deploy the demo values as real data.

Reference update: `cohaolain/ndg` independently ported our HomeScreen pages
into its gui=1 hub with a Settings-grid tile + bind-mounted grid file +
`Loader` pages in `/tmp/.ndg_hs/`. That is the same low-risk integration
pattern to use here (one bind-mounted entry file, pages loaded from tmpfs),
and it confirms the sidebar/hub direction.
