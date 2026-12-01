local _, ns = ...

-- The ring editor (/nra rings), a tab of NraKit's window.
--   Left: your rings as cards (their key, their first slices), New Ring, Import from OPie (with
--   OPie loaded) and Settings.
--   Right, the ring you picked: its name as the title and its key as a keycap (click to set);
--   "..." has Share in Chat, Duplicate and Delete. Under that the ring itself, big, with a "+"
--   where the next slice goes; one search box under it finds spells, items, mounts, toys,
--   macros, raid markers, rings and NraKit's windows at once (More... has them too, and Macro
--   Text). Drop things on the ring to add them, drag slices round to move them.
--   The inspector on the right: the ring's own settings (Default: Radial Menus' settings, its
--   own in gold), or, with a slice picked, that slice: change, name, icon, Show Only, tap slice,
--   remove.
-- Changes are saved as you make them.

local UI = ns.UI
local radial = ns.radial
local WIDTH, HEIGHT = UI.WINDOW_WIDTH, UI.WINDOW_HEIGHT
local PAD = UI.PAD
local LEFT_WIDTH = 210
local CARD_HEIGHT = 50
local CARD_ICONS = 8
local RIGHT_WIDTH = WIDTH - LEFT_WIDTH - 1
local INSPECTOR_WIDTH = 230
local STAGE_WIDTH = RIGHT_WIDTH - INSPECTOR_WIDTH - 1
local HEADER_HEIGHT = 50
local PREVIEW_HEIGHT = 320
local SELECT_WIDTH = INSPECTOR_WIDTH - 2 * UI.PAD
local ROW_STEP = 44 -- an inspector row: its label, its dropdown under it

local frame, list, right, empty, status, confirm
local titleBox, keyButton, moreButton
local preview, view, search, addButton, macroCancel, searchError
local ringPanel, slicePanel
local ringSelects = {}
local showChips = {}
local cardPool = UI.CreatePool()
local selectedID, selectedSlice
local capturing, dragging
local macroMode -- the search box takes macro text (More... > Macro Text, or changing one)
local replacing -- the slice the search box replaces (Change...), by index
local notice -- { text, r, g, b }: something to say until another ring is picked
local Render

local SEARCH_HINT = "Add a spell, item, mount, toy or macro..."
local MACRO_HINT = "/cast [mod:shift] Blink; Frost Nova"

local function MakeLabel(parent, text, font)
	local label = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlight")
	label:SetText(text)
	label:SetJustifyH("LEFT")
	return label
end

local function Selected()
	return selectedID and radial.Find(selectedID)
end

local function SelectedSliceData()
	local ring = Selected()
	return ring and selectedSlice and ring.slices[selectedSlice]
end

------------------------------------------------------------------------------
-- A ring's own settings (nil: Radial Menus' setting, in the same words as Settings). Each: its
-- key, label, choices { value, label }, and the value in use (radial).
------------------------------------------------------------------------------

local SIZES = {}
for size = 70, 150, 10 do
	table.insert(SIZES, { size, size .. "%" })
end

local RING_SETTINGS = {
	{ key = "stayOpen", label = "On Tap", current = radial.StaysOpen,
		tip = "Tap the key without moving the mouse: use the tap slice, or keep the ring open to click.",
		choices = { { false, "Use the Tap Slice" }, { true, "Keep the Ring Open" } } },
	{ key = "keepOpen", label = "After Use", current = radial.KeepsOpen,
		tip = "After using a slice: close, or stay open for the next (mark three in a row).",
		choices = { { false, "Close the Ring" }, { true, "Keep the Ring Open" } } },
	{ key = "openAt", label = "Opens", current = radial.OpenAt,
		tip = "Where the ring shows (you still flick from where the mouse is).",
		choices = { { "mouse", "At the Mouse" }, { "center", "In the Middle" } } },
	{ key = "numberKeys", label = "Number Keys", current = radial.NumberKeys,
		tip = "While it's open, 1 to 9 and 0 use its first ten slices.",
		choices = { { true, "On" }, { false, "Off" } } },
	{ key = "scale", label = "Size", current = radial.Scale, tip = "How big the ring is.", choices = SIZES },
}
radial.RING_SETTINGS = RING_SETTINGS

local function ChoiceLabel(setting, value)
	for _, choice in ipairs(setting.choices) do
		if choice[1] == value then
			return choice[2]
		end
	end
	return tostring(value)
end

-- Who gets the ring: everyone, your class, only you (or the one it was made for elsewhere).
local function LimitLabel(limit)
	if not limit then
		return "Everyone"
	elseif limit.class then
		local name, class = UnitClass("player")
		if class == limit.class and name then
			return name
		end
		local localized = LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[limit.class]
		return localized or (limit.class:sub(1, 1) .. limit.class:sub(2):lower())
	end
	return "Only " .. limit.character
end

local function LimitKey(limit)
	if not limit then
		return "everyone"
	end
	return limit.class and ("class:" .. limit.class) or ("character:" .. limit.character)
end

local function LimitChoices(ring)
	local _, class = UnitClass("player")
	local limits = { false, class and { class = class } or false, { character = ns:PlayerName() } }
	local choices, seen = {}, {}
	for _, limit in ipairs(limits) do
		if limit ~= false or #choices == 0 then
			local each = limit or nil
			table.insert(choices, { LimitKey(each), LimitLabel(each), limit = each })
			seen[LimitKey(each)] = true
		end
	end
	if ring and ring.limit and not seen[LimitKey(ring.limit)] then
		table.insert(choices, { LimitKey(ring.limit), LimitLabel(ring.limit), limit = ring.limit })
	end
	return choices
end

------------------------------------------------------------------------------
-- What you can put on a slice: one search for every kind, and the slice a name makes.
------------------------------------------------------------------------------

local function Mounts()
	local mounts = {}
	if type(C_MountJournal) ~= "table" or not C_MountJournal.GetMountIDs then
		return mounts
	end
	for _, mountID in ipairs(C_MountJournal.GetMountIDs() or {}) do
		local name, spellID, icon, _, _, _, isFavorite, _, _, shouldHide, isCollected = C_MountJournal.GetMountInfoByID(mountID)
		if name and isCollected and not shouldHide then
			table.insert(mounts, { name = name, icon = icon, id = spellID, favorite = isFavorite })
		end
	end
	table.sort(mounts, function(a, b)
		return (a.favorite and 1 or 0) > (b.favorite and 1 or 0)
	end)
	return mounts
end

local function Toys()
	local toys = {}
	if type(C_ToyBox) ~= "table" or not C_ToyBox.GetNumToys then
		return toys
	end
	for index = 1, C_ToyBox.GetNumToys() or 0 do
		local itemID = C_ToyBox.GetToyFromIndex(index)
		if itemID and itemID > 0 and PlayerHasToy and PlayerHasToy(itemID) then
			local _, name, icon = C_ToyBox.GetToyInfo(itemID)
			if name then
				table.insert(toys, { name = name, icon = icon, id = itemID })
			end
		end
	end
	return toys
end

local function Macros()
	local macros = {}
	local global, perCharacter = GetNumMacros()
	local function Add(index)
		local name, icon = GetMacroInfo(index)
		if name then
			table.insert(macros, { name = name, icon = icon })
		end
	end
	for index = 1, global or 0 do
		Add(index)
	end
	for index = 1, perCharacter or 0 do
		Add((MAX_ACCOUNT_MACROS or 120) + index)
	end
	return macros
