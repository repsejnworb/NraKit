-- Starter packs: at the top of All Features, a set of features for how you play (Questing,
-- Gathering & Farming...) turned on with one click; each keeps its own switch. Hide puts them away.

return {
	enable = {},
	run = function(t, ns, wow)
		t.test("every pack's features exist", function()
			for _, pack in ipairs(ns.starterPacks) do
				for _, key in ipairs(pack.keys) do
					t.ok(ns.modules[key] ~= nil, pack.name .. ": " .. key)
				end
			end
		end)

		t.test("Turn On: the pack's features are on (said in chat); then it says All On", function()
			ns:OpenSettings()
			wow.click("All Features")
			local function PackButton(pack)
				return wow.findAll(function(frame)
					return rawget(frame, "pack") == pack and wow.visible(frame)
				end)[1]
			end
			local questing = ns.starterPacks[1]
			t.equal(questing.name, "Questing", "the first pack")
			local button = PackButton(questing)
			t.equal(button and button:GetText(), "Turn On", "its button")
			-- (Quest Level redraws the game's quest text: its frames, hidden)
			QuestInfoTitleHeader, QuestProgressTitleText = CreateFrame("Frame"), CreateFrame("Frame")
			QuestInfoTitleHeader:Hide()
			QuestProgressTitleText:Hide()
			button.scripts.OnClick(button)
			for _, key in ipairs(ns.starterPacks[1].keys) do
				t.ok(ns:IsModuleEnabled(key), key .. " on")
			end
			t.ok(ns:IsModuleEnabled("questTracker"), "the Quest Tracker too")
			local said = table.concat(wow.printed, "\n")
			t.ok(said:find("Questing: turned on", 1, true), "said which")
			button = PackButton(questing)
			t.ok(button:GetText() == "All On" and not button:IsEnabled(), "all on: nothing more to do")
			t.ok(not ns:IsModuleEnabled("sellList"), "other packs untouched")
		end)

		t.test("Hide: no starter packs any more", function()
			t.ok(wow.click("Hide"), "hid them")
			t.ok(NraKitDB.starterPacksHidden, "saved")
			t.equal((wow.click("Turn On")), false, "gone")
			NraKitOptionsFrame:Hide()
			t.noErrors()
		end)
	end,
}
