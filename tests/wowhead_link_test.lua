-- Copy Wowhead Link: the box with the link shows on top of NraKit's windows.

local STRATA = { BACKGROUND = 1, LOW = 2, MEDIUM = 3, HIGH = 4, DIALOG = 5, FULLSCREEN = 6, FULLSCREEN_DIALOG = 7, TOOLTIP = 8 }

return {
	enable = { "wishlist", "wowheadLink", "unitScanner" },
	run = function(t, ns, wow)
		-- Regression: the box was in the same layer as the NraKit window, so opening it from the
		-- Wishlist or Item Lookup put it behind the window.
		t.test("the link box is above NraKit's windows", function()
			ns:OpenWishlist(true)
			local window = NraKitWishlistFrame
			ns.wowheadLink.Show("item", 7718)
			local box
			for _, frame in ipairs(wow.frames) do
				if rawget(frame, "url") then
					box = frame
				end
			end
			t.ok(box and box.shown, "shown")
			t.ok(STRATA[box:GetFrameStrata()] > STRATA[window:GetFrameStrata()],
				box:GetFrameStrata() .. " over " .. window:GetFrameStrata())
			t.noErrors()
		end)

		-- Regression: Ctrl+C over a quest in NraKit's Quest Tracker did nothing (its rows had no
		-- questID): NraKit's frames say what they are (wowheadPage, wowheadID).
		t.test("Ctrl+C over one of NraKit's own rows: its page (the Quest Tracker's quests)", function()
			local row = CreateFrame("Button", nil, UIParent)
			local child = CreateFrame("Frame", nil, row)
			row.wowheadPage, row.wowheadID = "quest", 94886
			C_QuestLog.GetTitleForQuestID = function()
				return "The Western Front"
			end
			GetMouseFoci = function()
				return { child }
			end
			NraKit_CopyWowheadLink()
			local box
			for _, frame in ipairs(wow.frames) do
				if rawget(frame, "url") then
					box = frame
				end
			end
			t.ok(box and box.url:find("quest=94886", 1, true), "the quest's link: " .. tostring(box and box.url))
			GetMouseFoci = function()
				return {}
			end
		end)

		-- Ctrl+C over the Unit Scanner's target button: the NPC it found.
		t.test("Ctrl+C over the Unit Scanner's button: the NPC's page", function()
			NraKitDB.unitScanTargets = { { name = "Hogger", npcID = 448 } }
			wow.data.units.nameplate2 = { name = "Hogger", guid = "Creature-0-1-2-3-448-0001" }
			wow.fire("NAME_PLATE_UNIT_ADDED", "nameplate2")
			local button = NraKitScanTargetButton
			t.ok(button and button.shown, "the target button shows")
			GetMouseFoci = function()
				return { button }
			end
			NraKit_CopyWowheadLink()
			GetMouseFoci = function()
				return {}
			end
			local box
			for _, frame in ipairs(wow.frames) do
				if rawget(frame, "url") then
					box = frame
				end
			end
			t.equal(box and box.url, "https://www.wowhead.com/forever/npc=448", "Hogger's page")
			t.ok(box.title:GetText():find("Hogger", 1, true), "named in the box: " .. tostring(box.title:GetText()))
		end)
	end,
}
