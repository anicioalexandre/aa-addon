-- Shared plumbing: events, combat state and the /aa command.

local _, ns = ...

local frame = CreateFrame("Frame")
local listeners = {}
local commands = {}

ns.inCombat = InCombatLockdown()

-- Calls fn(...) with the event's arguments. Pass a unit to hear only about that unit.
function ns.On(event, fn, unit)
    if not listeners[event] then
        listeners[event] = {}
        if unit then
            frame:RegisterUnitEvent(event, unit)
        else
            frame:RegisterEvent(event)
        end
    end
    table.insert(listeners[event], fn)
end

frame:SetScript("OnEvent", function(_, event, ...)
    for _, fn in ipairs(listeners[event]) do fn(...) end
end)

-- Registered first, so every other listener already sees the new combat state.
ns.On("PLAYER_REGEN_DISABLED", function() ns.inCombat = true end)
ns.On("PLAYER_REGEN_ENABLED", function() ns.inCombat = false end)

function ns.Print(text)
    print("|cff3399ffaa-addon|r " .. text)
end

-- Adds a handler to "/aa <name>". Several files can share one name.
function ns.OnCommand(name, fn)
    commands[name] = commands[name] or {}
    table.insert(commands[name], fn)
end

SLASH_AAADDON1 = "/aa"
SlashCmdList.AAADDON = function(input)
    local handlers = commands[strtrim(input):lower()]
    if handlers then
        for _, fn in ipairs(handlers) do fn() end
    elseif next(commands) then
        ns.Print("/aa test previews the effects, /aa debug shows what the addon reads.")
    else
        ns.Print("nothing set up for this class yet.")
    end
end
