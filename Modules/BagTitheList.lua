local _, ns = ...

-- Bag Tithe's list (an option, on by default): while Bag Tithe is active, a small panel beside
-- your bags with the highlighted slots, least valuable first: rank, icon, name, stack and what
-- it's worth, and the total. Hover a row to light its slot in the bags; click it to pick the
-- item up (to sell at a merchant, or drop elsewhere); Alt+click to ignore it; the trash button
-- picks it up to delete (below): the game's own dialog asks.

local UI = ns.UI
local tithe = ns.BagTithe

local WIDTH = 270
local ROW_HEIGHT = 26
local HEADER_HEIGHT = 30
local PAD = 8
local DELETE_ATLAS = "common-icon-delete"
local DELETE_TEXTURE = "Interface\\RaidFrame\\ReadyCheck-NotReady" -- if the atlas is missing

ns:RegisterDebug("tithe", "Bag Tithe: deleting items from its list")

local panel
local rows = {}

local function Money(copper)
	return GetMoneyString and GetMoneyString(copper, true) or tostring(copper)
end

local function QualityColor(quality)
	local color = quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
	if color then
		return color.r, color.g, color.b
	end
	return 1, 1, 1
end

---------------------------------------------------------------------------
-- Deleting: the game doesn't let addons delete items (DeleteCursorItem is protected: blocked
-- even from /run). So the trash button picks the item up, after checking the slot still holds
-- it, and you click outside your bags: the game's own delete dialog asks (typing DELETE for
-- good items) and deletes.
---------------------------------------------------------------------------

local holding -- the entry picked up to delete, while it's on the cursor

-- Picks the entry's item up to delete, if its slot still holds it. Returns true, or false and why.
function tithe.PickUpToDelete(entry)
	if InCombatLockdown() then
		return false, "Not in combat."
	end
	if GetCursorInfo() then
		return false, "Put down what you're holding first."
	end
	local info = C_Container.GetContainerItemInfo(entry.bag, entry.slot)
	if not info or info.itemID ~= entry.itemID or math.max(info.stackCount or 1, 1) ~= entry.count then
		ns:Debug("tithe", "slot %d:%d changed (now %s): not picked up", entry.bag, entry.slot, tostring(info and info.itemID))
		return false, "Your bags changed: that slot holds something else now."
	end
	C_Container.PickupContainerItem(entry.bag, entry.slot)
	local kind, itemID = GetCursorInfo()
	ns:Debug("tithe", "picked up %d:%d to delete: %s %s", entry.bag, entry.slot, tostring(kind), tostring(itemID))
	if kind ~= "item" or itemID ~= entry.itemID then
		ClearCursor()
		return false, "Couldn't pick it up."
	end
	holding = entry
	if tithe.onHolding then
		tithe.onHolding()
	end
	return true
end

-- What's held to delete (nil once it's put down, deleted or anything else is on the cursor).
function tithe.Holding()
	if holding then
		local kind, itemID = GetCursorInfo()
		if kind ~= "item" or itemID ~= holding.itemID then
			holding = nil
		end
	end
	return holding
end

---------------------------------------------------------------------------
-- The list
---------------------------------------------------------------------------

