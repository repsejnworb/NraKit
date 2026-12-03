local _, ns = ...

-- Sous Chef's Ingredient List panel (the button at the top of the profession window): beside
-- the profession window, what to buy for the recipes it shows (its filters apply), then those
-- recipes, each with a tick: untick one (or Alt+click its row in the window) to leave it out.
-- Print to Chat puts the list in chat, one line per ingredient.
--
-- Close the profession window and the panel stays where it is as a shopping list: what's left
-- to buy counts down as the items land in your bags (bought lines tick off and go to the
-- bottom), and when it's all bought it says so and closes. (The recipes can only be read with
-- the profession window open, so they aren't listed then.)

local UI = ns.UI
local sousChef = ns.sousChef

local WIDTH, HEIGHT = 380, 480
local PAD = UI.PAD
local ITEM_ROW = 28
local RECIPE_ROW = 24
local CHECK = "Interface\\Buttons\\UI-CheckBox-Check"
local ALL_BOUGHT_CLOSE = 4 -- seconds the "all bought" message stays before the panel closes
local WATCH = 0.5 -- seconds between looks at the profession list (filters change it)

local frame, scroll, footer, printButton
local pool = UI.CreatePool()
local snapshot -- { { itemID, target, recipes } }: what you'll have when it's all bought
local signature -- the profession list's recipes last drawn (to notice a filter change)
local Render

local function MakeLabel(parent, font)
	local label = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlight")
	label:SetJustifyH("LEFT")
	label:SetWordWrap(false)
	return label
end

local DIFFICULTY_COLORS = {
	[Enum.TradeskillRelativeDifficulty.Optimal] = DIFFICULT_DIFFICULTY_COLOR,
	[Enum.TradeskillRelativeDifficulty.Medium] = FAIR_DIFFICULTY_COLOR,
	[Enum.TradeskillRelativeDifficulty.Easy] = EASY_DIFFICULTY_COLOR,
}

local function Header(content, text, y)
	local header = pool:Acquire("header", function()
		return MakeLabel(content, "GameFontNormalSmall")
	end)
	header:SetText(text:upper())
	header:SetTextColor(unpack(UI.GOLD))
	header:SetPoint("TOPLEFT", content, "TOPLEFT", PAD, y)
	return y - 20
end

local function Note(content, text, y)
	local note = pool:Acquire("note", function()
		local label = MakeLabel(content, "GameFontDisableSmall")
		label:SetWordWrap(true)
		return label
	end)
	note:SetText(text)
	note:SetPoint("TOPLEFT", content, "TOPLEFT", PAD, y)
	note:SetPoint("RIGHT", content, "RIGHT", -PAD, 0)
	return y - 34
end

