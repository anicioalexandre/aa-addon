-- Finds a spell on the default action bars and plays the retail proc glow over it.
-- The glow is our own frame, so Blizzard's secure buttons are never modified.

local _, ns = ...

local BARS = {
    "ActionButton", "MultiBarBottomLeftButton", "MultiBarBottomRightButton",
    "MultiBarRightButton", "MultiBarLeftButton", "MultiBar5Button",
    "MultiBar6Button", "MultiBar7Button",
}
local BUTTONS_PER_BAR = 12
local GLOW_SIZE = 1.4 -- relative to the button, same as Blizzard's

local tracked = {} -- [spell name] = { on = bool, buttons = { [button] = true } }
local glows = {}   -- [button] = glow frame

local function GetGlow(button)
    local glow = glows[button]
    if not glow then
        glow = CreateFrame("Frame", nil, button, "ActionButtonSpellAlertTemplate")
        local width, height = button:GetSize()
        glow:SetSize(width * GLOW_SIZE, height * GLOW_SIZE)
        glow:SetPoint("CENTER", button)
        glows[button] = glow
    end
    return glow
end

local function StartGlow(button)
    local glow = GetGlow(button)
    if glow:IsShown() then return end
    glow:Show()
    glow.ProcStartAnim:Play() -- the template starts the loop when this ends
end

local function StopGlow(button)
    local glow = glows[button]
    if not glow then return end
    glow.ProcStartAnim:Stop()
    glow.ProcLoop:Stop()
    glow:Hide()
end

-- Name of the spell in an action slot, whether placed directly or through a macro.
local function SpellInSlot(slot)
    local kind, id, subType = GetActionInfo(slot)
    if id and (kind == "spell" or (kind == "macro" and subType == "spell")) then
        return C_Spell.GetSpellName(id)
    end
end

local function Scan()
    local found = {}
    for name in pairs(tracked) do found[name] = {} end

    for _, bar in ipairs(BARS) do
        for i = 1, BUTTONS_PER_BAR do
            local button = _G[bar .. i]
            local name = button and button.action and SpellInSlot(button.action)
            if name and found[name] then found[name][button] = true end
        end
    end

    for name, spell in pairs(tracked) do
        if spell.on then
            for button in pairs(spell.buttons) do
                if not found[name][button] then StopGlow(button) end
            end
            for button in pairs(found[name]) do StartGlow(button) end
        end
        spell.buttons = found[name]
    end
end

-- Bar events come in bursts, so scan once on the next frame.
local scanQueued = false
local function QueueScan()
    if scanQueued then return end
    scanQueued = true
    C_Timer.After(0, function()
        scanQueued = false
        Scan()
    end)
end

local SCAN_EVENTS = {
    "PLAYER_ENTERING_WORLD", "SPELLS_CHANGED", "ACTIONBAR_SLOT_CHANGED",
    "ACTIONBAR_PAGE_CHANGED", "UPDATE_BONUS_ACTIONBAR",
}

-- Returns a function that turns the glow for a spell on or off.
function ns.CreateButtonGlow(spellID)
    if not next(tracked) then
        for _, event in ipairs(SCAN_EVENTS) do ns.On(event, QueueScan) end
    end
    local spell = { on = false, buttons = {} }
    tracked[C_Spell.GetSpellName(spellID)] = spell

    return function(on)
        if spell.on == on then return end
        spell.on = on
        for button in pairs(spell.buttons) do
            if on then StartGlow(button) else StopGlow(button) end
        end
    end
end
