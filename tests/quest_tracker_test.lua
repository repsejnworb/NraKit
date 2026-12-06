-- Quest Tracker: NraKit's own tracker. Quests in tiers (Now, This Zone with Ready to Hand In,
-- Done, Quests) with compact lines, the round icon, clicks and menu; tracked recipes and
-- achievements; quest item buttons (secure, placed out of combat); the list frozen in combat; the
-- game's tracker hidden.

return {
	enable = { "questTracker" },
	run = function(t, ns, wow)
		local tracker = ns.questTracker
		local watched = { 1, 2, 3 }
		local log = { 1, 2, 3, 4 }
		local titles = { "Kobold Candles", "Wolf Meat", "Speak to Marshal", "Lost Necklace" }
		local objectives = { [1] = { { 3, 8, "Kobold Candle" } }, [2] = { { 0, 5, "Wolf Meat" }, { 1, 1, "Talk to Brog" } },
			[3] = {}, [4] = { { 0, 1, "Necklace" } } }
		local finished, turnIn, items = {}, {}, {}
		local superTracked = 0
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
			table.insert(watched, 1, questID)
		end
		C_QuestLog.GetNumQuestLogEntries = function()
			return #log
		end
		C_QuestLog.GetInfo = function(index)
			return { questID = log[index], isHeader = false, level = 10 }
		end
		C_QuestLog.GetLogIndexForQuestID = function(questID)
			for index, each in ipairs(log) do
				if each == questID then
					return index
				end
			end
		end
		C_QuestLog.GetTitleForQuestID = function(questID)
			return titles[questID]
		end
		C_QuestLog.GetQuestObjectives = function(questID)
			local list = {}
			for index, each in ipairs(objectives[questID] or {}) do
				list[index] = { numFulfilled = each[1], numRequired = each[2], finished = each[1] >= each[2],
					text = ("%d/%d %s"):format(each[1], each[2], each[3]) }
			end
			return list
		end
		C_QuestLog.IsComplete = function(questID)
			return finished[questID] == true
		end
		C_QuestLog.GetDistanceSqToQuest = function()
			return 400
		end
		GetQuestUiMapID = function(questID)
			return turnIn[questID]
		end
		C_Map.GetBestMapForUnit = function()
			return 1429
		end
		local mapNames = { [1429] = "Elwynn Forest", [1436] = "Westfall" }
		C_Map.GetMapInfo = function(mapID)
			return { mapID = mapID, mapType = 3, name = mapNames[mapID] }
		end
		Enum.UIMapType = { Zone = 3 }
		GetQuestLogSpecialItemInfo = function(logIndex)
			local item = items[log[logIndex]]
			if item then
				return "|Hitem:" .. item .. "::|h", 134400, 1, false
			end
		end
		C_SuperTrack = {
			GetSuperTrackedQuestID = function()
				return superTracked
			end,
			SetSuperTrackedQuestID = function(questID)
				superTracked = questID
			end,
		}
		local game = ObjectiveTrackerFrame
		local function Update()
			wow.fire("QUEST_LOG_UPDATE")
			RunTimers()
		end
		local function Shown(text)
			return wow.findAll(function(frame)
				local value = rawget(frame, "text")
				if type(value) == "table" then
					value = rawget(value, "text")
				end
				return type(value) == "string" and value:find(text, 1, true) and wow.visible(frame)
			end)[1]
		end
		local function Row(questID)
			for _, item in ipairs(tracker.rows) do
				if item.entry.kind == "quest" and item.entry.id == questID then
					return item.row, item.entry
				end
			end
		end
		local function Titles()
			local list = {}
			for _, item in ipairs(tracker.rows) do
				if item.entry.kind == "quest" then
					table.insert(list, item.entry.id)
				elseif item.entry.kind == "section" then
					table.insert(list, item.entry.label)
				end
			end
			return table.concat(list, ",")
		end
		-- The defaults (checked first), then these tests' own: every section in view, This Zone before
		-- Ready to Hand In, This Zone 8 rows and Done 4, 260 wide, a height of its own.
		t.test("its defaults: Now, Ready to Hand In and This Zone in view (the rest tucked), every row, growing with them", function()
			t.equal(table.concat(tracker.SectionOrder(), ","), "now,ready,zone,done,quests,recipes,achievements,hidden",
				"Ready to Hand In before This Zone")
			local fades = {}
			for _, key in ipairs(tracker.SectionOrder()) do
				if tracker.Tucked(key) then
					table.insert(fades, key)
				end
			end
			t.equal(table.concat(fades, ","), "done,quests,recipes,achievements,hidden", "Now and This Zone in focus")
			t.equal(ns:GetValue("questTrackerSizeZone"), 21, "This Zone: all")
			t.equal(ns:GetValue("questTrackerSizeDone"), 21, "Done: all")
			t.equal(ns:GetOption("questTrackerListAutoHeight"), true, "grows with its items")
			t.equal(ns:GetValue("questTrackerListWidth"), 280, "280 wide")
			t.equal(ns:GetOption("questTrackerListHideHeader"), false, "its header shows (the cog)")
		end)
		tracker.SetFocus({})
		tracker.SetSectionOrder({ "now", "zone", "ready", "done", "quests", "recipes", "achievements", "hidden" })
		ns:SetSetting("questTrackerSizeZone", 8)
		ns:SetSetting("questTrackerSizeDone", 4)
		ns:SetSetting("questTrackerListWidth", 260)
		ns:SetSetting("questTrackerListAutoHeight", false)
		-- These are about tracked quests; Every Quest in Your Log (the default) is tested at the end.
		ns:SetSetting("questTrackerShow", "tracked")
		wow.advance(3)
		Update()

		t.test("it shows your tracked quests, one line each with their progress", function()
			t.ok(NraKitQuestTracker and NraKitQuestTracker:IsShown(), "the tracker")
			t.equal(Titles(), "Quests,1,2,3", "under Quests")
			local row = Row(2)
			t.equal(rawget(row, "wowheadPage") .. "=" .. rawget(row, "wowheadID"), "quest=2", "Ctrl+C over it: its Wowhead page")
			local _, entry = Row(1)
			t.equal(entry.summary, "3/8", "its progress on its line")
			t.ok(not Shown("3/8 Kobold Candle"), "no objective lines for quests you're not doing now")
			t.ok(Shown("QUESTS"), "the header")
		end)

		t.test("the game's tracker is hidden while it's on (and the setting is)", function()
			t.equal(game:GetAlpha(), 0, "invisible")
			t.ok(not game:IsShown(), "hidden")
			ns:SetSetting("questTrackerHideGame", false)
			t.ok(game:IsShown() and game:GetAlpha() == 1, "the setting off: back")
			ns:SetSetting("questTrackerHideGame", true)
			t.ok(not game:IsShown(), "hidden again")
		end)

		t.test("a quest you accept goes under Now, with its objectives", function()
			wow.advance(5)
			wow.fire("QUEST_ACCEPTED", 2)
			Update()
			t.equal(Titles(), "Now,2,Quests,1,3", "Now on top")
			t.ok(Shown("0/5 Wolf Meat"), "its objectives")
			t.ok(Shown("1/1 Talk to Brog"), "all of them (a done one ticked)")
		end)

		t.test("a quest you make progress on goes under Now too", function()
			wow.advance(5)
			objectives[1][1][1] = 4
			Update()
			Update()
			t.equal(Titles(), "Now,1,2,Quests,3", "the latest first")
			objectives[1][1][1] = 3
			wow.advance(11 * 60)
			Update()
			Update()
		end)

		t.test("finished quests: Ready to Hand In under This Zone, the others Done above Quests", function()
			finished[3], turnIn[3] = true, 1436 -- Westfall
			finished[1], turnIn[1] = true, 1429 -- here
			Update() -- (finishing them is progress: under Now for a while)
			wow.advance(11 * 60)
			Update()
			Update()
			local titles = Titles()
			local _, elsewhere = Row(3)
			local _, here = Row(1)
			t.equal(elsewhere.handInAt, "Westfall", "where it's handed in, whole (for its tooltip: the line cuts it short)")
			-- A title that only just fits beside the place: the place gives way, with room to spare
			-- (exactly as wide as its room, a title is cut short).
			ns:SetSetting("questTrackerFinishedGreen", false)
			local row = Row(3)
			local line = rawget(row, "lineWidth")
			local getTitle = C_QuestLog.GetTitleForQuestID
			local long = string.rep("x", math.floor((line - 52) / 6)) -- (6 per character: the place wants 60, gets less)
			C_QuestLog.GetTitleForQuestID = function(questID)
				return questID == 3 and long or getTitle(questID)
			end
			Update()
			row = Row(3)
			local room = rawget(row, "lineWidth") - rawget(row, "rightWidth")
			t.ok(room >= #long * 6 + 2, ("the title's room %d, its width %d"):format(room, #long * 6))
			C_QuestLog.GetTitleForQuestID = getTitle
			ns:SetSetting("questTrackerFinishedGreen", true)
			ns:SetSetting("questTrackerFinished", "always")
			local always = Titles()
			ns:SetSetting("questTrackerFinished", "where")
			local where = Titles()
			ns:SetSetting("questTrackerFinished", "zone")
			finished, turnIn = {}, {}
			Update()
			wow.advance(11 * 60)
			Update()
			t.equal(titles, "Ready to Hand In,1,Done,3,Quests,2", "by zone (Ready to Hand In a section of its own)")
			t.equal(elsewhere.summary, "|A:common-icon-forwardarrow:10:10|a|cffbfbfbfWestfall|r", "where it's handed in")
			t.equal(here.summary, "", "here: nothing (its ? says it's done)")
			t.equal(always, "Done,1,3,Quests,2", "always on top")
			t.equal(where, "This Zone,1,Quests,2,3", "where they are")
		end)

		t.test("a finished quest under this zone's heading in the log is ready to hand in here", function()
			GetRealZoneText = function()
				return "Elwynn Forest"
			end
			C_QuestLog.GetInfo = function(index)
				if index == 1 then
					return { isHeader = true, title = "Elwynn Forest" }
				end
				return { questID = log[index - 1], isHeader = false, level = 10 }
			end
			C_QuestLog.GetNumQuestLogEntries = function()
				return #log + 1
			end
			finished[2] = true -- no map known
			finished[3], turnIn[3] = true, 1436 -- under this heading too, but handed in in Westfall
			Update()
			wow.advance(11 * 60)
			Update()
			Update()
			local titles = Titles()
			finished, turnIn = {}, {}
			C_QuestLog.GetInfo = function(index)
				return { questID = log[index], isHeader = false, level = 10 }
			end
			C_QuestLog.GetNumQuestLogEntries = function()
				return #log
			end
			Update()
			wow.advance(11 * 60)
			Update()
			t.ok(titles:find("Ready to Hand In,2", 1, true), "ready here: " .. titles)
			t.ok(titles:find("Done,3", 1, true), "a known turn-in elsewhere wins over the heading: " .. titles)
		end)

		t.test("Done: together by the zone they're handed in, nearest zone first", function()
			local distances = { [1] = 100, [2] = 200, [3] = 300 }
			C_QuestLog.GetDistanceSqToQuest = function(questID)
				return distances[questID] ^ 2
			end
			-- 1 and 3 in Westfall, 2 in Duskwood: Westfall's nearest, so 3 joins 1 before 2.
			finished[1], turnIn[1] = true, 1436
			finished[2], turnIn[2] = true, 1431
			finished[3], turnIn[3] = true, 1436
			Update()
			wow.advance(11 * 60)
			Update()
			Update()
			local titles = Titles()
			local _, entry = Row(1)
			local lines = 0
			for _, item in ipairs(tracker.rows) do
				lines = lines + (item.entry.kind == "line" and 1 or 0)
			end
			finished, turnIn = {}, {}
			C_QuestLog.GetDistanceSqToQuest = function()
				return 400
			end
			Update()
			wow.advance(11 * 60)
			Update()
			t.equal(titles, "Done,1,3,2", "by zone")
			t.equal(lines, 0, "no \"Ready to hand in\" lines: the ? says it")
			t.ok(entry.summary:find("Westfall", 1, true), "each says where")
		end)

		t.test("one objective to do once: no \"0/1\" (hover for it)", function()
			local old = objectives[3]
			objectives[3] = { { 0, 1, "Speak to the Marshal" } }
			Update()
			local _, entry = Row(3)
			objectives[3] = old
			Update()
			t.equal(entry.summary, "", "nothing in its column")
		end)

		t.test("the round icon makes a quest your waypoint; clicks and the menu", function()
			local row = Row(2)
			row.poi.scripts.OnClick(row.poi)
			t.equal(superTracked, 2, "your waypoint")
			Update()
			t.ok(Titles():find("^Now,2,"), "in Now while it is: " .. Titles())
			row = Row(2)
			row.poi.scripts.OnClick(row.poi)
			t.equal(superTracked, 0, "again: cleared")
			local root = wow.newMenu()
			local _, entry = Row(2)
			tracker.QuestMenu(root, entry)
			wow.menuEntry(root.entries, "Show Objectives").onClick()
			t.ok(Shown("0/5 Wolf Meat"), "shown under it")
			root = wow.newMenu()
			_, entry = Row(2)
			tracker.QuestMenu(root, entry)
			wow.menuEntry(root.entries, "Hide Objectives").onClick()
			t.ok(not Shown("0/5 Wolf Meat"), "and hidden again")
			root = wow.newMenu()
			tracker.QuestMenu(root, entry)
			wow.menuEntry(root.entries, "Untrack").onClick()
			Update()
			t.equal(Titles(), "Quests,1,3", "untracked")
			C_QuestLog.AddQuestWatch(2)
			Update()
		end)

		t.test("a section folds with a click on its title", function()
			local section = tracker.rows[1].row
			section.scripts.OnClick(section)
			t.equal(Titles(), "Quests", "just its title")
			section = tracker.rows[1].row
			section.scripts.OnClick(section)
			t.equal(Titles(), "Quests,2,1,3", "back")
		end)

		t.test("tracked recipes: what's missing, or Ready", function()
			C_TradeSkillUI.GetRecipesTracked = function(isRecraft)
				return isRecraft and {} or { 2963, 3915 }
			end
			C_TradeSkillUI.GetRecipeSchematic = function(recipeID)
				if recipeID == 2963 then
					return { name = "Bolt of Linen Cloth", reagentSlotSchematics = {
						{ reagents = { { itemID = 2589 } }, quantityRequired = 2 } } }
				end
				return { name = "Brown Linen Shirt", reagentSlotSchematics = {
					{ reagents = { { itemID = 2996 } }, quantityRequired = 1 } } }
			end
			wow.data.items[2589] = { name = "Linen Cloth", bags = 1, bank = 0 }
			wow.data.items[2996] = { name = "Bolt of Linen Cloth", bags = 3, bank = 0 }
			wow.fire("TRACKED_RECIPE_UPDATE")
			RunTimers()
			t.ok(Shown("PROFESSIONS"), "a Professions part")
			t.ok(Shown("1/2 Linen Cloth"), "what's missing")
			t.ok(Shown("Ready"), "a recipe with everything: Ready")
			C_TradeSkillUI.GetRecipesTracked = function()
				return {}
			end
			wow.fire("TRACKED_RECIPE_UPDATE")
			RunTimers()
		end)

		t.test("tracked achievements: their open criteria", function()
			C_ContentTracking = { GetTrackedIDs = function()
				return { 46 }
			end }
			Enum.ContentTrackingType = { Achievement = 2 }
			GetAchievementInfo = function()
				return 46, "Explore Elwynn Forest", 10, false, nil, nil, nil, "Explore it", nil, 236851
			end
			GetAchievementNumCriteria = function()
				return 2
			end
			GetAchievementCriteriaInfo = function(_, index)
				return index == 1 and "Goldshire" or "Northshire Abbey", 0, index == 1
			end
			wow.fire("CRITERIA_UPDATE")
			RunTimers()
			t.ok(Shown("ACHIEVEMENTS"), "an Achievements part")
			t.ok(Shown("Northshire Abbey"), "what's left to do")
			t.ok(not Shown("Goldshire"), "not what's done")
			C_ContentTracking = nil
			wow.fire("CRITERIA_UPDATE")
			RunTimers()
		end)

		-- Where things are on screen (the stand-in has no layout).
		local function Place()
			local scroll = tracker.frame.scroll
			rawset(scroll, "GetTop", function()
				return 700
			end)
			rawset(scroll, "GetBottom", function()
				return 300
			end)
			for index, item in ipairs(tracker.rows) do
				local top = 690 - index * 18
				rawset(item.row, "GetTop", function()
					return top
				end)
				rawset(item.row, "GetBottom", function()
					return top - 18
				end)
				rawset(item.row, "GetRight", function()
					return 1200
				end)
			end
			tracker.PlaceItems()
		end

		t.test("a quest with an item gets a button to use it", function()
			items[1] = 5000
			Update()
			Place()
			local button = NraKitQuestItem1
			t.ok(button and button:IsShown(), "a button")
			t.equal(button:GetAttribute("item"), "item:5000", "uses the quest's item, by its id")
			t.equal(button:GetAttribute("type"), "item", "as an item")
			t.equal(button.template, "SecureActionButtonTemplate", "a secure button")
			-- (with "cast on key down", the game's default, a secure button acts on the press: one
			-- for releases only never used the item)
			local clicks = rawget(button, "clicks") or {}
			t.ok(clicks.AnyDown and clicks.AnyUp, "acts on the press and on the release")
		end)

		t.test("in combat the list doesn't change its rows (or scroll); after the fight it does", function()
			wow.data.inCombat = true
			wow.fire("PLAYER_REGEN_DISABLED")
			local before = Titles()
			wow.advance(5)
			wow.fire("QUEST_ACCEPTED", 3)
			Update()
			t.equal(Titles(), before, "the same rows in combat")
			wow.advance(1)
			objectives[1][1][1] = 4
			Update()
			local _, entry = Row(1)
			t.equal(entry.summary, "4/8", "but their words are up to date")
			-- Folding Quests (on top, over quest 1) would move quest 1's item button: it waits for the
			-- fight to end (said once).
			local section = tracker.rows[1].row
			wow.printed = {}
			section.scripts.OnClick(section)
			t.equal(Titles(), before, "it can't fold now (its item button would be left behind)")
			t.ok((wow.printed[1] or ""):find("when the fight ends", 1, true), "says it waits for the fight to end")
			tracker.Fold("quests", true)
			tracker.Fold("quests", true)
			t.equal(#wow.printed, 1, "once a fight")
			wow.data.inCombat = false
			wow.fire("PLAYER_REGEN_ENABLED")
			t.equal(Titles(), "Now,1,3,Quests", "after: folded (and the new order above it)")
			tracker.Fold("quests", false)
			t.equal(Titles(), "Now,1,3,Quests,2", "the new order (1 progressed, 3 accepted)")
		end)

		t.test("in combat, folding below every quest item happens at once (no button moves)", function()
			Place()
			wow.data.inCombat = true
			wow.fire("PLAYER_REGEN_DISABLED")
			wow.printed = {}
			tracker.Fold("quests", true)
			t.equal(Titles(), "Now,1,3,Quests", "Quests folded right away: it's under quest 1's item")
			tracker.Fold("quests", false)
			t.equal(Titles(), "Now,1,3,Quests,2", "and open again")
			t.equal(#wow.printed, 0, "nothing to say")
			ns:SetSetting("questTrackerListGrow", "up")
			tracker.Fold("quests", true)
			t.equal(Titles(), "Now,1,3,Quests,2", "growing up (the rows above would move): after the fight")
			wow.data.inCombat = false
			wow.fire("PLAYER_REGEN_ENABLED")
			t.equal(Titles(), "Now,1,3,Quests", "then")
			tracker.Fold("quests", false)
			ns:SetSetting("questTrackerListGrow", "down")
		end)

		t.test("Track a quest when you progress it: an untracked quest joins", function()
			C_QuestLog.RemoveQuestWatch(4)
			Update()
			objectives[4][1][1] = 1
			Update()
			t.equal(Row(4), nil, "off: left untracked")
			ns:SetSetting("questTrackerAutoTrack", true)
			objectives[4][1][1] = 0
			Update()
			objectives[4][1][1] = 1
			Update()
			Update()
			t.ok(Row(4), "on: tracked, and shown")
			ns:SetSetting("questTrackerAutoTrack", false)
		end)

		t.test("Every Quest in Your Log: no limit; hide one, and show it again", function()
			C_QuestLog.GetMaxNumQuestsCanAccept = function()
				return 40
			end
			ns:SetSetting("questTrackerShow", "all")
			wow.advance(11 * 60)
			Update()
			t.ok(Row(4), "a quest you don't track is there too")
			t.ok(Shown("QUESTS  |cff808080" .. #log .. "/40|r"), "the header: quests in your log, of 40")
			local root = wow.newMenu()
			local _, entry = Row(4)
			tracker.QuestMenu(root, entry)
			t.equal(wow.menuEntry(root.entries, "Untrack"), nil, "no Untrack")
			wow.menuEntry(root.entries, "Hide from the Tracker").onClick()
			t.equal(Row(4), nil, "hidden")
			t.ok(Shown("HIDDEN"), "a Hidden part at the bottom, folded")
			local hidden = tracker.rows[#tracker.rows]
			hidden.row.scripts.OnClick(hidden.row)
			_, entry = Row(4)
			t.ok(entry and entry.hidden, "unfolded: there it is")
			root = wow.newMenu()
			tracker.QuestMenu(root, entry)
			wow.menuEntry(root.entries, "Show Again").onClick()
			_, entry = Row(4)
			t.ok(entry and not entry.hidden, "back")
			ns:SetSetting("questTrackerShow", "tracked")
			t.ok(Shown("tracked"), "tracked only: the header says how many are tracked")
		end)

		t.test("the cog: quick settings, and all of them", function()
			local cog = rawget(tracker.frame, "cog")
			t.ok(cog and cog:IsShown(), "a cog on the header")
			local root = wow.newMenu()
			tracker.QuickMenu(root)
			local show = wow.menuEntry(root.entries, "Show")
			t.ok(show and wow.menuEntry(show.entries, "Every Quest in Your Log"), "Show, with its choices")
			wow.menuEntry(show.entries, "Every Quest in Your Log").onClick()
			t.equal(ns:GetValue("questTrackerShow"), "all", "picked")
			t.ok(wow.menuEntry(root.entries, "Distances"), "Distances, a choice")
			local zone = wow.menuEntry(root.entries, "Group the Quests in This Zone")
			t.ok(zone, "checkboxes in Title Case")
			zone.onClick()
			t.equal(ns:GetOption("questTrackerThisZone"), false, "toggled")
			zone.onClick()
			t.ok(wow.menuEntry(root.entries, "Hide the Game's Tracker"), "small words stay small")
			wow.menuEntry(root.entries, "Lock in Place").onClick()
			t.ok(ns:GetOption("questTrackerListLock"), "the list's own: lock")
			ns:SetSetting("questTrackerListLock", false)
			wow.menuEntry(root.entries, "All Settings...").onClick()
			t.ok(NraKitOptionsFrame:IsShown(), "all settings")
			-- Its card, not the first that matches the search.
			local settings = wow.findAll(function(frame)
				local parent = rawget(frame, "parent")
				while parent and parent ~= NraKitOptionsFrame do
					parent = rawget(parent, "parent")
				end
				return parent ~= nil and rawget(frame, "content") ~= nil and rawget(frame, "thumb") ~= nil
			end)[1]
			rawset(settings, "GetVerticalScrollRange", function()
				return 100000
			end)
			ns:OpenSettings("Quest", "questLevel")
			local firstAt = settings:GetVerticalScroll()
			ns:OpenSettings("Quest", "questTracker")
			t.ok(settings:GetVerticalScroll() ~= firstAt, ("scrolled to it: %s, not %s"):format(settings:GetVerticalScroll(), firstAt))
			NraKitOptionsFrame:Hide()
			cog.scripts.OnClick(cog, "RightButton")
			t.ok(NraKitOptionsFrame:IsShown(), "right-click: all settings")
			NraKitOptionsFrame:Hide()
			ns:SetSetting("questTrackerShow", "tracked")
		end)

		t.test("This Zone: unfinished quests whose objectives are here, on two lines, with their distance", function()
			ns:SetSetting("questTrackerShow", "tracked")
			wow.advance(31 * 60)
			turnIn[3] = 1429 -- quest 3's objectives are in Elwynn, where you are
			Update()
			t.equal(Titles():match("^This Zone,3,Quests,"), "This Zone,3,Quests,", "its own part, before the rest")
			local _, entry = Row(3)
			t.ok(entry.expanded, "two lines: the title, then its objectives")
			local row = Row(2)
			t.equal(row.distance.text, "", "far-off quests: no distance (room for their title)")
			t.ok(Row(3).distance.text:find("20y", 1, true), "quests here: their distance")
			ns:SetSetting("questTrackerDistances", "all")
			t.ok(Row(2).distance.text:find("20y", 1, true), "Every Quest: all of them")
			local distanceSq = C_QuestLog.GetDistanceSqToQuest
			C_QuestLog.GetDistanceSqToQuest = function()
				return 1552 * 1552
			end
			Update()
			t.ok(Row(3).distance.text:find("1.6k", 1, true), "past 1000 yards: short: " .. Row(3).distance.text)
			C_QuestLog.GetDistanceSqToQuest = distanceSq
			Update()
			ns:SetSetting("questTrackerDistances", "off")
			t.equal(Row(3).distance.text, "", "Off: none")
			ns:SetSetting("questTrackerDistances", "zone")
			ns:SetSetting("questTrackerObjectives", "none")
			_, entry = Row(3)
			t.ok(not entry.expanded, "Objectives: None: one line each")
			ns:SetSetting("questTrackerObjectives", "zone")
			ns:SetSetting("questTrackerThisZone", false)
			t.ok(not Titles():find("This Zone", 1, true), "not grouped: among the rest")
			_, entry = Row(3)
			t.ok(entry.expanded, "still two lines (it's here)")
			ns:SetSetting("questTrackerThisZone", true)
			turnIn[3] = nil
			Update()
		end)

		t.test("a done objective gets the game's tracker tick (not a character the font lacks)", function()
			ns:SetSetting("questTrackerObjectives", "all")
			local line = Shown("Talk to Brog")
			t.ok(line, "the done objective")
			local text = rawget(line, "text")
			text = type(text) == "table" and rawget(text, "text") or text
			t.ok(text:find("ui-questtracker-tracker-check", 1, true), "the tick: " .. text)
			ns:SetSetting("questTrackerObjectives", "zone")
		end)

		t.test("the old Show Distances checkbox and Objectives' old default carry over", function()
			local db = { questTrackerDistance = false, questTrackerObjectives = "now" }
			ns.modules.questTracker:Migrate(db)
			t.equal(db.questTrackerDistances, "off", "off stays off")
			t.equal(db.questTrackerObjectives, "zone", "Now and This Zone")
			db.questTrackerObjectives = "now"
			ns.modules.questTracker:Migrate(db)
			t.equal(db.questTrackerObjectives, "now", "once: a later choice of Now stays")
		end)

		t.test("Now is kept over a reload (per character, in real time)", function()
			ns:SetSetting("questTrackerShow", "tracked")
			wow.advance(31 * 60)
			wow.fire("QUEST_ACCEPTED", 2)
			Update()
			local saved = NraKitDB.questOrderRecent[ns:PlayerName()]
			t.ok(saved and saved[2], "kept")
			-- A reload: nothing followed, then followed again with what was kept.
			ns:SetSetting("questTracker", false)
			-- (earlier tests' marks are recent in real time too: only these two)
			wipe(saved)
			saved[2] = time()
			saved[1] = time() - 60 -- a minute ago, before the reload
			ns:SetSetting("questTracker", true)
			Update()
			t.ok(Titles():find("^Now,2,1,") ~= nil, "both back under Now, the latest first: " .. Titles())
			saved[1] = time() - 25 * 60 * 60
			ns:SetSetting("questTracker", false)
			ns:SetSetting("questTracker", true)
			t.equal(saved[1], nil, "older than a day: let go")
			wow.advance(31 * 60)
			Update()
		end)

		t.test("the title comes first: a distance shows only when the whole title fits beside it", function()
			ns:SetSetting("questTrackerDistances", "all")
			Update()
			t.ok(Row(1).distance.text:find("20y", 1, true), "a short title: its distance")
			titles[1] = "A Very Long Quest Title That Goes On And On"
			Update()
			t.equal(Row(1).distance.text, "", "a long one: no distance, the title gets the room")
			-- The item button's room only on its own row (24 characters: fit beside the distance
			-- without an item, not with one).
			local had = items[1]
			titles[1], titles[2], items[1], items[2] = ("x"):rep(24), ("x"):rep(24), 5000, nil
			Update()
			local withItem, without = Row(1).distance.text, Row(2).distance.text
			titles[1], titles[2], items[1] = "Kobold Candles", "Wolf Meat", had
			ns:SetSetting("questTrackerDistances", "zone")
			Update()
			t.equal(withItem, "", "beside an item: the title gets the room")
			t.ok(without:find("20y", 1, true), "no item: no room kept for one")
		end)

		t.test("Quest Tracker Order is gone, and its settings with it", function()
			t.equal(ns.modules.questTrackerOrder, nil, "no such feature")
			local db = { questTrackerOrder = true, questOrderFinished = "here", questOrderAutoTrack = true }
			ns.modules.questTracker:Migrate(db)
			t.equal(db.questTrackerOrder, nil, "its switch gone")
			t.equal(db.questOrderFinished, nil, "its settings gone")
			t.equal(db.questOrderAutoTrack, nil, "all of them")
		end)

		t.test("Finished quests' old choices carry over", function()
			local db = { questTrackerFinished = "here" }
			ns.modules.questTracker:Migrate(db)
			t.equal(db.questTrackerFinished, "zone", "on top where you hand them in: By Zone")
			db.questTrackerFinished = "none"
			ns.modules.questTracker:Migrate(db)
			t.equal(db.questTrackerFinished, "where", "Where They Are")
			db.questTrackerFinished = "always"
			ns.modules.questTracker:Migrate(db)
			t.equal(db.questTrackerFinished, "always", "Always on Top stays")
		end)

		t.test("section sizes: past its rows a section scrolls on its own; one fills the rest", function()
			local oldWatched, oldLog = watched, log
			watched, log = {}, {}
			for questID = 1, 10 do
				watched[questID], log[questID] = questID, questID
			end
			ns:SetSetting("questTrackerShow", "tracked")
			wow.advance(11 * 60)
			Update()
			local function Section(key)
				for _, item in ipairs(tracker.rows) do
					if item.entry.kind == "section" and item.entry.id == key then
						return item.row, item.entry
					end
				end
			end
			local function Clipped(questID)
				for _, item in ipairs(tracker.rows) do
					if item.entry.kind == "quest" and item.entry.id == questID then
						return item.clip ~= nil
					end
				end
			end
			t.equal(tracker.Limit("quests"), "fill", "Quests fills the rest by default")
			t.ok(not Clipped(10), "they all fit: no scrolling")
			tracker.SetLimit("quests", 3)
			t.ok(Section("quests").text.text:find("+7", 1, true), "up to 3 rows: the 7 more in its title")
			t.ok(Clipped(1) and Clipped(10), "its quests scroll on their own")
			local function Alpha(questID)
				for _, item in ipairs(tracker.rows) do
					if item.entry.kind == "quest" and item.entry.id == questID then
						return item.row:GetAlpha()
					end
				end
			end
			t.equal(Alpha(1), 1, "the first: as it is")
			t.ok(Alpha(3) < 1 and Alpha(4) < Alpha(3), "the last in view fades, the cut-off one more: it goes on")
			t.equal(#tracker.rows, 11, "every quest is still there, to scroll to")
			-- Fill the rest: as tall as the list's height leaves (120: 3 rows and a bit).
			tracker.SetLimit("quests", "fill")
			ns:SetSetting("questTrackerListHeight", 120)
			t.ok(Section("quests").text.text:find("+7", 1, true), "filling the rest: " .. Section("quests").text.text)
			t.ok(NraKitQuestTracker:GetHeight() <= 120, "the list keeps its height")
			-- Right-click a title: its size.
			local root = wow.newMenu()
			local _, entry = Section("quests")
			tracker.SectionMenu(root, entry)
			wow.menuEntry(root.entries, "Show All").onClick()
			t.equal(tracker.Limit("quests"), "all", "show all")
			t.ok(not Clipped(10), "no longer scrolls on its own")
			-- One section fills the rest.
			tracker.SetLimit("quests", "fill")
			tracker.SetLimit("zone", "fill")
			t.equal(tracker.Limit("quests"), "all", "the one that filled shows all now")
			-- This Zone and the rest: a line between them.
			turnIn[1] = 1429
			Update()
			local kinds = {}
			for _, item in ipairs(tracker.rows) do
				table.insert(kinds, item.entry.kind == "section" and item.entry.label
					or item.entry.kind == "divider" and "|" or nil)
			end
			t.equal(table.concat(kinds, ","), "This Zone,|,Quests", "a line between this zone and the rest")
			turnIn[1] = nil
			ns:SetSetting("questTrackerListHeight", 420)
			tracker.SetLimit("quests", "fill")
			tracker.SetLimit("zone", 8)
			-- The same sizes in the settings, under Section Sizes: which fills the rest, then a
			-- slider per section (All at its end).
			local found = {}
			for _, option in ipairs(ns.modules.questTracker.options) do
				if option.key:find("^questTrackerSize") or option.key == "questTrackerFill"
					or option.key == "questTrackerSectionOrderControl" then
					table.insert(found, (option.header and option.header .. ": " or "") .. (option.name or "[order]")
						.. (option.type == "number" and "~" or ""))
				end
			end
			t.equal(table.concat(found, ", "), "Sections: [order], Fills the rest, Now~, Ready to Hand In~, This Zone~, "
				.. "Done~, Quests~, Professions~, Achievements~, Hidden~", "a choice, then sliders")
			local done
			for _, option in ipairs(ns.modules.questTracker.options) do
				done = option.key == "questTrackerSizeDone" and option or done
			end
			t.equal(done.format(21), "All", "the far end: all")
			t.equal(done.format(6), "6 rows", "rows")
			ns:SetSetting("questTrackerSizeDone", 6)
			t.equal(tracker.Limit("done"), 6, "any number of rows")
			local menu = wow.newMenu()
			tracker.SectionMenu(menu, { id = "done", label = "Done" })
			t.ok(wow.menuEntry(menu.entries, "Up to 6 Rows"), "the menu shows it among its presets")
			ns:SetSetting("questTrackerFill", "done")
			t.equal(tracker.Limit("done"), "fill", "filling the rest")
			t.equal(tracker.Limit("quests"), "all", "only one can")
			t.ok(done.disabledWhen(), "its slider greyed out")
			t.equal(done.format(6), "Fills the rest", "and says why")
			tracker.SetLimit("done", 4)
			t.equal(ns:GetValue("questTrackerFill"), "none", "a size from the menu: no longer filling")
			ns:SetSetting("questTrackerFill", "quests")
			ns:SetSetting("questTrackerSizeQuests", 21)
			-- Sizes from before carry over: rows to the sliders, the one filling to the choice.
			local db = { questTrackerData = { limits = { done = 12 } }, questTrackerSizeZone = "fill",
				questTrackerSizeQuests = "all", questTrackerSizeNow = "5" }
			ns.modules.questTracker:Migrate(db)
			t.equal(db.questTrackerSizeDone, 12, "kept with the tracker's data: rows")
			t.equal(db.questTrackerSizeNow, 5, "a choice: rows")
			t.equal(db.questTrackerSizeQuests, 21, "all: the end")
			t.equal(db.questTrackerFill, "zone", "the one filling")
			t.equal(db.questTrackerSizeZone, nil, "its size back to the default")
			t.equal(db.questTrackerData.limits, nil, "gone from the tracker's data")
			watched, log = oldWatched, oldLog
			Update()
		end)

		t.test("focus: sections fade until the mouse is over the list (titles less); presets; in combat", function()
			ns:SetSetting("questTrackerShow", "tracked")
			wow.advance(31 * 60)
			Update()
			wow.fire("QUEST_ACCEPTED", 2)
			items[1] = 5000
			Update()
			local function Alpha(kind, id)
				for _, item in ipairs(tracker.rows) do
					if item.entry.kind == kind and item.entry.id == id then
						return item.row:GetAlpha()
					end
				end
			end
			ns:SetSetting("questTrackerFocusMode", "fade")
			t.ok(Titles():find("^Now,2,Quests,"), "Now and Quests: " .. Titles())
			t.equal(Alpha("quest", 1), 1, "nothing fades by default")
			ns:SetSetting("questTrackerFadeQuests", true)
			t.equal(Alpha("quest", 1), 0.3, "Quests faded")
			t.equal(Alpha("section", "quests"), 0.6, "its title less")
			t.equal(Alpha("quest", 2), 1, "Now as it is")
			Place()
			t.equal(NraKitQuestItem1:GetAlpha(), 0.3, "a quest item button fades with its row")
			-- The mouse near the list: everything back, quickly; a moment after it leaves, faded.
			local list = tracker.frame
			rawset(list, "IsMouseNear", function()
				return true
			end)
			list.scripts.OnUpdate(list, 0.2)
			t.equal(Alpha("quest", 1), 1, "the mouse over it: back")
			t.equal(NraKitQuestItem1:GetAlpha(), 1, "its button too")
			rawset(list, "IsMouseNear", function()
				return false
			end)
			list.scripts.OnUpdate(list, 0.1)
			t.equal(Alpha("quest", 1), 1, "just left: it lingers")
			wow.advance(1.1) -- (past the moment it stays)
			list.scripts.OnUpdate(list, 0.2)
			t.ok(Alpha("quest", 1) < 1, "then fades out: " .. tostring(Alpha("quest", 1)))
			list.scripts.OnUpdate(list, 0.5)
			t.equal(Alpha("quest", 1), 0.3, "faded")
			-- Presets on the cog; the title's menu.
			local root = wow.newMenu()
			tracker.QuickMenu(root)
			local focus = wow.menuEntry(root.entries, "Focus")
			wow.menuEntry(focus.entries, "Now Only").onClick()
			t.ok(ns:GetOption("questTrackerFadeZone") and ns:GetOption("questTrackerFadeDone"), "Now Only: the rest fade")
			t.ok(not ns:GetOption("questTrackerFadeReady"), "but not Ready to Hand In")
			wow.menuEntry(focus.entries, "Everything").onClick()
			t.equal(Alpha("quest", 1), 1, "Everything: nothing faded")
			root = wow.newMenu()
			tracker.SectionMenu(root, { id = "quests", label = "Quests" })
			wow.menuEntry(root.entries, "Out of Focus").onClick()
			t.ok(ns:GetOption("questTrackerFadeQuests"), "from its title's menu")
			ns:SetSetting("questTrackerFadeQuests", false)
			-- In combat: all but Now (a setting).
			ns:SetSetting("questTrackerCombatFocus", true)
			wow.data.inCombat = true
			wow.fire("PLAYER_REGEN_DISABLED")
			RunTimers()
			t.equal(Alpha("quest", 1), 0.3, "in combat: Quests faded")
			t.equal(Alpha("quest", 2), 1, "Now not")
			wow.data.inCombat = false
			wow.fire("PLAYER_REGEN_ENABLED")
			RunTimers()
			t.equal(Alpha("quest", 1), 1, "after the fight: back")
			ns:SetSetting("questTrackerCombatFocus", false)
			ns:SetSetting("questTrackerFocusMode", "tuck")
			items[1] = nil
			Update()
		end)

		t.test("section order: yours, from the title's menu or the settings' list; Reset Order", function()
			ns:SetSetting("questTrackerShow", "tracked")
			finished[1], turnIn[1] = true, 1429 -- ready here
			Update()
			wow.advance(31 * 60)
			Update()
			t.ok(Titles():find("^Ready to Hand In,1,Quests"), "Ready to Hand In, a section of its own: " .. Titles())
			local function Kinds()
				local list = {}
				for _, item in ipairs(tracker.rows) do
					if item.entry.kind == "section" or item.entry.kind == "divider" then
						table.insert(list, item.entry.kind == "divider" and "|" or item.entry.label)
					end
				end
				return table.concat(list, ",")
			end
			t.equal(Kinds(), "Ready to Hand In,|,Quests", "a line after this zone's sections")
			local root = wow.newMenu()
			tracker.SectionMenu(root, { id = "quests", label = "Quests" })
			wow.menuEntry(root.entries, "Move Up").onClick()
			wow.menuEntry(root.entries, "Move Up").onClick()
			wow.menuEntry(root.entries, "Move Up").onClick()
			t.equal(Kinds(), "Quests,Ready to Hand In", "Quests moved up past it: no line (it separates nothing)")
			-- The settings' list: arrows, dragging, Reset Order.
			local control = tracker.CreateOrderControl(UIParent)
			local second = rawget(control, "rows")[2]
			t.equal(second.key, "quests", "the list follows")
			second.down.scripts.OnClick(second.down)
			t.equal(tracker.SectionOrder()[3], "quests", "an arrow moves it down")
			GetCursorPosition = function()
				return 0, 100 - 22 * 6.5 -- (the 7th row)
			end
			rawset(control, "GetTop", function()
				return 100
			end)
			rawset(control, "GetEffectiveScale", function()
				return 1
			end)
			local row = rawget(control, "rows")[1]
			row.scripts.OnDragStart(row)
			row.scripts.OnDragStop(row)
			t.equal(tracker.SectionOrder()[7], "now", "dragged to the 7th place")
			control.reset.scripts.OnClick(control.reset)
			t.equal(table.concat(tracker.SectionOrder(), ","), "now,ready,zone,done,quests,recipes,achievements,hidden",
				"reset")
			tracker.SetSectionOrder({ "now", "zone", "ready", "done", "quests", "recipes", "achievements", "hidden" })
			finished, turnIn = {}, {}
			Update()
			wow.advance(31 * 60)
			Update()
		end)

		t.test("Tuck Away: sections out of focus leave the list; the header brings them back, sliding in", function()
			ns:SetSetting("questTrackerShow", "tracked")
			wow.advance(31 * 60)
			Update()
			wow.fire("QUEST_ACCEPTED", 2)
			Update()
			ns:SetSetting("questTrackerFadeQuests", true)
			t.equal(Titles(), "Now,2", "Quests tucked away")
			local more = tracker.rows[#tracker.rows]
			t.equal(more.entry.kind, "more", "a line saying what's there")
			t.ok(more.row.text.text:find("Quests |cffe6dbc2", 1, true), "its counts a step brighter: " .. more.row.text.text)
			local list = tracker.frame
			local header = rawget(list, "header")
			rawset(header, "IsMouseOver", function()
				return true
			end)
			rawset(list, "IsMouseNear", function()
				return true
			end)
			list.scripts.OnUpdate(list, 0.05)
			t.equal(Titles(), "Now,2", "pointed at for a moment only: not yet")
			-- Pointed at long enough: back, sliding in.
			wow.advance(0.3)
			list.scripts.OnUpdate(list, 0.01)
			t.ok(Titles():find("Quests", 1, true), "back: " .. Titles())
			t.ok(tracker.Sliding(), "sliding in")
			wow.advance(0.5)
			t.ok(not tracker.Sliding(), "in place")
			-- The mouse leaves: faded out, then tucked away again.
			rawset(header, "IsMouseOver", function()
				return false
			end)
			rawset(list, "IsMouseNear", function()
				return false
			end)
			wow.advance(2)
			list.scripts.OnUpdate(list, 0.5)
			list.scripts.OnUpdate(list, 0.5)
			t.equal(Titles(), "Now,2", "tucked away again")
			-- A click on the line: back at once.
			tracker.rows[#tracker.rows].row.scripts.OnClick(tracker.rows[#tracker.rows].row)
			t.ok(Titles():find("Quests", 1, true), "clicked: back")
			ns:SetSetting("questTrackerFadeQuests", false)
			t.ok(not Titles():find("more", 1, true), "nothing out of focus: no line")
		end)

		t.test("a hidden header and the sections out of focus fade together, on one clock", function()
			ns:SetSetting("questTrackerListHideHeader", true)
			ns:SetSetting("questTrackerFocusMode", "fade")
			ns:SetSetting("questTrackerFadedAlpha", 0)
			ns:SetSetting("questTrackerFadeQuests", true)
			local function Faded()
				for _, item in ipairs(tracker.rows) do
					if item.section == "quests" and item.entry.kind == "quest" then
						return item.row:GetAlpha()
					end
				end
			end
			local list = tracker.frame
			local header = rawget(list, "header")
			local near = true
			rawset(list, "IsMouseNear", function()
				return near
			end)
			wow.now = wow.now + 10
			list.scripts.OnUpdate(list, 0.2)
			t.equal(header:GetAlpha(), 1, "header in")
			t.equal(Faded(), 1, "Quests in")
			near = false
			local left = wow.now
			wow.now = left + 0.5
			list.scripts.OnUpdate(list, 0.1)
			t.equal(header:GetAlpha(), 1, "a moment after: the header stays")
			t.equal(Faded(), 1, "and so do Quests (they used to go first)")
			wow.now = left + 1.1
			list.scripts.OnUpdate(list, 0.2)
			t.ok(header:GetAlpha() > 0 and header:GetAlpha() < 1, "fading: " .. header:GetAlpha())
			t.equal(Faded(), header:GetAlpha(), "Quests at the header's opacity")
			list.scripts.OnUpdate(list, 0.3)
			t.ok(not header:IsShown() and Faded() == 0, "gone together")
			rawset(list, "IsMouseNear", nil)
			ns:SetSetting("questTrackerFadeQuests", false)
			ns:SetSetting("questTrackerFadedAlpha", 0.3)
			ns:SetSetting("questTrackerFocusMode", "tuck")
			ns:SetSetting("questTrackerListHideHeader", false)
		end)

		t.test("Number the Route: this zone's quests numbered in the order to do them, and sorted so", function()
			ns:SetSetting("questTrackerShow", "tracked")
			turnIn[1], turnIn[2], turnIn[3] = 1429, 1429, 1429 -- all three here
			finished[2] = true -- 2: handed in here
			wow.advance(31 * 60)
			C_Map.GetPlayerMapPosition = function()
				return { x = 0.5, y = 0.5 }
			end
			C_QuestLog.GetQuestsOnMap = function(mapID)
				if mapID == 1429 then
					return { { questID = 1, x = 0.6, y = 0.5 }, { questID = 2, x = 0.52, y = 0.5 },
						{ questID = 3, x = 0.9, y = 0.5 } }
				end
			end
			Update()
			local function Number(questID)
				local row = Row(questID)
				return row and row.poi.number:GetText()
			end
			t.ok(Titles():find("This Zone,1,3", 1, true), "This Zone in route order: " .. Titles())
			t.equal(Number(2) .. Number(1) .. Number(3), "123", "2 (hand it in, nearest), then 1, then 3")
			t.ok(not Row(2).poi.icon:IsShown(), "its number in place of the \"?\"")
			t.equal(table.concat({ Row(2).poi.number:GetTextColor() }, ","), "1,1,1,1", "white (finished too)")
			t.equal(rawget(Row(2).poi.number, "fontObject"), "GameFontHighlight", "#1: larger")
			t.equal(rawget(Row(1).poi.number, "fontObject"), "GameFontHighlightSmall", "the others: small")
			-- Two digits: smaller still, to fit in the circle.
			local smallFont = GameFontHighlightSmall
			GameFontHighlightSmall = { GetFont = function()
				return "Fonts\\FRIZQT__.TTF", 10, ""
			end }
			Row(1).poi:SetQuest(1, false, 12)
			t.equal(rawget(Row(1).poi.number, "fontSize"), 8, "12: smaller")
			Row(1).poi:SetQuest(1, false, 2)
			t.equal(rawget(Row(1).poi.number, "fontSize"), nil, "2: as it was")
			GameFontHighlightSmall = smallFont
			local _, entry = Row(3)
			t.equal(entry.number, 3, "on the entry")
			-- Further along: 3 is moved before 1 (the numbers follow).
			C_QuestLog.GetQuestsOnMap = function(mapID)
				if mapID == 1429 then
					return { { questID = 1, x = 0.95, y = 0.5 }, { questID = 2, x = 0.52, y = 0.5 },
						{ questID = 3, x = 0.6, y = 0.5 } }
				end
			end
			objectives[3] = { { 1, 2, "Thing" } }
			Update()
			t.ok(Titles():find("This Zone,3,1", 1, true), "progress: numbered again, sorted again: " .. Titles())
			-- Off: no numbers, the order as before.
			ns:SetSetting("questTrackerRoute", false)
			t.equal(Number(3), "", "off: no numbers")
			t.ok(Row(2).poi.icon:IsShown(), "the \"?\" back")
			t.ok(Titles():find("This Zone,1,3", 1, true), "off: as before: " .. Titles())
			ns:SetSetting("questTrackerRoute", true)
			C_QuestLog.GetQuestsOnMap = nil
			objectives[3] = {}
			finished, turnIn = {}, {}
			Update()
		end)

		t.test("Now: two quests done together keep their places; the one that progressed flashes", function()
			ns:SetSetting("questTrackerShow", "tracked")
			objectives[3] = { { 0, 2, "Thing" } }
			wow.advance(31 * 60)
			Update()
			local list = tracker.frame
			list.presence = 0
			local saved1, saved2 = objectives[1][1][1], objectives[2][1][1]
			local function Progress(questID)
				wow.advance(5)
				objectives[questID][1][1] = objectives[questID][1][1] + 1
				Update()
			end
			Progress(1)
			Progress(2)
			t.ok(Titles():find("^Now,2,1,"), "2 joined last: on top: " .. Titles())
			Progress(1)
			t.ok(Titles():find("^Now,2,1,"), "1 progressed: it stays where it is: " .. Titles())
			list.scripts.OnUpdate(list, 0.01)
			local row = Row(1)
			t.ok(row.flash:GetAlpha() > 0, "and flashes")
			t.equal(Row(2).flash:GetAlpha(), 0, "the other doesn't")
			wow.advance(1.5)
			list.scripts.OnUpdate(list, 0.01)
			t.equal(Row(1).flash:GetAlpha(), 0, "a moment later: done")
			-- Keep places off: the latest progress on top.
			ns:SetSetting("questTrackerKeepPlaces", 0)
			Update()
			Progress(1)
			t.ok(Titles():find("^Now,1,2,"), "off: 1 on top: " .. Titles())
			ns:SetSetting("questTrackerKeepPlaces", 2)
			-- The mouse over the list: Now stays as it is; a quest joins when it leaves.
			rawset(list, "IsMouseNear", function()
				return true
			end)
			list.scripts.OnUpdate(list, 0.2)
			Progress(3)
			t.ok(Titles():find("^Now,1,2,"), "pointing at the list: nothing moves: " .. Titles())
			rawset(list, "IsMouseNear", nil)
			wow.advance(2)
			list.scripts.OnUpdate(list, 1)
			Update()
			t.ok(Titles():find("^Now,3,1,2"), "after: 3 on top: " .. Titles())
			objectives[1][1][1], objectives[2][1][1] = saved1, saved2
			objectives[3] = {}
			wow.advance(31 * 60)
			Update()
		end)

		t.test("finished quests in green with a tick (an easy quest's green has none); a green flash when one finishes", function()
			ns:SetSetting("questTrackerShow", "tracked")
			GetQuestDifficultyColor = function()
				return { r = 0.25, g = 0.75, b = 0.25 } -- (an easy quest)
			end
			wow.advance(31 * 60)
			Update()
			local function Title(questID)
				local row = Row(questID)
				return row.title:GetText(), row.title:GetTextColor()
			end
			local text, r, g = Title(1)
			t.ok(not text:find("check", 1, true) and r == 0.25 and g == 0.75, "not finished: the level's green, no tick")
			local list = tracker.frame
			list.presence = 0
			objectives[1] = { { 8, 8, "Kobold Candle" } }
			finished[1] = true
			Update()
			text, r, g = Title(1)
			t.ok(text:find("tracker-check", 1, true) == 1 or text:find("^|A:ui%-questtracker%-tracker%-check"), "a tick first: " .. text)
			t.equal(r .. "," .. g, "0.35,1", "the finished green")
			list.scripts.OnUpdate(list, 0.01)
			local _, flashG, flashB = Row(1).progress:GetTextColor()
			t.ok(Row(1).flash:GetAlpha() > 0 and flashG == 1 and flashB < 1, "just finished: a green flash")
			-- With Quest Level: the level keeps its colour.
			local enabled = ns.IsModuleEnabled
			ns.IsModuleEnabled = function(self, key)
				return key == "questLevel" or enabled(self, key)
			end
			Update()
			text = Title(1)
			t.ok(text:find("|cff2e8a2e[10]|r", 1, true), "its level in the level's colour, darker: " .. text)
			ns.IsModuleEnabled = enabled
			-- In Done (handed in elsewhere, no longer Now): a quieter green.
			turnIn[1] = 1436
			wow.advance(31 * 60)
			Update()
			_, r, g = Title(1)
			t.equal(r .. "," .. g, "0.55,0.78", "Done: a quieter green")
			-- Off: the game's colours.
			ns:SetSetting("questTrackerFinishedGreen", false)
			text, r = Title(1)
			t.ok(not text:find("check", 1, true) and r == 0.25, "off: as the game colours it")
			ns:SetSetting("questTrackerFinishedGreen", true)
			finished[1], turnIn[1] = nil, nil
			objectives[1] = { { 3, 8, "Kobold Candle" } }
			GetQuestDifficultyColor = nil
			wow.advance(31 * 60)
			Update()
		end)

		t.test("Show Everything: the eye on the header (or its key) brings every section back and keeps it", function()
			ns:SetSetting("questTrackerShow", "tracked")
			wow.advance(31 * 60)
			wow.fire("QUEST_ACCEPTED", 2)
			Update()
			local list = tracker.frame
			local eye = rawget(list, "eye")
			tracker.SetFocus({})
			t.ok(not eye:IsShown(), "nothing out of focus: no eye")
			rawset(list, "IsMouseNear", function()
				return false
			end)
			ns:SetSetting("questTrackerFadeQuests", true)
			wow.advance(5) -- (the mouse long gone: tucked)
			list.scripts.OnUpdate(list, 1)
			t.ok(eye:IsShown(), "something out of focus: the eye")
			t.ok(eye.icon:GetAlpha() >= 0.8, "bright: sections hidden")
			t.equal(Titles(), "Now,2", "Quests tucked away")
			eye.scripts.OnClick(eye)
			t.ok(Titles():find("Quests", 1, true), "clicked: everything: " .. Titles())
			t.ok(eye.icon:GetAlpha() < 0.5, "the eye faint (nothing hidden)")
			t.ok(ns:GetOption("questTrackerFadeQuests"), "your focus as it was")
			-- The mouse gone for a long while: still everything.
			wow.advance(5)
			list.scripts.OnUpdate(list, 1)
			list.scripts.OnUpdate(list, 1)
			t.ok(Titles():find("Quests", 1, true), "it stays: " .. Titles())
			t.equal(NraKitDB.questTrackerData.showAll, true, "kept over a reload")
			-- Its key: back to the focus.
			NraKit_QuestTrackerShowAll()
			t.equal(Titles(), "Now,2", "the key: back to your focus")
			-- In combat (Tuck Away): after the fight.
			wow.data.inCombat = true
			wow.fire("PLAYER_REGEN_DISABLED")
			RunTimers()
			NraKit_QuestTrackerShowAll()
			t.equal(Titles(), "Now,2", "in combat: not yet (the list keeps its shape)")
			wow.data.inCombat = false
			wow.fire("PLAYER_REGEN_ENABLED")
			RunTimers()
			t.ok(Titles():find("Quests", 1, true), "after the fight: " .. Titles())
			-- Fade in Place: nothing faded while everything shows.
			ns:SetSetting("questTrackerFocusMode", "fade")
			local faded
			for _, item in ipairs(tracker.rows) do
				if item.section == "quests" and item.entry.kind == "quest" then
					faded = item.row:GetAlpha()
				end
			end
			t.equal(faded, 1, "Fade in Place: not faded")
			ns:SetSetting("questTrackerFocusMode", "tuck")
			-- On the cog's Focus menu too.
			local root = wow.newMenu()
			tracker.QuickMenu(root)
			local focus = wow.menuEntry(root.entries, "Focus")
			wow.menuEntry(focus.entries, "Show Everything").onClick()
			t.equal(Titles(), "Now,2", "the menu: back to your focus")
			rawset(list, "IsMouseNear", nil)
			ns:SetSetting("questTrackerFadeQuests", false)
		end)

		t.test("Group Quests by zone: a subtitle per zone with two or more (the most first), the rest Elsewhere with their zone", function()
			ns:SetSetting("questTrackerShow", "all")
			wow.advance(31 * 60)
			-- The log: Stranglethorn (1, 2), Desolace (3), Tanaris (4).
			local entries = { { "Stranglethorn Vale" }, { 1, 37 }, { 2, 42 }, { "Desolace" }, { 3, 35 }, { "Tanaris" }, { 4, 44 } }
			local getNum, getInfo, getIndex = C_QuestLog.GetNumQuestLogEntries, C_QuestLog.GetInfo, C_QuestLog.GetLogIndexForQuestID
			C_QuestLog.GetNumQuestLogEntries = function()
				return #entries
			end
			C_QuestLog.GetInfo = function(index)
				local each = entries[index]
				if type(each[1]) == "string" then
					return { title = each[1], isHeader = true }
				end
				return { questID = each[1], isHeader = false, level = each[2] }
			end
			C_QuestLog.GetLogIndexForQuestID = function(questID)
				for index, each in ipairs(entries) do
					if each[1] == questID then
						return index
					end
				end
			end
			Update()
			local function Shown()
				local list = {}
				for _, item in ipairs(tracker.rows) do
					local entry = item.entry
					if entry.kind == "zone" then
						table.insert(list, entry.label)
					elseif entry.kind == "quest" then
						table.insert(list, entry.id)
					end
				end
				return table.concat(list, ",")
			end
			t.equal(Shown(), "Stranglethorn Vale,1,2,Elsewhere,3,4", "Stranglethorn's two together; the rest Elsewhere")
			local zone
			for _, item in ipairs(tracker.rows) do
				if item.entry.kind == "zone" and item.entry.label == "Stranglethorn Vale" then
					zone = item.row
				end
			end
			t.ok(zone.text:GetText():find("2 · 37-42", 1, true), "how many, their levels: " .. zone.text:GetText())
			local _, entry = Row(4)
			t.ok(entry.summary:find("Tanaris", 1, true), "Elsewhere: each with its zone")
			-- A zone with more: first.
			titles[5], titles[6] = "Fifth", "Sixth"
			entries = { { "Stranglethorn Vale" }, { 1, 37 }, { 2, 42 }, { "Desolace" }, { 3, 35 }, { 6, 34 }, { 5, 30 },
				{ "Tanaris" }, { 4, 44 } }
			Update()
			t.equal(Shown(), "Desolace,3,6,5,Stranglethorn Vale,1,2,Elsewhere,4", "the most quests first: " .. Shown())
			-- A click folds a zone.
			for _, item in ipairs(tracker.rows) do
				if item.entry.kind == "zone" and item.entry.label == "Stranglethorn Vale" then
					item.row.scripts.OnClick(item.row)
				end
			end
			t.ok(not Shown():find("1,2", 1, true), "folded: " .. Shown())
			-- Section's "+N more" counts quests, not subtitles; off: as before.
			ns:SetSetting("questTrackerGroupZones", false)
			t.ok(not Shown():find("Elsewhere", 1, true), "off: no subtitles: " .. Shown())
			ns:SetSetting("questTrackerGroupZones", true)
			NraKitDB.questTrackerData.folded["zone:Stranglethorn Vale"] = nil
			NraKitDB.questTrackerData.folded["zone:Desolace"] = nil
			C_QuestLog.GetNumQuestLogEntries, C_QuestLog.GetInfo, C_QuestLog.GetLogIndexForQuestID = getNum, getInfo, getIndex
			titles[5], titles[6] = nil, nil
			ns:SetSetting("questTrackerShow", "tracked")
			Update()
		end)

		t.test("the cog's Focus: any sections in focus (Now and Professions), each a checkbox", function()
			local function Focus()
				local root = wow.newMenu()
				tracker.QuickMenu(root)
				return wow.menuEntry(root.entries, "Focus").entries
			end
			wow.menuEntry(Focus(), "Now Only").onClick()
			local entry = wow.menuEntry(Focus(), "Professions")
			t.equal(entry.kind or entry.type or "checkbox", "checkbox", "a checkbox per section")
			t.ok(not entry.isSelected(), "Now Only: Professions out of focus")
			entry.onClick()
			t.ok(not ns:GetOption("questTrackerFadeRecipes"), "Professions in focus")
			t.ok(ns:GetOption("questTrackerFadeZone") and ns:GetOption("questTrackerFadeQuests"), "the others as they were")
			t.ok(not ns:GetOption("questTrackerFadeNow"), "Now in focus")
			t.ok(wow.menuEntry(Focus(), "Professions").isSelected(), "ticked")
			t.ok(not wow.menuEntry(Focus(), "Now Only").isSelected(), "no longer the preset")
			wow.menuEntry(Focus(), "Everything").onClick()
		end)

		t.test("right-click a quest: Add to Now (on top, with a pin), Remove from Now", function()
			local quest
			for _, item in ipairs(tracker.rows) do
				if item.entry.kind == "quest" and item.entry.section ~= "now" and not quest then
					quest = item.entry
				end
			end
			t.ok(quest, "a quest outside Now")
			local root = wow.newMenu()
			tracker.QuestMenu(root, quest)
			t.ok(not wow.menuEntry(root.entries, "Remove from Now"), "not in Now: nothing to remove")
			wow.menuEntry(root.entries, "Add to Now").onClick()
			local row, entry = Row(quest.id)
			t.equal(entry.section, "now", "in Now")
			local first
			for _, item in ipairs(tracker.rows) do
				if item.entry.kind == "quest" and not first then
					first = item.entry.id
				end
			end
			t.equal(first, quest.id, "on top")
			t.ok(row.title:GetText():find("Waypoint-MapPin", 1, true), "a pin before its title: " .. row.title:GetText())
			root = wow.newMenu()
			tracker.QuestMenu(root, entry)
			t.ok(not wow.menuEntry(root.entries, "Add to Now"), "in Now: no Add")
			wow.menuEntry(root.entries, "Remove from Now").onClick()
			_, entry = Row(quest.id)
			t.ok(entry.section ~= "now", "out of Now again")
		end)

		-- Regression: a timed quest (Forever: quest 212) showed no time: the game's timer is in its
		-- tracker, which this one hides.
		t.test("a timed quest: its time left in place of its progress, every second (orange, then red), objectives on lines", function()
			ns:SetSetting("questTrackerShow", "tracked")
			watched = { 1, 2, 3 }
			local accepted = GetTime() - 300 -- (15 minutes, 5 gone)
			C_QuestLog.GetTimeAllowed = function(questID)
				if questID == 2 then
					return 900, GetTime() - accepted
				end
			end
			Update()
			local row, entry = Row(2)
			t.ok(entry.timerEnds, "timed")
			t.ok(row.progress:GetText():find("10:00", 1, true), "10 minutes left: " .. row.progress:GetText())
			t.ok(entry.expanded and Shown("0/5 Wolf Meat"), "its objectives on lines")
			t.ok(not Row(1).progress:GetText():find(":", 1, true), "an untimed one: its progress")
			local list = tracker.frame
			wow.advance(6 * 60)
			list.scripts.OnUpdate(list, 1)
			row = Row(2)
			t.ok(row.progress:GetText():find("ff9933", 1, true) and row.progress:GetText():find("4:00", 1, true),
				"the last 5 minutes: orange: " .. row.progress:GetText())
			wow.advance(3 * 60 + 30)
			ns.questTracker.TimerStep()
			t.ok(Row(2).progress:GetText():find("ff4444", 1, true) and Row(2).progress:GetText():find("0:30", 1, true),
				"the last minute: red: " .. Row(2).progress:GetText())
			t.equal(tracker.TimeLeft(GetTime() + 3725), "|cffffffff1:02:05|r", "an hour or more")
			C_QuestLog.GetTimeAllowed = nil
			Update()
			t.equal(Row(2) and select(2, Row(2)).timerEnds, nil, "no longer timed")
		end)

		t.test("a timed quest stays in Now while its time runs (untracked too), then goes back", function()
			ns:SetSetting("questTrackerShow", "tracked")
			watched = { 1, 2, 3 }
			wow.advance(31 * 60)
			Update()
			tracker.frame.presence = 0
			t.ok(not Titles():find("^Now"), "nothing in Now: " .. Titles())
			local accepted = GetTime()
			local timed = { [3] = true, [4] = true }
			C_QuestLog.GetTimeAllowed = function(questID)
				if timed[questID] then
					return 45 * 60, GetTime() - accepted
				end
			end
			Update()
			t.ok(Titles():find("^Now,3,4,"), "timed: in Now, the untracked one too: " .. Titles())
			local _, entry = Row(3)
			t.equal(entry.held, "timer", "for its time")
			local root = wow.newMenu()
			tracker.QuestMenu(root, entry)
			t.ok(not wow.menuEntry(root.entries, "Remove from Now"), "no Remove from Now while it holds")
			wow.advance(30 * 60)
			Update()
			t.ok(Titles():find("^Now,3,4,"), "30 minutes on: still in Now: " .. Titles())
			ns:SetSetting("questTrackerTimedNow", false)
			Update()
			t.ok(not Titles():find("^Now") and not Row(4), "the setting off: back where they were: " .. Titles())
			ns:SetSetting("questTrackerTimedNow", true)
			wow.advance(16 * 60)
			Update()
			t.ok(not Titles():find("^Now") and not Row(4), "time up: back where they were: " .. Titles())
			C_QuestLog.GetTimeAllowed = nil
			Update()
		end)

		t.test("your waypoint in Now while it is (untracked or finished too); back where it was after", function()
			ns:SetSetting("questTrackerShow", "tracked")
			watched = { 1, 2, 3 }
			wow.advance(31 * 60)
			Update()
			tracker.frame.presence = 0
			local function Waypoint(questID)
				superTracked = questID
				wow.fire("SUPER_TRACKING_CHANGED")
				Update()
			end
			t.equal(Row(4), nil, "4: not tracked, not shown")
			Waypoint(4)
			t.ok(Titles():find("^Now,4,"), "your waypoint: in Now, untracked too: " .. Titles())
			local _, entry = Row(4)
			t.equal(entry.held, "waypoint", "in Now for being your waypoint")
			local root = wow.newMenu()
			tracker.QuestMenu(root, entry)
			t.ok(wow.menuEntry(root.entries, "Add to Now") and not wow.menuEntry(root.entries, "Remove from Now"),
				"its menu: Add to Now (to keep it there)")
			Waypoint(0)
			t.equal(Row(4), nil, "no longer your waypoint: gone again")
			finished[3] = true -- (finished a while ago)
			Update()
			wow.advance(31 * 60)
			Update()
			t.ok(not Titles():find("^Now"), "finished, out of Now: " .. Titles())
			Waypoint(3)
			t.ok(Titles():find("^Now,3,"), "a finished one too: " .. Titles())
			Waypoint(0)
			t.ok(not Titles():find("^Now"), "back where it was: " .. Titles())
			finished[3] = nil
			Update()
			wow.advance(31 * 60)
			Update()
			ns:SetSetting("questTrackerWaypointNow", false)
			Waypoint(4)
			t.equal(Row(4), nil, "the setting off: not in Now")
			ns:SetSetting("questTrackerWaypointNow", true)
			Waypoint(0)
		end)

		t.test("a quest in Now for its progress: being your waypoint for a while doesn't restart its time there", function()
			local saved = objectives[1][1][1]
			wow.advance(5)
			objectives[1][1][1] = saved + 1
			Update()
			Update()
			t.ok(Titles():find("^Now,1,"), "progressed: in Now: " .. Titles())
			wow.advance(5 * 60)
			superTracked = 1
			Update()
			local _, entry = Row(1)
			t.ok(Titles():find("^Now,1,") and not entry.held, "your waypoint as well: in Now for its progress")
			local root = wow.newMenu()
			tracker.QuestMenu(root, entry)
			t.ok(wow.menuEntry(root.entries, "Remove from Now"), "so Remove from Now")
			wow.advance(3 * 60)
			superTracked = 0
			Update()
			t.ok(Titles():find("^Now,1,"), "no longer your waypoint: still in Now (8 minutes in)")
			wow.advance(3 * 60)
			Update()
			t.ok(not Titles():find("^Now"), "out at its 10 minutes, as if never your waypoint: " .. Titles())
			objectives[1][1][1] = saved
		end)

		-- Regression (quest 1206): grey here, green on the map. Forever's colour by level greys
		-- quests the game calls Easy: the game's answer for the quest wins.
		t.test("a quest's colour: the game's difficulty for it, not a guess from its level", function()
			ns:SetSetting("questTrackerShow", "tracked")
			local GREY, GREEN = { r = 0.5, g = 0.5, b = 0.5 }, { r = 0.25, g = 0.75, b = 0.25 }
			GetQuestDifficultyColor = function()
				return GREY -- (by level alone: trivial)
			end
			local saved = C_PlayerInfo
			C_PlayerInfo = { GetContentDifficultyQuestForPlayer = function(questID)
				return questID == 1 and "easy" or "trivial"
			end }
			GetDifficultyColor = function(difficulty)
				return difficulty == "easy" and GREEN or GREY
			end
			wow.advance(31 * 60)
			Update()
			local r, g = Row(1).title:GetTextColor()
			t.equal(r .. "," .. g, "0.25,0.75", "the game says Easy: green")
			r = Row(2).title:GetTextColor()
			t.ok(r ~= 0.25, "the game says Trivial: grey (lifted to read)")
			C_PlayerInfo = { GetContentDifficultyQuestForPlayer = function() end }
			Update()
			r = Row(1).title:GetTextColor()
			t.ok(r ~= 0.25, "no answer from the game: by its level")
			C_PlayerInfo, GetDifficultyColor, GetQuestDifficultyColor = saved, nil, nil
			Update()
		end)

		t.test("turned off: gone, and the game's tracker back", function()
			ns:SetSetting("questTracker", false)
			t.ok(not NraKitQuestTracker:IsShown(), "gone")
			t.ok(game:IsShown() and game:GetAlpha() == 1, "the game's tracker back")
			t.noErrors()
		end)
	end,
}
