# Mansaber Tools

Mansaber Tools is a modular World of Warcraft Forever (`Interface: 16001`) addon suite built around a single shared Core (`MansaberTools`), one account-wide SavedVariables store (`MansaberToolsDB`), and a unified Shared Settings window (`/mansaber`). Every component addon can be enabled or disabled independently in WoW's AddOns list without losing saved data.

[Steam Controller & Gamepad Guide](CONTROLLER.md) · [Legacy Data Transfer Helper](tools/stage.py)

## Suite Modules

| Addon folder | Role | Dependencies |
| --- | --- | --- |
| `MansaberTools` | Core runtime: shared `MansaberToolsDB`, Shared Settings window, Minimap button, Druid form mana bar on `PlayerFrame`, observations cache, language detection, hooks, controller router, `Bindings.xml` | — |
| `MansaberTools_LFG` | Unified LFG window (`Applicants` + `Contacts` tabs), factual whisper screening, private contacts, visible Group Finder/LFG listings, seat counter, `/who` queue and native gamepad navigation | `MansaberTools` (optional: Ignore) |
| `MansaberTools_Ignore` | Account-wide player/guild ignores, native 50-slot sync, spam filters, recruitment scanner, chat filtering, invite safeguards and Ignore Manager | `MansaberTools` |
| `MansaberTools_Marks` | Target-only and mouseover-first raid marking with customizable sequences and secure `MansaberToolsMarkButton` | `MansaberTools` |
| `MansaberTools_Bags` | Unified sectioned bag window with priority filters, drag-and-drop section ordering, virtual stack combining, search, quality borders, bag bar, sort and gamepad grid navigation | `MansaberTools` |
| `MansaberTools_Fishing` | Single-button fishing via WoW Key Bindings (**Fishing button**) when a rod is equipped: casts Fishing when idle and reels in via `INTERACTTARGET` while channeling, yielding to combat and UI windows | `MansaberTools` |
| `MansaberTools_CastBar` | Compact default-sized (`208×22`) player castbar with Edit Mode sizing, cast time, full-queue profession crafting timer, Quartz-style lag safezone, pushback delay and unlock preview | `MansaberTools` |
| `MansaberTools_VuhDeux` | Mouse-and-keyboard party and raid frame replacement with click-casting and Clique-style Quickbind spell picker (no mouseover), HoTs with spinning countdown wheels, combat-hiding & castable-only raid buffs, defensives, 3-mode debuff filtering and left/right raid spill | `MansaberTools` |

## Install

### Via WowUp / WowUpHub (Recommended)
1. Install **Mansaber Tools** from **WowUpHub** (or in WowUp click **Get Addons → Install from URL** and paste this repository's GitHub URL).
2. Enable `MansaberTools` and whichever `MansaberTools_*` modules you want in WoW's AddOns list.
3. Click the **Minimap button** or run `/mansaber` to open the Shared Settings window.

### Manual Zip Install
1. Download `MansaberTools-<version>-forever.zip` from the latest GitHub Release.
2. Extract all `MansaberTools*` folders directly into your WoW Forever client's `Interface/AddOns/` directory.
3. Enable `MansaberTools` and your desired modules in WoW's AddOns list and run `/mansaber`.

## Slash Commands

| Command | Effect |
| --- | --- |
| `/mansaber`, `/mansaber settings [module]`, `/mansaber help` | Toggle or open the Shared Settings window, or print command help. |
| `/mansaber minimap [show\|hide\|reset]` | Show, hide, or reset the minimap launcher button position. |
| `/mansaber druidmana [on\|off\|status]` | Toggle or inspect the Core Player Frame Druid mana bar in Bear/Cat forms (`mana`). |
| `/mansaber <ignore\|lfg\|marks\|bags\|fishing\|castbar\|vuhdeux> <on\|off>` | Pause or resume any loaded module without deleting saved data. |
| `/mansaber stats`, `/mansaber diag`, `/mansaber controller` | Print suite counts, inspect diagnostics, or open the controller binding card. |
| `/mansaber ignore`, `/mansaber lfg`, `/mansaber bags`, `/mansaber marks` | Open module windows or configure Quick Marks. |
| `/mansaber fish [on\|off\|status]` | Toggle or inspect single-button fishing. |
| `/mansaber castbar [unlock\|lock\|craft\|channel\|reset\|settings]` | Preview/unlock Cast Bar or open its settings (`cast`, `cb`). |
| `/mansaber vuhdeux [unlock [5\|10\|20\|40]\|lock\|solo [on\|off]\|probe\|reset\|settings]` | Preview/unlock VuhDeux frames, toggle solo play, run Forever `16001` API probe, or open settings (`vd`, `heal`, `frames`). |

## Development & Offline Verification

Requires GNU Make, LuaJIT, Lua 5.1, `luacheck`, and Python 3.9+:

```sh
make check lint LUA=luajit
make test LUA=luajit
make check test LUA=lua5.1
make package
python3 tools/release_json.py --check
```

## License

MIT — see [LICENSE](LICENSE).