-- A thing to buy: icon, "2x Name", how many you have; ticked once bought (shopping).
local function ItemRow(content, entry, y, width)
	local row = pool:Acquire("item", function()
		local button = CreateFrame("Button", nil, content)
		button:SetHeight(ITEM_ROW)
		local highlight = button:CreateTexture(nil, "HIGHLIGHT")
		highlight:SetAllPoints()
		highlight:SetColorTexture(1, 1, 1, 0.05)
		button.icon = button:CreateTexture(nil, "ARTWORK")
		button.icon:SetSize(22, 22)
		button.icon:SetPoint("LEFT", 2, 0)
		button.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		button.done = button:CreateTexture(nil, "OVERLAY")
		button.done:SetSize(16, 16)
		button.done:SetPoint("CENTER", button.icon, "CENTER")
		button.done:SetTexture(CHECK)
		button.have = MakeLabel(button, "GameFontDisableSmall")
		button.have:SetPoint("RIGHT", -4, 0)
		button.have:SetJustifyH("RIGHT")
		button.text = MakeLabel(button)
		button.text:SetPoint("LEFT", button.icon, "RIGHT", 8, 0)
		button.text:SetPoint("RIGHT", button.have, "LEFT", -8, 0)
		button:SetScript("OnEnter", function(self)
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetItemByID(self.entry.itemID)
			if self.entry.recipes and #self.entry.recipes > 0 then
				GameTooltip:AddLine("For " .. table.concat(self.entry.recipes, ", "), 1, 0.82, 0, true)
			end
			GameTooltip:Show()
		end)
		button:SetScript("OnLeave", GameTooltip_Hide)
		button:SetScript("OnClick", function(self)
			if IsModifiedClick() then
				HandleModifiedItemClick(sousChef.ItemLink(self.entry.itemID))
			end
		end)
		return button
	end)
	row.entry = entry
	row:SetWidth(width)
	row:SetPoint("TOPLEFT", content, "TOPLEFT", PAD, y)
	row.icon:SetTexture(C_Item.GetItemIconByID(entry.itemID))
	row.icon:SetDesaturated(entry.left <= 0)
	row.done:SetShown(entry.left <= 0)
	local name = C_Item.GetItemNameByID(entry.itemID) or ("item " .. entry.itemID)
	if entry.left <= 0 then
		row.text:SetText(name)
		row.text:SetTextColor(unpack(UI.TEXT_DIM))
		row.have:SetText("bought")
	else
		row.text:SetText(string.format("%dx %s", entry.left, name))
		row.text:SetTextColor(1, 1, 1)
		row.have:SetText(string.format("have %d", C_Item.GetItemCount(entry.itemID)))
	end
	return y - ITEM_ROW
end