end

-- Items in your bags: { name, icon, id }.
local function BagItems()
	local items, seen = {}, {}
	for bag = 0, NUM_BAG_SLOTS or 4 do
		for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
			local info = C_Container.GetContainerItemInfo(bag, slot)
			local id = info and info.itemID
			if id and not seen[id] then
				seen[id] = true
				local name = C_Item.GetItemNameByID(id)
				if name then
					table.insert(items, { name = name, icon = info.iconFileID, id = id })
				end
			end
		end
	end
	return items
end

-- Every kind to search, best first: { note, entries = { { name, icon, slice } } }. Items the
-- game knows but you don't carry (Lookup's list) from 3 letters.
local function Sources(query, ring)
	local function Each(list, make)
		local entries = {}
		for _, each in ipairs(list) do
			table.insert(entries, { name = each.name, icon = each.icon, slice = make(each) })
		end
		return entries
	end
	local markers, rings, windows = {}, {}, {}
	for _, id in ipairs({ 8, 7, 6, 5, 4, 3, 2, 1, 0 }) do
		local slice = { kind = "marker", id = id }
		local name, icon = radial.Describe(slice)
		table.insert(markers, { name = name, icon = icon, slice = slice })
	end
	for _, other in ipairs(radial.Rings()) do
		if other ~= ring then
			local slice = { kind = "ring", id = other.id }
			local _, icon = radial.Describe(slice)
			table.insert(rings, { name = other.name, icon = icon, slice = slice })
		end
	end
	for _, action in ipairs(radial.Actions()) do
		table.insert(windows, { name = action.label, icon = action.icon, slice = { kind = "nrakit", id = action.key } })
	end
	local sources = {
		{ note = "spell", entries = Each(radial.SpellbookSpells(), function(spell)
			return { kind = "spell", id = spell.id, name = spell.name }
		end) },
		{ note = "mount", entries = Each(Mounts(), function(mount)
			return { kind = "mount", id = mount.id }
		end) },
		{ note = "toy", entries = Each(Toys(), function(toy)
			return { kind = "toy", id = toy.id }
		end) },
		{ note = "in your bags", entries = Each(BagItems(), function(item)
			return { kind = "item", id = item.id }
		end) },
		{ note = "macro", entries = Each(Macros(), function(macro)
			return { kind = "macro", name = macro.name }
		end) },
		{ note = "raid marker", entries = markers },
		{ note = "ring", entries = rings },
		{ note = "NraKit window", entries = windows },
	}
	if #query >= 3 and ns.itemLookup and ns.itemLookup.Search then
		local known = {}
		for _, match in ipairs(ns.itemLookup.Search(query, 30)) do
			local id = match.id or match.itemID
			if id and match.name then
				table.insert(known, { name = match.name, icon = C_Item.GetItemIconByID(id), slice = { kind = "item", id = id } })
			end
		end
		table.insert(sources, { note = "item", entries = known })
	end
	return sources
end

local found = {} -- [lower-case name] = slice: what the last suggestions were

-- Suggestions as you type (UI.AttachAutocomplete), remembering which slice each makes.
local function Suggestions(query)
	if macroMode then
		return nil
	end
	wipe(found)
	local sources = Sources(query, Selected())
	for _, source in ipairs(sources) do
		for _, entry in ipairs(source.entries) do
			local lower = entry.name:lower()
			if found[lower] == nil then
				found[lower] = entry.slice
			end
		end
	end
	return ns.notify.Suggest(query, sources)
end

-- The slice a typed name makes (any kind; the first that has it), or nil and what's wrong.
function radial.FindSlice(text)
	text = strtrim(text or "")
	if text == "" then
		return nil, "Type a name first."
	end
	local lower = text:lower()
	for _, source in ipairs(Sources(lower, Selected())) do
		for _, entry in ipairs(source.entries) do
			if entry.name:lower() == lower then
				return entry.slice
			end
		end
	end
	local info = C_Spell and C_Spell.GetSpellInfo and C_Spell.GetSpellInfo(text)
	if info and info.spellID then
		return { kind = "spell", id = info.spellID, name = info.name }
	end
	return nil, ("Nothing called %s: pick one of the suggestions."):format(text)
end

-- What's on the cursor (dragged from the spellbook, bags, mount journal, toy box, macros) as a
-- slice, or nil.
local function FromCursor()
	local what, a, _, c = GetCursorInfo()
	if what == "spell" then
		local spellID = c
		if not spellID and type(C_SpellBook) == "table" and C_SpellBook.GetSpellBookItemInfo then
			local info = C_SpellBook.GetSpellBookItemInfo(a, Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player)
			spellID = info and info.spellID
		end
		return spellID and { kind = "spell", id = spellID, name = C_Spell.GetSpellName(spellID) }
	elseif what == "item" then
		if type(C_ToyBox) == "table" and C_ToyBox.GetToyInfo and PlayerHasToy and PlayerHasToy(a) then
			return { kind = "toy", id = a }
		end
		return { kind = "item", id = a }
	elseif what == "mount" and type(C_MountJournal) == "table" then
		local _, spellID = C_MountJournal.GetMountInfoByID(a)
		return spellID and { kind = "mount", id = spellID }
	elseif what == "macro" then
		local name = GetMacroInfo(a)
		return name and { kind = "macro", name = name }
	end
	return nil
end
radial.FromCursor = FromCursor

------------------------------------------------------------------------------
-- Changing the ring
------------------------------------------------------------------------------

local function LeaveSearchModes()
	macroMode, replacing = false, nil
	search:SetText("")
	search:SetMaxLetters(120)
	searchError:SetText("")
end

-- A slice from the search box, More... or the cursor: it replaces the one being changed (it
-- keeps its name, icon and Show Only), or goes on the end.
local function Put(slice)
	local ring = Selected()
	if not ring or not slice or (slice.kind == "ring" and slice.id == ring.id) then
		return
	end
	if ring.auto then
		notice = { "This ring fills itself: put the slice on another ring.", 1, 0.6, 0.2 }
		Render()
		return
	end
	local old = replacing and ring.slices[replacing]
	if old then
		slice.label, slice.icon, slice.show, slice.showText = old.label, old.icon, old.show, old.showText
		ring.slices[replacing] = slice
		LeaveSearchModes()
		radial.Changed()
		return
	end
	LeaveSearchModes()
	if not radial.AddSlice(ring, slice) then
		notice = { ("A ring holds at most %d slices."):format(radial.MAX_SLICES), 1, 0.3, 0.3 }
		Render()
	end
end

local function DropCursor()
	local slice = FromCursor()
	if slice then
		ClearCursor()
		Put(slice)
	end
end

-- Add (or Enter) in the search box.
local function AddFromSearch()
	local text = search:GetText() or ""
	local slice, problem
	if macroMode then
		text = strtrim(text)
		if text == "" then
			problem = "Type the macro first."
		else
			slice = { kind = "macrotext", text = text }
		end
	else
		slice = found[strtrim(text):lower()]
		if not slice then
			slice, problem = radial.FindSlice(text)
		end
	end
	if not slice then
		searchError:SetText(problem or "")
		return
	end
	search:ClearFocus()
	Put(slice)
end

