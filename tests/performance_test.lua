-- Keeps the addon light. Timings change from one machine to the next, so these count
-- things that are the same on every run:
--   steps    Lua instructions run by the addon's own files
--   bytes    memory the addon leaves behind for the game to clean up
--   lookups  spell questions asked to the game; each one costs the game a new table
-- If a change goes over a limit on purpose, raise the limit in the same commit.

local Game = require("wow")

-- Answers spell lookups from reused tables, so any memory measured is the addon's own.
local function PrepareToMeasure(game)
    local bolt, chain, cooldown = {}, {}, {}
    game.lookups = 0
    C_Spell.GetSpellInfo = function(spell)
        game.lookups = game.lookups + 1
        bolt.castTime, chain.castTime = game.lightningBolt, game.chainLightning
        return spell == "Lightning Bolt" and bolt or chain
    end
    C_Spell.GetSpellCooldown = function()
        game.lookups = game.lookups + 1
        cooldown.isActive, cooldown.isOnGCD = game.onCooldown, game.onGCD
        return cooldown
    end
    -- The fake game logs every glow. Skip that, or its memory would count too.
    local create = CreateFrame
    CreateFrame = function(...)
        local frame = create(...)
        frame.onToggle = nil
        return frame
    end
end

local function NewFight()
    local game = Game.new()
    PrepareToMeasure(game)
    game:StartFight()
    return game
end

local function CountSteps(fn)
    local steps = 0
    debug.sethook(function()
        local source = debug.getinfo(2, "S").source
        if source:match("^@core/") or source:match("^@classes/") then steps = steps + 1 end
    end, "", 1)
    fn()
    debug.sethook()
    return steps
end

-- Average over 100 rounds, after a first one that may create things to keep, like a glow.
local function CountBytes(fn)
    fn()
    collectgarbage("collect")
    collectgarbage("stop")
    local before = collectgarbage("count")
    for _ = 1, 100 do fn() end
    local grown = collectgarbage("count") - before
    collectgarbage("restart")
    return grown * 1024 / 100
end

local function atMost(actual, limit, what)
    if actual > limit then
        error({ message = string.format("%s: %g is over the limit of %g", what, actual, limit) })
    end
end

local function Check(game, limits, fn)
    game.lookups = 0
    local steps = CountSteps(fn)
    local lookups = game.lookups
    local bytes = CountBytes(fn)
    io.stdout:write(string.format("        %d steps, %g bytes, %d lookups\n", steps, bytes, lookups))
    assert(steps > 0, "the addon did not run")
    atMost(steps, limits.steps, "steps")
    atMost(bytes, limits.bytes, "bytes")
    atMost(lookups, limits.lookups, "lookups")
end

test("a buff change that keeps the same stacks", function()
    local game = NewFight()
    game:SetStacks(3)
    Check(game, { steps = 60, bytes = 0, lookups = 2 }, function()
        game:Fire("UNIT_AURA", "player")
    end)
    equal(game:RaysShown(), 3)
end)

test("going from 4 to 5 stacks and back, with the glow", function()
    local game = NewFight()
    game:SetStacks(4)
    Check(game, { steps = 450, bytes = 0, lookups = 8 }, function()
        game:SetStacks(5)
        equal(game:RaysShown(), 5)
        game:SetStacks(4)
        equal(game:RaysShown(), 4)
    end)
end)

test("a cooldown update with nothing to do", function()
    local game = NewFight()
    Check(game, { steps = 35, bytes = 0, lookups = 1 }, function()
        game:SetCooldown(false, nil)
    end)
end)

test("casting another spell", function()
    local game = NewFight()
    Check(game, { steps = 25, bytes = 0, lookups = 0 }, function()
        game:Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-id", 8044)
    end)
end)

test("120 action bar updates at once cause a single search of the bars", function()
    local game = NewFight()
    Check(game, { steps = 3500, bytes = 750, lookups = 0 }, function()
        for slot = 1, 120 do game:Fire("ACTIONBAR_SLOT_CHANGED", slot) end
        game:AdvanceTo(game.time + 1)
    end)
end)

test("nothing runs while nothing happens", function()
    local game = NewFight()
    game:SetStacks(5)
    game:CastStormstrikeAt(10)
    game:AdvanceTo(11)
    equal(CountSteps(function() game:AdvanceTo(600) end), 0, "steps in 10 minutes")
    equal(#game.timers, 0, "timers left waiting")
end)
