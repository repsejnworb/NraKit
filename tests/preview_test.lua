-- Previews on the features' cards: a Preview button beside a feature's name shows its on-screen
-- message with made-up content (the same as /nra preview <name>).

return {
	enable = {},
	run = function(t, ns, wow)
		t.test("the features with a message on screen have a preview for their card", function()
			for _, key in ipairs({ "wishlist", "unspentTalents", "unitScanner", "radialMenus", "unlearnedAbilities",
				"turnInQuests", "campfireTimer", "notify", "reminders", "farmGoals", "playerNotes" }) do
				t.ok(ns.modules[key] and ns:PreviewFor(key), key)
			end
			t.equal(ns:PreviewFor("sellList"), nil, "others have none")
		end)

		t.test("its card has a Preview button that shows it (the feature off too)", function()
			local shown
			local preview = ns:PreviewFor("farmGoals")
			local show = preview.show
			preview.show = function()
				shown = true
			end
			ns:OpenSettings("Farm Goals", "farmGoals")
			t.ok(wow.click("Preview"), "clicked Preview")
			t.ok(shown, "the goal message shows")
			preview.show = show
			t.ok(NraKitOptionsFrame:IsShown(), "the window stays open")
			NraKitOptionsFrame:Hide()
			t.noErrors()
		end)
	end,
}
