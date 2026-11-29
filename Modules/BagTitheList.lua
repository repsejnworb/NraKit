local _, ns = ...

-- Bag Tithe's list (an option, on by default): while Bag Tithe is active, a small panel beside
-- your bags with the highlighted slots, least valuable first: rank, icon, name, stack and what
-- it's worth, and the total. Hover a row to light its slot in the bags; click it to pick the
-- item up (to sell at a merchant, or drop elsewhere); Alt+click to ignore it; the trash button
-- deletes it, always after asking (a stronger warning for something good or worth more than
-- the option says). Deleting checks the slot still holds that item: bags shift between asking
-- and answering (looting, sorting).

local UI = ns.UI
local tithe = ns.BagTithe

local WIDTH = 270
local ROW_HEIGHT = 26
local HEADER_HEIGHT = 30
local PAD = 8
local DIALOG_WIDTH, DIALOG_HEIGHT = 320, 132
local DELETE_ATLAS = "common-icon-delete"
local DELETE_TEXTURE = "Interface\\RaidFrame\\ReadyCheck-NotReady" -- if the atlas is missing
local WARN_COLOR = { 1, 0.3, 0.25 }

ns:RegisterDebug("tithe", "Bag Tithe: deleting items from its list")

local panel, dialog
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

-- Whether deleting it deserves the stronger warning: uncommon or better, or worth more than
-- the option (in gold).
function tithe.IsWorthWarning(entry)
	local limit = (ns:GetValue("bagTitheDeleteWarn") or 1) * 10000
	return (entry.quality or 0) >= 2 or entry.value > limit
end

---------------------------------------------------------------------------
-- Deleting
---------------------------------------------------------------------------

-- Deletes the entry's item from its bag slot, if that slot still holds it. Returns true when
-- it's gone, else false and why.
function tithe.Delete(entry)
	if InCombatLockdown() then
		return false, "Not in combat."
	end
	if GetCursorInfo() then
		return false, "Put down what you're holding first."
	end
	local info = C_Container.GetContainerItemInfo(entry.bag, entry.slot)
	if not info or info.itemID ~= entry.itemID or math.max(info.stackCount or 1, 1) ~= entry.count then
		ns:Debug("tithe", "slot %d:%d changed (now %s): not deleted", entry.bag, entry.slot, tostring(info and info.itemID))
		return false, "Your bags changed: that slot holds something else now. Nothing was deleted."
	end
	C_Container.PickupContainerItem(entry.bag, entry.slot)
	local kind, itemID = GetCursorInfo()
	if kind ~= "item" or itemID ~= entry.itemID then
		ns:Debug("tithe", "picking up %d:%d gave %s %s", entry.bag, entry.slot, tostring(kind), tostring(itemID))
		ClearCursor()
		return false, "Couldn't pick it up. Nothing was deleted."
	end
	DeleteCursorItem()
	if GetCursorInfo() then
		-- Still holding it: the game didn't let us.
		ns:Debug("tithe", "DeleteCursorItem left %d on the cursor", entry.itemID)
		ClearCursor()
		return false, "The game didn't allow it. Nothing was deleted."
	end
	ns:Debug("tithe", "deleted %s x%d from %d:%d", tostring(entry.link), entry.count, entry.bag, entry.slot)
	return true
end

---------------------------------------------------------------------------
-- The confirm dialog
---------------------------------------------------------------------------

