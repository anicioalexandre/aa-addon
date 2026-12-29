local Game = require("wow")

local ENH, HEALZ = 1, 0 -- set ids; the game gave the first set id 0

-- Two sets in the equipment manager, wearing "enh" in Primary.
local function WithSets(tie)
    local game = Game.new()
    game.sets[ENH] = { name = "enh" }
    game.sets[HEALZ] = { name = "healz" }
    game.wearing = ENH
    if tie ~= false then
        game:TieSet(ENH, "Primary")
        game:TieSet(HEALZ, "Secondary")
    end
    return game
end

test("the set menu offers both specs and shows the chosen one", function()
    local game = WithSets(false)
    game:TieSet(HEALZ, "Secondary")
    local menu = game:OpenSetMenu(HEALZ)
    equal(#menu, 3, "entries")
    equal(menu[1].title, "Assign to:")
    equal(menu[2].text, "Primary")
    equal(menu[2].selected, false, "Primary selected")
    equal(menu[3].text, "Secondary")
    equal(menu[3].selected, true, "Secondary selected")
    equal(AAAddonGear[2], HEALZ, "saved by the addon")
end)

test("choosing the selected spec again unties the set", function()
    local game = WithSets()
    game:TieSet(HEALZ, "Secondary")
    equal(AAAddonGear[2], nil)
    game:SwitchSpec(2)
    equal(#game.equipped, 0, "sets equipped")
end)

test("tying a set to a spec takes the spec from the set that had it", function()
    local game = WithSets()
    game:TieSet(ENH, "Secondary")
    equal(game:OpenSetMenu(HEALZ)[3].selected, false, "healz Secondary")
    game:SwitchSpec(2)
    equal(#game.equipped, 0, "enh is already on")
end)

-- The game's own tie to spec 1 survives a logout and shows a class icon on the set,
-- which means nothing here. The tie to spec 2 is lost at logout.
test("tying a set clears the game's own tie", function()
    local game = WithSets(false)
    game.sets[ENH].gameTie = 1
    game:TieSet(ENH, "Primary")
    equal(game.sets[ENH].gameTie, nil)
    equal(AAAddonGear[1], ENH)
end)

test("ties from an earlier session are kept", function()
    local game = Game.new({ savedGear = { [2] = HEALZ } })
    game.sets[ENH] = { name = "enh" }
    game.sets[HEALZ] = { name = "healz" }
    game.wearing = ENH
    game:SwitchSpec(2)
    equal(game.wearing, HEALZ)
end)

test("forgets a set that was deleted", function()
    local game = WithSets()
    game.sets[HEALZ] = nil
    game:SwitchSpec(2)
    equal(#game.equipped, 0, "sets equipped")
    equal(AAAddonGear[2], nil)
    equal(#game.chat, 0, "chat lines")
end)

test("the menu is left alone when no set is under the mouse", function()
    local game = WithSets(false)
    equal(#game:OpenSetMenu(nil), 0)
end)

test("switching spec puts on the set tied to it", function()
    local game = WithSets()
    game:SwitchSpec(2)
    equal(game.wearing, HEALZ)
    game:SwitchSpec(1)
    equal(game.wearing, ENH)
    equal(table.concat(game.equipped, " "), "healz enh")
    equal(#game.chat, 0, "chat lines")
end)

test("a spec with no set tied to it keeps the gear on", function()
    local game = WithSets(false)
    game:TieSet(ENH, "Primary")
    game:SwitchSpec(2)
    equal(game.wearing, ENH)
    equal(#game.equipped, 0, "sets equipped")
end)

test("does not equip a set that is already on", function()
    local game = WithSets()
    game.wearing = HEALZ
    game:SwitchSpec(2)
    equal(#game.equipped, 0, "sets equipped")
end)

test("names a set that couldn't be put on in full", function()
    local game = WithSets()
    game.sets[HEALZ].lost = 2 -- in the bank
    game:SwitchSpec(2)
    equal(#game.chat, 1, "chat lines")
    equal(game.chat[1]:match("healz set %(2 items not found%)") ~= nil, true, game.chat[1])
end)

test("ignores gear swaps it didn't start", function()
    local game = WithSets()
    game:Fire("EQUIPMENT_SWAP_FINISHED", false, ENH)
    equal(#game.chat, 0, "chat lines")
end)

test("changes no gear at login", function()
    local game = WithSets()
    game:Fire("ACTIVE_TALENT_GROUP_CHANGED", 2, 0)
    game:AdvanceTo(game.time + 1)
    equal(#game.equipped, 0, "sets equipped")
end)

test("waits until combat ends to change gear", function()
    local game = WithSets()
    game:StartFight()
    game:Fire("ACTIVE_TALENT_GROUP_CHANGED", 2, 1)
    equal(#game.equipped, 0, "in combat")
    game:EndFight()
    game:AdvanceTo(game.time + 1)
    equal(game.wearing, HEALZ)
end)

test("works together with the bars", function()
    local game = WithSets()
    game:SwitchSpec(2)
    game:SetSlot(5, { "spell", Game.ELEMENTAL_MASTERY })
    game:SwitchSpec(1)
    equal(game.wearing, ENH)
    equal(game:Slot(5), "spell Stormstrike")
end)

test("a set tied to both specs is not put on again", function()
    local game = WithSets(false)
    game:TieSet(ENH, "Primary")
    game:TieSet(ENH, "Secondary")
    game:SwitchSpec(2)
    game:SwitchSpec(1)
    equal(#game.equipped, 0, "sets equipped")
    equal(game.wearing, ENH)
end)

test("the menu is not extended before dual spec is learned", function()
    local game = WithSets(false)
    game.specGroups = 1
    equal(#game:OpenSetMenu(ENH), 0)
end)

test("the menu is left alone when the mouse is on something that isn't a set row", function()
    local game = WithSets(false)
    game.mouseOver = { GetParent = function() return {} end }
    game.setMenu(nil, setmetatable({}, { __index = function() error("menu changed") end }))
end)

test("names a set the game failed to put on", function()
    local game = WithSets()
    game.sets[HEALZ].fails = true
    game:SwitchSpec(2)
    equal(game.chat[1], "|cff3399ffaa-addon|r couldn't put on all of your healz set.")
end)

test("counts a single missing item as one item", function()
    local game = WithSets()
    game.sets[HEALZ].lost = 1
    game:SwitchSpec(2)
    equal(game.chat[1]:match("%(1 item not found%)") ~= nil, true, game.chat[1])
end)

test("reports a set only once", function()
    local game = WithSets()
    game.sets[HEALZ].lost = 1
    game:SwitchSpec(2)
    game:Fire("EQUIPMENT_SWAP_FINISHED", true, HEALZ)
    equal(#game.chat, 1, "chat lines")
end)
