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

		t.test("Ctrl+C over Questie's icons on the map: the quest (a note of its own: the NPC or object)", function()
			local function Box()
				for _, frame in ipairs(wow.frames) do
					if rawget(frame, "url") then
						return frame
					end
				end
			end
			local function Copied(data, name)
				local icon = CreateFrame("Button", name or ("QuestieFrame" .. (#wow.frames + 1)), UIParent)
				local texture = CreateFrame("Frame", nil, icon)
				icon.data = data
				GetMouseFoci = function()
					return { texture }
				end
				if Box() then
					Box().url = "none"
				end
				NraKit_CopyWowheadLink()
				GetMouseFoci = function()
					return {}
				end
				return Box().url, Box().title:GetText()
			end
			t.ok(Copied({ Id = 783, Type = "available" }):find("/quest=783$"), "a quest giver: the quest")
			t.ok(Copied({ Id = 783, Type = "monster" }):find("/quest=783$"), "an objective: its quest")
			local url, title = Copied({ Id = 448, Type = "manual", spawnType = "monster", Name = "Hogger" })
			t.ok(url:find("/npc=448$"), "Questie's own note on an NPC: the NPC")
			t.ok(title:find("Hogger", 1, true), "named: " .. tostring(title))
			t.ok(Copied({ Id = -1617, Type = "manual", spawnType = "object", Name = "Silverleaf" }):find("/object=1617$"),
				"on an object: the object")
			t.equal(Copied({ Id = 5, Type = "available" }, "SomeOtherFrame"), "none", "another addon's frame with data: nothing")
			t.noErrors()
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
