-- Spell art near the character, with the same size, fade and pulse as retail's.

local _, ns = ...

local WIDTH, HEIGHT = 204.8, 102.4

local function AddPulse(frame)
    local pulse = frame:CreateAnimationGroup()
    pulse:SetLooping("REPEAT")
    for order, scale in ipairs({ 1.08, 1 / 1.08 }) do
        local step = pulse:CreateAnimation("Scale")
        step:SetOrder(order)
        step:SetDuration(0.5)
        step:SetSmoothing("IN_OUT")
        step:SetScale(scale, scale)
    end
    return pulse
end

local function AddFadeIn(texture)
    local group = texture:CreateAnimationGroup()
    local fade = group:CreateAnimation("Alpha")
    fade:SetFromAlpha(0)
    fade:SetToAlpha(1)
    fade:SetDuration(0.2)
    return group
end

-- x and y are measured from the center of the screen to the bottom of the art.
function ns.CreateOverlay(x, y, scale)
    local frame = CreateFrame("Frame", nil, UIParent)
    frame:SetSize(WIDTH * scale, HEIGHT * scale)
    frame:SetPoint("BOTTOM", UIParent, "CENTER", x, y)
    frame:Hide()

    local texture = frame:CreateTexture(nil, "ARTWORK")
    texture:SetAllPoints()
    local pulse = AddPulse(frame)
    local fadeIn = AddFadeIn(texture)

    local overlay = {}

    function overlay.Show(file, alpha, pulsing)
        texture:SetTexture(file)
        frame:SetAlpha(alpha)
        if not frame:IsShown() then
            frame:Show()
            fadeIn:Play()
        end
        if pulsing ~= pulse:IsPlaying() then
            if pulsing then pulse:Play() else pulse:Stop() end
        end
    end

    function overlay.Hide()
        pulse:Stop()
        frame:Hide()
    end

    return overlay
end
