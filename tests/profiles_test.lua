-- Profiles: everything before them is the Default profile; a new one is a copy of the one in use;
-- switching puts its settings (switches, options, places) in place at once; your data (goals,
-- reminders...) stays as it is; each character keeps its own; copy, reset, rename, delete.

return {
	enable = { "farmGoals" },
	db = { farmGoalsListWidth = 300, questTrackerPosition = { "TOPLEFT", "BOTTOMLEFT", 100, 700, screen = true },
		farmGoalsData = { goals = { { id = 1, type = "xp", target = 1000 } }, history = {} } },
	run = function(t, ns, wow)
		local profiles = ns.profiles
		local me = "Bob Stone"
		ns.PlayerName = function()
			return me
		end

		t.test("before profiles: it all becomes Default, and this character uses it", function()
			profiles.Load()
			t.equal(profiles.Current(), "Default", "Default in use")
			t.equal(NraKitDB.profiles.Default.farmGoals, true, "with the switches as they were")
			t.equal(NraKitDB.profiles.Default.questTrackerPosition[3], 100, "and the places")
			t.equal(NraKitDB.profileOf[me], "Default", "this character on it")
			t.equal(NraKitDB.profiles.Default.farmGoalsData, nil, "data isn't in a profile")
		end)

		t.test("New: a copy of the one in use, this character on it", function()
			t.equal(select(2, profiles.New("")), "Give it a name.", "a name needed")
			t.equal(profiles.New("Alt Layout"), "Alt Layout", "made")
			t.equal(profiles.Current(), "Alt Layout", "in use")
			t.ok(ns:IsModuleEnabled("farmGoals"), "the same settings")
			t.equal(select(2, profiles.New("Alt Layout")), "There's a profile called Alt Layout already.", "names are one each")
		end)

		t.test("switching: its switches, options and places in place at once; data untouched", function()
			-- Alt Layout: Farm Goals off, the Reminders list on, another place.
			ns:SetSetting("farmGoals", false)
			ns:SetSetting("reminders", true)
			ns:SetSetting("remindersListWidth", 420)
			NraKitDB.questTrackerPosition = { "TOPLEFT", "BOTTOMLEFT", 900, 500, screen = true }
			local goals = NraKitDB.farmGoalsData
			t.ok(profiles.Switch("Default"), "switched")
			t.equal(profiles.Current(), "Default", "Default in use")
			t.ok(ns:IsModuleEnabled("farmGoals") and not ns:IsModuleEnabled("reminders"), "its switches, at once")
			t.equal(ns:GetValue("remindersListWidth"), 290, "its options (what it never set: the default)")
			t.equal(NraKitDB.questTrackerPosition[3], 100, "its places")
			t.equal(NraKitDB.farmGoalsData, goals, "your goals as they were")
			t.equal(#NraKitDB.farmGoalsData.goals, 1, "all of them")
			t.ok(table.concat(wow.printed, "\n"):find("Now using the profile", 1, true), "said in chat")
			profiles.Switch("Alt Layout")
			t.ok(not ns:IsModuleEnabled("farmGoals") and ns:IsModuleEnabled("reminders"), "and back")
			t.equal(ns:GetValue("remindersListWidth"), 420, "as it was left")
			t.equal(NraKitDB.questTrackerPosition[3], 900, "its place")
		end)

		t.test("each character keeps its own: another logging in gets theirs", function()
			NraKitDB.profileOf["Ann Lee"] = "Default"
			profiles.SaveCurrent()
			me = "Ann Lee"
			profiles.Load()
			t.equal(profiles.Current(), "Default", "Ann uses Default")
			t.ok(ns:IsModuleEnabled("farmGoals"), "Default's settings")
			me = "Bob Stone"
			profiles.Load()
			t.equal(profiles.Current(), "Alt Layout", "Bob: Alt Layout again")
			t.ok(not ns:IsModuleEnabled("farmGoals"), "its settings")
			me = "Cid New"
			profiles.Load()
			t.equal(profiles.Current(), "Default", "a new character: Default")
			me = "Bob Stone"
			profiles.Load()
			local users = "," .. table.concat(profiles.Characters("Default"), ",") .. ","
			t.ok(users:find(",Ann Lee,", 1, true) and users:find(",Cid New,", 1, true) and not users:find("Bob", 1, true),
				"who uses which: " .. users)
		end)

		t.test("Copy From another into this one; Reset to the defaults", function()
			t.ok(profiles.CopyFrom("Default"), "copied")
			t.equal(profiles.Current(), "Alt Layout", "still this one")
			t.ok(ns:IsModuleEnabled("farmGoals"), "with Default's settings")
			profiles.Reset()
			t.ok(not ns:IsModuleEnabled("farmGoals"), "reset: every feature off (the default)")
			t.equal(NraKitDB.questTrackerPosition, nil, "places forgotten")
			t.equal(#NraKitDB.farmGoalsData.goals, 1, "your goals still there")
			profiles.Switch("Default")
			t.ok(ns:IsModuleEnabled("farmGoals"), "Default untouched")
		end)

		t.test("Rename the one in use (not Default); Delete another (its characters to Default)", function()
			t.equal(select(2, profiles.Rename("Main")), "Default keeps its name.", "not Default")
			profiles.Switch("Alt Layout")
			t.equal(profiles.Rename("Alts"), "Alts", "renamed")
			t.equal(profiles.Current(), "Alts", "in use as Alts")
			t.equal(NraKitDB.profileOf[me], "Alts", "this character with it")
			t.ok(not profiles.Delete("Alts"), "not the one in use")
			t.ok(not profiles.Delete("Default"), "not Default")
			profiles.Switch("Default")
			NraKitDB.profileOf["Ann Lee"] = "Alts"
			t.ok(profiles.Delete("Alts"), "deleted")
			t.equal(NraKitDB.profileOf["Ann Lee"], "Default", "its characters back on Default")
			t.equal(table.concat(profiles.List(), ","), "Default", "just Default left")
		end)

		t.test("/nra profile: which one, and switching by name", function()
			profiles.New("Healer")
			wow.printed = {}
			SlashCmdList.NRAKIT("profile")
			t.ok(wow.printed[1]:find("Healer", 1, true) and wow.printed[1]:find("Default", 1, true), "the one in use, and the rest")
			SlashCmdList.NRAKIT("profile default")
			t.equal(profiles.Current(), "Default", "switched (any case)")
			wow.printed = {}
			SlashCmdList.NRAKIT("profile Nope")
			t.ok(wow.printed[1]:find("No profile called Nope", 1, true), "an unknown one: says so")
			t.noErrors()
		end)

		t.test("the Profiles page: in use, Use, New, Delete and Reset asking again", function()
			local function Action(action, name)
				return wow.findAll(function(frame)
					return rawget(frame, "profileAction") == action and rawget(frame, "profileName") == name and wow.visible(frame)
				end)[1]
			end
			local function Click(button)
				button.scripts.OnClick(button)
			end
			ns:OpenProfiles()
			t.ok(wow.visible(NraKitOptionsFrame), "the window, on Profiles")
			t.ok(Action("use", "Healer"), "Use on the other profile")
			t.ok(not Action("use", "Default"), "not on the one in use")
			Click(Action("use", "Healer"))
			t.equal(ns.profiles.Current(), "Healer", "switched")
			t.ok(wow.findAll(function(frame)
				local text = rawget(frame, "text")
				text = type(text) == "table" and rawget(text, "text") or text
				return text == "Profile: Healer" and wow.visible(frame)
			end)[1], "the sidebar says which")

			-- New, from the name box (a copy of the one in use).
			local box = wow.findAll(function(frame)
				local hint = rawget(frame, "hint")
				return type(hint) == "table" and rawget(hint, "text") == "Name" and wow.visible(frame)
			end)[1]
			t.ok(box, "the name box")
			wow.type(box, "Default")
			Click(wow.findAll(function(frame)
				return rawget(frame, "profileAction") == "new" and wow.visible(frame)
			end)[1])
			t.equal(ns.profiles.Current(), "Healer", "a name in use: not made")
			wow.type(box, "Tank")
			Click(wow.findAll(function(frame)
				return rawget(frame, "profileAction") == "new" and wow.visible(frame)
			end)[1])
			t.equal(ns.profiles.Current(), "Tank", "made, and in use")

			-- Delete asks again.
			Click(Action("delete", "Healer"))
			t.ok(ns.profiles.Exists("Healer"), "one click: still there")
			t.equal(Action("delete", "Healer"):GetText(), "Click Again", "it asks again")
			Click(Action("delete", "Healer"))
			t.ok(not ns.profiles.Exists("Healer"), "the second: deleted")

			-- Reset asks again too.
			ns:SetSetting("farmGoals", true)
			Click(Action("reset", "Tank"))
			t.ok(ns:IsModuleEnabled("farmGoals"), "one click: as it was")
			Click(Action("reset", "Tank"))
			t.ok(not ns:IsModuleEnabled("farmGoals"), "the second: back to the defaults")
			NraKitOptionsFrame:Hide()
			t.noErrors()
		end)
	end,
}
