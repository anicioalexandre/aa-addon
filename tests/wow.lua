-- A stand-in for the parts of WoW the addon uses. It loads the real addon files in
-- .toc order, then lets a test play out events and look at what is on screen.
-- Calling a widget method that is not listed here is an error, so typos are caught.

local LIGHTNING_BOLT, CHAIN_LIGHTNING, STORMSTRIKE = 403, 421, 17364
local HIDDEN = "<hidden in combat>"
local ART_STAGES = { [1028136] = 1, [1028137] = 2, [1028138] = 3, [1028139] = 4, [450927] = 5 }

local ELEMENTAL_MASTERY = 16166
local GHOST_WOLF = { 1238640, 2645 } -- the game uses a different one in each spec
local SADDLE, HORSE_SPELL = 21, 23214

local SPELL_NAMES = {
    [LIGHTNING_BOLT] = "Lightning Bolt", -- rank 1
    [10391] = "Lightning Bolt",          -- rank 7
    [CHAIN_LIGHTNING] = "Chain Lightning",
    [STORMSTRIKE] = "Stormstrike",
    [8044] = "Earth Shock",
    [8005] = "Healing Wave",
    [ELEMENTAL_MASTERY] = "Elemental Mastery",
    [GHOST_WOLF[1]] = "Ghost Wolf",
    [GHOST_WOLF[2]] = "Ghost Wolf",
}
local ITEM_NAMES = {
    [6887] = "Spotted Yellowtail", [17364] = "Scrap",
    [1001] = "Storm Axe", [1002] = "Storm Mace", [1003] = "Healing Mace",
    [1004] = "Totem Shield", [1005] = "Tidal Charm",
}

