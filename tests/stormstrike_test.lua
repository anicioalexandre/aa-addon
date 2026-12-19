local Game = require("wow")

local STORMSTRIKE_BUTTON = "ActionButton5"

-- A fight with Stormstrike cast at 10 seconds, so its cooldown ends at 18.
local function FightWithStormstrike()
    local game = Game.new()
    game:StartFight()
    game:CastStormstrikeAt(10)
    return game
end

test("glows on a reset and stops when Stormstrike is cast", function()
    local game = FightWithStormstrike()
    equal(game:Glowing(), "", "while on cooldown")
    game:AdvanceTo(14)
    game:SetCooldown(false, nil)
    equal(game:Glowing(), STORMSTRIKE_BUTTON, "after the reset")
    game:AdvanceTo(60)
    equal(game:Glowing(), STORMSTRIKE_BUTTON, "until it is used")
    game:CastStormstrikeAt(61)
    equal(game:Glowing(), "", "after the cast")
end)

test("catches a reset right after the cast, during the global cooldown", function()
    local game = FightWithStormstrike()
    game:AdvanceTo(10.15)
    game:SetCooldown(true, true)
    equal(game:Glowing(), STORMSTRIKE_BUTTON)
end)

test("catches two resets in a row", function()
    local game = FightWithStormstrike()
    game:AdvanceTo(12)
    game:SetCooldown(false, nil)
    game:CastStormstrikeAt(13)
    equal(game:Glowing(), "")
    game:AdvanceTo(15)
    game:SetCooldown(false, nil)
    equal(game:Glowing(), STORMSTRIKE_BUTTON)
end)

test("does not glow when the cooldown ends normally", function()
    local game = FightWithStormstrike()
    game:AdvanceTo(17.7) -- as early as it ever showed up in the recorded fights
    game:SetCooldown(false, nil)
    equal(game:Glowing(), "")
end)

test("does not mistake a shock near the end of the cooldown for a reset", function()
    local game = FightWithStormstrike()
    game:AdvanceTo(16.5)
    game:SetCooldown(true, true) -- the shock's global cooldown outlasts Stormstrike's
    equal(game:Glowing(), "")
    game:AdvanceTo(18.1)
    game:SetCooldown(false, nil)
    equal(game:Glowing(), "", "once the global cooldown ends")
end)

test("does not glow for cooldown updates before any cast", function()
    local game = Game.new()
    game:StartFight()
    game:SetCooldown(true, true)
    game:SetCooldown(false, nil)
    equal(game:Glowing(), "")
end)

test("stops glowing when the fight ends", function()
    local game = FightWithStormstrike()
    game:AdvanceTo(13)
    game:SetCooldown(false, nil)
    game:EndFight()
    equal(game:Glowing(), "")
end)

test("ignores other spells and hidden spell IDs", function()
    local game = FightWithStormstrike()
    game:AdvanceTo(13)
    game:SetCooldown(false, nil)
    game:Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-id", 8044)
    game:Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-id", Game.HIDDEN)
    equal(game:Glowing(), STORMSTRIKE_BUTTON)
end)

test("the glow follows Stormstrike when it moves on the bars", function()
    local game = FightWithStormstrike()
    game:AdvanceTo(13)
    game:SetCooldown(false, nil)
    game.slots[5], game.slots[61] = nil, game.slots[5]
    game:Fire("ACTIONBAR_SLOT_CHANGED", 5)
    game:AdvanceTo(13.1)
    equal(game:Glowing(), "MultiBarBottomLeftButton1")
end)

test("glows every button that has Stormstrike", function()
    local game = FightWithStormstrike()
    game.slots[61] = { "spell", Game.STORMSTRIKE }
    game:Fire("ACTIONBAR_SLOT_CHANGED", 61)
    game:AdvanceTo(13)
    game:SetCooldown(false, nil)
    equal(game:Glowing(), "ActionButton5 MultiBarBottomLeftButton1")
end)
