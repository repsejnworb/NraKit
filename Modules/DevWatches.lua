local _, ns = ...

-- DEV TOOL (temporary): experiments with the default quest tracker's order, for a possible
-- "latest progressed quest first" feature. Delete this file (and its line in NraKit.toc and its
-- test) when that's decided. Nothing here changes settings; it only reads, and moves quests in
-- the watch list when asked.
--
--   /nra watches               the watch list in order (id, title, distance, how Blizzard
--                              sorts it), and what the tracker shows, top to bottom
--   /nra watches sort          that, Blizzard's proximity sort (C_QuestLog.SortQuestWatches),
--                              then that again
--   /nra watches top <n>       quest n to the top: every other quest removed and re-added in
--                              order, all in one go; before and after
--   /nra watches topwait <n>   the same, re-adding a moment later (not in the same frame)
--   /nra watches events        log quest watch events and which watched quest progressed, live
-- The dumps go to /nra debug copy (not chat).

local DEBUG = "watches"
ns:RegisterDebug(DEBUG, "Dev tool: quest tracker order experiments (/nra watches)")

local SETTLE = 0.5 -- the tracker redraws a moment after the watch list changes

local function Log(text, ...)
	ns:DebugLog(DEBUG, text, ...)
end

local function Title(questID)
	return C_QuestLog.GetTitleForQuestID and C_QuestLog.GetTitleForQuestID(questID) or "?"
end

local function Watched()
	local list = {}
	for index = 1, C_QuestLog.GetNumQuestWatches() or 0 do
		list[index] = C_QuestLog.GetQuestIDForQuestWatchIndex(index)
	end
	return list
end

-- What Blizzard's tracker sorts by besides the list's order.
local function Special(questID)
	local notes = {}
	if C_QuestLog.IsQuestCalling and C_QuestLog.IsQuestCalling(questID) then
		table.insert(notes, "calling")
	end
	local logIndex = C_QuestLog.GetLogIndexForQuestID(questID)
	local info = logIndex and C_QuestLog.GetInfo(logIndex)
	if info and info.overridesSortOrder then
		table.insert(notes, "overridesSortOrder")
	end
	local classification = type(C_QuestInfoSystem) == "table" and C_QuestInfoSystem.GetQuestClassification
		and C_QuestInfoSystem.GetQuestClassification(questID)
	if classification and Enum.QuestClassification and classification == Enum.QuestClassification.Campaign then
		table.insert(notes, "campaign (own section)")
	end
	return table.concat(notes, ", ")
end

-- The blocks a tracker section shows, top to bottom (by where they are on screen).
local function Shown(module)
	local blocks = {}
	for _, byID in pairs(type(module) == "table" and type(module.usedBlocks) == "table" and module.usedBlocks or {}) do
		for _, block in pairs(byID) do
			if block.IsShown and block:IsShown() and block.GetTop and block:GetTop() then
				table.insert(blocks, block)
			end
		end
	end
	table.sort(blocks, function(a, b)
		return a:GetTop() > b:GetTop()
	end)
	local titles = {}
	for _, block in ipairs(blocks) do
		table.insert(titles, type(block.id) == "number" and Title(block.id) or tostring(block.id))
	end
	return titles
end