local function CreateRow(index)
	local row = CreateFrame("Button", nil, panel)
	row:SetHeight(ROW_HEIGHT)
	row:SetPoint("TOPLEFT", PAD, -HEADER_HEIGHT - (index - 1) * ROW_HEIGHT)
	row:SetPoint("RIGHT", -PAD, 0)
	row:RegisterForClicks("LeftButtonUp")
	local highlight = row:CreateTexture(nil, "HIGHLIGHT")
	highlight:SetAllPoints()
	highlight:SetColorTexture(1, 1, 1, 0.06)

	row.rank = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	row.rank:SetPoint("LEFT", 2, 0)
	row.rank:SetWidth(16)
	row.icon = row:CreateTexture(nil, "ARTWORK")
	row.icon:SetSize(20, 20)
	row.icon:SetPoint("LEFT", row.rank, "RIGHT", 4, 0)
	row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)

	-- The trash button: dim until the row is hovered, so it isn't hit while reading.
	row.delete = CreateFrame("Button", nil, row)
	row.delete:SetSize(18, 18)
	row.delete:SetPoint("RIGHT", -2, 0)
	row.delete.icon = row.delete:CreateTexture(nil, "ARTWORK")
	row.delete.icon:SetAllPoints()
	if C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(DELETE_ATLAS) then
		row.delete.icon:SetAtlas(DELETE_ATLAS)
	else
		row.delete.icon:SetTexture(DELETE_TEXTURE)
	end
	row.delete:SetAlpha(0.35)
	row.delete:SetMotionScriptsWhileDisabled(true)
	row.delete:SetScript("OnClick", function()
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		local ok, why = tithe.PickUpToDelete(row.entry)
		if not ok then
			ns:Print(why)
		end
	end)
	row.delete:SetScript("OnEnter", function(self)
		self:SetAlpha(1)
		if InCombatLockdown() then
			UI.ShowTooltip(self, "Delete", "Not in combat.")
		else
			UI.ShowTooltip(self, "Delete", "Picks it up: then click outside your bags, and the game asks before deleting it.")
		end
	end)
	row.delete:SetScript("OnLeave", function(self)
		self:SetAlpha(row:IsMouseOver() and 0.8 or 0.35)
		GameTooltip_Hide()
	end)

	row.value = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	row.value:SetPoint("RIGHT", row.delete, "LEFT", -6, 0)
	row.value:SetJustifyH("RIGHT")
	row.name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	row.name:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
	row.name:SetPoint("RIGHT", row.value, "LEFT", -6, 0)
	row.name:SetJustifyH("LEFT")
	row.name:SetWordWrap(false)

	row:SetScript("OnEnter", function(self)
		row.delete:SetAlpha(0.8)
		local entry = self.entry
		if not entry then
			return
		end
		tithe.HighlightSlot(entry.bag, entry.slot)
		GameTooltip:SetOwner(self, "ANCHOR_LEFT")
		GameTooltip:SetBagItem(entry.bag, entry.slot)
		GameTooltip:AddLine("Click to pick it up (sell it at a merchant), Alt+click to ignore it.", 0.5, 0.5, 0.5, true)
		GameTooltip:Show()
	end)
	row:SetScript("OnLeave", function()
		if not row.delete:IsMouseOver() then
			row.delete:SetAlpha(0.35)
		end
		tithe.HighlightSlot(nil)
		GameTooltip_Hide()
	end)
	row:SetScript("OnClick", function(self)
		local entry = self.entry
		if not entry then
			return
		end
		if IsAltKeyDown() then
			tithe:SetIgnored(entry.itemID, true)
		elseif not GetCursorInfo() then
			C_Container.PickupContainerItem(entry.bag, entry.slot)
		end
	end)
	rows[index] = row
	return row
end

-- Beside the bags: left of the leftmost bag frame shown (combined bags: that one), top level
-- with the frame holding the sort button.
local function Place()
	local holder = BagItemAutoSortButton and BagItemAutoSortButton:GetParent()
	local leftmost = holder
	local frames = ContainerFrameContainer and ContainerFrameContainer.ContainerFrames or {}
	for _, frame in ipairs(frames) do
		if frame:IsShown() and frame:GetLeft() and leftmost and leftmost:GetLeft() and frame:GetLeft() < leftmost:GetLeft() then
			leftmost = frame
		end
	end
	panel:ClearAllPoints()
	if leftmost and holder then
		panel:SetPoint("RIGHT", leftmost, "LEFT", -8, 0)
		panel:SetPoint("TOP", holder, "TOP", 0, 0)
	else
		panel:SetPoint("RIGHT", UIParent, "RIGHT", -420, 0)
	end
end

