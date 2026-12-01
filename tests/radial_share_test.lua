-- Radial Menus in chat (RadialMenusShare.lua): linking a ring, the link others see, asking for
-- it, the pieces it's sent in, and adding it (with the rings inside it) from the review window.

return {
	enable = { "radialMenus" },
	run = function(t, ns, wow)
		local radial, share = ns.radial, ns.radialShare
		local sent, timers = {}, {}
		C_ChatInfo.SendAddonMessage = function(prefix, message, channel, target)
			table.insert(sent, { prefix = prefix, message = message, channel = channel, target = target })
			return 0
		end
		C_Timer.After = function(_, callback)
			table.insert(timers, callback)
		end
		local function RunTimers()
			while #timers > 0 do
				local pending = timers
				timers = {}
				for _, callback in ipairs(pending) do
					callback()
				end
			end
		end
		local function Message(text, sender)
			wow.fire("CHAT_MSG_ADDON", "NraKitRing", text, "WHISPER", sender)
		end
		local function Sent(kind)
			local list = {}
			for _, message in ipairs(sent) do
				if message.message:sub(1, #kind + 1) == kind .. "\t" then
					table.insert(list, message)
				end
			end
			return list
		end
		wow.data.units.player = { name = "Nra", surname = "Brown" }

		local SPECIAL = "/cast [mod:shift] Blink; Frost Nova\n/say a || pipe, a \\ backslash\tand Æsir"
		local inner = radial.NewRing("Portals")
		radial.AddSlice(inner, { kind = "spell", id = 1953, name = "Blink" })
		local ring = radial.NewRing("Travel")
		radial.AddSlice(ring, { kind = "ring", id = inner.id })
		radial.AddSlice(ring, { kind = "macrotext", text = SPECIAL, label = "Escape" })
		radial.AddSlice(ring, { kind = "marker", id = 8, show = { combat = "combat", group = "group" } })
		radial.AddSlice(ring, { kind = "item", id = 6948, showText = "[nomounted]" })
		radial.AddSlice(ring, { kind = "nrakit", id = "tab:rings" })
		radial.SetQuick(ring, 3)
		radial.SetKey(ring, "ALT-T")

		t.test("the ring as text and back: the rings inside come along, keys stay yours", function()
			local rings = share.Decode(share.Encode(ring))
			t.equal(#rings, 2, "Travel and Portals")
			t.equal(rings[1].name, "Travel", "first, the shared one")
			t.equal(rings[1].quick, 3, "its quick slice")
			t.equal(rings[1].key, nil, "not its key")
			t.equal(rings[1].slices[1].kind, "ring", "the ring inside")
			t.equal(rings[1].slices[1].id, 2, "by its place in what's shared")
			t.equal(rings[2].slices[1].id, 1953, "Portals' Blink")
			t.equal(rings[1].slices[2].text, SPECIAL, "macro text exactly, tabs, new lines and all")
			t.equal(rings[1].slices[2].label, "Escape", "its name")
			t.equal(rings[1].slices[3].show.group, "group", "Show Only")
			t.equal(rings[1].slices[4].showText, "[nomounted]", "an OPie condition")
			t.equal(rings[1].slices[5].id, "tab:rings", "an NraKit window")
			t.equal(share.Decode("S\tspell\t116"), nil, "no ring: nothing")
			local odd = share.Decode("R\tOdd\t9\nS\tspell\t\nS\tnope\t1\nS\tring\t5\nS\tspell\t116")
			t.equal(#odd[1].slices, 1, "a slice without its spell, an unknown kind, a ring that didn't come: left out")
			t.equal(odd[1].quick, nil, "no quick slice past the end")
		end)

		t.test("a ring that fills itself goes as just that: it fills itself for whoever adds it", function()
			local quest = { id = 999, name = "Quest Items", auto = "questItems", slices = { { kind = "item", id = 5000 } } }
			local rings = share.Decode(share.Encode(quest))
			t.equal(rings[1].auto, "questItems", "fills itself")
			t.equal(#rings[1].slices, 0, "not your items")
			t.equal(share.Decode("R\tOdd\t\tnonsense")[1].auto, nil, "only kinds NraKit has")
		end)

		t.test("Share in Chat links it; others see a link", function()
			share.Link(ring)
			t.equal(wow.chatBox, "[NraKit ring: Travel]", "in the chat box")
			local line = wow.chat("CHAT_MSG_GUILD", "my travel ring: [NraKit ring: Travel]", "Nra Brown")
			t.ok(line:find("|Haddon:nrakit:ring:Nra Brown:Travel|h[NraKit ring: Travel]|h", 1, true), line)
		end)

		local pieces
		t.test("a linked ring is sent in numbered pieces; one not linked is refused", function()
			sent = {}
			Message("REQ\t1\tTravel", "Bob Stone")
			RunTimers()
			pieces = Sent("PART")
			t.ok(#pieces >= 1, "sent")
			for index, piece in ipairs(pieces) do
				t.ok(#piece.message <= 255, "fits in an addon message")
				t.ok(piece.message:find("^PART\t1\t" .. index .. "\t" .. #pieces .. "\t"), "numbered")
				t.equal(piece.target, "Bob Stone", "to whoever asked")
			end
			sent = {}
			Message("REQ\t2\tPortals", "Bob Stone")
			RunTimers()
			t.equal(#Sent("DENY"), 1, "Portals wasn't linked")
		end)

		t.test("clicking a link asks for it; the review shows it and Add Ring adds both rings", function()
			sent = {}
			wow.clickLink("addon:nrakit:ring:Angry Nra:Travel")
			local request = Sent("REQ")[1]
			t.ok(request, "asked")
			t.equal(request.target, "Angry Nra", "the one who linked it")
			local id = request.message:match("^REQ\t(%d+)\tTravel$")
			t.ok(id, "for that ring")
			for index = #pieces, 1, -1 do
				Message((pieces[index].message:gsub("^PART\t1\t", "PART\t" .. id .. "\t")), "Angry Nra")
			end
			t.ok(NraKitRingShareFrame and NraKitRingShareFrame:IsShown(), "review window")
			t.ok(wow.visible(NraKitRingShareFrame) and wow.findAll(function(frame)
				local text = rawget(frame, "text")
				return type(text) == "string" and text:find("macros", 1, true) and wow.visible(frame)
			end)[1], "warns it has macros")
			local count = #radial.Rings()
			t.ok(wow.click("Add 2 Rings"), "Add")
			t.equal(#radial.Rings(), count + 2, "two rings added")
			local added = radial.Rings()[count + 1]
			t.equal(added.name, "Travel 2", "a name you have already gets a number")
			t.equal(added.key, nil, "no key: yours to set")
			local addedInner = radial.Rings()[count + 2]
			t.equal(addedInner.name, "Portals 2", "the ring inside")
			t.equal(added.slices[1].id, addedInner.id, "points at the new one, not yours")
			t.equal(added.quick, 3, "the quick slice")
			NraKitRingsFrame:Hide()
			t.noErrors()
		end)

		t.test("clicking your own link opens the editor", function()
			wow.clickLink("addon:nrakit:ring:Nra Brown:Travel")
			t.ok(NraKitRingsFrame:IsShown(), "the editor")
			NraKitRingsFrame:Hide()
		end)
	end,
}
