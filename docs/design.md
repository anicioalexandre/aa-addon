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

## Files

    aa-addon.toc
    core/Core.lua                  events, /aa command
    core/ButtonGlow.lua            finds a spell's button and glows it
    core/Overlay.lua               shows, dims and pulses overlay art
    classes/shaman/Maelstrom.lua   stack rules and settings
    classes/shaman/Stormstrike.lua reset rules

Class files stop loading right away on other classes. A new alt means a new folder under `classes/` and its lines in the `.toc`.

## Drawing
- Art file IDs: 1028136, 1028137, 1028138, 1028139 for stacks 1 to 4, and 450927 for 5.
- Button glow: our own frame using Blizzard's `ActionButtonSpellAlertTemplate`, placed over the button. It never calls Blizzard's glow functions, which avoids "addon blocked" errors.
- Supports the default action bars only.

## Performance
- Runs only on events. No `OnUpdate`, no polling, no libraries, no saved data.
- Animations are built-in animation groups that run only while visible.
- Buttons are looked up again only when the action bars change.
- `tests/performance_test.lua` sets limits on the work and memory per event, so a slower change fails on GitHub.
- Real time in game, in milliseconds per frame, from Blizzard's own profiler (no addon code needed):

      /run for _,m in ipairs{"SessionAverageTime","PeakTime","CountTimeOver1Ms"} do print(m, C_AddOnProfiler.GetAddOnMetric("aa-addon", Enum.AddOnProfilerMetric[m])) end

## Commands
- `/aa test`: plays stacks 1 to 5 and both glows, without a fight.
- `/aa debug`: prints the calculated stacks next to the real buff (out of combat).

## Tests
- Run with `lua5.1 tests/run.lua` from the repo folder. GitHub runs them on every push.
- `tests/wow.lua` stands in for the game and loads the real addon files in `.toc` order.
- `tests/fixtures/fights.log` holds 12 recorded fights that are replayed through the addon.
- They cannot show how things look, or notice if a game update changes what addons can read.

## Still to confirm in game
- That the count stays right when haste changes mid-fight. Haste stayed at 15% during the test.