local function SetMacroMode(text)
	macroMode = true
	search:SetMaxLetters(255)
	search:SetText(text or "")
	searchError:SetText("")
	search:SetFocus()
	Render()
end

local function SelectSlice(index)
	local ring = Selected()
	if ring and ring.auto then
		index = nil -- its slices come and go by themselves
	end
	selectedSlice = index
	if replacing or macroMode then
		LeaveSearchModes()
	end
	Render()
end

------------------------------------------------------------------------------
-- The key: click the keycap, then press a key (with Alt, Ctrl, Shift) or a mouse button;
-- right-click takes it off.
------------------------------------------------------------------------------

local MODIFIERS = { LSHIFT = true, RSHIFT = true, LCTRL = true, RCTRL = true, LALT = true, RALT = true,
	LMETA = true, RMETA = true }
local MOUSE_KEYS = { MiddleButton = "BUTTON3", Button4 = "BUTTON4", Button5 = "BUTTON5" }

local function StopCapture()
	capturing = false
	keyButton:EnableKeyboard(false)
	Render()
end

function radial.TakeKey(key)
	local ring = Selected()
	if not ring then
		return
	end
	-- The game's order: ALT-CTRL-SHIFT-KEY.
	key = (IsAltKeyDown() and "ALT-" or "") .. (IsControlKeyDown() and "CTRL-" or "")
		.. (IsShiftKeyDown() and "SHIFT-" or "") .. key
	local owner = radial.KeyOwner(key, ring)
	if owner then
		notice = { ("%s is already %s's key."):format(radial.KeyText(key), owner.name), 1, 0.3, 0.3 }
	else
		notice = nil
		radial.SetKey(ring, key)
	end
	StopCapture()
end

-- Only while capturing (the keycap takes the keyboard then, out of combat).
local function OnKeyDown(_, key)
	if not capturing or MODIFIERS[key] then
		return
	end
	if key == "ESCAPE" then
		StopCapture()
		return
	end
	radial.TakeKey(key)
end

------------------------------------------------------------------------------
-- Menus: the ring's "..." and the search's More...
------------------------------------------------------------------------------

local function AskDelete()
	confirm:Show()
	Render()
end

-- "...": Share in Chat, Duplicate, Delete.
function radial.RingMenu(root, ring)
	root:CreateButton("Share in Chat", function()
		if ns.radialShare then
			ns.radialShare.Link(ring)
		end
	end)
	root:CreateButton("Duplicate", function()
		local copy = radial.DuplicateRing(ring)
		selectedID, selectedSlice = copy.id, nil
		Render()
	end)
	root:CreateDivider()
	root:CreateButton("|cffff5555Delete Ring...|r", function()
		selectedID = ring.id
		AskDelete()
	end)
end

-- More...: raid markers, your other rings and NraKit's windows, one click each; Macro Text.
function radial.MoreMenu(root, ring)
	local function Group(label, entries)
		local submenu = root:CreateButton(label)
		for _, entry in ipairs(entries) do
			submenu:CreateButton(entry.name, function()
				Put(entry.slice)
			end)
		end
		if #entries == 0 then
			submenu:CreateTitle("None yet")
		end
	end
	local sources = Sources("", ring)
	for _, source in ipairs(sources) do
		if source.note == "raid marker" then
			Group("Raid Marker", source.entries)
		elseif source.note == "ring" then
			Group("Ring (opens it)", source.entries)
		elseif source.note == "NraKit window" then
			Group("NraKit Window", source.entries)
		end
	end
	root:CreateDivider()
	root:CreateButton("Macro Text...", function()
		SetMacroMode("")
	end)
end

------------------------------------------------------------------------------
-- Drawing
------------------------------------------------------------------------------

local function SetStatus(text, r, g, b)
	status:SetText(text or "")
	status:SetTextColor(r or 0.6, g or 0.6, b or 0.6)
end

