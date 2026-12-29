-- Spec bars: each of the two dual specs keeps its own action bars.
--
-- The game shares one set of bars between both specs. On a switch, the bars are saved
-- as the spec you left, and the ones saved for the spec you joined are put back. A spec
-- with nothing saved yet keeps the bars as they are, so it starts as a copy.

local _, ns = ...

local LAST_SLOT = 180 -- action bars 1 to 8, the bonus bars and the totem bar

local joining -- the spec whose bars go back once its spells are learned

-- What a button holds: its kind and id, or nothing. A macro's id can be the spell it
-- shows, so a macro is kept by name instead. Saved as { kind, id }.
local function ReadSlot(slot)
    local kind, id = GetActionInfo(slot)
    if kind == "macro" then id = C_ActionBar.GetActionText(slot) end
    return kind, id
end

-- Updates the saved bars in place, keeping the entries of buttons that didn't move, so
-- a switch makes new tables only for buttons that changed.
local function Save(group)
    AAAddonBars = AAAddonBars or {}
    local bars = AAAddonBars[group] or {}
    AAAddonBars[group] = bars
    for slot = 1, LAST_SLOT do
        local kind, id = ReadSlot(slot)
        local saved = bars[slot]
        if not kind then
            bars[slot] = nil
        elseif not saved or saved[1] ~= kind or saved[2] ~= id then
            bars[slot] = { kind, id }
        end
    end
end

-- Spells are matched by name: the game swaps some spells for a version of the same
-- spell on its own when the spec changes (Ghost Wolf), and that should be left alone.
local function Matches(kind, id, wanted)
    if not kind or not wanted then return not kind and not wanted end
    if kind ~= wanted[1] then return false end
    if id == wanted[2] then return true end
    return kind == "spell" and C_Spell.GetSpellName(id) == C_Spell.GetSpellName(wanted[2])
end

local function Describe(action)
    local kind, id = action[1], action[2]
    if kind == "spell" then return C_Spell.GetSpellName(id) or "spell " .. id end
    if kind == "item" then return C_Item.GetItemNameByID(id) or "item " .. id end
    if kind == "macro" then return "macro " .. tostring(id) end
    return kind .. " " .. tostring(id)
end

local function PickUpAction(action)
    local kind, id = action[1], action[2]
    if kind == "spell" then
        C_Spell.PickupSpell(id)
    elseif kind == "item" then
        C_Item.PickupItem(id)
    elseif kind == "macro" then
        PickupMacro(id)
    elseif kind == "summonmount" then
        local _, spellID = C_MountJournal.GetMountInfoByID(id)
        if spellID then C_Spell.PickupSpell(spellID) end
    end
end

-- True when the action ended up on the cursor. A spell this spec doesn't know or an
-- item no longer in the bags can't be picked up.
local function PickUp(action)
    return pcall(PickUpAction, action) and GetCursorInfo() ~= nil
end

local function PutBack(group)
    local saved = AAAddonBars and AAAddonBars[group]
    if not saved then return end

    ClearCursor()
    local missing
    for slot = 1, LAST_SLOT do
        local wanted = saved[slot]
        local kind, id = ReadSlot(slot)
        if not Matches(kind, id, wanted) then
            if not wanted then
                PickupAction(slot)
            elseif PickUp(wanted) then
                PlaceAction(slot) -- whatever was there moves to the cursor
            else
                missing = missing or {}
                table.insert(missing, Describe(wanted)) -- the slot is left as it is
            end
            ClearCursor()
        end
    end

    if missing then
        ns.Print("couldn't put back on your bars: " .. table.concat(missing, ", ") .. ".")
    end
end

local function PutBackJoined()
    if not joining or InCombatLockdown() then return end
    local group = joining
    joining = nil
    PutBack(group)
end

-- Seen in game: the bars still hold the old spec's buttons when this arrives, and the
-- new spec's talent spells are learned right after it.
ns.On("ACTIVE_TALENT_GROUP_CHANGED", function(group, previous)
    if not previous or previous == 0 or previous == group then return end -- 0 at login
    Save(previous)
    joining = group
end)

-- Arrives once the switch is complete and the new spec's spells are known.
ns.On("SPELLS_CHANGED", PutBackJoined)

-- Bars can't be changed in combat. Specs can't be switched in combat either, so this
-- is only a safety net.
ns.On("PLAYER_REGEN_ENABLED", PutBackJoined)
