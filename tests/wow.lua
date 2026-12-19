-- A stand-in for the parts of WoW the addon uses. It loads the real addon files in
-- .toc order, then lets a test play out events and look at what is on screen.
-- Calling a widget method that is not listed here is an error, so typos are caught.

local LIGHTNING_BOLT, CHAIN_LIGHTNING, STORMSTRIKE = 403, 421, 17364
local HIDDEN = "<hidden in combat>"
local ART_STAGES = { [1028136] = 1, [1028137] = 2, [1028138] = 3, [1028139] = 4, [450927] = 5 }

local SPELL_NAMES = {
    [LIGHTNING_BOLT] = "Lightning Bolt", -- rank 1
    [10391] = "Lightning Bolt",          -- rank 7
    [CHAIN_LIGHTNING] = "Chain Lightning",
    [STORMSTRIKE] = "Stormstrike",
    [8044] = "Earth Shock",
}

local Game = {}
Game.__index = Game

---------------------------------------------------------------------------
-- Widgets
---------------------------------------------------------------------------

local function Widget(methods)
    return {
        __index = function(_, key)
            if methods[key] then return methods[key] end
            -- Fields like ProcLoop start with "Proc"; everything else capitalized is a method.
            if key:match("^%u") and not key:match("^Proc") then
                error("widget method not in tests/wow.lua: " .. key, 2)
            end
        end,
    }
end

local function ignore() end

local Animation = Widget({
    SetOrder = ignore, SetDuration = ignore, SetSmoothing = ignore,
    SetScale = ignore, SetFromAlpha = ignore, SetToAlpha = ignore,
})

local AnimationGroup = Widget({
    SetLooping = function(self, mode) self.looping = mode end,
    CreateAnimation = function() return setmetatable({}, Animation) end,
    Play = function(self) self.playing = true end,
    Stop = function(self) self.playing = false end,
    IsPlaying = function(self) return self.playing end,
})

local function NewAnimationGroup()
    return setmetatable({ playing = false }, AnimationGroup)
end

local Texture = Widget({
    SetAllPoints = ignore,
    CreateAnimationGroup = NewAnimationGroup,
    SetTexture = function(self, file) self.file = file end,
})

local function FrameType(game)
    return Widget({
        RegisterEvent = function(self, event) self.events[event] = "all" end,
        RegisterUnitEvent = function(self, event, unit) self.events[event] = unit end,
        SetScript = function(self, name, fn)
            assert(name == "OnEvent", "unexpected script " .. name)
            self.onEvent = fn
            game.eventFrame = self
        end,
        SetSize = ignore,
        SetPoint = ignore,
        GetSize = function() return 45, 45 end,
        SetAlpha = function(self, alpha) self.alpha = alpha end,
        IsShown = function(self) return self.shown end,
        Show = function(self)
            self.shown = true
            if self.onToggle then self.onToggle(true) end
        end,
        Hide = function(self)
            if self.shown and self.onToggle then self.onToggle(false) end
            self.shown = false
        end,
        CreateAnimationGroup = function(self)
            self.animation = NewAnimationGroup()
            return self.animation
        end,
        CreateTexture = function(self)
            self.texture = setmetatable({}, Texture)
            game.rays = self
            return self.texture
        end,
    })
end

---------------------------------------------------------------------------
-- WoW's global functions
---------------------------------------------------------------------------

local function InstallGlobals(game)
    local frameType = FrameType(game)

    UIParent = setmetatable({}, frameType)
    function CreateFrame(kind, _, parent, template)
        assert(kind == "Frame")
        local frame = setmetatable({ shown = true, events = {} }, frameType)
        if template then
            assert(template == "ActionButtonSpellAlertTemplate", "unexpected template " .. template)
            frame.shown = false
            frame.ProcStartAnim, frame.ProcLoop = NewAnimationGroup(), NewAnimationGroup()
            frame.onToggle = function(on)
                game.glowing[parent.name] = on or nil
                table.insert(game.glowLog, { time = game.time, button = parent.name, on = on })
            end
        end
        return frame
    end

    for _, bar in ipairs({ "ActionButton", "MultiBarBottomLeftButton" }) do
        for i = 1, 12 do
            local slot = bar == "ActionButton" and i or 60 + i
            _G[bar .. i] = setmetatable({ name = bar .. i, action = slot }, frameType)
        end
    end

    C_Spell = {
        GetSpellName = function(id) return SPELL_NAMES[id] end,
        GetSpellInfo = function(spell)
            if spell == "Lightning Bolt" then return { castTime = game.lightningBolt } end
            if spell == CHAIN_LIGHTNING then return { castTime = game.chainLightning } end
            error("unexpected spell lookup: " .. tostring(spell))
        end,
        GetSpellCooldown = function(id)
            assert(id == STORMSTRIKE)
            return {
                isActive = game.onCooldown, isOnGCD = game.onGCD,
                startTime = HIDDEN, duration = HIDDEN,
            }
        end,
    }
    C_UnitAuras = {
        GetPlayerAuraBySpellID = function() return game.realBuff end,
    }
    C_Timer = {
        After = function(delay, fn)
            table.insert(game.timers, { time = game.time + delay, fn = fn })
        end,
    }
    function GetSpellBaseCooldown(id)
        assert(id == STORMSTRIKE)
        return 8000, 1500
    end
    function GetActionInfo(slot)
        local action = game.slots[slot]
        if action then return unpack(action) end
    end
    function GetTime() return game.time end
    function InCombatLockdown() return game.startsInCombat end
    function UnitClass() return "Player", game.class end
    function issecretvalue(value) return value == HIDDEN end
    function strtrim(text) return (text:gsub("^%s+", ""):gsub("%s+$", "")) end
    function print(text) table.insert(game.chat, text) end
    SlashCmdList = {}
