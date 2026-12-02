local _, ns = ...

-- Quest Tracker Order: the default quest tracker in a useful order, in four tiers:
--   1. Doing now: quests you accepted or made progress on recently (looted, killed, used; the
--      setting's minutes, or only the latest), latest first.
--   2. Hand in here: finished quests whose turn-in is in the zone you're in, nearest first.
--   3. The rest you're working on, as they were (or by distance, when entering a zone).
--   4. Finished elsewhere, at the bottom: still tracked (a reminder to go there), out of the
--      way until you get there and they come up to tier 2.
-- How finished quests go is a setting: that (the default), always at the top, or left where
-- they are. Optionally a quest you progress gets tracked.
--
-- The tracker shows the quest watch list in its order, and nothing else decides it. That list
-- lives in the game: C_QuestLog.AddQuestWatch puts a quest at the top, RemoveQuestWatch takes
-- it out. So any order is made by re-adding quests from the last that has to move up to the
-- first (found in game with a dev tool). Only the game's watch functions are called: the
-- tracker's frames are never touched (no taint, works in combat, and with Questie).
-- Blizzard's own proximity sort (C_QuestLog.SortQuestWatches) does nothing on Forever.
--
-- Progress is a quest's objectives going up, or the quest becoming complete ("talk to",
-- "explore": nothing counts up): a snapshot is compared on QUEST_LOG_UPDATE (QUEST_WATCH_UPDATE
-- comes first, but not for every kind of objective). The order is looked at again on every
-- quest log update (moving nothing when it's right), after entering a zone, logging in,
-- turning it on and changing its settings.
--
-- On Forever a finished quest's map (GetQuestUiMapID) is its turn-in's (Quests to Turn In uses
-- this too), and its distance is to the turn-in.

local module = {
	key = "questTrackerOrder",
	section = "Quests",
	name = "Quest Tracker Order",
	description = "The game's quest tracker in a useful order: what you're doing now on top, then what you can hand in where you are, then the rest. Finished quests for other zones wait at the bottom. Optionally sorted by distance when you enter a zone. Steps aside while NraKit's own Quest Tracker is on (it sorts itself).",
	default = false,
	options = {
		{
			key = "questOrderLatestFirst",
			disabledBy = "questTracker",
			name = "Quests you accept or progress go to the top",
			description = "Accept a quest, or loot an item, kill a mob or use an item for one (or finish it), and it's first in the tracker, above everything else.",
			default = true,
		},
		{
			key = "questOrderRecentMinutes",
			disabledBy = "questTracker",
			parent = "questOrderLatestFirst",
			type = "number",
			name = "Stay on top for",
			description = "How long a quest you accepted or progressed stays in the top group; after that it takes its place among the others. Only the latest: just the last one.",
			default = 10, min = 0, max = 30, step = 1,
			format = function(value)
				return value == 0 and "Only the latest" or ("%d min"):format(value)
			end,
		},
		{
			key = "questOrderFinished",
			disabledBy = "questTracker",
			type = "choice",
			name = "Finished quests",
			description = "Where quests ready to hand in go. Where you hand them in: on top in their turn-in zone, at the bottom everywhere else (still tracked).",
			default = "here",
			choices = { { "here", "On Top Where You Hand Them In" }, { "always", "Always on Top" }, { "none", "Where They Are" } },
		},
		{
			key = "questOrderByDistance",
			disabledBy = "questTracker",
			name = "Sort by distance when entering a zone",
			description = "Nearest first (the game's own sort does nothing on Forever). Quests with no known place go last.",
			default = false,
		},
		{
			key = "questOrderAutoTrack",
			disabledBy = "questTracker",
			name = "Track a quest when you progress it",
			description = "A quest you aren't tracking is added to the tracker when you make progress on it.",
			default = false,
		},
	},
}

local order = {}
ns.questTrackerOrder = order

ns:RegisterDebug("questorder", "Quest Tracker Order: progress seen and quests moved in the tracker")

local SETTLE = 0.3 -- a burst of quest log updates (a kill that counts twice) is one move
local ZONE_DELAY = 1 -- after entering a zone (the map and distances are known by then)
local MAX_WATCHES = type(Constants) == "table" and type(Constants.QuestWatchConsts) == "table"
	and Constants.QuestWatchConsts.MAX_QUEST_WATCHES or 25

local recent = {} -- [questID] = GetTime() of its last progress

-- Kept over a reload or logout, per character: as real time (the game's clock, GetTime, starts
-- again with the client). NraKitDB.questOrderRecent[character][questID] = time().
local KEEP_SAVED = 24 * 60 * 60

local function Saved()
	NraKitDB.questOrderRecent = NraKitDB.questOrderRecent or {}
	local name = ns:PlayerName()
	NraKitDB.questOrderRecent[name] = NraKitDB.questOrderRecent[name] or {}
	return NraKitDB.questOrderRecent[name]
end

-- A quest you're doing now (accepted, progressed, fought for): its time, kept.
local function Mark(questID, at)
	at = at or GetTime()
	recent[questID] = at
	Saved()[questID] = math.floor(time() - (GetTime() - at) + 0.5)
end

local function Forget(questID)
	recent[questID] = nil
	Saved()[questID] = nil
end

-- What was kept, back into the game's clock (once, when following starts).
local function LoadSaved()
	local saved, now = Saved(), time()
	for questID, at in pairs(saved) do
		if now - at > KEEP_SAVED then
			saved[questID] = nil
		else
			recent[questID] = math.max(recent[questID] or -math.huge, GetTime() - (now - at))
		end
	end
end

local function Enabled()
	return ns:IsModuleEnabled(module.key)
end

-- Sorting the game's tracker: on, and NraKit's own Quest Tracker (which replaces it) off.
local function Active()
	return Enabled() and not ns:IsModuleEnabled("questTracker")
end
order.Active = Active

local function Title(questID)
	return C_QuestLog.GetTitleForQuestID and C_QuestLog.GetTitleForQuestID(questID) or tostring(questID)
end

-- The watched quests, top to bottom.
function order.Watched()
	local list = {}
	for index = 1, C_QuestLog.GetNumQuestWatches() or 0 do
		local questID = C_QuestLog.GetQuestIDForQuestWatchIndex(index)
		if questID then
			table.insert(list, questID)
		end
	end
	return list
end

local function IsWatched(questID)
	for _, each in ipairs(order.Watched()) do
		if each == questID then
			return true
		end
	end
	return false
end

local function IsFinished(questID)
	return C_QuestLog.IsComplete and C_QuestLog.IsComplete(questID) == true
end

local function Distance(questID)
	local distance = C_QuestLog.GetDistanceSqToQuest and C_QuestLog.GetDistanceSqToQuest(questID)
	return type(distance) == "number" and distance or math.huge
end

-- The zone a map is in (a city, a cave or a dungeon level: the zone around it).
local function ZoneOf(mapID)
	local zoneType = Enum.UIMapType and Enum.UIMapType.Zone or 3
	local info = mapID and C_Map.GetMapInfo(mapID)
	local guard = 0
	while info and info.mapType and info.mapType > zoneType and info.parentMapID and guard < 10 do
		info = C_Map.GetMapInfo(info.parentMapID)
		guard = guard + 1
	end
	return info and info.mapID or mapID
end

order.ZoneOf = ZoneOf

-- A finished quest you hand in in the zone you're in.
-- A quest's map (a finished one's: where it's handed in), or nil. A global on Forever: there's
-- no C_QuestLog.GetQuestUiMapID.
function order.QuestMap(questID)
	local map = GetQuestUiMapID and GetQuestUiMapID(questID)
	return type(map) == "number" and map ~= 0 and map or nil
end
function order.HandInHere(questID)
	local here = ZoneOf(C_Map.GetBestMapForUnit("player"))
	local map = order.QuestMap(questID)
	local turnIn = map and ZoneOf(map)
	return here ~= nil and turnIn ~= nil and here == turnIn
end

------------------------------------------------------------------------------
-- Ordering: the tiers, and making the watch list that order with as few moves as possible.
------------------------------------------------------------------------------

-- Re-adding puts a quest at the top, so the first k quests of `desired` are re-added, the
-- k-th first, for the smallest k that leaves the rest already in order.
function order.Apply(desired)
	local current = order.Watched()
	local count = #desired
	for k = 0, count do
		local moving = {}
		for index = 1, k do
			moving[desired[index]] = true
		end
		local rest, same = {}, true
		for _, questID in ipairs(current) do
			if not moving[questID] then
				table.insert(rest, questID)
			end
		end
		for index = 1, #rest do
			if rest[index] ~= desired[k + index] then
				same = false
				break
			end
		end
		if same and #rest == count - k then
			for index = k, 1, -1 do
				C_QuestLog.RemoveQuestWatch(desired[index])
				C_QuestLog.AddQuestWatch(desired[index])
			end
			if k > 0 then
				ns:Debug("questorder", "moved %d: %s first", k, Title(desired[1]))
			end
			return k
		end
	end
	return 0
end

-- The quests in the top group: accepted or progressed within `minutes` (0: only the latest),
-- latest first.
local function DoingNow(minutes)
	local list = {}
	for questID, at in pairs(recent) do
		if minutes == 0 or GetTime() - at <= minutes * 60 then
			table.insert(list, questID)
		end
	end
	table.sort(list, function(a, b)
		return recent[a] > recent[b]
	end)
	if minutes == 0 then
		list = { list[1] }
	end
	return list
end

-- `quests` in the tiers above: doing, here, rest, elsewhere (lists), with opts = { latestFirst,
-- minutes, finished ("here", "always", "none"), byDistance }. Also NraKit's own Quest Tracker's.
function order.Tiers(quests, opts)
	local list, position, distance = {}, {}, {}
	for index, questID in ipairs(quests) do
		list[index] = questID
		position[questID] = index
		distance[questID] = Distance(questID)
	end
	local function ByDistance(a, b)
		if distance[a] ~= distance[b] then
			return distance[a] < distance[b]
		end
		return position[a] < position[b]
	end
	if opts.byDistance then
		table.sort(list, ByDistance)
	end
	local finished = opts.finished or "here"
	local doing, here, rest, elsewhere, placed = {}, {}, {}, {}, {}
	if opts.latestFirst ~= false then
		for _, questID in ipairs(DoingNow(opts.minutes or 10)) do
			if position[questID] then
				table.insert(doing, questID)
				placed[questID] = true
			end
		end
	end
	for _, questID in ipairs(list) do
		if not placed[questID] then
			if finished ~= "none" and IsFinished(questID) then
				if finished == "always" or order.HandInHere(questID) then
					table.insert(here, questID)
				else
					table.insert(elsewhere, questID)
				end
			else
				table.insert(rest, questID)
			end
		end
	end
	table.sort(here, ByDistance) -- the nearest turn-in first
	return doing, here, rest, elsewhere
end

-- The order the tracker should have (the tiers above); by distance within the rest if asked.
function order.Desired(byDistance)
	local doing, here, rest, elsewhere = order.Tiers(order.Watched(), {
		latestFirst = ns:GetValue("questOrderLatestFirst") ~= false,
		minutes = ns:GetValue("questOrderRecentMinutes") or 10,
		finished = ns:GetValue("questOrderFinished") or "here",
		byDistance = byDistance,
	})
	local desired = doing
	for _, tier in ipairs({ here, rest, elsewhere }) do
		for _, questID in ipairs(tier) do
			table.insert(desired, questID)
		end
	end
	return desired
end

function order.SortByDistance()
	return order.Apply(order.Desired(true))
end

------------------------------------------------------------------------------
-- Progress: each quest's objectives, compared with how they were.
------------------------------------------------------------------------------

local snapshot = {} -- [questID] = { objectives = { { fulfilled, finished }, ... }, done }

local function Objectives(questID)
	local list = {}
	for index, objective in ipairs(C_QuestLog.GetQuestObjectives(questID) or {}) do
		list[index] = { tonumber(objective.numFulfilled) or 0, objective.finished == true }
	end
	return list
end

-- Quests in the log (not headers).
local function LogQuests()
	local list = {}
	for index = 1, C_QuestLog.GetNumQuestLogEntries() or 0 do
		local info = C_QuestLog.GetInfo(index)
		if info and not info.isHeader and info.questID and info.questID > 0 then
			table.insert(list, info.questID)
		end
	end
	return list
end

-- The quests in your log, in its order (not hidden ones, bonus objectives or world quests).
function order.LogQuests()
	local list = {}
	for index = 1, C_QuestLog.GetNumQuestLogEntries() or 0 do
		local info = C_QuestLog.GetInfo(index)
		if info and not info.isHeader and not info.isHidden and not info.isTask and info.questID and info.questID > 0 then
			table.insert(list, info.questID)
		end
	end
	return list
end

-- Whether `objectives` went up from `before` (the same objectives: not ones only now loaded).
local function WentUp(before, objectives)
	if #before ~= #objectives then
		return false
	end
	for index, objective in ipairs(objectives) do
		if objective[1] > before[index][1] or (objective[2] and not before[index][2]) then
			return true
		end
	end
	return false
end

-- The quests that made progress since the last look, in log order: an objective went up, or
-- the quest became complete. A quest seen for the first time (just accepted) is the baseline.
-- Quests no longer in the log (handed in, abandoned) are forgotten.
function order.Progressed()
	local progressed, now = {}, {}
	for _, questID in ipairs(LogQuests()) do
		local current = { objectives = Objectives(questID), done = IsFinished(questID) }
		local before = snapshot[questID]
		if before and (WentUp(before.objectives, current.objectives) or (current.done and not before.done)) then
			table.insert(progressed, questID)
		end
		now[questID] = current
	end
	snapshot = now
	for questID in pairs(recent) do
		if not now[questID] then
			Forget(questID)
		end
	end
	return progressed
end

function order.ResetSnapshot()
	snapshot = {}
	order.Progressed()
end

local pendingAt -- when a look was queued (one at a time; a lost one stops blocking after a while)
local sortByDistance = false -- at the next look (entered a zone, logged in, setting turned on)

-- Who wants progress followed: this feature, and NraKit's own Quest Tracker (order.Use).
local users = {}
local listeners = {} -- called after each look (NraKit's Quest Tracker redraws)

local function Check()
	pendingAt = nil
	if not next(users) or (C_QuestLog.GetNumQuestWatches() or 0) == 0 then
		return
	end
	local progressed = order.Progressed()
	-- What you're doing now, for both trackers.
	for _, questID in ipairs(progressed) do
		ns:Debug("questorder", "progress: %s", Title(questID))
		Mark(questID)
	end
	for _, listener in ipairs(listeners) do
		listener(progressed)
	end
	if not Active() then
		return -- followed for the Quest Tracker only: the game's tracker is left alone
	end
	for _, questID in ipairs(progressed) do
		if not IsWatched(questID) and ns:GetOption("questOrderAutoTrack") then
			if C_QuestLog.GetNumQuestWatches() < MAX_WATCHES then
				C_QuestLog.AddQuestWatch(questID)
				ns:Debug("questorder", "tracked %s", Title(questID))
			else
				ns:Debug("questorder", "can't track %s: %d quests tracked already", Title(questID), MAX_WATCHES)
			end
		end
	end
	local byDistance = sortByDistance and ns:GetOption("questOrderByDistance")
	sortByDistance = false
	order.Apply(order.Desired(byDistance))
end
order.Check = Check

local function Soon(delay)
	if not pendingAt or GetTime() - pendingAt > 2 then
		pendingAt = GetTime()
		C_Timer.After(delay or SETTLE, Check)
	end
end

------------------------------------------------------------------------------
-- Fighting a quest's mob is working on that quest, even when its item doesn't drop: the quest
-- goes under Now when you're in combat with it as your target, and again when you (or your
-- group) kill it. Which quests a mob is for: its tooltip's quest titles (they carry the quest's
-- id; Questie's mob data when they're missing). Mobs are noted when you target them, point at
-- them or see their nameplate (a dead mob can't be asked), by GUID; secret GUIDs are skipped.
------------------------------------------------------------------------------

local MOBS_KEPT = 200
local mobs, mobOrder = {}, {} -- [guid] = { questIDs }, oldest first

local function IsSecret(value)
	return issecretvalue ~= nil and issecretvalue(value)
end

-- The quests a unit is for, from its tooltip (or Questie); nil: none, or can't tell.
local function QuestsOfUnit(unit)
	if not UnitExists(unit) or not UnitCanAttack("player", unit) or UnitIsPlayer(unit) then
		return nil
	end
	local guid = UnitGUID(unit)
	if not guid or IsSecret(guid) then
		return nil
	end
	local quests = {}
	local questTitle = type(Enum.TooltipDataLineType) == "table" and Enum.TooltipDataLineType.QuestTitle or 17
	local data = type(C_TooltipInfo) == "table" and C_TooltipInfo.GetUnit and C_TooltipInfo.GetUnit(unit)
	for _, line in ipairs(data and data.lines or {}) do
		if line.type == questTitle and type(line.id) == "number" and not IsSecret(line.id) then
			table.insert(quests, line.id)
		end
	end
	if #quests == 0 and type(QuestieLoader) == "table" and QuestieLoader.ImportModule then
		local npcID = select(6, strsplit("-", guid))
		local ok, tooltips = pcall(QuestieLoader.ImportModule, QuestieLoader, "QuestieTooltips")
		local entries = ok and type(tooltips) == "table" and type(tooltips.lookupByKey) == "table"
			and tooltips.lookupByKey["m_" .. tostring(npcID)]
		for _, entry in pairs(type(entries) == "table" and entries or {}) do
			if type(entry) == "table" and type(entry.questId) == "number" then
				table.insert(quests, entry.questId)
			end
		end
	end
	return guid, quests
end

local function NoteMob(unit)
	local guid, quests = QuestsOfUnit(unit)
	if not guid or #quests == 0 then
		return guid
	end
	if not mobs[guid] then
		table.insert(mobOrder, guid)
		if #mobOrder > MOBS_KEPT then
			mobs[table.remove(mobOrder, 1)] = nil
		end
	end
	mobs[guid] = quests
	return guid
end
order.NoteMob = NoteMob

-- The mob's quests (not finished ones) go under Now.
local function Fought(guid, why)
	local marked = false
	for _, questID in ipairs(guid and mobs[guid] or {}) do
		if C_QuestLog.GetLogIndexForQuestID(questID) and not IsFinished(questID) then
			Mark(questID)
			marked = true
			ns:Debug("questorder", "%s a mob for %s", why, Title(questID))
		end
	end
	if marked then
		Soon()
	end
end

local inCombat = false

local events = CreateFrame("Frame")
events:SetScript("OnEvent", function(_, event, questID, victim)
	if event == "PLAYER_TARGET_CHANGED" then
		local guid = NoteMob("target")
		if inCombat then
			Fought(guid, "fighting")
		end
		return
	elseif event == "UPDATE_MOUSEOVER_UNIT" then
		NoteMob("mouseover")
		return
	elseif event == "NAME_PLATE_UNIT_ADDED" then
		NoteMob(questID) -- (the nameplate's unit)
		return
	elseif event == "PLAYER_REGEN_DISABLED" then
		inCombat = true
		Fought(NoteMob("target"), "fighting")
		return
	elseif event == "PLAYER_REGEN_ENABLED" then
		inCombat = false
		return
	elseif event == "PARTY_KILL" then
		-- You or your group killed it (the attacker, questID here, is one of you).
		if victim and not IsSecret(victim) then
			Fought(victim, "killed")
		end
		return
	end
	if event == "QUEST_ACCEPTED" then
		-- Just accepted: what you're about to do (if it's tracked, at the next look).
		if questID then
			Mark(questID)
			ns:Debug("questorder", "accepted: %s", Title(questID))
		end
		Soon()
		return
	end
	if event == "ZONE_CHANGED_NEW_AREA" then
		-- Another zone: its hand-ins come up, the last zone's go down (and by distance, if on).
		sortByDistance = true
		pendingAt = nil
		Soon(ZONE_DELAY)
		return
	end
	Soon()
end)

-- Follows progress for `who` (this feature, or NraKit's Quest Tracker), or stops.
function order.Use(who, on)
	local before = next(users) ~= nil
	users[who] = on or nil
	local now = next(users) ~= nil
	for _, event in ipairs({ "QUEST_LOG_UPDATE", "QUEST_WATCH_UPDATE", "QUEST_ACCEPTED", "ZONE_CHANGED_NEW_AREA",
		"PLAYER_TARGET_CHANGED", "UPDATE_MOUSEOVER_UNIT", "NAME_PLATE_UNIT_ADDED", "PLAYER_REGEN_DISABLED",
		"PLAYER_REGEN_ENABLED", "PARTY_KILL" }) do
		if now then
			events:RegisterEvent(event)
		else
			events:UnregisterEvent(event)
		end
	end
	if now and not before then
		LoadSaved()
		order.ResetSnapshot()
	end
	if on then
		-- The quest log may not be there yet after logging in: at its first update, then.
		sortByDistance = true
		Soon()
	end
end

-- Calls `listener(progressed)` after each look at the quest log.
function order.OnLook(listener)
	table.insert(listeners, listener)
end

local function Toggled(on)
	order.Use(module.key, on)
end

------------------------------------------------------------------------------

local HELP = {
	summary = "Quest Tracker Order: sort the quest tracker",
	usage = {
		"/nra questorder sort - sort the tracker by distance now (your top group and hand-ins stay first)",
	},
}

local function OnCommand(rest)
	if not Enabled() then
		ns:Print("Quest Tracker Order is off (/nra to turn it on).")
		return
	end
	if not Active() then
		ns:Print("Quest Tracker Order steps aside while NraKit's Quest Tracker is on (it sorts itself).")
		return
	end
	if (rest or ""):lower():match("^sort") then
		local moved = order.SortByDistance()
		ns:Print(moved > 0 and "quest tracker sorted by distance." or "the quest tracker is already in order.")
	else
		ns:Print(HELP.usage[1])
	end
end

ns:AddOptionsButton(module.key, "Sort by Distance Now", "Nearest quest first in the tracker (your top group and hand-ins stay first).", function()
	if Active() then
		order.SortByDistance()
	end
end, true)

-- "Finished quests stay at the top" was a checkbox: now one of three.
function module:Migrate(db)
	if db.questOrderDoneFirst ~= nil and db.questOrderFinished == nil then
		db.questOrderFinished = db.questOrderDoneFirst and "here" or "none"
	end
	db.questOrderDoneFirst = nil
end

-- On but stepping aside: said on its card in the NraKit window.
function module:InactiveReason()
	if ns:IsModuleEnabled("questTracker") then
		return "|cffffd100Not in use while NraKit's Quest Tracker is on.|r It replaces the game's tracker and sorts itself. Turn the Quest Tracker off to use this again."
	end
end
module.inactiveButton = { label = "Quest Tracker Settings", onClick = function()
	ns:OpenSettings("Quest Tracker", "questTracker")
end }

-- NraKit's Quest Tracker turned off: the game's tracker in order again (it sorted only itself).
table.insert(ns.moduleToggledCallbacks, function(key, on)
	if key == "questTracker" and not on and Enabled() then
		sortByDistance = true
		pendingAt = nil
		Soon()
	end
end)

function module:OnInitialize()
	ns:RegisterSlashCommand("questorder", OnCommand, HELP)
	Toggled(Enabled())
end

function module:OnEnabledChanged(on)
	Toggled(on)
end

-- A setting changed: the tracker in that order now (by distance, when that's turned on).
function module:OnOptionChanged(key)
	if Active() then
		sortByDistance = key == "questOrderByDistance"
		pendingAt = nil
		Soon()
	end
end

ns:RegisterModule(module)
