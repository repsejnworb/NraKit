-- Notify's other triggers: Value (a number at least / at most an amount), Buff or Debuff, and
-- Event; how things that become true fire (once each time, after holding, what's true at the
-- start counts as seen), and their forms.

return {
	enable = { "notify" },
	run = function(t, ns, wow)
		local notify = ns.notify
		wow.data.units.player = { name = "Nra", surname = "Brown" }

		-- The game, as these tests set it.
		local game = { free = 10, health = 100, maxHealth = 100, mana = 50, auras = {}, taxi = false,
			cooldown = nil, quests = {}, subzone = "Goldshire", combat = false }
		C_Container.GetContainerNumFreeSlots = function(bag)
			return bag == 0 and game.free or 0, 0
		end
		C_Container.GetContainerNumSlots = function(bag)
			return bag == 0 and 16 or 0
		end
		UnitHealth = function()
			return game.health
		end
		UnitHealthMax = function()
			return game.maxHealth
		end
		UnitPower = function()
			return game.mana
		end
		UnitPowerMax = function()
			return 100
		end
		UnitAffectingCombat = function()
			return game.combat
		end
		C_UnitAuras.GetAuraDataBySpellName = function(_, name, filter)
			return filter == "HELPFUL" and game.auras[name] or nil
		end
		C_PaperDollInfo = { GetTemporaryEnchantmentInfo = function()
			return game.lure and { remainingTimeMs = game.lure * 1000 } or nil
		end }
		UnitOnTaxi = function()
			return game.taxi
		end
		C_Spell.GetSpellCooldown = function()
			return game.cooldown
		end
		C_QuestLog.GetNumQuestLogEntries = function()
			return #game.quests
		end
		C_QuestLog.GetInfo = function(index)
			return game.quests[index]
		end
		C_QuestLog.IsComplete = function(questID)
			for _, quest in ipairs(game.quests) do
				if quest.questID == questID then
					return quest.complete
				end
			end
		end
		GetSubZoneText = function()
			return game.subzone
		end
		C_Item.GetItemQualityByID = function(id)
			return id == 13468 and 4 or 1
		end
		C_Item.GetItemIconByID = function()
			return 134400
		end
		LOOT_ITEM_SELF = "You receive loot: %s."

		local function Clear()
			wipe(notify.Rules())
			notify.Changed()
			while #notify.card.Shown() > 0 do
				notify.card.Shown()[1]:Hide()
			end
			wipe(wow.printed)
		end
		local function Fired()
			local count = #wow.printed
			wipe(wow.printed)
			return count
		end
		local function Add(rule)
			rule.once, rule.cooldown = rule.once or false, rule.cooldown or 0
			return notify.Add(rule)
		end
		local function Wait(seconds)
			for _ = 1, seconds * 2 do
				wow.advance(0.5)
			end
		end
		local function Bags(free)
			game.free = free
			wow.fire("BAG_UPDATE_DELAYED")
		end

		t.test("Value: fires when it becomes true, not again until it has been false", function()
			Clear()
			Bags(10)
			Add({ type = "value", lines = { { value = "bagSlots", op = "atMost", amount = 2 } } })
			Bags(2)
			t.equal(Fired(), 1, "2 free: fires")
			local meter = rawget(notify.card.Shown()[1], "meters")[1]
			t.equal(rawget(rawget(meter, "value"), "text"), "2", "with a meter")
			Bags(1)
			t.equal(Fired(), 0, "still nearly full: not again")
			Bags(6)
			Bags(2)
			t.equal(Fired(), 1, "emptied, then nearly full again: again")
		end)

		t.test("Value: already true when it starts watching counts as seen", function()
			Clear()
			Bags(1)
			Add({ type = "value", lines = { { value = "bagSlots", op = "atMost", amount = 2 } } })
			Bags(1)
			t.equal(Fired(), 0, "full when saved (or logging in): quiet")
		end)

		t.test("Value: several lines all true (rested up), and for at least N seconds", function()
			Clear()
			game.health, game.mana = 40, 30
			local rule = Add({ type = "value", hold = 3, lines = {
				{ value = "health", op = "atLeast", amount = 100 },
				{ value = "power", op = "atLeast", amount = 100 },
			} })
			game.health = 100
			wow.fire("UNIT_HEALTH", "player")
			t.equal(Fired(), 0, "health full, mana not: no")
			game.mana = 100
			wow.fire("UNIT_POWER_UPDATE", "player")
			t.equal(Fired(), 0, "both full, but only just")
			Wait(4)
			t.equal(Fired(), 1, "after 3 seconds: fires")
			t.ok(rule.fired:find("Health and Mana or power", 1, true), "what fired it")
			game.health = 90
			wow.fire("UNIT_HEALTH", "target")
			t.equal(Fired(), 0, "someone else's health: not looked at")
		end)

		t.test("Value: unreadable now (secret) leaves it as it was", function()
			Clear()
			game.health = 50
			Add({ type = "value", lines = { { value = "health", op = "atMost", amount = 30 } } })
			game.health = nil
			wow.fire("UNIT_HEALTH", "player")
			game.health = 20
			wow.fire("UNIT_HEALTH", "player")
			t.equal(Fired(), 1, "fires once it can tell")
		end)

		t.test("Value: with a condition (out of combat), it waits for that too", function()
			Clear()
			Bags(10)
			game.combat = true
			Add({ type = "value", conditions = { combat = false }, lines = { { value = "bagSlots", op = "atMost", amount = 2 } } })
			Bags(2)
			t.equal(Fired(), 0, "in combat: no")
			game.combat = false
			Bags(2)
			t.equal(Fired(), 1, "out of combat: now")
		end)

		t.test("Buff gone; running out (as time passes); a weapon enchant ending", function()
			Clear()
			game.auras["Well Fed"] = { icon = 136000, expirationTime = 0 }
			local rule = Add({ type = "aura", on = "aura", name = "Well Fed", when = "gone" })
			wow.fire("UNIT_AURA", "player")
			t.equal(Fired(), 0, "you have it")
			game.auras["Well Fed"] = nil
			wow.fire("UNIT_AURA", "player")
			t.equal(Fired(), 1, "gone: fires")
			t.ok(rule.fired:find("Well Fed is gone", 1, true), "says so")
			t.equal(rawget(notify.card.Shown()[1], "icon"):GetTexture(), 136000, "with its icon (remembered)")

			Clear()
			game.auras["Arcane Intellect"] = { icon = 1, expirationTime = GetTime() + 200 }
			Add({ type = "aura", on = "aura", name = "Arcane Intellect", when = "ending", under = 60 })
			Wait(100)
			t.equal(Fired(), 0, "100s left: no")
			Wait(45)
			t.equal(Fired(), 1, "under a minute: fires")

			Clear()
			game.lure = 30
			Add({ type = "aura", on = "weapon", when = "gone" })
			Wait(1)
			game.lure = nil
			Wait(1)
			t.equal(Fired(), 1, "the lure ran out")
		end)

		t.test("Event: landed, entered combat, died", function()
			Clear()
			Add({ type = "event", events = { landed = true, combat = true, died = true } })
			game.taxi = true
			Wait(1)
			t.equal(Fired(), 0, "flying")
			game.taxi = false
			Wait(1)
			t.equal(Fired(), 1, "landed")
			wow.fire("PLAYER_REGEN_DISABLED")
			t.equal(Fired(), 1, "in combat")
			wow.fire("PLAYER_DEAD")
			t.equal(Fired(), 1, "died")
		end)

		t.test("Event: looted (yours, by name or quality), objective done, quest ready", function()
			Clear()
			Add({ type = "event", events = { loot = true }, quality = 3 })
			wow.fire("CHAT_MSG_LOOT", "You receive loot: |cffffffff|Hitem:2589::|h[Linen Cloth]|h|r.")
			t.equal(Fired(), 0, "common: no")
			wow.fire("CHAT_MSG_LOOT", "Bob receives loot: |cffa335ee|Hitem:13468::|h[Black Lotus]|h|r.")
			t.equal(Fired(), 0, "someone else's: no")
			wow.fire("CHAT_MSG_LOOT", "You receive loot: |cffa335ee|Hitem:13468::|h[Black Lotus]|h|r.")
			t.equal(Fired(), 1, "yours, epic: yes")

			Clear()
			Add({ type = "event", events = { objective = true, questReady = true } })
			wow.fire("UI_INFO_MESSAGE", 0, "Kobold Vermin slain: 3/8")
			t.equal(Fired(), 0, "3/8: no")
			wow.fire("UI_INFO_MESSAGE", 0, "Kobold Vermin slain: 8/8")
			t.equal(Fired(), 1, "8/8: yes")
			game.quests = { { questID = 1, title = "Done Already", complete = true }, { questID = 2, title = "Kobold Camp Cleanup" } }
			wow.fire("QUEST_LOG_UPDATE")
			t.equal(Fired(), 0, "complete when it started watching: no")
			game.quests[2].complete = true
			wow.fire("QUEST_LOG_UPDATE")
			t.equal(Fired(), 1, "now complete: yes")
		end)

		t.test("Event: entered a zone (with Only In Zone, just that one); a cooldown ready", function()
			Clear()
			Add({ type = "event", events = { zone = true }, zone = "Booty Bay" })
			wow.fire("ZONE_CHANGED")
			game.subzone = "Lakeshire"
			wow.fire("ZONE_CHANGED")
			t.equal(Fired(), 0, "Lakeshire: no")
			game.subzone = "Booty Bay"
			wow.fire("ZONE_CHANGED")
			t.equal(Fired(), 1, "Booty Bay: yes")

			Clear()
			Add({ type = "event", events = { cooldown = true }, spell = "Hearthstone" })
			game.cooldown = { isActive = false, duration = 0 }
			Wait(1)
			game.cooldown = { isActive = true, duration = 1.5 }
			Wait(1)
			game.cooldown = { isActive = false, duration = 0 }
			Wait(1)
			t.equal(Fired(), 0, "just the global cooldown: it was never cooling down")
			game.cooldown = { isActive = true, duration = 1800 }
			Wait(1)
			t.equal(Fired(), 0, "cooling down")
			game.cooldown = { isActive = false, duration = 0 }
			Wait(1)
			t.equal(Fired(), 1, "ready")
		end)

		t.test("the form: a Value, with lines", function()
			Clear()
			local menu
			MenuUtil.CreateContextMenu = function(_, generator)
				menu = wow.newMenu()
				generator(nil, menu)
			end
			ns:OpenNotify(true)
			t.ok(wow.click("New Notification"), "New Notification")
			t.ok(wow.click("Value"), "Value")
			t.ok(wow.findAll(function(frame)
				return type(frame.text) == "string" and frame.text:find("^Alert me .*each time") ~= nil and wow.visible(frame)
			end)[1], "a Value fires each time by default (bags nearly full again)")
			t.ok(wow.click("Add Condition"), "Add Condition")
			wow.menuEntry(wow.menuEntry(menu.entries, "For at Least...").entries, "10s").onClick()
			t.ok(wow.findAll(function(frame)
				return frame.text == "For at least 10s" and wow.visible(frame)
			end)[1], "shown as a chip")
			local amount = wow.findAll(function(frame)
				return rawget(frame, "fieldKey") == "amount" and wow.visible(frame)
			end)[1]
			wow.type(amount, "3")
			t.ok(wow.click("Add Line"), "Add Line")
			t.ok(wow.click("Health %"), "the new line's value")
			wow.menuEntry(menu.entries, "Reputation").onClick("reputation")
			t.ok(wow.click("Save"), "Save")
			t.ok(wow.findAll(function(frame)
				return wow.visible(frame) and frame.text == "Say which faction."
			end)[1], "a faction is needed")
			t.ok(wow.click("Remove"), "remove that line")
			t.ok(wow.click("Save"), "Save")
			local rule = notify.Rules()[1]
			t.equal(rule and rule.lines[1].amount, 3, "at most 3 free slots")
			t.equal(#rule.lines, 1, "one line")
			t.equal(rule.hold, 10, "for at least 10s")
			t.equal(rule.once, false, "each time")
			NraKitNotifyFrame:Hide()
		end)

		t.test("the form: an Event's own fields show when they matter; Chat's examples", function()
			Clear()
			ns:OpenNotify(true)
			t.ok(wow.click("New Notification"), "New Notification")
			t.ok(wow.click("Event"), "Event")
			t.equal(wow.click("Rare+"), false, "no quality until Looted is picked")
			t.ok(wow.click("Looted"), "Looted")
			t.ok(wow.click("Rare+"), "Rare+")
			t.ok(wow.click("Save"), "Save")
			local rule = notify.Rules()[1]
			t.ok(rule.events.loot and rule.events.landed and rule.quality == 3, "looted, rare and up")

			t.ok(wow.click("New Notification"), "another")
			t.ok(wow.click("Chat Message"), "Chat")
			t.ok(wow.click("Auction Sold"), "an example")
			t.ok(wow.click("Save"), "Save")
			rule = notify.Rules()[2]
			t.ok(rule.text and rule.text:find("buyer", 1, true) and rule.channels.system and not rule.channels.guild, "filled in")
			NraKitNotifyFrame:Hide()
		end)
	end,
}
