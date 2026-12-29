local Game = require("wow")

local HEALING_WAVE = 8005

-- Spec 1 has the default bars. Spec 2 gets its own: Elemental Mastery where
-- Stormstrike was, Earth Shock's button emptied and a "Burst" macro on button 7.
local function TwoSpecs(options)
    local game = Game.new(options)
    game:SwitchSpec(2)
    game:SetSlot(5, { "spell", Game.ELEMENTAL_MASTERY })
    game:SetSlot(3, nil)
    game:SetSlot(7, { "macro", Game.ELEMENTAL_MASTERY, "spell", name = "Burst" })
    return game
end

test("the first switch keeps the bars as they are", function()
    local game = Game.new()
    game:SwitchSpec(2)
    equal(game:Slot(2), "macro Bolt")
    equal(game:Slot(3), "spell Earth Shock")
    equal(game:Slot(5), "spell Stormstrike")
    equal(#game.chat, 0, "chat lines")
end)

test("each spec gets its own bars back", function()
    local game = TwoSpecs()
    game:SwitchSpec(1)
    equal(game:Slot(3), "spell Earth Shock")
    equal(game:Slot(5), "spell Stormstrike")
    equal(game:Slot(7), "empty")
    game:SwitchSpec(2)
    equal(game:Slot(3), "empty")
    equal(game:Slot(5), "spell Elemental Mastery")
    equal(game:Slot(7), "macro Burst")
    equal(game:Slot(2), "macro Bolt", "a button both specs share")
    equal(#game.chat, 0, "chat lines")
end)

test("keeps changes made since the last switch", function()
    local game = TwoSpecs()
    game:SwitchSpec(1)
    game:SetSlot(4, { "spell", HEALING_WAVE })
    game:SwitchSpec(2)
    equal(game:Slot(4), "empty")
    game:SwitchSpec(1)
    equal(game:Slot(4), "spell Healing Wave")
end)

test("waits for the new spec's talent spells before putting buttons back", function()
    local game = TwoSpecs()
    game:SwitchSpec(1, true)
    equal(game:Slot(5), "spell Elemental Mastery", "before SPELLS_CHANGED")
    game:Fire("SPELLS_CHANGED")
    equal(game:Slot(5), "spell Stormstrike")
    equal(#game.chat, 0, "chat lines")
end)

test("does not fight the game over its own version of Ghost Wolf", function()
    local game = Game.new()
    game:SetSlot(11, { "spell", Game.GHOST_WOLF[1] })
    game:SwitchSpec(2)
    game:SwitchSpec(1)
    game:SwitchSpec(2)
    equal(game.slots[11][2], Game.GHOST_WOLF[2])
    equal(#game.chat, 0, "chat lines")
end)

test("a button that can't be put back leaves the slot alone and is named once", function()
    local game = TwoSpecs()
    game:SetSlot(9, { "item", 6887 })
    game:SwitchSpec(1)
    game:SetSlot(9, { "spell", HEALING_WAVE })
    game.bags[6887] = nil -- eaten
    game:SwitchSpec(2)
    equal(game:Slot(9), "spell Healing Wave")
    equal(game:Slot(5), "spell Elemental Mastery", "the rest still goes back")
    equal(#game.chat, 1, "chat lines")
    equal(game.chat[1]:match("Spotted Yellowtail") ~= nil, true, game.chat[1])
    equal(game.cursor, nil, "cursor")
end)

test("puts back macros by name and mounts", function()
    local game = TwoSpecs()
    game:SetSlot(8, { "summonmount", Game.SADDLE })
    game:SwitchSpec(1)
    equal(game:Slot(8), "empty")
    game:SwitchSpec(2)
    equal(game:Slot(7), "macro Burst")
    equal(game:Slot(8), "summonmount " .. Game.SADDLE)
end)

test("puts back bars saved in an earlier session", function()
    local game = Game.new({ savedBars = { [2] = { [1] = { "spell", HEALING_WAVE } } } })
    game:SwitchSpec(2)
    equal(game:Slot(1), "spell Healing Wave")
    equal(game:Slot(5), "empty")
    equal(AAAddonBars[1][5][2], Game.STORMSTRIKE, "spec 1 saved for next time")
end)

test("changes nothing at login", function()
    local game = Game.new({ savedBars = { [1] = {}, [2] = {} } })
    game:Fire("ACTIVE_TALENT_GROUP_CHANGED", 1, 0)
    game:Fire("SPELLS_CHANGED")
    equal(game:Slot(5), "spell Stormstrike")
end)

test("ignores spell updates that are not part of a switch", function()
    local game = TwoSpecs()
    game:SwitchSpec(1)
    game:SetSlot(5, { "spell", HEALING_WAVE })
    game:Fire("SPELLS_CHANGED")
    equal(game:Slot(5), "spell Healing Wave")
end)

test("waits until combat ends to change the bars", function()
    local game = TwoSpecs()
    game:SwitchSpec(1, true)
    game:StartFight()
    game:Fire("SPELLS_CHANGED")
    equal(game:Slot(5), "spell Elemental Mastery", "in combat")
    game:EndFight()
    equal(game:Slot(5), "spell Stormstrike", "after combat")
end)

test("works for other classes too", function()
    local game = TwoSpecs({ class = "MAGE" })
    game:SwitchSpec(1)
    equal(game:Slot(5), "spell Stormstrike")
    equal(game:Slot(3), "spell Earth Shock")
end)

test("covers the bonus bars, the totem bar and the last slot", function()
    local game = Game.new()
    game:SwitchSpec(2)
    for _, slot in ipairs({ 73, 133, 180 }) do game:SetSlot(slot, { "spell", HEALING_WAVE }) end
    game:SwitchSpec(1)
    for _, slot in ipairs({ 73, 133, 180 }) do equal(game:Slot(slot), "empty", "slot " .. slot) end
    game:SwitchSpec(2)
    for _, slot in ipairs({ 73, 133, 180 }) do
        equal(game:Slot(slot), "spell Healing Wave", "slot " .. slot)
    end
end)

-- The game uses slots past 180 for its own bars (some were filled in the 2026-12-28 log).
test("leaves slots past the default bars alone", function()
    local game = Game.new()
    game:SetSlot(181, { "item", 6887 })
    game:SwitchSpec(2)
    game:SetSlot(181, { "spell", HEALING_WAVE })
    game:SwitchSpec(1)
    equal(game:Slot(181), "spell Healing Wave")
end)

test("saves each button as its kind and id, and a macro by name", function()
    local game = Game.new()
    game:SwitchSpec(2)
    local bars = AAAddonBars[1]
    equal(bars[3][1] .. " " .. bars[3][2], "spell 8044")
    equal(bars[2][1] .. " " .. bars[2][2], "macro Bolt")
    equal(bars[4], nil, "an empty slot")
end)

test("names every button that can't go back, in one line", function()
    local game = TwoSpecs()
    game:SetSlot(9, { "item", 6887 })
    game:SwitchSpec(1)
    game.bags[6887] = nil
    game.macros.Burst = nil -- deleted
    game:SetSlot(7, { "spell", HEALING_WAVE })
    game:SwitchSpec(2)
    equal(#game.chat, 1, "chat lines")
    equal(game.chat[1], "|cff3399ffaa-addon|r couldn't put back on your bars: macro Burst, Spotted Yellowtail.")
    equal(game:Slot(7), "spell Healing Wave", "the deleted macro's slot")
    equal(game:Slot(9), "empty", "the eaten item's slot")
end)

-- A spec starts as a copy, so it can hold the other spec's talent spells. If the other
-- spec moves one, its old slot can't be filled again here.
test("names a spell the new spec doesn't know", function()
    local game = Game.new()
    game:SwitchSpec(2) -- spec 2's copy has Stormstrike on button 5
    game:SwitchSpec(1)
    game:SetSlot(5, { "spell", HEALING_WAVE })
    game:SwitchSpec(2)
    equal(game:Slot(5), "spell Healing Wave")
    equal(game.chat[1]:match("Stormstrike") ~= nil, true, game.chat[1])
end)

test("a button that fails to be picked up is named, and the rest still goes back", function()
    local game = TwoSpecs()
    game:SetSlot(4, { "spell", HEALING_WAVE })
    game:SwitchSpec(1)
    local pickup = C_Spell.PickupSpell
    C_Spell.PickupSpell = function(id)
        if id == HEALING_WAVE then error("blocked") end
        pickup(id)
    end
    game:SwitchSpec(2)
    equal(game:Slot(4), "empty")
    equal(game:Slot(5), "spell Elemental Mastery")
    equal(game.chat[1]:match("Healing Wave") ~= nil, true, game.chat[1])
    equal(game.cursor, nil, "cursor")
end)

test("leaves nothing on the cursor", function()
    local game = TwoSpecs()
    game:SwitchSpec(1, true)
    game.cursor = { "spell", HEALING_WAVE } -- being dragged during the switch
    game:Fire("SPELLS_CHANGED")
    equal(game.cursor, nil)
    equal(game:Slot(5), "spell Stormstrike")
end)

-- Spells are matched by name for Ghost Wolf's sake, so ranks count as the same button.
test("a different rank of the same spell counts as the same button", function()
    local game = Game.new()
    game:SwitchSpec(2)
    game:SetSlot(4, { "spell", 403 }) -- Lightning Bolt rank 1
    game:SwitchSpec(1)
    game:SetSlot(4, { "spell", 10391 }) -- rank 7
    game:SwitchSpec(2)
    equal(game.slots[4][2], 10391)
end)

test("does nothing for a switch to the spec already active", function()
    local game = TwoSpecs()
    game:Fire("ACTIVE_TALENT_GROUP_CHANGED", 2, 2)
    game:Fire("SPELLS_CHANGED")
    equal(game:Slot(5), "spell Elemental Mastery")
    equal(AAAddonBars[2], nil, "nothing saved for spec 2")
end)
