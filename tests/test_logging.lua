-- Run: lua tests/test_logging.lua from the repository root.
local root = debug.getinfo(1, "S").source:match("^@(.*)tests/[^/]*$") or ""
package.path = root .. "?.lua;" .. root .. "?/init.lua;" .. package.path

local originalOpen = io.open
local originalExecute = os.execute
local originalGetenv = os.getenv
local originalPrint = print
local enabledSetting = false
local openModes = {}
local writeCount = 0
local executeCount = 0
local printCount = 0

local fakeFile = {
    seek = function() return 0 end,
    close = function() end,
    write = function(_, line)
        writeCount = writeCount + 1
        return line
    end,
    flush = function() return true end,
}

io.open = function(_, mode)
    openModes[#openModes + 1] = mode
    return fakeFile
end
os.execute = function()
    executeCount = executeCount + 1
    return true
end
os.getenv = function(key)
    if key == "HOME" then
        return "/tmp/clickthrough-test-home"
    end
    return originalGetenv(key)
end
_G.print = function()
    printCount = printCount + 1
end
_G.hs = {
    settings = {
        get = function(key)
            assert(key == "apple-click-through.logging.enabled")
            return enabledSetting
        end,
    },
}

local failures = 0
local function check(name, ok)
    originalPrint((ok and "ok   " or "FAIL ") .. name)
    if not ok then failures = failures + 1 end
end

local logging = require("clickthrough.logging")
logging.log("disabled message")
logging.close()
check("disabled logging performs no file I/O", #openModes == 0 and executeCount == 0)
check("disabled logging does not print", printCount == 0)

enabledSetting = nil
package.loaded["clickthrough.logging"] = nil
logging = require("clickthrough.logging")
logging.log("enabled message")
check("logging is enabled when the setting is absent", writeCount == 1)
check("enabled logging opens the log file", openModes[1] == "r" and openModes[2] == "a")
logging.close()

io.open = originalOpen
os.execute = originalExecute
os.getenv = originalGetenv
_G.print = originalPrint

os.exit(failures == 0 and 0 or 1)
