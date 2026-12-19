-- Maelstrom Weapon: one stage of rays per stack, pulsing at 5 with a Lightning Bolt glow.

local _, ns = ...
if select(2, UnitClass("player")) ~= "SHAMAN" then return end

---------------------------------------------------------------------------
-- Settings: change a value, then /reload
---------------------------------------------------------------------------
local X = 0                -- left (negative) or right of the screen center
local Y = 102              -- height above the screen center
local SCALE = 1
local COMBAT_ALPHA = 1
local RESTING_ALPHA = 0.5  -- leftover stacks out of combat
---------------------------------------------------------------------------

local LIGHTNING_BOLT = 403
local CHAIN_LIGHTNING = 421
local MAELSTROM_BUFF = 408505
local MAX_STACKS = 5
local REDUCTION_PER_STACK = 0.2
local ART = { 1028136, 1028137, 1028138, 1028139, 450927 }

-- Looked up by name, this is the highest rank you know. Low ranks cast faster.
local lightningBolt = C_Spell.GetSpellName(LIGHTNING_BOLT)

local overlay = ns.CreateOverlay(X, Y, SCALE)
local GlowLightningBolt = ns.CreateButtonGlow(LIGHTNING_BOLT)

local stacks = 0
local testing = false

-- The buff is hidden in combat, but cast times are not. Each stack takes 20% off
-- Lightning Bolt. Chain Lightning has the same base cast time and is not affected,
-- so comparing the two leaves haste out of it.
local function ReadStacks()
    local bolt = C_Spell.GetSpellInfo(lightningBolt)
    local chain = C_Spell.GetSpellInfo(CHAIN_LIGHTNING)
    if not bolt or not chain then return 0 end
    if chain.castTime == 0 then return stacks end -- something else made both instant
    local reduction = 1 - bolt.castTime / chain.castTime
    local count = math.floor(reduction / REDUCTION_PER_STACK + 0.5)
    return math.max(0, math.min(MAX_STACKS, count))
end

local function Draw(count, inCombat)
    local full = inCombat and count == MAX_STACKS
    if count > 0 then
        overlay.Show(ART[count], inCombat and COMBAT_ALPHA or RESTING_ALPHA, full)
    else
        overlay.Hide()
    end
    GlowLightningBolt(full)
end

local function Refresh()
    stacks = ReadStacks()
    if not testing then Draw(stacks, ns.inCombat) end
end

local function OnAura()
    local count = ReadStacks()
    if count ~= stacks then Refresh() end
end

ns.On("UNIT_AURA", OnAura, "player")
ns.On("PLAYER_REGEN_DISABLED", Refresh)
ns.On("PLAYER_REGEN_ENABLED", Refresh)
ns.On("PLAYER_ENTERING_WORLD", Refresh)

ns.OnCommand("test", function()
    if testing then return end
    testing = true
    for count = 1, MAX_STACKS do
        C_Timer.After(count - 1, function() Draw(count, true) end)
    end
    C_Timer.After(MAX_STACKS + 3, function()
        testing = false
        Refresh()
    end)
end)

ns.OnCommand("debug", function()
    local bolt = C_Spell.GetSpellInfo(lightningBolt)
    local chain = C_Spell.GetSpellInfo(CHAIN_LIGHTNING)
    local real = "hidden in combat"
    if not ns.inCombat then
        local aura = C_UnitAuras.GetPlayerAuraBySpellID(MAELSTROM_BUFF)
        real = tostring(aura and aura.applications or 0)
    end
    ns.Print(string.format("Maelstrom: %d stacks, real buff: %s (Lightning Bolt %s ms, Chain Lightning %s ms)",
        ReadStacks(), real, tostring(bolt and bolt.castTime), tostring(chain and chain.castTime)))
end)
