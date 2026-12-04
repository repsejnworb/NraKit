local _, ns = ...

-- Quest progress, for the Quest Tracker (QuestTracker.lua): which quests you're doing now, and
-- the tiers its quests come in (progress.Tiers: now, finished here, the rest, finished elsewhere).
--
-- Progress is a quest's objectives going up, or the quest becoming complete ("talk to",
-- "explore": nothing counts up): a snapshot is compared on QUEST_LOG_UPDATE (QUEST_WATCH_UPDATE
-- comes first, but not for every kind of objective). Accepting a quest, and fighting or killing
-- its mob (below), count too. What you're doing now is kept over a reload.
--
-- On Forever a finished quest's map (GetQuestUiMapID) is its turn-in's (Quests to Turn In uses
-- this too), and its distance is to the turn-in.

local progress = {}
ns.questProgress = progress

ns:RegisterDebug("questprogress", "Quest progress: the quests you're doing now (Quest Tracker's Now)")

local SETTLE = 0.3 -- a burst of quest log updates (a kill that counts twice) is one look
local ZONE_DELAY = 1 -- after entering a zone (the map and distances are known by then)

local recent = {} -- [questID] = GetTime() of its last progress
local joined = {} -- [questID] = GetTime() it took its place in Now (latest on top)
local window = 10 * 60 -- how long a quest stays in Now after its last progress (progress.Tiers)
local keep = 2 * 60 -- progress again within this: it keeps its place (progress.Tiers)

-- Kept over a reload or logout, per character: as real time (the game's clock, GetTime, starts
-- again with the client). NraKitDB.questOrderRecent[character][questID] = time() of its last
-- progress, NraKitDB.questOrderJoined[character][questID] = time() it joined Now.
local KEEP_SAVED = 24 * 60 * 60

local function Saved(key)
	key = key or "questOrderRecent"
	NraKitDB[key] = NraKitDB[key] or {}
	local name = ns:PlayerName()
	NraKitDB[key][name] = NraKitDB[key][name] or {}
	return NraKitDB[key][name]
end

local function RealTime(at)
	return math.floor(time() - (GetTime() - at) + 0.5)
end