local function CreateDialog()
	dialog = CreateFrame("Frame", "NraKitBagTitheDeleteDialog", UIParent)
	dialog:SetSize(DIALOG_WIDTH, DIALOG_HEIGHT)
	dialog:SetFrameStrata("DIALOG")
	dialog:SetToplevel(true)
	dialog:EnableMouse(true)
	dialog:EnableKeyboard(true)
	local shadow = dialog:CreateTexture(nil, "BACKGROUND", nil, -1)
	shadow:SetPoint("TOPLEFT", -6, 6)
	shadow:SetPoint("BOTTOMRIGHT", 6, -6)
	shadow:SetColorTexture(0, 0, 0, 0.55)
	local bg = dialog:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	bg:SetColorTexture(0.06, 0.06, 0.08, 0.98)
	UI.AddBorder(dialog)
	local accent = dialog:CreateTexture(nil, "ARTWORK")
	accent:SetPoint("TOPLEFT")
	accent:SetPoint("TOPRIGHT")
	accent:SetHeight(2)
	accent:SetColorTexture(unpack(WARN_COLOR))

	dialog.icon = dialog:CreateTexture(nil, "ARTWORK")
	dialog.icon:SetSize(36, 36)
	dialog.icon:SetPoint("TOPLEFT", 14, -16)
	dialog.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	dialog.title = dialog:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	dialog.title:SetPoint("TOPLEFT", dialog.icon, "TOPRIGHT", 10, 0)
	dialog.title:SetPoint("RIGHT", -14, 0)
	dialog.title:SetJustifyH("LEFT")
	dialog.title:SetWordWrap(false)
	dialog.worth = dialog:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	dialog.worth:SetPoint("TOPLEFT", dialog.title, "BOTTOMLEFT", 0, -4)
	dialog.worth:SetPoint("RIGHT", -14, 0)
	dialog.worth:SetJustifyH("LEFT")
	dialog.note = dialog:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	dialog.note:SetPoint("TOPLEFT", dialog.icon, "BOTTOMLEFT", 0, -10)
	dialog.note:SetPoint("RIGHT", -14, 0)
	dialog.note:SetJustifyH("LEFT")

	-- Cancel is the safe one: Enter and Escape both cancel. Delete is red, and only a click
	-- deletes.
	dialog.cancel = UI.CreateFlatButton(dialog, "Cancel", 24)
	dialog.cancel:SetWidth(70)
	dialog.cancel:SetPoint("BOTTOMRIGHT", -12, 12)
	dialog.cancel:SetSelected(true)
	dialog.cancel:SetScript("OnClick", function()
		dialog:Hide()
	end)
	dialog.delete = UI.CreateFlatButton(dialog, "Delete", 24)
	dialog.delete:SetWidth(70)
	dialog.delete:SetPoint("RIGHT", dialog.cancel, "LEFT", -6, 0)
	dialog.delete.bg:SetColorTexture(WARN_COLOR[1], WARN_COLOR[2], WARN_COLOR[3], 0.3)
	dialog.delete.text:SetTextColor(1, 0.85, 0.8)
	dialog.delete:SetScript("OnClick", function()
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		local ok, why = tithe.Delete(dialog.entry)
		dialog:Hide()
		if not ok then
			ns:Print(why)
		end
		tithe:Changed()
	end)

	dialog:SetScript("OnKeyDown", function(self, key)
		if key == "ENTER" or key == "ESCAPE" then
			self:SetPropagateKeyboardInput(false)
			self:Hide()
		else
			self:SetPropagateKeyboardInput(true)
		end
	end)
	-- Fighting starts: no deleting now.
	dialog:RegisterEvent("PLAYER_REGEN_DISABLED")
	dialog:SetScript("OnEvent", dialog.Hide)
end

-- Asks before deleting the entry's item (by `row`).
function tithe.AskDelete(entry, row)
	if not dialog then
		CreateDialog()
	end
	dialog.entry = entry
	dialog.icon:SetTexture(entry.icon or C_Item.GetItemIconByID(entry.itemID) or 134400)
	local name = C_Item.GetItemInfo(entry.link or entry.itemID) or ("Item " .. entry.itemID)
	dialog.title:SetText("Delete " .. name .. (entry.count > 1 and (" x" .. entry.count) or "") .. "?")
	dialog.title:SetTextColor(QualityColor(entry.quality))
	local warn = tithe.IsWorthWarning(entry)
	dialog.worth:SetText("Worth " .. Money(entry.value) .. (entry.known and " (a recipe you know)" or ""))
	dialog.worth:SetTextColor(unpack(warn and WARN_COLOR or UI.TEXT))
	dialog.note:SetText(warn and "|cffff5040This is worth more than most of your bag.|r This can't be undone."
		or "This can't be undone.")
	dialog:ClearAllPoints()
	dialog:SetPoint("TOPRIGHT", row, "BOTTOMRIGHT", 0, -2)
	dialog:Show()
	dialog:Raise()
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
	row.delete:SetScript("OnClick", function(self)
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		tithe.AskDelete(row.entry, row)
	end)
	row.delete:SetScript("OnEnter", function(self)
		self:SetAlpha(1)
		if InCombatLockdown() then
			UI.ShowTooltip(self, "Delete", "Not in combat.")
		else
			UI.ShowTooltip(self, "Delete", "Asks first.")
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
end

local function Show(ranked)
	if not (ranked and ns:GetOption("bagTitheList")) then
		if panel then
			panel:Hide()
		end
		if dialog then
			dialog:Hide()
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
	panel:SetHeight(HEADER_HEIGHT + math.max(#ranked.list, 1) * ROW_HEIGHT + PAD)
	Place()
	panel:Show()
	-- The dialog's item may have moved or gone: it's checked again on Delete anyway.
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