-- Talent spells, known only in their own spec. Spec 1 is Enhancement, spec 2 Elemental.
local SPEC_SPELLS = {
    { STORMSTRIKE, GHOST_WOLF[1] },
    { ELEMENTAL_MASTERY, GHOST_WOLF[2] },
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
    C_ActionBar = {
        GetActionText = function(slot)
            local action = game.slots[slot]
            return action and action.name
        end,
    }

    -- Dragging buttons: the cursor holds one action at a time.
    function GetCursorInfo()
        if game.cursor then return game.cursor[1], game.cursor[2] end
    end
    function ClearCursor() game.cursor = nil end
    local function SlotChanged(slot)
        game:Fire("ACTIONBAR_SLOT_CHANGED", slot)
    end
    function PickupAction(slot)
        game.cursor, game.slots[slot] = game.slots[slot], nil
        SlotChanged(slot)
    end
    function PlaceAction(slot)
        if not game.cursor then return end
        game.slots[slot], game.cursor = game.cursor, game.slots[slot]
        SlotChanged(slot)
    end
    C_Spell.PickupSpell = function(id)
        if id == HORSE_SPELL then
            game.cursor = { "summonmount", SADDLE }
        elseif game.known[id] then
            game.cursor = { "spell", id }
        end
    end
    function PickupMacro(name)
        local spell = game.macros[name]
        if spell then game.cursor = { "macro", spell, "spell", name = name } end
    end
    C_Item = {
        PickupItem = function(id)
            if game.bags[id] then game.cursor = { "item", id } end
        end,
        GetItemNameByID = function(id) return ITEM_NAMES[id] end,
    }
    C_MountJournal = {
        GetMountInfoByID = function(id)
            if id == SADDLE then return "Horse", HORSE_SPELL end
        end,
    }

    -- Equipment manager sets: game.sets[id] = { name = "enh", items = { [16] = id } },
    -- with 0 for a slot the set leaves empty. ignored[slot] marks a slot left out of
    -- the set, and where[slot] says why an item can't go on: "bank", "missing", or
    -- "stuck" (in the bags, but the game won't put it on). fails makes the game report
    -- the swap as failed, late makes it report before the gear is on, and refuses makes
    -- UseEquipmentSet return false. game.wearing is the id of the set worn, and
    -- game.worn[slot] the item in each slot.
    -- gameTie is the game's own tie to a spec, left over from before; the addon only
    -- clears it. The game's functions to make or look up ties are left out on purpose.
    local function Location(set, slot)
        local item = set.items and set.items[slot]
        if not item then return end
        if set.ignored and set.ignored[slot] then return 1 end
        if item == 0 then return 0 end
        local where = set.where and set.where[slot]
        if where == "missing" then return -1 end
        if where == "bank" then return 0x400000 + slot end
        for wornSlot, worn in pairs(game.worn) do
            if worn == item then return 0x100000 + wornSlot end
        end
        return 0x200000 + 0x100 + slot -- bag 1
    end
    local function CountLost(set)
        local lost = 0
        if not set.where then return lost end -- no new table, for the performance tests
        for _, where in pairs(set.where) do
            if where == "missing" then lost = lost + 1 end
        end
        return lost
    end
    C_EquipmentSet = {
        GetEquipmentSetAssignedSpec = function(id) return game.sets[id].gameTie end,
        UnassignEquipmentSetSpec = function(id) game.sets[id].gameTie = nil end,
        GetEquipmentSetInfo = function(id)
            local set = game.sets[id]
            if not set then return end
            local lost = CountLost(set)
            return set.name, 132627, id, game.wearing == id, 17, 17 - lost, 0, lost, 0
        end,
        GetItemIDs = function(id)
            local items = {}
            for slot, item in pairs(game.sets[id].items or {}) do items[slot] = item end
            return items
        end,
        GetItemLocations = function(id)
            local locations = {}
            for slot in pairs(game.sets[id].items or {}) do
                locations[slot] = Location(game.sets[id], slot)
            end
            return locations
        end,
        GetIgnoredSlots = function(id)
            local ignored = {}
            for slot in pairs(game.sets[id].ignored or {}) do ignored[slot] = true end
            return ignored
        end,
        -- The swap finishes a moment later. Items that can't go on are left off.
        UseEquipmentSet = function(id)
            assert(not game.inCombat, "armor can't be changed in combat")
            local set = game.sets[id]
            if set.refuses then return false end
            table.insert(game.equipped, set.name)
            C_Timer.After(0, function()
                local function PutOn()
                    local allOn = not set.fails
                    for slot, item in pairs(set.items or {}) do
                        if set.where and set.where[slot] then
                            allOn = false
                        elseif not (set.ignored and set.ignored[slot]) then
                            game.worn[slot] = item ~= 0 and item or nil
                        end
                    end
                    game.wearing = allOn and id or nil
                end
                if set.late then C_Timer.After(0.5, PutOn) else PutOn() end
                game:Fire("EQUIPMENT_SWAP_FINISHED", not set.fails, id)
            end)
            return true
        end,
    }
    function GetInventoryItemID(unit, slot)
        assert(unit == "player")
        return game.worn[slot]
    end
    function date(format) return "2026-12-29 12:00:00" end
    -- Only band, for numbers that are never negative.
    bit = {
        band = function(a, b)
            local result, place = 0, 1
            while a > 0 and b > 0 do
                if a % 2 == 1 and b % 2 == 1 then result = result + place end
                a, b, place = math.floor(a / 2), math.floor(b / 2), place * 2
            end
            return result
        end,
    }
    Menu = {
        ModifyMenu = function(tag, fn)
            assert(tag == "MENU_PAPERDOLL_FRAME", "unexpected menu " .. tag)
            game.setMenu = fn
        end,
    }
    function GetMouseFoci() return { game.mouseOver } end

    -- Edit Mode: its list of layouts, presets first, and which one is active. Choosing
    -- a layout makes the game send an event that Blizzard's Edit Mode code applies;
    -- here it is simply made active.
    EditModeManagerFrame = {
        layoutInfo = game.layoutInfo,
        IsShown = function() return game.editModeOpen end,
    }
    C_EditMode = {
        SetActiveLayout = function(index)
            assert(not game.inCombat, "layouts can't be changed in combat")
            assert(game.layoutInfo.layouts[index], "no layout " .. tostring(index))
            game.layoutInfo.activeLayout = index
            table.insert(game.layoutsChosen, game.layoutInfo.layouts[index].layoutName)
        end,
    }
    EventRegistry = {
        RegisterCallback = function(_, event, fn)
            assert(event == "EditMode.Exit", "unexpected callback " .. event)
            game.onEditModeExit = fn
        end,
    }
    function GetNumSpecGroups() return game.specGroups end

    function GetTime() return game.time end
    function InCombatLockdown() return game.inCombat end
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

-- Starts the game and logs in, in spec 1. By default Lightning Bolt is a macro named
-- "Bolt" on button 2, Earth Shock is on button 3 and Stormstrike is on button 5.
-- options.savedBars, savedGear and savedLayouts stand for the addon's saved data from an
-- earlier session.
function Game.new(options)
    options = options or {}
    local game = setmetatable({
        class = options.class or "SHAMAN",
        inCombat = options.inCombat or false,
        time = 0, timers = {}, chat = {},
        glowing = {}, glowLog = {},
        lightningBolt = 2174, chainLightning = 2174,
        onCooldown = false, onGCD = nil,
        slots = {
            [1] = { "item", 17364 },
            [2] = { "macro", 10391, "spell", name = "Bolt" },
            [3] = { "spell", 8044 },
            [5] = { "spell", STORMSTRIKE },
        },
        specGroup = 1,
        known = {},
        bags = { [6887] = true, [17364] = true },
        macros = { Bolt = 10391, Burst = ELEMENTAL_MASTERY },
        sets = {}, equipped = {}, worn = {},
        specGroups = 2, -- 1 until dual spec is learned
        layoutInfo = {
            layouts = {
                { layoutName = "Modern" }, { layoutName = "Classic" }, -- presets
                { layoutName = "Melee" }, { layoutName = "Healer" },
            },
            activeLayout = 3,
        },
        layoutsChosen = {}, editModeOpen = false,
    }, Game)
    for id in pairs(SPELL_NAMES) do game.known[id] = true end
    for _, id in ipairs(SPEC_SPELLS[2]) do game.known[id] = nil end
    AAAddonBars = options.savedBars
    AAAddonGear = options.savedGear
    AAAddonLayouts = options.savedLayouts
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

function Game:StartFight()
    self.inCombat = true
    self:Fire("PLAYER_REGEN_DISABLED")
end

function Game:EndFight()
    self.inCombat = false
    self:Fire("PLAYER_REGEN_ENABLED")
end

-- Follows the order seen in game on 2026-12-28: after a 5 second cast the old spec's
-- talent spells are forgotten, the switch event arrives, the new spec's spells are
-- learned, and SPELLS_CHANGED comes last. The game shares one set of bars between
-- specs, and the only button it changes is Ghost Wolf, to the new spec's version.
-- When it does that wasn't seen, so it happens at the hardest moment for the addon:
-- before the switch event, while the addon still reads the bars as the old spec's.
-- Pass stopBeforeSpellsChanged to look at the moment between the last two steps.
function Game:SwitchSpec(group, stopBeforeSpellsChanged)
    local previous = self.specGroup
    self:AdvanceTo(self.time + 5)
    for _, id in ipairs(SPEC_SPELLS[previous]) do self.known[id] = nil end
    for slot, action in pairs(self.slots) do
        if action[1] == "spell" and SPELL_NAMES[action[2]] == "Ghost Wolf" then
            self.slots[slot] = { "spell", GHOST_WOLF[group] }
        end
    end
    self.specGroup = group
    self:Fire("ACTIVE_TALENT_GROUP_CHANGED", group, previous)
    for _, id in ipairs(SPEC_SPELLS[group]) do self.known[id] = true end
    if stopBeforeSpellsChanged then return end
    self:Fire("SPELLS_CHANGED")
    self:AdvanceTo(self.time + 1)
end

-- Puts an action on a button by hand, e.g. { "spell", 8005 }; nil empties it.
function Game:SetSlot(slot, action)
    self.slots[slot] = action
    self:Fire("ACTIONBAR_SLOT_CHANGED", slot)
end

-- What a button holds, for example "spell Stormstrike", "macro Bolt" or "empty".
function Game:Slot(slot)
    local action = self.slots[slot]
    if not action then return "empty" end
    local kind, id = action[1], action[2]
    local name = action.name or kind == "spell" and SPELL_NAMES[id] or kind == "item" and ITEM_NAMES[id]
    return kind .. " " .. tostring(name or id)
end

-- Opens the menu of a set in the equipment manager, from the gear icon on its row, and
-- returns the addon's part of it: { title = "..." } or { text = "...", selected = bool,
-- click = fn }. Blizzard's own "Edit" entry isn't included.
function Game:OpenSetMenu(setID)
    local row = { setID = setID }
    self.mouseOver = setID and { GetParent = function() return row end }
    local entries = {}
    local description = {
        CreateTitle = function(_, text) table.insert(entries, { title = text }) end,
        CreateRadio = function(_, text, isSelected, setSelected, data)
            table.insert(entries, {
                text = text,
                selected = isSelected(data),
                click = function() setSelected(data) end,
            })
        end,
    }
    self.setMenu(nil, description)
    self.mouseOver = nil
    return entries
end

-- Ties a set to a spec the way a player would, through its menu.
function Game:TieSet(setID, specName)
    for _, entry in ipairs(self:OpenSetMenu(setID)) do
        if entry.text == specName then return entry.click() end
    end
    error("no menu entry " .. specName)
end

-- The name of the active Edit Mode layout.
function Game:Layout()
    return self.layoutInfo.layouts[self.layoutInfo.activeLayout].layoutName
end

-- Picks a layout by name in Edit Mode, the way a player would.
function Game:PickLayout(name)
    for index, layout in ipairs(self.layoutInfo.layouts) do
        if layout.layoutName == name then
            self.layoutInfo.activeLayout = index
            return
        end
    end
    error("no layout " .. name)
end

function Game:OpenEditMode() self.editModeOpen = true end

function Game:CloseEditMode()
    self.editModeOpen = false
    self.onEditModeExit()
end

Game.GHOST_WOLF = GHOST_WOLF
Game.ELEMENTAL_MASTERY = ELEMENTAL_MASTERY
Game.SADDLE = SADDLE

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
