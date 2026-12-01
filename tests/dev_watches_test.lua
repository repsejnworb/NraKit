-- Dev tool (temporary, Modules/DevWatches.lua): /nra watches lists the quest watch list, and
-- "top <n>" moves a quest to the top by re-adding every other one. Delete with the tool.

return {
	run = function(t, ns, wow)
		local watched = { 101, 102, 103, 104 }
		local titles = { [101] = "It Takes Guts", [102] = "From Port to Port", [103] = "Smuggler's Paradise",
			[104] = "Saving Marshal Ryan" }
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
		C_QuestLog.GetTitleForQuestID = function(questID)
			return titles[questID]
		end
		C_QuestLog.GetDistanceSqToQuest = function(questID)
			if questID == 102 then
				return nil
			end
			return 400, true
		end
		-- Like the game: removing takes it out, adding puts it last.
		C_QuestLog.RemoveQuestWatch = function(questID)
			for index, each in ipairs(watched) do
				if each == questID then
					table.remove(watched, index)
				end
			end
		end
		C_QuestLog.AddQuestWatch = function(questID)
			table.insert(watched, questID)
		end
		local function Logged(text)
			for _, line in ipairs(ns:DebugLines()) do
				if line:find(text, 1, true) then
					return true
				end
			end
			return false
		end

		t.test("/nra watches: the list in order, with distances, into the copy box (not chat)", function()
			wipe(wow.printed)
			SlashCmdList.NRAKIT("watches")
			t.ok(Logged(" 1  101  It Takes Guts  20y"), "first, with its distance")
			t.ok(Logged(" 2  102  From Port to Port  no distance"), "one without")
			t.equal(#wow.printed, 0, "nothing in chat")
			t.ok(NraKitDebugCopyFrame:IsShown(), "the copy box")
		end)

		t.test("top <n>: that quest first, the others in their order after it", function()
			SlashCmdList.NRAKIT("watches top 3")
			t.equal(watched[1], 103, "Smuggler's Paradise on top")
			t.equal(table.concat(watched, ","), "103,101,102,104", "the rest kept their order")
			RunTimers()
			t.ok(Logged("===== after ====="), "before and after")
		end)

		t.test("topwait <n>: the same, re-added a moment later", function()
			SlashCmdList.NRAKIT("watches topwait 4")
			t.equal(table.concat(watched, ","), "104", "the others out first")
			RunTimers()
			t.equal(table.concat(watched, ","), "104,103,101,102", "then back, after it")
			t.noErrors()
		end)
	end,
}