local function CreatePanel()
	panel = CreateFrame("Frame", "NraKitBagTitheList", UIParent)
	panel:SetWidth(WIDTH)
	panel:SetFrameStrata("HIGH")
	panel:EnableMouse(true)
	panel:Hide()
	local bg = panel:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	bg:SetColorTexture(unpack(UI.BG))
	UI.AddBorder(panel)
	panel.title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	panel.title:SetPoint("TOPLEFT", PAD + 2, -9)
	panel.title:SetText("Bag Tithe")
	panel.total = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	panel.total:SetPoint("TOPRIGHT", -PAD - 2, -10)
	panel.total:SetJustifyH("RIGHT")
	panel.empty = panel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	panel.empty:SetPoint("TOPLEFT", PAD + 2, -HEADER_HEIGHT - 4)
	panel.empty:SetText("Nothing to rank.")
	-- While an item is held to delete: what to do next, under the rows.
	panel.hint = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	panel.hint:SetPoint("BOTTOMLEFT", PAD + 2, PAD)
	panel.hint:SetPoint("RIGHT", -PAD - 2, 0)
	panel.hint:SetJustifyH("LEFT")
	panel.hint:SetTextColor(unpack(UI.GOLD))
	panel.hint:Hide()
	-- The hint goes once the item is put down or deleted.
	panel:RegisterEvent("CURSOR_CHANGED")
	panel:SetScript("OnEvent", function()
		if panel.hint:IsShown() and not tithe.Holding() then
			tithe.onHolding()
		end
	end)
end

local HINT_HEIGHT = 36

-- Shows (or takes away) what to do with the item held to delete.
local function UpdateHint()
	if not panel then
		return
	end
	local entry = tithe.Holding()
	if entry then
		local name = C_Item.GetItemInfo(entry.link or entry.itemID) or ("Item " .. entry.itemID)
		panel.hint:SetText("Click outside your bags to delete " .. name .. " (the game asks first), or click a bag slot to put it back.")
	end
	panel.hint:SetShown(entry ~= nil)
	panel:SetHeight(panel.baseHeight + (entry and HINT_HEIGHT or 0))
end
tithe.onHolding = UpdateHint

local function Show(ranked)
	if not (ranked and ns:GetOption("bagTitheList")) then
		if panel then
			panel:Hide()
		end
		return
	end
	if not panel then
		CreatePanel()
	end
	local total = 0
	for index, entry in ipairs(ranked.list) do
		local row = rows[index] or CreateRow(index)
		row.entry = entry
		row.rank:SetText(entry.rank)
		row.rank:SetTextColor(tithe.RankColor(entry.rank, entry.total))
		row.icon:SetTexture(entry.icon or C_Item.GetItemIconByID(entry.itemID) or 134400)
		local name = C_Item.GetItemInfo(entry.link or entry.itemID) or ("Item " .. entry.itemID)
		row.name:SetText(name .. (entry.count > 1 and ("|cff999999 x" .. entry.count .. "|r") or ""))
		row.name:SetTextColor(QualityColor(entry.quality))
		row.value:SetText(entry.known and "known" or tithe.FormatValue(entry.value))
		row.delete:SetEnabled(not InCombatLockdown())
		row:Show()
		total = total + entry.value
	end
	for index = #ranked.list + 1, #rows do
		rows[index]:Hide()
		rows[index].entry = nil
	end
	panel.empty:SetShown(#ranked.list == 0)
	panel.total:SetText(#ranked.list > 0 and string.format("%d |4slot:slots;, %s", #ranked.list, Money(total)) or "")
	panel.baseHeight = HEADER_HEIGHT + math.max(#ranked.list, 1) * ROW_HEIGHT + PAD
	UpdateHint()
	Place()
	panel:Show()
end

tithe.onRanked = Show

-- (For tests.)
function tithe.ListRows()
	local shown = {}
	for _, row in ipairs(rows) do
		if row:IsShown() and panel:IsShown() then
			table.insert(shown, row)
		end
	end
	return shown
end
