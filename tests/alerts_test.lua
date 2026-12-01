-- Alerts: NraKit's messages as cards (the default look) in one stack, the Original look as an
-- option, the settings (how many, how big), and Alerts being always on (no switch).

return {
	enable = {},
	run = function(t, ns, wow)
		local toast = ns.toast
		local function Text(card, part)
			return rawget(rawget(card, part), "text")
		end
		local function Wait(seconds)
			for _ = 1, seconds * 10 do
				wow.advance(0.1)
			end
		end

		t.test("always on, with no switch", function()
			t.ok(ns:IsModuleEnabled("alerts"), "on")
			ns:OpenSettings()
			t.equal(#wow.findAll(function(frame)
				return rawget(frame, "settingKey") == "alerts" and wow.visible(frame)
			end), 0, "no on/off switch in the NraKit window")
			NraKitOptionsFrame:Hide()
		end)

		t.test("Alerts' settings: a live preview card; Preview keeps the window; Move gives it back", function()
			toast.ClearCards()
			-- Under All Features it's folded like the rest; its own section opens it.
			ns:OpenSettings()
			t.ok(not (ns.modules.alerts.options[2].frame and ns.modules.alerts.options[2].frame:IsShown()), "folded under All Features")
			t.ok(wow.click("Alerts & Toasts"), "its section")
			local panel = ns.modules.alerts.options[2].frame
			t.ok(panel and panel:IsShown(), "a live preview under Style")
			t.ok(rawget(panel, "card"):IsShown(), "a card in it")
			t.equal(#toast.Cards(), 0, "(not one of the real ones)")
			ns:SetSetting("alertsStyle", "original")
			t.ok(not rawget(panel, "card"):IsShown() and rawget(panel, "text"):IsShown(), "Original: the floating text")
			ns:SetSetting("alertsStyle", "cards")
			t.ok(rawget(panel, "card"):IsShown(), "Cards again")

			t.ok(wow.click("Preview Alerts"), "Preview Alerts")
			t.ok(NraKitOptionsFrame:IsShown(), "the window stays")
			t.ok(#toast.Cards() > 0, "the real cards show")
			toast.ClearCards()

			t.ok(wow.click("Move Alerts"), "Move Alerts")
			t.ok(not NraKitOptionsFrame:IsShown(), "the window goes while you drag")
			t.ok(wow.click("Done"), "Done")
			t.ok(NraKitOptionsFrame:IsShown(), "and comes back")
			NraKitOptionsFrame:Hide()
		end)

		t.test("a feature's message is a card: eyebrow, title, body", function()
			toast.ClearCards()
			toast.Show({ style = "big", heading = "Goal complete", text = "4,000 Silk Cloth", detail = "in 1h 15m",
				icon = 132905, mood = "good", celebrate = true })
			local card = toast.Cards()[1]
			t.ok(card, "a card")
			t.equal(Text(card, "eyebrow"), "GOAL COMPLETE", "the eyebrow, in capitals")
			t.equal(Text(card, "title"), "4,000 Silk Cloth", "the title")
			t.equal(Text(card, "body"), "in 1h 15m", "the body")
			t.ok(toast.IsShowing(), "showing")
			wow.advance(0.1)
			t.ok(rawget(card, "shine"):IsShown(), "a celebration shines")
			Wait(1)
			t.ok(not rawget(card, "shine"):IsShown(), "once")
		end)

		-- A column's lines, as shown.
		local function ColumnLines(column)
			local texts = { rawget(rawget(column, "header"), "text") }
			for _, row in ipairs(rawget(column, "rows")) do
				if row:IsShown() then
					table.insert(texts, rawget(row, "text"))
				end
			end
			return table.concat(texts, ", ")
		end

		t.test("arriving in a zone: quests and to-dos side by side, each opening its own list", function()
			toast.ClearCards()
			local opened = {}
			ns.arrival.Add({ zone = "Stranglethorn Vale", title = "QUESTS (8)", order = 1,
				names = { "a", "b", "c", "d", "e", "f", "g", "h" }, onClick = function() table.insert(opened, "quests") end })
			ns.arrival.Add({ zone = "Stranglethorn Vale", title = "TO-DO (3)", order = 2, cap = 10,
				names = { "Buy Rumsey Rum", "Ask Nessa", "Fish" }, onClick = function() table.insert(opened, "to-do") end })
			ns.arrival.Flush()
			local card = toast.Cards()[1]
			t.equal(Text(card, "eyebrow"), "ARRIVED", "eyebrow")
			t.equal(Text(card, "title"), "Stranglethorn Vale", "the zone")
			t.equal(card:GetWidth(), 480, "wider, for two columns")
			local columns = rawget(card, "columns")
			t.equal(ColumnLines(columns[1]), "QUESTS (8), a, b, c, d, e, f, and 2 more: click to see them all", "quests: six, then a count")
			t.equal(ColumnLines(columns[2]), "TO-DO (3), Buy Rumsey Rum, Ask Nessa, Fish", "your to-dos: all of them")
			t.ok(rawget(columns[2], "parent") == card and columns[2]:IsShown(), "side by side")
			columns[2].scripts.OnClick(columns[2], "LeftButton")
			t.equal(table.concat(opened, ","), "to-do", "clicking the to-dos opens just them")
			t.ok(not card:IsShown(), "and the card goes")
		end)

		t.test("the previews show the zone message whole: quests, a reminder and a to-do", function()
			for _, name in ipairs({ "alerts", "turnin" }) do
				toast.ClearCards()
				ns:RunSlashCommand("preview " .. name)
				local card = toast.Cards()[1]
				local columns = rawget(card, "columns")
				t.ok(columns[2] and columns[2]:IsShown(), name .. ": two columns")
				t.ok(ColumnLines(columns[2]):find("Buy Rumsey Rum", 1, true)
					and ColumnLines(columns[2]):find("turtle quests", 1, true), name .. ": a reminder and a to-do")
			end
			toast.ClearCards()
		end)

		t.test("exactly one over shows it, rather than 'and 1 more'; one section stays narrow", function()
			toast.ClearCards()
			ns.arrival.Add({ zone = "Duskwood", title = "QUESTS (7)", names = { "a", "b", "c", "d", "e", "f", "g" } })
			ns.arrival.Flush()
			local card = toast.Cards()[1]
			t.equal(ColumnLines(rawget(card, "columns")[1]), "QUESTS (7), a, b, c, d, e, f, g", "all seven")
			t.equal(card:GetWidth(), 400, "one column: the usual width")
			toast.ClearCards()
		end)

		t.test("a list's lines hang under each other, not from the card's top (they piled up there)", function()
			toast.ClearCards()
			toast.Show({ text = "first", lines = { { text = "HEADER", header = true }, "one", "two" } })
			local card = toast.Cards()[1]
			local anchoredToCard = 0
			for _, row in ipairs(rawget(card, "rows")) do
				rawset(row, "SetPoint", function(_, _, relativeTo)
					if relativeTo == card then
						anchoredToCard = anchoredToCard + 1
					end
				end)
			end
			toast.ClearCards()
			toast.Show({ text = "again", lines = { { text = "HEADER", header = true }, "one", "two" } })
			t.equal(toast.Cards()[1], card, "the same card")
			t.equal(anchoredToCard, 3, "only their right edges are the card's (a line each)")
			toast.ClearCards()
		end)

		t.test("fully there for its whole time, then it fades", function()
			toast.ClearCards()
			NraKitDB.alertsDuration = 3
			toast.Show({ text = "three seconds" })
			local card = toast.Cards()[1]
			for _ = 1, 29 do
				wow.advance(0.1)
			end
			t.equal(card:GetAlpha(), 1, "at 2.9s: not fading yet")
			wow.advance(0.3)
			t.ok(card:IsShown() and card:GetAlpha() < 1, "after 3s: fading")
			wow.advance(0.5)
			t.ok(not card:IsShown(), "then gone")
			NraKitDB.alertsDuration = 8
		end)

		t.test("how many at once (a setting); a celebration is first in line; how big", function()
			toast.ClearCards()
			NraKitDB.alertsMax = 2
			toast.Show({ text = "one" })
			toast.Show({ text = "two" })
			toast.Show({ text = "three" })
			toast.Show({ text = "done!", celebrate = true })
			t.equal(#toast.Cards(), 2, "two at once")
			toast.Cards()[1]:Hide()
			t.equal(Text(toast.Cards()[2], "title"), "done!", "the celebration went first")
			NraKitDB.alertsMax = 3
			NraKitDB.alertsScale = 120
			toast.Show({ text = "big" })
			t.equal(toast.Cards()[#toast.Cards()]:GetScale(), 1.2, "120%")
			NraKitDB.alertsScale = 100
			toast.ClearCards()
		end)

		t.test("right-click dismisses; a left click does what it's for", function()
			local clicked = false
			toast.Show({ text = "click me", onClick = function()
				clicked = true
			end })
			local card = toast.Cards()[1]
			card.scripts.OnMouseUp(card, "LeftButton")
			t.ok(clicked and not card:IsShown(), "clicked: done, and gone")
			toast.Show({ text = "dismiss me" })
			card = toast.Cards()[1]
			card.scripts.OnMouseUp(card, "RightButton")
			t.ok(not card:IsShown(), "right-click: gone")
		end)

		t.test("the Original look: floating text, but cards stay cards", function()
			toast.ClearCards()
			NraKitDB.alertsStyle = "original"
			toast.Show({ style = "small", text = "floating" })
			t.equal(#toast.Cards(), 0, "not a card")
			t.ok(toast.IsShowing("small"), "the Original message")
			toast.Show({ card = true, text = "Private Thorsen" })
			t.equal(#toast.Cards(), 1, "a card anyway (Notify's)")
			NraKitDB.alertsStyle = "cards"
			toast.ClearCards()
		end)

		t.test("a feature's own frame joins the stack, first (the reminders card)", function()
			local own = CreateFrame("Frame")
			own:SetHeight(100)
			toast.Skin(own)
			toast.Dock(own)
			own:Show()
			toast.Show({ text = "under it" })
			local card = toast.Cards()[1]
			t.ok(rawget(card, "targetY") <= -100, "the card goes under it")
			own:Hide()
			t.equal(rawget(card, "targetY"), 0, "and moves up when it goes")
			toast.ClearCards()
		end)
	end,
}
