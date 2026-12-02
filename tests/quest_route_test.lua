-- The route through this zone's quests (the Quest Tracker's numbers): nearest next from you,
-- quests at one spot share a number, quests on other maps have none; the numbers stay put as you
-- move, and change when your quests do or when you're clearly nearer another first stop.

return {
	enable = {},
	run = function(t, ns, wow)
		local route = ns.questRoute
		-- A 1000 by 500 yard zone (wider than tall: map fractions alone would measure wrong).
		local onMap = {}
		local player = { x = 0.1, y = 0.5 }
		local progress = {}
		C_Map.GetMapWorldSize = function(mapID)
			if mapID == 100 then
				return 1000, 500
			end
		end
		C_Map.GetPlayerMapPosition = function()
			return player and { x = player.x, y = player.y }
		end
		C_QuestLog.GetQuestsOnMap = function(mapID)
			return mapID == 100 and onMap or {}
		end
		C_QuestLog.GetQuestObjectives = function(questID)
			return { { numFulfilled = progress[questID] or 0, numRequired = 10 } }
		end
		C_QuestLog.IsComplete = function()
			return false
		end
		local function Place(questID, x, y)
			table.insert(onMap, { questID = questID, x = x, y = y })
		end
		local function Numbers(quests, frozen)
			local numbers = route.Numbers(100, quests or { 1, 2, 3, 4, 5, 6 }, frozen)
			local list = {}
			for questID = 1, 6 do
				table.insert(list, tostring(numbers[questID] or "-"))
			end
			return table.concat(list, " ")
		end

		Place(1, 0.9, 0.5) -- far east
		Place(2, 0.2, 0.5) -- near you
		Place(3, 0.5, 0.5) -- the middle
		Place(4, 0.5, 0.51) -- 5 yards from 3: the same stop
		Place(5, 0.15, 0.9) -- south of you: 0.4 of the map's height, 200 yards

		t.test("from you to the nearest stop, then the nearest from there; one spot, one number", function()
			-- You (100,250): 2 is 100 yards, 5 is 206. From 2 (200,250): 5 is 206, 3/4 is 300. From 5:
			-- 3/4 is 403, 1 is 776.
			t.equal(Numbers(), "4 1 3 3 2 -", "2, then 5, then 3 and 4 together, then 1; 6 isn't on this map")
			t.equal(Numbers({ 1, 3 }), "2 - 1 - - -", "only the quests asked for")
		end)

		t.test("the numbers stay put as you walk; they change when your quests do", function()
			route.Reset()
			player = { x = 0.1, y = 0.5 }
			t.equal(Numbers(), "4 1 3 3 2 -", "")
			player = { x = 0.15, y = 0.85 } -- walked to 5
			t.equal(Numbers(), "4 1 3 3 2 -", "walking: the same")
			progress[3] = 1
			t.equal(Numbers(), "4 2 3 3 1 -", "progress on a quest: numbered again from where you are")
		end)

		t.test("clearly nearer another first stop for a few seconds: numbered again from there", function()
			route.Reset()
			player = { x = 0.1, y = 0.5 }
			t.equal(Numbers(), "4 1 3 3 2 -", "")
			player = { x = 0.88, y = 0.5 } -- you went east: right by 1
			t.equal(Numbers(), "4 1 3 3 2 -", "not at once")
			wow.advance(3.5)
			t.equal(Numbers(nil, true), "4 1 3 3 2 -", "the mouse over the list: not then")
			t.equal(Numbers(), "4 1 3 3 2 -", "and the wait starts again after")
			wow.advance(3.5)
			t.equal(Numbers(), "1 3 2 2 4 -", "a few seconds later: from where you are, 1 first")
		end)

		t.test("the map knowing the quests later: numbered then (no waiting for progress)", function()
			route.Reset()
			player = { x = 0.1, y = 0.5 }
			local known = onMap
			onMap = {}
			t.equal(Numbers(), "- - - - - -", "not on the map yet")
			onMap = known
			t.equal(Numbers(), "4 1 3 3 2 -", "there now: numbered")
		end)

		t.test("no position (an instance): from the first stop; no quests: nothing", function()
			route.Reset()
			player = nil
			t.equal(Numbers({ 1, 2 }), "1 2 - - - -", "in the map's order")
			t.equal(Numbers({}), "- - - - - -", "none")
			t.equal(route.Numbers(nil, { 1 })[1], nil, "no map")
			t.noErrors()
		end)
	end,
}