end

local function LoadAddon()
    local ns = {}
    for line in io.lines("aa-addon.toc") do
        local path = line:gsub("%s+$", ""):gsub("\\", "/")
        if path:match("%.lua$") then
            assert(loadfile(path))("aa-addon", ns)
        end
    end
end

---------------------------------------------------------------------------
-- What tests use
---------------------------------------------------------------------------

Game.STORMSTRIKE = STORMSTRIKE
Game.HIDDEN = HIDDEN

-- Starts the game and logs in. By default Lightning Bolt is a macro on button 2,
-- Earth Shock is on button 3 and Stormstrike is on button 5.
function Game.new(options)
    options = options or {}
    local game = setmetatable({
        class = options.class or "SHAMAN",
        startsInCombat = options.inCombat or false,
        time = 0, timers = {}, chat = {},
        glowing = {}, glowLog = {},
        lightningBolt = 2174, chainLightning = 2174,
        onCooldown = false, onGCD = nil,
        slots = {
            [1] = { "item", 17364 },
            [2] = { "macro", 10391, "spell" },
            [3] = { "spell", 8044 },
            [5] = { "spell", STORMSTRIKE },
        },
    }, Game)
    InstallGlobals(game)
    LoadAddon()
    game:Fire("PLAYER_ENTERING_WORLD")
    game:AdvanceTo(1)
    return game
end

-- Sends an event the addon registered for. Events for other units are not delivered.
function Game:Fire(event, ...)
    local unit = self.eventFrame.events[event]
    if unit and (unit == "all" or unit == (...)) then
        self.eventFrame.onEvent(self.eventFrame, event, ...)
    end
end

-- Moves the clock, running timers due before that moment. A timer set "now" with no
-- delay runs on the next frame, so it only runs once the clock moves on.
function Game:AdvanceTo(time)
    while true do
        local nextIndex
        for i, timer in ipairs(self.timers) do
            if timer.time < time and (not nextIndex or timer.time < self.timers[nextIndex].time) then
                nextIndex = i
            end
        end
        if not nextIndex then break end
        local timer = table.remove(self.timers, nextIndex)
        self.time = math.max(self.time, timer.time)
        timer.fn()
    end
    self.time = time
end

function Game:StartFight() self:Fire("PLAYER_REGEN_DISABLED") end
function Game:EndFight() self:Fire("PLAYER_REGEN_ENABLED") end

function Game:SetCastTimes(lightningBolt, chainLightning)
    self.lightningBolt, self.chainLightning = lightningBolt, chainLightning
    self:Fire("UNIT_AURA", "player")
end

function Game:SetStacks(stacks, hastePercent)
    local base = 2500 / (1 + (hastePercent or 15) / 100)
    self:SetCastTimes(math.floor(base * (1 - 0.2 * stacks) + 0.5), math.floor(base + 0.5))
end

function Game:SetCooldown(active, onGCD)
    self.onCooldown, self.onGCD = active, onGCD
    self:Fire("SPELL_UPDATE_COOLDOWN")
end

-- Follows the order seen in game: global cooldown, cast, then the real cooldown.
function Game:CastStormstrikeAt(time)
    self:AdvanceTo(time)
    self:SetCooldown(true, true)
    self:Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-id", STORMSTRIKE)
    self.onGCD = false
    self:AdvanceTo(time + 0.05)
end

function Game:Type(input) SlashCmdList.AAADDON(input) end

-- The stage of rays on screen: 0 when hidden, 1 to 5 otherwise.
function Game:RaysShown()
    if not self.rays.shown then return 0 end
    return assert(ART_STAGES[self.rays.texture.file], "unknown art on screen")
end

function Game:RaysPulse() return self.rays.animation.playing end
function Game:RaysAlpha() return self.rays.alpha end

-- Names of the glowing buttons, for example "ActionButton2 ActionButton5".
function Game:Glowing()
    local names = {}
    for name in pairs(self.glowing) do table.insert(names, name) end
    table.sort(names)
    return table.concat(names, " ")
end

return Game
