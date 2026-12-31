# aa-addon design

A small personal addon for WoW Forever (client 1.60.1, interface 16001). It starts with Enhancement Shaman and leaves room for other classes.

## What it does

### Maelstrom Weapon rays
- The retail overlay art above the character, one stage per stack. No number.
- At 5 stacks in combat, the art pulses and the Lightning Bolt button glows.
- Out of combat, leftover stacks stay visible at half opacity, with no pulse and no button glow.
- Hidden at 0 stacks.
- Position, size and opacity are values at the top of `classes/shaman/Maelstrom.lua`.

### Stormstrike reset glow
- The Stormstrike button glows only when a dodge or parry resets the cooldown.
- The glow stops when Stormstrike is cast or when combat ends.

### Action bars for each spec
- Each of the two dual specs keeps its own action bars, on every class.
- Switching specs saves the bars as the spec you left and puts back the ones saved for the spec you joined. A spec with nothing saved yet keeps the bars as they are, so it starts as a copy.
- Covers every slot of the default bars (1 to 180, which includes the totem bar): spells, macros, items, mounts and empty slots.
- A button that can't be put back (a spell the spec doesn't know, an item no longer in the bags) leaves its slot as it is, and one chat line names it. Otherwise it is silent.
- Saved per character in `AAAddonBars`.

### Gear for each spec
- An equipment manager set can be tied to Primary or Secondary from the menu on its gear icon ("Assign to:"). Choosing the selected spec again unties it. One set per spec. The ties are saved per character in `AAAddonGear`.
- Switching to a spec puts on its set, unless it is already on. A spec with no set keeps the gear on.
- Which slots change is up to the set (the equipment manager can ignore slots). Sets are not updated by the addon; save them in the equipment manager.
- Silent when the whole set goes on. Otherwise it looks again a second later (the game may report before the last item is on) and, if a slot is still wrong, names the set and then each slot that is off: the item the set wants, where that item is (in the bags, in the bank, worn in another slot, not found), and what is worn instead.
- Each swap that went wrong is also logged, with the game's own answers and counts at the moment it reported and a second later. The last five are kept in `AAAddonGear.failedSwaps`, in `WTF\Account\<account>\<realm>\<character>\SavedVariables\aa-addon.lua` after a `/reload` or logout.

### HUD layout for each spec
- Each dual spec keeps its own Edit Mode layout. The layout active when you leave a spec comes back when you return; a spec with nothing saved keeps the current one.
- Layouts are kept by name, presets included, so adding or reordering layouts doesn't mix them up. A layout that was deleted gets one chat line and the layout stays as it is.
- Not changed in combat or while Edit Mode is open; it waits until either ends.
- Saved per character in `AAAddonLayouts`.

## How it reads the game

Forever hides buffs and cooldown times from addons in combat. These values stay readable, as confirmed by the in-game test on 2026-12-19.

### Stacks, from cast time
Each stack cuts Lightning Bolt's cast time by 20%. Chain Lightning has the same base cast time and is not affected, so comparing the two cancels out haste:

    stacks = round((1 - LightningBolt / ChainLightning) / 0.2)

| Stacks | Lightning Bolt | Chain Lightning |
|---|---|---|
| 0 | 2174 ms | 2174 ms |
| 1 | 1739 ms | 2174 ms |
| 2 | 1304 ms | 2174 ms |
| 3 | 870 ms | 2174 ms |
| 4 | 435 ms | 2174 ms |
| 5 | 0 ms | 2174 ms |

- The cast time matched the real buff at the end of all 12 test fights. Those ended on 0, 1, 2, 4 or 5 stacks; 3 was only seen mid-fight, where the buff is hidden.
- It is read on `UNIT_AURA` (player only). The new value is already there when the event arrives.
- If Chain Lightning itself reads 0 (for example from an instant-cast effect), the last count is kept.

