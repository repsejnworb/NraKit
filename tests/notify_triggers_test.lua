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
			t.equal(Fired(), 0, "gone just now: not yet (a refresh can drop it for a moment)")
			Wait(3)
			t.equal(Fired(), 1, "still gone 2s later: fires")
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
			Wait(3)
			t.equal(Fired(), 1, "the lure ran out")
		end)

		t.test("in combat (auras secret): not 'gone' by mistake; followed by its instance; the countdown", function()
			Clear()
			local secret = false
			C_Secrets = { ShouldAurasBeSecret = function()
				return secret
			end }
			-- While secret, lookups give nothing for a secret aura, and reading by index raises.
			C_UnitAuras.GetAuraDataBySpellName = function(_, name, filter)
				return not secret and filter == "HELPFUL" and game.auras[name] or nil
			end
			C_UnitAuras.GetPlayerAuraBySpellID = function()
				return nil
			end
			C_UnitAuras.GetAuraDataByIndex = function()
				assert(not secret, "Auras cannot be accessed when secret")
			end
			game.auras["Battle Shout"] = { auraInstanceID = 7, spellId = 6673, icon = 132333,
				expirationTime = GetTime() + 120, duration = 120 }
			local gone = Add({ type = "aura", on = "aura", name = "Battle Shout", when = "gone" })
			local ending = Add({ type = "aura", on = "aura", name = "Battle Shout", when = "ending", under = 60 })
			wow.fire("UNIT_AURA", "player", {})
			secret = true
			wow.fire("UNIT_AURA", "player", { updatedAuraInstanceIDs = { 99 }, removedAuraInstanceIDs = { 98 } })
			t.equal(gone.fired, nil, "someone else's aura changing: not 'gone' (it can't be looked up, but it's there)")
			Wait(65)
			t.ok(ending.fired and ending.fired:find("Battle Shout", 1, true), "under a minute left, from the end time noted before")
			local card = notify.card.Shown()[#notify.card.Shown()]
			t.equal(rawget(rawget(card, "title"), "text"), "Battle Shout: 55s left", "the card says how long")
			wow.advance(1)
			t.equal(rawget(rawget(card, "title"), "text"), "Battle Shout: 54s left", "and counts down")
			for _ = 1, 8 do
				wow.advance(1)
			end
			t.ok(not card:IsShown(), "shown for the usual time, not until it runs out")
			ending.fired = nil
			wow.fire("UNIT_AURA", "player", { updatedAuraInstanceIDs = { 7 } })
			Wait(10)
			t.equal(ending.fired, nil, "cast again: a full two minutes from now")
			wow.fire("UNIT_AURA", "player", { removedAuraInstanceIDs = { 7 } })
			Wait(3)
			t.ok(gone.fired and gone.fired:find("Battle Shout is gone", 1, true), "its instance removed: gone")
			t.equal(#notify.AurasOnYou(), 0, "suggestions don't read auras by index while secret")
			secret = false
			C_Secrets = nil
		end)

		t.test("a loading screen (zoning, a boat): not 'gone' while the game rebuilds your auras", function()
			Clear()
			game.auras["Well-Rested"] = { icon = 1, expirationTime = 0 }
			local rule = Add({ type = "aura", on = "aura", name = "Well-Rested", when = "gone" })
			wow.fire("UNIT_AURA", "player")
			wow.fire("PLAYER_LEAVING_WORLD")
			game.auras["Well-Rested"] = nil -- the game hasn't put them back yet
			wow.fire("PLAYER_ENTERING_WORLD")
			wow.fire("UNIT_AURA", "player", { isFullUpdate = true })
			Wait(2)
			game.auras["Well-Rested"] = { icon = 1, expirationTime = 0 } -- back
			Wait(3)
			wow.fire("UNIT_AURA", "player")
			t.equal(rule.fired, nil, "it was there all along: no alert")
			game.auras["Well-Rested"] = nil
			wow.fire("UNIT_AURA", "player")
			Wait(3)
			t.ok(rule.fired, "really gone later: it fires")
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

		t.test("autocomplete: a buff's name from what's on you, seen before, then every spell", function()
			Clear()
			NraKitDB.notifySeenAuras = nil
			C_UnitAuras.GetAuraDataByIndex = function(_, index, filter)
				if filter == "HELPFUL" and index == 1 then
					return { name = "Well Fed", icon = 136000 }
				end
			end
			-- Notify remembers what lands on you.
			wow.fire("UNIT_AURA", "player", { addedAuras = { { name = "Wellspring Blessing", icon = 1 } } })
			t.equal(NraKitDB.notifySeenAuras[1].name, "Wellspring Blessing", "remembered")
			-- Every spell: read a chunk per frame, only matches kept.
			local SPELLS = { [100] = "Well of Souls", [200] = "Farewell", [300] = "Fireball" }
			C_Spell.GetSpellName = function(id)
				return SPELLS[id]
			end
			C_Spell.GetSpellTexture = function()
				return 2
			end
			ns:OpenNotify(true)
			t.ok(wow.click("New Notification"), "New Notification")
			t.ok(wow.click("Buff or Debuff"), "Buff or Debuff")
			local box = wow.findAll(function(frame)
				return rawget(frame, "fieldKey") == "name" and wow.visible(frame)
			end)[1]
			box:SetFocus()
			wow.type(box, "wel")
			local function Suggested()
				local list = rawget(box, "autocomplete")
				local texts = {}
				for _, row in ipairs(rawget(list, "rows")) do
					if row:IsShown() and list:IsShown() then
						table.insert(texts, rawget(rawget(row, "text"), "text"))
					end
				end
				return table.concat(texts, ", ")
			end
			t.equal(Suggested(), "Well Fed, Wellspring Blessing", "on you, then seen before (spells still being read)")
			for _ = 1, 40 do
				wow.advance(0.05)
			end
			t.equal(Suggested(), "Well Fed, Wellspring Blessing, Well of Souls, Farewell", "then spells: starting with it first")
			box.scripts.OnArrowPressed(box, "DOWN")
			box.scripts.OnArrowPressed(box, "DOWN")
			box.scripts.OnEnterPressed(box)
			t.equal(box:GetText(), "Wellspring Blessing", "picked with the arrows and Enter")
			NraKitNotifyFrame:Hide()
		end)

		t.test("autocomplete: factions (also ones folded away) and professions", function()
			Clear()
			NraKitDB.notifyFactions = { ["Timbermaw Hold"] = 576 }
			C_Reputation = { GetNumFactions = function()
				return 1
			end, GetFactionDataByIndex = function()
				return { name = "Stormwind", factionID = 72 }
			end, GetFactionDataByID = function(id)
				return { reaction = id == 576 and 6 or 4 }
			end }
			local rule = notify.New("value")
			rule.lines = { { value = "reputation", op = "atLeast", amount = 6, param = "timbermaw hold" } }
			t.equal(notify.Validate(rule), nil, "a faction seen before, though not in the list now")
			t.equal(rule.lines[1].paramID, 576, "its ID")
			local value
			for _, each in ipairs(notify.Type("value").values) do
				if each.key == "reputation" then
					value = each
				end
			end
			local items = value.param.Suggest("st")
			t.equal(items[1] and items[1].text, "Stormwind", "suggested")
		end)

		t.test("the list: each row its icon, its kind, the notification in words, its mood", function()
			Clear()
			NraKitDB.notifySeenAuras = { { name = "Well Fed", icon = 136000 } }
			Add({ type = "aura", on = "aura", name = "Well Fed", when = "gone" })
			ns:OpenNotify(true)
			local row = wow.findAll(function(frame)
				return rawget(frame, "UpdateHover") ~= nil and wow.visible(frame)
			end)[1]
			t.equal(rawget(row, "icon"):GetTexture(), 136000, "the buff's icon")
			t.equal(rawget(rawget(row, "eyebrow"), "text"), "BUFF OR DEBUFF", "its kind")
			t.equal(rawget(rawget(row, "text"), "text"), "|cffffd100Well Fed|r is |cffffd100gone|r", "in words")
			t.ok(not rawget(row, "action"):IsShown(), "Edit only while pointing at it")
			NraKitNotifyFrame:Hide()
		end)

		t.test("autocomplete everywhere a game thing is named: cooldowns, items, zones, who's speaking", function()
			Clear()
			-- Your spellbook: Charge (a spell), and a passive that isn't a cooldown.
			C_SpellBook = {
				GetNumSpellBookSkillLines = function()
					return 1
				end,
				GetSpellBookSkillLineInfo = function()
					return { itemIndexOffset = 0, numSpellBookItems = 2 }
				end,
				GetSpellBookItemInfo = function(index)
					return index == 1 and { name = "Charge", spellID = 100, iconID = 1 }
						or { name = "Charging Mastery", spellID = 101, isPassive = true }
				end,
			}
			-- Your bags: a Hearthstone (usable) and Linen Cloth.
			local BAG = { [1] = 6948, [2] = 2589 }
			local NAMES = { [6948] = "Hearthstone", [2589] = "Linen Cloth" }
			C_Container.GetContainerNumSlots = function(bag)
				return bag == 0 and 2 or 0
			end
			C_Container.GetContainerItemInfo = function(bag, slot)
				return bag == 0 and BAG[slot] and { itemID = BAG[slot], iconFileID = 7 } or nil
			end
			C_Item.GetItemNameByID = function(id)
				return NAMES[id]
			end
			C_Item.GetItemSpell = function(id)
				return id == 6948 and "Hearthstone" or nil
			end
			local function Texts(items)
				local texts = {}
				for _, item in ipairs(items) do
					table.insert(texts, item.text)
				end
				return table.concat(texts, ", ")
			end
			local fields = {}
			for _, field in ipairs(notify.Type("event").fields) do
				fields[field.key] = field
			end
			t.equal(Texts(fields.spell.suggest("cha")), "Charge", "Cooldown Of: your spells, not passives")
			t.equal(Texts(fields.spell.suggest("hea")), "Hearthstone", "and usable items")
			t.equal(Texts(fields.item.suggest("lin")), "Linen Cloth", "Looted: items in your bags")

			-- Zones you've been in, and NPCs who spoke near you (remembered while it's on).
			game.subzone = "Lakeshire"
			wow.fire("ZONE_CHANGED")
			game.subzone = "Goldshire"
			t.equal(Texts(notify.SuggestZone("lake")), "Lakeshire", "a zone you've been in")
			wow.fire("CHAT_MSG_MONSTER_SAY", "Time for my patrol.", "Private Thorsen")
			local from
			for _, field in ipairs(notify.Type("chat").fields) do
				if field.key == "from" then
					from = field
				end
			end
			t.equal(Texts(from.suggest("thor")), "Private Thorsen", "From: an NPC who spoke near you")
			C_SpellBook = nil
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
