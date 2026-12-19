-- Stormstrike: glow its button when a dodge or parry resets the cooldown.

local _, ns = ...
if select(2, UnitClass("player")) ~= "SHAMAN" then return end

local STORMSTRIKE = 17364
local COOLDOWN = GetSpellBaseCooldown(STORMSTRIKE) / 1000

-- Ready this long after the cast means it was reset. Normal cooldowns show up as
-- ready about 0.3s early, and a reset in the last second is not worth a glow.
local RESET_BEFORE = COOLDOWN - 1
-- While a global cooldown is running, the game reports whichever ends last. Near the
-- end of Stormstrike's own cooldown that looks like a reset, so be stricter then.
local RESET_BEFORE_ON_GCD = COOLDOWN - 2

local GlowStormstrike = ns.CreateButtonGlow(STORMSTRIKE)

local castTime = 0
local onCooldown = false -- its own cooldown has been seen running since the last cast
local testing = false

-- Cooldown times are hidden in combat, but these two flags are not.
local function ReadCooldown()
    local info = C_Spell.GetSpellCooldown(STORMSTRIKE)
    if not info then return false, false end
    return info.isActive, info.isOnGCD == true
end

local function CheckRunning()
    local active, onGCD = ReadCooldown()
    if active and not onGCD then onCooldown = true end
end

ns.On("UNIT_SPELLCAST_SUCCEEDED", function(_, _, spellID)
    if issecretvalue(spellID) or spellID ~= STORMSTRIKE then return end
    GlowStormstrike(false)
    castTime = GetTime()
    onCooldown = false
    C_Timer.After(0, CheckRunning) -- the cooldown is up to date one frame later
end, "player")

-- Every reset sends this event, and isOnGCD is only reliable while handling it.
ns.On("SPELL_UPDATE_COOLDOWN", function()
    local active, onGCD = ReadCooldown()
    if active and not onGCD then
        onCooldown = true
        return
    end
    if not onCooldown then return end

    local elapsed = GetTime() - castTime
    if elapsed < (onGCD and RESET_BEFORE_ON_GCD or RESET_BEFORE) then
        onCooldown = false
        if ns.inCombat then GlowStormstrike(true) end
    elseif not onGCD then
        onCooldown = false -- ended normally
    end
end)

ns.On("PLAYER_REGEN_ENABLED", function()
    if not testing then GlowStormstrike(false) end
end)

ns.OnCommand("test", function()
    if testing then return end
    testing = true
    GlowStormstrike(true)
    C_Timer.After(8, function()
        testing = false
        GlowStormstrike(false)
    end)
end)

ns.OnCommand("debug", function()
    local active, onGCD = ReadCooldown()
    ns.Print(string.format("Stormstrike: on cooldown: %s, global cooldown only: %s",
        tostring(active), tostring(onGCD)))
end)
