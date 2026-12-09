# DESIGN — Gen5W_L HMI (owner pages)

## Surface

- Wide display, **1280×480** visible; content column max **1180** px, centred.
- Dark theme only. No light mode. No blur, no backdrop filters (GPU is weak).
- QML/Qt 5.4; OEM fonts and `QText`; no web fonts, no external icon fonts.
- Touch first; the launcher also has a rotary knob, so focus states matter.

## Tokens (from the deployed QML)

| Token | Value | Use |
|---|---|---|
| `bg` | `#1B1B1B` | card surface |
| `border` | `#333333` | 1 px card border |
| `track` | `#2A2A2A` | gauge/bar rail |
| `text` | `#FFFFFF` | primary values |
| `text2` | `#B0B0B0` | labels |
| `text3` | `#7A7A7A` | secondary detail |
| `text4` | `#666666` | annotations, source ids |
| `green` | `#4CAF50` | good / regen / READY |
| `amber` | `#FFB300` | caution / applying |
| `red` | `#EF5350` | fault / error |
| `needle` | `#E0E0E0` | gauge needle |

Semantic colour only. Never use green for decoration or red for emphasis.

## Type scale

| Role | Size | Weight |
|---|---|---|
| Page title | 42 | bold |
| Subtitle | 21 | regular |
| Hero value | 56–64 | bold |
| Section value | 30–48 | bold |
| Card title | 18–20 | regular |
| Body | 15–16 | regular |
| Detail | 13 | regular |
| Annotation/source | 11–12 | regular |

Numbers align on their baseline; units are one step smaller and `text3`.
Never go below 11 px; 13 px is the floor for anything a driver must read.

## Geometry

- Card radius **14**; buttons **23**; chips **8**; bars **5**.
- Page margin **20**; gap between cards **20**; inner padding **20**.
- 1 px borders only; no shadows; no nested cards.
- Minimum touch target **48×48** (the OEM uses ~52 for chevrons).
- Prefer a 2–3 column grid; the centre column may be wider for a hero gauge.

## Components

- **Card**: `bg`, 1 px `border`, radius 14, title at y≈14, hero at y≈44.
- **Gauge**: 180° arc, 53 ticks, needle; labels at the ends only; value below.
- **Bar**: rail + fill + a single white target mark; no gradients.
- **Status line**: one line, sentence case, `text2`/`amber`/`red`; never wrap.
- **Button**: pill, label only; pressed state uses the OEM focus grey; beep on
  press via `QML_Handler` when available.

## Motion

- 150–250 ms ease-out for page/overlay transitions only.
- No looping animation, no shimmer, no parallax, nothing that moves while the
  driver is reading. A gauge needle may move with the signal.

## Copy

- Portuguese (PT-PT) for owner pages; units SI (`kW`, `kWh`, `°C`, `km`).
- Labels are short nouns; values carry the unit; sources in `text4`.
- Unknown: `--` plus the reason in the status line. Never guess.

## Anti-slop bans

- No purple/blue gradients, no glassmorphism, no giant rounded icon tiles.
- No cards inside cards; no centred everything; no emoji.
- No low-contrast grey text on coloured fills; no thin 300-weight body text.
- No more than two accent colours on one screen.

## Review checklist

1. Is the primary value the first thing the eye lands on?
2. Can it be read in sunlight at 1 m, in under a second?
3. Are units, source and freshness unambiguous?
4. Does every card earn its space, or is it decoration?
5. Are touch targets ≥48 px and far from other actions?
6. Does it look like the OEM launcher, not a web dashboard?
7. Is anything moving or coloured without meaning?
