local _, ns = ...

-- Quest Tracker: NraKit's own tracker, in place of the game's (which it can hide): your tracked
-- quests, profession recipes and achievements in one list like the Goals and Reminders lists
-- (ListFrame.lua: the same frame and settings, scrolling past its height).
--
-- Quests come in tiers (QuestProgress.lua: progress.Tiers), sorted here without touching the
-- watch list: Now (accepted or progressed lately), This Zone (with
-- Ready to Hand In: finished quests handed in here), Done (other finished quests), Quests; or
-- the game's progress. To save room, only quests you're on now show
-- their objectives (a setting); the others are one line with their progress, and show it all on
-- hover (or when expanded from their menu). Each section has a size (right-click its title): all
-- its rows, up to a number of rows (it scrolls on its own past that), or the room the others
-- leave; so the list itself doesn't scroll and what you want in view stays there.
--
-- What the game's tracker does, it does too: the round icon makes a quest your waypoint
-- (C_SuperTrack), a click opens it on the map, Shift-click links it, right-click has untrack,
-- share and abandon; a recipe opens in its profession window, an achievement in the
-- achievements window. Quest items get buttons (QuestTrackerItems.lua): secure buttons, placed
-- out of combat, so in combat the list doesn't scroll or change order (it's redrawn after).
-- Nothing of the game's tracker is changed except its visibility (as Questie does it: invisible
-- at once, hidden out of combat).

local UI = ns.UI
local progress = ns.questProgress

local module = {
	key = "questTracker",
	section = "Quests",
	name = "Quest Tracker",
	description = "NraKit's own tracker for your quests, profession recipes and achievements, in place of the game's: what you're doing now on top, compact lines that show the rest on hover, scrolling, quest item buttons, and the settings of NraKit's other lists.",
	default = false,
	debugName = "tracker",
	options = {
		{
			key = "questTrackerHideGame",
			header = "Quest Tracker",
			name = "Hide the game's tracker",
			description = "NraKit's tracker shows the same quests, recipes and achievements. Turn this off to keep both.",
			default = true,
		},
		{
			key = "questTrackerShow",
			type = "choice",
			name = "Show",
			description = "Every quest in your log (no limit; hide one from its menu), or only the ones you track (the game tracks at most 25).",
			default = "all",
			choices = { { "all", "Every Quest in Your Log" }, { "tracked", "Tracked Quests" } },
		},
		{
			key = "questTrackerSort",
			type = "choice",
			name = "Quest order",
			description = "Now: quests you accepted, progressed or fought a mob for lately on top, then This Zone, Done and the rest. Or simply in the order you tracked them.",
			default = "now",
			choices = { { "now", "What You're Doing First" }, { "game", "As You Tracked Them" } },
		},
		{
			key = "questTrackerRecentMinutes",
			type = "number",
			name = "Stay on top for",
			description = "How long a quest you accepted or progressed stays under Now. Only the latest: just the last one.",
			default = 10, min = 0, max = 30, step = 1,
			format = function(value)
				return value == 0 and "Only the latest" or ("%d min"):format(value)
			end,
		},
		{
			key = "questTrackerKeepPlaces",
			type = "number",
			name = "Keep places in Now for",
			description = "A quest that progresses goes on top of Now, unless it progressed this recently: then it keeps its place (and flashes), so two quests done together don't swap at every kill. Off: the latest progress always on top.",
			default = 2, min = 0, max = 10, step = 1,
			format = function(value)
				return value == 0 and "Off" or ("%d min"):format(value)
			end,
		},
		{
			key = "questTrackerWaypointNow",
			name = "Your waypoint in Now",
			description = "The quest you made your waypoint (its round icon, here or on the map) shows under Now while it is, even one you don't track or hid. When it stops being your waypoint it goes back where it was, unless you've made progress on it.",
			default = true,
		},
		{
			key = "questTrackerTimedNow",
			name = "Timed quests in Now",
			description = "A quest with a time limit stays under Now while its time runs (its time left in place of its progress), even one you don't track.",
			default = true,
		},
		{
			key = "questTrackerFinished",
			type = "choice",
			name = "Finished quests",
			description = "Where quests ready to hand in go. By Zone: Ready to Hand In under This Zone when you hand them in here, the others in Done (above Quests). Each shows where it's handed in.",
			default = "zone",
			choices = { { "zone", "By Zone" }, { "always", "Always on Top" }, { "where", "Where They Are" } },
		},
		{
			key = "questTrackerFinishedGreen",
			name = "Finished quests in green",
			description = "A finished quest's title in green with a tick (wherever it is), so it stands out from the rest. A green title without a tick is still an easy quest. Off: the game's level colours.",
			default = true,
		},
		{
			key = "questTrackerObjectives",
			type = "choice",
			name = "Objectives",
			description = "Which quests show their objectives on lines under their title. The others are one line with their progress, and show everything when you point at them.",
			default = "zone",
			choices = { { "now", "What You're Doing Now" }, { "zone", "Now and This Zone" }, { "all", "Every Quest" },
				{ "none", "None (One Line Each)" } },
		},
		{
			key = "questTrackerAutoTrack",
			name = "Track a quest when you progress it",
			description = "With Show: Tracked Quests, a quest you aren't tracking joins the tracker when you make progress on it.",
			default = false,
		},
		{
			key = "questTrackerSections",
			name = "Section titles",
			description = "Now, This Zone, Done, Quests, Professions... above each part (click one to fold it).",
			default = true,
		},
		{
			key = "questTrackerThisZone",
			name = "Group the quests in this zone",
			description = "A This Zone part (after Now) for quests whose objectives are in the zone you're in, with Ready to Hand In: the finished quests you hand in here.",
			default = true,
		},
		{
			key = "questTrackerGroupZones",
			name = "Group Quests by zone",
			description = "In Quests: a light subtitle per zone with two or more of your quests, with how many and their levels (the most first: your next trip), the rest under Elsewhere with their zone. Click a subtitle to fold it.",
			default = true,
		},
		{
			key = "questTrackerDistances",
			type = "choice",
			name = "Distances",
			description = "How far quests are (to their turn-in, once finished). Quests in This Zone: also Now; far-off quests keep their room for their title.",
			default = "zone",
			choices = { { "zone", "Quests in This Zone" }, { "all", "Every Quest" }, { "off", "Off" } },
		},
		{
			key = "questTrackerRoute",
			name = "Number the route",
			description = "Numbers this zone's quests (This Zone, Ready to Hand In and Now) in the order to do them: from you to the nearest, then the nearest from there. Quests at the same spot share a number; a finished quest's is where it's handed in. The numbers stay put as you move, and change when your quests do.",
			default = true,
		},
	},
}

ns:RegisterDebug("tracker", "Quest Tracker: what it shows, quest item buttons and the game's tracker")

local tracker = {}
ns.questTracker = tracker

local QUEST_HEIGHT = 18
local LINE_HEIGHT = 14
local SECTION_HEIGHT = 26 -- its title (18) with some room above it
local HEADER_HEIGHT = 24
local DIVIDER_HEIGHT = 9
local MORE_HEIGHT = 16
local ZONE_HEIGHT = 17 -- a zone's subtitle in Quests (Group Quests by zone)
local SLIDE = 0.2 -- rows and the list sliding into place after a change
local INDENT = 24 -- objectives under their quest
local SETTLE = 0.1 -- a burst of updates is one redraw
local MAX_CRITERIA = 5 -- an achievement's open criteria shown (the rest on hover)
-- The game's tracker's tick for a done objective (the font has no ✓ of its own).
local CHECK = "|A:ui-questtracker-tracker-check:12:12|a "
-- Where a finished quest is handed in: an arrow (the font has no → either), then the place.
local TO = "|A:common-icon-forwardarrow:10:10|a"
local PIN = "|A:Waypoint-MapPin-Untracked:12:12|a " -- added to Now (Add to Now)
local PROGRESS_WIDTH = 44 -- "13/15+", "Done"
local DISTANCE_WIDTH = 40 -- "2314y"
local ITEM_WIDTH = 22 -- the quest item button's column (on a quest that has one)
local TURN_IN_WIDTH = 110 -- the most a finished quest's turn-in place ("Thousand Needles") takes
local TURN_IN_MIN = 50 -- and the least, when the title wants the room (hover: the whole place)
local RIGHT_PAD = 2 -- the rows' right end: in line with the header's arrow (the list's 6 plus this)

local frame -- the list (ListFrame)
local pool = UI.CreatePool()
-- Sections past their size scroll on their own (Limit): each in a clip of its own, by section.
local clips = {} -- the clips in use: [section] = clip
local clipPool = UI.CreatePool()
local scrolled = {} -- [section] = how far it was scrolled (kept while redrawing)
local beyond = {} -- [section] = how many of its quests are scrolled out of view ("+7")
local UpdateFocus -- (Focus, below: every frame, from the list's OnUpdate)
local rows = {} -- the rows shown, top to bottom: { row, entry }
local placed = {} -- what's placed in the list itself (rows, scrolling sections' clips): to slide
local slide, SlideStep -- (a slide going on, and its step: below, after Refresh)
tracker.rows = rows
local shape -- what was laid out (kinds and ids, in order): in combat only the text can change
local pending -- a redraw waiting (in combat: until it ends)
local inCombat = false
local hiddenThisSession = false

local function Enabled()
	return ns:IsModuleEnabled(module.key)
end

local function DB()
	local data = NraKitDB.questTrackerData or {}
	NraKitDB.questTrackerData = data
	data.folded = data.folded or {}
	data.expanded = data.expanded or {}
	data.hidden = data.hidden or {} -- [questID] = true: hidden from the tracker (Show: Every Quest)
	return data
end

------------------------------------------------------------------------------
-- What's tracked, as entries: sections, quests and their objectives, recipes and their
-- reagents, achievements and their criteria.
------------------------------------------------------------------------------

local function Title(questID)
	return C_QuestLog.GetTitleForQuestID and C_QuestLog.GetTitleForQuestID(questID) or ("Quest " .. questID)
end

local function LogInfo(questID)
	local index = C_QuestLog.GetLogIndexForQuestID(questID)
	return index and C_QuestLog.GetInfo(index), index
end

local function IsFinished(questID)
	return C_QuestLog.IsComplete and C_QuestLog.IsComplete(questID) == true
end

local function Distance(questID)
	local distance = C_QuestLog.GetDistanceSqToQuest and C_QuestLog.GetDistanceSqToQuest(questID)
	if type(distance) ~= "number" then
		return nil
	end
	return math.floor(math.sqrt(distance) + 0.5)
end

local function Objectives(questID)
	local list = {}
	for _, objective in ipairs(C_QuestLog.GetQuestObjectives(questID) or {}) do
		local text = objective.text
		if objective.type == "progressbar" and GetQuestProgressBarPercent then
			text = ("%s (%d%%)"):format(text or "", GetQuestProgressBarPercent(questID) or 0)
		end
		table.insert(list, { text = text or "", done = objective.finished == true,
			have = tonumber(objective.numFulfilled), need = tonumber(objective.numRequired) })
	end
	return list
end

-- A quest's progress in a few characters: "3/8" (its first open objective), "Done", "Failed".
-- More objectives show on hover.
local function Summary(questID, objectives)
	if C_QuestLog.IsFailed and C_QuestLog.IsFailed(questID) then
		return "|cffff4444Failed|r"
	end
	if IsFinished(questID) then
		return "|cff33dd33Done|r"
	end
	local open, total = 0, #objectives
	for _, objective in ipairs(objectives) do
		if not objective.done then
			open = open + 1
			if open == 1 and objective.need and objective.need > 1 then
				return ("%d/%d"):format(objective.have or 0, objective.need)
			end
		end
	end
	-- (one objective to do once: "0/1" says nothing; hover for it)
	return total > 1 and ("%d/%d"):format(total - open, total) or ""
end

-- A timed quest's time left (the game's own timer is in its tracker, hidden): when it runs out,
-- or nil.
local function TimerEnds(questID)
	local total, elapsed = nil, nil
	if C_QuestLog.GetTimeAllowed then
		total, elapsed = C_QuestLog.GetTimeAllowed(questID)
	end
	if type(total) == "number" and type(elapsed) == "number" and total > 0 and elapsed < total then
		return GetTime() + total - elapsed
	end
end

-- "12:34" (an hour or more: "1:02:03"), orange in its last 5 minutes, red in its last one.
local function TimeLeft(ends)
	local left = math.max(0, math.ceil(ends - GetTime()))
	local text = left >= 3600 and ("%d:%02d:%02d"):format(math.floor(left / 3600), math.floor(left / 60) % 60, left % 60)
		or ("%d:%02d"):format(math.floor(left / 60), left % 60)
	local color = left < 60 and "ffff4444" or left < 300 and "ffff9933" or "ffffffff"
	return ("|c%s%s|r"):format(color, text)
end
tracker.TimeLeft = TimeLeft

-- The quest item a quest has (its button): { itemID, link, icon }.
local function QuestItem(logIndex)
	if not (logIndex and GetQuestLogSpecialItemInfo) then
		return nil
	end
	local link, icon, _, showWhenComplete = GetQuestLogSpecialItemInfo(logIndex)
	local itemID = type(link) == "string" and tonumber(link:match("item:(%d+)"))
	if not itemID then
		return nil
	end
	return { itemID = itemID, link = link, icon = icon, showWhenComplete = showWhenComplete, logIndex = logIndex }
end

-- The sections, in their default order (questTrackerSectionOrder: yours, "now,zone,...").
local SECTION_ORDER = { "now", "ready", "zone", "done", "quests", "recipes", "achievements", "hidden" }
local HERE_SECTIONS = { now = true, zone = true, ready = true } -- (a line after them: the rest)
local IS_SECTION = {}
for _, key in ipairs(SECTION_ORDER) do
	IS_SECTION[key] = true
