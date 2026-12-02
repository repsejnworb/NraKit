-- Quest Tracker Order: the quest you progress goes to the top of the tracker, finished quests
-- stay above the rest, sorting by distance, auto-tracking. The watch list behaves as in the game
-- (found with /nra watches): adding a quest puts it at the top.

return {
	enable = { "questTrackerOrder" },
	run = function(t, ns, wow)
		local order = ns.questTrackerOrder
		local watched = { 1, 2, 3, 4 }
		local log = { 1, 2, 3, 4, 5 } -- quest 5 isn't tracked
		local objectives = { [1] = { 0 }, [2] = { 0 }, [3] = { 0 }, [4] = { 0 }, [5] = { 0 } }
		local finished, distance = {}, {}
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
		local function Order()
			return table.concat(watched, ",")
		end
		local function Progress(questID, count)
			objectives[questID][1] = count
			wow.fire("QUEST_LOG_UPDATE")
			RunTimers()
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
			Progress(4, 5)
			t.equal(Order(), "4,3,1,2", "the latest first")
		end)

		t.test("a quest log update without progress (or less) moves nothing", function()
			moves = 0
			wow.fire("QUEST_LOG_UPDATE")
			RunTimers()
			Progress(1, 0)
			t.equal(moves, 0, "nothing")
			t.equal(Order(), "4,3,1,2", "as it was")
		end)

		t.test("finished quests stay above the rest", function()
			finished[2] = true
			Progress(2, 10)
			t.equal(Order(), "2,4,3,1", "finished: first")
			Progress(1, 3)
			t.equal(Order(), "2,1,4,3", "the next one progressed goes under it")
			ns:SetSetting("questOrderDoneFirst", false)
			Progress(3, 4)
			t.equal(Order(), "3,2,1,4", "setting off: the latest above the finished one")
			ns:SetSetting("questOrderDoneFirst", true)
			finished[2] = nil
		end)

		t.test("a quest not tracked: left alone, or tracked (on top) with Track a Quest When You Progress It", function()
			Progress(5, 1)
			t.equal(Order(), "3,2,1,4", "not tracked: nothing")
			ns:SetSetting("questOrderAutoTrack", true)
			Progress(5, 2)
			t.equal(Order(), "5,3,2,1,4", "tracked, at the top")
			ns:SetSetting("questOrderAutoTrack", false)
			C_QuestLog.RemoveQuestWatch(5)
		end)

		t.test("sort by distance: nearest first, unknown places last, finished first", function()
			distance = { [1] = 900, [2] = 100, [3] = nil, [4] = 400 }
			SlashCmdList.NRAKIT("questorder sort")
			t.equal(Order(), "2,4,1,3", "by distance")
			finished[1] = true
			order.SortByDistance()
			t.equal(Order(), "1,2,4,3", "the finished one first")
			finished[1] = nil
		end)

		t.test("entering a zone sorts by distance, when that's on", function()
			watched = { 3, 1, 4, 2 }
			wow.fire("ZONE_CHANGED_NEW_AREA")
			RunTimers()
			t.equal(Order(), "3,1,4,2", "off: left alone")
			ns:SetSetting("questOrderByDistance", true)
			wow.fire("ZONE_CHANGED_NEW_AREA")
			RunTimers()
			t.equal(Order(), "2,4,1,3", "on: sorted")
		end)

		t.test("a quest with nothing to count (talk to, explore) finishing counts as progress", function()
			ns:SetSetting("questOrderByDistance", false)
			watched = { 1, 2, 3, 4, 6 }
			table.insert(log, 6)
			objectives[6] = {}
			wow.fire("QUEST_LOG_UPDATE")
			RunTimers()
			finished[6] = true
			wow.fire("QUEST_LOG_UPDATE")
			RunTimers()
			t.equal(Order(), "6,1,2,3,4", "done: on top")
		end)

		t.test("finished first is put right when it's turned on, not only at the next progress", function()
			ns:SetSetting("questOrderDoneFirst", false)
			watched = { 1, 2, 3, 4, 6 }
			RunTimers()
			t.equal(Order(), "1,2,3,4,6", "off: left as it is")
			ns:SetSetting("questOrderDoneFirst", true)
			RunTimers()
			t.equal(Order(), "6,1,2,3,4", "on: the finished one goes up at once")
		end)

		t.test("turned off: nothing moves; turned on again: the order is put right", function()
			ns:SetSetting("questTrackerOrder", false)
			watched = { 1, 2, 3, 4, 6 }
			local before = Order()
			Progress(4, 9)
			t.equal(Order(), before, "left alone")
			ns:SetSetting("questTrackerOrder", true)
			RunTimers()
			t.equal(Order(), "6,1,2,3,4", "on: finished first again")
			t.noErrors()
		end)
	end,
}