### Reset, from cooldown state
- `C_Spell.GetSpellCooldown` still exposes `isActive` and `isOnGCD`. The real cooldown is running while `isActive` is true and `isOnGCD` is not true. Blizzard documents `isOnGCD` as reliable only while handling `SPELL_UPDATE_COOLDOWN`, so resets are judged only there.
- After a Stormstrike cast, wait until the cooldown is seen running. If it then ends more than 1 second early (before 7 of its 8 seconds), it was a reset.
- While a global cooldown is running, the limit is 6 seconds. Pressing a shock in the last 1.5 seconds of the cooldown would otherwise look like a reset.
- Test result: 5 of 5 resets caught, at 0.2 to 6.2 seconds after the cast. The 11 normal cooldowns ended at 7.7 to 7.9 seconds, so none looked like a reset.
- Every reset sent `SPELL_UPDATE_COOLDOWN`, so no polling is needed.
- A reset in the last second is ignored on purpose, since Stormstrike is about to be ready anyway.

### Spec switch
Seen in game on 2026-12-28 with a throwaway logger:
- The game shares one set of bars between both specs. After a switch every button was the same, except Ghost Wolf, which the game swaps for the new spec's version by itself.
- A talent spell from the other spec stays on the bar, unusable.
- Order of a switch: a 5 second cast, the old spec's talent spells are forgotten, `ACTIVE_TALENT_GROUP_CHANGED` (new, old) arrives with the bars still holding the old spec's buttons, the new spec's spells are learned, then `SPELLS_CHANGED`. All in the same frame.
- So the bars are saved on `ACTIVE_TALENT_GROUP_CHANGED` and put back on the next `SPELLS_CHANGED`, once talent spells like Stormstrike can be picked up.
- At login `ACTIVE_TALENT_GROUP_CHANGED` arrives with 0 as the old spec. It is ignored.
- Spells are matched by name, so Ghost Wolf's two versions count as the same button and are left to the game. A different rank of the same spell also counts as the same.
- Macros are kept by name, since a macro's action id can be the spell it shows.

### Gear sets
Tested in game on 2026-12-28:
- Forever's character sheet has the equipment manager, but its set menu has only "Edit". Retail's "Assign to spec" choices were taken out of it, though the functions are still there.
- `C_EquipmentSet.AssignSpecToEquipmentSet(setID, 2)` worked: `GetEquipmentSetAssignedSpec` and `GetEquipmentSetForSpec(2)` gave it back. Set IDs start at 0.
- The game did not equip the set on switching to Secondary. `C_SpecializationInfo.GetSpecialization()` was 1 in both specs, so the game's own swap (tied to that) never fires.
- After a logout the tie to spec 2 was gone, while a tie to spec 1 stayed and put a shaman icon on the set. The game ties sets to specializations, and the server only keeps ties to one that exists.
- So the addon keeps the ties itself, by dual spec number (1 or 2) and set id, and clears the game's own tie from a set it ties. It equips the set itself with `UseEquipmentSet` on `ACTIVE_TALENT_GROUP_CHANGED`, then checks the set on `EQUIPMENT_SWAP_FINISHED`.
- To name the slots that are off, it compares `C_EquipmentSet.GetItemIDs` with `GetInventoryItemID("player", slot)`, skipping the slots in `GetIgnoredSlots`. `GetItemLocations` says where each item is: 0 for a slot the set leaves empty, 1 for an ignored slot, -1 for an item not found, or flags (on the player 0x100000, in bags 0x200000, in the bank 0x400000) plus a slot number.
- The menu is extended with `Menu.ModifyMenu("MENU_PAPERDOLL_FRAME")`. Blizzard doesn't pass the set to it, so the set is read from the row under the mouse (`GetMouseFoci`), since the menu opens on a click of the row's gear icon.

