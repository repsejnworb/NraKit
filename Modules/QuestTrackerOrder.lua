local _, ns = ...

-- Quest Tracker Order: the default quest tracker in a useful order. The quest you just made
-- progress on (looted, killed, used) goes to the top; finished quests stay above the rest until
-- you hand them in; optionally sorted by distance when you enter a zone (Blizzard's own
-- proximity sort does nothing on Forever), and a quest you progress gets tracked.
--
-- The tracker shows the quest watch list in its order, and nothing else decides it. That list
-- lives in the game: C_QuestLog.AddQuestWatch puts a quest at the top, RemoveQuestWatch takes
-- it out. So a quest goes to the top by removing and re-adding it, and any order is made by
-- re-adding quests from the last that has to move up to the first (found with /nra watches).
-- Only the game's watch functions are called: the tracker's frames are never touched (no
-- taint, works in combat, and with Questie).
--
-- Progress is a quest's objectives going up, or the quest becoming complete ("talk to",
-- "explore": nothing counts up): a snapshot is compared on QUEST_LOG_UPDATE (QUEST_WATCH_UPDATE
-- comes first, but not for every kind of objective). The order is also put right once (finished
-- first, by distance if that's on) after logging in, turning it on or changing those settings.

local module = {
	key = "questTrackerOrder",
	section = "Quests",
	name = "Quest Tracker Order",
	description = "The quest tracker in a useful order: the quest you just made progress on (looting, killing, using an item) moves to the top, and finished quests stay above the rest until you hand them in. Optionally sorted by distance when you enter a zone.",
	default = false,
	options = {
		{
			key = "questOrderLatestFirst",
			name = "Quest you progress moves to the top",
			description = "Loot an item, kill a mob or use an item for a quest, and it's first in the tracker.",
			default = true,
		},
		{
			key = "questOrderDoneFirst",
			name = "Finished quests stay at the top",
			description = "Quests ready to hand in stay above the others until you do.",
			default = true,
		},
		{
			key = "questOrderByDistance",
			name = "Sort by distance when entering a zone",
			description = "Nearest first (the game's own sort does nothing on Forever). Quests with no known place go last.",
			default = false,
		},
		{
			key = "questOrderAutoTrack",
			name = "Track a quest when you progress it",
			description = "A quest you aren't tracking is added to the tracker (at the top) when you make progress on it.",
			default = false,
		},
	},
}

local order = {}
ns.questTrackerOrder = order

ns:RegisterDebug("questorder", "Quest Tracker Order: progress seen and quests moved in the tracker")

local SETTLE = 0.3 -- a burst of quest log updates (a kill that counts twice) is one move
local ZONE_SORT_DELAY = 1 -- after entering a zone (distances are known by then)
local MAX_WATCHES = type(Constants) == "table" and type(Constants.QuestWatchConsts) == "table"
	and Constants.QuestWatchConsts.MAX_QUEST_WATCHES or 25

local function Enabled()
	return ns:IsModuleEnabled(module.key)
end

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

------------------------------------------------------------------------------
-- Ordering: make the watch list `desired` with as few moves as possible.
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

local function Distance(questID)
	local distance = C_QuestLog.GetDistanceSqToQuest and C_QuestLog.GetDistanceSqToQuest(questID)
	return type(distance) == "number" and distance or math.huge
end

-- The order the tracker should have: `front` first (top first), by distance if asked, and
-- finished quests above everything (setting).
function order.Desired(front, byDistance)
	local list = order.Watched()
	local position = {}
	for index, questID in ipairs(list) do
		position[questID] = index
	end
	if byDistance then
		local distance = {}
		for _, questID in ipairs(list) do
			distance[questID] = Distance(questID)
		end
		table.sort(list, function(a, b)
			if distance[a] ~= distance[b] then
				return distance[a] < distance[b]
			end
			return position[a] < position[b]
		end)
	end
	local first, seen = {}, {}
	for _, questID in ipairs(front or {}) do
		if position[questID] and not seen[questID] then
			seen[questID] = true
			table.insert(first, questID)
		end
	end
	for _, questID in ipairs(list) do
		if not seen[questID] then
			table.insert(first, questID)
		end
	end
	if ns:GetValue("questOrderDoneFirst") ~= false then
		local done, others = {}, {}
		for _, questID in ipairs(first) do
			table.insert(IsFinished(questID) and done or others, questID)
		end
		for _, questID in ipairs(others) do
			table.insert(done, questID)
		end
		first = done
	end
	return first
end

function order.SortByDistance()
	return order.Apply(order.Desired(nil, true))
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
	return progressed
end

function order.ResetSnapshot()
	snapshot = {}
	order.Progressed()
end

local pendingAt -- when a look was queued (one at a time; a lost one stops blocking after a while)
local tidy = false -- put the order right at the next look (logged in, turned on, settings)

local function Check()
	pendingAt = nil
	if not Enabled() then
		return
	end
	local progressed = order.Progressed()
	local tidyNow = tidy and C_QuestLog.GetNumQuestWatches() > 0
	if tidyNow then
		tidy = false
	end
	if #progressed == 0 and not tidyNow then
		return
	end
	local front = {}
	for _, questID in ipairs(progressed) do
		ns:Debug("questorder", "progress: %s", Title(questID))
		if not IsWatched(questID) and ns:GetOption("questOrderAutoTrack") then
			if C_QuestLog.GetNumQuestWatches() < MAX_WATCHES then
				C_QuestLog.AddQuestWatch(questID)
				ns:Debug("questorder", "tracked %s", Title(questID))
			else
				ns:Debug("questorder", "can't track %s: %d quests tracked already", Title(questID), MAX_WATCHES)
			end
		end
		table.insert(front, questID)
	end
	if ns:GetValue("questOrderLatestFirst") == false then
		front = {}
	end
	order.Apply(order.Desired(front, tidyNow and ns:GetOption("questOrderByDistance")))
end

local function Soon()
	if not pendingAt or GetTime() - pendingAt > 2 then
		pendingAt = GetTime()
		C_Timer.After(SETTLE, Check)
	end
end

local events = CreateFrame("Frame")
events:SetScript("OnEvent", function(_, event)
	if event == "ZONE_CHANGED_NEW_AREA" then
		if ns:GetOption("questOrderByDistance") then
			C_Timer.After(ZONE_SORT_DELAY, function()
				if Enabled() then
					order.SortByDistance()
				end
			end)
		end
		return
	end
	Soon()
end)

local function Toggled(on)
	for _, event in ipairs({ "QUEST_LOG_UPDATE", "QUEST_WATCH_UPDATE", "ZONE_CHANGED_NEW_AREA" }) do
		if on then
			events:RegisterEvent(event)
		else
			events:UnregisterEvent(event)
		end
	end
	if on then
		order.ResetSnapshot()
		-- The quest log may not be there yet after logging in: at its first update, then.
		tidy = true
		Soon()
	end
end

------------------------------------------------------------------------------

local HELP = {
	summary = "Quest Tracker Order: sort the quest tracker",
	usage = {
		"/nra questorder sort - sort the tracker by distance now (finished quests first, if that's on)",
	},
}

local function OnCommand(rest)
	if not Enabled() then
		ns:Print("Quest Tracker Order is off (/nra to turn it on).")
		return
	end
	if (rest or ""):lower():match("^sort") then
		local moved = order.SortByDistance()
		ns:Print(moved > 0 and "quest tracker sorted by distance." or "the quest tracker is already in order.")
	else
		ns:Print(HELP.usage[1])
	end
end

ns:AddOptionsButton(module.key, "Sort by Distance Now", "Nearest quest first in the tracker (finished quests first, if that's on).", function()
	if Enabled() then
		order.SortByDistance()
	end
end, true)

function module:OnInitialize()
	ns:RegisterSlashCommand("questorder", OnCommand, HELP)
	Toggled(Enabled())
end

function module:OnEnabledChanged(on)
	Toggled(on)
end

-- Finished first or by distance turned on: the tracker in that order now.
function module:OnOptionChanged(key)
	if Enabled() and (key == "questOrderDoneFirst" or key == "questOrderByDistance") then
		tidy = true
		Soon()
	end
end

ns:RegisterModule(module)
