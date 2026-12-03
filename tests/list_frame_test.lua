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
			-- (and Section title backgrounds: the Reminders list has sections, Farm Goals none)
			local list = Suffixes(ns.modules.reminders, "remindersList"):gsub("Tags=Show tags, ", ""):gsub("Width=Width, ", "")
				:gsub("SectionBackground=Section title background, ", "")
			t.equal(goals, list, "the same")
			t.ok(goals:find("Grow=Grow", 1, true) and goals:find("HideHeader=Hide the header", 1, true), goals)
		end)

		t.test("Farm Goals' old Lock, Scale, Hide in Combat and place carry over", function()
			t.equal(ns:GetOption("farmGoalsListLock"), true, "locked")
			t.equal(ns:GetValue("farmGoalsListScale"), 1.2, "120% is 1.2")
			t.equal(ns:GetValue("farmGoalsListInCombat"), "hide", "hidden in combat (Hide in combat became In combat: Hidden)")
			t.equal(NraKitDB.farmGoalsListHideInCombat, nil, "(that key's gone too)")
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
			wow.now = 5000 -- (well after the mouse was last over it)
			ns:SetSetting("farmGoalsListHideHeader", true)
			tracker.scripts.OnUpdate(tracker, 1)
			t.ok(not header:IsShown(), "hidden")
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

		t.test("one clock: the hidden header and the hover background come and go together (Stays after the mouse leaves)", function()
			local header = rawget(tracker, "header")
			ns:SetSetting("farmGoalsListHideHeader", true)
			ns:SetSetting("farmGoalsListBackgroundSplit", true)
			ns:SetSetting("farmGoalsListItemsBackground", 0)
			ns:SetSetting("farmGoalsListHoverBackground", 0.6)
			local near = true
			local isMouseNear = rawget(tracker, "IsMouseNear")
			rawset(tracker, "IsMouseNear", function()
				return near
			end)
			local function Items()
				return rawget(tracker, "itemsBg"):GetAlpha() * ns.UI.BG[4]
			end
			wow.now = 6000
			tracker.scripts.OnUpdate(tracker, 0.2)
			t.equal(header:GetAlpha(), 1, "header in")
			t.equal(Items(), 0.6, "background up")
			near = false
			wow.now = 6000.9
			tracker.scripts.OnUpdate(tracker, 0.1)
			t.equal(header:GetAlpha(), 1, "a moment after: the header stays")
			t.equal(Items(), 0.6, "and so does the background (it used to go at once)")
			wow.now = 6001.1
			tracker.scripts.OnUpdate(tracker, 0.2)
			t.ok(header:GetAlpha() > 0 and header:GetAlpha() < 1, "then both fade: " .. header:GetAlpha())
			t.ok(math.abs(Items() - 0.6 * header:GetAlpha()) < 0.001, "on the same clock: " .. Items())
			tracker.scripts.OnUpdate(tracker, 0.3)
			t.ok(not header:IsShown() and Items() == 0, "gone together")
			-- Longer: Stays after the mouse leaves.
			ns:SetSetting("farmGoalsListLinger", 3)
			near = true
			tracker.scripts.OnUpdate(tracker, 0.2)
			near = false
			wow.now = 6003.5
			tracker.scripts.OnUpdate(tracker, 0.1)
			t.equal(header:GetAlpha(), 1, "3s: still there 2.4s later")
			ns:SetSetting("farmGoalsListLinger", 1)
			rawset(tracker, "IsMouseNear", isMouseNear)
			ns:SetSetting("farmGoalsListHoverBackground", 0)
			ns:SetSetting("farmGoalsListBackgroundSplit", false)
			ns:SetSetting("farmGoalsListHideHeader", false)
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

		-- Attach to: a list beside another follows it, takes its place while it's hidden, drags
		-- with it and fades with it; no circles; detached, it stays where it was.
		t.test("Attach to: beside another list, in its place while it's hidden, dragged and faded together", function()
			wow.data.zone = "Ironforge"
			SlashCmdList.NRAKIT("remind in Ironforge: see the banker")
			wow.fire("PLAYER_ENTERING_WORLD", false, false)
			local list = NraKitRemindersTracker
			t.ok(list and list:IsShown(), "the Reminders list is up")
			local points
			rawset(list, "SetPoint", function(_, point, relativeTo, relativePoint, x, y)
				points = { point, relativeTo, relativePoint, x, y }
			end)
			ns:SetSetting("remindersListAttachTo", "farmGoalsList")
			t.equal(points[1], "TOPLEFT", "its top-left")
			t.ok(points[2] == tracker and points[3] == "BOTTOMLEFT", "under the goals tracker's bottom-left")
			ns:SetSetting("remindersListAttachSide", "right")
			t.ok(points[1] == "TOPLEFT" and points[3] == "TOPRIGHT" and points[4] > 0, "to its right")
			ns:SetSetting("remindersListAttachSide", "below")
			tracker:Hide()
			t.ok(points[2] == tracker and points[1] == "TOPLEFT" and points[3] == "TOPLEFT", "in its place while it's hidden")
			tracker:Show()
			t.equal(points[3], "BOTTOMLEFT", "and back under it")

			-- No circles: the tracker attached to the list attached to it stays put.
			ns:SetSetting("farmGoalsListAttachTo", "remindersList")
			t.equal(rawget(tracker, "attachedTo"), nil, "the goals tracker: its own place")
			t.equal(rawget(list, "attachedTo"), tracker, "the list: still attached")
			ns:SetSetting("farmGoalsListAttachTo", "none")

			-- Dragging the attached list moves the one it's attached to.
			local moving
			rawset(tracker, "StartMoving", function()
				moving = "tracker"
			end)
			list.scripts.OnDragStart(list)
			t.equal(moving, "tracker", "dragging it moves the goals tracker (and so both)")
			list.scripts.OnDragStop(list)
			rawset(tracker, "StartMoving", nil)

			-- The mouse over the goals tracker brings up the list's hover background too.
			ns:SetSetting("remindersListHoverBackground", 0.6)
			rawset(tracker, "IsMouseOver", function()
				return true
			end)
			list.scripts.OnUpdate(list, 0.2)
			t.ok(rawget(list, "presence") > 0, "they fade in together")
			rawset(tracker, "IsMouseOver", nil)

			-- (where it is on screen, under the tracker: the stand-in has no layout)
			rawset(list, "GetLeft", function()
				return 640
			end)
			rawset(list, "GetTop", function()
				return 512
			end)
			ns:SetSetting("remindersListAttachTo", "none")
			t.equal(rawget(list, "attachedTo"), nil, "detached")
			local saved = NraKitDB.remindersTrackerPosition
			t.ok(saved and saved[3] == 640 and saved[4] == 512, "where it is is its own place")
			for _, method in ipairs({ "SetPoint", "GetLeft", "GetTop" }) do
				rawset(list, method, nil)
			end
			t.noErrors()
		end)

		-- Every list's header has the cog: its own quick settings, then every list's (lock, header,
		-- combat, height, grow, attach), then all of them.
		t.test("a cog on the goals tracker and the Reminders list, with every list's settings", function()
			for _, list in ipairs({ tracker, NraKitRemindersTracker }) do
				local cog = rawget(list, "cog")
				t.ok(cog, list:GetName() .. ": a cog")
				local root = wow.newMenu()
				cog.Menu(root)
				for _, text in ipairs({ "Lock in Place", "Hide the Header", "In Combat", "Grow with Its Items", "Grow",
					"Attach To", "All Settings..." }) do
					t.ok(wow.menuEntry(root.entries, text), list:GetName() .. ": " .. text)
				end
				local prefix = rawget(list, "prefix")
				wow.menuEntry(root.entries, "Lock in Place").onClick()
				t.ok(ns:GetOption(prefix .. "Lock"), "locked from the cog")
				wow.menuEntry(root.entries, "Lock in Place").onClick()
				local attach = wow.menuEntry(root.entries, "Attach To")
				wow.menuEntry(attach.entries, "To Its Left").onClick()
				t.equal(ns:GetValue(prefix .. "AttachSide"), "left", "attach side from the cog")
				ns:SetSetting(prefix .. "AttachSide", "below")
			end
			local root = wow.newMenu()
			rawget(tracker, "cog").Menu(root)
			t.ok(wow.menuEntry(root.entries, "View") and wow.menuEntry(root.entries, "Open Goals Window"), "Farm Goals' own: its view, its window")
			root = wow.newMenu()
			rawget(NraKitRemindersTracker, "cog").Menu(root)
			t.ok(wow.menuEntry(root.entries, "Show Tags") and wow.menuEntry(root.entries, "Hide Until Next Login"), "the Reminders list's own")
		end)

		-- Regression: the resize grip always showed; it comes and goes with the hover background.
		t.test("the resize grip fades with the rest: there only while the mouse is near", function()
			local grip = rawget(tracker, "grip")
			rawset(tracker, "nearAt", nil)
			rawset(tracker, "presence", 0)
			tracker.scripts.OnUpdate(tracker, 0.1)
			t.equal(grip:GetAlpha(), 0, "mouse away: faded out")
			rawset(tracker, "IsMouseOver", function()
				return true
			end)
			tracker.scripts.OnUpdate(tracker, 0.2)
			t.equal(grip:GetAlpha(), 1, "mouse near: there")
			rawset(tracker, "IsMouseOver", nil)
			t.noErrors()
		end)

		-- Regression: opening the cog and moving onto its menu left the list: the hidden header
		-- faded and took the menu with it. A menu opened from the list keeps it up while it's open.
		t.test("a menu opened from the list keeps it up while it's open", function()
			local open = false
			local manager = { IsAnyMenuOpen = function()
				return open
			end }
			local oldMenu = Menu
			Menu = { GetManager = function()
				return manager
			end }
			ns:SetSetting("farmGoalsListHideHeader", true)
			rawset(tracker, "IsMouseOver", function()
				return true
			end)
			tracker.scripts.OnUpdate(tracker, 0.2)
			open = true -- the cog clicked: its menu opens
			tracker.scripts.OnUpdate(tracker, 0.05)
			rawset(tracker, "IsMouseOver", nil) -- onto the menu, away from the list
			wow.advance(5)
			tracker.scripts.OnUpdate(tracker, 0.5)
			t.equal(rawget(tracker, "presence"), 1, "still up while the menu is open")
			t.ok(tracker.header:IsShown(), "the header (and the cog the menu hangs from) stays")
			open = false
			wow.advance(5)
			for _ = 1, 4 do
				tracker.scripts.OnUpdate(tracker, 0.2)
			end
			t.equal(rawget(tracker, "presence"), 0, "the menu closed: it fades as usual")
			-- A menu opened elsewhere (not near the list) doesn't hold it up.
			open = true
			wow.advance(5)
			for _ = 1, 4 do
				tracker.scripts.OnUpdate(tracker, 0.2)
			end
			t.equal(rawget(tracker, "presence"), 0, "someone else's menu: no")
			open = false
			tracker.scripts.OnUpdate(tracker, 0.2)
			Menu = oldMenu
			ns:SetSetting("farmGoalsListHideHeader", false)
			t.noErrors()
		end)

		-- Resizing a list beside one it's attached to: close to that one's width, it snaps to it.
		t.test("resizing an attached list snaps to the other's width", function()
			local list = NraKitRemindersTracker
			ns:SetSetting("remindersListAttachTo", "farmGoalsList")
			rawset(tracker, "GetWidth", function()
				return 300
			end)
			-- (on screen: the tracker's 300 at its own size, in the list's size)
			local same = math.floor(300 * tracker:GetScale() / list:GetScale() + 0.5)
			t.equal(list:SnapWidth(same - 8, 200, 600), same, "8 short: the same width on screen")
			t.equal(list:SnapWidth(same + 9, 200, 600), same, "9 over: the same width")
			t.equal(list:SnapWidth(same - 40, 200, 600), same - 40, "far off: as dragged")
			rawset(list, "GetWidth", function()
				return 290
			end)
			local back = math.floor(290 * list:GetScale() / tracker:GetScale() + 0.5)
			t.equal(tracker:SnapWidth(back + 5, 150, 420), back, "the other way round too (it's attached to the tracker)")
			rawset(list, "GetWidth", nil)
			ns:SetSetting("remindersListAttachTo", "none")
			t.equal(list:SnapWidth(same - 8, 200, 600), same - 8, "not attached: no snapping")
			rawset(tracker, "GetWidth", nil)
		end)

		-- Regression: a goal's tooltip went over the tracker on the left half of the screen. A
		-- list's tooltips go beside it, on the side with room, level with the row.
		t.test("a goal's tooltip goes beside the tracker, on the side with room", function()
			ns.goals.SetView("full")
			if #Goals() == 0 then
				Add(1)
			end
			local widget = wow.findAll(function(frame)
				return frame.shown and type(rawget(frame, "goal")) == "table" and rawget(frame, "flash") ~= nil
			end)[1]
			local function One()
				return 1
			end
			local where = { left = 1500, right = 1760 }
			local geometry = {
				[tracker] = { GetLeft = function()
					return where.left
				end, GetRight = function()
					return where.right
				end, GetEffectiveScale = One },
				[widget] = { GetTop = function()
					return 600
				end, GetEffectiveScale = One },
				[GameTooltip] = { GetEffectiveScale = One },
				[UIParent] = { GetEffectiveScale = One, GetWidth = function()
					return 1920
				end },
			}
			for frame, methods in pairs(geometry) do
				for name, fn in pairs(methods) do
					rawset(frame, name, fn)
				end
			end
			local point
			rawset(GameTooltip, "SetPoint", function(_, ...)
				point = { ... }
			end)
			widget.scripts.OnEnter(widget)
			t.ok(point[1] == "TOPRIGHT" and point[4] == 1494 and point[5] == 600, "on the right half: left of it, level with the goal")
			where.left, where.right = 100, 360
			widget.scripts.OnEnter(widget)
			t.ok(point[1] == "TOPLEFT" and point[4] == 366, "on the left half: right of it, not over it")
			for frame, methods in pairs(geometry) do
				for name in pairs(methods) do
					rawset(frame, name, nil)
				end
			end
			rawset(GameTooltip, "SetPoint", nil)
			t.noErrors()
		end)

		-- Regression: attached to a list with nothing to show since the login (so never made: the
		-- Quest Tracker here, off), it went back to its own old place. It goes where that list is
		-- saved, moves that place when dragged, and goes beside the list once it's made.
		t.test("attached to a list not made yet: in its saved place", function()
			t.equal(rawget(_G, "NraKitQuestTracker"), nil, "(the Quest Tracker isn't made)")
			NraKitDB.questTrackerPosition = { "TOPLEFT", "BOTTOMLEFT", 500, 600, screen = true }
			local points
			rawset(tracker, "SetPoint", function(_, point, relativeTo, relativePoint, x, y)
				points = { point, relativeTo, relativePoint, x, y }
			end)
			ns:SetSetting("farmGoalsListAttachTo", "questTrackerList")
			local scale = tracker:GetScale()
			t.ok(points[1] == "TOPLEFT" and points[2] == UIParent and points[4] == 500 / scale and points[5] == 600 / scale,
				"where the Quest Tracker is saved")
			-- Dragged there: the Quest Tracker's place moves with it (it'll show up there).
			rawset(tracker, "GetLeft", function()
				return 400 / scale
			end)
			rawset(tracker, "GetTop", function()
				return 650 / scale
			end)
			rawset(tracker, "GetBottom", function()
				return 300 / scale
			end)
			tracker.scripts.OnDragStart(tracker)
			tracker.scripts.OnDragStop(tracker)
			local saved = NraKitDB.questTrackerPosition
			t.ok(math.abs(saved[3] - 400) < 0.01 and math.abs(saved[4] - 650) < 0.01, "dragged: the Quest Tracker's place too")
			ns:SetSetting("farmGoalsListAttachTo", "none")
			for _, method in ipairs({ "SetPoint", "GetLeft", "GetTop", "GetBottom" }) do
				rawset(tracker, method, nil)
			end
			t.noErrors()
		end)

		-- Docking by dragging: near another list's edge, let go and it's attached to that side (the
		-- same width when close); away from them it stays free; Shift-drag takes it out of its group.
		t.test("drag a list near another's edge: it docks there; Shift-drag takes it out", function()
			local list = NraKitRemindersTracker
			list:Show()
			tracker:Show()
			ns:SetSetting("remindersListAttachTo", "none")
			ns:SetSetting("farmGoalsListAttachTo", "none")
			local function At(frame, left, top, width, height)
				rawset(frame, "GetEffectiveScale", function()
					return 1
				end)
				rawset(frame, "GetLeft", function()
					return left
				end)
				rawset(frame, "GetRight", function()
					return left + width
				end)
				rawset(frame, "GetTop", function()
					return top
				end)
				rawset(frame, "GetBottom", function()
					return top - height
				end)
			end
			rawset(UIParent, "GetEffectiveScale", function()
				return 1
			end)
			At(tracker, 1000, 800, 260, 200) -- the goals tracker: bottom edge at 600
			At(list, 1010, 590, 290, 100) -- the list's top 10 under it
			local dock = ns.UI.DockTarget(list)
			t.ok(dock and dock.target == tracker and dock.side == "below", "near its bottom: below it")
			At(list, 1265, 790, 290, 100) -- just right of it
			dock = ns.UI.DockTarget(list)
			t.ok(dock and dock.side == "right", "near its right side: to its right")
			At(list, 400, 300, 290, 100)
			t.equal(ns.UI.DockTarget(list), nil, "far away: nothing")

			-- Let go near its bottom: docked below it.
			At(list, 1010, 590, 290, 100)
			list.scripts.OnDragStart(list)
			list.scripts.OnUpdate(list, 0.1)
			list.scripts.OnDragStop(list)
			t.equal(ns:GetValue("remindersListAttachTo"), "farmGoalsList", "docked to the goals tracker")
			t.equal(ns:GetValue("remindersListAttachSide"), "below", "below it")

			-- Its group can't dock to itself: the tracker dragged near the list docked to it.
			t.equal(ns.UI.DockTarget(tracker), nil, "no circles")

			-- Shift-drag: out of the group; let go away from any edge: free, said once.
			IsShiftKeyDown = function()
				return true
			end
			At(list, 400, 300, 290, 100)
			wow.printed = {}
			list.scripts.OnDragStart(list)
			list.scripts.OnDragStop(list)
			IsShiftKeyDown = function()
				return false
			end
			t.equal(ns:GetValue("remindersListAttachTo"), "none", "taken out")
			t.ok((wow.printed[1] or ""):find("dock it again", 1, true), "says how to dock it again")

			-- Locked: no dragging at all.
			ns:SetSetting("remindersListLock", true)
			At(list, 1010, 590, 290, 100)
			list.scripts.OnDragStart(list)
			list.scripts.OnDragStop(list)
			t.equal(ns:GetValue("remindersListAttachTo"), "none", "locked: stays as it is")
			ns:SetSetting("remindersListLock", false)

			for _, frame in ipairs({ tracker, list, UIParent }) do
				for _, method in ipairs({ "GetEffectiveScale", "GetLeft", "GetRight", "GetTop", "GetBottom" }) do
					rawset(frame, method, nil)
				end
			end
			t.noErrors()
		end)

		-- Regression: Goals attached above Reminders, both growing up, Goals' header hidden: it
		-- showed (under Goals) over Reminders' items. Lists keep each other's hidden header strip
		-- free: their boxes (frame and that strip) are what's attached.
		t.test("attached lists keep a hidden header's strip free, on the side it shows", function()
			local list = NraKitRemindersTracker
			list:Show()
			tracker:Show()
			local points
			rawset(tracker, "SetPoint", function(_, point, relativeTo, relativePoint, x, y)
				points = { point, relativeTo, relativePoint, x, y }
			end)
			local scale = tracker:GetScale()
			local strip = tracker.header:GetHeight() * scale
			ns:SetSetting("farmGoalsListHideHeader", true)
			ns:SetSetting("farmGoalsListGrow", "up")
			ns:SetSetting("remindersListGrow", "up")
			ns:SetSetting("farmGoalsListAttachSide", "above")
			ns:SetSetting("farmGoalsListAttachTo", "remindersList")
			t.ok(points[2] == list and points[1] == "BOTTOMLEFT", "above the list")
			t.ok(math.abs(points[5] - (4 + strip) / scale) < 0.01, "its hidden header's strip (under it) kept free: " .. points[5])
			ns:SetSetting("farmGoalsListGrow", "down")
			t.ok(math.abs(points[5] - 4 / scale) < 0.01, "growing down, the header shows above it: just the gap")
			ns:SetSetting("farmGoalsListAttachSide", "below")
			ns:SetSetting("remindersListGrow", "down")
			t.ok(math.abs(points[5] + (4 + strip) / scale) < 0.01, "below the list, header above it: the strip kept free")
			ns:SetSetting("farmGoalsListHideHeader", false)
			t.ok(math.abs(points[5] + 4 / scale) < 0.01, "header shown (in the list): just the gap")

			-- The link on its header while attached: click it to detach.
			local link = rawget(tracker, "link")
			t.ok(link and link.icon:IsShown(), "the link shows while attached")
			link.scripts.OnClick(link)
			t.equal(ns:GetValue("farmGoalsListAttachTo"), "none", "clicked: detached")
			t.ok(not link.icon:IsShown(), "and the link's gone")
			ns:SetSetting("farmGoalsListGrow", "down")
			rawset(tracker, "SetPoint", nil)
			t.noErrors()
		end)

		-- Regression: Goals (header hidden, growing down) to the right of Reminders (growing up):
		-- its header, shown above it, stuck out over Reminders' top. Beside another, the boxes line
		-- up on its header's side: tops growing down, bottoms growing up.
		t.test("beside another list: boxes level on its header's side", function()
			local list = NraKitRemindersTracker
			list:Show()
			tracker:Show()
			local points
			rawset(tracker, "SetPoint", function(_, point, relativeTo, relativePoint, x, y)
				points = { point, relativeTo, relativePoint, x, y }
			end)
			local scale = tracker:GetScale()
			local strip = tracker.header:GetHeight() * scale
			ns:SetSetting("remindersListGrow", "up")
			ns:SetSetting("farmGoalsListGrow", "down")
			ns:SetSetting("farmGoalsListHideHeader", true)
			ns:SetSetting("farmGoalsListAttachSide", "right")
			ns:SetSetting("farmGoalsListAttachTo", "remindersList")
			t.ok(points[1] == "TOPLEFT" and points[2] == list and points[3] == "TOPRIGHT", "growing down: tops level")
			t.ok(math.abs(points[5] + strip / scale) < 0.01, "its hidden header's strip inside the line: " .. points[5])
			ns:SetSetting("farmGoalsListGrow", "up")
			t.ok(points[1] == "BOTTOMLEFT" and points[3] == "BOTTOMRIGHT", "growing up: bottoms level")
			t.ok(math.abs(points[5] - strip / scale) < 0.01, "its header's strip (under it) inside the line")
			ns:SetSetting("farmGoalsListHideHeader", false)
			t.ok(math.abs(points[5]) < 0.01, "header shown: just level")
			ns:SetSetting("farmGoalsListAttachTo", "none")
			ns:SetSetting("farmGoalsListGrow", "down")
			ns:SetSetting("remindersListGrow", "down")
			rawset(tracker, "SetPoint", nil)
			t.noErrors()
		end)

		-- In combat: Hidden keeps its place (attached lists don't bounce); Faded fades, back on hover.
		t.test("In combat: hidden keeps its place for the lists beside it; faded comes back on hover", function()
			local list = NraKitRemindersTracker
			list:Show()
			tracker:Show()
			local points
			rawset(tracker, "SetPoint", function(_, point, relativeTo, relativePoint, x, y)
				points = { point, relativeTo, relativePoint, x, y }
			end)
			ns:SetSetting("farmGoalsListAttachSide", "below")
			ns:SetSetting("farmGoalsListAttachTo", "remindersList")
			t.ok(points[2] == list and points[3] == "BOTTOMLEFT", "below the list")
			ns:SetSetting("remindersListInCombat", "hide")
			ns:SetSetting("farmGoalsListInCombat", "show")
			wow.fire("PLAYER_REGEN_DISABLED")
			list:HideForCombat()
			wow.advance(0.5)
			t.ok(not list:IsShown(), "the list hidden for the fight")
			t.ok(points[2] == list and points[3] == "BOTTOMLEFT", "the goals stay where they were (no bounce)")
			wow.fire("PLAYER_REGEN_ENABLED")
			list:ShowFaded()
			t.ok(points[3] == "BOTTOMLEFT", "after: still there")
			list:Hide()
			t.ok(points[3] == "TOPLEFT", "hidden out of combat (empty): the goals take its place")
			list:Show()
			ns:SetSetting("farmGoalsListAttachTo", "none")
			rawset(tracker, "SetPoint", nil)

			-- Faded: to its Faded in combat to (0% by default), all of it back with the mouse, as usual
			-- after.
			ns:SetSetting("farmGoalsListInCombat", "fade")
			local overall = ns:GetValue("farmGoalsListAlpha") or 1
			wow.fire("PLAYER_REGEN_DISABLED")
			wow.advance(1) -- (a fade from before over)
			rawset(tracker, "presence", 0)
			rawset(tracker, "nearAt", nil)
			tracker.scripts.OnUpdate(tracker, 0.1)
			t.ok(math.abs(tracker:GetAlpha()) < 0.001, "faded: gone by default (0%): " .. tracker:GetAlpha())
			rawset(tracker, "IsMouseOver", function()
				return true
			end)
			tracker.scripts.OnUpdate(tracker, 0.5)
			t.ok(math.abs(tracker:GetAlpha() - overall) < 0.001, "the mouse on it: all of it")
			rawset(tracker, "IsMouseOver", nil)
			wow.fire("PLAYER_REGEN_ENABLED")
			wow.advance(5)
			for _ = 1, 5 do
				tracker.scripts.OnUpdate(tracker, 0.2)
			end
			t.ok(math.abs(tracker:GetAlpha() - overall) < 0.001, "after the fight: as usual")
			ns:SetSetting("farmGoalsListInCombat", "show")
			t.noErrors()
		end)

		-- Section title background: at rest as much as set (0% by default: just the titles), all of
		-- it with the mouse. Regression: the band showed at rest all the same (the game ignores a
		-- texture's SetAlpha under its gradient): the gradient itself carries it.
		t.test("Section title background: as set at rest (none by default), all of it with the mouse", function()
			local list = NraKitRemindersTracker
			list:Show()
			ns.reminders.RefreshTracker()
			t.equal(ns:GetValue("remindersListSectionBackground"), 0, "0% by default")
			local band = rawget(list, "sections").quiet.band
			local oldColor = CreateColor
			CreateColor = function(r, g, b, a)
				return { r = r, g = g, b = b, a = a }
			end
			local gradient
			rawset(band, "SetGradient", function(_, _, from)
				gradient = from
			end)
			rawset(list, "presence", 0)
			rawset(list, "nearAt", nil)
			rawset(band, "bandAlpha", nil) -- (set again)
			list:ApplyBackgrounds()
			t.equal(rawget(band, "bandAlpha"), 0, "at rest: no band, just the title")
			t.equal(gradient and gradient.a, 0, "its gradient see-through")
			rawset(list, "IsMouseOver", function()
				return true
			end)
			list.scripts.OnUpdate(list, 0.5)
			t.equal(rawget(band, "bandAlpha"), 1, "the mouse on it: all of it")
			t.equal(gradient.a, 0.45, "its gradient as dark as ever")
			rawset(list, "IsMouseOver", nil)
			ns:SetSetting("remindersListSectionBackground", 0.5)
			rawset(list, "presence", 0)
			list:ApplyBackgrounds()
			t.equal(rawget(band, "bandAlpha"), 0.5, "50%: half at rest")
			ns:SetSetting("remindersListSectionBackground", 0)
			rawset(band, "SetGradient", nil)
			CreateColor = oldColor
			t.equal(ns:GetValue("farmGoalsListSectionBackground"), nil, "Farm Goals (no sections): no such setting")
			t.noErrors()
		end)
	end,
}
