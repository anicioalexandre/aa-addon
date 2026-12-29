-- Spec layout: each dual spec keeps its own Edit Mode layout.
--
-- The game keeps one active layout per specialization, and each class in Forever has
-- one, so the layout stays put on a dual-spec switch. On a switch, the active layout is
-- remembered as the spec you left, and the one remembered for the spec you joined is
-- made active again. Layouts are kept by name, since their numbers shift when one is
-- added or deleted. Saved per character in AAAddonLayouts (spec -> layout name).

local _, ns = ...

local joining -- the spec whose layout goes back once the switch is done

-- Edit Mode's own list: the preset layouts first, then the saved ones. activeLayout is
-- a place in that whole list, and so is what C_EditMode.SetActiveLayout takes.
local function Layouts()
    local info = EditModeManagerFrame.layoutInfo
    if info then return info.layouts, info.activeLayout end
end

local function ActiveName()
    local layouts, active = Layouts()
    local layout = layouts and layouts[active]
    return layout and layout.layoutName
end

local function Find(name)
    local layouts = Layouts()
    if not layouts then return nil end
    for index, layout in ipairs(layouts) do
        if layout.layoutName == name then return index end
    end
end

-- Only the game's own Edit Mode code applies the layout, once it hears about the change,
-- so the action bars it moves are never touched by addon code. It doesn't happen in
-- combat, or while Edit Mode is open, where it could throw away unsaved changes.
local function PutBack()
    if not joining or InCombatLockdown() or EditModeManagerFrame:IsShown() then return end
    local group = joining
    joining = nil

    local name = AAAddonLayouts and AAAddonLayouts[group]
    if not name or name == ActiveName() then return end
    local index = Find(name)
    if index then
        C_EditMode.SetActiveLayout(index)
    else
        ns.Print("couldn't find your Edit Mode layout \"" .. name .. "\".")
    end
end

ns.On("ACTIVE_TALENT_GROUP_CHANGED", function(group, previous)
    if not previous or previous == 0 or previous == group then return end -- 0 at login
    AAAddonLayouts = AAAddonLayouts or {}
    AAAddonLayouts[previous] = ActiveName()
    joining = group
end)

-- After the game has re-read its own layouts for the new spec (PLAYER_SPECIALIZATION_CHANGED
-- comes just before this in the 2026-12-28 log).
ns.On("SPELLS_CHANGED", PutBack)
ns.On("PLAYER_REGEN_ENABLED", PutBack)
EventRegistry:RegisterCallback("EditMode.Exit", PutBack)
