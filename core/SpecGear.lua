-- Spec gear: equip the equipment manager set tied to a spec when switching to it.
--
-- Forever's character sheet hides retail's "assign to spec" option, and the game doesn't
-- equip a set on a dual-spec switch. Its own tie can't be used either: it is made for
-- specializations, and each class in Forever has one, so a tie to spec 2 is lost at
-- logout (seen in game 2026-12-28). So this puts the option back in the set's menu,
-- keeps the ties itself in AAAddonGear (spec -> set id) and equips the set itself.
-- Spec here means the dual spec: 1 is Primary, 2 is Secondary.

local _, ns = ...

local waiting      -- the spec whose set goes on once combat ends
local equipping    -- the set being put on, to report how it went
local equippingFor -- the spec it is for
local gameAnswer   -- what UseEquipmentSet returned, kept for the log

local function TiedSet(group)
    return AAAddonGear and AAAddonGear[group]
end

-- The last few swaps that went wrong, in AAAddonGear.failedSwaps, to read after /reload.
local function Log(entry)
    AAAddonGear = AAAddonGear or {}
    local log = AAAddonGear.failedSwaps or {}
    AAAddonGear.failedSwaps = log
    log[#log + 1] = entry
    if #log > 5 then table.remove(log, 1) end
end

local function Equip(group)
    local setID = TiedSet(group)
    if not setID then return end
    local name, _, _, isEquipped = C_EquipmentSet.GetEquipmentSetInfo(setID)
    if not name then
        AAAddonGear[group] = nil -- the set was deleted
        return
    end
    if isEquipped then return end
    if InCombatLockdown() then
        waiting = group
        return
    end
    equipping, equippingFor = setID, group
    gameAnswer = C_EquipmentSet.UseEquipmentSet(setID)
    if not gameAnswer then
        -- Not seen in game yet. Logged in case the swap then never reports back.
        Log({ when = date("%Y-%m-%d %H:%M:%S"), set = name, spec = group,
            useEquipmentSetReturned = gameAnswer })
    end
end

ns.On("ACTIVE_TALENT_GROUP_CHANGED", function(group, previous)
    if not previous or previous == 0 or previous == group then return end -- 0 at login
    Equip(group)
end)

-- Armor can't be changed in combat. Specs can't be switched in combat either, so this
-- is only a safety net.
ns.On("PLAYER_REGEN_ENABLED", function()
    if not waiting then return end
    local group = waiting
    waiting = nil
    Equip(group)
end)

---------------------------------------------------------------------------
-- Reporting a swap that didn't go as planned
---------------------------------------------------------------------------

local SLOT_NAMES = {
    "Head", "Neck", "Shoulder", "Shirt", "Chest", "Waist", "Legs", "Feet", "Wrist",
    "Hands", "Ring 1", "Ring 2", "Trinket 1", "Trinket 2", "Back", "Main Hand",
    "Off Hand", "Relic", "Tabard",
}

-- A set's item locations: these three, or an item's place, as flags plus a slot number.
local EMPTY, IGNORED, MISSING = 0, 1, -1 -- EQUIPMENT_SET_EMPTY_SLOT and so on
local ON_PLAYER, IN_BAGS, IN_BANK = 0x100000, 0x200000, 0x400000 -- ITEM_INVENTORY_LOCATION_*

local function ItemName(id)
    if not id then return "an item" end
    return C_Item.GetItemNameByID(id) or ("item " .. id)
end

local function Where(location)
    if location == MISSING then return "not found" end
    if bit.band(location, IN_BANK) ~= 0 then return "in the bank" end
    if bit.band(location, IN_BAGS) ~= 0 then return "in your bags" end
    if bit.band(location, ON_PLAYER) ~= 0 then
        local name = SLOT_NAMES[location - ON_PLAYER]
        return name and ("worn as " .. name) or "on you"
    end
    return "somewhere unknown (" .. location .. ")"
end

-- One line for each slot that doesn't hold what the set wants, like
-- "Off Hand: Mace in the bank, wearing nothing".
local function SlotsOff(setID)
    local items = C_EquipmentSet.GetItemIDs(setID)
    local locations = C_EquipmentSet.GetItemLocations(setID)
    local ignored = C_EquipmentSet.GetIgnoredSlots(setID)
    local lines = {}
    for slot, name in ipairs(SLOT_NAMES) do
        local location, worn = locations[slot], GetInventoryItemID("player", slot)
        if location == EMPTY then
            if worn then
                lines[#lines + 1] = name .. ": should be empty, wearing " .. ItemName(worn)
            end
        elseif location and location ~= IGNORED and not ignored[slot] and worn ~= items[slot] then
            lines[#lines + 1] = string.format("%s: %s %s, wearing %s", name,
                ItemName(items[slot]), Where(location), worn and ItemName(worn) or "nothing")
        end
    end
    return lines
end

local function Look(setID)
    local _, _, _, isEquipped, numItems, numEquipped, numInInventory, numLost, numIgnored =
        C_EquipmentSet.GetEquipmentSetInfo(setID)
    return {
        allOn = isEquipped,
        counts = string.format("%s items: %s worn, %s in bags, %s lost, %s ignored",
            tostring(numItems), tostring(numEquipped), tostring(numInInventory),
            tostring(numLost), tostring(numIgnored)),
        slotsOff = SlotsOff(setID),
    }
end

-- Silent when the whole set went on. Otherwise it looks again a second later, since the
-- game may report before the last item is on, and names each slot still wrong.
ns.On("EQUIPMENT_SWAP_FINISHED", function(result, setID)
    if not equipping or setID ~= equipping then return end
    equipping = nil
    local name, _, _, isEquipped = C_EquipmentSet.GetEquipmentSetInfo(setID)
    if result and isEquipped then return end
    local entry = {
        when = date("%Y-%m-%d %H:%M:%S"), set = name, spec = equippingFor,
        gameSaidDone = result, useEquipmentSetReturned = gameAnswer,
        atFinish = Look(setID),
    }
    Log(entry)
    C_Timer.After(1, function()
        if not C_EquipmentSet.GetEquipmentSetInfo(setID) then return end -- deleted
        local later = Look(setID)
        entry.aSecondLater = later
        if later.allOn then return end
        ns.Print("couldn't put on all of your " .. tostring(name) .. " set"
            .. (#later.slotsOff == 0 and ", and the game didn't say which item." or ":"))
        for _, line in ipairs(later.slotsOff) do print("    " .. line) end
    end)
end)

---------------------------------------------------------------------------
-- The "use for spec" choice in a set's menu
---------------------------------------------------------------------------

-- The menu opens from the gear icon on a set's row, which is under the mouse while the
-- menu is built; the row holds the set's id.
local function SetUnderMouse()
    local focus = GetMouseFoci()[1]
    local row = focus and focus:GetParent()
    return row and row.setID
end

local function SpecLabel(group)
    if group == 1 then return DUAL_SPEC_PRIMARY or "Primary" end
    return DUAL_SPEC_SECONDARY or "Secondary"
end

Menu.ModifyMenu("MENU_PAPERDOLL_FRAME", function(_, rootDescription)
    local setID = SetUnderMouse()
    if not setID or GetNumSpecGroups() < 2 then return end

    local function IsSelected(group)
        return TiedSet(group) == setID
    end

    -- Choosing the selected spec again unties the set, like retail's menu. A tie the
    -- game made earlier would only show an icon that means nothing here, so it goes.
    local function SetSelected(group)
        AAAddonGear = AAAddonGear or {}
        AAAddonGear[group] = not IsSelected(group) and setID or nil
        if C_EquipmentSet.GetEquipmentSetAssignedSpec(setID) then
            C_EquipmentSet.UnassignEquipmentSetSpec(setID)
        end
    end

    rootDescription:CreateTitle(EQUIPMENT_SET_ASSIGN_TO_SPEC or "Assign to:")
    for group = 1, 2 do
        rootDescription:CreateRadio(SpecLabel(group), IsSelected, SetSelected, group)
    end
end)
