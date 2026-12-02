-- Quest Tracker Order: the tracker in tiers (what you're doing now, what you can hand in here,
-- the rest, finished quests for elsewhere at the bottom), sorting by distance, auto-tracking.
-- The watch list behaves as in the game (found with a dev tool): adding a quest puts it at the
-- top.

return {
	enable = { "questTrackerOrder" },
	run = function(t, ns, wow)
		local order = ns.questTrackerOrder
		local watched = { 1, 2, 3, 4 }
		local log = { 1, 2, 3, 4, 5 } -- quest 5 isn't tracked
		local objectives = { [1] = { 0 }, [2] = { 0 }, [3] = { 0 }, [4] = { 0 }, [5] = { 0 } }
		local finished, distance, turnIn = {}, {}, {}
		local playerMap = 1429 -- Elwynn Forest
		local moves = 0
		local timers = {}
		C_Timer.After = function(_, callback)
			table.insert(timers, callback)
		end
		local function RunTimers()
			while #timers > 0 do
				local pending = timers
				timers = {}
				for _, callback in ipairs(pending) do
					callback()
				end
			end
		end
		C_QuestLog.GetNumQuestWatches = function()
			return #watched
		end
		C_QuestLog.GetQuestIDForQuestWatchIndex = function(index)
			return watched[index]
		end
		C_QuestLog.RemoveQuestWatch = function(questID)
			for index, each in ipairs(watched) do
				if each == questID then
					table.remove(watched, index)
				end
			end
		end
		C_QuestLog.AddQuestWatch = function(questID)
			moves = moves + 1
			table.insert(watched, 1, questID) -- the top, as in the game
		end
		C_QuestLog.GetNumQuestLogEntries = function()
			return #log
		end
		C_QuestLog.GetInfo = function(index)
			return { questID = log[index], isHeader = false }
		end
		C_QuestLog.GetQuestObjectives = function(questID)
			local list = {}
			for index, count in ipairs(objectives[questID] or {}) do
				list[index] = { numFulfilled = count, numRequired = 10, finished = count >= 10 }
			end
			return list
		end
		C_QuestLog.IsComplete = function(questID)
			return finished[questID] == true
		end
		C_QuestLog.GetDistanceSqToQuest = function(questID)
			return distance[questID]
		end
		C_QuestLog.GetQuestUiMapID = function(questID)
			return turnIn[questID]
		end
		Enum.UIMapType = { Continent = 2, Zone = 3, Dungeon = 4, Micro = 5 }
		-- Goldshire (a micro map) is in Elwynn Forest.
		C_Map.GetBestMapForUnit = function()
			return playerMap
		end
		C_Map.GetMapInfo = function(mapID)
			if mapID == 9001 then
				return { mapID = 9001, mapType = 5, parentMapID = 1429 }
			end
			return { mapID = mapID, mapType = 3, parentMapID = 13 }
		end
		local function Order()
			return table.concat(watched, ",")
		end
		local function Update()
			wow.fire("QUEST_LOG_UPDATE")
			RunTimers()
		end
		local function Progress(questID, count)
			objectives[questID][1] = count
			Update()
		end
		local function Forget()
			wow.advance(31 * 60) -- past "stay on top" (and the quest log looked at again)
			Update()
		end
		-- Quests made finished by a test just progressed (finishing is progress): seen, then long ago.
		local function Settle()
			Update()
			Forget()
		end
		order.ResetSnapshot()
		wow.advance(3) -- the look queued at login (with the stand-in's timers, never run) expires

		t.test("the quest you progress goes to the top; the others keep their order", function()
			moves = 0
			Progress(3, 1)
			t.equal(Order(), "3,1,2,4", "quest 3 first")
			t.equal(moves, 1, "one move: only it")
			Progress(3, 2)
			t.equal(moves, 1, "already on top: nothing moves")
			wow.advance(5)
			Progress(4, 5)
			t.equal(Order(), "4,3,1,2", "the latest first, the one before under it")
		end)

		t.test("they stay on top for a while, then take their place among the others", function()
			wow.advance(9 * 60)
			Progress(1, 1)
			t.equal(Order(), "1,4,3,2", "within 10 minutes: all three on top, latest first")
			wow.advance(2 * 60)
			Progress(2, 1)
			t.equal(Order(), "2,1,4,3", "3 and 4 are past it: 2 and 1 on top, the others as they were")
			ns:SetSetting("questOrderRecentMinutes", 0)
			Progress(4, 6)
			t.equal(Order(), "4,2,1,3", "Only the latest: just 4 on top")
			ns:SetSetting("questOrderRecentMinutes", 10)
			Forget()
		end)

		t.test("a log update without progress (or less) moves nothing", function()
			watched = { 1, 2, 3, 4 }
			moves = 0
			Update()
			Progress(1, 0)
			t.equal(moves, 0, "nothing")
		end)

		t.test("finished quests: on top where you hand them in, at the bottom elsewhere", function()
			watched = { 1, 2, 3, 4 }
			finished[2], turnIn[2] = true, 1429 -- Elwynn: here
			finished[4], turnIn[4] = true, 1436 -- Westfall: elsewhere
			finished[1], turnIn[1] = true, 9001 -- Goldshire: in Elwynn, so here too
			distance[1], distance[2] = 900, 100
			Settle()
			t.equal(Order(), "2,1,3,4", "hand-ins here first (nearest first), the rest, Westfall's at the bottom")
			playerMap = 1436
			wow.fire("ZONE_CHANGED_NEW_AREA")
			RunTimers()
			t.equal(Order(), "4,3,2,1", "in Westfall: its hand-in comes up, Elwynn's go down")
			playerMap = 1429
		end)

		t.test("what you're doing now stays above the hand-ins", function()
			Progress(3, 4)
			t.equal(Order(), "3,2,1,4", "3 first, then the hand-ins here")
			Forget()
		end)

		t.test("finished quests always on top, or where they are", function()
			watched = { 3, 4, 2, 1 }
			ns:SetSetting("questOrderFinished", "always")
			RunTimers()
			t.equal(Order(), "2,1,4,3", "every finished quest first (nearest first)")
			ns:SetSetting("questOrderFinished", "none")
			watched = { 3, 4, 2, 1 }
			Update()
			t.equal(Order(), "3,4,2,1", "where they are")
			ns:SetSetting("questOrderFinished", "here")
			finished, turnIn, distance = {}, {}, {}
			watched = { 1, 2, 3, 4 }
			Update()
		end)

		t.test("a quest with nothing to count (talk to, explore) finishing counts as progress", function()
			watched = { 1, 2, 3, 4, 6 }
			table.insert(log, 6)
			objectives[6] = {}
			Update()
			finished[6], turnIn[6] = true, 1436 -- handed in elsewhere
			Update() -- (it just finished: that's progress)
			t.equal(Order(), "6,1,2,3,4", "done: on top for now (you just did it)")
			Forget()
			t.equal(Order(), "1,2,3,4,6", "later: down with the other hand-ins for elsewhere")
		end)

		t.test("a quest you accept goes to the top, above the hand-ins and what you were doing", function()
			finished[2], turnIn[2] = true, 1429 -- a hand-in here
			Settle()
			Progress(3, 5)
			t.equal(Order(), "3,2,1,4,6", "doing 3, then the hand-in here")
			wow.advance(5)
			watched = { 7, 3, 2, 1, 4, 6 } -- the game tracks it, at the top
			table.insert(log, 7)
			objectives[7] = { 0 }
			wow.fire("QUEST_ACCEPTED", 7)
			wow.fire("QUEST_LOG_UPDATE")
			RunTimers()
			t.equal(Order(), "7,3,2,1,4,6", "stays on top")
			Forget()
			t.equal(Order(), "2,7,3,1,4,6", "later: among the rest, under the hand-in here")
			finished[2] = nil
			C_QuestLog.RemoveQuestWatch(7)
			table.remove(log)
			Settle()
			watched = { 1, 2, 3, 4, 6 }
		end)

		t.test("a quest not tracked: left alone, or tracked (on top) with Track a Quest When You Progress It", function()
			Progress(5, 1)
			t.equal(Order(), "1,2,3,4,6", "not tracked: nothing")
			ns:SetSetting("questOrderAutoTrack", true)
			Progress(5, 2)
			t.equal(Order(), "5,1,2,3,4,6", "tracked, at the top")
			ns:SetSetting("questOrderAutoTrack", false)
			C_QuestLog.RemoveQuestWatch(5)
			Forget()
		end)

		t.test("sort by distance: nearest first, unknown places last, now or when entering a zone", function()
			watched = { 1, 2, 3, 4, 6 }
			distance = { [1] = 900, [2] = 100, [3] = nil, [4] = 400 }
			SlashCmdList.NRAKIT("questorder sort")
			t.equal(Order(), "2,4,1,3,6", "by distance (the hand-in for elsewhere still last)")
			watched = { 3, 1, 4, 2, 6 }
			wow.fire("ZONE_CHANGED_NEW_AREA")
			RunTimers()
			t.equal(Order(), "3,1,4,2,6", "entering a zone with it off: left as it is")
			ns:SetSetting("questOrderByDistance", true)
			RunTimers()
			t.equal(Order(), "2,4,1,3,6", "turned on: sorted at once")
			watched = { 3, 1, 4, 2, 6 }
			wow.fire("ZONE_CHANGED_NEW_AREA")
			RunTimers()
			t.equal(Order(), "2,4,1,3,6", "and when entering a zone")
			ns:SetSetting("questOrderByDistance", false)
		end)

		t.test("fighting a quest's mob puts the quest on top, even when its item doesn't drop", function()
			watched = { 1, 2, 3, 4, 6 }
			finished = {}
			Forget()
			C_QuestLog.GetLogIndexForQuestID = function(questID)
				for index, each in ipairs(log) do
					if each == questID then
						return index
					end
				end
			end
			local target = { guid = "Creature-0-1-0-1-259046-0001", quests = { 3 } }
			UnitExists = function(unit)
				return unit == "target" and target.guid ~= nil
			end
			UnitCanAttack = function()
				return true
			end
			UnitIsPlayer = function()
				return false
			end
			UnitGUID = function(unit)
				return unit == "target" and target.guid or nil
			end
			Enum.TooltipDataLineType = { QuestTitle = 17, QuestObjective = 8 }
			C_TooltipInfo.GetUnit = function()
				local lines = { { type = 2, leftText = "Freshwater Crocolisk" } }
				for _, questID in ipairs(target.quests) do
					table.insert(lines, { type = 17, leftText = "It Takes Guts", id = questID })
				end
				return { lines = lines }
			end
			wow.fire("PLAYER_TARGET_CHANGED")
			RunTimers()
			t.equal(Order(), "1,2,3,4,6", "just targeting it: nothing yet")
			wow.fire("PLAYER_REGEN_DISABLED")
			RunTimers()
			t.equal(Order(), "3,1,2,4,6", "in combat with it: its quest first")
			wow.fire("PLAYER_REGEN_ENABLED")
			wow.advance(5)
			Progress(1, 1)
			t.equal(Order(), "1,3,2,4,6", "another quest progressed")
			wow.advance(5)
			wow.fire("PARTY_KILL", "Player-1-1", target.guid)
			RunTimers()
			t.equal(Order(), "3,1,2,4,6", "killing it (no drop): up again")
			-- A finished quest doesn't come up for its mobs; a secret GUID is skipped.
			finished[3] = true
			Settle()
			wow.advance(5)
			wow.fire("PARTY_KILL", "Player-1-1", target.guid)
			RunTimers()
			t.ok(Order():find("^3") == nil, "finished: left where it is")
			finished[3] = nil
			Forget()
			local secret = issecretvalue
			issecretvalue = function(value)
				return value == "Creature-secret"
			end
			target.guid = "Creature-secret"
			watched = { 1, 2, 3, 4, 6 }
			wow.fire("PLAYER_TARGET_CHANGED")
			wow.fire("PLAYER_REGEN_DISABLED")
			RunTimers()
			t.equal(Order(), "1,2,3,4,6", "a secret GUID: nothing")
			wow.fire("PLAYER_REGEN_ENABLED")
			issecretvalue = secret
		end)

		t.test("no quest lines on its tooltip: Questie's mob data, when it's there", function()
			Forget()
			watched = { 1, 2, 3, 4, 6 }
			UnitGUID = function(unit)
				return unit == "target" and "Creature-0-1-0-1-777-0002" or nil
			end
			C_TooltipInfo.GetUnit = function()
				return { lines = { { type = 2, leftText = "Murloc" } } }
			end
			QuestieLoader = { ImportModule = function(_, name)
				if name == "QuestieTooltips" then
					return { lookupByKey = { m_777 = { ["4 1"] = { questId = 4 } } } }
				end
			end }
			wow.fire("PLAYER_TARGET_CHANGED")
			wow.fire("PLAYER_REGEN_DISABLED")
			RunTimers()
			t.equal(watched[1], 4, "Questie's quest for it, first")
			wow.fire("PLAYER_REGEN_ENABLED")
			QuestieLoader = nil
			Forget()
		end)

		t.test("it steps aside while NraKit's Quest Tracker is on, and comes back after", function()
			C_SuperTrack = { GetSuperTrackedQuestID = function()
				return 0
			end }
			ns:SetSetting("questOrderByDistance", false)
			watched = { 3, 1, 4, 2, 6 }
			wow.advance(31 * 60)
			ns:SetSetting("questTracker", true)
			RunTimers()
			t.ok(not ns.questTrackerOrder.Active(), "not sorting")
			moves = 0
			Progress(4, 9)
			t.equal(moves, 0, "progress moves nothing in the game's tracker")
			t.equal(Order(), "3,1,4,2,6", "left as it was")
			-- Said plainly on its card: a badge, and a notice at the top of its options.
			local function Shown(text)
				return wow.findAll(function(frame)
					local value = rawget(frame, "text")
					if type(value) == "table" then
						value = rawget(value, "text")
					end
					return type(value) == "string" and value:find(text, 1, true) and wow.visible(frame)
				end)[1]
			end
			ns:OpenSettings("Quest Tracker Order", "questTrackerOrder")
			t.ok(Shown("NOT IN USE"), "NOT IN USE on its card")
			t.ok(Shown("Not in use while NraKit's Quest Tracker is on."), "and why, in its options")
			t.ok(wow.click("Quest Tracker Settings"), "a button to the Quest Tracker's settings")
			NraKitOptionsFrame:Hide()
			ns:SetSetting("questTracker", false)
			RunTimers()
			t.ok(ns.questTrackerOrder.Active(), "sorting again")
			ns:OpenSettings("Quest Tracker Order", "questTrackerOrder")
			t.ok(not Shown("NOT IN USE"), "no badge once it's in use again")
			NraKitOptionsFrame:Hide()
			t.equal(watched[1], 4, "the game's tracker in order again: 4, just progressed, first")
			Forget()
		end)

		t.test("the old Finished Quests Stay at the Top setting becomes the new choice", function()
			local db = { questOrderDoneFirst = false }
			ns.modules.questTrackerOrder:Migrate(db)
			t.equal(db.questOrderFinished, "none", "off: where they are")
			db = { questOrderDoneFirst = true }
			ns.modules.questTrackerOrder:Migrate(db)
			t.equal(db.questOrderFinished, "here", "on: on top where you hand them in")
			t.equal(db.questOrderDoneFirst, nil, "the old one's gone")
		end)

		t.test("turned off: nothing moves; turned on again: the order is put right", function()
			finished[2], turnIn[2] = true, 1429
			Settle()
			ns:SetSetting("questTrackerOrder", false)
			watched = { 1, 2, 3, 4, 6 }
			Progress(4, 9)
			t.equal(Order(), "1,2,3,4,6", "left alone")
			NraKitDB.questOrderRecent = nil -- (earlier tests' marks are recent in real time: the stand-in's clocks differ)
			ns:SetSetting("questTrackerOrder", true)
			RunTimers()
			t.equal(Order(), "2,1,3,4,6", "on: the hand-in here first")
			t.noErrors()
		end)
	end,
}
