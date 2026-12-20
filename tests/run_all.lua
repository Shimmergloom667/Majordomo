-- Discovers and runs every `tests/*_test.lua` file in an isolated Lua 5.1 subprocess.
-- Run from the Majordomo repository root:
--   lua tests/run_all.lua
-- Optional substring filter:
--   lua tests/run_all.lua Mage

local SEP = string.sub(package.config, 1, 1)
local IS_WINDOWS = (SEP == "\\")
local FILTER = arg and arg[1] and string.lower(arg[1]) or nil

local function DiscoverTestFiles()
    local cmd = IS_WINDOWS and 'dir /b "tests\\*_test.lua" 2>nul' or 'ls tests/*_test.lua 2>/dev/null'
    local pipe = assert(io.popen(cmd, "r"), "Failed to list test files in tests/")
    local files = {}
    for line in pipe:lines() do
        local name = string.match(line, "([^/\\]+_test%.lua)%s*$")
        if name then
            if (not FILTER) or string.find(string.lower(name), FILTER, 1, true) then
                files[#files + 1] = "tests" .. SEP .. name
            end
        end
    end
    pipe:close()
    table.sort(files)
    return files
end

local function QuoteArg(str)
    if string.find(str, "%s") then
        return '"' .. str .. '"'
    end
    return str
end

local luaBin = (arg and arg[-1] and arg[-1] ~= "") and arg[-1] or "lua"
local testFiles = DiscoverTestFiles()
if #testFiles == 0 then
    io.stderr:write("No matching test files found in tests/\n")
    os.exit(1)
end

local passed = 0
local failed = {}

for i = 1, #testFiles do
    local path = testFiles[i]
    local cmd = QuoteArg(luaBin) .. " " .. QuoteArg(path)
    io.write(string.format("[%d/%d] %s ... ", i, #testFiles, path))
    io.flush()
    local status = os.execute(cmd)
    local ok = (status == 0) or (status == true)
    if ok then
        passed = passed + 1
    else
        failed[#failed + 1] = path
        io.write("FAILED\n")
    end
end

io.write(string.format("\nSummary: %d/%d test suites passed.\n", passed, #testFiles))
if #failed > 0 then
    io.stderr:write("Failed suites:\n")
    for i = 1, #failed do
        io.stderr:write("  - " .. failed[i] .. "\n")
    end
    os.exit(1)
end
