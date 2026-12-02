# Human Tank: Easy Mode

[![WoW: Forever 1.60.1](https://img.shields.io/badge/WoW%3A%20Forever-1.60.1-2B6CB0?style=for-the-badge)](https://github.com/PhatGlitch/HumanTankEasyMode)
[![Interface 16001](https://img.shields.io/badge/Interface-16001-00CC77?style=for-the-badge)](https://github.com/PhatGlitch/HumanTankEasyMode)
[![Version 1.10.0](https://img.shields.io/badge/Version-1.10.0-C79C6E?style=for-the-badge)](https://github.com/PhatGlitch/HumanTankEasyMode/releases)

> **Built for World of Warcraft: Forever (`1.60.1` / Interface `16001`)**  
> **Controller-First (PlayStation & Xbox) • Full Mouse & Keyboard Support • Zero External Libraries • Zero Combat Taint**

An all-in-one, beginner-friendly **Human Protection Warrior Tank** suite built specifically for **World of Warcraft: Forever (Patch 1.60.1 / Interface 16001)** — combining a **Borderless Compact HUD**, **Blizzard Built-In Controller Button Atlases**, **Live Gamepad Binding Auto-Detection**, **True 1-Button "Brain-Off" Tank Mode**, **4-Layer Healer Detection & Floating Survival Alert Banner**, **Live Classic Talent Tree Overlay & Misspent-Point Auditor**, **Secret-Value-Safe Tank Threat Meter**, **Forever Mining & Blacksmithing Helper**, **Tank Loot Compare + 1-Click Equip**, and an **Automatic Addon Compatibility Manager**.

---

## Highlights (`v1.10.0`)

- **Blizzard Native Forever `16001` Controller Button Atlases (`/tank ps`, `/tank xbox`, `/tank icondebug`)**
  - Uses WoW's built-in `UITextureAtlas` controller glyphs (`Gamepad_Shp_*` / `Gamepad_Ltr_*` / `Gamepad_Gen_*` + live `GetBindingText()` discovery) preserving native aspect ratios across face buttons, triggers (`L2`/`R2` or `LT`/`RT`), bumpers (`L1`/`R1` or `LB`/`RB`), D-Pad, and sticks.
- **Clean 4-Character Controller Macros & Real `HEAL` Button**
  - Short controller-friendly `/macro` names that never truncate on PlayStation/Xbox circles — all strictly `<= 255` characters:
    - **`TANK`** — Rage-aware 1-button rotation (`Sunder Armor` first so low-Rage bosses never stall, `Shield Slam`, `Thunder Clap`, `Demo Shout`, off-GCD `Shield Block`, `Cleave`, auto `Victory Rush`, `Will to Survive`, and Forever's `Reckless Swings`).
    - **`NUKE`** — Big bonus proc hit (`Revenge` + `Victory Rush` + `Shield Block`).
    - **`HEAL`** — Real self-heal (Healthstone / best bag Healing Potion in combat, `@player` Bandage out of combat).
    - **`PULL`** — Out-of-combat `Charge` opener + in-combat `Taunt`.
    - **`KICK`** — `Shield Bash` interrupt + `Concussion Blow` stun fallback + out-of-combat `Battle Shout` / `Bloodrage`.
    - **`SAVE`** — Panic stack (`Defensive Stance` + `Last Stand` + `Shield Wall` + `Shield Block` + Healthstone / Potion).
    - **`BUFF`** & **`MINE`** — 1-tap weapon stone application (`Sharpening Stone` / `Weightstone`) and `Find Minerals` + `Smelting`.
- **Live Gamepad & Keybind Auto-Detection (`/tank binds`)**
  - Automatically scans all action bars (including Warrior Stance bars and native Gamepad UI slots) and displays the **exact controller button** each macro is bound to on the HUD, Alert Banner, and Cheat Sheet.
- **Decluttered Borderless HUD, Threat Meter & Reliable Window Dragging (`/tank hud`, `/tank alpha`, `/tank borderless`)**
  - Compact `284x80` controller HUD (Left-Drag to move, `Shift+Drag` even when locked, Right-Click opens `/tank`).
  - Floating **`HumanTankAlertBanner`** above the HUD for low-HP spikes, panic CDs, missing potion warnings, and cyan healer alerts (`/tank testalert`, `/tank healdebug`).
  - **4-Layer Secret-Value-Safe Healer Detection:** tracks healer casts (`UnitCastingInfo` / `UnitChannelInfo` + `UnitGetIncomingHeals`), HoT/shield auras (`C_UnitAuras`), plain combat `UNIT_COMBAT` (`HEAL`/`WOUND`) amounts even while `UnitHealth("player")` is a Secret Value in combat, and HP-jump detection.
- **Secret-Value-Safe Tank Threat Meter (`/tank threat`)**
  - Uses C-side `StatusBar` rendering in restricted encounters + full Tank Lead analytics (`TANKING SAFE`, `WATCH <DPS>`, `LOST AGGRO — TAUNT!`) and Questie-safe left-side placement.
  - Always draggable by the top `TANKING SAFE` header bar or `Shift+Drag` (or `/tank threat lock` to unlock & preview out of combat).
- **WoW: Forever `1.60.1` Tank Loot Compare & 1-Click Equip (`/tank scan`, `/tank equip`)**
  - Scores items using Forever `1.60.1` tooltip scanning — including Forever's native Expertise wording (`"Reduces the chance for your attacks to be dodged or parried by X%"`), fractional `%` stats, Block Value, Defense toward 440 cap, and Waist Belt Buckle tips.
- **Live Classic Skill Tree Overlay & Misspent-Point Auditor (`/tank talents`, `/tank audit`)**
  - Docks a movable **Tank Talent Guide** beside `PlayerSpellsFrame.TalentsFrame`, draws a glowing **`NEXT`** badge on your next talent, tags talent tooltips on hover, and audits off-build points for Forever `1.60.1` Protection builds (`Vanguard`, `Master of Defense`, `Bastion`, `Defiance 3/3 = +20%`, `Focused Rage`, `Shield Slam`, `Lingering Rage`, `Reckless Swings`).
- **WoW: Forever `1.60.1` Mining, Blacksmithing, Camping & First Aid Helper (`/tank prof`, `/tank stone`)**
  - Live skill tracking, Alliance trainer alerts (including Armorsmith at Lv 40 / BS 200), accurate Forever smelting breakpoints (`1–185` with `140–155` gap, `Azerothium` at `275`, `Heavy Thorium` at `300`), scarce ore tooltip alerts (`Pyrite`, `Bauxite`, `Pitchblende`), 4-tier **Belt Buckles** (`Silver` → `Arcanite`), **Camping Blueprints** (`Sharpening Wheel`, `Blueprint: Anvil` from Deadmines, `Blueprint: Rock Garden` from `Excavation Site: Wetlands`, `Master Forge`), **First Aid Healing Potions**, and **Stacking Elixirs & Hyjal/Barrow Deeps Raid Flasks**.
- **Legacy Tree Assistant & Warrior Trainer Helper**
  - Interactive 16-point Forever Legacy Tree builds (*Adventure*, *Resourcefulness*, *Professions*) plus a movable Warrior Trainer side panel showing `MUST` / `OPT` / `SKIP` spells from 1–60 (including Lv 14 `Tactical Mastery`, Lv 20 `Victory Rush`, Lv 30 `Berserker Stance`).
- **Addon Compatibility & Overlap Manager (`/tank compat`)**
  - Zero-conflict support alongside `QuestPad`, `QuestieDB`, `Details!`, `Plater`, `Baganator`, `Auctionator`, `GatherMate2`, `DBM`/`BigWigs`, and automatic yielding for overlapping addons.

---

## Installation

1. Download the latest release or clone this repository.
2. Copy the `HumanTankEasyMode` folder into your WoW: Forever AddOns directory:
   ```text
   World of Warcraft/_forever_/Interface/AddOns/HumanTankEasyMode/HumanTankEasyMode.toc
   ```
3. Launch **World of Warcraft: Forever** or type `/reload` in-game.
4. Type `/tank` (or `/tank wizard`) to open the Control Panel or First-Run Setup Wizard.

---

## Slash Commands

| Command | Action |
| :--- | :--- |
| `/tank` or `/htem` | Open/close the 7-tab Control Panel |
| `/tank wizard` | Open the 4-step First-Run Setup Wizard |
| `/tank hud` | Toggle the Tank HUD |
| `/tank alpha <20-100>` | Adjust opacity (`hud`, `threat`, `menu`, or `reset`) |
| `/tank borderless [on\|off]` | Toggle clean borderless panels vs classic gold borders |
| `/tank ps` / `/tank xbox` | Switch PlayStation / Xbox controller button icons |
| `/tank gamepad` | Cycle Gamepad Mode (`AUTO` → `ON` → `OFF`) |
| `/tank sync` | Sync all combat macros to Blizzard `/macro` |
| `/tank binds` | Show auto-detected controller/key bindings for placed macros |
| `/tank autobuy [count\|on\|off]` | Toggle opt-in vendor Healing Potion restocking |
| `/tank testalert` | Preview the floating survival & healer Alert Banner |
| `/tank healdebug` | Print live 4-layer healer & `UNIT_COMBAT` diagnostics |
| `/tank talents` / `/tank audit` | Run live Protection talent audit & open Talents tab |
| `/tank threat [lock\|pos\|reset]` | Toggle, unlock/preview OOC, move, or reset Threat Meter |
| `/tank prof` / `/tank stone` | Open Mining & BS tab / grab `BUFF` weapon-stone macro |
| `/tank scan` / `/tank equip` | Preview or 1-click equip Tank gear upgrades in bags |
| `/tank cvars` | Apply Easy Mode Controller CVars (`SoftTargetEnemy`, quiet error speech) |
| `/tank compat` | Open the Addon Compatibility & Overlap Manager |
| `/tank reset` | Reset all settings to defaults |

---

## Technical Architecture

- **Zero External Libraries:** Pure Lua 5.1 using native `C_*` APIs (`C_Spell`, `C_Item`, `C_Container`, `C_UnitAuras`, `C_Traits`, `C_ClassTalents`, `C_Texture`, `C_TooltipInfo`).
- **Taint & Secret-Value Safe:** Guarded with `issecretvalue()`, zero `COMBAT_LOG_EVENT_UNFILTERED`, zero `SetScript` on Blizzard frames, and all generated `/macro` bodies strictly `<= 255` characters.

## License

MIT License — see [LICENSE](LICENSE).
