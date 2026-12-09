# PRODUCT — Gen5W_L owner pages

The car is a Hyundai IONIQ 5 (Gen5W_L, `260128`) with a rooted head unit and a
small set of owner pages added to the OEM home screen: **Battery**, **Wi-Fi /
Projection**, **Tweaks**, and diagnostics. The pages live inside the stock
launcher (QML, Qt 5.4, 1280x480 wide display, dark OEM theme).

## Users

- The owner/driver, often parked or charging; sometimes glancing while driving.
- Passengers who need to read live data at a glance.
- Sunlight/glare, gloves, and a moving car are normal conditions.

## Job to be done

- Read the state of the car in **under one second** (SoC, temperature, power,
  charging, connectivity), without hunting through menus.
- Change a setting with **one or two taps**, with clear feedback and no
  accidental actions.
- Trust the numbers: units, source, freshness and uncertainty must be visible
  but quiet.

## Principles

1. **One glance, one answer.** The most important value owns the page; secondary
   data supports it.
2. **OEM-native, not a web dashboard.** Match the launcher's dark surfaces,
   typography and spacing; do not import web cards, shadows or gradients.
3. **Calm under glare.** Strong contrast, large numerals, restrained colour.
4. **Safe by default.** Read-only pages while driving; controls are explicit,
   large and reversible.
5. **Honest data.** Show `--` and source/age when a signal is unknown; never
   invent a value or a unit.

## Success

- A driver can answer "how full / how hot / how much power" in one glance.
- No mis-taps on moving surfaces; every action has a visible result.
- New pages feel like they shipped with the car, not like a hobby overlay.