### Edit Mode layouts
From Blizzard's Forever source (not yet tested in game):
- Like gear sets, the active layout is kept per specialization, and every class in Forever has one, so it doesn't follow the dual spec.
- Edit Mode's list (`EditModeManagerFrame.layoutInfo`) starts with the presets, then the saved layouts. `activeLayout` and `C_EditMode.SetActiveLayout` both count places in that whole list.
- The addon only calls `C_EditMode.SetActiveLayout`. The game then sends `EDIT_MODE_LAYOUTS_UPDATED`, and Blizzard's own Edit Mode code applies the layout. Addon code never moves the action bars, which should keep away "action blocked" errors.
- The layout is saved on `ACTIVE_TALENT_GROUP_CHANGED` and changed on the next `SPELLS_CHANGED`, after the game re-reads its layouts on `PLAYER_SPECIALIZATION_CHANGED`.

## Files

    aa-addon.toc
    core/Core.lua                  events, /aa command
    core/ButtonGlow.lua            finds a spell's button and glows it
    core/Overlay.lua               shows, dims and pulses overlay art
    core/SpecBars.lua              action bars for each spec
    core/SpecGear.lua              gear set for each spec
    core/SpecLayout.lua            Edit Mode layout for each spec
    classes/shaman/Maelstrom.lua   stack rules and settings
    classes/shaman/Stormstrike.lua reset rules

Class files stop loading right away on other classes. A new alt means a new folder under `classes/` and its lines in the `.toc`.

## Drawing
- Art file IDs: 1028136, 1028137, 1028138, 1028139 for stacks 1 to 4, and 450927 for 5.
- Button glow: our own frame using Blizzard's `ActionButtonSpellAlertTemplate`, placed over the button. It never calls Blizzard's glow functions, which avoids "addon blocked" errors.
- Supports the default action bars only.

## Performance
- Runs only on events. No `OnUpdate`, no polling, no libraries. The only saved data is each spec's bars, gear and layout ties, and the last five gear swaps that went wrong.
- Animations are built-in animation groups that run only while visible.
- Buttons are looked up again only when the action bars change.
- `tests/performance_test.lua` sets limits on the work and memory per event, so a slower change fails on GitHub.
- Real time in game, in milliseconds per frame, from Blizzard's own profiler (no addon code needed):

      /run for _,m in ipairs{"SessionAverageTime","PeakTime","CountTimeOver1Ms"} do print(m, C_AddOnProfiler.GetAddOnMetric("aa-addon", Enum.AddOnProfilerMetric[m])) end

## Commands
- `/aa test`: plays stacks 1 to 5 and both glows, without a fight.
- `/aa debug`: prints the calculated stacks next to the real buff (out of combat).

## Tests
- Run with `lua5.1 tests/run.lua` from the repo folder. GitHub runs them on every push. On Windows, Lua 5.1 is in WSL: `wsl -d Ubuntu-26.04 lua5.1 tests/run.lua`.
- `tests/wow.lua` stands in for the game and loads the real addon files in `.toc` order.
- `tests/fixtures/fights.log` holds 12 recorded fights that are replayed through the addon.
- They cannot show how things look, or notice if a game update changes what addons can read.

## Still to confirm in game
- That the count stays right when haste changes mid-fight. Haste stayed at 15% during the test.
- Spec bars: the swap works in game (2026-12-28). Still unknown: whether the game lets an addon place a spell the spec doesn't know, and whether picking up a mount's spell puts the mount on the cursor.
- Spec gear: the menu and the swap work in game, and ties stay after a logout (2026-12-28). After both sets were changed, a switch said "couldn't put on all of your enh/healz set" with no way to tell why (2026-12-29); the slot-by-slot report and the log were added to find out. Still unknown: what `EQUIPMENT_SWAP_FINISHED` and `UseEquipmentSet` return when items are missing, and the slot numbers `GetItemLocations` uses for bags.
- The layout switch: that `C_EditMode.SetActiveLayout` alone gets the layout applied, with no "action blocked" errors.
