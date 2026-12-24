-- Number placement tests with a simulated game (mirror world, co-op).
-- Run from the mod folder with Lua 5.3 or LuaJIT: lua tests/render_test.lua

package.path = "./?.lua;" .. package.path

local SCREEN_WIDTH = 480
local OFFSET_X, OFFSET_Y = 10, -17

local world = { mirror = false, players = {}, entities = {}, drawn = {}, frame = 0 }

local VectorMeta = {}
VectorMeta.__index = VectorMeta
function VectorMeta.Distance(a, b) return math.sqrt((a.X - b.X) ^ 2 + (a.Y - b.Y) ^ 2) end
function Vector(x, y) return setmetatable({ X = x, Y = y }, VectorMeta) end

EntityType = { ENTITY_PICKUP = 5 }
PickupVariant = { PICKUP_COLLECTIBLE = 100 }
ModCallbacks = { MC_POST_NEW_ROOM = 1, MC_POST_RENDER = 2, MC_POST_UPDATE = 3, MC_POST_GAME_STARTED = 4, MC_PRE_GAME_EXIT = 5 }

local room = { IsMirrorWorld = function() return world.mirror end }
local level = {
    GetCurrentRoomIndex = function() return 84 end,
    GetRoomByIdx = function(_, _, dimension) return dimension <= 0 and "normal" or "other" .. dimension end,
}
local game = {
    GetRoom = function() return room end,
    GetLevel = function() return level end,
    GetHUD = function() return { IsVisible = function() return true end } end,
    IsPaused = function() return false end,
    GetFrameCount = function() return world.frame end,
    GetNumPlayers = function() return #world.players end,
}
function Game() return game end
function GetPtrHash(object) return object end

Isaac = {
    ConsoleOutput = function() end,
    DebugString = function() end,
    GetRoomEntities = function() return world.entities end,
    GetPlayer = function(index) return world.players[index + 1] end,
    GetScreenWidth = function() return SCREEN_WIDTH end,
    -- the real function does not know about the mirror world either
    WorldToScreen = function(pos) return Vector(SCREEN_WIDTH / 2 + (pos.X - 320) * 0.65, 135 + (pos.Y - 280) * 0.65) end,
    RenderText = function() end,
    RenderScaledText = function(text, x, y, scaleX, _, red)
        if red == 1.0 then table.insert(world.drawn, { text = text, x = x, y = y, scale = scaleX }) end
    end,
}

local mod
function RegisterMod()
    mod = { callbacks = {}, HasData = function() return false end }
    function mod:AddCallback(id, fn) self.callbacks[id] = fn end
    return mod
end

dofile("main.lua")

local function pickup(x, y, group)
    local entity = { Type = 5, Variant = 100, SubType = 1, InitSeed = #world.entities + 1, OptionsPickupIndex = group, Position = Vector(x, y) }
    function entity:ToPickup() return self end
    function entity:Exists() return true end
    function entity:IsDead() return false end
    function entity:IsShopItem() return false end
    table.insert(world.entities, entity)
end
local function player(x, y, isGhost)
    return { Position = Vector(x, y), IsCoopGhost = function() return isGhost == true end }
end

-- one line per number, e.g. "1@188,118"
local function draw()
    world.drawn = {}
    mod.callbacks[ModCallbacks.MC_POST_NEW_ROOM]()
    mod.callbacks[ModCallbacks.MC_POST_RENDER]()
    local lines = {}
    for _, number in ipairs(world.drawn) do
        table.insert(lines, string.format("%s@%.0f,%.0f", number.text, number.x - OFFSET_X, number.y - OFFSET_Y))
    end
    table.sort(lines)
    return table.concat(lines, " ")
end

local results, failed = {}, 0
local function check(name, actual, expected)
    local ok = actual == expected
    if not ok then failed = failed + 1 end
    table.insert(results, (ok and "ok   " or "FAIL ") .. name .. (ok and "" or ": expected [" .. expected .. "], got [" .. actual .. "]"))
end

-- Mirror world: both items are left of the center, so they must appear right of it
pickup(200, 280, 1)
pickup(240, 280, 1)
world.players = { player(220, 300) }
check("normal world draws at the item", draw(), "1@162,135 1@188,135")
world.mirror = true
check("mirror world draws at the flipped item", draw(), "1@292,135 1@318,135")
mod.Config["showNearbyOnly"] = false
check("mirror world flips with Show Nearby Only off", draw(), "1@292,135 1@318,135")
mod.Config["showNearbyOnly"] = true
world.mirror = false

-- Co-op: group 1 on the left, group 2 on the right
world.entities = {}
pickup(120, 280, 1)
pickup(160, 280, 1)
pickup(480, 280, 2)
pickup(520, 280, 2)
local nearLeft, nearRight = "1@110,135 1@136,135", "2@344,135 2@370,135"
world.players = { player(140, 300) }
check("single player near a group", draw(), nearLeft)
world.players = { player(320, 160) }
check("nobody near a group", draw(), "")
world.players = { player(320, 160), player(140, 300) }
check("only the second player is near", draw(), nearLeft)
world.players = { player(140, 300), player(500, 300) }
check("two players near different groups", draw(), nearLeft .. " " .. nearRight)
world.players = { player(140, 300), player(150, 300) }
check("two players near the same group draw it once", draw(), nearLeft)
world.players = { player(320, 160), player(140, 300, true) }
check("co-op ghosts do not count", draw(), "")
world.players = {}
check("no players", draw(), "")

mod.Config["highlighting"] = true
mod.Config["showNearbyOnly"] = false
world.players = { player(320, 160), player(500, 300) }
draw()
local scales = {}
for _, number in ipairs(world.drawn) do scales[number.text] = math.max(scales[number.text] or 0, number.scale) end
check("highlighting follows the second player", scales["2"] > 1.5 and scales["1"] < 1 and "yes" or "no", "yes")
mod.Config["showScreenDebug"] = true
check("screen debug works", pcall(draw) and "yes" or "no", "yes")

local report = table.concat(results, "\n") .. "\n" .. (failed == 0 and "ALL PASSED" or failed .. " FAILED")
print(report)
if failed > 0 then error(report, 0) end
return report