function ns.DevWatchesDump(label)
	Log("===== %s =====", label)
	for index, questID in ipairs(Watched()) do
		local distance, sameContinent = C_QuestLog.GetDistanceSqToQuest(questID)
		Log("%2d  %s  %s  %s  %s", index, tostring(questID), Title(questID),
			distance and ("%dy%s"):format(math.floor(math.sqrt(distance)), sameContinent and "" or " (other continent)")
				or "no distance", Special(questID))
	end
	for _, name in ipairs({ "CampaignQuestObjectiveTracker", "QuestObjectiveTracker" }) do
		local module = _G[name]
		if type(module) == "table" then
			local titles = Shown(module)
			Log("%s shows (%d): %s", name, #titles, #titles > 0 and table.concat(titles, " | ") or "nothing")
		end
	end
end

local function Later(seconds, callback)
	C_Timer.After(seconds, callback)
end

-- Quest n to the top: every other quest out and back in, in order (re-added ones go last).
local function MoveToTop(index, wait)
	local list = Watched()
	local target = list[index]
	if not target then
		ns:Print("No watched quest " .. tostring(index) .. ": /nra watches lists them.")
		return
	end
	ns.DevWatchesDump(("before: %s to the top (%s)"):format(Title(target), wait and "re-added a moment later" or "same frame"))
	local others = {}
	for _, questID in ipairs(list) do
		if questID ~= target then
			table.insert(others, questID)
			C_QuestLog.RemoveQuestWatch(questID)
			if not wait then
				C_QuestLog.AddQuestWatch(questID)
			end
		end
	end
	if wait then
		Later(0.2, function()
			for _, questID in ipairs(others) do
				C_QuestLog.AddQuestWatch(questID)
			end
		end)
	end
	Later(SETTLE + (wait and 0.2 or 0), function()
		ns.DevWatchesDump("after")
		ns.ShowDebugCopyBox()
	end)
end

------------------------------------------------------------------------------
-- Live: watch events, and which watched quest's objectives changed.
------------------------------------------------------------------------------

local snapshot = {}

local function Objectives(questID)
	local parts = {}
	for _, objective in ipairs(C_QuestLog.GetQuestObjectives(questID) or {}) do
		table.insert(parts, ("%s %s/%s%s"):format(objective.text or "?", tostring(objective.numFulfilled),
			tostring(objective.numRequired), objective.finished and " done" or ""))
	end
	return table.concat(parts, "; ")
end

local function Progressed()
	for _, questID in ipairs(Watched()) do
		local now = Objectives(questID)
		if snapshot[questID] ~= nil and snapshot[questID] ~= now then
			ns:Debug(DEBUG, "progress: %s (watch #%d) -> %s", Title(questID), tIndexOf(Watched(), questID) or 0, now)
		end
		snapshot[questID] = now
	end
end

local events = CreateFrame("Frame")
events:SetScript("OnEvent", function(_, event, ...)
	if event == "QUEST_LOG_UPDATE" then
		Progressed()
		return
	end
	local args = {}
	for index = 1, select("#", ...) do
		local value = select(index, ...)
		table.insert(args, (type(value) == "number" and C_QuestLog.GetTitleForQuestID and Title(value) ~= "?")
			and ("%d (%s)"):format(value, Title(value)) or tostring(value))
	end
	ns:Debug(DEBUG, "%s %s", event, table.concat(args, ", "))
end)
local EVENTS = { "QUEST_WATCH_LIST_CHANGED", "QUEST_WATCH_UPDATE", "QUEST_LOG_CRITERIA_UPDATE",
	"UNIT_QUEST_LOG_CHANGED", "QUEST_LOG_UPDATE" }
local watching = false

local function ToggleEvents()
	watching = not watching
	for _, event in ipairs(EVENTS) do
		if watching then
			events:RegisterEvent(event)
		else
			events:UnregisterEvent(event)
		end
	end
	if watching then
		wipe(snapshot)
		Progressed()
		if not ns:IsDebugging(DEBUG) then
			ns:SetDebug(DEBUG, true)
		end
	end
	ns:Print("watches: live logging " .. (watching and "on (kill or loot something for a watched quest)" or "off"))
end

------------------------------------------------------------------------------

local function OnCommand(rest)
	local command, number = (rest or ""):lower():match("^(%S*)%s*(%d*)")
	if command == "" then
		ns.DevWatchesDump("now")
		ns.ShowDebugCopyBox()
	elseif command == "sort" then
		ns.DevWatchesDump("before C_QuestLog.SortQuestWatches()")
		C_QuestLog.SortQuestWatches()
		Later(SETTLE, function()
			ns.DevWatchesDump("after")
			ns.ShowDebugCopyBox()
		end)
	elseif command == "top" or command == "topwait" then
		MoveToTop(tonumber(number) or 0, command == "topwait")
	elseif command == "events" then
		ToggleEvents()
	else
		ns:Print("/nra watches [sort | top <n> | topwait <n> | events]")
	end
end

ns:RegisterSlashCommand("watches", OnCommand, {
	summary = "Dev tool (temporary): the quest tracker's watch order",
	usage = {
		"/nra watches - the watch list and what the tracker shows (to /nra debug copy)",
		"/nra watches sort - before and after Blizzard's proximity sort",
		"/nra watches top <n> - quest n to the top, all in one go; before and after",
		"/nra watches topwait <n> - the same, re-adding a moment later",
		"/nra watches events - log watch events and quest progress live",
	},
})