-- A quest you're doing now (accepted, progressed, fought for): its time, kept. It goes on top of
-- Now unless it progressed within `keep` (busy: it keeps its place, so two quests done together
-- don't swap at every kill).
local function Mark(questID, at)
	at = at or GetTime()
	local since = recent[questID] and at - recent[questID]
	if not since or not joined[questID] or since > keep or since > window then
		joined[questID] = at
		Saved("questOrderJoined")[questID] = RealTime(at)
	end
	recent[questID] = at
	Saved()[questID] = RealTime(at)
end

local function Forget(questID)
	recent[questID], joined[questID] = nil, nil
	Saved()[questID] = nil
	Saved("questOrderJoined")[questID] = nil
end

-- What was kept, back into the game's clock (once, when following starts). Kept from before
-- there was a joining time: joined at its last progress.
local function LoadSaved()
	local saved, savedJoined, now = Saved(), Saved("questOrderJoined"), time()
	for questID, at in pairs(saved) do
		if now - at > KEEP_SAVED then
			saved[questID], savedJoined[questID] = nil, nil
		else
			recent[questID] = math.max(recent[questID] or -math.huge, GetTime() - (now - at))
			joined[questID] = joined[questID] or GetTime() - (now - (savedJoined[questID] or at))
		end
	end
	for questID in pairs(savedJoined) do
		if not saved[questID] then
			savedJoined[questID] = nil
		end
	end
end

-- Quests you added to Now yourself (the tracker's "Add to Now"): on top of it, in the order you
-- added them, until you take them out or they leave your log (handed in, abandoned). Per
-- character: NraKitDB.questNowPinned[character] = { questID, ... }.
local function Pins()
	return Saved("questNowPinned")
end

function progress.IsPinned(questID)
	for _, pinned in ipairs(Pins()) do
		if pinned == questID then
			return true
		end
	end
	return false
end

function progress.Pin(questID)
	if not progress.IsPinned(questID) then
		table.insert(Pins(), questID)
	end
end

-- Out of Now: unpinned, and its progress forgotten (back when it progresses again).
function progress.RemoveFromNow(questID)
	local pins = Pins()
	for index = #pins, 1, -1 do
		if pins[index] == questID then
			table.remove(pins, index)
		end
	end
	Forget(questID)
end

local function Title(questID)
	return C_QuestLog.GetTitleForQuestID and C_QuestLog.GetTitleForQuestID(questID) or tostring(questID)
end

-- The watched quests, top to bottom.
function progress.Watched()
	local list = {}
	for index = 1, C_QuestLog.GetNumQuestWatches() or 0 do
		local questID = C_QuestLog.GetQuestIDForQuestWatchIndex(index)
		if questID then
			table.insert(list, questID)
		end
	end
	return list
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

progress.ZoneOf = ZoneOf

-- A quest's map (a finished one's: where it's handed in), or nil. A global on Forever: there's
-- no C_QuestLog.GetQuestUiMapID.
function progress.QuestMap(questID)
	local map = GetQuestUiMapID and GetQuestUiMapID(questID)
	return type(map) == "number" and map ~= 0 and map or nil
end
-- A finished quest you hand in in the zone you're in.
function progress.HandInHere(questID)
	local here = ZoneOf(C_Map.GetBestMapForUnit("player"))
	local map = progress.QuestMap(questID)
	local turnIn = map and ZoneOf(map)
	return here ~= nil and turnIn ~= nil and here == turnIn
end


------------------------------------------------------------------------------
-- The tiers
------------------------------------------------------------------------------

-- The quests in the top group: accepted or progressed within `minutes` (0: only the latest), by
-- the place each took (Mark).
local function DoingNow(minutes)
	local list = {}
	for questID, at in pairs(recent) do
		if minutes == 0 or GetTime() - at <= minutes * 60 then
			table.insert(list, questID)
		end
	end
	local by = minutes == 0 and recent or joined
	table.sort(list, function(a, b)
		local atA, atB = by[a] or recent[a], by[b] or recent[b]
		if atA ~= atB then
			return atA > atB
		end
		return a < b
	end)
	if minutes == 0 then
		list = { list[1] }
	end
	return list
end

-- `quests` in tiers: doing (now), here (finished, handed in here, nearest first), rest,
-- elsewhere (finished, handed in elsewhere), with opts = { minutes, keep (seconds: Mark), finished
-- ("here", "always": all finished ones in here, "none": left in the rest), now (a list: Now
-- as it was, kept while the mouse is over the tracker), hold (a list of { questID, why }: in Now
-- while that holds, after the ones you added: your waypoint, a timed quest) }. Fifth:
-- { [questID] = why } for the held ones in Now only for that.
function progress.Tiers(quests, opts)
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
	local finished = opts.finished or "here"
	local doing, here, rest, elsewhere, placed = {}, {}, {}, {}, {}
	if opts.minutes and opts.minutes > 0 then
		window = opts.minutes * 60
	end
	keep = opts.keep or keep
	-- Added to Now first (in the order you added them; not while Now is kept as it was shown:
	-- that list has them already), then the held ones (your waypoint, timed quests), then the
	-- ones you're doing.
	local now, held = opts.now, {}
	if not now then
		now = {}
		for _, questID in ipairs(Pins()) do
			table.insert(now, questID)
		end
		for _, hold in ipairs(opts.hold or {}) do
			local questID = hold[1]
			if position[questID] and not progress.IsPinned(questID) and not held[questID] then
				table.insert(now, questID)
				held[questID] = hold[2]
			end
		end
		for _, questID in ipairs(DoingNow(opts.minutes or 10)) do
			if held[questID] then
				held[questID] = nil -- (doing it too: in Now either way)
			elseif not progress.IsPinned(questID) then
				table.insert(now, questID)
			end
		end
	end
	for _, questID in ipairs(now) do
		if position[questID] and not placed[questID] then
			table.insert(doing, questID)
			placed[questID] = true
		end
	end
	for _, questID in ipairs(list) do
		if not placed[questID] then
			if finished ~= "none" and IsFinished(questID) then
				if finished == "always" or progress.HandInHere(questID) then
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
	return doing, here, rest, elsewhere, held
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
function progress.LogQuests()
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
function progress.Progressed()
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
	-- Quests added to Now that left the log (not while the log is still loading: empty).
	if next(now) then
		local pins = Pins()
		for index = #pins, 1, -1 do
			if not now[pins[index]] then
				table.remove(pins, index)
			end
		end
	end
	return progressed
end

function progress.ResetSnapshot()
	snapshot = {}
	progress.Progressed()
end

local pendingAt -- when a look was queued (one at a time; a lost one stops blocking after a while)

-- Who wants progress followed (progress.Use): NraKit's Quest Tracker.
local users = {}
local listeners = {} -- called after each look (the Quest Tracker redraws)

local function Check()
	pendingAt = nil
	if not next(users) then
		return
	end
	local progressed = progress.Progressed()
	for _, questID in ipairs(progressed) do
		ns:Debug("questprogress", "progress: %s", Title(questID))
		Mark(questID)
	end
	for _, listener in ipairs(listeners) do
		listener(progressed)
	end
end
progress.Check = Check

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
progress.NoteMob = NoteMob

-- The mob's quests (not finished ones) go under Now.
local function Fought(guid, why)
	local marked = false
	for _, questID in ipairs(guid and mobs[guid] or {}) do
		if C_QuestLog.GetLogIndexForQuestID(questID) and not IsFinished(questID) then
			Mark(questID)
			marked = true
			ns:Debug("questprogress", "%s a mob for %s", why, Title(questID))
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
			ns:Debug("questprogress", "accepted: %s", Title(questID))
		end
		Soon()
		return
	end
	if event == "ZONE_CHANGED_NEW_AREA" then
		-- Another zone: its hand-ins come up, the last zone's go down.
		pendingAt = nil
		Soon(ZONE_DELAY)
		return
	end
	Soon()
end)

-- Follows progress for `who` (NraKit's Quest Tracker), or stops.
function progress.Use(who, on)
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
		progress.ResetSnapshot()
	end
	if on then
		-- The quest log may not be there yet after logging in: at its first update, then.
		Soon()
	end
end

-- Calls `listener(progressed)` after each look at the quest log.
function progress.OnLook(listener)
	table.insert(listeners, listener)
end
