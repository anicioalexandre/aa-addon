-- Replays real fights recorded in WoW Forever on 2026-12-19 (client 1.60.1.71542).
-- Each line of the log holds what the game let addons read, and the event it came with:
--   CAST      cast times        SS        Stormstrike's cooldown flags
--   YOU CAST  a finished cast   MW BY ID  the real stacks, readable only out of combat

local Game = require("wow")

local function Replay(onLine)
    local game = Game.new()
    for line in io.lines("tests/fixtures/fights.log") do
        line = line:gsub("%s+$", "")
        local time, text = line:match("^([%d%.]+) [C%-] (.*)$")
        assert(time, "cannot read log line: " .. line)
        game:AdvanceTo(tonumber(time))

        local bolt, chain = text:match("^CAST: LB=(%d+) CL=(%d+)")
        if bolt then
            game.lightningBolt, game.chainLightning = tonumber(bolt), tonumber(chain)
        end
        local active, onGCD = text:match("^SS: active=(%a+) onGCD=(%a+)")
        if active then
            game.onCooldown = active == "true"
            game.onGCD = nil
            if onGCD ~= "nil" then game.onGCD = onGCD == "true" end
        end
        local spell = text:match("^YOU CAST .- id=(%d+)")
        if spell then
            game:Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-id", tonumber(spell))
        end
        if text == "--- combat start" then game:StartFight() end
        if text == "--- combat end" then game:EndFight() end

        local event = text:match("<([%u_]+)>$")
        if event == "UNIT_AURA" then
            game:Fire(event, "player")
        elseif event == "SPELL_UPDATE_COOLDOWN" then
            game:Fire(event)
        end
        if onLine then onLine(game, text, time) end
    end
    return game
end

test("recorded fights: stacks match the real buff after every fight", function()
    local fights, compared, inCombat = 0, 0, false
    Replay(function(game, text, time)
        if text == "--- combat start" then inCombat = true end
        if text == "--- combat end" then inCombat, fights = false, fights + 1 end
        local real = text:match("^MW BY ID: stacks=(%d)")
        if real and not inCombat then
            compared = compared + 1
            equal(game:RaysShown(), tonumber(real), "at " .. time)
        end
    end)
    equal(fights, 12, "fights")
    equal(compared, 10, "fights that ended with stacks")
end)

test("recorded fights: Stormstrike glows at exactly the 5 real resets", function()
    local starts, stops = {}, {}
    for _, change in ipairs(Replay().glowLog) do
        if change.button == "ActionButton5" then
            table.insert(change.on and starts or stops, string.format("%.3f", change.time))
        end
    end
    equal(table.concat(starts, " "), "275.431 277.448 414.152 461.114 471.185", "glow on")
    equal(table.concat(stops, " "), "276.331 281.000 417.887 462.932 473.369", "glow off")
end)
