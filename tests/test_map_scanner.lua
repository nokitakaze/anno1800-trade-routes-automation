local T = require("tests/lib/t");
local Serp = require("trade_route_automation/serp/lighttools");
local Regions = require("trade_route_automation/_regions");

local TARGET = { SessionID = 3, IslandID = 2, AreaIndex = 1 };
local FOREIGN = { SessionID = 3, IslandID = 3, AreaIndex = 1 };
local TARGET_ID = Serp.AreatableToAreaID(TARGET);
local GRID = { min_x = 100, min_y = 100, max_x = 150, max_y = 150 };
local OLD_SCAN = { ["120,120"] = "land" };

local function setup(terrain)
    local currentArea = { ID = TARGET };
    local costs = {};
    local visited, writes, events = {}, {}, {};
    local saved = { [tostring(TARGET_ID)] = OLD_SCAN, Target = OLD_SCAN };
    local quote;
    local env = setmetatable({
        ts = {
            Area = { Current = currentArea },
            SessionCamera = { ToWorldPos = function(x, y)
                visited[#visited + 1] = { x, y };
                currentArea.ID, quote = terrain(x, y);
            end },
            Target = { DestructionPayback = { Empty = true }, DestructionCosts = { Empty = true } },
            BuildMode = { Costs = costs },
        },
        game = {
            startMouseMode = function() end,
            startBuild = function(guid)
                costs.Empty = guid == 0 or quote == nil;
                costs.MoneyCost = quote;
            end,
        },
    }, { __index = _G });

    local modules = {
        ["serp/lighttools"] = Serp,
        ["_regions"] = Regions,
        ["anno_interface"] = {
            Region_Current = function() return "NW"; end,
            Area_CityName = function() return "Target"; end,
        },
        ["utils_cache"] = {
            Get = function(_, _, areaID) return saved[tostring(areaID)]; end,
            Set = function(key, getScan, region, island, step)
                writes[#writes + 1] = { key, region, island, step };
                saved[tostring(island)] = getScan();
            end,
        },
    };
    env.require = function(name)
        return modules[name:match("^trade_route_automation/(.+)$")] or {};
    end;
    modules.mod_map_scanner = assert(loadfile("trade_route_automation/mod_map_scanner.lua", "t", env))();
    local hl = assert(loadfile("trade_route_automation/mod_map_scanner_hl.lua", "t", env))();
    modules.mod_map_scanner_hl = hl;
    hl.Region_AllAreas_Get = function() return { [TARGET_ID] = GRID }; end;
    local ui = assert(loadfile("trade_route_automation/ui_cmds.lua", "t", env))();
    ui.L = {
        logf = function() end,
        log = function() end,
    };
    ui.AreaRescan.Events[1] = function(region, areaID)
        events[#events + 1] = { region, areaID };
    end;

    return {
        run = function(fn)
            local co = coroutine.create(fn);
            repeat
                local ok, result, water = coroutine.resume(co);
                if not ok or coroutine.status(co) == "dead" then
                    return ok, result, water;
                end
            until false;
        end,
        rescan = function() ui.AreaRescan.impl(20); end,
        detect = function() return hl.Area.WaterPoints.Detect(ui.L, hl.Region_AllAreas_Get(), "NW", TARGET_ID, 15); end,
        clearIDCache = function() saved[tostring(TARGET_ID)] = nil; end,
        saved = saved, writes = writes, events = events, visited = visited,
    };
end

T.test("map scanner: wrong island cannot start the rescan or replace either cache entry", function()
    local f = setup(function() return FOREIGN, 3; end);
    local ok, err = f.run(f.rescan);

    T.falsy(ok);
    T.truthy(err:find("no confirmed start", 1, true));
    T.len(f.writes, 0);
    T.len(f.events, 0);
    T.eq(f.saved[tostring(TARGET_ID)], OLD_SCAN);
    T.eq(f.saved.Target, OLD_SCAN);
    T.len(f.visited, 16, "only seed probes inside the rectangle; no DFS");
    for _, point in ipairs(f.visited) do
        T.truthy(point[1] >= GRID.min_x and point[1] <= GRID.max_x);
        T.truthy(point[2] >= GRID.min_y and point[2] <= GRID.max_y);
    end
end);

T.test("map scanner: even a matching ID over water cannot start DFS or fill a cache miss", function()
    local f = setup(function() return TARGET, 20; end);
    f.clearIDCache();
    local ok, scan, water = f.run(f.detect);

    T.truthy(ok, scan);
    T.nil_(scan);
    T.len(water, 0);
    T.len(f.writes, 0);
    T.nil_(f.saved[tostring(TARGET_ID)]);
end);

T.test("map scanner: finds a confirmed seed at the grid edge and refreshes both caches", function()
    local f = setup(function(x, y)
        if x == 150 and y == 100 then return TARGET, 3; end
        return FOREIGN, nil;
    end);
    local ok, err = f.run(f.rescan);

    T.truthy(ok, err);
    T.deep_eq(f.visited[1], { 120, 150 }, "middle column is still preferred");
    T.deep_eq(f.writes, {
        { "areaScanner_dfs", "NW", TARGET_ID, 20 },
        { "areaScanner_dfs", "NW", "Target", "20" },
    });
    T.eq(f.saved[tostring(TARGET_ID)]["150,100"], "land");
    T.eq(f.saved[tostring(TARGET_ID)], f.saved.Target);
    T.deep_eq(f.events, { { "NW", TARGET_ID } });
end);
