local hs = rawget(_G, "hs")
local logging = require("clickthrough.logging")
local utils = require("clickthrough.utils")
local target = require("clickthrough.target")
local ax_utils = require("clickthrough.ax_utils")

local log = logging.log
local clickLogger
local debugTimer
local watchdogTimer
local lastClickTime = 0

-- Topmost visible window (including popup/dropdown menus) at the given
-- position, as CGWindowID, or nil if it cannot be determined.
local function topWindowIdAt(pos)
    local ok, list = pcall(function() return hs.window.list() end)
    if not ok or type(list) ~= "table" then
        return nil
    end
    for _, w in ipairs(list) do
        local layer = w.kCGWindowLayer or 0
        local alpha = w.kCGWindowAlpha or 1
        local b = w.kCGWindowBounds
        -- normal windows up to popup menus (101), ignoring the Dock (20)
        if b and alpha > 0 and layer >= 0 and layer <= 101 and layer ~= 20 then
            if pos.x >= b.X and pos.x <= b.X + b.Width
            and pos.y >= b.Y and pos.y <= b.Y + b.Height then
                return w.kCGWindowNumber
            end
        end
    end
    return nil
end

-- Apps in which click-through is disabled entirely.
-- Match by app name or bundle ID, e.g.:
--   ["Some App"] = true,
--   ["com.example.SomeApp"] = true,
local EXCLUDED_APPS = {
}

local function isExcludedApp(app)
    if not app then
        return false
    end
    local okName, name = pcall(function() return app:name() end)
    local okId, bundleID = pcall(function() return app:bundleID() end)
    return (okName and name and EXCLUDED_APPS[name])
        or (okId and bundleID and EXCLUDED_APPS[bundleID])
        or false
end

local function appForElement(elem)
    local ok, pid = pcall(function() return elem:pid() end)
    if ok and pid then
        return hs.application.applicationForPID(pid)
    end
    return nil
end

-- true if another window (e.g. an open dropdown menu) lies above `win` at `pos`
local function isCovered(win, pos)
    local topId = topWindowIdAt(pos)
    if topId == nil then
        return false
    end
    local ok, winId = pcall(function() return win:id() end)
    return ok and winId ~= nil and topId ~= winId
end

local function shouldDisableClickThrough()
    local frontmost = hs.window.frontmostWindow()
    if not frontmost then
        return false
    end

    local ok, isFullScreen = pcall(function()
        return frontmost:isFullScreen()
    end)
    if ok and isFullScreen then
        return true
    end

    local okApp, app = pcall(function()
        return frontmost:application()
    end)
    if okApp and app and utils.getAxAttribute(app, "AXFullScreen", false) then
        return true
    end

    return false
end

