local _, ns = ...

-- The route through this zone's quests (the Quest Tracker's numbers): from you to the nearest
-- stop, from there to the nearest one left, and so on. Quests at the same spot are one stop
-- (one number); a finished quest's spot is where it's handed in (the game's map says so).
-- The numbers stay put while you move: they change when your quests do (progress, accepted,
-- finished, handed in, another zone), or when you've been clearly nearer another first stop for
-- a few seconds (you went another way). Never that while frozen (the mouse over the list).

local route = {}
ns.questRoute = route

local SAME_STOP = 15 -- yards: quests this close are one stop
local CATCH_UP = 3 -- seconds clearly nearer another first stop: numbered again from where you are
local CLEARLY = 0.6 -- clearly nearer: under this share of the way to #1
local CLEARLY_YARDS = 40 -- and at least this many yards nearer

local current -- { key, stops = { { quests, x, y } } in route order, numbers = { [questID] = n } }
local otherSince -- since when another stop is clearly nearer than #1

local function Yards(ax, ay, bx, by)
	return math.sqrt((ax - bx) ^ 2 + (ay - by) ^ 2)
end

-- The map's size in yards (so a wide zone measures right), else a 1000-yard square.
local function Size(mapID)
	if not C_Map.GetMapWorldSize then
		return 1000, 1000
	end
	local width, height = C_Map.GetMapWorldSize(mapID) -- (not "x and f()": that keeps one value)
	if type(width) ~= "number" or type(height) ~= "number" or width <= 0 or height <= 0 then
		return 1000, 1000
	end
	return width, height
end

-- Where you are on the map, in yards (nil in places without a map position).
local function Player(mapID, width, height)
	local position = C_Map.GetPlayerMapPosition and C_Map.GetPlayerMapPosition(mapID, "player")
	local x, y = position and position.x, position and position.y
	if type(x) ~= "number" or type(y) ~= "number" then
		return nil
	end
	return x * width, y * height
end

-- The quests in `wanted` that are on the map, as stops (the ones at the same spot together).
local function Stops(mapID, wanted, width, height)
	local stops, seen = {}, {}
	local onMap = C_QuestLog.GetQuestsOnMap and C_QuestLog.GetQuestsOnMap(mapID)
	for _, info in ipairs(type(onMap) == "table" and onMap or {}) do
		local questID = info.questID
		if wanted[questID] and not seen[questID] and type(info.x) == "number" and type(info.y) == "number" then
			seen[questID] = true
			local x, y = info.x * width, info.y * height
			local stop
			for _, each in ipairs(stops) do
				if Yards(each.x, each.y, x, y) <= SAME_STOP then
					stop = each
					break
				end
			end
			if stop then
				table.insert(stop.quests, questID)
			else
				table.insert(stops, { quests = { questID }, x = x, y = y })
			end
		end
	end
	return stops
end

-- From (x, y) to the nearest stop, then from there to the nearest one left... (no position:
-- from the first).
local function Order(stops, x, y)
	local left, ordered = {}, {}
	for _, stop in ipairs(stops) do
		table.insert(left, stop)
	end
	if not x and #left > 0 then
		x, y = left[1].x, left[1].y
	end
	while #left > 0 do
		local best, bestYards = 1, math.huge
		for index, stop in ipairs(left) do
			local yards = Yards(x, y, stop.x, stop.y)
			if yards < bestYards then
				best, bestYards = index, yards
			end
		end
		local stop = table.remove(left, best)
		table.insert(ordered, stop)
		x, y = stop.x, stop.y
	end
	return ordered
end

local function Build(key, stops, mapID, x, y)
	stops = Order(stops, x, y)
	local numbers = {}
	for number, stop in ipairs(stops) do
		for _, questID in ipairs(stop.quests) do
			numbers[questID] = number
		end
	end
	if ns:IsDebugging("tracker") then
		local parts = {}
		for number, stop in ipairs(stops) do
			table.insert(parts, ("%d=%s@%d,%d"):format(number, table.concat(stop.quests, "+"), stop.x, stop.y))
		end
		ns:Debug("tracker", "route on map %s from %s,%s: %s", mapID, x and math.floor(x) or "?",
			y and math.floor(y) or "?", table.concat(parts, " "))
	end
	return { key = key, stops = stops, numbers = numbers }
end

-- What the numbers depend on: the zone, the quests, whether each is finished and how far along,
-- and where the map puts them (it may know later, or move one on to its next objective).
local function Key(mapID, quests, stops)
	local parts = { mapID }
	for _, stop in ipairs(stops) do
		table.insert(parts, ("@%s:%d,%d"):format(table.concat(stop.quests, "+"), math.floor(stop.x / 10), math.floor(stop.y / 10)))
	end
	for _, questID in ipairs(quests) do
		local have = 0
		for _, objective in ipairs(C_QuestLog.GetQuestObjectives(questID) or {}) do
			have = have + (tonumber(objective.numFulfilled) or 0) + (objective.finished and 1 or 0)
		end
		local finished = C_QuestLog.IsComplete and C_QuestLog.IsComplete(questID) and "f" or ""
		table.insert(parts, questID .. finished .. ":" .. have)
	end
	table.sort(parts, function(a, b)
		return tostring(a) < tostring(b)
	end)
	return table.concat(parts, ",")
end

-- [questID] = its number on the route through `quests` on mapID (the zone you're in). Quests not
-- on that map have none. frozen: no renumbering because you moved.
function route.Numbers(mapID, quests, frozen)
	if not mapID or #quests == 0 then
		current, otherSince = nil, nil
		return {}
	end
	local width, height = Size(mapID)
	local x, y = Player(mapID, width, height)
	local wanted = {}
	for _, questID in ipairs(quests) do
		wanted[questID] = true
	end
	local stops = Stops(mapID, wanted, width, height)
	local key = Key(mapID, quests, stops)
	if not current or current.key ~= key then
		current, otherSince = Build(key, stops, mapID, x, y), nil
		return current.numbers
	end
	-- Clearly nearer another stop than #1 for a while: numbered again from here.
	local first = current.stops[1]
	if frozen or not (x and first) or #current.stops < 2 then
		otherSince = nil
		return current.numbers
	end
	local toFirst = Yards(x, y, first.x, first.y)
	local nearest = toFirst
	for _, stop in ipairs(current.stops) do
		nearest = math.min(nearest, Yards(x, y, stop.x, stop.y))
	end
	if nearest < toFirst * CLEARLY and toFirst - nearest >= CLEARLY_YARDS then
		otherSince = otherSince or GetTime()
		if GetTime() - otherSince >= CATCH_UP then
			current, otherSince = Build(key, stops, mapID, x, y), nil
		end
	else
		otherSince = nil
	end
	return current.numbers
end

-- Forget the route (numbered afresh next time).
function route.Reset()
	current, otherSince = nil, nil
end
