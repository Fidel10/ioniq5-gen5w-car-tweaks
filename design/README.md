# UI design review — Impeccable + car HMI context

`impeccable` is an open-source design skill for coding agents
(Apache-2.0, https://github.com/pbakaus/impeccable). It adds design
vocabulary (`critique`, `audit`, `polish`, `bolder`, `quieter`, `typeset`,
`layout`, ...) and a scored review, plus a mechanical "AI slop" detector.

It is installed globally for OpenCode at:

```
~/.config/opencode/skills/impeccable/
```

and the car-specific context lives here:

```
PRODUCT.md          what the pages are for, who reads them, success criteria
DESIGN.md           tokens, type scale, geometry, components, bans, checklist
```

## Why the extra context

Impeccable's defaults target web/product UI. The car has hard constraints:
1280×480 dark OEM QML, weak GPU, sunlight/glare, touch + rotary knob, and
pages read while parked or charging. `PRODUCT.md` and `DESIGN.md` keep the
critique honest for this surface.

## Workflow

1. Put a fresh screenshot in `design/screenshots/` (1280×480, no glare if
   possible; a phone photo is acceptable).
2. Load the skill and run the context in this directory:

   ```sh
   cd /root/hkg_SCOURGE-car-tweaks
   ~/.config/opencode/skills/impeccable/scripts/impeccable context \
       --target reference/qml/BatteryPage.qml
   ```

3. Ask for a **critique** (or `audit`, `polish`, `bolder`, `quieter`). The
   review must be ranked **P0 (blocking) → P3 (polish)**, with the exact QML
   change for each finding.
4. Patch the QML, deploy with backup, re-screenshot, compare. Repeat until the
   P0/P1 list is empty.
5. For a second opinion, run the critique in a **subagent** with the same
   screenshot and context (independent reviewer, no self-review bias).

## Rules

- Facts and units are not design decisions; do not change values or copy
  without asking.
- Keep the OEM identity; a redesign replaces the visual world, a refinement
  preserves it. Ask which one is wanted.
- Never ship a page that cannot be read at a glance in sunlight.
- The mechanical detector is a floor, not a taste judge:

  ```sh
  ~/.config/opencode/skills/impeccable/scripts/impeccable detect --json \
      ../reference/qml/
  ```
