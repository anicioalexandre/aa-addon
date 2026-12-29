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

local function TiedSet(group)
    return AAAddonGear and AAAddonGear[group]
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
    equipping = setID
    C_EquipmentSet.UseEquipmentSet(setID)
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

-- Silent when the whole set went on, one line otherwise.
ns.On("EQUIPMENT_SWAP_FINISHED", function(result, setID)
    if not equipping or setID ~= equipping then return end
    equipping = nil
    local name, _, _, isEquipped, _, _, _, numLost = C_EquipmentSet.GetEquipmentSetInfo(setID)
    if result and isEquipped then return end
    local text = "couldn't put on all of your " .. tostring(name) .. " set"
    if numLost and numLost > 0 then
        text = text .. string.format(" (%d item%s not found)", numLost, numLost == 1 and "" or "s")
    end
    ns.Print(text .. ".")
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