local function RenderList()
	cardPool:ReleaseAll()
	local y = 0
	for _, ring in ipairs(radial.Rings()) do
		local card = cardPool:Acquire("card", function()
			local new = CreateFrame("Button", nil, list.content)
			new:SetHeight(CARD_HEIGHT)
			new.bg = new:CreateTexture(nil, "BACKGROUND")
			new.bg:SetAllPoints()
			local highlight = new:CreateTexture(nil, "HIGHLIGHT")
			highlight:SetAllPoints()
			highlight:SetColorTexture(1, 1, 1, 0.05)
			new.bar = new:CreateTexture(nil, "ARTWORK")
			new.bar:SetPoint("TOPLEFT")
			new.bar:SetPoint("BOTTOMLEFT")
			new.bar:SetWidth(3)
			new.bar:SetColorTexture(UI.ACCENT[1], UI.ACCENT[2], UI.ACCENT[3], 0.9)
			new.key = MakeLabel(new, "", "GameFontDisableSmall")
			new.key:SetPoint("TOPRIGHT", -8, -9)
			new.key:SetJustifyH("RIGHT")
			new.name = MakeLabel(new, "", "GameFontNormal")
			new.name:SetPoint("TOPLEFT", 12, -8)
			new.name:SetPoint("RIGHT", new.key, "LEFT", -6, 0)
			new.name:SetWordWrap(false)
			new.icons = {}
			for index = 1, CARD_ICONS do
				local icon = new:CreateTexture(nil, "ARTWORK")
				icon:SetSize(16, 16)
				icon:SetPoint("BOTTOMLEFT", 12 + (index - 1) * 19, 8)
				icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
				new.icons[index] = icon
			end
			new.more = MakeLabel(new, "", "GameFontDisableSmall")
			new.more:SetPoint("BOTTOMLEFT", 12 + CARD_ICONS * 19, 10)
			new:SetScript("OnClick", function(self)
				selectedID, selectedSlice, notice = self.ringID, nil, nil
				confirm:Hide()
				if capturing then
					StopCapture()
				end
				LeaveSearchModes()
				Render()
			end)
			return new
		end)
		card.ringID = ring.id
		card:SetPoint("TOPLEFT", 0, -y)
		card:SetPoint("RIGHT", list.content, "RIGHT", 0, 0)
		local picked = ring.id == selectedID
		card.bg:SetColorTexture(1, 1, 1, picked and 0.08 or 0.025)
		card.bar:SetShown(picked)
		card.name:SetText(ring.name)
		local mine = radial.ForMe(ring)
		card.name:SetTextColor(unpack(mine and (picked and UI.GOLD or UI.TEXT) or UI.TEXT_DIM))
		card.key:SetText(mine and (ring.key and radial.KeyText(ring.key) or "") or "Not here")
		local known = {}
		for _, spell in ipairs(radial.SpellbookSpells()) do
			known[spell.name] = true
		end
		for index, icon in ipairs(card.icons) do
			local slice = ring.slices[index]
			icon:SetShown(slice ~= nil)
			if slice then
				local _, texture = radial.Describe(slice)
				icon:SetTexture(texture)
				-- Spells this character doesn't know (left out of the ring): dimmed.
				local here = mine and radial.Knows(slice, known)
				icon:SetDesaturated(not here)
				icon:SetAlpha(here and 1 or 0.4)
			end
		end
		card.more:SetText(#ring.slices > CARD_ICONS and ("+" .. (#ring.slices - CARD_ICONS)) or
			(#ring.slices == 0 and (ring.auto and "Fills itself" or "Empty") or ""))
		card:Show()
		y = y + CARD_HEIGHT + 4
	end
	list.content:SetHeight(math.max(y, 1))
	local import = radial.CanImportOPie()
	list.import:SetShown(import)
	list:ClearAllPoints()
	list:SetPoint("TOPLEFT", PAD, -PAD - 34)
	list:SetPoint("BOTTOMRIGHT", -PAD - 4, PAD + (import and 66 or 38))
end

local function RenderHeader(ring)
	if not titleBox:HasFocus() then
		titleBox:SetText(ring.name)
	end
	if capturing then
		keyButton.text:SetText("Press a key...")
		keyButton.text:SetTextColor(unpack(UI.GOLD))
	elseif ring.key then
		keyButton.text:SetText(radial.KeyText(ring.key))
		keyButton.text:SetTextColor(unpack(UI.TEXT))
	else
		keyButton.text:SetText("Set a Key")
		keyButton.text:SetTextColor(unpack(UI.ACCENT))
	end
	keyButton:SetWidth(math.max(90, keyButton.text:GetStringWidth() + 28))
	confirm.text:SetText(("Delete %s? This can't be undone."):format(ring.name))
end

local function RenderStatus(ring)
	if notice then
		SetStatus(unpack(notice))
	elseif capturing then
		SetStatus("Press the key for this ring (with Alt, Ctrl or Shift if you like), or a mouse button. Esc cancels.")
	elseif InCombatLockdown() or radial.IsPending() then
		SetStatus("In combat: changes apply when you leave combat.", 1, 0.6, 0.2)
	elseif not ring.key then
		SetStatus("No key yet: click Set a Key to use this ring.", 1, 0.6, 0.2)
	elseif not radial.ForMe(ring) then
		SetStatus("This character doesn't get this ring (see For).", 1, 0.6, 0.2)
	elseif radial.KeyBinding(ring.key) then
		SetStatus(("While NraKit has %s, it doesn't do %s."):format(radial.KeyText(ring.key), radial.KeyBinding(ring.key)))
	else
		SetStatus("")
	end
end

local function RenderSearch(ring)
	local auto = ring.auto ~= nil
	search:SetShown(not auto)
	addButton:SetShown(not auto)
	right.more:SetShown(not auto)
	right.autoNote:SetShown(auto)
	local old = replacing and ring.slices[replacing]
	if macroMode then
		search:SetHint(MACRO_HINT)
	elseif old then
		search:SetHint(("Change %s to..."):format((radial.Describe(old))))
	else
		search:SetHint(SEARCH_HINT)
	end
	addButton.text:SetText(old and "Change" or "Add")
	addButton:SetEnabled(old ~= nil or #ring.slices < radial.MAX_SLICES)
	macroCancel:SetShown(macroMode or old ~= nil)
end

local AUTO_HINTS = {
	questItems = "Fills itself: the quest items in your bags you can use, and items that start a quest. They come and go as you loot and hand in.",
}

local function RenderRingPanel(ring)
	for _, select in ipairs(ringSelects) do
		select:Refresh()
		local own = select.setting and ring[select.setting.key] ~= nil
		select.text:SetTextColor(unpack(own and UI.GOLD or UI.TEXT))
	end
	local any = false
	for _, setting in ipairs(RING_SETTINGS) do
		any = any or ring[setting.key] ~= nil
	end
	ringPanel.reset:SetShown(any)
	ringPanel.note:SetText(ring.auto and AUTO_HINTS[ring.auto] or
		(#ring.slices == 0 and "Add slices with the search under the ring, or drop spells, items, mounts and toys on it."
			or "Click a slice to change it; drag it round to move it."))
end

local function RenderSlicePanel(ring, slice)
	local name, icon = radial.Describe(slice)
	slicePanel.icon:SetTexture(icon)
	slicePanel.name:SetText(name)
	local info = radial.KINDS[slice.kind]
	local what = info and info.label or ""
	if slice.kind == "ring" then
		what = "Ring: let go on it to open it"
	elseif slice.kind == "spell" and not radial.Knows(slice) then
		what = "Spell, not known here: left out"
	end
	slicePanel.kind:SetText(what)
	UI.SetChipChecked(slicePanel.tap, ring.quick == selectedSlice)
	if not slicePanel.label:HasFocus() then
		slicePanel.label:SetText(slice.label or "")
	end
	slicePanel.iconReset:SetShown(slice.icon ~= nil)
	local opie = type(slice.showText) == "string" and slice.showText ~= ""
	slicePanel.opie:SetShown(opie)
	slicePanel.opieClear:SetShown(opie)
	for _, chip in ipairs(showChips) do
		chip:SetShown(not opie)
		if not opie then
			UI.SetChipChecked(chip, type(slice.show) == "table" and slice.show[chip.group] == chip.value)
		end
	end
	if opie then
		slicePanel.opie:SetText("OPie's condition: " .. slice.showText)
	end
end

local function RenderRing()
	local ring = Selected()
	right:SetShown(ring ~= nil)
	empty:SetShown(ring == nil)
	if not ring then
		return
	end
	RenderHeader(ring)
	RenderStatus(ring)
	RenderSearch(ring)
	view:SetRing(ring)
	view:SetScale(math.min(1, (PREVIEW_HEIGHT - 10) / radial.ViewSize(view.places)))
	view:SetSelected(selectedSlice)
	local slice = SelectedSliceData()
	ringPanel:SetShown(slice == nil)
	slicePanel:SetShown(slice ~= nil)
	if slice then
		RenderSlicePanel(ring, slice)
	else
		RenderRingPanel(ring)
	end
end

Render = function()
	if not frame or not frame:IsShown() then
		return
	end
	if selectedID and not radial.Find(selectedID) then
		selectedID, selectedSlice = nil, nil
	end
	if not selectedID and radial.Rings()[1] then
		selectedID = radial.Rings()[1].id
	end
	local ring = Selected()
	if ring and selectedSlice and not ring.slices[selectedSlice] then
		selectedSlice = nil
	end
	RenderList()
	RenderRing()
end

------------------------------------------------------------------------------
-- Window
------------------------------------------------------------------------------

-- Dragging a slice round the preview: the place it would go (the ghost's place is the end).
local function DragTarget()
	local ring = Selected()
	if not ring then
		return nil
	end
	local x, y = GetCursorPosition()
	local scale = view:GetEffectiveScale()
	local cx, cy = view:GetCenter()
	if not cx then
		return nil
	end
	local index = radial.Pick(x / scale - cx, y / scale - cy, view.places, 0)
	if index < 1 then
		return nil
	end
	return math.min(index, #ring.slices)
end

local function CreateLeft(body)
	local left = CreateFrame("Frame", nil, body)
	left:SetPoint("TOPLEFT")
	left:SetPoint("BOTTOMLEFT")
	left:SetWidth(LEFT_WIDTH)
	local leftBg = left:CreateTexture(nil, "BACKGROUND")
	leftBg:SetAllPoints()
	leftBg:SetColorTexture(unpack(UI.PANEL))
	UI.AddLine(left, "RIGHT")
	local heading = MakeLabel(left, "Rings", "GameFontNormal")
	heading:SetPoint("TOPLEFT", PAD, -PAD - 4)
	heading:SetTextColor(unpack(UI.ACCENT))
	if ns:IsBeta("radialMenus") then
		UI.CreateBetaBadge(left):SetPoint("LEFT", heading, "RIGHT", 8, 0)
	end
	local newRing = UI.CreateFlatButton(left, "New Ring", 22)
	newRing:SetSelected(true)
	newRing:SetPoint("TOPRIGHT", -PAD, -PAD)
	newRing:SetScript("OnClick", function()
		local ring = radial.NewRing()
		selectedID, selectedSlice, notice = ring.id, nil, nil
		LeaveSearchModes()
		Render()
		titleBox:SetFocus()
		titleBox:HighlightText()
	end)

	list = UI.CreateScrollArea(left)
	list.content:SetWidth(LEFT_WIDTH - 2 * PAD - 4)
	-- At the bottom: Settings (Radial Menus' own, for every ring), Import from OPie above it.
	list.settings = UI.CreateFlatButton(left, "Settings", 24)
	list.settings:SetPoint("BOTTOMLEFT", PAD, PAD)
	list.settings:SetPoint("BOTTOMRIGHT", -PAD, PAD)
	list.settings:SetScript("OnClick", function()
		ns:OpenSettings("Radial Menus", "radialMenus")
	end)
	list.settings:SetScript("OnEnter", function(self)
		UI.ShowTooltip(self, "Settings", "Radial Menus' settings: how every ring opens and behaves, unless a ring has its own (in gold, beside the ring).")
	end)
	list.settings:SetScript("OnLeave", GameTooltip_Hide)
	list.import = UI.CreateFlatButton(left, "Import from OPie", 24)
	list.import:SetPoint("BOTTOMLEFT", list.settings, "TOPLEFT", 0, 4)
	list.import:SetPoint("BOTTOMRIGHT", list.settings, "TOPRIGHT", 0, 4)
	list.import:SetScript("OnEnter", function(self)
		UI.ShowTooltip(self, "Import from OPie", "Copies the rings you made in OPie (not OPie's own), as they were when you last logged out or reloaded. Rings already copied are skipped.")
	end)
	list.import:SetScript("OnLeave", GameTooltip_Hide)
	list.import:SetScript("OnClick", function()
		local report = radial.ImportOPie()
		if #report.rings == 0 then
			notice = { "Nothing new to copy from OPie." }
		else
			local text = ("Copied %d |4ring:rings; from OPie: %s."):format(#report.rings, table.concat(report.rings, ", "))
			if #report.skipped > 0 then
				text = text .. " Left out (OPie's own kinds, and rings OPie made): " .. table.concat(report.skipped, ", ") .. "."
			end
			text = text .. " Unbind them in OPie (or turn it off) so the keys are NraKit's."
			print("|cffff9933NraKit|r " .. text)
			notice = { text, 0.6, 1, 0.6 }
		end
		Render()
	end)
end

local function CreateHeader()
	-- The ring's name, as the title (Enter or clicking away saves it).
	titleBox = CreateFrame("EditBox", nil, right)
	titleBox:SetSize(260, 30)
	titleBox:SetPoint("TOPLEFT", PAD, -PAD + 2)
	titleBox:SetAutoFocus(false)
	titleBox:SetFontObject("GameFontNormalLarge")
	titleBox:SetTextColor(unpack(UI.GOLD))
	titleBox:SetMaxLetters(40)
	titleBox:SetTextInsets(6, 6, 0, 0)
	local titleBg = titleBox:CreateTexture(nil, "BACKGROUND")
	titleBg:SetAllPoints()
	titleBg:SetColorTexture(1, 1, 1, 0.04)
	titleBg:Hide()
	local function SaveName(self)
		local ring = Selected()
		local name = strtrim(self:GetText() or "")
		if ring and name ~= "" and name ~= ring.name then
			radial.Rename(ring, name)
		end
	end
	titleBox:SetScript("OnEnterPressed", function(self)
		self:ClearFocus()
	end)
	titleBox:SetScript("OnEscapePressed", function(self)
		local ring = Selected()
		self:SetText(ring and ring.name or "")
		self:ClearFocus()
	end)
	titleBox:SetScript("OnEditFocusLost", function(self)
		titleBg:Hide()
		SaveName(self)
	end)
	titleBox:SetScript("OnEditFocusGained", function()
		titleBg:Show()
	end)
	titleBox:SetScript("OnEnter", function()
		titleBg:Show()
	end)
	titleBox:SetScript("OnLeave", function(self)
		titleBg:SetShown(self:HasFocus())
	end)

	-- The key, as a keycap.
	keyButton = CreateFrame("Button", nil, right)
	keyButton:SetHeight(26)
	keyButton:SetPoint("LEFT", titleBox, "RIGHT", 10, 0)
	local keyBg = keyButton:CreateTexture(nil, "BACKGROUND")
	keyBg:SetAllPoints()
	keyBg:SetColorTexture(1, 1, 1, 0.08)
	UI.AddBorder(keyButton)
	local keyShine = keyButton:CreateTexture(nil, "BORDER")
	keyShine:SetPoint("BOTTOMLEFT", 1, 1)
	keyShine:SetPoint("BOTTOMRIGHT", -1, 1)
	keyShine:SetHeight(3)
	keyShine:SetColorTexture(0, 0, 0, 0.35)
	local keyHighlight = keyButton:CreateTexture(nil, "HIGHLIGHT")
	keyHighlight:SetAllPoints()
	keyHighlight:SetColorTexture(1, 1, 1, 0.06)
	keyButton.text = keyButton:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	keyButton.text:SetPoint("CENTER", 0, 1)
	keyButton:RegisterForClicks("LeftButtonUp", "RightButtonUp", "MiddleButtonUp", "Button4Up", "Button5Up")
	keyButton:SetScript("OnClick", function(self, mouseButton)
		local ring = Selected()
		if capturing then
			if MOUSE_KEYS[mouseButton] then
				radial.TakeKey(MOUSE_KEYS[mouseButton])
			else
				StopCapture()
			end
			return
		end
		if mouseButton == "RightButton" then
			if ring then
				radial.SetKey(ring, nil)
			end
			return
		end
		-- Taking the keyboard isn't allowed in combat.
		if InCombatLockdown() then
			notice = { "Set keys out of combat.", 1, 0.6, 0.2 }
			Render()
			return
		end
		capturing = true
		self:EnableKeyboard(true)
		self:SetPropagateKeyboardInput(false)
		Render()
	end)
	keyButton:SetScript("OnKeyDown", OnKeyDown)
	-- A key script turns the keyboard on: off until you set a key, or it takes every key (Esc
	-- wouldn't close the window).
	keyButton:EnableKeyboard(false)
	keyButton:SetScript("OnEnter", function(self)
		UI.ShowTooltip(self, "Ring Key", "Click, then press the key that opens this ring (with Alt, Ctrl or Shift if you like), or Mouse Button 4, 5 or the middle one. Right-click to take the key off.")
	end)
	keyButton:SetScript("OnLeave", GameTooltip_Hide)
	keyButton:HookScript("OnHide", function()
		if capturing then
			capturing = false
			keyButton:EnableKeyboard(false)
		end
	end)

	-- "...": Share in Chat, Duplicate, Delete.
	moreButton = UI.CreateFlatButton(right, "...", 26)
	moreButton:SetWidth(34)
	moreButton:SetPoint("TOPRIGHT", -PAD, -PAD)
	moreButton:SetScript("OnClick", function(self)
		local ring = Selected()
		if ring then
			MenuUtil.CreateContextMenu(self, function(_, root)
				radial.RingMenu(root, ring)
			end)
		end
	end)
	moreButton:SetScript("OnEnter", function(self)
		UI.ShowTooltip(self, "More", "Share in Chat, Duplicate, Delete Ring.")
	end)
	moreButton:SetScript("OnLeave", GameTooltip_Hide)

	local line = right:CreateTexture(nil, "BORDER")
	line:SetColorTexture(unpack(UI.EDGE))
	line:SetPoint("TOPLEFT", 0, -HEADER_HEIGHT)
	line:SetPoint("TOPRIGHT", 0, -HEADER_HEIGHT)
	line:SetHeight(1)

	-- Deleting asks here first, in place of the status line.
	confirm = CreateFrame("Frame", nil, right)
	confirm:SetPoint("TOPLEFT", 0, -HEADER_HEIGHT - 1)
	confirm:SetPoint("RIGHT", -INSPECTOR_WIDTH - 1, 0)
	confirm:SetHeight(32)
	confirm:SetFrameLevel(right:GetFrameLevel() + 20)
	local confirmBg = confirm:CreateTexture(nil, "BACKGROUND")
	confirmBg:SetAllPoints()
	confirmBg:SetColorTexture(0.5, 0.1, 0.1, 0.35)
	confirm.text = MakeLabel(confirm, "", "GameFontHighlightSmall")
	confirm.text:SetPoint("LEFT", PAD, 0)
	local keep = UI.CreateFlatButton(confirm, "Keep", 22)
	keep:SetPoint("RIGHT", -PAD, 0)
	keep:SetScript("OnClick", function()
		confirm:Hide()
	end)
	local delete = UI.CreateFlatButton(confirm, "Delete", 22)
	delete:SetPoint("RIGHT", keep, "LEFT", -6, 0)
	delete.text:SetTextColor(1, 0.4, 0.4)
	delete:SetScript("OnClick", function()
		local ring = Selected()
		confirm:Hide()
		if ring then
			selectedID, selectedSlice = nil, nil
			radial.DeleteRing(ring.id)
		end
	end)
	confirm:Hide()
end

local function CreateStage()
	local stage = CreateFrame("Frame", nil, right)
	stage:SetPoint("TOPLEFT", 0, -HEADER_HEIGHT - 1)
	stage:SetPoint("BOTTOMLEFT")
	stage:SetWidth(STAGE_WIDTH)

	status = MakeLabel(stage, "", "GameFontDisableSmall")
	status:SetPoint("TOPLEFT", PAD + 2, -10)
	status:SetPoint("RIGHT", -PAD, 0)
	status:SetWordWrap(true)

	-- The ring itself. Drop things on it to add them; click the middle to let go of a slice.
	preview = CreateFrame("Button", nil, stage)
	preview:SetPoint("TOPLEFT", 0, -28)
	preview:SetPoint("RIGHT")
	preview:SetHeight(PREVIEW_HEIGHT)
	preview:SetScript("OnReceiveDrag", DropCursor)
	preview:SetScript("OnClick", function()
		if GetCursorInfo() then
			DropCursor()
		elseif selectedSlice then
			SelectSlice(nil)
		end
	end)
	view = radial.CreateRingView(preview, {
		editable = true,
		ghost = true,
		onGhost = function()
			if GetCursorInfo() then
				DropCursor()
			else
				search:SetFocus()
			end
		end,
		onGhostEnter = function(ghost)
			UI.ShowTooltip(ghost, "Add a Slice", "Type its name under the ring, or drop a spell, item, mount or toy here.")
		end,
		onClick = function(index)
			if GetCursorInfo() then
				DropCursor()
				return
			end
			SelectSlice(selectedSlice ~= index and index or nil)
		end,
		onReceiveDrag = function()
			DropCursor()
		end,
		onDragStart = function(index)
			local ring = Selected()
			if ring and ring.auto then
				return
			end
			dragging = index
			GameTooltip:Hide()
		end,
		onDragStop = function(index)
			if not dragging then
				return
			end
			local ring = Selected()
			local target = DragTarget()
			dragging = nil
			if ring and target and target ~= index then
				radial.MoveSlice(ring, index, target)
				selectedSlice = target
				Render()
			else
				view:SetHighlight(0)
			end
		end,
		onEnter = function(index, slice)
			local ring = Selected()
			local data = ring and ring.slices[index]
			if not data or dragging then
				return
			end
			GameTooltip:SetOwner(slice, "ANCHOR_RIGHT")
			radial.SetTooltip(GameTooltip, data)
			local only = radial.ConditionWords(data)
			if only then
				GameTooltip:AddLine("Shows only: " .. only, 1, 0.82, 0)
			end
			if ring.quick == index then
				GameTooltip:AddLine("The tap slice", 1, 0.82, 0)
			end
			GameTooltip:Show()
		end,
		onLeave = GameTooltip_Hide,
	})
	view:SetPoint("CENTER")
	view:SetScript("OnUpdate", function(self)
		if dragging then
			local target = DragTarget()
			if target ~= self.highlight then
				self:SetHighlight(target or 0)
			end
		end
	end)

	-- One search for every kind: Enter or Add puts the one named on the ring.
	search = UI.CreateTextBox(stage, STAGE_WIDTH - 2 * PAD - 70, SEARCH_HINT)
	radial.searchBox = search
	search:SetPoint("TOPLEFT", preview, "BOTTOMLEFT", PAD, -8)
	-- Enter adds what's typed (a suggestion picked with the arrows is added by picking it).
	search:SetScript("OnEnterPressed", function()
		if strtrim(search:GetText() or "") ~= "" then
			AddFromSearch()
		end
	end)
	search:HookScript("OnEscapePressed", function()
		if macroMode or replacing then
			LeaveSearchModes()
			Render()
		end
	end)
	UI.AttachAutocomplete(search, Suggestions, function()
		AddFromSearch()
	end)
	addButton = UI.CreateFlatButton(stage, "Add", 24)
	addButton:SetWidth(64)
	addButton:SetSelected(true)
	addButton:SetPoint("LEFT", search, "RIGHT", 6, 0)
	addButton:SetScript("OnClick", AddFromSearch)
	searchError = MakeLabel(stage, "", "GameFontNormalSmall")
	searchError:SetTextColor(1, 0.3, 0.3)
	searchError:SetPoint("TOPLEFT", search, "BOTTOMLEFT", 2, -6)
	right.more = UI.CreateFlatButton(stage, "More: Raid Markers, Rings, NraKit, Macro Text...", 20)
	right.more:SetPoint("TOPLEFT", search, "BOTTOMLEFT", 0, -24)
	right.more:SetScript("OnClick", function(self)
		local ring = Selected()
		if ring then
			MenuUtil.CreateContextMenu(self, function(_, root)
				radial.MoreMenu(root, ring)
			end)
		end
	end)
	macroCancel = UI.CreateFlatButton(stage, "Cancel", 20)
	macroCancel:SetPoint("LEFT", right.more, "RIGHT", 6, 0)
	macroCancel:SetScript("OnClick", function()
		LeaveSearchModes()
		Render()
	end)
	right.autoNote = MakeLabel(stage, "Its slices come and go by themselves.", "GameFontDisableSmall")
	right.autoNote:SetPoint("TOPLEFT", preview, "BOTTOMLEFT", PAD + 2, -12)
end

-- A row of the inspector: its label, its dropdown under it (the full width: "Default (Keep the
-- Ring Open)" fits).
local function Row(parent, y, label, select)
	local caption = MakeLabel(parent, label, "GameFontNormalSmall")
	caption:SetPoint("TOPLEFT", PAD, y)
	caption:SetTextColor(unpack(UI.TEXT))
	select:SetPoint("TOPLEFT", PAD, y - 15)
	return caption
end

local function CreateInspector()
	local inspector = CreateFrame("Frame", nil, right)
	inspector:SetPoint("TOPRIGHT", 0, -HEADER_HEIGHT - 1)
	inspector:SetPoint("BOTTOMRIGHT")
	inspector:SetWidth(INSPECTOR_WIDTH)
	local bg = inspector:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	bg:SetColorTexture(1, 1, 1, 0.02)
	UI.AddLine(inspector, "LEFT")

	-- The ring: who gets it, and its own settings (Default: Radial Menus').
	ringPanel = CreateFrame("Frame", nil, inspector)
	ringPanel:SetAllPoints()
	local title = MakeLabel(ringPanel, "RING", "GameFontNormalSmall")
	title:SetPoint("TOPLEFT", PAD, -PAD)
	title:SetTextColor(unpack(UI.TEXT_DIM))
	local forSelect = UI.CreateChoiceSelect(ringPanel, {
		width = SELECT_WIDTH,
		choices = function()
			return LimitChoices(Selected())
		end,
		get = function()
			local ring = Selected()
			return LimitKey(ring and ring.limit)
		end,
		set = function(value)
			local ring = Selected()
			if not ring then
				return
			end
			for _, choice in ipairs(LimitChoices(ring)) do
				if choice[1] == value then
					radial.SetLimit(ring, choice.limit)
				end
			end
		end,
	})
	Row(ringPanel, -PAD - 22, "For", forSelect)
	table.insert(ringSelects, forSelect)
	local y = -PAD - 22 - ROW_STEP
	for _, setting in ipairs(RING_SETTINGS) do
		local select = UI.CreateChoiceSelect(ringPanel, {
			width = SELECT_WIDTH,
			choices = function()
				local choices = { { "default", ("Default (%s)"):format(ChoiceLabel(setting, setting.current(nil))) } }
				for _, choice in ipairs(setting.choices) do
					table.insert(choices, choice)
				end
				return choices
			end,
			get = function()
				local ring = Selected()
				if not ring or ring[setting.key] == nil then
					return "default"
				end
				return ring[setting.key]
			end,
			set = function(value)
				local ring = Selected()
				if ring then
					radial.SetRingOption(ring, setting.key, value ~= "default" and value or nil)
				end
			end,
		})
		select.setting = setting
		local caption = Row(ringPanel, y, setting.label, select)
		-- What it means, on the label.
		local hit = CreateFrame("Frame", nil, ringPanel)
		hit:SetAllPoints(caption)
		hit:EnableMouse(true)
		hit:SetScript("OnEnter", function(self)
			UI.ShowTooltip(self, setting.label, setting.tip .. " Default follows Radial Menus' settings.")
		end)
		hit:SetScript("OnLeave", GameTooltip_Hide)
		table.insert(ringSelects, select)
		y = y - ROW_STEP
	end
	ringPanel.reset = UI.CreateFlatButton(ringPanel, "Reset to Defaults", 20)
	ringPanel.reset:SetPoint("TOPRIGHT", -PAD, y + 4)
	ringPanel.reset:SetScript("OnClick", function()
		local ring = Selected()
		if ring then
			for _, setting in ipairs(RING_SETTINGS) do
				ring[setting.key] = nil
			end
			radial.Changed()
		end
	end)
	ringPanel.note = MakeLabel(ringPanel, "", "GameFontDisableSmall")
	ringPanel.note:SetPoint("TOPLEFT", PAD, y - 26)
	ringPanel.note:SetPoint("RIGHT", -PAD, 0)
	ringPanel.note:SetSpacing(2)

	-- A slice: change it, its name and icon, Show Only, tap slice, remove.
	slicePanel = CreateFrame("Frame", nil, inspector)
	slicePanel:SetAllPoints()
	slicePanel:Hide()
	local sliceTitle = MakeLabel(slicePanel, "SLICE", "GameFontNormalSmall")
	sliceTitle:SetPoint("TOPLEFT", PAD, -PAD)
	sliceTitle:SetTextColor(unpack(UI.TEXT_DIM))
	local back = UI.CreateFlatButton(slicePanel, "Done", 20)
	back:SetPoint("TOPRIGHT", -PAD, -PAD + 4)
	back:SetScript("OnClick", function()
		SelectSlice(nil)
	end)
	slicePanel.icon = slicePanel:CreateTexture(nil, "ARTWORK")
	slicePanel.icon:SetSize(32, 32)
	slicePanel.icon:SetPoint("TOPLEFT", PAD, -PAD - 22)
	slicePanel.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	slicePanel.name = MakeLabel(slicePanel, "", "GameFontNormal")
	slicePanel.name:SetPoint("TOPLEFT", slicePanel.icon, "TOPRIGHT", 8, -1)
	slicePanel.name:SetPoint("RIGHT", -PAD, 0)
	slicePanel.name:SetWordWrap(false)
	slicePanel.kind = MakeLabel(slicePanel, "", "GameFontDisableSmall")
	slicePanel.kind:SetPoint("TOPLEFT", slicePanel.name, "BOTTOMLEFT", 0, -3)
	slicePanel.kind:SetPoint("RIGHT", -PAD, 0)

	local change = UI.CreateFlatButton(slicePanel, "Change...", 22)
	change:SetPoint("TOPLEFT", PAD, -PAD - 64)
	change:SetWidth(96)
	change:SetScript("OnClick", function()
		local slice = SelectedSliceData()
		if not slice then
			return
		end
		replacing = selectedSlice
		if slice.kind == "macrotext" then
			SetMacroMode(slice.text)
		else
			macroMode = false
			search:SetText("")
			search:SetFocus()
			Render()
		end
	end)
	change:SetScript("OnEnter", function(self)
		UI.ShowTooltip(self, "Change", "Type what it should be in the box under the ring (it keeps its name, icon and Show Only).")
	end)
	change:SetScript("OnLeave", GameTooltip_Hide)
	local remove = UI.CreateFlatButton(slicePanel, "Remove", 22)
	remove:SetPoint("LEFT", change, "RIGHT", 6, 0)
	remove:SetPoint("RIGHT", -PAD, 0)
	remove.text:SetTextColor(1, 0.45, 0.45)
	remove:SetScript("OnClick", function()
		local ring = Selected()
		if ring and selectedSlice then
			local index = selectedSlice
			selectedSlice = nil
			LeaveSearchModes()
			radial.RemoveSlice(ring, index)
		end
	end)

	slicePanel.tap = UI.CreateFlatButton(slicePanel, "Tap Slice", 22)
	slicePanel.tap:SetPoint("TOPLEFT", change, "BOTTOMLEFT", 0, -8)
	slicePanel.tap:SetScript("OnClick", function()
		local ring = Selected()
		if ring and selectedSlice then
			radial.SetTapSlice(ring, ring.quick ~= selectedSlice and selectedSlice or nil)
		end
	end)
	slicePanel.tap:SetScript("OnEnter", function(self)
		UI.ShowTooltip(self, "Tap Slice", "Tap the ring's key without moving the mouse to use this one (or click the middle of a ring kept open). Marked with a gold dot.")
	end)
	slicePanel.tap:SetScript("OnLeave", GameTooltip_Hide)

	local nameCaption = MakeLabel(slicePanel, "Name", "GameFontNormalSmall")
	nameCaption:SetPoint("TOPLEFT", PAD, -PAD - 128)
	slicePanel.label = UI.CreateTextBox(slicePanel, INSPECTOR_WIDTH - 2 * PAD, "Its own name (optional)")
	slicePanel.label:SetPoint("TOPLEFT", nameCaption, "BOTTOMLEFT", 0, -4)
	slicePanel.label:SetMaxLetters(40)
	local function SaveLabel(self)
		local slice = SelectedSliceData()
		local text = strtrim(self:GetText() or "")
		if slice and (text ~= "" and text or nil) ~= slice.label then
			slice.label = text ~= "" and text or nil
			radial.Changed()
		end
	end
	slicePanel.label:HookScript("OnEditFocusLost", SaveLabel)
	slicePanel.label:HookScript("OnEnterPressed", SaveLabel)

	local iconCaption = MakeLabel(slicePanel, "Icon", "GameFontNormalSmall")
	iconCaption:SetPoint("TOPLEFT", slicePanel.label, "BOTTOMLEFT", 0, -8)
	slicePanel.iconBox = UI.CreateTextBox(slicePanel, INSPECTOR_WIDTH - 2 * PAD, "Use the icon of a spell or item")
	slicePanel.iconBox:SetPoint("TOPLEFT", iconCaption, "BOTTOMLEFT", 0, -4)
	-- Suggestions: your spells and what's in your bags; picking one takes its icon.
	local icons = {}
	UI.AttachAutocomplete(slicePanel.iconBox, function(query)
		wipe(icons)
		local spells = radial.SpellbookSpells()
		local items = BagItems()
		for _, each in ipairs(spells) do
			icons[each.name:lower()] = icons[each.name:lower()] or each.icon
		end
		for _, each in ipairs(items) do
			icons[each.name:lower()] = icons[each.name:lower()] or each.icon
		end
		return ns.notify.Suggest(query, { { entries = spells, note = "spell" }, { entries = items, note = "in your bags" } })
	end, function(text)
		local slice = SelectedSliceData()
		local icon = icons[text:lower()]
		if slice and icon then
			slice.icon = icon
			slicePanel.iconBox:SetText("")
			slicePanel.iconBox:ClearFocus()
			radial.Changed()
		end
	end)
	slicePanel.iconReset = UI.CreateFlatButton(slicePanel, "Its Own Icon", 18)
	slicePanel.iconReset:SetPoint("TOPRIGHT", slicePanel.iconBox, "BOTTOMRIGHT", 0, -4)
	slicePanel.iconReset:SetScript("OnClick", function()
		local slice = SelectedSliceData()
		if slice then
			slice.icon = nil
			radial.Changed()
		end
	end)

	local showCaption = MakeLabel(slicePanel, "Show Only", "GameFontNormalSmall")
	showCaption:SetPoint("TOPLEFT", slicePanel.iconBox, "BOTTOMLEFT", 0, -28)
	local rowY = 0
	for _, group in ipairs(radial.CONDITIONS) do
		local previous
		for _, choice in ipairs({ group[1], group[2] }) do
			local chip = UI.CreateFlatButton(slicePanel, choice[2], 20)
			chip.group, chip.value = group.key, choice[1]
			chip:SetScript("OnClick", function(self)
				local slice = SelectedSliceData()
				if not slice then
					return
				end
				slice.show = type(slice.show) == "table" and slice.show or {}
				slice.show[self.group] = slice.show[self.group] ~= self.value and self.value or nil
				if not next(slice.show) then
					slice.show = nil
				end
				radial.Changed()
			end)
			UI.SetChipChecked(chip, false)
			if previous then
				chip:SetPoint("LEFT", previous, "RIGHT", 4, 0)
			else
				chip:SetPoint("TOPLEFT", showCaption, "BOTTOMLEFT", 0, -4 - rowY)
			end
			previous = chip
			table.insert(showChips, chip)
		end
		rowY = rowY + 24
	end
	slicePanel.opie = MakeLabel(slicePanel, "", "GameFontHighlightSmall")
	slicePanel.opie:SetPoint("TOPLEFT", showCaption, "BOTTOMLEFT", 0, -6)
	slicePanel.opie:SetPoint("RIGHT", -PAD, 0)
	slicePanel.opieClear = UI.CreateFlatButton(slicePanel, "Remove Condition", 20)
	slicePanel.opieClear:SetPoint("TOPLEFT", slicePanel.opie, "BOTTOMLEFT", 0, -6)
	slicePanel.opieClear:SetScript("OnClick", function()
		local slice = SelectedSliceData()
		if slice then
			slice.showText = nil
			radial.Changed()
		end
	end)
end

local function CreateWindow()
	frame = UI.CreateWindow("NraKitRingsFrame", "Radial Menus", WIDTH, HEIGHT, 0, "rings")
	local body = frame.body
	CreateLeft(body)

	-- Nothing picked (no rings).
	empty = MakeLabel(body, "Make a ring with New Ring.", "GameFontDisable")
	empty:SetPoint("CENTER", LEFT_WIDTH / 2, 0)

	right = CreateFrame("Frame", nil, body)
	right:SetPoint("TOPLEFT", LEFT_WIDTH + 1, 0)
	right:SetPoint("BOTTOMRIGHT")
	CreateHeader()
	CreateStage()
	CreateInspector()

	frame:HookScript("OnShow", Render)
	frame:HookScript("OnHide", function()
		selectedSlice, dragging = nil, nil
		confirm:Hide()
		LeaveSearchModes()
		if ns.notify and ns.notify.ReleaseSuggestions then
			ns.notify.ReleaseSuggestions()
		end
	end)
	radial.onChanged = Render
	radial.onRebuilt = Render
	local events = CreateFrame("Frame", nil, frame)
	events:RegisterEvent("PLAYER_REGEN_DISABLED")
	events:RegisterEvent("PLAYER_REGEN_ENABLED")
	events:SetScript("OnEvent", Render)
end

-- Toggles the editor (or just shows it, with `show`). While the feature is off: the page saying so.
function ns:OpenRings(show)
	if not ns:IsModuleEnabled("radialMenus") then
		UI.ShowTab("rings")
		return
	end
	if not frame then
		CreateWindow()
	end
	if show then
		frame:Show()
		Render()
	else
		frame:SetShown(not frame:IsShown())
	end
end

UI.RegisterTab({
	key = "rings", label = "Rings", menuLabel = "Radial Menus", order = 10, frameName = "NraKitRingsFrame",
	open = function()
		ns:OpenRings(true)
	end,
	module = "radialMenus",
})

ns:AddOptionsButton("radialMenus", "Open Rings", "Make and change your rings (/nra rings).", function()
	ns:OpenRings(true)
end)
