local Game = require("wow")

local ENH, HEALZ = 1, 0 -- set ids; the game gave the first set id 0
local MAIN_HAND, OFF_HAND, TRINKET, RELIC = 16, 17, 13, 18
local STORM_AXE, STORM_MACE, HEALING_MACE, TOTEM_SHIELD, TIDAL_CHARM = 1001, 1002, 1003, 1004, 1005

-- Two sets in the equipment manager, wearing "enh" in Primary: two weapons for enh, a
-- mace and a shield for healz.
local function WithSets(tie)
    local game = Game.new()
    game.sets[ENH] = { name = "enh", items = { [MAIN_HAND] = STORM_AXE, [OFF_HAND] = STORM_MACE } }
    game.sets[HEALZ] = { name = "healz", items = { [MAIN_HAND] = HEALING_MACE, [OFF_HAND] = TOTEM_SHIELD } }
    game.wearing = ENH
    game.worn = { [MAIN_HAND] = STORM_AXE, [OFF_HAND] = STORM_MACE }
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

---------------------------------------------------------------------------
-- A swap that didn't go as planned
---------------------------------------------------------------------------

local HEADER = "|cff3399ffaa-addon|r couldn't put on all of your healz set:"

-- Switches to Secondary and waits for the report, which comes a second after the swap.
local function SwitchToHealz(game)
    game:SwitchSpec(2)
    game:AdvanceTo(game.time + 1)
end

test("names each slot that is off and where its item is", function()
    local game = WithSets()
    game.sets[HEALZ].where = { [OFF_HAND] = "bank" }
    SwitchToHealz(game)
    equal(#game.chat, 2, "chat lines")
    equal(game.chat[1], HEADER)
    equal(game.chat[2], "    Off Hand: Totem Shield in the bank, wearing Storm Mace")
    equal(game.worn[MAIN_HAND], HEALING_MACE, "the rest went on")
end)

test("names an item that can't be found", function()
    local game = WithSets()
    game.sets[HEALZ].where = { [MAIN_HAND] = "missing" }
    SwitchToHealz(game)
    equal(game.chat[2], "    Main Hand: Healing Mace not found, wearing Storm Axe")
end)

test("names an item that is in the bags but didn't go on", function()
    local game = WithSets()
    game.sets[HEALZ].where = { [OFF_HAND] = "stuck" }
    SwitchToHealz(game)
    equal(game.chat[2], "    Off Hand: Totem Shield in your bags, wearing Storm Mace")
end)

-- Dual wielding the same weapon the other set wants in the other hand.
test("names an item worn in another slot", function()
    local game = WithSets()
    game.sets[HEALZ].items = { [MAIN_HAND] = STORM_MACE }
    game.sets[HEALZ].where = { [MAIN_HAND] = "stuck" }
    SwitchToHealz(game)
    equal(game.chat[2], "    Main Hand: Storm Mace worn as Off Hand, wearing Storm Axe")
end)

test("names a slot the set leaves empty that still has an item", function()
    local game = WithSets()
    game.worn[RELIC] = TIDAL_CHARM
    game.sets[HEALZ].items[RELIC] = 0
    game.sets[HEALZ].where = { [RELIC] = "stuck" }
    SwitchToHealz(game)
    equal(game.chat[2], "    Relic: should be empty, wearing Tidal Charm")
end)

test("leaves out slots the set ignores", function()
    local game = WithSets()
    game.sets[HEALZ].items[TRINKET] = TIDAL_CHARM
    game.sets[HEALZ].ignored = { [TRINKET] = true }
    game.sets[HEALZ].where = { [OFF_HAND] = "bank" }
    SwitchToHealz(game)
    equal(#game.chat, 2, "chat lines")
end)

test("says so when the game failed without a slot being off", function()
    local game = WithSets()
    game.sets[HEALZ].fails = true
    SwitchToHealz(game)
    equal(#game.chat, 1, "chat lines")
    equal(game.chat[1], "|cff3399ffaa-addon|r couldn't put on all of your healz set, "
        .. "and the game didn't say which item.")
end)

test("waits a second before reporting", function()
    local game = WithSets()
    game.sets[HEALZ].where = { [OFF_HAND] = "bank" }
    game:SwitchSpec(2)
    equal(#game.chat, 0, "right after the swap")
    game:AdvanceTo(game.time + 1)
    equal(#game.chat, 2, "a second later")
end)

test("stays quiet when the gear goes on just after the game reports", function()
    local game = WithSets()
    game.sets[HEALZ].late = true
    SwitchToHealz(game)
    equal(#game.chat, 0, "chat lines")
    equal(game.wearing, HEALZ)
    local swap = AAAddonGear.failedSwaps[1]
    equal(swap.atFinish.allOn, false, "on when the game reported")
    equal(swap.aSecondLater.allOn, true, "on a second later")
end)

test("logs a failed swap to read after a reload", function()
    local game = WithSets()
    game.sets[HEALZ].where = { [OFF_HAND] = "missing" }
    SwitchToHealz(game)
    local swap = AAAddonGear.failedSwaps[1]
    equal(swap.when, "2026-12-29 12:00:00")
    equal(swap.set, "healz")
    equal(swap.spec, 2)
    equal(swap.gameSaidDone, true)
    equal(swap.useEquipmentSetReturned, true)
    equal(swap.atFinish.counts, "17 items: 16 worn, 0 in bags, 1 lost, 0 ignored")
    equal(swap.atFinish.slotsOff[1], "Off Hand: Totem Shield not found, wearing Storm Mace")
    equal(swap.aSecondLater.allOn, false)
    equal(#swap.aSecondLater.slotsOff, 1, "slots off a second later")
    equal(AAAddonGear[1], ENH, "the ties are kept")
    equal(AAAddonGear[2], HEALZ, "the ties are kept")
end)

test("keeps only the last five failed swaps", function()
    local game = WithSets()
    game.sets[ENH].where = { [OFF_HAND] = "bank" }
    game.sets[HEALZ].where = { [OFF_HAND] = "bank" }
    for i = 1, 4 do
        SwitchToHealz(game)
        game:SwitchSpec(1)
        game:AdvanceTo(game.time + 1)
    end
    equal(#AAAddonGear.failedSwaps, 5)
    equal(AAAddonGear.failedSwaps[5].set, "enh", "the newest is last")
end)

test("logs a swap the game wouldn't start, without a chat line", function()
    local game = WithSets()
    game.sets[HEALZ].refuses = true
    SwitchToHealz(game)
    equal(#game.chat, 0, "chat lines")
    equal(AAAddonGear.failedSwaps[1].useEquipmentSetReturned, false)
end)

test("logs nothing when the whole set goes on", function()
    local game = WithSets()
    SwitchToHealz(game)
    equal(AAAddonGear.failedSwaps, nil)
end)

test("reports a set only once", function()
    local game = WithSets()
    game.sets[HEALZ].where = { [OFF_HAND] = "bank" }
    SwitchToHealz(game)
    game:Fire("EQUIPMENT_SWAP_FINISHED", true, HEALZ)
    game:AdvanceTo(game.time + 2)
    equal(#game.chat, 2, "chat lines")
end)

test("drops the report when the set is deleted before it is due", function()
    local game = WithSets()
    game.sets[HEALZ].where = { [OFF_HAND] = "bank" }
    game:SwitchSpec(2)
    game.sets[HEALZ] = nil
    game:AdvanceTo(game.time + 1)
    equal(#game.chat, 0, "chat lines")
end)
