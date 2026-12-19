local Game = require("wow")

local LIGHTNING_BOLT_BUTTON = "ActionButton2"

test("shows one stage of rays per stack in combat", function()
    local game = Game.new()
    game:StartFight()
    for stacks = 0, 5 do
        game:SetStacks(stacks)
        equal(game:RaysShown(), stacks)
    end
    game:SetStacks(0)
    equal(game:RaysShown(), 0, "after spending the stacks")
end)

test("counts stacks correctly at any haste", function()
    local game = Game.new()
    game:StartFight()
    for haste = 0, 100, 5 do
        for stacks = 0, 5 do
            game:SetStacks(stacks, haste)
            equal(game:RaysShown(), stacks, haste .. "% haste")
        end
    end
end)

test("keeps the count when haste changes mid-fight", function()
    local game = Game.new()
    game:StartFight()
    game:SetStacks(3, 15)
    game:SetStacks(3, 45)
    equal(game:RaysShown(), 3)
end)

test("pulses and glows Lightning Bolt only at 5 stacks", function()
    local game = Game.new()
    game:StartFight()
    game:SetStacks(4)
    equal(game:RaysPulse(), false)
    equal(game:Glowing(), "")
    game:SetStacks(5)
    equal(game:RaysPulse(), true)
    equal(game:RaysAlpha(), 1)
    equal(game:Glowing(), LIGHTNING_BOLT_BUTTON)
    game:SetStacks(0)
    equal(game:RaysPulse(), false)
    equal(game:Glowing(), "")
end)

test("dims leftover stacks after a fight, without pulse or glow", function()
    local game = Game.new()
    game:StartFight()
    game:SetStacks(5)
    game:EndFight()
    equal(game:RaysShown(), 5)
    equal(game:RaysAlpha(), 0.5)
    equal(game:RaysPulse(), false)
    equal(game:Glowing(), "")
    game:StartFight()
    equal(game:RaysAlpha(), 1, "next fight")
    equal(game:RaysPulse(), true, "next fight")
    equal(game:Glowing(), LIGHTNING_BOLT_BUTTON, "next fight")
end)

test("keeps the count when an effect makes both spells instant", function()
    local game = Game.new()
    game:StartFight()
    game:SetStacks(3)
    game:SetCastTimes(0, 0)
    equal(game:RaysShown(), 3)
end)

test("ignores buff changes on other units", function()
    local game = Game.new()
    game:StartFight()
    game.lightningBolt = 0
    game:Fire("UNIT_AURA", "target")
    equal(game:RaysShown(), 0)
end)

test("shows full brightness after a /reload in the middle of a fight", function()
    local game = Game.new({ inCombat = true })
    game:SetStacks(2)
    equal(game:RaysShown(), 2)
    equal(game:RaysAlpha(), 1)
end)
