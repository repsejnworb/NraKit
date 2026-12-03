-- Features in beta (module stage = "beta"): a BETA badge on their card and in their own window,
-- "(Beta)" on Blizzard's page, and one chat line the first time they're turned on.

return {
	enable = {},
	run = function(t, ns, wow)
		-- No feature is in beta right now: mark one for these tests.
		ns.modules.notify.stage = "beta"
		local function Badges()
			return wow.findAll(function(frame)
				local text = rawget(frame, "text")
				return type(text) == "table" and rawget(text, "text") == "BETA" and wow.visible(frame)
			end)
		end

		t.test("a feature marked beta is in beta", function()
			t.ok(ns:IsBeta("notify"), "marked")
			t.ok(not ns:IsBeta("sellList"), "others aren't")
		end)

		t.test("its card has a BETA badge", function()
			ns:OpenSettings("Notifications", "notify")
			t.ok(#Badges() >= 1, "a badge")
			NraKitOptionsFrame:Hide()
		end)

		t.test("turned on: one line saying it's in beta (once), then a badge in its window", function()
			wipe(wow.printed)
			ns:SetSetting("notify", true)
			local said = table.concat(wow.printed, "\n")
			t.ok(said:find("beta", 1, true) and said:find("/nra debug notify", 1, true), "says so, and how to help")
			ns:SetSetting("notify", false)
			wipe(wow.printed)
			ns:SetSetting("notify", true)
			t.equal(#wow.printed, 0, "only the first time")
			ns:OpenNotify(true)
			t.ok(#Badges() >= 1, "a badge in its window")
			NraKitNotifyFrame:Hide()
		end)
	end,
}
