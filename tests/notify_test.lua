-- Notify: chat notifications (who, what, which chat), once (then Done, re-armed) or every
-- time (with a cooldown), only in a zone or on one character, and the window's form.

local THORSEN = "Time for my patrol.  I'll be back shortly." -- two spaces, as he says it

return {
	enable = { "notify" },
	run = function(t, ns, wow)
		local notify = ns.notify
		wow.data.units.player = { name = "Nra", surname = "Brown" }

		local function Printed(text)
			for _, line in ipairs(wow.printed) do
				if line:find(text, 1, true) then
					return true
				end
			end
			return false
		end
		local function Clear()
			wipe(notify.Rules())
			notify.Changed()
			wipe(wow.printed)
		end
		local THORSEN_GUID = "Creature-0-1-0-12-6732-0000"
		-- A chat event: text, sender, ..., the sender's GUID (12th).
		local function Say(event, text, sender, guid)
			wipe(wow.printed)
			wow.fire(event, text, sender, nil, nil, nil, nil, nil, nil, nil, nil, nil, guid)
		end
		-- The cards showing, and the text of a card's part.
		local function Cards()
			return notify.card.Shown()
		end
		local function Text(card, part)
			return rawget(rawget(card, part), "text")
		end
		-- Hides every card, and the ones waiting their turn.
		local function ClearCards()
			while #Cards() > 0 do
				Cards()[1]:Hide()
			end
		end
		-- Points at every list row (Edit, Re-arm and Delete show then).
		local function HoverRows()
			for _, frame in ipairs(wow.findAll(function(each)
				return rawget(each, "UpdateHover") ~= nil and wow.visible(each)
			end)) do
				rawset(frame, "mouseOver", true)
				frame:UpdateHover()
			end
		end
		local function Box(key)
			return wow.findAll(function(frame)
				return rawget(frame, "fieldKey") == key and wow.visible(frame)
			end)[1]
		end

		t.test("/nra notify from (your target): fires once when they speak, then waits in Done", function()
			Clear()
			wow.data.units.target = { name = "Private Thorsen", isPlayer = false }
			ns:RunSlashCommand("notify from")
			wow.data.units.target = nil
			local rule = notify.Rules()[1]
			t.equal(rule and rule.from, "Private Thorsen", "added from the target")
			t.ok(rule.once, "once")
			t.ok(rule.channels.npc and not rule.channels.guild, "an NPC: just NPC chat")

			Say("CHAT_MSG_MONSTER_SAY", "Move along.", "Guard Thomas")
			t.ok(not rule.done, "someone else talking: no")
			Say("CHAT_MSG_MONSTER_SAY", THORSEN, "Private Thorsen")
			t.ok(rule.done, "he spoke: done")
			t.ok(Printed("Private Thorsen says"), "the alert in chat")
			local card = Cards()[1]
			t.ok(card, "a card")
			t.equal(Text(card, "title"), "Private Thorsen", "who")
			t.equal(Text(card, "tag"), "NPC · Say", "where")
			t.ok(Text(card, "body"):find("\"Time for my patrol. I'll be back shortly.\"", 1, true), "what he said, in quotes")
			ClearCards()
			t.ok(rule.fired:find("Time for my patrol. I'll be back", 1, true), "Done keeps what he said")
			Say("CHAT_MSG_MONSTER_SAY", THORSEN, "Private Thorsen")
			t.equal(#wow.printed, 0, "done: not again")

			notify.Rearm(rule.id)
			Say("CHAT_MSG_MONSTER_SAY", THORSEN, "Private Thorsen")
			t.ok(rule.done, "re-armed: fires again")
		end)

		t.test("text: any case, any spaces; only in the chat picked", function()
			Clear()
			local rule = notify.New("chat")
			rule.text = "time for my PATROL. i'll"
			rule.channels = { npc = true }
			notify.Add(rule)
			Say("CHAT_MSG_GUILD", THORSEN, "Bob")
			t.ok(not rule.done, "guild isn't picked")
			Say("CHAT_MSG_MONSTER_YELL", THORSEN, "Private Thorsen")
			t.ok(rule.done, "matched")
		end)

		t.test("from: a player's first name matches First-Surname; your own messages never fire", function()
			Clear()
			local rule = notify.Add(notify.New("chat"))
			rule.from, rule.once = "Bob", false
			notify.Changed()
			Say("CHAT_MSG_GUILD", "hi", "Bobby-Smith")
			t.equal(#wow.printed, 0, "Bobby isn't Bob")
			Say("CHAT_MSG_GUILD", "hi", "Bob-Smith")
			t.ok(Printed("Bob Smith"), "Bob Smith")

			Clear()
			local mine = notify.New("chat")
			mine.text = "lf tank"
			notify.Add(mine)
			Say("CHAT_MSG_CHANNEL", "LF tank for Deadmines", "Nra-Brown")
			t.ok(not mine.done, "you said it: no")
			Say("CHAT_MSG_CHANNEL", "|cffffffffLF|r tank for |Hitem:1|h[Deadmines]|h", "Kel-Thar")
			t.ok(mine.done, "colour codes and links don't get in the way")
		end)

		t.test("a notification from you fires on your own messages (testing one)", function()
			Clear()
			local rule = notify.New("chat")
			rule.from, rule.once = "Nra Brown", false
			notify.Add(rule)
			Say("CHAT_MSG_SAY", "testing", "Nra-Brown")
			t.ok(Printed("Nra Brown"), "fired")
		end)

		t.test("the card: an NPC's portrait, your note; it stays while hovered, then goes", function()
			Clear()
			ClearCards()
			local rule = notify.New("chat")
			rule.from, rule.note = "Private Thorsen", "Follow him to the farm"
			notify.Add(rule)
			Say("CHAT_MSG_MONSTER_SAY", THORSEN, "Private Thorsen", THORSEN_GUID)
			local card = Cards()[1]
			t.equal(rawget(card, "model").shown, true, "a portrait")
			t.equal(Text(card, "note"), "Follow him to the farm", "the note")
			rawset(card, "mouseOver", true)
			for _ = 1, 15 do
				wow.advance(1)
			end
			t.ok(card:IsShown(), "hovered: stays")
			rawset(card, "mouseOver", false)
			for _ = 1, 3 do
				wow.advance(1)
			end
			t.ok(not card:IsShown(), "then goes")
		end)

		t.test("a card goes on right-click, or with its X", function()
			Clear()
			ClearCards()
			local rule = notify.New("chat")
			rule.text, rule.once, rule.cooldown = "hello", false, 0
			notify.Add(rule)
			Say("CHAT_MSG_SAY", "hello", "Bob")
			local card = Cards()[1]
			card.scripts.OnMouseUp(card, "LeftButton")
			t.ok(card:IsShown(), "a left click doesn't")
			card.scripts.OnMouseUp(card, "RightButton")
			t.ok(not card:IsShown(), "right-click: gone")
			Say("CHAT_MSG_SAY", "hello", "Bob")
			card = Cards()[1]
			local close = rawget(card, "close")
			close.scripts.OnClick(close)
			t.ok(not card:IsShown(), "the X: gone")
		end)

		t.test("anyone, anything: any message in the chat picked (any whisper)", function()
			Clear()
			ns:OpenNotify(true)
			t.ok(wow.click("New Notification"), "New Notification")
			for _, chip in ipairs({ "NPCs", "Say", "Yell", "Emote", "Party & Raid", "Guild", "Channels", "System", "Whispers" }) do
				t.ok(wow.click(chip), chip .. " off")
			end
			t.ok(wow.click("Save"), "Save")
			t.equal(#notify.Rules(), 0, "no chat picked: not added")
			t.ok(wow.click("Whispers"), "Whispers on")
			t.ok(wow.click("Say"), "and Say")
			t.ok(wow.click("Save"), "Save")
			local rule = notify.Rules()[1]
			t.ok(rule and not rule.from and not rule.text, "added, with neither")
			t.equal(notify.Describe(rule), "Any message", "described")
			Say("CHAT_MSG_GUILD", "hi", "Bob")
			t.ok(not rule.done, "guild: no")
			Say("CHAT_MSG_SAY", "hi", "Nra-Brown")
			t.ok(not rule.done, "your own say: no")
			Say("CHAT_MSG_WHISPER", "hi", "Nra-Brown")
			t.ok(rule.done, "a whisper to yourself (testing it)")
			NraKitNotifyFrame:Hide()
			ClearCards()
		end)

		t.test("the chats: All and None, and Shift-click for only that one", function()
			Clear()
			ns:OpenNotify(true)
			t.ok(wow.click("New Notification"), "New Notification")
			t.ok(wow.click("None"), "None")
			t.ok(wow.click("Save"), "Save")
			t.equal(#notify.Rules(), 0, "none picked: can't save")
			t.ok(wow.click("All"), "All")
			IsShiftKeyDown = function()
				return true
			end
			t.ok(wow.click("Whispers"), "Shift-click Whispers")
			IsShiftKeyDown = function()
				return false
			end
			t.ok(wow.click("Save"), "Save")
			local channels = notify.Rules()[1].channels
			local picked = {}
			for key in pairs(channels) do
				table.insert(picked, key)
			end
			t.equal(table.concat(picked, ","), "whisper", "only whispers")
			NraKitNotifyFrame:Hide()
		end)

		t.test("Say, Yell and Emote are separate; an old Say & Yell gets all three", function()
			Clear()
			local rule = notify.New("chat")
			rule.channels, rule.once, rule.cooldown = { say = true }, false, 0
			notify.Add(rule)
			Say("CHAT_MSG_EMOTE", "waves", "Bob")
			t.equal(#wow.printed, 0, "an emote isn't Say")
			Say("CHAT_MSG_YELL", "hey", "Bob")
			t.equal(#wow.printed, 0, "nor a yell")
			Say("CHAT_MSG_SAY", "hey", "Bob")
			t.ok(Printed("Bob"), "a say is")

			Clear()
			local old = notify.New("chat")
			old.channels, old.once, old.cooldown = { nearby = true }, false, 0
			notify.Add(old)
			t.ok(old.channels.say and old.channels.yell and old.channels.emote and not old.channels.nearby, "upgraded")
			Say("CHAT_MSG_TEXT_EMOTE", "Bob waves at you.", "Bob")
			t.ok(Printed("Bob"), "and fires as before")
			ClearCards()
		end)

		t.test("conditions: only while AFK, out of combat...", function()
			Clear()
			ClearCards()
			local afk, combat = false, false
			UnitIsAFK = function()
				return afk
			end
			UnitAffectingCombat = function()
				return combat
			end
			local rule = notify.New("chat")
			rule.text, rule.once, rule.cooldown = "psst", false, 0
			rule.conditions = { afk = true, combat = false }
			notify.Add(rule)
			Say("CHAT_MSG_WHISPER", "psst", "Bob")
			t.equal(#wow.printed, 0, "not AFK: no")
			afk = true
			Say("CHAT_MSG_WHISPER", "psst", "Bob")
			t.ok(Printed("Bob"), "AFK: yes")
			combat = true
			Say("CHAT_MSG_WHISPER", "psst", "Bob")
			t.equal(#wow.printed, 0, "in combat: no")
			t.ok(select(2, notify.Describe(rule)):find("While AFK · Out of combat", 1, true), "the list says so")
			ClearCards()
		end)

		t.test("how long a card shows: Notify's option, or the notification's own", function()
			Clear()
			ClearCards()
			NraKitDB.alertsDuration = 5
			local rule = notify.New("chat")
			rule.text, rule.once, rule.cooldown = "hey", false, 0
			notify.Add(rule)
			Say("CHAT_MSG_SAY", "hey", "Bob")
			local card = Cards()[1]
			for _ = 1, 6 do
				wow.advance(1)
			end
			t.ok(not card:IsShown(), "gone after the option's 5s")
			rule.showFor = 15
			Say("CHAT_MSG_SAY", "hey", "Bob")
			card = Cards()[1]
			for _ = 1, 10 do
				wow.advance(1)
			end
			t.ok(card:IsShown(), "its own 15s: still up after 10")
			ClearCards()
			NraKitDB.alertsDuration = 8
		end)

		t.test("the form's Shown For: a slider for its own time, or Default", function()
			Clear()
			ns:OpenNotify(true)
			t.ok(wow.click("New Notification"), "New Notification")
			local slider = wow.findAll(function(frame)
				return rawget(frame, "onValueChanged") ~= nil
			end)[1]
			local function DefaultChip()
				return wow.findAll(function(frame)
					local text = rawget(frame, "text")
					return type(text) == "table" and rawget(text, "text") == "Default (8s)" and wow.visible(frame)
				end)[1]
			end
			t.equal(rawget(DefaultChip(), "isSelected"), true, "Default to start with")
			slider.onValueChanged(13.2)
			t.equal(rawget(DefaultChip(), "isSelected"), false, "moving the slider: its own time")
			wow.type(Box("text"), "hey")
			t.ok(wow.click("Save"), "Save")
			t.equal(notify.Rules()[1].showFor, 13, "13 seconds, its own")
			HoverRows()
			t.ok(wow.click("Edit"), "Edit")
			t.ok(wow.click("Default (8s)"), "Default")
			t.ok(wow.click("Save"), "Save")
			t.equal(notify.Rules()[1].showFor, nil, "back to Alerts' time")
			for _, frame in ipairs(wow.findAll(function(each)
				return rawget(each, "UpdateHover") ~= nil
			end)) do
				rawset(frame, "mouseOver", false)
			end
			NraKitNotifyFrame:Hide()
		end)

		t.test("cards: three at once, more wait their turn", function()
			Clear()
			ClearCards()
			local rule = notify.New("chat")
			rule.text, rule.once, rule.cooldown = "wts", false, 0
			notify.Add(rule)
			for index = 1, 4 do
				Say("CHAT_MSG_CHANNEL", "WTS " .. index, "Seller" .. index)
			end
			t.equal(#Cards(), 3, "three")
			Cards()[1]:Hide()
			t.equal(#Cards(), 3, "the fourth takes its place")
			t.equal(Text(Cards()[3], "title"), "Seller4", "the fourth")
			ClearCards()
		end)

		t.test("a player's class icon and colour; an NPC's emote names them", function()
			Clear()
			ClearCards()
			CLASS_ICON_TCOORDS = { ROGUE = { 0.5, 0.75, 0, 0.25 } }
			RAID_CLASS_COLORS = { ROGUE = { r = 1, g = 0.96, b = 0.41 } }
			GetPlayerInfoByGUID = function()
				return "Rogue", "ROGUE"
			end
			local rule = notify.New("chat")
			rule.text, rule.once = "lf tank", false
			notify.Add(rule)
			Say("CHAT_MSG_CHANNEL", "LF tank", "Kel-Thar", "Player-1-0ABC")
			local card = Cards()[1]
			t.equal(rawget(card, "model").shown, false, "no portrait")
			t.equal(rawget(card, "icon"):GetTexture(), "Interface\\TargetingFrame\\UI-Classes-Circles", "their class icon")
			ClearCards()

			Clear()
			local emote = notify.New("chat")
			emote.text = "run away"
			notify.Add(emote)
			Say("CHAT_MSG_MONSTER_EMOTE", "%s attempts to run away in fear!", "Kobold Vermin", "Creature-0-1-0-12-6-0000")
			t.ok(emote.fired:find("Kobold Vermin attempts to run away", 1, true), "%s is who")
			ClearCards()
		end)

		t.test("its own sound, or the default (only while that's on)", function()
			Clear()
			ClearCards()
			local rule = notify.New("chat")
			rule.text, rule.once, rule.cooldown = "ding", false, 0
			notify.Add(rule)
			NraKitDB.notifySound = false
			wipe(wow.played)
			Say("CHAT_MSG_SAY", "ding", "Bob")
			t.equal(#wow.played, 0, "default sound off: quiet")
			rule.sound = "kit:READY_CHECK"
			Say("CHAT_MSG_SAY", "ding", "Bob")
			t.equal(#wow.played, 1, "its own sound plays anyway")
			rule.sound = "none"
			NraKitDB.notifySound = true
			wipe(wow.played)
			Say("CHAT_MSG_SAY", "ding", "Bob")
			t.equal(#wow.played, 0, "None: quiet")
			ClearCards()
		end)

		t.test("Move: drag the alerts somewhere else", function()
			notify.card.Move()
			local mover = wow.findAll(function(frame)
				return frame.scripts.OnDragStop ~= nil and wow.visible(frame) and rawget(frame, "parent") == NraKitAlertsAnchor
			end)[1]
			t.ok(mover, "shown")
			mover.scripts.OnDragStop(mover)
			t.ok(NraKitDB.alertsPosition, "saved")
			t.ok(wow.click("Done"), "Done")
		end)

		t.test("every time: not again within its cooldown", function()
			Clear()
			local rule = notify.New("chat")
			rule.text, rule.once, rule.cooldown = "wts", false, 60
			notify.Add(rule)
			Say("CHAT_MSG_CHANNEL", "WTS stuff", "Seller")
			t.ok(Printed("Seller"), "first")
			Say("CHAT_MSG_CHANNEL", "WTS stuff", "Seller")
			t.equal(#wow.printed, 0, "within the cooldown: quiet")
			wow.advance(61)
			Say("CHAT_MSG_CHANNEL", "WTS stuff", "Seller")
			t.ok(Printed("Seller"), "after it: again")
			t.ok(not rule.done, "never done")
		end)

		t.test("only in a zone; only on one character", function()
			Clear()
			local rule = notify.New("chat")
			rule.text, rule.zone = "patrol", "Westfall"
			notify.Add(rule)
			Say("CHAT_MSG_MONSTER_SAY", THORSEN, "Private Thorsen")
			t.ok(not rule.done, "in Elwynn Forest: no")
			rule.zone = "elwynn forest"
			Say("CHAT_MSG_MONSTER_SAY", THORSEN, "Private Thorsen")
			t.ok(rule.done, "in its zone")

			Clear()
			local other = notify.New("chat")
			other.text, other.character = "patrol", "Alt Brown"
			notify.Add(other)
			Say("CHAT_MSG_MONSTER_SAY", THORSEN, "Private Thorsen")
			t.ok(not other.done, "another character's")
		end)

		t.test("secret messages are skipped", function()
			Clear()
			local rule = notify.New("chat")
			rule.text = "patrol"
			notify.Add(rule)
			local real = issecretvalue
			issecretvalue = function()
				return true
			end
			Say("CHAT_MSG_MONSTER_SAY", THORSEN, "Private Thorsen")
			issecretvalue = real
			t.ok(not rule.done, "skipped")
		end)

		t.test("the module off: nothing listens", function()
			Clear()
			local rule = notify.New("chat")
			rule.text = "patrol"
			notify.Add(rule)
			ns:SetSetting("notify", false)
			Say("CHAT_MSG_MONSTER_SAY", THORSEN, "Private Thorsen")
			t.ok(not rule.done, "off")
			ns:SetSetting("notify", true)
			Say("CHAT_MSG_MONSTER_SAY", THORSEN, "Private Thorsen")
			t.ok(rule.done, "on again")
		end)

		t.test("while Notifications is off, opening it shows the page saying so, which turns it on", function()
			Clear()
			ns:SetSetting("notify", false)
			ns:RunSlashCommand("notify text patrol")
			local rule = notify.Rules()[1]
			t.ok(rule, "a quick add still adds")
			t.ok(NraKitFeatureOffFrame:IsShown(), "and opens the page saying Notify is off")
			t.equal(wow.click("New Notification"), false, "not the list")
			Say("CHAT_MSG_MONSTER_SAY", THORSEN, "Private Thorsen")
			t.ok(not rule.done, "off: nothing fires")
			t.ok(wow.click("Turn on Notifications"), "it offers to turn it on")
			t.ok(ns:IsModuleEnabled("notify"), "on")
			t.ok(NraKitNotifyFrame:IsShown() and not NraKitFeatureOffFrame:IsShown(), "the window in its place")
			t.ok(wow.click("New Notification"), "the list")
			Say("CHAT_MSG_MONSTER_SAY", THORSEN, "Private Thorsen")
			t.ok(rule.done, "fires")
			NraKitNotifyFrame:Hide()
		end)

		t.test("the window: a new notification from the form, re-armed from Done", function()
			Clear()
			ns:OpenNotify(true)
			t.ok(wow.click("New Notification"), "New Notification")
			local menu
			MenuUtil.CreateContextMenu = function(_, generator)
				menu = wow.newMenu()
				generator(nil, menu)
			end
			wow.type(Box("from"), "Private Thorsen")
			wow.type(Box("text"), "time for my patrol")
			t.ok(wow.click("Party & Raid"), "a chat chip (off)")
			t.ok(wow.click("Every Time"), "every time")
			t.ok(wow.click("1 min"), "how often: its dropdown")
			wow.menuEntry(menu.entries, "5 min").onClick(300)
			t.equal(Box("from"):GetText(), "Private Thorsen", "what's typed stays when a chip redraws the form")
			-- Only when: Add Condition's menu, then chips (clicking one removes it).
			t.ok(wow.click("Add Condition"), "Add Condition")
			wow.menuEntry(menu.entries, "In Another Zone...").onClick()
			wow.type(Box("zone"), "Elwynn Forest")
			t.ok(wow.click("Add Condition"), "Add Condition")
			wow.menuEntry(menu.entries, "While AFK").onClick()
			t.ok(wow.click("Add Condition"), "another")
			wow.menuEntry(menu.entries, "Mounted").onClick()
			t.ok(wow.click("Mounted"), "a chip: removed")
			t.equal(Box("from"):GetText(), "Private Thorsen", "what's typed stays")
			local sentence = rawget(NraKitNotifyFrame, "body") and wow.findAll(function(frame)
				return type(frame.text) == "string" and frame.text:find("^Alert me") ~= nil and wow.visible(frame)
			end)[1]
			t.ok(sentence and sentence.text:find("Private Thorsen", 1, true) and sentence.text:find("while AFK", 1, true),
				"read back in words")
			t.ok(wow.click("Save"), "Save")
			local rule = notify.Rules()[1]
			t.equal(rule and rule.text, "time for my patrol", "added")
			t.ok(not rule.once, "every time")
			t.equal(rule.cooldown, 300, "at most every 5 minutes")
			t.ok(not rule.channels.group and rule.channels.npc, "without party and raid")
			t.equal(rule.zone, "Elwynn Forest", "the zone")
			t.equal(rule.zoneTyping, nil, "(the form's own state isn't saved)")
			t.equal(rule.conditions.afk, true, "only while AFK")
			t.equal(rule.conditions.mounted, nil, "not mounted (removed)")

			t.equal(wow.click("Edit"), false, "Edit shows only while pointing at it")
			HoverRows()
			t.ok(wow.click("Edit"), "Edit")
			t.ok(wow.click("Once"), "once")
			t.ok(wow.click("In Elwynn Forest"), "the zone's chip: removed")
			t.ok(wow.click("Save"), "Save")
			rule = notify.Rules()[1]
			t.ok(rule.once and not rule.zone, "changed")

			Say("CHAT_MSG_MONSTER_SAY", THORSEN, "Private Thorsen")
			t.ok(rule.done, "fired")
			t.ok(wow.click("Done (1)"), "the Done tab")
			HoverRows()
			t.ok(wow.click("Re-arm"), "Re-arm")
			t.ok(not rule.done, "waiting again")
			Say("CHAT_MSG_MONSTER_SAY", THORSEN, "Private Thorsen")
			t.ok(wow.click("Clear Done"), "Clear Done")
			t.equal(#notify.Rules(), 0, "cleared")
		end)
	end,
}