local function onClick(event)
    if shouldDisableClickThrough() then
        log("Skipping click-through: fullscreen mode detected")
        return false
    end

    local now = hs.timer.secondsSinceEpoch()
    if (now - lastClickTime) < 0.05 then
        return false
    end
    lastClickTime = now

    local mouseCursorType = hs.mouse.currentCursorType()
    local cursorName = tostring(mouseCursorType or "")
    local skipOnCursor = {
        operationNotAllowedCursor = true,
        contextualMenuCursor = true,
        closedHandCursor = true,
        crosshairCursor = true,
        disappearingItemCursor = true,
        dragCopyCursor = true,
        dragLinkCursor = true,
        resizeDownCursor = true,
        resizeLeftCursor = true,
        resizeLeftRightCursor = true,
        resizeRightCursor = true,
        resizeUpCursor = true,
        resizeUpDownCursor = true,
        unknown = true,
        unknownCursor = true,
    }

    log("mouseCursorType: " .. cursorName)
    if cursorName ~= "" and skipOnCursor[cursorName] then
        log("Skip on mouseCursorType: " .. cursorName)
        return false
    end

    local mousePos = hs.mouse.absolutePosition()
    local targetResult = target.findTarget(mousePos)
    if not targetResult then
        log("No window or AX element under mouse")
        return false
    end

    if targetResult.kind == "window" then
        local win = targetResult.win
        local okApp, winApp = pcall(function() return win:application() end)
        if okApp and isExcludedApp(winApp) then
            log("Skip: excluded app (" .. (winApp:name() or "?") .. ")")
            return false
        end
        local ok, subrole = pcall(function()
            return win:subrole()
        end)
        if ok and subrole == "AXDialog" then
            log("Skip: target window is a dialog (" .. (win:title() or "?") .. ")")
            return false
        end

        local SKIP_FOR_WINDOW_TITLES = {
            ["Sharing Indicator"] = true,
        }

        local frontmost = hs.window.frontmostWindow()
        local winTitle = win:title() or "-Untitled-"
        if win:id() == (frontmost and frontmost:id()) then
            log("Clicked already-focused window: " .. (win:title() or "Untitled"))
        elseif SKIP_FOR_WINDOW_TITLES[winTitle] then
            log("Skip: special window: " .. winTitle)
            return false
        elseif isCovered(win, mousePos) then
            log("Skip: window is covered at click position (popup/menu?)")
            return false
        else
            win:focus()
            log("Focused window: " .. (win:title() or "Untitled"))
        end
    else
        local elem = targetResult.elem
        local role = utils.getAxAttribute(elem, "AXRole") or "AXUIElement"
        local title = utils.getAxAttribute(elem, "AXTitle") or role

        local MENU_ROLES = {
            AXMenu = true,
            AXMenuItem = true,
            AXMenuBar = true,
            AXMenuBarItem = true,
        }
        if MENU_ROLES[role] then
            log("Skip: clicked menu element (" .. role .. ")")
            return false
        end

        local elemApp = appForElement(elem)
        if isExcludedApp(elemApp) then
            log("Skip: excluded app (" .. (elemApp:name() or "?") .. ")")
            return false
        end

        local axWin = ax_utils.findAxWindowAncestor(elem)
        if axWin then
            local subrole = utils.getAxAttribute(axWin, "AXSubrole")
            if subrole == "AXDialog" then
                log("Skip: AX element is inside a dialog (" .. title .. ")")
                return false
            end

            local parentWin = ax_utils.hsWindowFromAxWindow(axWin)
            if parentWin then
                local frontmost = hs.window.frontmostWindow()
                if parentWin:id() ~= (frontmost and frontmost:id()) then
                    if isCovered(parentWin, mousePos) then
                        log("Skip: window is covered at click position (popup/menu?)")
                        return false
                    end
                    parentWin:focus()
                    log("Raised parent window: " .. (parentWin:title() or "Untitled"))
                end
            end
        end

        -- No AXFocused write: the real click passes through and focuses the element itself.
        -- Writing it on every click made browsers/Electron apps scroll the element into view
        -- (window jumps to the top) and can switch on Full Keyboard Access (issue #8).
    end

    return false
end

local function start()
    if clickLogger then
        return
    end

    clickLogger = hs.eventtap.new({ hs.eventtap.event.types.leftMouseDown }, function(event)
        return onClick(event)
    end)
    clickLogger:start()
    log("Click-through event tap started", "INFO")

    debugTimer = hs.timer.new(10, function()
        local enabled = clickLogger and clickLogger:isEnabled()
        log(string.format("Event tap health check — isEnabled: %s", tostring(enabled)), "DEBUG")
    end)
    debugTimer:start()
    log("Debug health-check timer started (10 s interval)", "DEBUG")

    watchdogTimer = hs.timer.new(5, function()
        if clickLogger and not clickLogger:isEnabled() then
            log("Event tap was disabled by macOS watchdog — restarting", "WARN")
            clickLogger:start()
        end
    end)
    watchdogTimer:start()
    log("Watchdog timer started (5 s interval)", "INFO")
end

local function stop()
    if watchdogTimer then
        watchdogTimer:stop()
        watchdogTimer = nil
    end
    if debugTimer then
        debugTimer:stop()
        debugTimer = nil
    end
    if clickLogger then
        clickLogger:stop()
        clickLogger = nil
    end
end

return {
    start = start,
    stop = stop,
}
