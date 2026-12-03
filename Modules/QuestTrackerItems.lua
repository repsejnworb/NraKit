local _, ns = ...

-- Quest Tracker's quest item buttons: click one to use the quest's item, as in the game's tracker.
-- Using an item needs a secure button, which can't be moved, shown or hidden in combat. So these
-- sit on UIParent (never inside the tracker, which would then be locked too), placed over their
-- quest's row out of combat; in combat the tracker doesn't scroll, move or change its rows (see
-- QuestTracker.lua), so they stay over the right quest. The item is used by "item:<id>", never by
-- bag slot. Their cooldowns and tooltips work in combat too.

local tracker = ns.questTracker

local SIZE = 20

local buttons = {}

local function Button(index)
	local button = buttons[index]
	if button then
		return button
	end
	button = CreateFrame("Button", "NraKitQuestItem" .. index, UIParent, "SecureActionButtonTemplate")
	button:SetSize(SIZE, SIZE)
	button:SetFrameStrata("MEDIUM")
	-- Both: a secure button acts on the press when "cast on key down" is on (the game's default),
	-- on the release otherwise. Only "AnyUp" did nothing with that setting on.
	button:RegisterForClicks("AnyUp", "AnyDown")
	button:SetAttribute("type", "item")
	button.icon = button:CreateTexture(nil, "ARTWORK")
	button.icon:SetAllPoints()
	button.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	local highlight = button:CreateTexture(nil, "HIGHLIGHT")
	highlight:SetAllPoints()
	highlight:SetColorTexture(1, 1, 1, 0.2)
	button.cooldown = CreateFrame("Cooldown", nil, button, "CooldownFrameTemplate")
	button.cooldown:SetAllPoints()
	button:SetScript("OnEnter", function(self)
		if self.link then
			GameTooltip:SetOwner(self, "ANCHOR_LEFT")
			GameTooltip:SetHyperlink(self.link)
			GameTooltip:Show()
		end
	end)
	button:SetScript("OnLeave", GameTooltip_Hide)
	button:Hide()
	buttons[index] = button
	return button
end

local function UpdateCooldown(button)
	if not (button.logIndex and GetQuestLogSpecialItemCooldown) then
		return
	end
	local start, duration, enable = GetQuestLogSpecialItemCooldown(button.logIndex)
	if start and duration and enable and enable ~= 0 and duration > 0
		and not (issecretvalue and (issecretvalue(start) or issecretvalue(duration))) then
		button.cooldown:SetCooldown(start, duration)
	else
		button.cooldown:Clear()
	end
end

-- Puts a button over each quest row with an item that's in view (out of combat only): in the
-- list's view, and its section's when that scrolls on its own.
function tracker.PlaceItems()
	if InCombatLockdown() then
		return
	end
	local frame = tracker.frame
	local used = 0
	if frame and frame:IsShown() and frame.scroll:IsShown() then
		local top, bottom = frame.scroll:GetTop(), frame.scroll:GetBottom()
		for _, item in ipairs(tracker.rows) do
			local entry, row = item.entry, item.row
			local rowTop, rowBottom, rowRight = row:GetTop(), row:GetBottom(), row:GetRight()
			-- In view: of the list, and of its section when that scrolls on its own.
			local clip = item.clip
			local inTop = clip and clip:GetTop() and math.min(top or 0, clip:GetTop()) or top
			local inBottom = clip and clip:GetBottom() and math.max(bottom or 0, clip:GetBottom()) or bottom
			if entry.kind == "quest" and entry.item and rowTop and top and rowTop <= inTop + 1 and rowBottom >= inBottom - 1 then
				used = used + 1
				local button = Button(used)
				button:SetAttribute("item", "item:" .. entry.item.itemID)
				button.link, button.logIndex = entry.item.link, entry.item.logIndex
				button.rowItem = item
				button.icon:SetTexture(entry.item.icon)
				-- As big as the list is, over the row's right end (in screen units).
				local scale = row:GetEffectiveScale()
				button:SetScale(scale / UIParent:GetEffectiveScale())
				local own = button:GetEffectiveScale()
				button:ClearAllPoints()
				button:SetPoint("RIGHT", UIParent, "BOTTOMLEFT", (rowRight - 2) * scale / own, (rowTop + rowBottom) / 2 * scale / own)
				button:SetFrameLevel(frame:GetFrameLevel() + 20)
				button:Show()
				button:SetAlpha(item.alpha or 1)
				UpdateCooldown(button)
			end
		end
	end
	for index = used + 1, #buttons do
		buttons[index]:Hide()
	end
	ns:Debug("tracker", "%d quest item buttons", used)
end

-- Each as faded as its row (focus, scroll edges): opacity may change in combat too.
function tracker.FadeItems()
	for _, button in ipairs(buttons) do
		if button:IsShown() then
			-- (and with the list, faded in combat: In combat, Faded)
			local list = tracker.frame and tracker.frame.combatFactor or 1
			button:SetAlpha((button.rowItem and button.rowItem.alpha or 1) * list)
		end
	end
end

-- All of them away (out of combat, or as a fight starts: still allowed then).
function tracker.HideItems()
	if InCombatLockdown() then
		return
	end
	for _, button in ipairs(buttons) do
		button:Hide()
	end
end

function tracker.ItemsShown()
	for _, button in ipairs(buttons) do
		if button:IsShown() then
			return true
		end
	end
	return false
end

local events = CreateFrame("Frame")
events:RegisterEvent("BAG_UPDATE_COOLDOWN")
events:SetScript("OnEvent", function()
	for _, button in ipairs(buttons) do
		if button:IsShown() then
			UpdateCooldown(button)
		end
	end
end)
