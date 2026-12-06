-- Blizzard native Player/Target/Totem/CastingBar hide & restore bridge for the standalone HUD.
local _, toolbox = ...
local Safe = toolbox.Safe

local Bridge = {}
toolbox.HUDNativeBridge = Bridge

local nativeHider
local nativeOwned, nativeUncertain, nativeDisowned = {}, {}, {}
local nativeFrameNotice
local nativeSyncPending = false
local nativeCastOwned, nativeCastDisowned, nativeCastWaiting
local nativeCastOverlayHooked = false

local function nativeCastParent(frame)
    local ok, parent = pcall(frame.GetParent, frame)
    if not ok or not Safe.readable(parent) or not parent then return false end
    if parent == UIParent or parent == _G.PlayerFrame then return true end
    for _, name in ipairs({"BottomManagedFrameContainer", "PlayerBottomManagedFrameContainer"}) do
        local container = _G[name]
        if container then
            if parent == container then return true end
            local childOK, child = pcall(function() return container.BottomManagedLayoutContainer end)
            if childOK and Safe.readable(child) and child and parent == child then return true end
        end
    end
    return false
end

local function updateNativeCast(hud, replace)
    if Safe.inCombat() then nativeSyncPending = true; return false end
    if not replace then
        local frame = nativeCastOwned
        if frame then
            local ok, current = pcall(function() return frame.showCastbar end)
            if not ok or not Safe.readable(current) then nativeSyncPending = true; return false end
            local overlay = _G.OverlayPlayerCastingBarFrame
            local overlayOK, overlayActive = pcall(function() return overlay and overlay.showCastbar end)
            if not overlayOK or not Safe.readable(overlayActive) then nativeSyncPending = true; return false end
            if current == false and not overlayActive then
                if not nativeCastParent(frame) then
                    nativeCastOwned, nativeCastDisowned, nativeCastWaiting = nil, nil, nil
                    return true
                end
                local restored = pcall(frame.SetAndUpdateShowCastbar, frame, true)
                if not restored then nativeSyncPending = true; return false end
            end
        end
        nativeCastOwned, nativeCastDisowned, nativeCastWaiting = nil, nil, nil
        return true
    end
    local frame = _G.PlayerCastingBarFrame
    if not frame or not hud or not hud.tftCast then return true end
    local ok, forbidden, current = pcall(function()
        return type(frame.IsForbidden) == "function" and frame:IsForbidden(), frame.showCastbar
    end)
    if not ok or not Safe.readable(forbidden) or forbidden or not Safe.readable(current)
        or type(current) ~= "boolean" or type(frame.SetAndUpdateShowCastbar) ~= "function" then
        nativeSyncPending = true
        return false
    end
    if not nativeCastParent(frame) then
        if nativeCastOwned == frame then nativeCastOwned, nativeCastDisowned = nil, frame end
        nativeSyncPending = true
        return false
    end
    if nativeCastOwned == frame then
        if current then nativeCastOwned, nativeCastDisowned = nil, frame; return false end
        return true
    end
    if nativeCastDisowned == frame then return false end
    local overlay = _G.OverlayPlayerCastingBarFrame
    local overlayOK, overlayActive = pcall(function() return overlay and overlay.showCastbar end)
    if not overlayOK or not Safe.readable(overlayActive) then nativeSyncPending = true; return false end
    if not current then
        if overlayActive then nativeCastWaiting = frame end
        return true
    end
    if not pcall(frame.SetAndUpdateShowCastbar, frame, false) then
        nativeSyncPending = true
        return false
    end
    local verified, actual = pcall(function() return frame.showCastbar end)
    if verified and Safe.readable(actual) and actual == false then
        nativeCastOwned, nativeCastWaiting = frame, nil
        return true
    end
    nativeSyncPending = true
    return false
end

local function hookNativeCastOverlay(getState)
    local overlay = _G.OverlayPlayerCastingBarFrame
    if nativeCastOverlayHooked or not overlay or type(hooksecurefunc) ~= "function"
        or type(overlay.EndReplacingPlayerBar) ~= "function" then return end
    local ok = pcall(hooksecurefunc, overlay, "EndReplacingPlayerBar", function()
        local hud, enabled = getState()
        if not enabled or not hud or not hud:IsShown() or not hud.tftCast then return end
        local frame = _G.PlayerCastingBarFrame
        if frame ~= nativeCastOwned and frame ~= nativeCastWaiting then return end
        if Safe.inCombat() then nativeCastOwned, nativeCastWaiting = nil, frame; nativeSyncPending = true; return end
        local currentOK, current = pcall(function() return frame.showCastbar end)
        if currentOK and Safe.readable(current) and current == true and nativeCastParent(frame) then
            if pcall(frame.SetAndUpdateShowCastbar, frame, false) then
                nativeCastOwned, nativeCastWaiting = frame, nil
            else nativeSyncPending = true end
        end
    end)
    nativeCastOverlayHooked = ok
