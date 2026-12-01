local _, ns = ...

-- How a ring looks (Radial Menus): a translucent disc, its slices as round icons clockwise from
-- the top with their cooldowns, a gold rim on the one the mouse points at (a little bigger), and
-- in the middle that slice's name. The same view is the live ring (inside the secure anchor, see
-- RadialMenus.lua) and the editor's preview (editable: slices can be clicked and dragged).

local UI = ns.UI
local radial = ns.radial

local MASK = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
local SLICE = 40 -- an icon's size
local GAP = 14 -- between icons round the ring
local MIN_RADIUS = 66
local EDGE = 14 -- disc beyond the icons

-- How far from the middle the icons sit, for `count` slices.
function radial.Radius(count)
	return math.max(MIN_RADIUS, count * (SLICE + GAP) / (2 * math.pi))
end

-- The whole ring's width (and height).
function radial.ViewSize(count)
	return 2 * (radial.Radius(count) + SLICE / 2 + EDGE)
end

local function Circle(parent, layer, size, r, g, b, a)
	local texture = parent:CreateTexture(nil, layer)
	texture:SetSize(size, size)
	texture:SetColorTexture(r, g, b, a)
	local mask = parent:CreateMaskTexture()
	mask:SetTexture(MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
	mask:SetAllPoints(texture)
	texture:AddMaskTexture(mask)
	return texture
end

local function CreateSlice(view, editable)
	local slice = CreateFrame(editable and "Button" or "Frame", nil, view)
	slice:SetSize(SLICE, SLICE)
	slice.rim = Circle(slice, "BACKGROUND", SLICE + 6, 0.12, 0.12, 0.15, 1)
	slice.rim:SetPoint("CENTER")
	slice.icon = slice:CreateTexture(nil, "ARTWORK")
	slice.icon:SetAllPoints()
	local mask = slice:CreateMaskTexture()
	mask:SetTexture(MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
	mask:SetAllPoints(slice.icon)
	slice.icon:AddMaskTexture(mask)
	slice.cooldown = CreateFrame("Cooldown", nil, slice, "CooldownFrameTemplate")
	slice.cooldown:SetAllPoints()
	slice.cooldown:SetSwipeTexture(MASK)
	slice.cooldown:SetDrawEdge(false)
	if slice.cooldown.SetUseCircularEdge then
		slice.cooldown:SetUseCircularEdge(true)
	end
	slice.count = slice:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
	slice.count:SetPoint("BOTTOMRIGHT", 2, -2)
	-- The tap slice: a gold dot (what letting go in the middle uses).
	slice.quick = Circle(slice, "OVERLAY", 9, UI.GOLD[1], UI.GOLD[2], UI.GOLD[3], 1)
	slice.quick:SetPoint("CENTER", slice, "TOPRIGHT", -3, -3)
	-- A ring inside the ring: a small mark that it opens one.
	slice.nested = slice:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	slice.nested:SetPoint("BOTTOMLEFT", -2, -2)
	slice.nested:SetText("»")
	slice.nested:SetTextColor(UI.GOLD[1], UI.GOLD[2], UI.GOLD[3])
	-- Its number key while the ring is open (1-9, 0).
	slice.number = slice:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
	slice.number:SetPoint("TOPLEFT", -3, 3)
	if editable then
		slice:RegisterForClicks("LeftButtonUp", "RightButtonUp")
		slice:RegisterForDrag("LeftButton")
	end
	return slice
end

local function SetSliceSize(slice, size)
	slice:SetSize(size, size)
	slice.rim:SetSize(size + 6, size + 6)
end

-- options: { editable, onClick(index, mouseButton), onDragStart(index), onDragStop(index),
-- onReceiveDrag(index), onEnter(index, frame), onLeave() }; index: the slice's place in the ring.
-- The view's own places (highlight, selected) count the slices it shows: all of them, or the
-- ones in `order` (SetRing; the live ring leaves out slices whose Show Only doesn't fit now).
function radial.CreateRingView(parent, options)
	options = options or {}
	local view = CreateFrame("Frame", nil, parent)
	view.options = options
	view.slices = {}
	view.disc = Circle(view, "BACKGROUND", 100, 0.03, 0.03, 0.05, 0.72)
	view.disc:SetPoint("CENTER")
	view.discEdge = Circle(view, "BACKGROUND", 102, 1, 1, 1, 0.08)
	view.discEdge:SetPoint("CENTER")
	view.discEdge:SetDrawLayer("BACKGROUND", -1)
	view.hub = Circle(view, "BORDER", 92, 0, 0, 0, 0.35)
	view.hub:SetPoint("CENTER")
	-- Toward the mouse: a gold dot on the hub's edge.
	view.pointer = Circle(view, "OVERLAY", 8, UI.GOLD[1], UI.GOLD[2], UI.GOLD[3], 0.9)
	view.pointer:Hide()
	view.name = view:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	view.name:SetPoint("CENTER", 0, 6)
	view.name:SetWidth(88)
	view.name:SetWordWrap(true)
	view.name:SetMaxLines(2)
	view.detail = view:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	view.detail:SetPoint("TOP", view.name, "BOTTOM", 0, -3)
	view.detail:SetWidth(88)

	function view:Slice(index)
		local slice = self.slices[index]
		if not slice then
			slice = CreateSlice(self, options.editable)
			slice.place = index
			local function Index(each)
				return self.order[each.place]
			end
			if options.editable then
				slice:SetScript("OnClick", function(each, mouseButton)
					if options.onClick then
						options.onClick(Index(each), mouseButton)
					end
				end)
				slice:SetScript("OnDragStart", function(each)
					if options.onDragStart then
						options.onDragStart(Index(each))
					end
				end)
				slice:SetScript("OnDragStop", function(each)
					if options.onDragStop then
						options.onDragStop(Index(each))
					end
				end)
				slice:SetScript("OnReceiveDrag", function(each)
					if options.onReceiveDrag then
						options.onReceiveDrag(Index(each))
					end
				end)
				slice:SetScript("OnEnter", function(each)
					if options.onEnter then
						options.onEnter(Index(each), each)
					end
				end)
				slice:SetScript("OnLeave", function()
					if options.onLeave then
						options.onLeave()
					end
				end)
			end
			self.slices[index] = slice
		end
		return slice
	end

	-- "+" where the next slice goes (the editor): click it to add one, or drop something on it.
	function view:Ghost()
		if not self.ghost then
			local ghost = CreateFrame("Button", nil, self)
			ghost:SetSize(SLICE, SLICE)
			ghost.ring = Circle(ghost, "BACKGROUND", SLICE + 6, 1, 1, 1, 0.12)
			ghost.ring:SetPoint("CENTER")
			ghost.fill = Circle(ghost, "BORDER", SLICE, 0.05, 0.05, 0.07, 1)
			ghost.fill:SetPoint("CENTER")
			ghost.plus = ghost:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
			ghost.plus:SetPoint("CENTER", 0, 1)
			ghost.plus:SetText("+")
			ghost.plus:SetTextColor(unpack(UI.TEXT_DIM))
			ghost:SetScript("OnEnter", function(each)
				each.plus:SetTextColor(unpack(UI.GOLD))
				if options.onGhostEnter then
					options.onGhostEnter(each)
				end
			end)
			ghost:SetScript("OnLeave", function(each)
				each.plus:SetTextColor(unpack(UI.TEXT_DIM))
				GameTooltip_Hide()
			end)
			ghost:SetScript("OnClick", function()
				if options.onGhost then
					options.onGhost()
				end
			end)
			ghost:SetScript("OnReceiveDrag", function()
				if options.onReceiveDrag then
					options.onReceiveDrag(nil)
				end
			end)
			self.ghost = ghost
		end
		return self.ghost
	end

	-- The slice at a place (nil: none).
	function view:Data(place)
		return self.ring and place and self.order[place] and self.ring.slices[self.order[place]]
	end

	-- Lays out `ring` (nil: empty), all its slices or those in `order` (their indexes).
	function view:SetRing(ring, order)
		self.ring = ring
		if not order then
			order = {}
			for index = 1, ring and #ring.slices or 0 do
				order[index] = index
			end
		end
		self.order = order
		local count = #order
		-- The editor's ghost slot (where the next slice goes) takes a place of its own.
		local places = count + ((options.ghost and ring and #ring.slices < radial.MAX_SLICES) and 1 or 0)
		self.places = places
		local radius = radial.Radius(places)
		local size = radial.ViewSize(places)
		self:SetSize(size, size)
		self.disc:SetSize(size, size)
		self.discEdge:SetSize(size + 2, size + 2)
		self.hub:SetSize(2 * (radius - SLICE / 2 - 8), 2 * (radius - SLICE / 2 - 8))
		self.radius = radius
		for index, slice in ipairs(self.slices) do
			slice:SetShown(index <= count)
		end
		if options.ghost then
			local ghost = self:Ghost()
			ghost:SetShown(places > count)
			local angle = radial.Angle(places, places)
			ghost:ClearAllPoints()
			ghost:SetPoint("CENTER", self, "CENTER", radius * math.cos(angle), radius * math.sin(angle))
		end
		for index = 1, count do
			local slice = self:Slice(index)
			local angle = radial.Angle(index, places)
			slice:ClearAllPoints()
			slice:SetPoint("CENTER", self, "CENTER", radius * math.cos(angle), radius * math.sin(angle))
			local data = self:Data(index)
			local _, icon = radial.Describe(data)
			slice.icon:SetTexture(icon)
			slice.quick:SetShown(ring.quick == order[index])
			slice.nested:SetShown(data.kind == "ring")
			local numbered = options.numbers and index <= 10 and radial.NumberKeys(ring)
			slice.number:SetText(numbered and tostring(index % 10) or "")
		end
		self.highlight, self.selected = nil, nil
		self:Refresh()
		self:SetHighlight(0)
	end

	-- Cooldowns, counts and what can't be used now, for every slice.
	function view:Refresh()
		local ring = self.ring
		if not ring then
			return
		end
		local numbers = ns:GetValue("radialMenusCooldownNumbers") ~= false
		for index in ipairs(self.order) do
			local data = self:Data(index)
			local slice = self:Slice(index)
			local start, duration = radial.Cooldown(data)
			if start then
				slice.cooldown:SetHideCountdownNumbers(not numbers)
				slice.cooldown:SetCooldown(start, duration)
			else
				slice.cooldown:Clear()
			end
			local count = radial.Count(data)
			slice.count:SetText(count and count ~= 1 and tostring(count) or "")
			-- As action bars: red out of range of your target, blue short of mana (rage...).
			local reach = radial.Reach(data)
			local usable = reach == "power" or radial.Usable(data)
			slice.icon:SetDesaturated(not usable or radial.CoolingDown(data))
			if reach == "range" then
				slice.icon:SetVertexColor(0.9, 0.25, 0.25)
			elseif reach == "power" then
				slice.icon:SetVertexColor(0.35, 0.45, 1)
			else
				slice.icon:SetVertexColor(usable and 1 or 0.5, usable and 1 or 0.5, usable and 1 or 0.5)
			end
		end
	end

	local function Paint(slice, index)
		local lit = index == view.highlight
		local picked = index == view.selected
		if lit or picked then
			slice.rim:SetColorTexture(UI.GOLD[1], UI.GOLD[2], UI.GOLD[3], lit and 1 or 0.6)
		else
			slice.rim:SetColorTexture(0.12, 0.12, 0.15, 1)
		end
		SetSliceSize(slice, lit and SLICE * 1.18 or SLICE)
	end

	-- The slice the mouse points at (0: the middle; the tap slice's name shows then).
	function view:SetHighlight(index, dx, dy)
		local ring = self.ring
		self.highlight = index
		for each, slice in ipairs(self.slices) do
			if slice:IsShown() then
				Paint(slice, each)
			end
		end
		if dx and index > 0 then
			local length = math.sqrt(dx * dx + dy * dy)
			local reach = self.hub:GetWidth() / 2 - 6
			self.pointer:ClearAllPoints()
			self.pointer:SetPoint("CENTER", self, "CENTER", dx / length * reach, dy / length * reach)
			self.pointer:Show()
		else
			self.pointer:Hide()
		end
		local shown = self:Data(index)
		if index == 0 and ring and ring.quick then
			for place, each in ipairs(self.order) do
				if each == ring.quick then
					shown = self:Data(place)
				end
			end
		end
		if shown then
			local name = radial.Describe(shown)
			self.name:SetText(name)
			self.name:SetTextColor(UI.GOLD[1], UI.GOLD[2], UI.GOLD[3])
			local start, duration = radial.Cooldown(shown)
			if start then
				self.detail:SetText(("%ds"):format(math.ceil(start + duration - GetTime())))
			else
				self.detail:SetText(index == 0 and "Tap slice" or "")
			end
		else
			self.name:SetText(ring and ring.name or "")
			self.name:SetTextColor(unpack(UI.TEXT))
			self.detail:SetText(ring and ring.auto and #self.order == 0 and "Nothing to use right now" or "")
		end
	end

	-- The editor's slice being changed (a gold rim of its own).
	function view:SetSelected(index)
		self.selected = index
		for each, slice in ipairs(self.slices) do
			if slice:IsShown() then
				Paint(slice, each)
			end
		end
	end

	return view
end

-- Its cooldown is running (the game says so even in combat, when the times are secret).
function radial.CoolingDown(slice)
	if (slice.kind == "spell" or slice.kind == "mount") and C_Spell and C_Spell.GetSpellCooldown then
		local info = C_Spell.GetSpellCooldown(slice.id or slice.name)
		return info ~= nil and info.isActive == true and info.isOnGCD ~= true
	end
	return radial.Cooldown(slice) ~= nil
end

------------------------------------------------------------------------------
-- The live ring: inside the secure anchor, shown when a ring's key goes down.
------------------------------------------------------------------------------

local OPEN_SECONDS = 0.12
local REFRESH_SECONDS = 0.25

-- The slice's tooltip, as the game shows it for a spell or item; its text for a macro.
function radial.SetTooltip(tooltip, slice)
	local name = radial.Describe(slice)
	if (slice.kind == "spell" or slice.kind == "mount") and slice.id and tooltip.SetSpellByID then
		tooltip:SetSpellByID(slice.id)
	elseif slice.kind == "item" and tooltip.SetItemByID then
		tooltip:SetItemByID(slice.id)
	elseif slice.kind == "toy" and tooltip.SetToyByItemID then
		tooltip:SetToyByItemID(slice.id)
	elseif slice.kind == "macro" then
		tooltip:AddLine(name, 1, 1, 1)
		local _, _, body = GetMacroInfo(slice.name)
		if body then
			tooltip:AddLine(body, 0.8, 0.8, 0.8, true)
		end
	elseif slice.kind == "macrotext" then
		tooltip:AddLine(name, 1, 1, 1)
		tooltip:AddLine(slice.text, 0.8, 0.8, 0.8, true)
	else
		tooltip:AddLine(name, 1, 1, 1)
		if slice.kind == "ring" then
			tooltip:AddLine("Opens this ring", 0.8, 0.8, 0.8)
		end
	end
	tooltip:Show()
end

function radial.CreateDisplay(anchor, catcher)
	local display = radial.CreateRingView(anchor, { numbers = true })
	display:SetPoint("CENTER")
	radial.display = display
	local opened, refreshed = 0, 0

	local function Origin()
		return anchor:GetAttribute("nrakit-x") or 0, anchor:GetAttribute("nrakit-y") or 0
	end

	display:SetScript("OnUpdate", function(self)
		local now = GetTime()
		-- Opening: a quick fade and grow.
		local progress = math.min(1, (now - opened) / OPEN_SECONDS)
		local scale = radial.Scale(self.ring) / 100
		self:SetAlpha(progress)
		self:SetScale(scale * (0.88 + 0.12 * progress))
		if now - refreshed > REFRESH_SECONDS then
			refreshed = now
			self:Refresh()
		end
		local ring = self.ring
		if not ring then
			return
		end
		local x, y = GetCursorPosition()
		local uiScale = UIParent:GetEffectiveScale()
		local ox, oy = Origin()
		local dx, dy = x / uiScale - ox, y / uiScale - oy
		local index = radial.Pick(dx, dy, #self.order, radial.DeadZone(ring))
		if index ~= self.highlight then
			self:SetHighlight(index, dx, dy)
			-- Its tooltip beside the ring (or none, in the middle).
			local data = self:Data(index)
			if data and ns:GetValue("radialMenusTooltips") ~= false then
				GameTooltip:SetOwner(self, "ANCHOR_NONE")
				GameTooltip:ClearAllPoints()
				GameTooltip:SetPoint("LEFT", self, "RIGHT", 8, 0)
				radial.SetTooltip(GameTooltip, data)
				self.tooltip = true
			elseif self.tooltip then
				GameTooltip:Hide()
				self.tooltip = false
			end
		elseif index > 0 then
			self:SetHighlight(index, dx, dy) -- the pointer follows the mouse
		end
		if catcher:IsShown() and index == 0 and not ring.quick then
			self.detail:SetText("Click a slice")
		end
	end)

	-- Opened (or a ring inside it opened in its place): the slices the restricted code says
	-- show now ("1,3,4,").
	anchor:HookScript("OnShow", function()
		local ring, order = radial.previewRing, nil
		if ring then
			order = radial.VisibleOrder(ring)
		else
			ring = radial.active[anchor:GetAttribute("nrakit-ring") or 0]
			order = {}
			for index in tostring(anchor:GetAttribute("nrakit-visible") or ""):gmatch("%d+") do
				table.insert(order, tonumber(index))
			end
		end
		ns:Debug("rings", "Open %s, showing %d of %d", ring and ring.name or "?", #order, ring and #ring.slices or 0)
		opened, refreshed = GetTime(), GetTime()
		display:SetRing(ring, order)
		display:SetAlpha(0)
	end)
	anchor:HookScript("OnHide", function()
		radial.previewRing = nil
		if display.tooltip then
			GameTooltip:Hide()
			display.tooltip = false
		end
		ns:Debug("rings", "Closed")
	end)
	return display
end

-- /nra preview rings: your first ring (or Target Markers) in the middle of the screen for a few
-- seconds; point at its slices. Not in combat (the ring's frame is the game's then).
local PREVIEW_SECONDS = 6
ns:RegisterPreview("rings", "Radial Menus: a ring in the middle of the screen (point at its slices)", function()
	local anchor = radial.anchor
	if not anchor or InCombatLockdown() or anchor:IsShown() then
		return
	end
	local ring = radial.active[1] or radial.Rings()[1]
	if not ring then
		return
	end
	radial.previewRing = ring
	anchor:SetAttribute("nrakit-x", UIParent:GetWidth() / 2)
	anchor:SetAttribute("nrakit-y", UIParent:GetHeight() / 2)
	anchor:ClearAllPoints()
	anchor:SetPoint("CENTER", UIParent, "CENTER")
	anchor:Show()
	C_Timer.After(PREVIEW_SECONDS, function()
		if radial.previewRing == ring and not InCombatLockdown() then
			anchor:Hide()
		end
	end)
end)
