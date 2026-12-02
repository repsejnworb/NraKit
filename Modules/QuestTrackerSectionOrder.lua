local _, ns = ...

-- Quest Tracker: the order of its sections, in the NraKit settings window (its Sections). A
-- list to drag a section up or down by its grip (or with its arrows), and Reset Order. The
-- game's own settings page has no such control: there it's on each section title's menu (Move
-- Up / Move Down).

local UI = ns.UI
local tracker = ns.questTracker

local ROW_HEIGHT = 22
local WIDTH = 280

-- A small arrow button: up (-1) or down (1).
local function ArrowButton(parent, by, onClick)
	local button = CreateFrame("Button", nil, parent)
	button:SetSize(18, 18)
	button.icon = button:CreateTexture(nil, "ARTWORK")
	button.icon:SetAllPoints()
	button.icon:SetAtlas("common-icon-forwardarrow")
	button.icon:SetRotation(by < 0 and math.pi / 2 or -math.pi / 2)
	local highlight = button:CreateTexture(nil, "HIGHLIGHT")
	highlight:SetAllPoints()
	highlight:SetColorTexture(1, 1, 1, 0.1)
	button:SetScript("OnClick", onClick)
	return button
end

function tracker.CreateOrderControl(parent)
	local control = CreateFrame("Frame", nil, parent)
	control:SetSize(WIDTH, ROW_HEIGHT * 8 + 30)
	control.rows = {}
	-- Where a dragged section would go: a line between two rows.
	control.marker = control:CreateTexture(nil, "OVERLAY")
	control.marker:SetColorTexture(unpack(UI.GOLD))
	control.marker:SetHeight(2)
	control.marker:Hide()

	local function Row(index)
		local row = control.rows[index]
		if row then
			return row
		end
		row = CreateFrame("Button", nil, control)
		row:SetSize(WIDTH, ROW_HEIGHT - 2)
		row:SetPoint("TOPLEFT", 0, -(index - 1) * ROW_HEIGHT)
		row.bg = row:CreateTexture(nil, "BACKGROUND")
		row.bg:SetAllPoints()
		row.bg:SetColorTexture(1, 1, 1, 0.04)
		local highlight = row:CreateTexture(nil, "HIGHLIGHT")
		highlight:SetAllPoints()
		highlight:SetColorTexture(1, 1, 1, 0.05)
		-- The grip: three short lines.
		for line = 1, 3 do
			local bar = row:CreateTexture(nil, "ARTWORK")
			bar:SetColorTexture(1, 1, 1, 0.35)
			bar:SetSize(10, 1)
			bar:SetPoint("LEFT", 8, 4 - (line - 1) * 4)
		end
		row.text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
		row.text:SetPoint("LEFT", 26, 0)
		row.down = ArrowButton(row, 1, function()
			tracker.MoveSection(row.key, 1)
			control:Refresh()
		end)
		row.down:SetPoint("RIGHT", -4, 0)
		row.up = ArrowButton(row, -1, function()
			tracker.MoveSection(row.key, -1)
			control:Refresh()
		end)
		row.up:SetPoint("RIGHT", row.down, "LEFT", -2, 0)
		row:RegisterForDrag("LeftButton")
		row:SetScript("OnDragStart", function(self)
			control.dragging = self.key
			self:SetAlpha(0.5)
		end)
		row:SetScript("OnDragStop", function(self)
			self:SetAlpha(1)
			control:Drop()
		end)
		control.rows[index] = row
		return row
	end

	-- Where the cursor is: the place the dragged section goes (1 to the number of sections).
	function control:DropIndex()
		local top = self:GetTop()
		local _, y = GetCursorPosition()
		y = y / self:GetEffectiveScale()
		local count = #tracker.SectionOrder()
		return math.max(1, math.min(count, math.floor((top - y) / ROW_HEIGHT) + 1))
	end

	function control:Drop()
		local key = self.dragging
		self.dragging = nil
		self.marker:Hide()
		if not key then
			return
		end
		local list = tracker.SectionOrder()
		local target = self:DropIndex()
		for index, each in ipairs(list) do
			if each == key then
				table.remove(list, index)
				break
			end
		end
		table.insert(list, target, key)
		tracker.SetSectionOrder(list)
		self:Refresh()
	end

	control:SetScript("OnUpdate", function(self)
		if not self.dragging then
			return
		end
		local index = self:DropIndex()
		self.marker:ClearAllPoints()
		self.marker:SetPoint("TOPLEFT", 0, -(index - 1) * ROW_HEIGHT + 1)
		self.marker:SetWidth(WIDTH)
		self.marker:Show()
	end)

	control.reset = UI.CreateFlatButton(control, "Reset Order", 22)
	control.reset:SetScript("OnClick", function()
		tracker.SetSectionOrder(nil)
		control:Refresh()
	end)

	function control:Refresh()
		local list = tracker.SectionOrder()
		for index, key in ipairs(list) do
			local row = Row(index)
			row.key = key
			row.text:SetText(tracker.SectionLabel(key))
			row.up:SetEnabled(index > 1)
			row.up:SetAlpha(index > 1 and 1 or 0.3)
			row.down:SetEnabled(index < #list)
			row.down:SetAlpha(index < #list and 1 or 0.3)
			row:Show()
		end
		self.reset:ClearAllPoints()
		self.reset:SetPoint("TOPLEFT", 0, -#list * ROW_HEIGHT - 4)
	end

	control:Refresh()
	return control
end
