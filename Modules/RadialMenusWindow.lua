local _, ns = ...

-- The ring editor (/nra rings), a tab of NraKit's window. Left: your rings as cards, New Ring
-- and (with OPie loaded) Import from OPie. Right: the ring you picked: its name, key and who
-- gets it, a live preview of it (click a slice to change it, drag one round to move it, drop
-- spells, items, mounts and toys on it to add them), and Add a Slice: a kind, then a name with
-- suggestions (or a marker or NraKit window to click). Changes are saved as you make them.

local UI = ns.UI
local radial = ns.radial
local WIDTH, HEIGHT = UI.WINDOW_WIDTH, UI.WINDOW_HEIGHT
local PAD = UI.PAD
local LEFT_WIDTH = 232
local CARD_HEIGHT = 52
local PREVIEW_HEIGHT = 200
local PREVIEW_TOP = 98 -- below the name, For, this ring's settings and the status line
local RIGHT_WIDTH = WIDTH - LEFT_WIDTH - 1

local frame, list, right, empty, preview, view, nameBox, keyButton, deleteButton, status
local limitChips, kindChips = {}, {}
local sliceBar, showRow, addArea, shareButton
local showChips = {}
local cardPool = UI.CreatePool()
local choicePool = UI.CreatePool()
local selectedID, selectedSlice
local kind = "spell"
local capturing, dragging, deleteArmed
local notice -- { text, r, g, b }: something to say until another ring is picked
local Render

local KIND_ORDER = { "spell", "item", "mount", "toy", "macro", "macrotext", "marker", "ring", "nrakit" }
local TEXT_HINTS = {
	spell = "A spell you know",
	item = "An item",
	mount = "A mount you have",
	toy = "A toy you have",
	macro = "One of your macros",
	macrotext = "/cast [mod:shift] Frost Nova; Blink",
}

local function MakeLabel(parent, text, font)
	local label = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlight")
	label:SetText(text)
	label:SetJustifyH("LEFT")
	return label
end

local function Selected()
	return selectedID and radial.Find(selectedID)
end

------------------------------------------------------------------------------
-- A ring's own settings (nil: Radial Menus' setting). Each: its key, menu label, choices
-- { value, label }, the value in use (radial), and words for the summary line.
------------------------------------------------------------------------------

local SIZES = {}
for size = 70, 150, 10 do
	table.insert(SIZES, { size, size .. "%" })
end

local RING_SETTINGS = {
	{ key = "openAt", label = "Opens", current = radial.OpenAt,
		choices = { { "mouse", "At the Mouse" }, { "center", "In the Middle of the Screen" } },
		words = { mouse = "opens at the mouse", center = "opens in the middle" } },
	{ key = "stayOpen", label = "After a Tap", current = radial.StaysOpen,
		choices = { { false, "Use the Tap Slice" }, { true, "Keep It Open" } },
		words = { [false] = "a tap uses the tap slice", [true] = "a tap keeps it open" } },
	{ key = "keepOpen", label = "After Using a Slice", current = radial.KeepsOpen,
		choices = { { false, "Close the Ring" }, { true, "Keep It Open" } },
		words = { [false] = "closes after use", [true] = "stays open after use" } },
	{ key = "numberKeys", label = "Number Keys", current = radial.NumberKeys,
		choices = { { true, "On: 1 to 0 Use Slices" }, { false, "Off" } },
		words = { [true] = "number keys", [false] = "no number keys" } },
	{ key = "scale", label = "Size", current = radial.Scale, choices = SIZES },
}
radial.RING_SETTINGS = RING_SETTINGS

local function Words(setting, value)
	if setting.words then
		return setting.words[value]
	end
	return "size " .. tostring(value) .. "%"
end

local function ChoiceLabel(setting, value)
	for _, choice in ipairs(setting.choices) do
		if choice[1] == value then
			return choice[2]
		end
	end
	return tostring(value)
end

-- "Opens at the mouse · a tap uses the tap slice · ...", what the ring sets itself in gold.
function radial.RingSummary(ring)
	local parts = {}
	for _, setting in ipairs(RING_SETTINGS) do
		local text = Words(setting, setting.current(ring))
		if ring[setting.key] ~= nil then
			text = "|cffffd100" .. text .. "|r"
		end
		table.insert(parts, text)
	end
	local summary = table.concat(parts, "  ·  ")
	return summary:sub(1, 1):upper() .. summary:sub(2)