end

function Bridge.update(hud, getState, replace, keepCast)
    if Safe.inCombat() then nativeSyncPending = true; return false end
    if replace and hud and not hud.tftReplacementReady then
        local restored = Bridge.update(hud, getState, false, true)
        if restored then nativeFrameNotice = "HUD 信息不可用，已保留系统头像框" end
        return false
    end
    nativeSyncPending = false
    hookNativeCastOverlay(getState)
    local castOK = updateNativeCast(hud, replace or keepCast)
    if not replace then
        local failed = not castOK
        for _, frames in ipairs({nativeOwned, nativeUncertain}) do
            for frame, original in pairs(frames) do
                local ok, parent = pcall(frame.GetParent, frame)
                if not ok or not Safe.readable(parent) then
                    failed = true
                elseif parent == nativeHider then
                    local restored = pcall(frame.SetParent, frame, original)
                    local verified, actual = pcall(frame.GetParent, frame)
                    if restored and verified and Safe.readable(actual) and actual == original then
                        frames[frame] = nil
                    else
                        failed = true
                    end
                else
                    frames[frame] = nil
                end
            end
        end
        if not failed then nativeDisowned = {} else nativeSyncPending = true end
        nativeFrameNotice = failed and (castOK and "系统头像框恢复失败" or "系统施法条恢复失败") or nil
        return not failed
    end
    if not nativeHider then
        local ok, holder = pcall(CreateFrame, "Frame", nil, UIParent)
        if not ok or not holder then nativeSyncPending = true; nativeFrameNotice = "系统头像框未能全部隐藏"; return false end
        local hidden = pcall(holder.Hide, holder)
        if not hidden then nativeSyncPending = true; nativeFrameNotice = "系统头像框未能全部隐藏"; return false end
        nativeHider = holder
    end
    local complete = castOK
    local nativeFrames = {
        {name = "PlayerFrame", parent = UIParent},
        {name = "TargetFrame", parent = UIParent},
    }
    if Safe.playerClass() == "SHAMAN" then
        nativeFrames[#nativeFrames + 1] = {name = "TotemFrame", parent = _G.PlayerFrame, optional = true}
    end
    for _, definition in ipairs(nativeFrames) do
        local frame = _G[definition.name]
        if frame then
            local ok, parent, forbidden = pcall(function()
                return frame:GetParent(), type(frame.IsForbidden) == "function" and frame:IsForbidden()
            end)
            if not ok or not Safe.readable(parent) or not Safe.readable(forbidden) or forbidden then
                complete = false
            elseif nativeUncertain[frame] then
                if parent == nativeHider then nativeOwned[frame] = nativeUncertain[frame]
                else nativeDisowned[frame] = true; complete = false end
                nativeUncertain[frame] = nil
            elseif nativeOwned[frame] then
                if parent ~= nativeHider then
                    nativeOwned[frame] = nil
                    nativeDisowned[frame] = true
                    complete = false
                end
            elseif not nativeDisowned[frame] and definition.parent and parent == definition.parent then
                local changed = pcall(frame.SetParent, frame, nativeHider)
                local verified, actual = pcall(frame.GetParent, frame)
                if changed and verified and Safe.readable(actual) and actual == nativeHider then
                    nativeOwned[frame] = parent
                elseif changed and (not verified or not Safe.readable(actual)) then
                    nativeUncertain[frame], complete = parent, false
                else
                    complete = false
                end
            else
                complete = false
            end
        elseif not definition.optional then
            complete = false
        end
    end
    nativeSyncPending = not complete
    nativeFrameNotice = not complete and (castOK and "系统头像框未能全部隐藏" or "系统施法条未能隐藏") or nil
    return complete
end

function Bridge.getNotice()
    return nativeFrameNotice
end

function Bridge.isSyncPending()
    return nativeSyncPending
end

function Bridge.needsTotemRecheck()
    local frame = _G.TotemFrame
    return frame ~= nil and not nativeOwned[frame] and not nativeDisowned[frame]
end
