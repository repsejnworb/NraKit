-- Lists on screen (ListFrame.lua): the Farm Goals tracker has the same options and behaviour as
-- the Reminders & To-Dos list: header on top or at the bottom (in every view), hidden until the
-- mouse is near, background opacity (one or apart) and on hover, overall opacity, a height past
-- which it scrolls, hide in combat (fading), and its older settings carried over.

return {
	enable = { "farmGoals", "reminders" },
	db = { farmGoalsLocked = true, farmGoalsScale = 120, farmGoalsHideInCombat = true,
		farmGoalsPosition = { point = "TOPLEFT", relativePoint = "CENTER", x = 300, y = 200 } },
	run = function(t, ns, wow)
		local function Goals()
			return ns.goals.GetData().goals
		end
		local function Add(count)
			for index = 1, count do
				ns.goals.AddGoal({ type = "xp", target = 1000 * index })
			end
		end
		local tracker

		t.test("both lists have the same options, in the same order and words", function()
			local function Suffixes(module, prefix)
				local list = {}
				for _, option in ipairs(module.options) do
					local suffix = option.key:match("^" .. prefix .. "(.+)$")
					if suffix then
						table.insert(list, suffix .. "=" .. option.name)
					end
				end
				return table.concat(list, ", ")
			end
			local goals = Suffixes(ns.modules.farmGoals, "farmGoalsList")
			-- (the Reminders list has a Width; Farm Goals has a width per view)
			local list = Suffixes(ns.modules.reminders, "remindersList"):gsub("Tags=Show tags, ", ""):gsub("Width=Width, ", "")
			t.equal(goals, list, "the same")
			t.ok(goals:find("Grow=Grow", 1, true) and goals:find("HideHeader=Hide the header", 1, true), goals)
		end)

		t.test("Farm Goals' old Lock, Scale, Hide in Combat and place carry over", function()
			t.equal(ns:GetOption("farmGoalsListLock"), true, "locked")
			t.equal(ns:GetValue("farmGoalsListScale"), 1.2, "120% is 1.2")
			t.equal(ns:GetOption("farmGoalsListHideInCombat"), true, "hidden in combat")
			t.equal(NraKitDB.farmGoalsLocked, nil, "the old keys are gone")
			Add(1)
			tracker = NraKitGoalsTracker
			t.ok(tracker and tracker:IsShown(), "the tracker")
			t.equal(NraKitDB.farmGoalsPosition, nil, "its old place moved over")
			t.equal(tracker:GetScale(), 1.2, "its size")
			ns:SetSetting("farmGoalsListLock", false)
		end)

		t.test("by default it looks as it did: one see-through box, no hover background", function()
			t.equal(rawget(tracker, "headerBg"):GetAlpha(), 0.75 / ns.UI.BG[4], "header 75%")
			t.equal(rawget(tracker, "itemsBg"):GetAlpha(), 0.75 / ns.UI.BG[4], "items 75%")
			ns:SetSetting("farmGoalsListBackgroundSplit", true)
			ns:SetSetting("farmGoalsListItemsBackground", 0)
			t.equal(rawget(tracker, "itemsBg"):GetAlpha(), 0, "items see-through, set apart")
			ns:SetSetting("farmGoalsListHoverBackground", 0.6)
			rawset(tracker, "IsMouseOver", function()
				return true
			end)
			tracker.scripts.OnUpdate(tracker, 0.2)
			t.equal(rawget(tracker, "itemsBg"):GetAlpha(), 0.6 / ns.UI.BG[4], "up on hover")
			rawset(tracker, "IsMouseOver", nil)
			ns:SetSetting("farmGoalsListAlpha", 0.5)
			t.equal(tracker:GetAlpha(), 0.5, "overall opacity")
			ns:SetSetting("farmGoalsListAlpha", 1)
			ns:SetSetting("farmGoalsListBackgroundSplit", false)
		end)

		t.test("grow up: the header at the bottom, held by its bottom-left, in every view", function()
			local header = rawget(tracker, "header")
			-- Where it is on screen (the stand-in has no layout).
			rawset(tracker, "GetLeft", function()
				return 1000
			end)
			rawset(tracker, "GetTop", function()
				return 700
			end)
			rawset(tracker, "GetBottom", function()
				return 400
			end)
			for _, view in ipairs({ "full", "compact", "icons" }) do
				ns.goals.SetView(view)
				local points = {}
				rawset(header, "SetPoint", function(_, where)
					table.insert(points, where)
				end)
				ns:SetSetting("farmGoalsListGrow", "up")
				t.equal(NraKitDB.farmGoalsTrackerPosition[1], "BOTTOMLEFT", view .. ": by its bottom-left")
				t.ok(points[1] == "BOTTOMLEFT" or points[1] == "TOPLEFT", view .. ": header placed at the bottom")
				t.equal(points[1], view == "icons" and "TOPLEFT" or "BOTTOMLEFT",
					view .. (view == "icons" and ": just under the tiles" or ": inside, at the bottom"))
				ns:SetSetting("farmGoalsListGrow", "down")
				rawset(header, "SetPoint", nil)
			end
			ns.goals.SetView("full")
		end)

		t.test("Hide the header: it shows while the mouse is near, lingers, then goes", function()
			local header = rawget(tracker, "header")
			ns:SetSetting("farmGoalsListHideHeader", true)
			t.ok(not header:IsShown(), "hidden")
			wow.now = 5000
			tracker.mouseOver = true
			tracker.scripts.OnUpdate(tracker)
			t.ok(header:IsShown(), "shown with the mouse near")
			tracker.mouseOver = false
			wow.now = 5004
			tracker.scripts.OnUpdate(tracker)
			t.ok(not header:IsShown(), "gone after lingering")
			NraKitDB.farmGoalsCollapsed = true
			ns.goals.Update()
			t.ok(header:IsShown(), "a collapsed tracker keeps its header")
			NraKitDB.farmGoalsCollapsed = nil
			ns:SetSetting("farmGoalsListHideHeader", false)
			t.ok(header:IsShown(), "back")
		end)

		t.test("Height: no taller than that; every goal is in it, to scroll to", function()
			Add(9)
			ns:SetSetting("farmGoalsListHeight", 200)
			t.equal(tracker:GetHeight(), 200, "capped")
			local rows = wow.findAll(function(frame)
				return frame.shown and type(rawget(frame, "goal")) == "table" and rawget(frame, "flash") ~= nil
			end)
			t.equal(#rows, #Goals(), "all " .. #Goals() .. " goals (no '+N more')")
			t.ok(rawget(tracker, "scroll").content:GetHeight() > 200, "more than fits: they scroll")
			ns:SetSetting("farmGoalsListHeight", 320)
		end)

		t.test("room for the scroll marker only when the items scroll", function()
			local scroll = rawget(tracker, "scroll")
			tracker:Layout({ width = 200, contentHeight = 40 })
			t.equal(scroll.content:GetWidth(), 194, "they fit: the items reach 6 in")
			t.equal(rawget(tracker, "scrolls"), false, "no scrolling")
			tracker:Layout({ width = 200, contentHeight = 5000 })
			t.equal(scroll.content:GetWidth(), 188, "they scroll: the marker's strip beside them")
			ns:SetSetting("farmGoalsListHeight", 320)
		end)

		t.test("a grip resizes it (not while it's locked); Grow with its items: only the width", function()
			local grip = rawget(tracker, "grip")
			t.ok(grip and grip:IsShown(), "a grip")
			ns:SetSetting("farmGoalsListLock", true)
			t.ok(not grip:IsShown(), "locked: no grip")
			ns:SetSetting("farmGoalsListLock", false)
			t.ok(grip:IsShown(), "back")
			ns.goals.SetView("full")
			rawset(tracker, "GetEffectiveScale", function()
				return 1
			end)
			local cursor = { 500, 500 }
			GetCursorPosition = function()
				return cursor[1], cursor[2]
			end
			local width, height = ns:GetValue("farmGoalsWidth"), ns:GetValue("farmGoalsListHeight")
			grip.scripts.OnMouseDown(grip, "LeftButton")
			cursor = { 540, 470 }
			grip.scripts.OnUpdate(grip)
			grip.scripts.OnMouseUp(grip)
			t.equal(ns:GetValue("farmGoalsWidth"), width + 40, "wider (the Full view's width)")
			t.equal(ns:GetValue("farmGoalsListHeight"), height + 30, "taller (dragged down)")
			ns:SetSetting("farmGoalsListAutoHeight", true)
			grip.scripts.OnMouseDown(grip, "LeftButton")
			cursor = { 560, 400 }
			grip.scripts.OnUpdate(grip)
			grip.scripts.OnMouseUp(grip)
			t.equal(ns:GetValue("farmGoalsListHeight"), height + 30, "growing with its items: the height isn't set")
			ns:SetSetting("farmGoalsListHeight", 100)
			t.ok(tracker:GetHeight() > 100, "and the Height setting doesn't cap it")
			ns:SetSetting("farmGoalsListAutoHeight", false)
			t.equal(tracker:GetHeight(), 100, "off: capped again")
			ns:SetSetting("farmGoalsListHeight", 320)
			ns:SetSetting("farmGoalsWidth", width)
		end)

		t.test("Hide in combat: fades out as the fight starts, back after", function()
			wow.fire("PLAYER_REGEN_DISABLED")
			wow.advance(0.3)
			t.ok(not tracker:IsShown(), "hidden in combat")
			wow.fire("PLAYER_REGEN_ENABLED")
			t.ok(tracker:IsShown(), "back after, fading in")
			wow.advance(0.3)
			t.equal(tracker:GetAlpha(), 1, "faded in")
			t.noErrors()
		end)
	end,
}
