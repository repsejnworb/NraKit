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

		t.test("arriving in a zone: a card with the list", function()
			toast.ClearCards()
			ns.arrival.Add({ zone = "Stranglethorn Vale", title = "QUESTS (2)", names = { "Tiger Mastery", "Excelsior" } })
			ns.arrival.Flush()
			local card = toast.Cards()[1]
			t.equal(Text(card, "eyebrow"), "ARRIVED", "eyebrow")
			t.equal(Text(card, "title"), "Stranglethorn Vale", "the zone")
			local rows = {}
			for _, row in ipairs(rawget(card, "rows")) do
				if row:IsShown() then
					table.insert(rows, rawget(rawget(row, "text"), "text"))
				end
			end
			t.equal(table.concat(rows, ", "), "QUESTS (2), Tiger Mastery, Excelsior", "its list")
		end)

		t.test("the list's lines hang under each other, not from the card's top (they piled up there)", function()
			-- The card from before is used again: watch where its lines are put.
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
			ns.arrival.Add({ zone = "Duskwood", title = "QUESTS (2)", names = { "Worgen in the Woods", "The Night Watch" } })
			ns.arrival.Flush()
			t.equal(toast.Cards()[1], card, "the same card")
			t.equal(anchoredToCard, 3, "only their right edges are the card's (a line each)")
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