-- A recipe: a tick (in the list or left out), its icon and name, how many, what it needs.
local function RecipeRow(content, recipe, y, width)
	local row = pool:Acquire("recipe", function()
		local button = CreateFrame("Button", nil, content)
		button:SetHeight(RECIPE_ROW)
		local highlight = button:CreateTexture(nil, "HIGHLIGHT")
		highlight:SetAllPoints()
		highlight:SetColorTexture(1, 1, 1, 0.05)
		button.box = button:CreateTexture(nil, "ARTWORK")
		button.box:SetSize(14, 14)
		button.box:SetPoint("LEFT", 4, 0)
		button.box:SetColorTexture(1, 1, 1, 0.12)
		button.check = button:CreateTexture(nil, "OVERLAY")
		button.check:SetSize(18, 18)
		button.check:SetPoint("CENTER", button.box, "CENTER", 1, 1)
		button.check:SetTexture(CHECK)
		button.icon = button:CreateTexture(nil, "ARTWORK")
		button.icon:SetSize(18, 18)
		button.icon:SetPoint("LEFT", button.box, "RIGHT", 8, 0)
		button.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		button.needs = MakeLabel(button, "GameFontDisableSmall")
		button.needs:SetPoint("RIGHT", -4, 0)
		button.needs:SetJustifyH("RIGHT")
		button.needs:SetWidth(120)
		button.name = MakeLabel(button, "GameFontHighlightSmall")
		button.name:SetPoint("LEFT", button.icon, "RIGHT", 6, 0)
		button.name:SetPoint("RIGHT", button.needs, "LEFT", -6, 0)
		button:SetScript("OnClick", function(self)
			PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
			sousChef.SetSkipped(self.recipe.info.recipeID, not self.recipe.skipped)
		end)
		button:SetScript("OnEnter", function(self)
			UI.ShowTooltip(self, self.recipe.info.name, self.recipe.skipped
				and "Left out. Click to put it back in the list."
				or "Click to leave it out (its secondaries aren't counted).")
		end)
		button:SetScript("OnLeave", GameTooltip_Hide)
		return button
	end)
	row.recipe = recipe
	row.wowheadPage, row.wowheadID = "spell", recipe.info.recipeID -- Copy Wowhead Link
	row:SetWidth(width)
	row:SetPoint("TOPLEFT", content, "TOPLEFT", PAD, y)
	row.check:SetShown(not recipe.skipped)
	row.icon:SetTexture(recipe.info.icon)
	row.icon:SetDesaturated(recipe.skipped == true)
	local color = DIFFICULTY_COLORS[recipe.info.relativeDifficulty]
	row.name:SetText(string.format("%s  |cff999999x%d|r", recipe.info.name or "?", recipe.crafts or 0))
	if color and not recipe.skipped then
		row.name:SetTextColor(color.r, color.g, color.b)
	else
		row.name:SetTextColor(unpack(recipe.skipped and UI.TEXT_DIM or UI.TEXT))
	end
	local needs = {}
	for _, item in ipairs(recipe.missing or {}) do
		table.insert(needs, C_Item.GetItemNameByID(item.itemID) or "?")
	end
	row.needs:SetText(recipe.skipped and "left out" or (#needs > 0 and table.concat(needs, ", ") or "has all"))
	return y - RECIPE_ROW
end

-- What's left to buy, from the snapshot: bought lines last.
local function Shopping()
	local entries = {}
	for index, entry in ipairs(snapshot or {}) do
		local left = entry.target - C_Item.GetItemCount(entry.itemID)
		table.insert(entries, { itemID = entry.itemID, left = math.max(left, 0), recipes = entry.recipes, order = index })
	end
	table.sort(entries, function(a, b)
		if (a.left > 0) ~= (b.left > 0) then
			return a.left > 0
		end
		return a.order < b.order -- otherwise as first needed
	end)
	return entries
end

local function Signature(recipes)
	local parts = {}
	for _, info in ipairs(recipes) do
		table.insert(parts, tostring(info.recipeID))
	end
	return table.concat(parts, ",")
end

local allBoughtAt -- when everything was bought (the panel closes a moment later)

function Render()
	if not (frame and frame:IsShown()) then
		return
	end
	pool:ReleaseAll()
	local content = scroll.content
	local width = content:GetWidth() - 2 * PAD
	local professionOpen = sousChef.ProfessionOpen()
	local built
	if professionOpen then
		-- Live from the profession window: what to buy now, and what you'll have when it's done.
		local shown = sousChef.ShownRecipes()
		signature = Signature(shown)
		built = sousChef.Build(shown)
		snapshot = {}
		for _, entry in ipairs(built.toBuy) do
			table.insert(snapshot, { itemID = entry.itemID, target = C_Item.GetItemCount(entry.itemID) + entry.count,
				recipes = entry.recipes })
		end
	end

	local y = -PAD
	local entries = Shopping()
	local left = 0
	for _, entry in ipairs(entries) do
		if entry.left > 0 then
			left = left + 1
		end
	end
	y = Header(content, professionOpen and "To Buy" or "Shopping List", y)
	if #entries == 0 then
		y = Note(content, "Nothing to buy for the recipes shown: you have what they need (or not their main ingredients).", y)
	elseif left == 0 then
		y = Note(content, "|cff40d040All bought: cook away!|r", y)
		allBoughtAt = allBoughtAt or GetTime()
	else
		allBoughtAt = nil
	end
	for _, entry in ipairs(entries) do
		y = ItemRow(content, entry, y, width)
	end

	if professionOpen then
		y = y - 10
		local count = #built.recipes - built.skipped
		y = Header(content, string.format("Recipes (%d of %d)", count, #built.recipes), y)
		for _, recipe in ipairs(built.recipes) do
			y = RecipeRow(content, recipe, y, width)
		end
		if #built.recipes == 0 then
			y = Note(content, "No recipe shown that you have the main ingredients for.", y)
		end
		footer:SetText("Untick a recipe (or Alt+click its row) to leave it out.")
	else
		footer:SetText("Ticks off as you buy. Open the profession again to change it.")
	end
	content:SetHeight(-y + PAD)
	printButton:SetShown(#entries > 0)
end

local function RequestRender()
	if frame and frame:IsShown() then
		Render()
	end
end

-- Puts the panel beside the profession window, or (that closed) where it is now on screen.
local function Place()
	local profession = ProfessionsFrame
	frame:ClearAllPoints()
	if sousChef.ProfessionOpen() and type(profession) == "table" then
		frame:SetPoint("TOPLEFT", profession, "TOPRIGHT", 4, 0)
	else
		frame:SetPoint("CENTER")
	end
end

local function KeepWhereItIs()
	local left, top = frame:GetLeft(), frame:GetTop()
	if left and top then
		frame:ClearAllPoints()
		frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
	end
end

local hookedProfession = false
local function HookProfession()
	if hookedProfession or type(ProfessionsFrame) ~= "table" or not ProfessionsFrame.HookScript then
		return
	end
	hookedProfession = true
	-- Closed: the panel stays put, as a shopping list.
	ProfessionsFrame:HookScript("OnHide", function()
		if frame and frame:IsShown() then
			KeepWhereItIs()
			Render()
		end
	end)
end

local function CreatePanel()
	frame = UI.CreateWindow("NraKitIngredientList", "Ingredient List", WIDTH, HEIGHT, 0)
	local body = frame.body
	printButton = UI.CreateFlatButton(frame.titleBar, "Print to Chat", 20)
	printButton:SetWidth(printButton.text:GetStringWidth() + 20)
	printButton:SetPoint("RIGHT", -34, 0)
	printButton:SetScript("OnClick", function()
		if sousChef.ProfessionOpen() then
			sousChef.PrintIngredientList()
		else
			for _, entry in ipairs(Shopping()) do
				if entry.left > 0 then
					ns:Print(string.format("%dx %s", entry.left, sousChef.ItemLink(entry.itemID)))
				end
			end
		end
	end)
	printButton:SetScript("OnEnter", function(self)
		UI.ShowTooltip(self, "Print to Chat", "The list in chat, one line per ingredient.")
	end)
	printButton:SetScript("OnLeave", GameTooltip_Hide)

	scroll = UI.CreateScrollArea(body)
	scroll:SetPoint("TOPLEFT", 0, -2)
	scroll:SetPoint("BOTTOMRIGHT", -13, 30)
	scroll.content:SetWidth(WIDTH - 15)
	footer = MakeLabel(body, "GameFontDisableSmall")
	footer:SetPoint("BOTTOMLEFT", PAD, 10)
	footer:SetPoint("RIGHT", -PAD, 0)

	-- Bags change (bought, cooked): the counts follow. The profession's list changes (a filter):
	-- looked at twice a second while it's open.
	local events = CreateFrame("Frame", nil, frame)
	events:SetScript("OnEvent", RequestRender)
	frame:HookScript("OnShow", function()
		events:RegisterEvent("BAG_UPDATE_DELAYED")
	end)
	frame:HookScript("OnHide", function()
		events:UnregisterEvent("BAG_UPDATE_DELAYED")
		allBoughtAt = nil
	end)
	local since = 0
	frame:SetScript("OnUpdate", function(_, elapsed)
		since = since + elapsed
		if since < WATCH then
			return
		end
		since = 0
		if allBoughtAt and GetTime() - allBoughtAt >= ALL_BOUGHT_CLOSE and not sousChef.ProfessionOpen() then
			frame:Hide()
			return
		end
		if sousChef.ProfessionOpen() and Signature(sousChef.ShownRecipes()) ~= signature then
			Render()
		end
	end)
	sousChef.onChanged = RequestRender
end

-- The button: opens the panel beside the profession window (or closes it).
function sousChef.TogglePanel()
	if not frame then
		CreatePanel()
	end
	HookProfession()
	if frame:IsShown() then
		frame:Hide()
		return
	end
	Place()
	frame:Show()
	Render()
end

function sousChef.PanelShown()
	return frame ~= nil and frame:IsShown()
end