end

-- The Ring Settings menu: a submenu per setting, Default (naming Radial Menus' own) first.
function radial.RingSettingsMenu(root, ring)
	for _, setting in ipairs(RING_SETTINGS) do
		local own = ring[setting.key]
		local label = setting.label .. ": " .. ChoiceLabel(setting, setting.current(ring))
		local submenu = root:CreateButton(own ~= nil and ("|cffffd100" .. label .. "|r") or label)
		submenu:CreateRadio(("Default (%s)"):format(ChoiceLabel(setting, setting.current(nil))), function()
			return ring[setting.key] == nil
		end, function()
			radial.SetRingOption(ring, setting.key, nil)
		end)
		for _, choice in ipairs(setting.choices) do
			submenu:CreateRadio(choice[2], function()
				return ring[setting.key] == choice[1]
			end, function()
				radial.SetRingOption(ring, setting.key, choice[1])
			end)
		end
	end
	root:CreateDivider()
	local reset = root:CreateButton("All to Default", function()
		for _, setting in ipairs(RING_SETTINGS) do
			ring[setting.key] = nil
		end
		radial.Changed()
	end)
	local any = false
	for _, setting in ipairs(RING_SETTINGS) do
		any = any or ring[setting.key] ~= nil
	end
	reset:SetEnabled(any)
end

local function SetStatus(text, r, g, b)
	status:SetText(text or "")
	status:SetTextColor(r or 0.6, g or 0.6, b or 0.6)
end

------------------------------------------------------------------------------
-- What you can put on a slice: suggestions as you type, and the slice a name makes.
------------------------------------------------------------------------------

local SpellbookSpells = radial.SpellbookSpells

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

local function Suggest(query, entries, note)
	return ns.notify.Suggest(query, { { entries = entries, note = note } })
end

local SUGGEST = {
	spell = function(query)
		return Suggest(query, SpellbookSpells(), "spell")
	end,
	item = function(query)
		return ns.notify.SuggestItem(query)
	end,
	mount = function(query)
		local favorites, others = {}, {}
		for _, mount in ipairs(Mounts()) do
			table.insert(mount.favorite and favorites or others, mount)
		end
		return ns.notify.Suggest(query, { { entries = favorites, note = "favourite" }, { entries = others, note = "mount" } })
	end,
	toy = function(query)
		return Suggest(query, Toys(), "toy")
	end,
	macro = function(query)
		return Suggest(query, Macros(), "macro")
	end,
}

local function FindByName(entries, name)
	local lower = name:lower()
	for _, entry in ipairs(entries) do
		if entry.name:lower() == lower then
			return entry
		end
	end
end

-- The slice a typed name makes, or nil and what's wrong.
local function Resolve(sliceKind, text)
	text = strtrim(text or "")
	if text == "" then
		return nil, "Type a name first."
	end
	if sliceKind == "spell" then
		local spell = FindByName(SpellbookSpells(), text)
		if spell then
			return { kind = "spell", id = spell.id, name = spell.name }
		end
		local info = C_Spell and C_Spell.GetSpellInfo and C_Spell.GetSpellInfo(text)
		if info and info.spellID then
			return { kind = "spell", id = info.spellID, name = info.name }
		end
		return nil, ("No spell called %s in your spellbook."):format(text)
	elseif sliceKind == "item" then
		local item = FindByName(BagItems(), text)
		local id = item and item.id or C_Item.GetItemInfoInstant(text)
		if not id and ns.itemLookup and ns.itemLookup.Search then
			for _, match in ipairs(ns.itemLookup.Search(text:lower(), 30)) do
				if match.name and match.name:lower() == text:lower() then
					id = match.id or match.itemID
					break
				end
			end
		end
		if id then
			return { kind = "item", id = id }
		end
		return nil, ("No item called %s found."):format(text)
	elseif sliceKind == "mount" then
		local mount = FindByName(Mounts(), text)
		if mount then
			return { kind = "mount", id = mount.id }
		end
		return nil, ("You have no mount called %s."):format(text)
	elseif sliceKind == "toy" then
		local toy = FindByName(Toys(), text)
		if toy then
			return { kind = "toy", id = toy.id }
		end
		return nil, ("You have no toy called %s."):format(text)
	elseif sliceKind == "macro" then
		local macro = FindByName(Macros(), text)
		if macro then
			return { kind = "macro", name = macro.name }
		end
		return nil, ("You have no macro called %s."):format(text)
	elseif sliceKind == "macrotext" then
		return { kind = "macrotext", text = text }
	end
end
radial.Resolve = Resolve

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

-- A slice from the form or the cursor: it takes the selected slice's place, or goes on the end.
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
	if selectedSlice and ring.slices[selectedSlice] then
		ring.slices[selectedSlice] = slice
		radial.Changed()
		return
	end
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

local function AddFromForm()
	local slice, problem = Resolve(kind, addArea.box:GetText())
	if not slice then
		addArea.error:SetText(problem or "")
		return
	end
	if kind == "macrotext" then
		local label = strtrim(addArea.label:GetText() or "")
		slice.label = label ~= "" and label or nil
	end
	addArea.error:SetText("")
	addArea.box:SetText("")
	addArea.label:SetText("")
	addArea.box:ClearFocus()
	Put(slice)
end

local function SelectSlice(index)
	local ring = Selected()
	if ring and ring.auto then
		index = nil -- its slices come and go by themselves
	end
	selectedSlice = index
	local slice = ring and index and ring.slices[index]
	if slice then
		kind = slice.kind
		if slice.kind == "macrotext" then
			addArea.box:SetText(slice.text or "")
			addArea.label:SetText(slice.label or "")
		elseif TEXT_HINTS[slice.kind] then
			addArea.box:SetText((radial.Describe(slice)))
		end
	else
		addArea.box:SetText("")
		addArea.label:SetText("")
	end
	addArea.error:SetText("")
	Render()
end

------------------------------------------------------------------------------
-- The key: click, then press a key (with Alt, Ctrl, Shift) or a mouse button; right-click clears.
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

-- Only while capturing (the button takes the keyboard then, out of combat).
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
-- Drawing
------------------------------------------------------------------------------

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
			new.name = MakeLabel(new, "", "GameFontNormal")
			new.name:SetPoint("TOPLEFT", 12, -8)
			new.name:SetPoint("RIGHT", -70, 0)
			new.name:SetWordWrap(false)
			new.key = MakeLabel(new, "", "GameFontDisableSmall")
			new.key:SetPoint("TOPRIGHT", -10, -10)
			new.key:SetJustifyH("RIGHT")
			new.icons = {}
			for index = 1, 9 do
				local icon = new:CreateTexture(nil, "ARTWORK")
				icon:SetSize(16, 16)
				icon:SetPoint("BOTTOMLEFT", 12 + (index - 1) * 19, 8)
				icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
				new.icons[index] = icon
			end
			new.more = MakeLabel(new, "", "GameFontDisableSmall")
			new.more:SetPoint("BOTTOMLEFT", 12 + 9 * 19, 10)
			new:SetScript("OnClick", function(self)
				selectedID, selectedSlice, deleteArmed, notice = self.ringID, nil, false, nil
				if capturing then
					StopCapture()
				end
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
		card.key:SetText(mine and radial.KeyText(ring.key) or "Not this character")
		for index, icon in ipairs(card.icons) do
			local slice = ring.slices[index]
			icon:SetShown(slice ~= nil)
			if slice then
				local _, texture = radial.Describe(slice)
				icon:SetTexture(texture)
				icon:SetDesaturated(not mine)
			end
		end
		card.more:SetText(#ring.slices > #card.icons and ("+" .. (#ring.slices - #card.icons)) or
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

local function MyLimits()
	local _, class = UnitClass("player")
	return { false, class and { class = class } or false, { character = ns:PlayerName() } }
end

local function SameLimit(a, b)
	if not a or not b then
		return not a and not b
	end
	return a.class == b.class and a.character == b.character
end

local function RenderLimits(ring)
	local anchor = right.forLabel
	for index, limit in ipairs(MyLimits()) do
		local chip = limitChips[index]
		chip.limit = limit or nil
		local text = LimitLabel(limit or nil)
		chip.text:SetText(text)
		chip:SetWidth(chip.text:GetStringWidth() + 20)
		chip:SetSelected(SameLimit(ring.limit, limit or nil))
		chip:ClearAllPoints()
		chip:SetPoint("LEFT", anchor, "RIGHT", anchor == right.forLabel and 10 or 4, 0)
		chip:Show()
		anchor = chip
	end
	-- Made on another character: theirs, still picked.
	local other = limitChips[4]
	local isOther = ring.limit ~= nil
	for index = 1, 3 do
		isOther = isOther and not limitChips[index].isSelected
	end
	other:SetShown(isOther)
	if isOther then
		other.text:SetText(LimitLabel(ring.limit))
		other:SetWidth(other.text:GetStringWidth() + 20)
		other:SetSelected(true)
		other:ClearAllPoints()
		other:SetPoint("LEFT", anchor, "RIGHT", 4, 0)
	end
end

local function RenderAddArea(ring)
	addArea:SetShown(not ring.auto)
	if ring.auto then
		choicePool:ReleaseAll()
		return
	end
	local slice = selectedSlice and ring.slices[selectedSlice]
	addArea.title:SetText(slice and "Change This Slice" or "Add a Slice")
	for _, chip in pairs(kindChips) do
		chip:SetSelected(chip.kind == kind)
	end
	local typed = TEXT_HINTS[kind] ~= nil
	addArea.box:SetShown(typed)
	addArea.button:SetShown(typed)
	addArea.box:SetHint(TEXT_HINTS[kind])
	addArea.box:SetWidth(kind == "macrotext" and 260 or 300)
	addArea.box:SetMaxLetters(kind == "macrotext" and 255 or 120)
	addArea.label:SetShown(kind == "macrotext")
	addArea.button.text:SetText(slice and "Change" or "Add")
	addArea.button:ClearAllPoints()
	addArea.button:SetPoint("LEFT", kind == "macrotext" and addArea.label or addArea.box, "RIGHT", 6, 0)
	addArea.button:SetEnabled(#ring.slices < radial.MAX_SLICES or slice ~= nil)
	addArea.suggestions:Hide()
	-- Markers, rings and NraKit's windows: one click each.
	choicePool:ReleaseAll()
	addArea.none:Hide()
	if typed then
		return
	end
	local choices = {}
	if kind == "marker" then
		for _, id in ipairs({ 8, 7, 6, 5, 4, 3, 2, 1, 0 }) do
			table.insert(choices, { kind = "marker", id = id })
		end
	elseif kind == "ring" then
		for _, other in ipairs(radial.Rings()) do
			if other ~= ring then
				table.insert(choices, { kind = "ring", id = other.id })
			end
		end
		addArea.none:SetShown(#choices == 0)
	else
		for _, action in ipairs(radial.Actions()) do
			table.insert(choices, { kind = "nrakit", id = action.key })
		end
	end
	local x, y = 0, 0
	for _, choice in ipairs(choices) do
		local chip = choicePool:Acquire("choice", function()
			local new = UI.CreateFlatButton(addArea, "", 24)
			new:SetScript("OnClick", function(self)
				Put({ kind = self.choice.kind, id = self.choice.id })
			end)
			return new
		end)
		chip.choice = choice
		local name, icon = radial.Describe(choice)
		UI.SetButtonIcon(chip, icon, name, 16)
		if x + chip:GetWidth() > RIGHT_WIDTH - 2 * PAD then
			x, y = 0, y + 28
		end
		chip:ClearAllPoints()
		chip:SetPoint("TOPLEFT", addArea.kindRow, "BOTTOMLEFT", x, -8 - y)
		chip:Show()
		x = x + chip:GetWidth() + 4
	end
end

local AUTO_HINTS = {
	questItems = "Fills itself: the quest items in your bags you can use, and items that start a quest. They come and go as you loot and hand in.",
}

local function RenderSliceBar(ring)
	local slice = selectedSlice and ring.slices[selectedSlice]
	sliceBar.hint:SetShown(slice == nil)
	sliceBar.picked:SetShown(slice ~= nil)
	if ring.auto then
		sliceBar.hint:SetText(AUTO_HINTS[ring.auto] or "Fills itself.")
		return
	end
	if not slice then
		sliceBar.hint:SetText(#ring.slices == 0
			and "Add slices below, or drop spells, items, mounts and toys on the ring."
			or "Click a slice to change it, drag it round to move it. Drop spells, items, mounts and toys on the ring to add them.")
		return
	end
	local name, icon = radial.Describe(slice)
	sliceBar.icon:SetTexture(icon)
	sliceBar.name:SetText(name)
	local info = radial.KINDS[slice.kind]
	sliceBar.kind:SetText(info and info.label or "")
	UI.SetChipChecked(sliceBar.quick, ring.quick == selectedSlice)
end

-- Show Only for the picked slice: chips (one of each pair), or OPie's own condition.
local function RenderShowRow(ring)
	local slice = selectedSlice and ring.slices[selectedSlice]
	showRow:SetShown(slice ~= nil)
	if not slice then
		return
	end
	local opie = type(slice.showText) == "string" and slice.showText ~= ""
	showRow.opie:SetShown(opie)
	showRow.clear:SetShown(opie)
	for _, chip in ipairs(showChips) do
		chip:SetShown(not opie)
		if not opie then
			UI.SetChipChecked(chip, type(slice.show) == "table" and slice.show[chip.group] == chip.value)
		end
	end
	if opie then
		showRow.opie:SetText("OPie's condition: " .. slice.showText)
	end
end

local function RenderRing()
	local ring = Selected()
	right:SetShown(ring ~= nil)
	empty:SetShown(ring == nil)
	if not ring then
		return
	end
	if not nameBox:HasFocus() then
		nameBox:SetText(ring.name)
	end
	if capturing then
		keyButton.text:SetText("Press a key...")
		keyButton:SetSelected(true)
	else
		keyButton.text:SetText(ring.key and ("Key: " .. radial.KeyText(ring.key)) or "Set a Key")
		keyButton:SetSelected(ring.key == nil)
	end
	deleteButton.text:SetText(deleteArmed and "Click Again to Delete" or "Delete Ring")
	deleteButton:SetWidth(deleteButton.text:GetStringWidth() + 20)
	RenderLimits(ring)
	right.summary:SetText(radial.RingSummary(ring))

	-- What to know: in combat, no key, a key the game uses for something else.
	if notice then
		SetStatus(unpack(notice))
	elseif capturing then
		SetStatus("Press the key for this ring (with Alt, Ctrl or Shift if you like), or a mouse button. Esc cancels.")
	elseif InCombatLockdown() or radial.IsPending() then
		SetStatus("In combat: changes apply when you leave combat.", 1, 0.6, 0.2)
	elseif not ring.key then
		SetStatus("No key yet: set one to use this ring.", 1, 0.6, 0.2)
	elseif not radial.ForMe(ring) then
		SetStatus("This character doesn't get this ring.", 1, 0.6, 0.2)
	elseif radial.KeyBinding(ring.key) then
		SetStatus(("While NraKit's ring is on it, %s doesn't do %s."):format(radial.KeyText(ring.key),
			radial.KeyBinding(ring.key)))
	else
		SetStatus("")
	end

	view:SetRing(ring)
	local scale = math.min(1, (PREVIEW_HEIGHT - 10) / radial.ViewSize(#ring.slices))
	view:SetScale(scale)
	view:SetSelected(selectedSlice)
	preview.emptyText:SetShown(#ring.slices == 0)
	preview.emptyText:SetText(ring.auto and "Nothing to use right now" or "Empty ring")
	RenderSliceBar(ring)
	RenderShowRow(ring)
	RenderAddArea(ring)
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
	RenderList()
	RenderRing()
end

------------------------------------------------------------------------------
-- Window
------------------------------------------------------------------------------

-- Dragging a slice round the preview: the place it would go lights up.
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
	local index = radial.Pick(x / scale - cx, y / scale - cy, #ring.slices, 0)
	return index > 0 and index or nil
end

local function CreateWindow()
	frame = UI.CreateWindow("NraKitRingsFrame", "Radial Menus", WIDTH, HEIGHT, 0, "rings")
	local body = frame.body

	-- Left: the rings.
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
		selectedID, selectedSlice, kind = ring.id, nil, "spell"
		Render()
		nameBox:SetFocus()
		nameBox:HighlightText()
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
		UI.ShowTooltip(self, "Settings", "Radial Menus' settings: how every ring opens and behaves, unless a ring has its own (Ring Settings).")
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

	-- Nothing picked (no rings).
	empty = MakeLabel(body, "Make a ring with New Ring.", "GameFontDisable")
	empty:SetPoint("CENTER", LEFT_WIDTH / 2, 0)

	-- Right: the ring.
	right = CreateFrame("Frame", nil, body)
	right:SetPoint("TOPLEFT", LEFT_WIDTH + 1, 0)
	right:SetPoint("BOTTOMRIGHT")

	nameBox = UI.CreateTextBox(right, 190, "Ring name")
	nameBox:SetPoint("TOPLEFT", PAD, -PAD)
	nameBox:SetMaxLetters(40)
	local function SaveName()
		local ring = Selected()
		local name = strtrim(nameBox:GetText() or "")
		if ring and name ~= "" and name ~= ring.name then
			radial.Rename(ring, name)
		end
	end
	nameBox:HookScript("OnEditFocusLost", SaveName)
	nameBox:HookScript("OnEnterPressed", SaveName)

	keyButton = UI.CreateFlatButton(right, "Set a Key", 24)
	keyButton:SetWidth(170)
	keyButton:SetPoint("LEFT", nameBox, "RIGHT", 8, 0)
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
		UI.ShowTooltip(self, "Ring Key", "Click, then press the key (or Mouse Button 4 or 5, or the middle button) that opens this ring. Right-click to take the key off.")
	end)
	keyButton:SetScript("OnLeave", GameTooltip_Hide)
	keyButton:HookScript("OnHide", function()
		if capturing then
			capturing = false
			keyButton:EnableKeyboard(false)
		end
	end)

	deleteButton = UI.CreateFlatButton(right, "Delete Ring", 24)
	deleteButton:SetPoint("TOPRIGHT", -PAD, -PAD)
	deleteButton:SetScript("OnClick", function()
		local ring = Selected()
		if not ring then
			return
		end
		if not deleteArmed then
			deleteArmed = true
			Render()
			C_Timer.After(3, function()
				deleteArmed = false
				Render()
			end)
			return
		end
		deleteArmed = false
		selectedID, selectedSlice = nil, nil
		radial.DeleteRing(ring.id)
	end)

	shareButton = UI.CreateFlatButton(right, "Share in Chat", 24)
	shareButton:SetPoint("RIGHT", deleteButton, "LEFT", -6, 0)
	shareButton:SetScript("OnClick", function()
		local ring = Selected()
		if ring and ns.radialShare then
			ns.radialShare.Link(ring)
		end
	end)
	shareButton:SetScript("OnEnter", function(self)
		UI.ShowTooltip(self, "Share in Chat", "Puts a link to this ring in your chat box. Others with NraKit click it to see the ring and add it (the rings inside it come too). Its key and who gets it stay yours.")
	end)
	shareButton:SetScript("OnLeave", GameTooltip_Hide)

	right.forLabel = MakeLabel(right, "For", "GameFontNormalSmall")
	right.forLabel:SetPoint("TOPLEFT", PAD + 2, -PAD - 40)
	right.forLabel:SetTextColor(unpack(UI.TEXT_DIM))
	for index = 1, 4 do
		local chip = UI.CreateFlatButton(right, "", 22)
		chip:SetScript("OnClick", function(self)
			local ring = Selected()
			if ring and index <= 3 then
				radial.SetLimit(ring, self.limit)
			end
		end)
		limitChips[index] = chip
	end

	status = MakeLabel(right, "", "GameFontDisableSmall")
	-- This ring's own settings: a line saying how it behaves (its own in gold), and Ring
	-- Settings, a menu with each one (Default: the feature's, named).
	right.summary = MakeLabel(right, "", "GameFontHighlightSmall")
	right.summary:SetPoint("TOPLEFT", PAD + 2, -PAD - 66)
	right.summary:SetPoint("RIGHT", -PAD, 0)
	right.summary:SetWordWrap(false)
	local settingsButton = UI.CreateFlatButton(right, "Ring Settings", 22)
	settingsButton:SetPoint("TOPRIGHT", -PAD, -PAD - 34)
	settingsButton:SetScript("OnClick", function(self)
		local ring = Selected()
		if ring then
			MenuUtil.CreateContextMenu(self, function(_, root)
				radial.RingSettingsMenu(root, ring)
			end)
		end
	end)
	settingsButton:SetScript("OnEnter", function(self)
		UI.ShowTooltip(self, "Ring Settings", "How this ring opens and behaves. Default follows Radial Menus' settings; what this ring sets itself shows in gold.")
	end)
	settingsButton:SetScript("OnLeave", GameTooltip_Hide)

	status:SetPoint("TOPLEFT", PAD + 2, -PAD - 82)
	status:SetPoint("RIGHT", -PAD, 0)
	status:SetWordWrap(true)

	-- The preview: the ring itself. Drop things on it to add them.
	preview = CreateFrame("Button", nil, right)
	preview:SetPoint("TOPLEFT", 0, -PAD - PREVIEW_TOP)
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
		onClick = function(index)
			if GetCursorInfo() then
				selectedSlice = nil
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
			local name = radial.Describe(data)
			local info = radial.KINDS[data.kind]
			local text = (info and info.label or "") .. (ring.quick == index and ", the tap slice" or "")
			if data.kind == "ring" then
				text = text .. "\nLet go on it to open that ring, then click one of its slices."
			end
			if not radial.Knows(data) then
				text = text .. "\nThis character doesn't know it: it's left out of the ring."
			end
			local only = radial.ConditionWords(data)
			if only then
				text = text .. "\nShows only: " .. only
			end
			text = text .. "\nClick to change it, drag it round to move it."
			UI.ShowTooltip(slice, name, text)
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
	preview.emptyText = MakeLabel(preview, "Empty ring", "GameFontDisable")
	preview.emptyText:SetPoint("CENTER")

	-- The slice picked on the preview: it, Tap Slice, Remove. Otherwise a hint.
	sliceBar = CreateFrame("Frame", nil, right)
	sliceBar:SetPoint("TOPLEFT", PAD, -PAD - PREVIEW_TOP - PREVIEW_HEIGHT - 4)
	sliceBar:SetPoint("RIGHT", -PAD, 0)
	sliceBar:SetHeight(30)
	local barBg = sliceBar:CreateTexture(nil, "BACKGROUND")
	barBg:SetAllPoints()
	barBg:SetColorTexture(1, 1, 1, 0.04)
	sliceBar.hint = MakeLabel(sliceBar, "", "GameFontDisableSmall")
	sliceBar.hint:SetPoint("LEFT", 10, 0)
	sliceBar.hint:SetPoint("RIGHT", -10, 0)
	sliceBar.picked = CreateFrame("Frame", nil, sliceBar)
	sliceBar.picked:SetAllPoints()
	sliceBar.icon = sliceBar.picked:CreateTexture(nil, "ARTWORK")
	sliceBar.icon:SetSize(22, 22)
	sliceBar.icon:SetPoint("LEFT", 6, 0)
	sliceBar.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	sliceBar.name = MakeLabel(sliceBar.picked, "", "GameFontNormal")
	sliceBar.name:SetPoint("LEFT", sliceBar.icon, "RIGHT", 8, 0)
	sliceBar.kind = MakeLabel(sliceBar.picked, "", "GameFontDisableSmall")
	sliceBar.kind:SetPoint("LEFT", sliceBar.name, "RIGHT", 8, 0)
	local done = UI.CreateFlatButton(sliceBar.picked, "Done", 22)
	done:SetPoint("RIGHT", -4, 0)
	done:SetScript("OnClick", function()
		SelectSlice(nil)
	end)
	local remove = UI.CreateFlatButton(sliceBar.picked, "Remove", 22)
	remove:SetPoint("RIGHT", done, "LEFT", -4, 0)
	remove:SetScript("OnClick", function()
		local ring = Selected()
		if ring and selectedSlice then
			local index = selectedSlice
			selectedSlice = nil
			radial.RemoveSlice(ring, index)
		end
	end)
	sliceBar.quick = UI.CreateFlatButton(sliceBar.picked, "Tap Slice", 22)
	sliceBar.quick:SetPoint("RIGHT", remove, "LEFT", -4, 0)
	sliceBar.quick:SetScript("OnClick", function()
		local ring = Selected()
		if ring and selectedSlice then
			radial.SetTapSlice(ring, ring.quick ~= selectedSlice and selectedSlice or nil)
		end
	end)
	sliceBar.quick:SetScript("OnEnter", function(self)
		UI.ShowTooltip(self, "Tap Slice", "Tap the ring's key without moving the mouse to use this one (or click the middle of a ring kept open). Marked with a gold dot.")
	end)
	sliceBar.quick:SetScript("OnLeave", GameTooltip_Hide)

	-- Show Only: two rows of chips, one of each pair (click it again for either).
	showRow = CreateFrame("Frame", nil, right)
	showRow:SetPoint("TOPLEFT", sliceBar, "BOTTOMLEFT", 0, -6)
	showRow:SetPoint("RIGHT", -PAD, 0)
	showRow:SetHeight(50)
	local showLabel = MakeLabel(showRow, "Show Only", "GameFontNormalSmall")
	showLabel:SetPoint("TOPLEFT", 2, -5)
	showLabel:SetTextColor(unpack(UI.TEXT_DIM))
	showLabel:SetWidth(70)
	local column, rowAnchor = 0, nil
	for groupIndex, group in ipairs(radial.CONDITIONS) do
		for _, choice in ipairs({ group[1], group[2] }) do
			local chip = UI.CreateFlatButton(showRow, choice[2], 22)
			chip.group, chip.value = group.key, choice[1]
			chip:SetScript("OnClick", function(self)
				local ring = Selected()
				local slice = ring and selectedSlice and ring.slices[selectedSlice]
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
			if column == 0 then
				chip:SetPoint("TOPLEFT", 74, groupIndex <= 2 and 0 or -26)
			else
				chip:SetPoint("LEFT", rowAnchor, "RIGHT", 4, 0)
			end
			rowAnchor = chip
			column = (column + 1) % 4
			table.insert(showChips, chip)
		end
	end
	showRow.opie = MakeLabel(showRow, "", "GameFontHighlightSmall")
	showRow.opie:SetPoint("TOPLEFT", 74, -5)
	showRow.clear = UI.CreateFlatButton(showRow, "Remove Condition", 22)
	showRow.clear:SetPoint("LEFT", showRow.opie, "RIGHT", 8, 0)
	showRow.clear:SetScript("OnClick", function()
		local ring = Selected()
		local slice = ring and selectedSlice and ring.slices[selectedSlice]
		if slice then
			slice.showText = nil
			radial.Changed()
		end
	end)

	-- Add a Slice (Change This Slice while one is picked).
	addArea = CreateFrame("Frame", nil, right)
	addArea:SetPoint("TOPLEFT", showRow, "BOTTOMLEFT", 0, -6)
	addArea:SetPoint("BOTTOMRIGHT", -PAD, PAD)
	addArea.title = MakeLabel(addArea, "Add a Slice", "GameFontNormal")
	addArea.title:SetPoint("TOPLEFT", 2, 0)
	addArea.title:SetTextColor(unpack(UI.ACCENT))
	addArea.kindRow = CreateFrame("Frame", nil, addArea)
	addArea.kindRow:SetPoint("TOPLEFT", 0, -20)
	addArea.kindRow:SetSize(10, 22)
	local anchor
	for _, key in ipairs(KIND_ORDER) do
		local chip = UI.CreateFlatButton(addArea, radial.KINDS[key].label, 22)
		chip.kind = key
		chip:SetScript("OnClick", function(self)
			kind = self.kind
			addArea.error:SetText("")
			if not selectedSlice then
				addArea.box:SetText("")
			end
			Render()
		end)
		if anchor then
			chip:SetPoint("LEFT", anchor, "RIGHT", 4, 0)
		else
			chip:SetPoint("LEFT", addArea.kindRow, "LEFT", 0, 0)
		end
		kindChips[key] = chip
		anchor = chip
	end
	addArea.box = UI.CreateTextBox(addArea, 300, "")
	addArea.box:SetPoint("TOPLEFT", addArea.kindRow, "BOTTOMLEFT", 0, -10)
	addArea.box:HookScript("OnEnterPressed", AddFromForm)
	addArea.suggestions = UI.AttachAutocomplete(addArea.box, function(query)
		local suggest = SUGGEST[kind]
		return suggest and suggest(query)
	end)
	addArea.label = UI.CreateTextBox(addArea, 130, "Its name (optional)")
	addArea.label:SetPoint("LEFT", addArea.box, "RIGHT", 6, 0)
	addArea.label:SetMaxLetters(40)
	addArea.button = UI.CreateFlatButton(addArea, "Add", 24)
	addArea.button:SetWidth(80)
	addArea.button:SetSelected(true)
	addArea.button:SetScript("OnClick", AddFromForm)
	addArea.none = MakeLabel(addArea, "Make another ring first: then it can go on this one.", "GameFontDisableSmall")
	addArea.none:SetPoint("TOPLEFT", addArea.kindRow, "BOTTOMLEFT", 2, -12)
	addArea.error = MakeLabel(addArea, "", "GameFontNormalSmall")
	addArea.error:SetTextColor(1, 0.3, 0.3)
	addArea.error:SetPoint("TOPLEFT", addArea.box, "BOTTOMLEFT", 2, -6)

	frame:HookScript("OnShow", Render)
	frame:HookScript("OnHide", function()
		selectedSlice, dragging, deleteArmed = nil, nil, false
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
