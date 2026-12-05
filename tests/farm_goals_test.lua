-- Farm Goals: the goals window form, counting, completion, sounds and editing.

local SILK = 4306
local SILK_LINK = "|cffffffff|Hitem:4306::::::::30:::::|h[Silk Cloth]|h|r"

local function Goals(ns)
	return ns.goals.GetData().goals
end

local function Newest(ns)
	local goals = Goals(ns)
	return goals[#goals]
end

local function ClearGoals(ns)
	for _, goal in ipairs(Goals(ns)) do
		goal.completed = nil
	end
	while #Goals(ns) > 0 do
		ns.goals.RemoveGoal(Goals(ns)[1].id)
	end
end

-- The tracker's goal rows or tiles that are showing.
local function TrackedWidgets(wow)
	return wow.findAll(function(frame)
		return frame.shown and type(rawget(frame, "goal")) == "table" and rawget(frame, "flash") ~= nil
	end)
end

local function Played(wow, id)
	for _, played in ipairs(wow.played) do
		if played == id then
			return true
		end
	end
	return false
end

return {
	enable = { "farmGoals", "inventoryTracker", "wowheadLink" },
	run = function(t, ns, wow)
		t.test("goal data doesn't overwrite the module setting", function()
			ns.goals.GetData()
			t.equal(NraKitDB.farmGoals, true, "farmGoals setting")
			t.equal(type(NraKitDB.farmGoalsData), "table", "goal data table")
		end)

		t.test("opens on New goal when there are none, and Create waits for an item", function()
			ns:OpenGoalsWindow()
			local ok, why = wow.click("Create Goal")
			t.equal(ok, false, "Create clicked")
			t.equal(why, "disabled", "Create button state")
		end)

		t.test("item goal from the form, starting from bags and bank", function()
			wow.data.items[SILK].bags, wow.data.items[SILK].bank = 40, 10
			ns:OpenGoalsWindow("new")
			wow.click("Item")
			wow.dropItem(SILK)
			wow.type(wow.amountBox(), "100")
			t.ok(wow.tick("Bags"), "ticked Bags")
			t.ok(wow.tick("Bank"), "ticked Bank")
			t.ok(wow.click("Create Goal"), "clicked Create goal")
			local goal = Newest(ns)
			t.equal(goal.type, "item", "type")
			t.equal(goal.itemID, SILK, "item")
			t.equal(goal.target, 100, "target")
			t.equal(goal.start, 50, "starting count (bags + bank)")
		end)

		t.test("looting counts, crafting doesn't unless turned on", function()
			local goal = Newest(ns)
			wow.fire("CHAT_MSG_LOOT", "You receive loot: " .. SILK_LINK .. "x3.")
			wow.fire("CHAT_MSG_LOOT", "You receive loot: " .. SILK_LINK .. ".")
			t.equal(goal.gained, 4, "after looting 3 + 1")
			wow.fire("CHAT_MSG_LOOT", "You create: " .. SILK_LINK .. "x2.")
			t.equal(goal.gained, 4, "crafted ignored by default")
			ns:SetSetting("farmGoalsCountCrafted", true)
			wow.fire("CHAT_MSG_LOOT", "You create: " .. SILK_LINK .. "x2.")
			t.equal(goal.gained, 6, "crafted counted when turned on")
			ns:SetSetting("farmGoalsCountCrafted", false)
			local _, text = ns.goals.GetProgress(goal)
			t.equal(text, "56 / 100", "progress text")
		end)

		t.test("edit keeps progress when only the target changes", function()
			local goal = Newest(ns)
			ns:OpenGoalsWindow("edit", goal.id)
			wow.type(wow.amountBox(), "200")
			t.ok(wow.click("Save Changes"), "clicked Save changes")
			t.equal(goal.target, 200, "new target")
			t.equal(goal.gained, 6, "progress kept")
			t.equal(goal.start, 50, "starting count kept")
		end)

		t.test("edit refuses an empty target", function()
			local goal = Newest(ns)
			ns:OpenGoalsWindow("edit", goal.id)
			wow.type(wow.amountBox(), "")
			local ok, why = wow.click("Save Changes")
			t.equal(why, "disabled", "Save with no amount")
			t.equal(goal.target, 200, "target unchanged")
			wow.click("Cancel")
		end)

		t.test("edit to another item starts progress over", function()
			wow.data.items[2589] = { name = "Linen Cloth", bags = 0, bank = 0 }
			local goal = Newest(ns)
			ns:OpenGoalsWindow("edit", goal.id)
			wow.dropItem(2589)
			t.ok(wow.click("Save Changes"), "clicked Save changes")
			t.equal(goal.itemID, 2589, "item changed")
			t.equal(goal.gained, 0, "progress reset")
			t.equal(goal.start, 0, "starting count reset")
		end)

		t.test("finishing plays the goal's own sound and moves to history", function()
			ClearGoals(ns)
			wow.played = {}
			local goal = ns.goals.AddGoal({ type = "item", itemID = SILK, target = 2, sounds = { complete = "kit:MAP_PING" } })
			wow.fire("CHAT_MSG_LOOT", "You receive loot: " .. SILK_LINK .. "x2.")
			t.ok(goal.completed, "completed")
			t.ok(Played(wow, SOUNDKIT.MAP_PING), "own sound played")
			t.ok(not Played(wow, SOUNDKIT.UI_WORLDQUEST_COMPLETE), "default fanfare not played")
			local before = #ns.goals.GetData().history
			ns.goals.RemoveGoal(goal.id)
			t.equal(#ns.goals.GetData().history, before + 1, "history entries")
		end)

		t.test("default finish sound follows the setting, and None silences a goal", function()
			wow.played = {}
			local goal = ns.goals.AddGoal({ type = "item", itemID = SILK, target = 1 })
			wow.fire("CHAT_MSG_LOOT", "You receive loot: " .. SILK_LINK .. ".")
			t.ok(Played(wow, SOUNDKIT.UI_WORLDQUEST_COMPLETE), "default fanfare (World quest complete)")
			ns.goals.RemoveGoal(goal.id)
			wow.played = {}
			goal = ns.goals.AddGoal({ type = "item", itemID = SILK, target = 1, sounds = { complete = "none" } })
			wow.fire("CHAT_MSG_LOOT", "You receive loot: " .. SILK_LINK .. ".")
			t.ok(goal.completed, "completed")
			t.equal(#wow.played, 0, "sounds played")
			ns.goals.RemoveGoal(goal.id)
		end)

		t.test("milestone sound and message are off by default", function()
			t.equal(NraKitDB.farmGoalsMilestoneSound, false, "milestone sound")
			t.equal(NraKitDB.farmGoalsMilestoneMessage, false, "milestone message")
			wow.played = {}
			local goal = ns.goals.AddGoal({ type = "item", itemID = SILK, target = 100 })
			wow.fire("CHAT_MSG_LOOT", "You receive loot: " .. SILK_LINK .. "x30.")
			t.equal(goal.milestone, 1, "passed 25%")
			t.ok(not Played(wow, SOUNDKIT.UI_QUEST_ROLLING_FORWARD_01), "no chime")
			t.equal(#wow.findAll(function(frame)
				return frame.text == "Silk Cloth  ·  25%"
			end), 0, "no message")
			ns.goals.RemoveGoal(goal.id)
		end)

		t.test("milestones chime once each, not for ones already passed", function()
			ns:SetSetting("farmGoalsMilestoneSound", true)
			wow.played = {}
			local goal = ns.goals.AddGoal({ type = "item", itemID = SILK, target = 100, start = 30 })
			t.equal(goal.milestone, 1, "starts past 25%")
			wow.fire("CHAT_MSG_LOOT", "You receive loot: " .. SILK_LINK .. "x25.")
			t.equal(goal.milestone, 2, "reached 50%")
			t.ok(Played(wow, SOUNDKIT.UI_QUEST_ROLLING_FORWARD_01), "milestone chime")
			ns.goals.RemoveGoal(goal.id)
			ns:SetSetting("farmGoalsMilestoneSound", false)
		end)

		t.test("reputation goal: reach a standing from the form", function()
			ClearGoals(ns)
			ns:OpenGoalsWindow("new")
			wow.click("Reputation")
			t.ok(wow.clickEntry("Timbermaw Hold"), "picked the faction")
			t.ok(wow.click("Revered"), "picked Revered")
			t.ok(wow.click("Create Goal"), "clicked Create goal")
			local goal = Newest(ns)
			t.equal(goal.type, "rep", "type")
			t.equal(goal.target, 7, "target standing")
			local _, text = ns.goals.GetProgress(goal)
			t.equal(text, "Friendly 1,000/6,000  to Revered", "progress text")
			wow.data.factions[1].currentStanding = 4500
			wow.fire("UPDATE_FACTION")
			t.equal(goal.gained, 500, "rep gained")
		end)

		t.test("skill goal to max follows gains", function()
			ns:OpenGoalsWindow("new")
			wow.click("Skill")
			t.ok(wow.clickEntry("Swords"), "picked Swords")
			t.ok(wow.click("Create Goal"), "clicked Create goal")
			local goal = Newest(ns)
			t.equal(goal.toMax, true, "to max")
			wow.data.skills[2].rank = 250
			wow.fire("SKILL_LINES_CHANGED")
			t.equal(goal.gained, 5, "skill points gained")
			local _, text = ns.goals.GetProgress(goal)
			t.equal(text, "250 / 300", "progress text")
		end)

		t.test("currency gain goal ignores spending", function()
			ns:OpenGoalsWindow("new")
			wow.click("Currency")
			t.ok(wow.clickEntry("Honor"), "picked Honor")
			wow.click("Gain an amount")
			wow.type(wow.amountBox(), "100")
			t.ok(wow.click("Create Goal"), "clicked Create goal")
			local goal = Newest(ns)
			t.equal(goal.mode, "gain", "mode")
			wow.data.currencies[1].quantity = 150
			wow.fire("CURRENCY_DISPLAY_UPDATE")
			wow.data.currencies[1].quantity = 20
			wow.fire("CURRENCY_DISPLAY_UPDATE")
			wow.data.currencies[1].quantity = 40
			wow.fire("CURRENCY_DISPLAY_UPDATE")
			t.equal(goal.gained, 50, "gained (30 + 20, spending ignored)")
		end)

		t.test("XP counts across a level up", function()
			local goal = ns.goals.AddGoal({ type = "xp", target = 5000 })
			wow.data.xp = 900
			wow.fire("PLAYER_XP_UPDATE")
			wow.data.level, wow.data.xp, wow.data.xpMax = 31, 200, 1200
			wow.fire("PLAYER_XP_UPDATE")
			-- 100 -> 900 (+800), the last 100 of the level, then 200 into the next one.
			t.equal(goal.gained, 1100, "XP gained")
		end)

		t.test("gold counts gains only", function()
			local goal = ns.goals.AddGoal({ type = "gold", target = 100000 })
			wow.data.money = 9000
			wow.fire("PLAYER_MONEY")
			wow.data.money = 2000
			wow.fire("PLAYER_MONEY")
			t.equal(goal.gained, 4000, "gained")
		end)

		t.test("shelving hides a goal from the tracker and stops counting", function()
			ClearGoals(ns)
			local kept = ns.goals.AddGoal({ type = "item", itemID = SILK, target = 1000 })
			local shelved = ns.goals.AddGoal({ type = "item", itemID = SILK, target = 2000 })
			ns.goals.SetShelved(shelved, true)
			t.ok(shelved.paused, "shelved goals are paused")
			wow.fire("CHAT_MSG_LOOT", "You receive loot: " .. SILK_LINK .. "x5.")
			t.equal(kept.gained, 5, "the other goal counts")
			t.equal(shelved.gained, 0, "the shelved goal doesn't")
			local shown = TrackedWidgets(wow)
			t.equal(#shown, 1, "goals in the tracker")
			t.equal(shown[1].goal, kept, "the unshelved one")
			ns:OpenGoalsWindow("active")
			t.ok(wow.click("Unshelve"), "Unshelve button in the goals window")
			t.ok(not shelved.shelved and not shelved.paused, "back and counting")
			t.equal(#TrackedWidgets(wow), 2, "both in the tracker again")
		end)

		t.test("all three tracker views show the goals", function()
			for _, view in ipairs({ "compact", "icons", "full" }) do
				ns.goals.SetView(view)
				t.equal(NraKitDB.farmGoalsView, view, "switched view")
				t.equal(#TrackedWidgets(wow), 2, view .. ": goals shown")
			end
		end)

		t.test("the icons view box is one icon per goal, three per row, then wraps", function()
			ClearGoals(ns)
			NraKitDB.farmGoalsView = "icons"
			local size, gap, pad = NraKitDB.farmGoalsIconSize, 6, 6
			ns.goals.AddGoal({ type = "xp", target = 1000 })
			t.equal(NraKitGoalsTracker:GetWidth(), pad * 2 + size, "one goal: one icon wide")
			t.ok(not NraKitGoalsTracker.header:IsShown(), "header hidden until hover")
			ns.goals.AddGoal({ type = "xp", target = 2000 })
			ns.goals.AddGoal({ type = "xp", target = 3000 })
			t.equal(NraKitGoalsTracker:GetWidth(), pad * 2 + 3 * size + 2 * gap, "three side by side")
			local oneRow = NraKitGoalsTracker:GetHeight()
			ns.goals.AddGoal({ type = "xp", target = 4000 })
			t.equal(NraKitGoalsTracker:GetWidth(), pad * 2 + 3 * size + 2 * gap, "a fourth wraps")
			t.ok(NraKitGoalsTracker:GetHeight() > oneRow, "second row")
			-- Hover shows the header; it lingers after the mouse leaves, then goes.
			local tracker = NraKitGoalsTracker
			wow.now = 1000
			tracker.mouseOver = true
			tracker.scripts.OnUpdate(tracker)
			t.ok(tracker.header:IsShown(), "shown on hover")
			tracker.mouseOver = false
			wow.now = 1000.5
			tracker.scripts.OnUpdate(tracker)
			t.ok(tracker.header:IsShown(), "still there a moment later")
			wow.now = 1004
			tracker.scripts.OnUpdate(tracker)
			t.ok(not tracker.header:IsShown(), "gone after lingering and fading")
			NraKitDB.farmGoalsView = "full"
			ns.goals.Update()
			t.ok(NraKitGoalsTracker.header:IsShown(), "header back in the full view")
		end)

		t.test("tracker settings opens the settings window on Farm Goals, expanded", function()
			ns:OpenSettings("farm goals", "farmGoals")
			t.ok(NraKitOptionsFrame:IsShown(), "settings shown")
			local soundRows = wow.findAll(function(frame)
				return frame.shown and rawget(frame, "optionKey") == "farmGoalsCompleteSoundChoice"
			end)
			t.equal(#soundRows, 1, "Farm Goals options are open")
		end)

		t.test("the icons view shows short amounts", function()
			ClearGoals(ns)
			NraKitDB.farmGoalsView = "icons"
			ns.goals.AddGoal({ type = "item", itemID = SILK, target = 4000, start = 1500 })
			local tile = TrackedWidgets(wow)[1]
			t.equal(tile.count.text, "1.5k", "count under the icon")
			NraKitDB.farmGoalsView = "full"
		end)

		t.test("go again: the run goes to the history and the goal starts over", function()
			ClearGoals(ns)
			local goal = ns.goals.AddGoal({ type = "item", itemID = SILK, target = 3 })
			wow.fire("CHAT_MSG_LOOT", "You receive loot: " .. SILK_LINK .. "x3.")
			t.ok(goal.completed, "finished")
			t.equal(ns.goals.GoAgainAmount(goal), "3 Silk Cloth", "menu label amount")
			local before = #ns.goals.GetData().history
			ns:OpenGoalsWindow("active")
			t.ok(wow.click("Go again"), "Go again button")
			t.equal(#ns.goals.GetData().history, before + 1, "run recorded")
			t.equal(ns.goals.GetData().history[1].goal, nil, "a run record isn't restorable")
			t.ok(not goal.completed, "running again")
			t.equal(goal.gained, 0, "from zero")
			wow.fire("CHAT_MSG_LOOT", "You receive loot: " .. SILK_LINK .. ".")
			t.equal(goal.gained, 1, "counting again")
		end)

		t.test("a finished reach goal offers a new target instead", function()
			ClearGoals(ns)
			wow.data.level = 31
			local goal = ns.goals.AddGoal({ type = "level", target = 31 })
			t.ok(goal.completed, "already reached")
			t.ok(not ns.goals.CanGoAgain(goal), "can't go again")
			ns:OpenGoalsWindow("active")
			t.ok(wow.click("New target"), "New target button")
			wow.type(wow.amountBox(), "35")
			t.ok(wow.click("Save Changes"), "saved")
			t.equal(goal.target, 35, "new target")
			t.ok(not goal.completed, "running again")
		end)

		t.test("a finished goal glows until you hover it, and a click clears it", function()
			ClearGoals(ns)
			NraKitDB.farmGoalsView = "full"
			local goal = ns.goals.AddGoal({ type = "item", itemID = SILK, target = 1 })
			wow.fire("CHAT_MSG_LOOT", "You receive loot: " .. SILK_LINK .. ".")
			local row = TrackedWidgets(wow)[1]
			row.scripts.OnUpdate(row)
			t.ok(row.glow.shown, "glowing")
			row.scripts.OnEnter(row)
			row.scripts.OnUpdate(row)
			t.ok(not row.glow.shown, "glow stops once seen")
			row.scripts.OnClick(row, "LeftButton")
			t.equal(#Goals(ns), 0, "cleared")
			local entry = ns.goals.GetData().history[1]
			t.ok(entry.goal ~= nil, "restorable")
			ns:OpenGoalsWindow("history")
			t.ok(wow.click("Restore"), "Restore button")
			t.equal(#Goals(ns), 1, "back")
			t.ok(Goals(ns)[1].completed, "still finished")
		end)

		-- Lets every message on screen (and waiting) run out: up to three show at once.
		local function ClearToasts()
			for _ = 1, 20 do
				if not ns.toast.IsShowing() then
					return
				end
				wow.advance(30)
			end
		end

		t.test("a goal finished in combat is shown again after the fight", function()
			ClearGoals(ns)
			ClearToasts()
			wow.data.inCombat = true
			ns.goals.AddGoal({ type = "item", itemID = SILK, target = 1 })
			wow.fire("CHAT_MSG_LOOT", "You receive loot: " .. SILK_LINK .. ".")
			wow.data.inCombat = false
			wow.fire("PLAYER_REGEN_ENABLED")
			local found = wow.findAll(function(frame)
				return frame.text == "while you were fighting"
			end)
			t.equal(#found, 1, "replayed message")
		end)

		t.test("a money goal from the form takes silver, and edits back to the same text", function()
			ClearGoals(ns)
			ns:OpenGoalsWindow("new")
			wow.click("Gold")
			wow.type(wow.amountBox(), "1g 50s")
			t.ok(wow.click("Create Goal"), "clicked Create goal")
			local goal = Newest(ns)
			t.equal(goal.target, 15000, "copper")
			ns:OpenGoalsWindow("edit", goal.id)
			t.equal(wow.amountBox().text, "1g 50s", "edit shows the amount")
			t.ok(wow.click("Save Changes"), "saves unchanged")
			t.equal(goal.target, 15000, "still the same")
		end)

		t.test("a gold goal counting your bank alt's gold too: live total, freshness, the form", function()
			ClearGoals(ns)
			local me = ns:PlayerName()
			local realm = ns.inventory.GetRealm()
			NraKitDB.inventory[realm]["Bank Alt"] = { class = "MAGE", money = 270000, seen = { money = time() - 7200 } }
			NraKitDB.inventory[realm]["Old Twink"] = { class = "ROGUE", money = 30000, seen = { money = time() - 9 * 86400 } }
			wow.data.money = 600000
			wow.fire("PLAYER_MONEY")
			local goal = ns.goals.AddGoal({ type = "gold", target = 1000000, characters = { me, "Bank Alt" } })
			local fraction, text = ns.goals.GetProgress(goal)
			t.equal(text, "87g / 100g", "your 60g and the bank alt's 27g")
			t.ok((ns.goals.Describe(goal)):find("+1", 1, true), "it says it counts another character")

			-- Gold sent from you to the bank alt: the total stays.
			wow.data.money = 500000
			NraKitDB.inventory[realm]["Bank Alt"].money = 370000
			wow.fire("PLAYER_MONEY")
			_, text = ns.goals.GetProgress(goal)
			t.equal(text, "87g / 100g", "moving gold between them changes nothing")
			-- Spending lowers it.
			wow.data.money = 400000
			wow.fire("PLAYER_MONEY")
			_, text = ns.goals.GetProgress(goal)
			t.equal(text, "77g / 100g", "spending lowers it")

			-- The bank alt sold things (saved when it was on); logging in on the main finishes it.
			NraKitDB.inventory[realm]["Bank Alt"].money = 700000
			ns.modules.farmGoals:OnEnabledChanged(true)
			t.ok(goal.completed, "done: 40g + 70g")

			-- Regression: a finished goal kept what you had at that moment ("110g / 100g") while you
			-- had more by then: it shows its target, done; its tooltip, then and now.
			_, text = ns.goals.GetProgress(goal)
			t.equal(text, "100g / 100g", "done: its target, reached")
			t.equal(goal.reached, "110g", "what you had then, kept")
			wow.data.money = 640000
			wow.fire("PLAYER_MONEY")
			_, text = ns.goals.GetProgress(goal)
			t.equal(text, "100g / 100g", "more gold: still its target")
			local lines = {}
			local saved = GameTooltip.AddDoubleLine
			rawset(GameTooltip, "AddDoubleLine", function(_, left, right)
				lines[left] = right
			end)
			for _, widget in ipairs(TrackedWidgets(wow)) do
				if rawget(widget, "goal") == goal then
					widget.scripts.OnEnter(widget)
				end
			end
			rawset(GameTooltip, "AddDoubleLine", saved)
			t.ok(lines.Reached and lines.Reached:find("(110g)", 1, true), "hover: reached, with what you had: " .. tostring(lines.Reached))
			t.equal(lines["You have now"], "134g", "and what you have now (64g + the alt's 70g)")
			wow.data.money = 400000
			wow.fire("PLAYER_MONEY")

			-- The form: a tick per character, with their gold and how fresh it is; the total.
			ClearGoals(ns)
			ns:OpenGoalsWindow("new")
			wow.click("Gold")
			wow.type(wow.amountBox(), "300")
			local function Row(name)
				return wow.findAll(function(frame)
					return rawget(frame, "characterName") == name and wow.visible(frame)
				end)[1]
			end
			t.ok(Row(me) and Row("Bank Alt") and Row("Old Twink"), "you and your other characters")
			t.equal(rawget(rawget(Row("Bank Alt"), "whenText"), "text"), "2h ago", "how fresh")
			t.equal(rawget(Row(me), "checked"), true, "you, to start")
			Row("Bank Alt"):SetChecked(true)
			Row("Bank Alt").scripts.OnClick(Row("Bank Alt"))
			t.ok(wow.findAll(function(frame)
				return type(frame.text) == "string" and frame.text:find("Total now", 1, true) and frame.text:find("110g", 1, true)
			end)[1], "the total shows at once: 40g + 70g")
			t.ok(wow.click("Create Goal"), "Create")
			local made = Newest(ns)
			t.equal(table.concat(made.characters, ","), me .. ",Bank Alt", "counting both")
			NraKitGoalsFrame:Hide()
			NraKitDB.inventory[realm]["Bank Alt"], NraKitDB.inventory[realm]["Old Twink"] = nil, nil
		end)

		t.test("Edit a gold goal right after an item goal: its target is there, Save works at once", function()
			ClearGoals(ns)
			local realm = ns.inventory.GetRealm()
			NraKitDB.inventory[realm]["Banker Nra"] = { class = "MAGE", money = 270000, seen = { money = time() } }
			ns:OpenGoalsWindow("new")
			wow.click("Item") -- the amount box: numbers only
			local goal = ns.goals.AddGoal({ type = "gold", target = 3000000 })
			ns:OpenGoalsWindow("edit", goal.id)
			t.equal(wow.amountBox().text, "300g", "the target, as money")
			local row = wow.findAll(function(frame)
				return rawget(frame, "characterName") == "Banker Nra" and wow.visible(frame)
			end)[1]
			row:SetChecked(true)
			row.scripts.OnClick(row)
			t.ok(wow.click("Save Changes"), "Save Changes, without typing the target again")
			t.equal(goal.target, 3000000, "same target")
			t.equal(#goal.characters, 2, "and the bank alt counted")
			NraKitGoalsFrame:Hide()
			NraKitDB.inventory[realm]["Banker Nra"] = nil
		end)

		t.test("a 1g goal counts up in silver and copper", function()
			ClearGoals(ns)
			wow.data.money = 0
			wow.fire("PLAYER_MONEY")
			local goal = ns.goals.AddGoal({ type = "gold", target = 10000 })
			wow.data.money = 4520
			wow.fire("PLAYER_MONEY")
			local fraction, text = ns.goals.GetProgress(goal)
			t.equal(text, "45s 20c / 1g", "progress text")
			t.ok(math.abs(fraction - 0.452) < 0.0001, "bar at 45.2%")
			NraKitDB.farmGoalsView = "icons"
			ns.goals.Update()
			t.equal(TrackedWidgets(wow)[1].count.text, "45s", "icon amount")
			NraKitDB.farmGoalsView = "full"
		end)

		t.test("the milestone message shows when turned on", function()
			ClearGoals(ns)
			ClearToasts() -- let earlier finish messages fade
			ns:SetSetting("farmGoalsMilestoneMessage", true)
			local goal = ns.goals.AddGoal({ type = "item", itemID = SILK, target = 100 })
			wow.fire("CHAT_MSG_LOOT", "You receive loot: " .. SILK_LINK .. "x55.")
			t.equal(#wow.findAll(function(frame)
				return frame.text == "Silk Cloth  ·  50%"
			end), 1, "message for 50%")
			t.equal(ns.goals.ProgressWithPercent(goal), "55 / 100  (55%)", "tooltip progress with percent")
			ns:SetSetting("farmGoalsMilestoneMessage", false)
		end)

		t.test("progress bars have milestone markers", function()
			for _, widget in ipairs(TrackedWidgets(wow)) do
				t.equal(#widget.track.ticks, 3, "markers at 25/50/75%")
			end
		end)

		t.test("money parsing", function()
			local parse = ns.goals.ParseMoney
			t.equal(parse("100"), 1000000, "plain number is gold")
			t.equal(parse("50s"), 5000, "silver")
			t.equal(parse("1,234g"), 12340000, "thousands separator")
			t.equal(parse("75c"), 75, "copper")
			t.equal(parse("1g 50x"), nil, "junk")
			t.equal(parse(""), nil, "empty")
		end)

		t.test("active and history pages render", function()
			ns:OpenGoalsWindow("active")
			ns:OpenGoalsWindow("history")
		end)

		t.test("automatic icons follow what the goal tracks", function()
			local function Icon(goal)
				return tostring(select(2, ns.goals.Describe(goal)))
			end
			t.ok(Icon({ type = "skill", key = 43 }):find("INV_Sword_04"), "Swords: a sword")
			t.ok(Icon({ type = "skill", key = 186 }):find("Trade_Mining"), "Mining: a pick")
			t.ok(Icon({ type = "skill", key = 99999 }):find("WeaponMastery"), "unknown skill: the general icon")
			t.ok(Icon({ type = "level", target = 40 }):find("Level_40$"), "level 40")
			t.ok(Icon({ type = "level", target = 65 }):find("Level_60$"), "above 60")
			t.ok(Icon({ type = "level", target = 7 }):find("Level_10$"), "below 10")
			t.ok(Icon({ type = "gold", target = 5000 }):find("Coin_03$"), "silver under 1g")
			t.ok(Icon({ type = "gold", target = 5000000 }):find("Coin_02$"), "a pile from 100g")
			t.ok(Icon({ type = "rep", key = 576 }):find("Timbermaw"), "Timbermaw Hold")
			t.equal(ns.goals.AutoIcon({ type = "item" }), 134400, "no item yet: question mark")
		end)

		-- Finds the goals form's icon button and the picker's cell showing an icon.
		local function IconButton()
			return wow.findAll(function(frame)
				return rawget(frame, "autoIcon") ~= nil and wow.visible(frame)
			end)[1]
		end
		local function IconCell(icon)
			return wow.findAll(function(frame)
				return rawget(frame, "iconValue") == icon and wow.visible(frame)
			end)[1]
		end

		t.test("pick a custom icon for a goal, and go back to automatic", function()
			GetMacroIcons = function(list)
				table.insert(list, 111)
				table.insert(list, 222)
			end
			GetMacroItemIcons = function(list)
				table.insert(list, 222) -- repeats are shown once
				table.insert(list, "INV_Misc_Bag_08")
			end
			local goal = ns.goals.AddGoal({ type = "level", target = 40 })
			ns:OpenGoalsWindow("edit", goal.id)
			local button = IconButton()
			t.ok(button, "icon button on the form")
			button.scripts.OnClick(button)
			t.ok(IconCell(222), "macro icons in the picker")
			t.ok(IconCell("Interface\\Icons\\INV_Misc_Bag_08"), "icon names get their path")
			IconCell(222).scripts.OnClick(IconCell(222))
			t.ok(wow.click("Save Changes"), "saved")
			t.equal(goal.icon, 222, "chosen icon saved")
			t.equal(select(2, ns.goals.Describe(goal)), 222, "shown everywhere the goal is")

			ns:OpenGoalsWindow("edit", goal.id)
			IconButton().scripts.OnClick(IconButton())
			t.ok(wow.click("Automatic  (follows what the goal tracks)"), "Automatic")
			t.ok(wow.click("Save Changes"), "saved")
			t.equal(goal.icon, nil, "automatic again")
			t.ok(tostring(select(2, ns.goals.Describe(goal))):find("Level_40$"), "automatic icon")
			ns.goals.RemoveGoal(goal.id)
		end)

		t.test("drop an item on the icon to use its icon; finished goals keep it in the history", function()
			ns:OpenGoalsWindow("new")
			wow.click("Level")
			wow.type(wow.amountBox(), "45")
			GetCursorInfo = function()
				return "item", SILK
			end
			IconButton().scripts.OnReceiveDrag(IconButton())
			GetCursorInfo = nil
			t.ok(wow.click("Create Goal"), "created")
			local goal = Newest(ns)
			t.equal(goal.icon, 132903, "the item's icon")
			goal.completed = time()
			ns.goals.RemoveGoal(goal.id)
			t.equal(ns.goals.GetData().history[1].icon, 132903, "history keeps the icon")
			t.noErrors()
		end)

		-- Copy Wowhead Link over a goal (the tracker, the goals window): its item, currency,
		-- faction or profession page; level, XP and gold goals have none.
		t.test("Ctrl+C over a goal: its Wowhead page", function()
			ClearGoals(ns)
			-- The link box's URL after Ctrl+C over frame (nil: no box this time).
			local function Copied(frame)
				for _, each in ipairs(wow.frames) do
					if rawget(each, "url") then
						each.url, each.shown = nil, false
					end
				end
				GetMouseFoci = function()
					return { frame }
				end
				NraKit_CopyWowheadLink()
				GetMouseFoci = nil
				for _, each in ipairs(wow.frames) do
					if rawget(each, "url") then
						return each.url
					end
				end
			end
			local function Widget(goal)
				for _, widget in ipairs(TrackedWidgets(wow)) do
					if widget.goal == goal then
						return widget
					end
				end
			end
			local item = ns.goals.AddGoal({ type = "item", itemID = SILK, target = 1000 })
			local rep = ns.goals.AddGoal({ type = "rep", key = 576, target = 7 })
			local level = ns.goals.AddGoal({ type = "level", target = 45 })
			ns.goals.SetView("full")
			t.equal(Copied(Widget(item)), "https://www.wowhead.com/forever/item=4306", "an item goal")
			t.equal(Copied(Widget(rep)), "https://www.wowhead.com/forever/faction=576", "a reputation goal")
			t.equal(Copied(Widget(level)), nil, "a level goal: nothing")
			ns:OpenGoalsWindow("active")
			local card = wow.findAll(function(frame)
				return frame.shown and rawget(frame, "wowheadID") == 576 and rawget(frame, "track") ~= nil
					and not rawget(frame, "goal")
			end)[1]
			t.ok(card, "the goals window's card says what it is")
			t.noErrors()
		end)
	end,
}
