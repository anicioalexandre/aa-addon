-- Runs every test. From the repo folder: lua5.1 tests/run.lua

package.path = "tests/?.lua;" .. package.path

local FILES = { "maelstrom_test", "stormstrike_test", "core_test", "specbars_test", "specgear_test", "speclayout_test", "replay_test", "performance_test" }

local write = function(text) io.stdout:write(text, "\n") end -- the fake game replaces print
local passed, failed = 0, 0

function test(name, fn)
    local ok, problem = xpcall(fn, function(err)
        return type(err) == "table" and err.message or debug.traceback(tostring(err), 2)
    end)
    if ok then
        passed = passed + 1
        write("  ok    " .. name)
    else
        failed = failed + 1
        write("  FAIL  " .. name .. "\n        " .. problem:gsub("\n", "\n        "))
    end
end

function equal(actual, expected, what)
    if actual ~= expected then
        local line = debug.getinfo(2, "Sl")
        error({ message = string.format("%s:%d: %sexpected %s, got %s", line.short_src,
            line.currentline, what and what .. ": " or "", tostring(expected), tostring(actual)) })
    end
end

for _, file in ipairs(FILES) do
    write(file)
    require(file)
end

write(string.format("\n%d passed, %d failed", passed, failed))
os.exit(failed == 0 and passed > 0 and 0 or 1)
