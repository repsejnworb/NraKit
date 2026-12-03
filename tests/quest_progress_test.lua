-- Quest progress (the Quest Tracker's Now): quests you progress, accept, finish or fight a mob
-- for are what you're doing now, latest first; finished quests by where they're handed in.

return {
	enable = {},
	run = function(t, ns, wow)
		local progress = ns.questProgress
		local log = { 1, 2, 3, 4 }
		local objectives = { [1] = { 0 }, [2] = { 0 }, [3] = { 0 }, [4] = { 0 } }
		local finished, turnIn = {}, {}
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
			return 0 -- (nothing tracked: progress is followed all the same)
		end
		C_QuestLog.GetNumQuestLogEntries = function()
			return #log
		end
		C_QuestLog.GetInfo = function(index)
			return { questID = log[index], isHeader = false }
		end
		C_QuestLog.GetLogIndexForQuestID = function(questID)
			for index, each in ipairs(log) do
				if each == questID then
					return index
				end
			end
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
			return questID * 100
		end
		GetQuestUiMapID = function(questID)
			return turnIn[questID]
		end
		Enum.UIMapType = { Continent = 2, Zone = 3, Dungeon = 4, Micro = 5 }
		C_Map.GetBestMapForUnit = function()
			return 9001 -- Goldshire (a micro map) is in Elwynn Forest
		end
		C_Map.GetMapInfo = function(mapID)
			if mapID == 9001 then
				return { mapID = 9001, mapType = 5, parentMapID = 1429 }
			end
			return { mapID = mapID, mapType = 3, parentMapID = 13 }
		end
		local function Update()
			wow.fire("QUEST_LOG_UPDATE")
			RunTimers()
		end
		local function Now(keep)
			local doing = progress.Tiers(log, { minutes = 10, keep = keep })
			return table.concat(doing, ",")
		end
		local function Forget()
			wow.advance(31 * 60)
			Update()
		end
		wipe(NraKitDB.questOrderRecent or {})
		progress.Use("test", true) -- (as the Quest Tracker does, without drawing it)
		progress.ResetSnapshot()
		wow.advance(3)
		Forget()

		t.test("a quest you progress is what you're doing now, the latest first", function()
			objectives[2][1] = 1
			Update()
			wow.advance(5)
			objectives[4][1] = 1
			Update()
			t.equal(Now(), "4,2", "the latest first")
			Update()
			t.equal(Now(), "4,2", "a look without progress changes nothing")
			Forget()
			t.equal(Now(), "", "later: no longer")
		end)

		t.test("Keep places: two quests done together don't swap; one back after a while goes on top", function()
			local function Progress(questID)
				wow.advance(5)
				objectives[questID][1] = objectives[questID][1] + 1
				Update()
			end
			Now(120) -- (2 minutes, the default)
			Progress(2)
			Progress(4)
			t.equal(Now(), "4,2", "4 the latest: on top")
			for round = 1, 3 do
				Progress(2)
				t.equal(Now(), "4,2", "2 progressed (" .. round .. "): busy, it keeps its place")
				Progress(4)
				t.equal(Now(), "4,2", "4 progressed: the same")
			end
			-- Kept over a reload: when each took its place, too.
			local joined = NraKitDB.questOrderJoined[ns:PlayerName()]
			t.ok(joined[2] and joined[4] and joined[4] >= joined[2], "places kept")
			-- 2 left alone for 3 minutes (still in Now), then progressed: news, on top.
			wow.advance(3 * 60)
			Progress(2)
			t.equal(Now(), "2,4", "back after the timer: on top")
			-- Off: the latest progress always on top.
			Now(0)
			Progress(4)
			t.equal(Now(), "4,2", "off: 4 on top")
			Progress(2)
			t.equal(Now(), "2,4", "off: 2 on top")
			Now(120)
			Forget()
		end)

		t.test("a quest with nothing to count (talk to, explore) finishing counts as progress", function()
			objectives[3] = {}
			Update()
			finished[3] = true
			Update()
			t.equal(Now(), "3", "done: you just did it")
			finished[3] = nil
			objectives[3] = { 0 }
			Forget()
		end)

		t.test("finished quests: handed in here (the zone around a micro map) or elsewhere", function()
			finished[1], turnIn[1] = true, 1429
			finished[2], turnIn[2] = true, 1436
			local _, here, rest, elsewhere = progress.Tiers(log, { minutes = 10, finished = "here" })
			t.equal(table.concat(here, ","), "1", "here")
			t.equal(table.concat(elsewhere, ","), "2", "elsewhere")
			t.equal(table.concat(rest, ","), "3,4", "the rest")
			_, here = progress.Tiers(log, { minutes = 10, finished = "always" })
			t.equal(table.concat(here, ","), "1,2", "always together, nearest first")
			finished, turnIn = {}, {}
			Forget()
		end)

		t.test("fighting a quest's mob makes it what you're doing, even when its item doesn't drop", function()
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
			t.equal(Now(), "", "just targeting it: nothing yet")
			wow.fire("PLAYER_REGEN_DISABLED")
			RunTimers()
			t.equal(Now(), "3", "in combat with it: its quest")
			wow.fire("PLAYER_REGEN_ENABLED")
			wow.advance(5)
			objectives[1][1] = 1
			Update()
			t.equal(Now(), "1,3", "another quest progressed")
			wow.advance(5)
			wow.fire("PARTY_KILL", "Player-1-1", target.guid)
			RunTimers()
			t.equal(Now(), "1,3", "killing it 10 seconds after fighting it: busy, it keeps its place")
			-- A finished quest doesn't come up for its mobs; a secret GUID is skipped.
			Forget()
			finished[3] = true
			Update()
			Forget()
			wow.fire("PARTY_KILL", "Player-1-1", target.guid)
			RunTimers()
			t.equal(Now(), "", "finished: not for its mobs")
			finished[3] = nil
			Forget()
			local secret = issecretvalue
			issecretvalue = function(value)
				return value == "Creature-secret"
			end
			target.guid = "Creature-secret"
			wow.fire("PLAYER_TARGET_CHANGED")
			wow.fire("PLAYER_REGEN_DISABLED")
			RunTimers()
			t.equal(Now(), "", "a secret GUID: nothing")
			wow.fire("PLAYER_REGEN_ENABLED")
			issecretvalue = secret
		end)

		t.test("no quest lines on its tooltip: Questie's mob data, when it's there", function()
			Forget()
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
			t.equal(Now(), "4", "Questie's quest for it")
			wow.fire("PLAYER_REGEN_ENABLED")
			QuestieLoader = nil
			t.noErrors()
		end)

		-- Add to Now: on top, in the order added, through progress and time, until taken out or
		-- out of the log; Remove from Now takes any out until it progresses again.
		t.test("Add to Now: on top until taken out or handed in; Remove from Now", function()
			Forget()
			objectives[1] = { (objectives[1][1] or 0) + 1 }
			Update()
			t.equal(Now(), "1", "doing 1")
			progress.Pin(3)
			progress.Pin(2)
			t.equal(Now(), "3,2,1", "added ones on top, in the order added")
			progress.Pin(3)
			t.equal(Now(), "3,2,1", "added twice: once")
			Forget()
			t.equal(Now(), "3,2", "they stay as time goes by (1 went)")
			objectives[2] = { (objectives[2][1] or 0) + 1 }
			Update()
			t.equal(Now(), "3,2", "progress doesn't move them")
			progress.RemoveFromNow(2)
			t.equal(Now(), "3", "taken out")
			t.ok(not progress.IsPinned(2), "not added any more")
			objectives[2] = { (objectives[2][1] or 0) + 1 }
			Update()
			t.equal(Now(), "3,2", "back when it progresses again")
			progress.RemoveFromNow(2)
			t.equal(Now(), "3", "one there from progress: taken out too")
			log = { 1, 2, 4 }
			Update()
			t.ok(not progress.IsPinned(3), "handed in (out of the log): no longer added")
			log = { 1, 2, 3, 4 }
			Update()
			t.equal(NraKitDB.questNowPinned[ns:PlayerName()][1], nil, "saved per character")
		end)
	end,
}