end

function tracker.SectionOrder()
	local list, seen = {}, {}
	for key in tostring(ns:GetValue("questTrackerSectionOrder") or ""):gmatch("[%a]+") do
		if not seen[key] and IS_SECTION[key] then
			seen[key] = true
			table.insert(list, key)
		end
	end
	-- (a section yours doesn't have yet: where it is by default)
	for index, key in ipairs(SECTION_ORDER) do
		if not seen[key] then
			table.insert(list, math.min(index, #list + 1), key)
			seen[key] = true
		end
	end
	return list
end

function tracker.SetSectionOrder(list)
	NraKitDB.questTrackerSectionOrder = list and table.concat(list, ",") or nil
	tracker.Reshape()
end

-- Moves a section up (-1) or down (1).
function tracker.MoveSection(key, by)
	local list = tracker.SectionOrder()
	for index, each in ipairs(list) do
		if each == key and list[index + by] then
			list[index], list[index + by] = list[index + by], list[index]
			tracker.SetSectionOrder(list)
			return true
		end
	end
	return false
end

function tracker.SectionLabel(key)
	return tracker.SECTION_LABELS[key] or key
end

local SECTION_LABELS = { now = "Now", zone = "This Zone", ready = "Ready to Hand In", done = "Done", quests = "Quests",
	hidden = "Hidden", recipes = "Professions", achievements = "Achievements" }
tracker.SECTION_LABELS = SECTION_LABELS

-- The zone you're in, and the quests whose objectives are in it: by the quest's map (a finished
-- one's is its turn-in), else by its heading in the quest log.
local function QuestsHere()
	local here = progress.ZoneOf(C_Map.GetBestMapForUnit("player"))
	local zoneName = GetRealZoneText and GetRealZoneText()
	local inZone, underHere, heading = {}, {}, nil
	local zoneNames = {} -- [questID] = its zone's name: its heading in the log, else its map's
	for index = 1, C_QuestLog.GetNumQuestLogEntries() or 0 do
		local info = C_QuestLog.GetInfo(index)
		if info and info.isHeader then
			heading = info.title
		elseif info and info.questID and info.questID > 0 then
			local map = progress.QuestMap(info.questID)
			-- (the log's heading only counts when the game has no map for it)
			underHere[info.questID] = map == nil and heading ~= nil and heading == zoneName
			local mapInfo = not heading and map and C_Map.GetMapInfo(progress.ZoneOf(map))
			zoneNames[info.questID] = heading or (mapInfo and mapInfo.name) or nil
			if map then
				inZone[info.questID] = here ~= nil and progress.ZoneOf(map) == here
			else
				inZone[info.questID] = heading ~= nil and heading == zoneName
			end
		end
	end
	return inZone, underHere, here, zoneNames
end

-- Whether a section is folded (Hidden starts folded).
local function Folded(key)
	local folded = DB().folded[key]
	if folded == nil and key == "hidden" then
		return true
	end
	return folded == true
end

-- Which parts show their quests' objectives (Objectives), and their distance (Distances).
local EXPANDED = { now = { now = true, zone = true, all = true }, zone = { zone = true, all = true } }
local NEAR = { now = true, zone = true, ready = true }
local routeNumbers = {} -- [questID] = its number on the route through this zone (Number the Route)
local questZones = {} -- [questID] = its zone's name (Group Quests by zone)
local lastNow -- Now as it was shown: kept while the mouse is over the list (nothing moves as you aim)
local heldNow = {} -- [questID] = "waypoint" or "timer": in Now only for being your waypoint or timed
local flashAt = {} -- [questID] = when it progressed: its row flashes (it may keep its place)
local FLASH = 1.2
local flashDone = {} -- [questID] = true: it was just finished (a green flash)
local FINISHED_GREEN = UI.DONE -- brighter than the game's green for easy quests
local DONE_GREEN = UI.DONE_QUIET -- Done's: later, elsewhere (quieter than what's here)
local LEVEL_SHADE = 0.72 -- a quest's level: its colour, darker (behind its title)
local OBJECTIVE_TEXT = UI.TEXT_SOFT -- objectives under a title (the titles lead)
local OBJECTIVE_DONE = UI.TEXT_FAINT
local FOOTER_TEXT, FOOTER_HOVER = UI.TEXT_DIM, UI.TEXT -- the tucked line

-- A distance in few characters: "625y", "1.5k" (past 1000 the yards don't matter).
local function Yards(distance)
	if distance >= 1000 then
		return ("%.1fk"):format(distance / 1000)
	end
	return ("%dy"):format(distance)
end

-- A finished quest's right column: where it's handed in (an arrow and "Feralas"; here: the
-- sub-zone, when its map is one), else nothing (its "?" says it's done).
local function TurnIn(questID, here)
	local map = progress.QuestMap(questID)
	local zone = map and progress.ZoneOf(map)
	local where = zone ~= here and zone or map ~= zone and map
	local info = where and C_Map.GetMapInfo(where)
	if info and type(info.name) == "string" and info.name ~= "" then
		return TO .. "|cffbfbfbf" .. info.name .. "|r", info.name
	end
	return ""
end

-- A section's title. False when it's folded (its quests don't show).
local ALWAYS_TITLED = { hidden = true, recipes = true, achievements = true } -- (with Section Titles off too)

local function AddSection(entries, key, count)
	if not (ns:GetOption("questTrackerSections") or ALWAYS_TITLED[key]) then
		return true
	end
	local folded = Folded(key)
	table.insert(entries, { kind = "section", id = key, label = SECTION_LABELS[key], count = count, folded = folded })
	return not folded
end

-- places: [questID] = a zone to show in the right column in place of its progress (Elsewhere,
-- in Quests grouped by zone).
local function AddRows(entries, key, quests, inZone, here, places)
	for _, questID in ipairs(quests) do
		local info, logIndex = LogInfo(questID)
		local objectives = Objectives(questID)
		local finished = IsFinished(questID)
		local item = QuestItem(logIndex)
		if item and finished and not item.showWhenComplete then
			item = nil
		end
		local mode = ns:GetValue("questTrackerObjectives") or "zone"
		local near = NEAR[key] or inZone[questID] == true
		local expanded = mode == "all" or (EXPANDED.now[mode] and key == "now")
			or (EXPANDED.zone[mode] and (key == "zone" or (key == "quests" and inZone[questID] == true)))
			or DB().expanded[questID] == true
		local hidden = key == "hidden"
		-- (a timed quest's time takes its progress column: its objectives go on lines)
		local timerEnds = not hidden and TimerEnds(questID) or nil
		expanded = (expanded or timerEnds ~= nil) and not hidden and (mode ~= "none" or DB().expanded[questID] == true)
		local turnIn, handInAt = "", nil
		if finished and not (C_QuestLog.IsFailed and C_QuestLog.IsFailed(questID)) then
			turnIn, handInAt = TurnIn(questID, here)
		end
		table.insert(entries, { kind = "quest", id = questID, title = Title(questID), level = info and info.level,
			finished = finished, objectives = objectives, item = not hidden and item or nil,
			summary = finished and not (C_QuestLog.IsFailed and C_QuestLog.IsFailed(questID)) and turnIn
				or Summary(questID, objectives), handInAt = handInAt,
			distance = Distance(questID), near = near, expanded = expanded, logIndex = logIndex, hidden = hidden,
			section = key, held = key == "now" and heldNow[questID] or nil, timerEnds = timerEnds,
			number = not hidden and routeNumbers[questID] or nil })
		local place = places and places[questID]
		if place and not finished then
			local entry = entries[#entries]
			entry.summary, entry.place = TO .. "|cffbfbfbf" .. place .. "|r", place
		end
		if expanded and not finished then
			for index, objective in ipairs(objectives) do
				table.insert(entries, { kind = "line", id = questID .. ":" .. index, text = objective.text, done = objective.done })
			end
		end
		-- (a finished quest's "?" says it's done: its completion text only when you expand it)
		if expanded and finished and DB().expanded[questID] == true then
			local text = logIndex and GetQuestLogCompletionText and GetQuestLogCompletionText(logIndex)
			table.insert(entries, { kind = "line", id = questID .. ":done", done = true,
				text = type(text) == "string" and text ~= "" and text or "Ready to hand in" })
		end
	end
end

-- Finished quests (nearest first) together by the zone they're handed in, the nearest zone
-- first: a route.
local function ByTurnInZone(quests)
	local groups, zones = {}, {}
	for _, questID in ipairs(quests) do
		local map = progress.QuestMap(questID)
		local zone = map and progress.ZoneOf(map) or 0
		if not groups[zone] then
			groups[zone] = {}
			table.insert(zones, zone)
		end
		table.insert(groups[zone], questID)
	end
	local list = {}
	for _, zone in ipairs(zones) do
		for _, questID in ipairs(groups[zone]) do
			table.insert(list, questID)
		end
	end
	return list
end

-- Group Quests by zone: a subtitle per zone with two or more quests (how many, their levels),
-- the most first (then the lowest levels): your next trip at the top. The rest under Elsewhere,
-- each with its zone. No zone with two: no subtitles, each with its zone.
local function AddByZone(entries, quests, inZone, here)
	local groups, names, low, high = {}, {}, {}, {}
	for _, questID in ipairs(quests) do
		local name = questZones[questID] or ""
		if not groups[name] then
			groups[name] = {}
			table.insert(names, name)
		end
		table.insert(groups[name], questID)
		local info = LogInfo(questID)
		local level = info and info.level
		if level and level > 0 then
			low[name] = math.min(low[name] or level, level)
			high[name] = math.max(high[name] or level, level)
		end
	end
	local zones, elsewhere, places = {}, {}, {}
	for _, name in ipairs(names) do
		if name ~= "" and #groups[name] >= 2 then
			table.insert(zones, name)
		else
			for _, questID in ipairs(groups[name]) do
				table.insert(elsewhere, questID)
				places[questID] = name ~= "" and name or nil
			end
		end
	end
	table.sort(zones, function(a, b)
		if #groups[a] ~= #groups[b] then
			return #groups[a] > #groups[b]
		end
		if (low[a] or 0) ~= (low[b] or 0) then
			return (low[a] or 0) < (low[b] or 0)
		end
		return a < b
	end)
	if #zones == 0 then
		AddRows(entries, "quests", quests, inZone, here, places)
		return
	end
	local function Subtitle(id, label, list, levelsOf)
		local folded = DB().folded[id] == true
		local levels = levelsOf and low[levelsOf] and (low[levelsOf] == high[levelsOf] and tostring(low[levelsOf])
			or ("%d-%d"):format(low[levelsOf], high[levelsOf])) or nil
		table.insert(entries, { kind = "zone", id = id, label = label, count = #list, levels = levels, folded = folded })
		return not folded
	end
	for _, name in ipairs(zones) do
		if Subtitle("zone:" .. name, name, groups[name], name) then
			AddRows(entries, "quests", groups[name], inZone, here)
		end
	end
	if #elsewhere > 0 and Subtitle("zone:", "Elsewhere", elsewhere) then
		AddRows(entries, "quests", elsewhere, inZone, here, places)
	end
end

local function AddQuests(entries, key, quests, inZone, here)
	if #quests > 0 and AddSection(entries, key, #quests) then
		if key == "quests" and ns:GetOption("questTrackerGroupZones") then
			AddByZone(entries, quests, inZone, here)
		else
			AddRows(entries, key, quests, inZone, here)
		end
	end
end

-- Tracked recipes: { recipeID, isRecraft, name, icon, reagents = { { name, have, need } } }.
function tracker.Recipes()
	local list = {}
	if type(C_TradeSkillUI) ~= "table" or not C_TradeSkillUI.GetRecipesTracked then
		return list
	end
	for _, isRecraft in ipairs({ false, true }) do
		for _, recipeID in ipairs(C_TradeSkillUI.GetRecipesTracked(isRecraft) or {}) do
			local schematic = C_TradeSkillUI.GetRecipeSchematic(recipeID, isRecraft)
			if schematic then
				local recipe = { recipeID = recipeID, isRecraft = isRecraft, name = schematic.name or ("Recipe " .. recipeID),
					icon = schematic.icon, reagents = {} }
				for _, slot in ipairs(schematic.reagentSlotSchematics or {}) do
					local reagent = slot.reagents and slot.reagents[1]
					local basic = slot.reagentType == nil or (Enum.CraftingReagentType and slot.reagentType == Enum.CraftingReagentType.Basic)
					if reagent and reagent.itemID and slot.required ~= false and basic then
						local have = 0
						for _, each in ipairs(slot.reagents) do
							have = have + (each.itemID and C_Item.GetItemCount(each.itemID, false, false, true) or 0)
						end
						local name = C_Item.GetItemNameByID(reagent.itemID)
						if not name and C_Item.RequestLoadItemDataByID then
							C_Item.RequestLoadItemDataByID(reagent.itemID)
						end
						table.insert(recipe.reagents, { name = name or ("item " .. reagent.itemID), have = have,
							need = slot.quantityRequired or 1 })
					end
				end
				table.insert(list, recipe)
			end
		end
	end
	return list
end

-- Tracked achievements: { id, name, icon, criteria = { { text, done } } }.
function tracker.Achievements()
	local list = {}
	if type(C_ContentTracking) ~= "table" or not C_ContentTracking.GetTrackedIDs or not GetAchievementInfo
		or type(Enum.ContentTrackingType) ~= "table" then
		return list
	end
	for _, id in ipairs(C_ContentTracking.GetTrackedIDs(Enum.ContentTrackingType.Achievement) or {}) do
		local _, name, _, completed, _, _, _, description, _, icon = GetAchievementInfo(id)
		if name then
			local achievement = { id = id, name = name, icon = icon, completed = completed, criteria = {}, description = description }
			for index = 1, GetAchievementNumCriteria and GetAchievementNumCriteria(id) or 0 do
				local text, _, done, quantity, total = GetAchievementCriteriaInfo(id, index)
				if text and text ~= "" then
					if total and total > 1 then
						text = ("%d/%d %s"):format(quantity or 0, total, text)
					end
					table.insert(achievement.criteria, { text = text, done = done == true })
				end
			end
			table.insert(list, achievement)
		end
	end
	return list
end

-- Everything to show, top to bottom.
-- The quests to show: every quest in your log but the ones you hid, or the tracked ones; and the
-- hidden ones (for the Hidden part).
function tracker.Quests()
	if ns:GetValue("questTrackerShow") == "tracked" then
		return progress.Watched(), {}
	end
	local shown, hidden, inLog = {}, {}, {}
	for _, questID in ipairs(progress.LogQuests()) do
		inLog[questID] = true
		table.insert(DB().hidden[questID] and hidden or shown, questID)
	end
	for questID in pairs(DB().hidden) do
		if not inLog[questID] then
			DB().hidden[questID] = nil -- handed in or abandoned
		end
	end
	return shown, hidden
end

local function AddRecipes(entries, recipes)
	if not AddSection(entries, "recipes", #recipes) then
		return
	end
	for _, recipe in ipairs(recipes) do
		local missing = {}
		for _, reagent in ipairs(recipe.reagents) do
			if reagent.have < reagent.need then
				table.insert(missing, reagent)
			end
		end
		table.insert(entries, { kind = "recipe", id = (recipe.isRecraft and -1 or 1) * recipe.recipeID, recipe = recipe,
			summary = #missing == 0 and "|cff33dd33Ready|r" or "" })
		for index, reagent in ipairs(missing) do
			table.insert(entries, { kind = "line", id = "r" .. recipe.recipeID .. ":" .. index,
				text = ("%d/%d %s"):format(reagent.have, reagent.need, reagent.name) })
		end
	end
end

local function AddAchievements(entries, achievements)
	if not AddSection(entries, "achievements", #achievements) then
		return
	end
	for _, achievement in ipairs(achievements) do
		table.insert(entries, { kind = "achievement", id = achievement.id, achievement = achievement })
		local shown = 0
		for index, criteria in ipairs(achievement.criteria) do
			if not criteria.done and shown < MAX_CRITERIA then
				shown = shown + 1
				table.insert(entries, { kind = "line", id = "a" .. achievement.id .. ":" .. index, text = criteria.text })
			end
		end
	end
end

-- Number the Route: this zone's quests (Now, This Zone, Ready to Hand In) numbered in the order
-- to do them (QuestRoute.lua); This Zone and Ready to Hand In in that order, Now as it is.
local function ByNumber(list)
	local position = {}
	for index, questID in ipairs(list) do
		position[questID] = index
	end
	table.sort(list, function(a, b)
		local numberA, numberB = routeNumbers[a] or math.huge, routeNumbers[b] or math.huge
		if numberA ~= numberB then
			return numberA < numberB
		end
		return position[a] < position[b]
	end)
end

function tracker.NumberRoute(lists, zoneHere)
	if not ns:GetOption("questTrackerRoute") then
		routeNumbers = {}
		ns.questRoute.Reset()
		return
	end
	local quests = {}
	for _, key in ipairs({ "now", "zone", "ready" }) do
		for _, questID in ipairs(lists[key]) do
			table.insert(quests, questID)
		end
	end
	-- (not renumbered for moving while the mouse is over the list: nothing shifts as you aim)
	routeNumbers = ns.questRoute.Numbers(zoneHere, quests, frame ~= nil and (frame.presence or 0) > 0)
	ByNumber(lists.zone)
	ByNumber(lists.ready)
end

-- What each section holds (quests, recipes, achievements), by section.
local function SectionLists()
	local lists = {}
	local watched, hidden = tracker.Quests()
	local inZone, underHere, zoneHere, zoneNames = QuestsHere()
	questZones = zoneNames
	lists.hidden = hidden
	local mode = ns:GetValue("questTrackerFinished") or "zone"
	if ns:GetValue("questTrackerSort") == "game" then
		lists.quests = watched
		routeNumbers = {}
	else
		-- Finished quests (nearest first), apart unless they stay where they are.
		local frozen = frame ~= nil and (frame.presence or 0) > 0
		-- Held in Now: your waypoint while it is (even untracked or hidden), then timed quests while
		-- their time runs (even untracked; not ones you hid).
		local listed, isHidden = {}, {}
		for _, questID in ipairs(watched) do
			listed[questID] = true
		end
		for _, questID in ipairs(hidden) do
			isHidden[questID] = true
		end
		local function Show(questID)
			if listed[questID] or not C_QuestLog.GetLogIndexForQuestID(questID) then
				return
			end
			listed[questID] = true
			table.insert(watched, questID) -- (a list of its own: tracker.Quests makes a new one)
			for index = #hidden, 1, -1 do
				if hidden[index] == questID then
					table.remove(hidden, index)
				end
			end
		end
		local hold = {}
		if frozen and lastNow then
			for questID in pairs(heldNow) do -- (Now as it was shown)
				Show(questID)
			end
		else
			local waypoint = ns:GetOption("questTrackerWaypointNow") and type(C_SuperTrack) == "table"
				and C_SuperTrack.GetSuperTrackedQuestID() or 0
			if waypoint ~= 0 then
				Show(waypoint)
				table.insert(hold, { waypoint, "waypoint" })
			end
			if ns:GetOption("questTrackerTimedNow") then
				for _, questID in ipairs(progress.LogQuests()) do
					if not isHidden[questID] and TimerEnds(questID) then
						Show(questID)
						table.insert(hold, { questID, "timer" })
					end
				end
			end
		end
		local doing, finished, rest, _, held = progress.Tiers(watched, {
			minutes = ns:GetValue("questTrackerRecentMinutes") or 10,
			keep = (ns:GetValue("questTrackerKeepPlaces") or 2) * 60,
			finished = mode == "where" and "none" or "always",
			now = frozen and lastNow or nil,
			hold = hold,
		})
		if not (frozen and lastNow) then
			heldNow = held
		end
		lastNow = doing
		-- By Zone: the ones handed in here (or under this zone in the quest log) are ready to hand
		-- in; the others are Done.
		local ready, done = {}, finished
		if mode == "zone" then
			done = {}
			for _, questID in ipairs(finished) do
				table.insert((inZone[questID] or underHere[questID]) and ready or done, questID)
			end
		end
		-- This Zone: the quests whose objectives are where you are.
		local zone, others = {}, rest
		if ns:GetOption("questTrackerThisZone") then
			others = {}
			for _, questID in ipairs(rest) do
				table.insert(inZone[questID] and zone or others, questID)
			end
		end
		lists.now, lists.zone, lists.ready, lists.done, lists.quests = doing, zone, ready, ByTurnInZone(done), others
		tracker.NumberRoute(lists, zoneHere)
	end
	lists.recipes = tracker.Recipes()
	lists.achievements = tracker.Achievements()
	return lists, inZone, zoneHere, mode
end

-- Every row, section by section in your order. Sections tucked away (Focus) are left out, with
-- a line saying what's there; a line also sets this zone's sections apart from the rest when
-- they come first.
function tracker.Entries()
	local entries = {}
	local lists, inZone, zoneHere, mode = SectionLists()
	local order = tracker.SectionOrder()
	if mode == "always" and ns:GetValue("questTrackerSort") ~= "game" then
		-- (Always on Top: Done right after Now)
		for index, key in ipairs(order) do
			if key == "done" then
				table.remove(order, index)
				break
			end
		end
		local at = 1
		for index, key in ipairs(order) do
			if key == "now" then
				at = index + 1
			end
		end
		table.insert(order, at, "done")
	end
	local tucked, leading, hereSeen = {}, true, false
	for _, key in ipairs(order) do
		local list = lists[key] or {}
		if #list > 0 then
			if tracker.Tucked and tracker.Tucked(key) then
				table.insert(tucked, { key = key, count = #list })
			else
				if leading and not HERE_SECTIONS[key] then
					leading = false
					if hereSeen then
						table.insert(entries, { kind = "divider", id = "elsewhere" })
					end
				end
				hereSeen = hereSeen or key == "zone" or key == "ready"
				if key == "recipes" then
					AddRecipes(entries, list)
				elseif key == "achievements" then
					AddAchievements(entries, list)
				else
					AddQuests(entries, key, list, inZone, zoneHere)
				end
			end
		end
	end
	if #tucked > 0 then
		table.insert(entries, { kind = "more", id = "more", tucked = tucked })
	end
	return entries
end

------------------------------------------------------------------------------
-- Clicks and menus (as the game's tracker).
------------------------------------------------------------------------------

local function ToggleWaypoint(questID)
	local current = C_SuperTrack.GetSuperTrackedQuestID()
	C_SuperTrack.SetSuperTrackedQuestID(current == questID and 0 or questID)
	PlaySound(current == questID and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
	tracker.Refresh()
end

local function ShowOnMap(questID)
	if InCombatLockdown() then
		ns:Print("The map can't be opened by addons in combat.")
		return
	end
	if QuestMapFrame_OpenToQuestDetails then
		QuestMapFrame_OpenToQuestDetails(questID)
	end
end

local function Link(link)
	if link and not ChatFrameUtil.InsertLink(link) then
		ChatFrameUtil.OpenChat(link)
	end
end

local function SetExpanded(questID, expanded)
	DB().expanded[questID] = expanded or nil
	tracker.Refresh()
end

function tracker.QuestMenu(root, entry)
	local questID = entry.id
	local superTracked = C_SuperTrack.GetSuperTrackedQuestID() == questID
	root:CreateTitle(entry.title)
	if not entry.expanded or DB().expanded[questID] then
		root:CreateButton(entry.expanded and "Hide Objectives" or "Show Objectives", function()
			SetExpanded(questID, not entry.expanded)
		end)
	end
	root:CreateButton(superTracked and "Stop Waypoint" or "Make Waypoint", function()
		ToggleWaypoint(questID)
	end)
	root:CreateButton("Show on Map", function()
		ShowOnMap(questID)
	end)
	-- Now: add one you're about to do (it stays until you take it out or hand it in), or take
	-- one out (back when it progresses again).
	if progress.IsPinned(questID) or (entry.section == "now" and not entry.held) then
		root:CreateButton("Remove from Now", function()
			progress.RemoveFromNow(questID)
			lastNow = nil
			tracker.Refresh()
		end)
	else
		root:CreateButton("Add to Now", function()
			progress.Pin(questID)
			lastNow = nil
			tracker.Refresh()
		end)
	end
	if C_QuestLog.IsPushableQuest and C_QuestLog.IsPushableQuest(questID) and IsInGroup() then
		root:CreateButton("Share", function()
			C_QuestLog.SetSelectedQuest(questID)
			QuestLogPushQuest()
		end)
	end
	if entry.hidden then
		root:CreateButton("Show Again", function()
			DB().hidden[questID] = nil
			tracker.Refresh()
		end)
	elseif ns:GetValue("questTrackerShow") == "tracked" then
		root:CreateButton("Untrack", function()
			C_QuestLog.RemoveQuestWatch(questID)
		end)
	else
		root:CreateButton("Hide from the Tracker", function()
			DB().hidden[questID] = true
			tracker.Refresh()
		end)
	end
	root:CreateButton("|cffff5555Abandon...|r", function()
		C_QuestLog.SetSelectedQuest(questID)
		C_QuestLog.SetAbandonQuest()
		local title = C_QuestLog.GetTitleForQuestID(questID) or ""
		StaticPopup_Show("ABANDON_QUEST", title)
	end)
end

local function OnQuestClick(row, mouseButton)
	local entry = row.entry
	if not entry then
		return
	end
	if mouseButton == "RightButton" then
		MenuUtil.CreateContextMenu(row, function(_, root)
			tracker.QuestMenu(root, entry)
		end)
	elseif IsModifiedClick("CHATLINK") then
		Link(GetQuestLink and GetQuestLink(entry.id))
	else
		ShowOnMap(entry.id)
	end
end

local function OnQuestEnter(row)
	local entry = row.entry
	if not entry then
		return
	end
	UI.ListTooltip(row, "ANCHOR_LEFT") -- beside the tracker, on the side with room
	local color = entry.level and GetQuestDifficultyColor and GetQuestDifficultyColor(entry.level)
	GameTooltip:AddLine(entry.title, color and color.r or 1, color and color.g or 0.82, color and color.b or 0)
	for _, objective in ipairs(entry.objectives) do
		local shade = objective.done and 0.5 or 1
		GameTooltip:AddLine((objective.done and CHECK or "- ") .. objective.text, shade, shade, shade, true)
	end
	if entry.finished then
		GameTooltip:AddLine(entry.handInAt and ("Ready to hand in: %s"):format(entry.handInAt) or "Ready to hand in",
			0.2, 0.86, 0.2)
	end
	if entry.timerEnds then
		local left = math.max(0, math.ceil(entry.timerEnds - GetTime()))
		GameTooltip:AddLine(("Timed: %s left"):format(SecondsToTime and SecondsToTime(left) or TimeLeft(entry.timerEnds)),
			1, 0.6, 0.2)
	end
	if entry.distance then
		GameTooltip:AddLine(("%d yards away"):format(entry.distance), 0.6, 0.6, 0.6)
	end
	if entry.number then
		GameTooltip:AddLine(("Stop %d on the route through this zone"):format(entry.number), 0.6, 0.6, 0.6)
	end
	if entry.place then
		GameTooltip:AddLine(("In %s"):format(entry.place), 0.6, 0.6, 0.6)
	end
	if entry.held == "waypoint" then
		GameTooltip:AddLine("In Now while it's your waypoint (right-click: Add to Now to keep it there)", 0.6, 0.6, 0.6, true)
	elseif entry.held == "timer" then
		GameTooltip:AddLine("In Now while its time runs", 0.6, 0.6, 0.6, true)
	end
	GameTooltip_AddInstructionLine(GameTooltip, "Click: show on the map.  Shift-click: link.")
	GameTooltip_AddInstructionLine(GameTooltip, "Right-click: more.  Its round icon: make it your waypoint.")
	GameTooltip:Show()
end

local function OnRecipeClick(row, mouseButton)
	local recipe = row.entry and row.entry.recipe
	if not recipe then
		return
	end
	if mouseButton == "RightButton" then
		MenuUtil.CreateContextMenu(row, function(_, root)
			root:CreateTitle(recipe.name)
			root:CreateButton("Open Recipe", function()
				C_TradeSkillUI.OpenRecipe(recipe.recipeID)
			end)
			root:CreateButton("Untrack", function()
				C_TradeSkillUI.SetRecipeTracked(recipe.recipeID, false, recipe.isRecraft)
			end)
		end)
	elseif IsModifiedClick("CHATLINK") then
		Link(C_TradeSkillUI.GetRecipeLink(recipe.recipeID))
	elseif not recipe.isRecraft then
		C_TradeSkillUI.OpenRecipe(recipe.recipeID)
	end
end

local function OnAchievementClick(row, mouseButton)
	local achievement = row.entry and row.entry.achievement
	if not achievement then
		return
	end
	if mouseButton == "RightButton" then
		MenuUtil.CreateContextMenu(row, function(_, root)
			root:CreateTitle(achievement.name)
			root:CreateButton("Untrack", function()
				C_ContentTracking.StopTracking(Enum.ContentTrackingType.Achievement, achievement.id,
					Enum.ContentTrackingStopType and Enum.ContentTrackingStopType.Manual or 0)
			end)
		end)
	elseif IsModifiedClick("CHATLINK") then
		Link(GetAchievementLink and GetAchievementLink(achievement.id))
	elseif OpenAchievementFrameToAchievement then
		if InCombatLockdown() then
			ns:Print("The achievements window can't be opened by addons in combat.")
		else
			OpenAchievementFrameToAchievement(achievement.id)
		end
	end
end

------------------------------------------------------------------------------
-- Rows
------------------------------------------------------------------------------

local function MakeText(parent, font)
	local text = parent:CreateFontString(nil, "OVERLAY", font)
	text:SetJustifyH("LEFT")
	text:SetWordWrap(false)
	return text
end

-- The tracker's round quest icon (as in the game's tracker), lit while it's your waypoint.
local function MakePOI(parent)
	local poi = CreateFrame("Button", nil, parent)
	poi:SetSize(18, 18)
	poi.glow = poi:CreateTexture(nil, "BACKGROUND")
	poi.glow:SetAtlas("UI-QuestPoi-OuterGlow")
	poi.glow:SetSize(30, 30)
	poi.glow:SetPoint("CENTER")
	poi.normal = poi:CreateTexture(nil, "ARTWORK")
	poi.normal:SetAllPoints()
	poi.icon = poi:CreateTexture(nil, "OVERLAY")
	poi.icon:SetSize(14, 14)
	poi.icon:SetPoint("CENTER")
	poi.number = poi:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	poi.number:SetPoint("CENTER", 0, 0)
	poi.number:SetShadowColor(0, 0, 0, 1)
	poi.number:SetShadowOffset(1, -1)
	local glow = poi:CreateTexture(nil, "HIGHLIGHT")
	glow:SetAtlas("UI-QuestPoi-InnerGlow")
	glow:SetAllPoints()
	glow:SetBlendMode("ADD")
	-- number: its place on the route (Number the Route), in the circle: white with a shadow
	-- (readable on the bronze), #1 larger and the brightest (next). Finished: its title says so.
	function poi:SetQuest(questID, finished, number)
		self.questID = questID
		local selected = C_SuperTrack.GetSuperTrackedQuestID() == questID
		self.normal:SetAtlas(selected and "UI-QuestPoi-QuestNumber-SuperTracked" or "UI-QuestPoi-QuestNumber")
		self.glow:SetShown(selected)
		self.number:SetFontObject(number == 1 and "GameFontHighlight" or "GameFontHighlightSmall")
		if number and number >= 10 then
			-- (two digits: smaller, to fit in the circle)
			local font = GameFontHighlightSmall
			local file, _, flags
			if type(font) == "table" and font.GetFont then
				file, _, flags = font:GetFont()
			end
			if file then
				self.number:SetFont(file, 8, flags or "")
			end
		end
		self.number:SetText(number and tostring(number) or "")
		self.number:SetTextColor(1, 1, 1)
		-- A finished quest's icon has the turn-in "?" in it (its number instead, on the route).
		self.icon:SetAtlas("UI-QuestIcon-TurnIn-Normal")
		self.icon:SetShown(finished == true and not number)
		-- An empty circle stays in the background: the "?", the route and your waypoint stand out.
		if selected or number == 1 or (finished and not number) then
			self:SetAlpha(1)
		else
			self:SetAlpha(number and 0.8 or 0.5)
		end
	end
	poi:SetScript("OnClick", function(self)
		ToggleWaypoint(self.questID)
	end)
	poi:SetScript("OnEnter", function(self)
		OnQuestEnter(self:GetParent())
	end)
	poi:SetScript("OnLeave", GameTooltip_Hide)
	return poi
end

local CREATE = {}

function CREATE.section()
	local row = CreateFrame("Button", nil, frame.scroll.content)
	row:SetHeight(SECTION_HEIGHT)
	-- A dark band fading to the right behind its title: readable on any ground, with or without
	-- the list's background.
	row.band = UI.CreateSectionBand(row, frame)
	row.band:SetPoint("BOTTOMLEFT")
	row.band:SetPoint("RIGHT")
	row.text = MakeText(row, "GameFontNormalSmall")
	row.text:SetPoint("LEFT", row.band, "LEFT", 6, 0)
	UI.StyleSectionTitle(row.text)
	row.arrow = row:CreateTexture(nil, "ARTWORK")
	row.arrow:SetSize(10, 10)
	row.arrow:SetPoint("LEFT", row.text, "RIGHT", 4, 0)
	row.arrow:SetAtlas("common-icon-forwardarrow")
	local highlight = row:CreateTexture(nil, "HIGHLIGHT")
	highlight:SetAllPoints(row.band)
	highlight:SetColorTexture(1, 1, 1, 0.04)
	row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	row:SetScript("OnClick", function(self, mouseButton)
		if mouseButton == "RightButton" then
			MenuUtil.CreateContextMenu(self, function(_, root)
				tracker.SectionMenu(root, self.entry)
			end)
		else
			tracker.Fold(self.entry.id, not self.entry.folded)
		end
	end)
	row:SetScript("OnEnter", function(self)
		local entry = self.entry
		if entry and entry.id == "hidden" then
			UI.ShowTooltip(self, "Hidden", "Quests you hid from the tracker (right-click one: Show Again). Right-click: its size.")
		elseif entry and (beyond[entry.id] or 0) > 0 then
			UI.ShowTooltip(self, entry.label, ("%d more: scroll it with the mouse wheel. Right-click: its size."):format(beyond[entry.id]))
		end
	end)
	row:SetScript("OnLeave", GameTooltip_Hide)
	return row
end

function CREATE.quest()
	local row = CreateFrame("Button", nil, frame.scroll.content)
	row:SetHeight(QUEST_HEIGHT)
	row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	local highlight = row:CreateTexture(nil, "HIGHLIGHT")
	highlight:SetAllPoints()
	highlight:SetColorTexture(1, 1, 1, 0.05)
	row.poi = MakePOI(row)
	row.poi:SetPoint("LEFT", 2, 0)
	-- Columns: progress and distance at fixed widths (they line up), the item button's at the end.
	row.distance = MakeText(row, "GameFontHighlightSmall")
	row.distance:SetJustifyH("RIGHT")
	row.distance:SetWidth(DISTANCE_WIDTH)
	row.progress = MakeText(row, "GameFontHighlightSmall")
	row.progress:SetJustifyH("RIGHT")
	row.progress:SetWidth(PROGRESS_WIDTH)
	-- Just progressed: a gold glow fading out (tracker.FlashStep).
	row.flash = row:CreateTexture(nil, "BACKGROUND")
	row.flash:SetAllPoints()
	row.flash:SetColorTexture(1, 0.82, 0, 1)
	row.flash:SetAlpha(0)
	row.progress:SetPoint("RIGHT", row.distance, "LEFT", 0, 0)
	row.title = MakeText(row, "GameFontNormal")
	row.title:SetPoint("LEFT", INDENT, 0)
	row.title:SetPoint("RIGHT", row.progress, "LEFT", -4, 0)
	row:SetScript("OnClick", OnQuestClick)
	row:SetScript("OnEnter", OnQuestEnter)
	row:SetScript("OnLeave", GameTooltip_Hide)
	return row
end

-- A zone's subtitle in Quests: lighter than a section's title (no band, no capitals), a click
-- folds it.
function CREATE.zone()
	local row = CreateFrame("Button", nil, frame.scroll.content)
	row:SetHeight(ZONE_HEIGHT)
	row.text = MakeText(row, "GameFontHighlightSmall")
	row.text:SetPoint("BOTTOMLEFT", 10, 2)
	row.text:SetTextColor(unpack(UI.SUBHEADING))
	row.arrow = row:CreateTexture(nil, "ARTWORK")
	row.arrow:SetSize(8, 8)
	row.arrow:SetPoint("LEFT", row.text, "RIGHT", 4, 0)
	row.arrow:SetAtlas("common-icon-forwardarrow")
	row.arrow:SetAlpha(0.6)
	local highlight = row:CreateTexture(nil, "HIGHLIGHT")
	highlight:SetAllPoints()
	highlight:SetColorTexture(1, 1, 1, 0.04)
	row:SetScript("OnClick", function(self)
		tracker.Fold(self.entry.id, not self.entry.folded)
	end)
	return row
end

-- Between this zone's parts and the rest.
function CREATE.divider()
	local row = CreateFrame("Frame", nil, frame.scroll.content)
	row:SetHeight(DIVIDER_HEIGHT)
	local line = row:CreateTexture(nil, "ARTWORK")
	line:SetColorTexture(1, 1, 1, 0.12)
	line:SetHeight(1)
	line:SetPoint("LEFT", 8, 0)
	line:SetPoint("RIGHT", -8, 0)
	return row
end

-- What's tucked away (Focus): pointing at it (or a click) brings it back.
function CREATE.more()
	local row = CreateFrame("Button", nil, frame.scroll.content)
	row:SetHeight(MORE_HEIGHT)
	row.text = MakeText(row, "GameFontDisableSmall")
	row.text:SetPoint("LEFT", 8, 0)
	row.text:SetPoint("RIGHT", -8, 0)
	row.text:SetTextColor(unpack(FOOTER_TEXT))
	local highlight = row:CreateTexture(nil, "HIGHLIGHT")
	highlight:SetAllPoints()
	highlight:SetColorTexture(1, 1, 1, 0.04)
	row:SetScript("OnClick", function()
		tracker.Open()
	end)
	-- (brighter while pointed at: it can be clicked)
	row:SetScript("OnEnter", function(self)
		self.text:SetTextColor(unpack(FOOTER_HOVER))
	end)
	row:SetScript("OnLeave", function(self)
		self.text:SetTextColor(unpack(FOOTER_TEXT))
	end)
	return row
end

function CREATE.line()
	local row = CreateFrame("Frame", nil, frame.scroll.content)
	row:SetHeight(LINE_HEIGHT)
	row.text = MakeText(row, "GameFontHighlightSmall")
	row.text:SetPoint("LEFT", INDENT + 2, 0)
	row.text:SetPoint("RIGHT", -4, 0)
	return row
end

local function CreateIconRow(onClick)
	local row = CreateFrame("Button", nil, frame.scroll.content)
	row:SetHeight(QUEST_HEIGHT)
	row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	local highlight = row:CreateTexture(nil, "HIGHLIGHT")
	highlight:SetAllPoints()
	highlight:SetColorTexture(1, 1, 1, 0.05)
	row.icon = row:CreateTexture(nil, "ARTWORK")
	row.icon:SetSize(14, 14)
	row.icon:SetPoint("LEFT", 4, 0)
	row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	row.right = MakeText(row, "GameFontHighlightSmall")
	row.right:SetPoint("RIGHT", -4, 0)
	row.right:SetJustifyH("RIGHT")
	row.title = MakeText(row, "GameFontNormal")
	row.title:SetPoint("LEFT", INDENT, 0)
	row.title:SetPoint("RIGHT", row.right, "LEFT", -4, 0)
	row:SetScript("OnClick", onClick)
	return row
end

function CREATE.recipe()
	return CreateIconRow(OnRecipeClick)
end

function CREATE.achievement()
	local row = CreateIconRow(OnAchievementClick)
	row:SetScript("OnEnter", function(self)
		local achievement = self.entry and self.entry.achievement
		if achievement then
			UI.ListTooltip(self, "ANCHOR_LEFT")
			GameTooltip:AddLine(achievement.name, 1, 0.82, 0)
			if achievement.description then
				GameTooltip:AddLine(achievement.description, 1, 1, 1, true)
			end
			for _, criteria in ipairs(achievement.criteria) do
				local shade = criteria.done and 0.5 or 1
				GameTooltip:AddLine((criteria.done and CHECK or "- ") .. criteria.text, shade, shade, shade, true)
			end
			GameTooltip:Show()
		end
	end)
	row:SetScript("OnLeave", GameTooltip_Hide)
	return row
end

local HEIGHTS = { section = SECTION_HEIGHT, quest = QUEST_HEIGHT, line = LINE_HEIGHT, recipe = QUEST_HEIGHT,
	achievement = QUEST_HEIGHT, divider = DIVIDER_HEIGHT, more = MORE_HEIGHT, zone = ZONE_HEIGHT }

-- Puts an entry's words (and colours) on its row: all that changes in combat.
local function Fill(row, entry)
	row.entry = entry
	local kind = entry.kind
	-- What it is on Wowhead (Ctrl+C over it: Wowhead Link).
	if kind == "quest" then
		row.wowheadPage, row.wowheadID = "quest", entry.id
	elseif kind == "recipe" then
		row.wowheadPage, row.wowheadID = "spell", entry.recipe.recipeID
	elseif kind == "achievement" then
		row.wowheadPage, row.wowheadID = "achievement", entry.achievement.id
	end
	if kind == "section" then
		local more = (beyond[entry.id] or 0) > 0 and ("  |cffd9b866+%d more|r"):format(beyond[entry.id]) or ""
		row.text:SetText(("%s  %s%d|r%s"):format(entry.label:upper(), UI.COUNT, entry.count, more))
		row.arrow:SetRotation(entry.folded and 0 or -math.pi / 2)
	elseif kind == "quest" then
		local title = entry.title
		local color = entry.level and GetQuestDifficultyColor and GetQuestDifficultyColor(entry.level)
		local green = entry.finished and ns:GetOption("questTrackerFinishedGreen")
		if entry.level and entry.level > 0 and ns:IsModuleEnabled("questLevel") then
			local level = ("[%d]"):format(entry.level)
			if color then
				-- (in its colour, darker: behind the title; finished too, so an easy quest still
				-- shows as one)
				level = ("|cff%02x%02x%02x%s|r"):format(math.floor(color.r * 255 * LEVEL_SHADE + 0.5),
					math.floor(color.g * 255 * LEVEL_SHADE + 0.5), math.floor(color.b * 255 * LEVEL_SHADE + 0.5), level)
			end
			title = level .. " " .. title
		end
		if entry.section == "now" and progress.IsPinned(entry.id) then
			title = PIN .. title -- (you added it: why it's there)
		end
		if green then
			-- Finished: green, and a tick (green alone could be an easy quest). Done's quieter.
			title = CHECK .. title
			row.title:SetText(title)
			row.title:SetTextColor(unpack(entry.section == "done" and DONE_GREEN or FINISHED_GREEN))
		elseif color then
			row.title:SetText(title)
			-- (the game's grey for trivial quests, a little lighter: readable on a bright ground)
			local grey = color.r == color.g and color.g == color.b
			local lift = grey and math.max(color.r, 0.66) or nil
			row.title:SetTextColor(lift or color.r, lift or color.g, lift or color.b)
		else
			row.title:SetText(title)
			row.title:SetTextColor(unpack(UI.GOLD))
		end
		-- The title comes first: progress has a column (empty on a quest showing its objectives,
		-- which then gives the title its room), and the distance only shows when the whole title
		-- fits beside it.
		-- A finished quest's turn-in place is as wide as it is (up to TURN_IN_WIDTH; the arrow 10).
		local progress = entry.expanded and not entry.finished and not entry.place and "" or entry.summary
		if entry.timerEnds then
			progress = TimeLeft(entry.timerEnds) -- (the time left comes first)
		end
		local progressWidth = progress ~= "" and PROGRESS_WIDTH or 0
		local mode = ns:GetValue("questTrackerDistances") or "zone"
		local distance = (mode == "all" or (mode == "zone" and entry.near)) and entry.distance
			and Yards(entry.distance) or ""
		-- The item button's room only on a quest with one.
		local itemSpace = entry.item and ITEM_WIDTH + 2 or 0
		local contentWidth = frame.contentWidth or (ns:GetValue("questTrackerListWidth") or 260) - 6
		local line = contentWidth - INDENT - itemSpace - 4 - RIGHT_PAD
		if (entry.finished or entry.place) and progress ~= "" and not entry.timerEnds then
			-- Where it's handed in: as wide as it is, but the title comes first (the place is cut
			-- short before the title is, down to TURN_IN_MIN).
			local arrow = progress:find(TO, 1, true) and 10 or 0
			tracker.measureSmall:SetText((progress:gsub("|A.-|a", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")))
			local wanted = math.min(TURN_IN_WIDTH, math.ceil(tracker.measureSmall:GetStringWidth()) + arrow + 2)
			tracker.measure:SetText(title)
			-- (2 to spare: a title exactly as wide as its room is cut short)
			local left = line - math.ceil(tracker.measure:GetStringWidth()) - 2
			progressWidth = math.max(math.min(wanted, TURN_IN_MIN), math.min(wanted, left))
		end
		row.progress:SetText(progress)
		row.progress:SetWidth(math.max(progressWidth, 0.1))
		row.rightWidth, row.lineWidth = progressWidth, line
		row.flash:SetAlpha(0)
		row.progress:SetTextColor(1, 1, 1)
		local room = line - progressWidth
		tracker.measure:SetText(distance)
		local distanceWidth = distance ~= "" and math.ceil(tracker.measure:GetStringWidth()) + 6 or 0
		tracker.measure:SetText(title)
		if distanceWidth > 0 and tracker.measure:GetStringWidth() > room - distanceWidth then
			distance, distanceWidth = "", 0
		end
		row.distance:SetText(distance ~= "" and ("|cff888888%s|r"):format(distance) or "")
		row.distance:SetWidth(math.max(distanceWidth, 0.1))
		row.distance:ClearAllPoints()
		row.distance:SetPoint("RIGHT", -(itemSpace + RIGHT_PAD), 0)
		row.title:SetAlpha(entry.hidden and 0.5 or 1)
		row.poi:SetQuest(entry.id, entry.finished, entry.number)
	elseif kind == "zone" then
		local detail = entry.levels and ("%d · %s"):format(entry.count, entry.levels) or tostring(entry.count)
		row.text:SetText(("%s  |cff8c8c8c%s|r"):format(entry.label, detail))
		row.arrow:SetRotation(entry.folded and 0 or -math.pi / 2)
	elseif kind == "more" then
		local parts = {}
		for _, each in ipairs(entry.tucked) do
			-- (the counts a step brighter, in the section titles' colour)
			table.insert(parts, ("%s |cffe6dbc2%d|r"):format(SECTION_LABELS[each.key], each.count))
		end
		row.text:SetText("+ " .. table.concat(parts, "  ·  "))
		tracker.moreRow = row
	elseif kind == "line" then
		row.text:SetText((entry.done and CHECK or "") .. entry.text)
		row.text:SetTextColor(unpack(entry.done and OBJECTIVE_DONE or OBJECTIVE_TEXT))
	elseif kind == "recipe" then
		row.title:SetText(entry.recipe.name)
		row.title:SetTextColor(unpack(UI.GOLD))
		row.icon:SetTexture(entry.recipe.icon)
		row.right:SetText(entry.summary)
	elseif kind == "achievement" then
		row.title:SetText(entry.achievement.name)
		row.title:SetTextColor(unpack(UI.GOLD))
		row.icon:SetTexture(entry.achievement.icon)
		row.right:SetText("")
	end
end

local function Shape(entries)
	local parts = {}
	for _, entry in ipairs(entries) do
		table.insert(parts, entry.kind .. ":" .. tostring(entry.id) .. (entry.item and "i" or ""))
	end
	return table.concat(parts, ",")
end

------------------------------------------------------------------------------
-- The list
------------------------------------------------------------------------------

-- "QUESTS 30/40": the quests in your log, of the most you can have (amber when nearly full);
-- showing tracked quests: "21 tracked · 30/40".
local function HeaderTitle()
	local count = #progress.LogQuests()
	local most = C_QuestLog.GetMaxNumQuestsCanAccept and C_QuestLog.GetMaxNumQuestsCanAccept()
	local inLog = tostring(count)
	if type(most) == "number" and most > 0 then
		inLog = ((count >= most - 2) and "|cffff9933%d/%d|r" or "%d/%d"):format(count, most)
	end
	if ns:GetValue("questTrackerShow") == "tracked" then
		return ("QUESTS  |cff808080%d tracked · |r%s"):format(C_QuestLog.GetNumQuestWatches() or 0, inLog)
	end
	return ("QUESTS  |cff808080%s|r"):format(inLog)
end

local function CreateFrameOnce()
	frame = UI.CreateListFrame({
		name = "NraKitQuestTracker",
		prefix = "questTrackerList",
		positionKey = "questTrackerPosition",
		defaultPoint = { "TOPRIGHT", "TOPRIGHT", -90, -260 },
		headerHeight = HEADER_HEIGHT,
		resize = { widthKey = "questTrackerListWidth", widthMin = 180, widthMax = 480 },
	})
	tracker.frame = frame
	-- Measures a title's whole width (no width of its own to cut it short).
	tracker.measure = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	tracker.measure:Hide()
	tracker.measureSmall = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall") -- (the right column's)
	tracker.measureSmall:Hide()
	local header = frame.header
	frame.title = header:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	frame.title:SetPoint("LEFT", 8, 0)
	frame.title:SetTextColor(unpack(UI.ACCENT))
	frame.arrow = header:CreateTexture(nil, "ARTWORK")
	frame.arrow:SetSize(12, 12)
	frame.arrow:SetPoint("RIGHT", -8, 0)
	frame.arrow:SetAtlas("common-icon-forwardarrow")
	-- The cog: click for quick settings, right-click for all of them (every list's, ListFrame.lua).
	-- Faded in combat (In combat: Faded): the quest item buttons (not in the list) fade with it.
	frame.OnCombatFade = function()
		tracker.FadeItems()
	end
	local cog = UI.CreateListCog(frame, { title = "Quest Tracker", settings = "Quest Tracker", moduleKey = module.key,
		menu = function(root)
			tracker.QuickItems(root)
		end })
	cog:SetPoint("RIGHT", frame.arrow, "LEFT", -6, 0)
	-- The eye (crossed out, the game's "hidden"): bright while sections are tucked away or faded
	-- (your focus), faint while everything shows. A click: Show Everything, or back. Only while
	-- something is out of focus.
	local eye = CreateFrame("Button", nil, header)
	eye:SetSize(16, 16)
	eye:SetPoint("RIGHT", frame.link, "LEFT", -6, 0) -- (the link: there while attached)
	eye.icon = eye:CreateTexture(nil, "ARTWORK")
	eye.icon:SetAllPoints()
	eye.icon:SetAtlas("transmog-icon-hidden")
	function tracker.UpdateEye()
		eye:SetShown(tracker.AnyOutOfFocus(true))
		eye.icon:SetAlpha(tracker.ShowingAll() and (eye:IsMouseOver() and 0.6 or 0.35) or (eye:IsMouseOver() and 1 or 0.8))
	end
	eye:SetScript("OnClick", function(self)
		tracker.ShowAll()
		PlaySound(tracker.ShowingAll() and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
		if GameTooltip:IsOwned(self) then
			self:GetScript("OnEnter")(self)
		end
	end)
	eye:SetScript("OnEnter", function(self)
		tracker.UpdateEye()
		GameTooltip:SetOwner(self, "ANCHOR_LEFT")
		if tracker.ShowingAll() then
			GameTooltip_SetTitle(GameTooltip, "Showing Everything")
			GameTooltip_AddInstructionLine(GameTooltip, "Click: back to your focus")
		else
			GameTooltip_SetTitle(GameTooltip, "Show Everything")
			GameTooltip:AddLine("Every section in view until you click again. Your focus settings stay as they are.", 1, 1, 1, true)
		end
		if inCombat and tracker.Tucking() then
			GameTooltip:AddLine("In combat: tucked sections come back when the fight ends.", 1, 0.5, 0.25, true)
		end
		GameTooltip_AddInstructionLine(GameTooltip, "A key for it: Key Bindings > NraKit")
		GameTooltip:Show()
	end)
	eye:SetScript("OnLeave", function()
		tracker.UpdateEye()
		GameTooltip_Hide()
	end)
	frame.eye = eye
	tracker.UpdateEye()
	-- Click: fold. Right-click: settings. Shift-click: hide until the next login.
	header:SetScript("OnClick", function(_, button)
		GameTooltip:Hide()
		if button == "RightButton" then
			ns:OpenSettings("Quest Tracker", module.key)
		elseif IsShiftKeyDown() then
			hiddenThisSession = true
			tracker.Refresh()
			ns:Print("The quest tracker is hidden until your next login. /nra tracker show brings it back.")
		else
			tracker.Fold("all", not DB().folded.all)
		end
	end)
	header:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_LEFT")
		GameTooltip_SetTitle(GameTooltip, "Quest Tracker")
		GameTooltip_AddInstructionLine(GameTooltip, DB().folded.all and "Click: unfold" or "Click: fold")
		GameTooltip_AddInstructionLine(GameTooltip, "Shift-click: hide until your next login")
		GameTooltip_AddInstructionLine(GameTooltip, "Right-click (or the cog): settings")
		if not ns:GetOption("questTrackerListLock") then
			GameTooltip_AddInstructionLine(GameTooltip, UI.ListDragHint(frame))
		end
		GameTooltip:Show()
	end)
	header:SetScript("OnLeave", GameTooltip_Hide)
	-- Quest item buttons sit over the rows (secure: placed out of combat), so in combat the list
	-- doesn't move: no dragging, no scrolling.
	local drag = frame:GetScript("OnDragStart")
	frame:SetScript("OnDragStart", function(self)
		if not InCombatLockdown() then
			drag(self)
		end
	end)
	frame:HookScript("OnDragStop", function()
		-- (growing with its items, its room depends on where it is: the sections' sizes too)
		shape = nil
		tracker.Refresh()
	end)
	frame.scroll:HookScript("OnVerticalScroll", function()
		tracker.PlaceItems()
	end)
	frame.scroll:HookScript("OnMouseWheel", function()
		tracker.PlaceItems()
	end)
	-- Distances change as you move, and Now's minutes run out.
	frame.tick = 0
	frame:HookScript("OnUpdate", function(self, elapsed)
		if slide then
			SlideStep()
		end
		UpdateFocus()
		if next(flashAt) then
			tracker.FlashStep()
		end
		-- A section's scroll marker: while the mouse is over it.
		for _, clip in pairs(clips) do
			local over = clip:IsMouseOver()
			if over ~= clip.over then
				clip.over = over
				clip:UpdateThumb()
			end
		end
		self.tick = self.tick + (elapsed or 0)
		if self.tick >= 1 then
			self.tick = 0
			tracker.TimerStep()
			tracker.Refresh()
		end
	end)
end

------------------------------------------------------------------------------
-- Section sizes: a section shows all its rows, up to a number of rows (past that it scrolls on
-- its own), or fills the room the others leave (one section; it scrolls past that). The list
-- itself then doesn't scroll: what you want in view stays in view.
------------------------------------------------------------------------------

local PEEK = 8
local ALL_ROWS = 21 -- a size slider's far end: no limit
local SIZE_DEFAULTS = {} -- (all: the list grows with its items, Quests fills the rest)
local PRESETS = { 3, 5, 8, 12 } -- on the menus (the settings' sliders take any number)

-- Each section's size is a slider (questTrackerSizeZone...: 1 to 20 rows, or All at its end);
-- which one fills the rest is one choice (questTrackerFill), so only one can. In the settings
-- under Section Sizes, and as presets on the titles' and the cog's menus.
local SIZE_KEYS = {}
for _, key in ipairs(SECTION_ORDER) do
	SIZE_KEYS[key] = "questTrackerSize" .. key:gsub("^%l", string.upper)
end

-- "fill", "all" or a number of rows.
local function Limit(key)
	if (ns:GetValue("questTrackerFill") or "quests") == key then
		return "fill"
	end
	local rows = tonumber(ns:GetValue(SIZE_KEYS[key])) or SIZE_DEFAULTS[key] or ALL_ROWS
	return rows >= ALL_ROWS and "all" or rows
end
tracker.Limit = Limit

function tracker.SetLimit(key, limit)
	if limit == "fill" then
		ns:SetSetting("questTrackerFill", key)
		return
	end
	if Limit(key) == "fill" then
		ns:SetSetting("questTrackerFill", "none")
	end
	ns:SetSetting(SIZE_KEYS[key], limit == "all" and ALL_ROWS or limit)
end

------------------------------------------------------------------------------
-- Focus: sections out of focus (questTrackerFade<Section>) go one of two ways
-- (questTrackerFocusMode):
--   Tuck Away: out of the list, a line at its end saying what's there. Pointing at the header
--   (or that line) a moment brings them back, sliding in; they go again when the mouse has left
--   the list (its "Stays after the mouse leaves"): faded out with the hidden header and hover
--   background, then tucked. Rows you point at never bring them back, so
--   nothing moves under the mouse while you aim at a quest.
--   Fade in Place: faded to one level (titles less), back while the mouse is near the list.
-- In combat the list can't change shape (its item buttons): what's tucked stays tucked, and
-- "In combat: fade all but Now" fades in place. Quest item buttons fade with their row.
------------------------------------------------------------------------------

local FADE_KEYS = {}
for _, key in ipairs(SECTION_ORDER) do
	FADE_KEYS[key] = "questTrackerFade" .. key:gsub("^%l", string.upper)
end
local OPEN_DELAY = 0.25 -- the header pointed at this long: tucked sections come back
local focusMix = 0 -- 0: out of focus; 1: everything back (the list's presence: one clock with
-- its hidden header and hover background)
local open = false -- tucked sections brought back
local pointedAt -- since when the header (or the tucked line) is pointed at

local function Tucking()
	return (ns:GetValue("questTrackerFocusMode") or "tuck") == "tuck"
end
tracker.Tucking = Tucking

-- Show Everything (the eye on the header, or its key): every section in view, your focus kept
-- for when you turn it off. Kept over a reload.
local function ShowingAll()
	return DB().showAll == true
end
tracker.ShowingAll = ShowingAll

-- Out of focus by its setting (the eye aside).
local function SetOutOfFocus(key)
	return key ~= nil and FADE_KEYS[key] ~= nil and ns:GetOption(FADE_KEYS[key]) == true
end

local function OutOfFocus(key)
	return not ShowingAll() and SetOutOfFocus(key)
end

-- Left out of the list now (Entries).
function tracker.Tucked(key)
	return Tucking() and not open and OutOfFocus(key)
end

local function CombatFaded(key)
	return inCombat and key ~= nil and key ~= "now" and FADE_KEYS[key] ~= nil and ns:GetOption("questTrackerCombatFocus")
end

local function Faded(key)
	return OutOfFocus(key) or CombatFaded(key)
end
tracker.Faded = Faded

-- A row's opacity: its scroll edge's (CountBeyond), coming in (a new row sliding in), and its
-- section's focus.
local function ApplyFocus(item)
	local focus = 1
	if Faded(item.section) then
		local faded = ns:GetValue("questTrackerFadedAlpha") or 0.3
		if Tucking() and OutOfFocus(item.section) then
			faded = 0 -- (brought back: from nothing, and back to nothing before it's tucked)
		elseif item.entry.kind == "section" then
			faded = math.min(1, faded + 0.3) -- (a title stays readable: you see what's there)
		end
		focus = faded + (1 - faded) * focusMix
	end
	item.alpha = (item.edge or 1) * (item.appear or 1) * focus
	item.row:SetAlpha(item.alpha)
end

local function ApplyAllFocus()
	for _, item in ipairs(rows) do
		ApplyFocus(item)
	end
	if tracker.FadeItems then
		tracker.FadeItems()
	end
end
tracker.ApplyAllFocus = ApplyAllFocus

local function AnyOutOfFocus(set)
	for _, key in ipairs(SECTION_ORDER) do
		if (set and SetOutOfFocus or OutOfFocus)(key) then
			return true
		end
	end
	return false
end
tracker.AnyOutOfFocus = AnyOutOfFocus

-- Show Everything on or off (nil: the other way). In combat a tucked section can't come back
-- (the list keeps its shape): it does when the fight ends.
function tracker.ShowAll(on)
	if on == nil then
		on = not ShowingAll()
	end
	DB().showAll = on or nil
	open, pointedAt = false, nil
	if tracker.UpdateEye then
		tracker.UpdateEye()
	end
	if inCombat then
		tracker.Refresh()
	else
		tracker.Reshape()
	end
	ApplyAllFocus()
end

-- Brings the tucked sections back (pointing at the header or the tucked line, or clicking it).
function tracker.Open()
	if open or inCombat then
		return
	end
	open, pointedAt = true, nil
	frame.nearAt = GetTime() -- (clicked: it stays like the mouse was there)
	tracker.Reshape()
end

-- Every frame (after the list's own OnUpdate): brought back or tucked (Tuck Away), or faded with
-- the list's presence, so sections, the hidden header and the hover background go together.
function UpdateFocus()
	local now = GetTime()
	local presence = frame.presence or 0
	if Tucking() and AnyOutOfFocus() and not inCombat then
		if not open then
			local more = tracker.moreRow
			local pointed = (frame.header:IsShown() and frame.header:IsMouseOver())
				or (more ~= nil and more:IsShown() and more:IsMouseOver())
			if not pointed then
				pointedAt = nil
			elseif not pointedAt then
				pointedAt = now
			elseif now - pointedAt >= OPEN_DELAY then
				tracker.Open()
			end
			return
		end
		if presence == 0 and not frame:MouseStays() then
			open = false -- faded out with the header: tucked away
			tracker.Reshape()
			return
		end
	end
	if focusMix ~= presence then
		focusMix = presence
		ApplyAllFocus()
	end
end

-- The Focus presets (the cog): which sections fade. Ready to Hand In never: finishing a quest
-- is what you want to see.
local FOCUS_PRESETS = {
	{ "Everything", {} },
	{ "Now and This Zone", { done = true, quests = true, hidden = true, recipes = true, achievements = true } },
	{ "Now Only", { zone = true, done = true, quests = true, hidden = true, recipes = true, achievements = true } },
}

local function IsPreset(fades)
	for _, key in ipairs(SECTION_ORDER) do
		if (fades[key] == true) ~= (ns:GetOption(FADE_KEYS[key]) == true) then
			return false
		end
	end
	return true
end

function tracker.SetFocus(fades)
	for _, key in ipairs(SECTION_ORDER) do
		ns:SetSetting(FADE_KEYS[key], fades[key] == true)
	end
end

local function AddLimitChoices(menu, key)
	local function Radio(label, limit)
		menu:CreateRadio(label, function()
			return Limit(key) == limit
		end, function()
			tracker.SetLimit(key, limit)
		end)
	end
	Radio("Show All", "all")
	-- (a size set with the slider shows in its place among them)
	local rows, current, listed = {}, Limit(key), false
	for _, each in ipairs(PRESETS) do
		table.insert(rows, each)
		listed = listed or each == current
	end
	if type(current) == "number" and not listed then
		table.insert(rows, current)
		table.sort(rows)
	end
	for _, each in ipairs(rows) do
		Radio(("Up to %d Rows"):format(each), each)
	end
	Radio("Fill the Rest", "fill")
end

-- A section title's right-click menu.
function tracker.SectionMenu(root, entry)
	root:CreateTitle(entry.label)
	AddLimitChoices(root, entry.id)
	root:CreateDivider()
	root:CreateCheckbox("Out of Focus", function()
		return ns:GetOption(FADE_KEYS[entry.id])
	end, function()
		ns:SetSetting(FADE_KEYS[entry.id], not ns:GetOption(FADE_KEYS[entry.id]))
	end)
	root:CreateDivider()
	local order = tracker.SectionOrder()
	local up = root:CreateButton("Move Up", function()
		tracker.MoveSection(entry.id, -1)
	end)
	local down = root:CreateButton("Move Down", function()
		tracker.MoveSection(entry.id, 1)
	end)
	if up.SetEnabled then
		up:SetEnabled(order[1] ~= entry.id)
		down:SetEnabled(order[#order] ~= entry.id)
	end
	root:CreateButton(entry.folded and "Unfold" or "Fold", function()
		tracker.Fold(entry.id, not entry.folded)
	end)
end

-- The runs of rows under each section title: { key, first, last, height, quests = { tops } }.
local function Blocks(list)
	local blocks, at, block = {}, {}, nil
	for index, entry in ipairs(list) do
		if entry.kind == "section" or entry.kind == "divider" then
			block = entry.kind == "section" and { key = entry.id, section = entry, height = 0, quests = {} } or nil
		elseif block then
			if not block.first then
				block.first = index
				table.insert(blocks, block)
				at[index] = block
			end
			block.last = index
			if entry.kind ~= "line" and entry.kind ~= "zone" then
				table.insert(block.quests, block.height)
			end
			block.height = block.height + HEIGHTS[entry.kind]
		end
	end
	return blocks, at
end

-- How tall each section is shown (block.shown): the room is shared out by their sizes. The
-- rest (titles, the divider, rows without titles) always shows.
local function Budget(blocks, list)
	local room = frame:ItemsRoom({}) - 4
	local used, fill = 0, nil
	local inBlock = {}
	for _, block in ipairs(blocks) do
		for index = block.first, block.last do
			inBlock[index] = true
		end
		local limit = Limit(block.key)
		if limit == "fill" and not fill then
			fill = block
		else
			-- (past its rows: a sliver of the next one peeks in, so it plainly goes on)
			block.shown = type(limit) == "number" and math.min(block.height, limit * QUEST_HEIGHT + PEEK) or block.height
			used = used + block.shown
		end
	end
	for index, entry in ipairs(list) do
		if not inBlock[index] then
			used = used + HEIGHTS[entry.kind]
		end
	end
	if fill then
		fill.shown = math.min(fill.height, math.max(room - used, 2 * QUEST_HEIGHT))
		used = used + fill.shown
	end
	return used
end

-- A section scrolling on its own, at a glance: the quests out of view in its title ("+7 more"),
-- and the rows at a cut edge faded (the one cut off faint, the one before it half), so the list
-- visibly goes on; that works on any ground, unlike a dark fade.
local function CountBeyond(clip)
	local block, offset = clip.block, clip:GetVerticalScroll() or 0
	local count = 0
	for _, top in ipairs(block.quests) do
		if top < offset - 1 or top + QUEST_HEIGHT > offset + block.shown + 1 then
			count = count + 1
		end
	end
	beyond[block.key] = count
	local above, below = offset > 1, offset < block.height - block.shown - 1
	for _, item in ipairs(rows) do
		if item.clip == clip then
			local top = item.offset - offset
			local bottom = top + HEIGHTS[item.entry.kind]
			local alpha = 1
			if (below and bottom > block.shown + 1) or (above and top < -1) then
				alpha = 0.3
			elseif (below and bottom > block.shown - QUEST_HEIGHT) or (above and top < QUEST_HEIGHT) then
				alpha = 0.65
			end
			item.edge = alpha
			ApplyFocus(item)
		end
	end
	for _, item in ipairs(rows) do
		if item.entry == block.section then
			Fill(item.row, item.entry)
		end
	end
end

local function NewClip()
	local holder = CreateFrame("Frame", nil, frame.scroll.content)
	local clip = UI.CreateScrollArea(holder)
	clip:SetAllPoints(holder)
	clip.markerOffset = 1 -- in the list's margin, so the rows keep their width
	-- Its marker always shows (brighter with the mouse over it), on a faint track: this part
	-- scrolls.
	local track = holder:CreateTexture(nil, "ARTWORK")
	track:SetColorTexture(1, 1, 1, 0.1)
	track:SetWidth(1)
	track:SetPoint("TOPLEFT", holder, "TOPRIGHT", 2, -4)
	track:SetPoint("BOTTOMLEFT", holder, "BOTTOMRIGHT", 2, 4)
	function clip:ShowMarker()
		self.thumb:SetColorTexture(1, 1, 1, self.over and 0.6 or 0.35)
		return true
	end
	clip:HookScript("OnMouseWheel", function(self)
		scrolled[self.block.key] = self:GetVerticalScroll()
		CountBeyond(self)
		tracker.PlaceItems()
	end)
	holder.clip = clip
	return holder
end

-- The cog's menu: the settings you change while playing, then the rest.
local QUICK_CHOICES = { "questTrackerShow", "questTrackerSort", "questTrackerObjectives", "questTrackerDistances",
	"questTrackerFinished" }
local QUICK_CHECKS = { "questTrackerRoute", "questTrackerGroupZones", "questTrackerThisZone", "questTrackerSections", "questTrackerHideGame" }

local function OptionByKey(key)
	for _, option in ipairs(module.options) do
		if option.key == key then
			return option
		end
	end
end

-- "Show the game's tracker" from "Hide the game's tracker": a menu reads in Title Case.
local function MenuLabel(text)
	return (text:gsub("(%a)([%w']*)", function(first, rest)
		local word = first .. rest
		if word == "the" or word == "a" or word == "of" or word == "in" or word == "to" then
			return word
		end
		return first:upper() .. rest
	end):gsub("^%l", string.upper))
end

-- The whole menu (the tracker's settings, then the list's).
function tracker.QuickMenu(root)
	frame.cog.Menu(root)
end

-- The tracker's own part of it.
function tracker.QuickItems(root)
	for _, key in ipairs(QUICK_CHOICES) do
		local option = OptionByKey(key)
		local submenu = root:CreateButton(MenuLabel(option.name))
		for _, choice in ipairs(option.choices) do
			submenu:CreateRadio(choice[2], function()
				return ns:GetValue(key) == choice[1]
			end, function()
				ns:SetSetting(key, choice[1])
			end)
		end
	end
	local focus = root:CreateButton("Focus")
	focus:CreateCheckbox("Show Everything", ShowingAll, function()
		tracker.ShowAll()
	end)
	focus:CreateDivider()
	for _, preset in ipairs(FOCUS_PRESETS) do
		focus:CreateRadio(preset[1], function()
			return IsPreset(preset[2])
		end, function()
			tracker.SetFocus(preset[2])
		end)
	end
	focus:CreateDivider()
	-- Or your own: each section in focus or not (in your order).
	focus:CreateTitle("In Focus")
	for _, key in ipairs(tracker.SectionOrder()) do
		focus:CreateCheckbox(SECTION_LABELS[key], function()
			return not SetOutOfFocus(key)
		end, function()
			ns:SetSetting(FADE_KEYS[key], not SetOutOfFocus(key))
		end)
	end
	focus:CreateDivider()
	for _, choice in ipairs(OptionByKey("questTrackerFocusMode").choices) do
		focus:CreateRadio(choice[2], function()
			return (ns:GetValue("questTrackerFocusMode") or "tuck") == choice[1]
		end, function()
			ns:SetSetting("questTrackerFocusMode", choice[1])
		end)
	end
	local sizes = root:CreateButton("Section Sizes")
	for _, key in ipairs(SECTION_ORDER) do
		AddLimitChoices(sizes:CreateButton(SECTION_LABELS[key]), key)
	end
	root:CreateDivider()
	for _, key in ipairs(QUICK_CHECKS) do
		root:CreateCheckbox(MenuLabel(OptionByKey(key).name), function()
			return ns:GetOption(key)
		end, function()
			ns:SetSetting(key, not ns:GetOption(key))
		end)
	end
	local hidden = select(2, tracker.Quests())
	if #hidden > 0 then
		root:CreateDivider()
		root:CreateButton(("Show Hidden Quests (%d)"):format(#hidden), function()
			tracker.Fold("hidden", false)
		end)
	end
end

-- In combat, with quest item buttons out (they can't move then): whether folding `key` leaves
-- every row with an item where it is. So: the header on top (the list grows down from it), and
-- the section or zone below every quest with an item; a section, also not below the one that
-- fills the rest (that one would get shorter or longer).
local function FoldsInPlace(key)
	if key == "all" or (ns:GetValue("questTrackerListGrow") or "down") == "up" then
		return false
	end
	local fill = ns:GetValue("questTrackerFill") or "quests"
	local target, kind, lastItem, fillAt
	for index, item in ipairs(rows) do
		local entry = item.entry
		if not target and (entry.kind == "section" or entry.kind == "zone") and entry.id == key then
			target, kind = index, entry.kind
		end
		if entry.kind == "section" and entry.id == fill then
			fillAt = index
		end
		if entry.kind == "quest" and entry.item then
			lastItem = index
		end
	end
	return target ~= nil and (not lastItem or target > lastItem)
		and (kind == "zone" or not fillAt or fillAt >= target)
end

local foldsWaiting -- told this fight that folding waits (once a fight)
local foldInPlace -- the next Refresh may move rows in combat (FoldsInPlace said so)

-- Folds a section ("all": the whole list). In combat with quest item buttons out: now when that
-- moves none of them, else when the fight ends (its arrow turns now; one line says so).
function tracker.Fold(key, folded)
	if inCombat and tracker.ItemsShown and tracker.ItemsShown() then
		-- (not with other changes waiting: drawing it would draw those too)
		if not pending and FoldsInPlace(key) then
			foldInPlace = true
		elseif not foldsWaiting then
			foldsWaiting = true
			ns:Print("The Quest Tracker does that when the fight ends: its quest item buttons can't move in combat.")
		end
	end
	-- (Hidden starts folded, so unfolding it is remembered as false; the others' default is open.)
	if folded then
		DB().folded[key] = true
	elseif key == "hidden" then
		DB().folded[key] = false
	else
		DB().folded[key] = nil
	end
	PlaySound(folded and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
	tracker.Refresh()
end

-- Draws the list. In combat only the words change; anything that would move a row (and a quest
-- item button) waits until the fight ends.
function tracker.Refresh()
	pending = false
	if not Enabled() then
		if frame then
			frame:Hide()
		end
		tracker.HideItems()
		return
	end
	local entries = tracker.Entries()
	local hideInCombat = inCombat and UI.CombatMode("questTrackerList") == "hide"
	if #entries == 0 or hiddenThisSession or hideInCombat then
		if frame and frame:IsShown() then
			if hideInCombat then
				frame:HideForCombat() -- (its place kept)
			else
				UI.StopFade(frame)
				frame:Hide()
			end
		end
		if not inCombat then
			tracker.HideItems()
		end
		shape = nil
		return
	end
	if not frame then
		CreateFrameOnce()
	end
	tracker.UpdateEye()
	local folded = DB().folded.all == true
	local newShape = folded and "folded" or Shape(entries)
	local inPlace = foldInPlace
	foldInPlace = nil
	if inCombat and shape and newShape ~= shape and not inPlace then
		-- Different rows: after the fight (the words of the rows that stay are updated).
		pending = true
		for index, item in ipairs(rows) do
			for _, entry in ipairs(entries) do
				if entry.kind == item.entry.kind and entry.id == item.entry.id then
					Fill(item.row, entry)
					rows[index].entry = entry
					break
				end
			end
		end
		return
	end
	frame.title:SetText(HeaderTitle())
	frame.arrow:SetRotation(folded and 0 or -math.pi / 2)
	local width = ns:GetValue("questTrackerListWidth") or 260
	if newShape == shape and not folded then
		-- The same rows: just their words.
		for index, item in ipairs(rows) do
			Fill(item.row, entries[index])
			item.entry = entries[index]
		end
	else
		-- Where everything was (as drawn now, mid-slide too): to slide into its new place.
		local before = {}
		for _, each in ipairs(placed) do
			before[each.key] = each.y or each.offset
		end
		local fromHeight = shape and frame:IsShown() and not inCombat and frame:GetHeight()
		wipe(placed)
		tracker.moreRow = nil
		pool:ReleaseAll()
		clipPool:ReleaseAll()
		wipe(rows)
		wipe(clips)
		wipe(beyond)
		-- Laid out first: the sections' sizes, and whether it scrolls, set how tall and wide
		-- the rows are (their titles' room).
		local list = folded and {} or entries
		local blocks, blockAt = Blocks(list)
		local height = 2 + Budget(blocks, list)
		frame:Layout({ width = width, folded = folded, contentHeight = height + 2, minItemsHeight = QUEST_HEIGHT * 2 })
		-- (each row's section: for its focus)
		local sectionOf, current = {}, nil
		for index, entry in ipairs(list) do
			if entry.kind == "section" then
				current = entry.id
			elseif entry.kind == "divider" then
				current = nil
			end
			sectionOf[index] = current
		end
		local placing = 0
		local function Place(entry, parent, y, clip)
			placing = placing + 1
			local row = pool:Acquire(entry.kind, CREATE[entry.kind])
			row:SetParent(parent)
			row:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -y)
			row:SetPoint("RIGHT", parent, "RIGHT", 0, 0)
			Fill(row, entry)
			local item = { row = row, entry = entry, clip = clip, offset = y, section = sectionOf[placing] }
			table.insert(rows, item)
			if not clip then
				table.insert(placed, { key = entry.kind .. ":" .. tostring(entry.id), frame = row, parent = parent,
					offset = y, item = item })
			end
			ApplyFocus(item)
		end
		local y, index = 2, 1
		while index <= #list do
			local block = blockAt[index]
			if block and block.shown < block.height then
				-- Past its size: in a clip of its own, scrolled where it was.
				local holder = clipPool:Acquire("clip", NewClip)
				local clip = holder.clip
				holder:SetPoint("TOPLEFT", frame.scroll.content, "TOPLEFT", 0, -y)
				holder:SetPoint("RIGHT", frame.scroll.content, "RIGHT", 0, 0)
				holder:SetHeight(block.shown)
				table.insert(placed, { key = "clip:" .. block.key, frame = holder, parent = frame.scroll.content, offset = y })
				clip.block = block
				clip.content:SetWidth(frame.contentWidth or width - 6)
				clip.content:SetHeight(block.height)
				clip:EnableMouseWheel(not inCombat)
				clips[block.key] = clip
				local inner = 0
				for each = block.first, block.last do
					Place(list[each], clip.content, inner, clip)
					inner = inner + HEIGHTS[list[each].kind]
				end
				clip:SetScroll(scrolled[block.key] or 0)
				CountBeyond(clip)
				y = y + block.shown
				index = block.last + 1
			else
				Place(list[index], frame.scroll.content, y)
				y = y + HEIGHTS[list[index].kind]
				index = index + 1
			end
		end
		shape = newShape
		tracker.Slide(before, fromHeight)
	end
	frame:ShowFaded()
	if not inCombat then
		tracker.PlaceItems()
	end
	ApplyAllFocus()
end

-- Laid out again (the sections, their order or what's tucked changed).
function tracker.Reshape()
	shape = nil
	tracker.Refresh()
end

-- After a change (out of combat): rows that moved slide from where they were, new ones fade in
-- where they are, and the list's height follows, over SLIDE.
-- slide: { start, fromHeight, toHeight }
function SlideStep()
	local t = math.min(1, (GetTime() - slide.start) / SLIDE)
	local eased = 1 - (1 - t) * (1 - t)
	for _, each in ipairs(placed) do
		if each.from then
			each.y = each.from + (each.offset - each.from) * eased
			each.frame:SetPoint("TOPLEFT", each.parent, "TOPLEFT", 0, -each.y)
		end
		if each.item and each.item.appear then
			each.item.appear = eased
			ApplyFocus(each.item)
		end
	end
	if slide.fromHeight then
		frame:SetHeight(slide.fromHeight + (slide.toHeight - slide.fromHeight) * eased)
	end
	if t >= 1 then
		for _, each in ipairs(placed) do
			each.from, each.y = nil, nil
			if each.item then
				each.item.appear = nil
			end
		end
		slide = nil
		ApplyAllFocus()
		tracker.PlaceItems()
	end
end

function tracker.Sliding()
	return slide ~= nil
end

function tracker.Slide(before, fromHeight)
	slide = nil
	if inCombat or not next(before) then
		return
	end
	local moving = false
	for _, each in ipairs(placed) do
		local was = before[each.key]
		if was == nil then
			if each.item then
				each.item.appear = 0
				moving = true
			end
		elseif math.abs(was - each.offset) > 0.5 then
			each.from = was
			moving = true
		end
	end
	local toHeight = frame:GetHeight()
	if fromHeight and math.abs(fromHeight - toHeight) > 0.5 then
		moving = true
	else
		fromHeight = nil
	end
	if moving then
		slide = { start = GetTime(), fromHeight = fromHeight, toHeight = toHeight }
		SlideStep()
	end
end

local queued = false
local function Soon()
	if not queued then
		queued = true
		C_Timer.After(SETTLE, function()
			queued = false
			tracker.Refresh()
		end)
	end
end
tracker.Soon = Soon

------------------------------------------------------------------------------
-- The game's tracker: hidden while this one's on (and the setting is), as Questie does it:
-- invisible at once (allowed in combat), hidden when it may be, and again if it shows itself.
------------------------------------------------------------------------------

local gameHooked = false
local gameWaiting = CreateFrame("Frame")

local function HideGame()
	return Enabled() and ns:GetOption("questTrackerHideGame")
end

function tracker.ApplyGameTracker()
	local game = _G.ObjectiveTrackerFrame
	if type(game) ~= "table" or not game.SetAlpha then
		return
	end
	local hide = HideGame()
	if hide and not gameHooked then
		gameHooked = true
		game:HookScript("OnShow", function()
			if HideGame() then
				tracker.ApplyGameTracker()
			end
		end)
	end
	if hide then
		game:SetAlpha(0)
	end
	if InCombatLockdown() and (not hide or game:IsProtected()) then
		gameWaiting:RegisterEvent("PLAYER_REGEN_ENABLED") -- the rest when the fight ends
		return
	end
	gameWaiting:UnregisterEvent("PLAYER_REGEN_ENABLED")
	if hide then
		game:Hide()
	elseif tracker.gameHidden then
		game:SetAlpha(1)
		game:Show()
	end
	tracker.gameHidden = hide
	ns:Debug("tracker", "the game's tracker %s", hide and "hidden" or "shown")
end
gameWaiting:SetScript("OnEvent", tracker.ApplyGameTracker)

------------------------------------------------------------------------------

local events = CreateFrame("Frame")
events:SetScript("OnEvent", function(_, event)
	if event == "PLAYER_REGEN_DISABLED" then
		inCombat = true
		if frame then
			frame.scroll:EnableMouseWheel(false)
		end
		for _, clip in pairs(clips) do
			clip:EnableMouseWheel(false)
		end
		-- Still allowed now: the item buttons go with a list hidden in combat.
		if UI.CombatMode("questTrackerList") == "hide" then
			tracker.HideItems()
		end
		tracker.Refresh()
		ApplyAllFocus() -- (in combat all but Now may fade)
	elseif event == "PLAYER_REGEN_ENABLED" then
		inCombat = false
		foldsWaiting = nil
		if frame then
			frame.scroll:EnableMouseWheel(true)
			frame.fadeIn = true
		end
		for _, clip in pairs(clips) do
			clip:EnableMouseWheel(true)
		end
		shape = nil -- whatever waited: drawn now
		tracker.Refresh()
		ApplyAllFocus()
	else
		Soon()
	end
end)

local EVENTS = { "QUEST_LOG_UPDATE", "QUEST_WATCH_LIST_CHANGED", "QUEST_REMOVED", "SUPER_TRACKING_CHANGED",
	"TRACKED_RECIPE_UPDATE", "BAG_UPDATE_DELAYED", "TRACKED_ACHIEVEMENT_UPDATE", "CONTENT_TRACKING_UPDATE",
	"CRITERIA_UPDATE", "ZONE_CHANGED_NEW_AREA", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "GET_ITEM_INFO_RECEIVED" }

local function Toggled(on)
	for _, event in ipairs(EVENTS) do
		if on then
			pcall(events.RegisterEvent, events, event) -- (an event this client doesn't have)
		else
			events:UnregisterEvent(event)
		end
	end
	progress.Use(module.key, on)
	tracker.ApplyGameTracker()
	shape = nil
	tracker.Refresh()
end

-- After each look at the quest log: a quest progressed but not tracked joins (setting), and
-- the list redraws.
local MAX_WATCHES = type(Constants) == "table" and type(Constants.QuestWatchConsts) == "table"
	and Constants.QuestWatchConsts.MAX_QUEST_WATCHES or 25
-- Timed quests' time left, every second (in combat too: only their text).
function tracker.TimerStep()
	for _, item in ipairs(rows) do
		local ends = item.entry.kind == "quest" and item.entry.timerEnds
		if ends then
			item.row.progress:SetText(TimeLeft(ends))
		end
	end
end

-- Rows that just progressed: gold, fading back over FLASH (in combat too: only colours).
function tracker.FlashStep()
	local now = GetTime()
	for _, item in ipairs(rows) do
		local at = item.entry.kind == "quest" and flashAt[item.entry.id]
		if at then
			local mix = math.max(0, 1 - (now - at) / FLASH)
			item.row.flash:SetAlpha(0.22 * mix)
			if flashDone[item.entry.id] then
				-- (just finished: green)
				item.row.flash:SetColorTexture(FINISHED_GREEN[1], FINISHED_GREEN[2], FINISHED_GREEN[3], 1)
				item.row.progress:SetTextColor(1 - 0.65 * mix, 1, 1 - 0.65 * mix)
			else
				item.row.flash:SetColorTexture(1, 0.82, 0, 1)
				item.row.progress:SetTextColor(1, 1 - 0.18 * mix, 1 - mix)
			end
		end
	end
	for questID, at in pairs(flashAt) do
		if now - at >= FLASH then
			flashAt[questID], flashDone[questID] = nil, nil
		end
	end
end

progress.OnLook(function(progressed)
	if not Enabled() then
		return
	end
	for _, questID in ipairs(progressed or {}) do
		flashAt[questID] = GetTime()
		flashDone[questID] = IsFinished(questID) or nil
	end
	if ns:GetOption("questTrackerAutoTrack") then
		local watched = {}
		for _, questID in ipairs(progress.Watched()) do
			watched[questID] = true
		end
		for _, questID in ipairs(progressed or {}) do
			if not watched[questID] and C_QuestLog.GetNumQuestWatches() < MAX_WATCHES then
				C_QuestLog.AddQuestWatch(questID)
				ns:Debug("tracker", "tracked %s", Title(questID))
			end
		end
	end
	Soon()
end)

-- Key Bindings > NraKit: Show Everything on or off.
_G["BINDING_NAME_NRAKIT_QUEST_TRACKER_SHOW_ALL"] = "Quest Tracker: show everything (or back to your focus)"
function NraKit_QuestTrackerShowAll()
	if Enabled() then
		tracker.ShowAll()
	end
end

local HELP = {
	summary = "Quest Tracker: NraKit's own quest tracker",
	usage = {
		"/nra tracker show - bring it back (after Shift-clicking its header to hide it)",
	},
}

local function OnCommand(rest)
	if (rest or ""):lower():match("^show") then
		hiddenThisSession = false
		DB().folded.all = nil
		tracker.Refresh()
	else
		ns:Print(HELP.usage[1])
	end
end

-- Show distances was a checkbox (now: which quests), and Objectives' default is now Now and This
-- Zone (it came before it existed).
function module:Migrate(db)
	-- Quest Tracker Order (it sorted the game's tracker) is gone: its settings too.
	for _, key in ipairs({ "questTrackerOrder", "questOrderLatestFirst", "questOrderRecentMinutes", "questOrderFinished",
		"questOrderByDistance", "questOrderAutoTrack", "questOrderDoneFirst" }) do
		db[key] = nil
	end
	-- Section sizes were kept with the tracker's data, then were choices ("all", "8", "fill");
	-- now rows on a slider, and which one fills the rest apart.
	local sizes, any = {}, false
	local data = db.questTrackerData
	for key, limit in pairs(data and data.limits or {}) do
		sizes[key], any = tostring(limit), true
	end
	if data then
		data.limits = nil
	end
	for _, key in ipairs(SECTION_ORDER) do
		local value = db[SIZE_KEYS[key]]
		if type(value) == "string" then
			sizes[key], any = value, true
		end
	end
	if any then
		for _, key in ipairs(SECTION_ORDER) do
			local size = sizes[key]
			if size == "fill" then
				db.questTrackerFill = key
				db[SIZE_KEYS[key]] = nil
			elseif size then
				db[SIZE_KEYS[key]] = size == "all" and ALL_ROWS or tonumber(size)
			end
		end
		-- (Quests filled unless set to something else)
		if db.questTrackerFill == nil and sizes.quests and sizes.quests ~= "fill" then
			db.questTrackerFill = "none"
		end
	end
	-- Finished quests: "here" (on top where you hand them in) is now By Zone; "none" Where They Are.
	if db.questTrackerFinished == "here" then
		db.questTrackerFinished = "zone"
	elseif db.questTrackerFinished == "none" then
		db.questTrackerFinished = "where"
	end
	if db.questTrackerDistance ~= nil and db.questTrackerDistances == nil then
		db.questTrackerDistances = db.questTrackerDistance and "zone" or "off"
	end
	db.questTrackerDistance = nil
	if not db.questTrackerObjectivesZone then
		if db.questTrackerObjectives == "now" then
			db.questTrackerObjectives = "zone"
		end
		db.questTrackerObjectivesZone = true
	end
end

function module:OnInitialize()
	ns:RegisterSlashCommand("tracker", OnCommand, HELP)
	inCombat = InCombatLockdown()
	Toggled(Enabled())
end

function module:OnEnabledChanged(on)
	Toggled(on)
end

function module:OnOptionChanged(key, value)
	if type(key) == "string" and (key:find("^questTrackerSize") or key == "questTrackerFill") then
		wipe(scrolled)
	end
	tracker.ApplyGameTracker()
	shape = nil
	tracker.Refresh()
end

-- Sections: their order (a list to drag, QuestTrackerSectionOrder.lua), which fills the rest,
-- then each one's size and focus.
table.insert(module.options, {
	key = "questTrackerSectionOrderControl",
	type = "custom",
	header = "Sections",
	height = 8 * 22 + 30,
	Create = function(parent)
		return tracker.CreateOrderControl(parent)
	end,
})
local fillChoices = { { "none", "None" } }
for _, key in ipairs(SECTION_ORDER) do
	table.insert(fillChoices, { key, SECTION_LABELS[key] })
end
table.insert(module.options, {
	key = "questTrackerFill",
	type = "choice",
	name = "Fills the rest",
	description = "The section that takes the room the others leave (scrolling on its own past that). Its own size doesn't apply.",
	default = "quests",
	choices = fillChoices,
})
for _, key in ipairs(SECTION_ORDER) do
	table.insert(module.options, {
		key = SIZE_KEYS[key],
		type = "number",
		name = SECTION_LABELS[key],
		description = "How many rows it shows; past that it scrolls on its own. All at the end. Also on the menu of its title (right-click).",
		default = SIZE_DEFAULTS[key] or ALL_ROWS,
		min = 1, max = ALL_ROWS, step = 1,
		format = function(value)
			if (ns:GetValue("questTrackerFill") or "quests") == key then
				return "Fills the rest"
			end
			return value >= ALL_ROWS and "All" or ("%d rows"):format(value)
		end,
		-- (greyed out while it's the one filling the rest)
		disabledWhen = function()
			return (ns:GetValue("questTrackerFill") or "quests") == key
		end,
		watches = "questTrackerFill",
	})
	table.insert(module.options, {
		key = FADE_KEYS[key],
		name = ("%s out of focus"):format(SECTION_LABELS[key]),
		description = "Tucked away or faded (Out of focus, below) until you point at the list: less to look at, still there. Also on the menu of its title (right-click), and as Focus presets on the cog.",
		default = FOCUS_PRESETS[2][2][key] == true, -- (Now and This Zone)
	})
end
table.insert(module.options, {
	key = "questTrackerFocusMode",
	type = "choice",
	name = "Out of focus",
	description = "Tuck Away: out of the list (a line says what's there); point at the header a moment to bring them back, sliding in. Fade in Place: faded where they are, back while the mouse is over the list.",
	default = "tuck",
	choices = { { "tuck", "Tuck Away" }, { "fade", "Fade in Place" } },
})
table.insert(module.options, {
	key = "questTrackerFadedAlpha",
	disabledWhen = function()
		return (ns:GetValue("questTrackerFocusMode") or "tuck") ~= "fade"
	end,
	watches = "questTrackerFocusMode",
	type = "number",
	name = "Faded to",
	description = "With Fade in Place: how faded they are (their titles a little less; 0%: invisible, still in place).",
	default = 0.3, min = 0, max = 0.8, step = 0.05,
	format = function(value)
		return ("%d%%"):format(math.floor(value * 100 + 0.5))
	end,
})
table.insert(module.options, {
	key = "questTrackerCombatFocus",
	name = "In combat: fade all but Now",
	description = "While you fight, every section but Now fades too (the mouse over the list still brings them back).",
	default = false,
})

-- The list on screen: the same options as every list (ListFrame.lua), with its width.
for _, option in ipairs(ns.ListOptions("questTrackerList", {
	noun = "tracker",
	header = "On Screen",
	sections = true,
	defaults = { BackgroundSplit = true, HeaderBackground = 0.9, ItemsBackground = 0, HoverBackground = 0.6, Height = 420,
		AutoHeight = true },
	after = {
		{
			key = "questTrackerListWidth",
			type = "number",
			name = "Width",
			description = "How wide the tracker is (longer lines are cut short; point at a quest to read it all).",
			default = 280, min = 180, max = 480, step = 10,
		},
	},
})) do
	table.insert(module.options, option)
end

ns:RegisterModule(module)

