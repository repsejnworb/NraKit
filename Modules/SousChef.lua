local _, ns = ...

-- Sous Chef: marks recipes in the profession window where you have the main ingredients
-- (the meat, fish, eggs...) but are missing secondaries you can buy from a vendor (spices,
-- water, flour...), so you can grab them and cook instead of vendoring the meat. Item
-- tooltips on a main ingredient say what it cooks into and what's missing.
--
-- "Secondary" = sold by vendors: a built-in list of the common cooking ones, plus every
-- item seen for sale in unlimited supply at a merchant (remembered account-wide).
-- Recipes are read while the profession window is open and saved per character, so the
-- tooltips work with it closed.
--
-- An "Ingredient List" button at the top of the profession window opens a panel beside it
-- (SousChefList.lua): the secondaries to buy for every recipe the list shows (its filters
-- apply: skill-ups only...), and those recipes, each with a tick to leave it out. Recipes that
-- share a main ingredient don't both count it: they're gone through in the list's order, each
-- using up what it would need. Alt+click a recipe row to leave it out too (remembered,
-- account-wide: NraKitDB.sousChefSkipped = { [recipeID] = true }); its row says so.
--
-- Taint: we only add our own frames to Blizzard's recipe rows (hooksecurefunc on Init)
-- and never write Blizzard's Lua state (the recipe list's data is only read).

local module = {
	key = "sousChef",
	section = "Professions",
	name = "Sous Chef",
	description = "Marks cooking recipes where you have the main ingredient (like the meat) but are missing vendor-bought secondaries (like spices), with an icon of what to buy. Item tooltips on the main ingredient show what it cooks into. Open your cooking window once per character so Sous Chef knows your recipes.",
	default = false,
	options = {
		{
			key = "sousChefSkillUpOnly",
			header = "General",
			name = "Only recipes that give skill",
			description = "Leave out recipes that are grey for you (no skill-ups).",
			default = true,
		},
		{
			key = "sousChefTooltip",
			name = "Show in item tooltips",
			description = "On a main ingredient's tooltip, list the recipes it's used in and the secondaries you're missing.",
			default = true,
		},
		{
			key = "sousChefIngredientButton",
			name = "Ingredient List button",
			description = "A button at the top of the profession window that prints, in chat, the secondaries to buy for the recipes it shows (with its filters, like skill-ups only), one line each: \"3x Mild Spices\".",
			default = true,
		},
		{
			key = "sousChefAllProfessions",
			name = "Also in other professions",
			description = "Mark recipes in every profession, not just Cooking (e.g. First Aid, or crafts that use vendor thread or vials).",
			default = false,
		},
	},
}

-- Common vendor-sold cooking reagents. Anything else sold by a merchant in unlimited
-- supply is learned when you visit one.
local KNOWN_VENDOR_ITEMS = {
	[159] = true, -- Refreshing Spring Water
	[1179] = true, -- Ice Cold Milk
	[1205] = true, -- Melon Juice
	[2678] = true, -- Mild Spices
	[2692] = true, -- Hot Spices
	[3713] = true, -- Soothing Spices
	[17194] = true, -- Holiday Spices
	[30817] = true, -- Simple Flour
}

local VENDOR_KEY = "sousChefVendorItems"
local RECIPES_KEY = "sousChefRecipes"
local MARK_ICON_SIZE = 16
local SKIP_ICON = "Interface\\Buttons\\UI-GroupLoot-Pass-Up" -- left out of the Ingredient List
local MAX_TOOLTIP_RECIPES = 3

local SKILL_UP_DIFFICULTIES = {
	[Enum.TradeskillRelativeDifficulty.Optimal] = true,
	[Enum.TradeskillRelativeDifficulty.Medium] = true,
	[Enum.TradeskillRelativeDifficulty.Easy] = true,
}
local DIFFICULTY_COLORS = {
	[Enum.TradeskillRelativeDifficulty.Optimal] = DIFFICULT_DIFFICULTY_COLOR,
	[Enum.TradeskillRelativeDifficulty.Medium] = FAIR_DIFFICULTY_COLOR,
	[Enum.TradeskillRelativeDifficulty.Easy] = EASY_DIFFICULTY_COLOR,
}

local marks = {} -- recipe row -> our mark frame
local hookedRows = {}
local hookedInit -- our wrapped ProfessionsRecipeListRecipeMixin.Init
local primaryIndex -- itemID -> { recipe entries } for tooltips, rebuilt when recipes change

local sousChef = {}
ns.sousChef = sousChef

-- Recipes left out of the Ingredient List (Alt+click, or unticked in its panel).
local SKIPPED_KEY = "sousChefSkipped"

function sousChef.IsSkipped(recipeID)
	return NraKitDB[SKIPPED_KEY] ~= nil and NraKitDB[SKIPPED_KEY][recipeID] == true
end

function sousChef.SetSkipped(recipeID, skipped)
	NraKitDB[SKIPPED_KEY] = NraKitDB[SKIPPED_KEY] or {}
	NraKitDB[SKIPPED_KEY][recipeID] = skipped and true or nil
	if sousChef.refreshRows then
		sousChef.refreshRows() -- its row's mark
	end
	if sousChef.onChanged then
		sousChef.onChanged() -- the panel
	end
end


---------------------------------------------------------------------------
-- Data
---------------------------------------------------------------------------

local function IsVendorItem(itemID)
	return KNOWN_VENDOR_ITEMS[itemID] or (NraKitDB[VENDOR_KEY] and NraKitDB[VENDOR_KEY][itemID]) or false
end

local function CharacterRecipes()
	NraKitDB[RECIPES_KEY] = NraKitDB[RECIPES_KEY] or {}
	local saved = NraKitDB[RECIPES_KEY]
	local key = ns:PlayerName() .. "-" .. GetRealmName()
	-- Saved under the first name alone before, which two characters can share.
	local oldKey = UnitName("player") .. "-" .. GetRealmName()
	if not saved[key] and saved[oldKey] and oldKey ~= key then
		saved[key], saved[oldKey] = saved[oldKey], nil
	end
	saved[key] = saved[key] or {}
	return NraKitDB[RECIPES_KEY][key]
end

-- The basic reagents of a recipe: { { itemIDs = {...}, quantity = n }, ... }. A slot can
-- accept several items (e.g. quality tiers); they all count towards it.
local function ReadReagents(recipeID)
	local schematic = C_TradeSkillUI.GetRecipeSchematic(recipeID, false)
	if not schematic or not schematic.reagentSlotSchematics then
		return nil
	end
	local slots = {}
	for _, slot in ipairs(schematic.reagentSlotSchematics) do
		if slot.reagentType == Enum.CraftingReagentType.Basic and slot.required ~= false then
			local itemIDs = {}
			for _, reagent in ipairs(slot.reagents or {}) do
				if reagent.itemID then
					table.insert(itemIDs, reagent.itemID)
				end
			end
			if #itemIDs > 0 then
				table.insert(slots, { itemIDs = itemIDs, quantity = slot.quantityRequired or 1 })
			end
		end
	end
	return slots
end

local function CountItems(itemIDs, Have)
	local count = 0
	for _, itemID in ipairs(itemIDs) do
		count = count + (Have and Have(itemID) or C_Item.GetItemCount(itemID))
	end
	return count
end

-- How many crafts your main ingredients cover, and the secondaries missing for that many
-- ({ { itemID, count }, ... }, empty if you have everything). nil if the recipe has no
-- main ingredient or you don't have enough of them for one craft. Have(itemID): how many you
-- have (default: in your bags; the Ingredient List counts down as recipes use them).
local function Evaluate(reagents, Have)
	local crafts, secondaries = math.huge, {}
	local hasPrimary = false
	for _, slot in ipairs(reagents) do
		local have = CountItems(slot.itemIDs, Have)
		if IsVendorItem(slot.itemIDs[1]) then
			table.insert(secondaries, { slot = slot, have = have })
		else
			hasPrimary = true
			crafts = math.min(crafts, math.floor(have / slot.quantity))
		end
	end
	if not hasPrimary or crafts < 1 then
		return nil
	end
	local missing = {}
	for _, secondary in ipairs(secondaries) do
		local need = crafts * secondary.slot.quantity - secondary.have
		if need > 0 then
			table.insert(missing, { itemID = secondary.slot.itemIDs[1], count = need })
		end
	end
	return crafts, missing
end

local function GivesSkill(canSkillUp, difficulty)
	return canSkillUp and SKILL_UP_DIFFICULTIES[difficulty] or false
end

local function ProfessionAllowed(profession)
	return profession == Enum.Profession.Cooking or ns:GetOption("sousChefAllProfessions")
end

local function ItemName(itemID)
	return C_Item.GetItemNameByID(itemID) or ("item " .. itemID)
end

-- Saves the open profession's learned recipes for this character (used by tooltips): when the
-- window opens, you learn a recipe, or your skill goes up (the colours change). Not after every
-- craft: the list updates after each one, and that read every recipe twice a second.
local savedAtSkill = {} -- [profession] = skill level last saved at (this session)
local function SaveRecipes(force)
	if not C_TradeSkillUI.IsTradeSkillReady() or C_TradeSkillUI.IsTradeSkillLinked()
		or C_TradeSkillUI.IsTradeSkillGuild() or C_TradeSkillUI.IsNPCCrafting() then
		return
	end
	local base = C_TradeSkillUI.GetBaseProfessionInfo()
	local profession = base.profession
	if not profession then
		return
	end
	if not force and base.skillLevel ~= nil and savedAtSkill[profession] == base.skillLevel then
		return
	end
	savedAtSkill[profession] = base.skillLevel
	local before = CharacterRecipes()[profession] or {}
	local saved = {}
	for _, recipeID in ipairs(C_TradeSkillUI.GetAllRecipeIDs()) do
		local info = C_TradeSkillUI.GetRecipeInfo(recipeID)
		if info and info.learned and not info.isRecraft then
			-- A recipe's reagents never change: read once.
			local reagents = before[recipeID] and before[recipeID].reagents or ReadReagents(recipeID)
			if reagents and #reagents > 0 then
				saved[recipeID] = {
					name = info.name,
					canSkillUp = info.canSkillUp,
					difficulty = info.relativeDifficulty,
					reagents = reagents,
				}
			end
		end
	end
	CharacterRecipes()[profession] = saved
	primaryIndex = nil
end

local function GetPrimaryIndex()
	if primaryIndex then
		return primaryIndex
	end
	primaryIndex = {}
	for profession, recipes in pairs(CharacterRecipes()) do
		for _, entry in pairs(recipes) do
			entry.profession = profession
			for _, slot in ipairs(entry.reagents) do
				if not IsVendorItem(slot.itemIDs[1]) then
					for _, itemID in ipairs(slot.itemIDs) do
						primaryIndex[itemID] = primaryIndex[itemID] or {}
						table.insert(primaryIndex[itemID], entry)
					end
				end
			end
		end
	end
	return primaryIndex
end

-- Supply (-1 = unlimited) and whether it costs something other than gold.
local function GetMerchantSupply(index)
	if C_MerchantFrame and C_MerchantFrame.GetItemInfo then
		local info = C_MerchantFrame.GetItemInfo(index)
		return info and info.numAvailable, info and info.hasExtendedCost
	end
	local _, _, _, _, numAvailable, _, _, hasExtendedCost = GetMerchantItemInfo(index)
	return numAvailable, hasExtendedCost
end

-- Remember what merchants sell in unlimited supply: those are secondaries.
local function LearnMerchantItems()
	NraKitDB[VENDOR_KEY] = NraKitDB[VENDOR_KEY] or {}
	local learned = false
	for index = 1, GetMerchantNumItems() do
		local itemID = GetMerchantItemID(index)
		local numAvailable, hasExtendedCost = GetMerchantSupply(index)
		if itemID and numAvailable == -1 and not hasExtendedCost
			and not NraKitDB[VENDOR_KEY][itemID] then
			NraKitDB[VENDOR_KEY][itemID] = true
			learned = true
		end
	end
	if learned then
		primaryIndex = nil
	end
end

---------------------------------------------------------------------------
-- Recipe list marks
---------------------------------------------------------------------------

local function GetMark(row)
	local mark = marks[row]
	if mark then
		return mark
	end
	mark = CreateFrame("Frame", nil, row)
	mark:SetSize(MARK_ICON_SIZE, MARK_ICON_SIZE)
	mark:SetPoint("RIGHT", row, "RIGHT", -2, 0)
	mark.icon = mark:CreateTexture(nil, "OVERLAY")
	mark.icon:SetAllPoints()
	mark.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	mark.more = mark:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
	mark.more:SetPoint("RIGHT", mark, "LEFT", -1, 0)
	marks[row] = mark
	return mark
end

local function CurrentProfession()
	local info = C_TradeSkillUI.GetBaseProfessionInfo()
	return info and info.profession
end

local function ApplyMark(row)
	local mark = marks[row]
	if mark then
		mark:Hide()
		mark.crafts, mark.missing = nil, nil
	end
	if not ns:IsModuleEnabled(module.key) or not ProfessionAllowed(CurrentProfession()) then
		return
	end
	local elementData = row.GetElementData and row:GetElementData()
	local data = elementData and elementData.data
	local recipeInfo = data and data.recipeInfo
	if not recipeInfo or not recipeInfo.learned or recipeInfo.isRecraft then
		return
	end
	if ns:GetOption("sousChefSkillUpOnly") and not GivesSkill(recipeInfo.canSkillUp, recipeInfo.relativeDifficulty) then
		return
	end
	-- Left out of the Ingredient List: a dimmed mark says so (its tooltip, how to undo it).
	if sousChef.IsSkipped(recipeInfo.recipeID) then
		mark = GetMark(row)
		mark.crafts, mark.missing, mark.skipped = nil, nil, true
		mark.icon:SetTexture(SKIP_ICON)
		mark.icon:SetDesaturated(true)
		mark.icon:SetAlpha(0.7)
		mark.more:SetText("")
		mark:Show()
		return
	end
	local reagents = ReadReagents(recipeInfo.recipeID)
	if not reagents then
		return
	end
	local crafts, missing = Evaluate(reagents)
	if not crafts or #missing == 0 then
		return
	end

	mark = GetMark(row)
	mark.crafts, mark.missing, mark.skipped = crafts, missing, nil
	mark.icon:SetDesaturated(false)
	mark.icon:SetAlpha(1)
	mark.icon:SetTexture(C_Item.GetItemIconByID(missing[1].itemID))
	mark.more:SetText(#missing > 1 and ("+" .. (#missing - 1)) or "")
	mark:Show()

	-- Keep the recipe name from running under our icon.
	local reserved = MARK_ICON_SIZE + 4 + (#missing > 1 and mark.more:GetStringWidth() + 1 or 0)
	local count = row.Count and row.Count:IsShown() and row.Count:GetStringWidth() or 0
	local skillUps = row.SkillUps and row.SkillUps:GetWidth() or 0
	local maxWidth = row:GetWidth() - (reserved + count + 10 + skillUps)
	if row.Label and maxWidth > 0 and row.Label:GetWidth() > maxWidth then
		row.Label:SetWidth(maxWidth)
	end
end

-- Alt+click a recipe row: leave it out of the Ingredient List (or take it back). Observed with
-- HookScript; the click still selects the recipe as usual.
local altClickHooked = {}
local function OnRowClick(row)
	if not IsAltKeyDown() or not ns:IsModuleEnabled(module.key) then
		return
	end
	local elementData = row.GetElementData and row:GetElementData()
	local recipeInfo = elementData and elementData.data and elementData.data.recipeInfo
	if recipeInfo and recipeInfo.recipeID then
		local skip = not sousChef.IsSkipped(recipeInfo.recipeID)
		sousChef.SetSkipped(recipeInfo.recipeID, skip)
		ns:Print(string.format("Sous Chef: %s %s the Ingredient List.", recipeInfo.name or "that recipe",
			skip and "left out of" or "back in"))
	end
end

local function OnRowInit(row)
	if not altClickHooked[row] and row.HookScript then
		altClickHooked[row] = true
		row:HookScript("OnClick", OnRowClick)
	end
	ApplyMark(row)
end

local function HookRow(row)
	if not hookedRows[row] and row.Init and row.Init ~= hookedInit then
		hookedRows[row] = true
		hooksecurefunc(row, "Init", OnRowInit)
	end
end

local function GetRecipeScrollBox()
	local page = ProfessionsFrame and ProfessionsFrame.CraftingPage
	return page and page.RecipeList and page.RecipeList.ScrollBox
end

local function RefreshRows()
	local scrollBox = GetRecipeScrollBox()
	if scrollBox and scrollBox:IsVisible() then
		scrollBox:ForEachFrame(function(row)
			if row.Label and row.SkillUps then -- recipe rows, not category headers
				HookRow(row) -- rows created before we hooked the mixin
				ApplyMark(row)
			end
		end)
	end
end

-- Our tooltip on the row: what to buy and how many crafts it gives.
local function OnRecipeEnter(_, row)
	local mark = marks[row]
	if mark and mark:IsShown() and mark.skipped then
		GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
		GameTooltip_SetTitle(GameTooltip, "Sous Chef")
		GameTooltip_AddNormalLine(GameTooltip, "Left out of the Ingredient List. Alt+click to put it back.")
		GameTooltip:Show()
		return
	end
	if not mark or not mark:IsShown() or not mark.missing then
		return
	end
	GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
	GameTooltip_SetTitle(GameTooltip, "Sous Chef")
	local parts = {}
	for _, missing in ipairs(mark.missing) do
		table.insert(parts, string.format("%d× %s", missing.count, ItemName(missing.itemID)))
	end
	GameTooltip_AddNormalLine(GameTooltip, string.format("Buy %s to make %d.", table.concat(parts, ", "), mark.crafts))
	GameTooltip:Show()
end

local function HookRecipeList()
	if hookedInit or not ProfessionsRecipeListRecipeMixin then
		return
	end
	-- Rows copy the mixin's Init when they're created, so hooking it covers all new rows.
	hooksecurefunc(ProfessionsRecipeListRecipeMixin, "Init", OnRowInit)
	hookedInit = ProfessionsRecipeListRecipeMixin.Init
	EventRegistry:RegisterCallback("Professions.RecipeListOnEnter", OnRecipeEnter, module)
end

---------------------------------------------------------------------------
-- Ingredient List
---------------------------------------------------------------------------


-- Whether Sous Chef cares about a recipe: learned, not a recraft, giving skill (if that's the
-- option).
local function Counts(recipeInfo)
	return recipeInfo and recipeInfo.learned and not recipeInfo.isRecraft
		and (not ns:GetOption("sousChefSkillUpOnly") or GivesSkill(recipeInfo.canSkillUp, recipeInfo.relativeDifficulty))
end

-- The Ingredient List for these recipes (in this order):
--   toBuy = { { itemID, count, recipes = { name, ... } }, ... }   in the order first needed
--   recipes = { { info, crafts, missing = { { itemID, count } }, skipped }, ... }   the ones
--     you have the main ingredients for (skipped ones last)
--   skipped = how many of those are left out
-- Each recipe (not skipped) uses up the main ingredients and secondaries it would need, so
-- two recipes for the same meat don't both count it.
function sousChef.Build(recipeInfos)
	local left = {} -- itemID -> how many are left to use
	local function Have(itemID)
		if left[itemID] == nil then
			left[itemID] = C_Item.GetItemCount(itemID)
		end
		return left[itemID]
	end
	local function Use(itemIDs, count)
		for _, itemID in ipairs(itemIDs) do
			local used = math.min(Have(itemID), count)
			left[itemID] = left[itemID] - used
			count = count - used
		end
	end
	local toBuy, byItem, recipes, skippedList = {}, {}, {}, {}
	for _, recipeInfo in ipairs(recipeInfos) do
		local reagents = Counts(recipeInfo) and ReadReagents(recipeInfo.recipeID)
		local skipped = reagents and sousChef.IsSkipped(recipeInfo.recipeID)
		local crafts, missing = nil, nil
		if reagents then
			-- A skipped one is shown with what it would need, but takes nothing.
			crafts, missing = Evaluate(reagents, not skipped and Have or nil)
		end
		if crafts and skipped then
			table.insert(skippedList, { info = recipeInfo, crafts = crafts, missing = missing, skipped = true })
		elseif crafts then
			table.insert(recipes, { info = recipeInfo, crafts = crafts, missing = missing })
			for _, item in ipairs(missing) do
				local entry = byItem[item.itemID]
				if not entry then
					entry = { itemID = item.itemID, count = 0, recipes = {} }
					byItem[item.itemID] = entry
					table.insert(toBuy, entry)
				end
				entry.count = entry.count + item.count
				table.insert(entry.recipes, recipeInfo.name)
			end
			for _, slot in ipairs(reagents) do
				Use(slot.itemIDs, crafts * slot.quantity)
			end
		end
	end
	for _, entry in ipairs(skippedList) do
		table.insert(recipes, entry)
	end
	return { toBuy = toBuy, recipes = recipes, skipped = #skippedList }
end

-- The secondaries to buy: { { itemID, count }, ... }, and how many recipes need some.
function sousChef.IngredientList(recipeInfos)
	local built = sousChef.Build(recipeInfos)
	local needing = 0
	for _, recipe in ipairs(built.recipes) do
		if not recipe.skipped and #recipe.missing > 0 then
			needing = needing + 1
		end
	end
	return built.toBuy, needing, built.skipped
end

-- The recipes the profession window lists now, with its filters (all of them, also those
-- folded away under a category or scrolled out of view).
function sousChef.ShownRecipes()
	local scrollBox = GetRecipeScrollBox()
	local provider = scrollBox and scrollBox.GetDataProvider and scrollBox:GetDataProvider()
	local list = {}
	if provider and provider.EnumerateEntireRange then
		for _, node in provider:EnumerateEntireRange() do
			local data = node.GetData and node:GetData()
			if data and data.recipeInfo then
				table.insert(list, data.recipeInfo)
			end
		end
	end
	return list
end
local ShownRecipes = sousChef.ShownRecipes

-- Whether the profession window is up (the list follows it; closed, the panel is a shopping list).
function sousChef.ProfessionOpen()
	return type(ProfessionsFrame) == "table" and ProfessionsFrame:IsShown()
end

local function ItemLink(itemID)
	local _, link = C_Item.GetItemInfo(itemID)
	return link or ItemName(itemID)
end

sousChef.ItemLink = ItemLink

-- Prints what to buy for the recipes shown, one line per ingredient (and how many are skipped).
function sousChef.PrintIngredientList(recipeInfos)
	local list, recipes, skipped = sousChef.IngredientList(recipeInfos or ShownRecipes())
	local skippedNote = skipped > 0 and string.format(" |cff999999(%d skipped)|r", skipped) or ""
	if #list == 0 then
		ns:Print("Sous Chef: nothing to buy for the recipes shown (you have what they need, or not the main ingredients)."
			.. skippedNote)
		return
	end
	ns:Print(string.format("Sous Chef: to buy for %d %s you have the main ingredients for:%s", recipes,
		recipes == 1 and "recipe" or "recipes", skippedNote))
	for _, item in ipairs(list) do
		ns:Print(string.format("%dx %s", item.count, ItemLink(item.itemID)))
	end
end

-- The button at the top of the profession window (where NraKit Sell List sits at the mailbox).
local ingredientButton

local function UpdateIngredientButton()
	if ingredientButton then
		ingredientButton:SetShown(ns:IsModuleEnabled(module.key) and ns:GetOption("sousChefIngredientButton")
			and ProfessionAllowed(CurrentProfession()))
	end
end

local function CreateIngredientButton()
	local parent = ProfessionsFrame
	if ingredientButton or type(parent) ~= "table" or not parent.GetFrameLevel then
		return
	end
	ingredientButton = ns.UI.CreateFlatButton(parent, "Ingredient List", 20)
	-- Above the window's border and title, which are drawn far above the window itself.
	local title = parent.TitleContainer
	ingredientButton:SetFrameLevel((title and title:GetFrameLevel() or parent:GetFrameLevel() + 500) + 5)
	ingredientButton:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -30, -1)
	ingredientButton:SetScript("OnClick", function()
		if sousChef.TogglePanel then
			sousChef.TogglePanel()
		else
			sousChef.PrintIngredientList()
		end
	end)
	ingredientButton:SetScript("OnEnter", function(self)
		ns.UI.ShowTooltip(self, "Ingredient List", "What to buy for the recipes shown here (with your filters), and those recipes: untick one (or Alt+click its row) to leave it out. Stays open as a shopping list when you close this window.")
	end)
	ingredientButton:SetScript("OnLeave", GameTooltip_Hide)
	UpdateIngredientButton()
end

---------------------------------------------------------------------------
-- Item tooltips
---------------------------------------------------------------------------

local function OnItemTooltip(tooltip, data)
	if (tooltip ~= GameTooltip and tooltip ~= ItemRefTooltip) or not ns:IsModuleEnabled(module.key)
		or not ns:GetOption("sousChefTooltip") or not data or not data.id then
		return
	end
	local entries = GetPrimaryIndex()[data.id]
	if not entries then
		return
	end

	local lines = {}
	for _, entry in ipairs(entries) do
		local givesSkill = GivesSkill(entry.canSkillUp, entry.difficulty)
		if ProfessionAllowed(entry.profession) and (givesSkill or not ns:GetOption("sousChefSkillUpOnly")) then
			local crafts, missing = Evaluate(entry.reagents)
			if crafts then
				table.insert(lines, { entry = entry, crafts = crafts, missing = missing, givesSkill = givesSkill })
			end
		end
	end
	if #lines == 0 then
		return
	end
	-- Skill-ups first, then the recipes you can make most of.
	table.sort(lines, function(a, b)
		if a.givesSkill ~= b.givesSkill then
			return a.givesSkill
		end
		if a.crafts ~= b.crafts then
			return a.crafts > b.crafts
		end
		return a.entry.name < b.entry.name
	end)

	tooltip:AddLine(" ")
	tooltip:AddLine("Sous Chef", NORMAL_FONT_COLOR:GetRGB())
	for index = 1, math.min(#lines, MAX_TOOLTIP_RECIPES) do
		local line = lines[index]
		local color = DIFFICULTY_COLORS[line.entry.difficulty] or DISABLED_FONT_COLOR
		local status
		if #line.missing == 0 then
			status = string.format("ready (%d)", line.crafts)
		else
			local parts = {}
			for _, missing in ipairs(line.missing) do
				table.insert(parts, string.format("%d× %s", missing.count, ItemName(missing.itemID)))
			end
			status = "buy " .. table.concat(parts, ", ")
		end
		tooltip:AddDoubleLine(line.entry.name, status, color.r, color.g, color.b, 1, 1, 1)
	end
	if #lines > MAX_TOOLTIP_RECIPES then
		tooltip:AddLine(string.format("+%d more", #lines - MAX_TOOLTIP_RECIPES), DISABLED_FONT_COLOR:GetRGB())
	end
end

---------------------------------------------------------------------------
-- Module lifecycle
---------------------------------------------------------------------------

local saveQueued = false
local saveForced = false
local refreshQueued = false

local function QueueSave(force)
	saveForced = saveForced or force == true
	if not saveQueued then
		saveQueued = true
		C_Timer.After(0.5, function()
			saveQueued = false
			local forced = saveForced
			saveForced = false
			SaveRecipes(forced)
		end)
	end
end

local function QueueRefresh()
	if not refreshQueued then
		refreshQueued = true
		C_Timer.After(0, function()
			refreshQueued = false
			RefreshRows()
		end)
	end
end

sousChef.refreshRows = QueueRefresh

local eventFrame = CreateFrame("Frame")
eventFrame:SetScript("OnEvent", function(_, event, arg1)
	if event == "ADDON_LOADED" then
		if arg1 == "Blizzard_ProfessionsTemplates" or arg1 == "Blizzard_Professions" then
			HookRecipeList()
		end
	elseif event == "TRADE_SKILL_SHOW" or event == "NEW_RECIPE_LEARNED" then
		CreateIngredientButton()
		UpdateIngredientButton() -- shown for Cooking (or every profession, as the option says)
		QueueSave(true)
		QueueRefresh()
	elseif event == "TRADE_SKILL_LIST_UPDATE" then
		QueueSave()
		QueueRefresh()
	elseif event == "MERCHANT_SHOW" or event == "MERCHANT_UPDATE" then
		LearnMerchantItems()
	elseif event == "BAG_UPDATE_DELAYED" then
		QueueRefresh()
	end
end)

function module:OnInitialize()
	HookRecipeList()
	TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, OnItemTooltip)
	self:OnEnabledChanged(ns:IsModuleEnabled(self.key))
end

function module:OnEnabledChanged(enabled)
	eventFrame:UnregisterAllEvents()
	if enabled then
		HookRecipeList()
		if not hookedInit then
			eventFrame:RegisterEvent("ADDON_LOADED")
		end
		eventFrame:RegisterEvent("TRADE_SKILL_SHOW")
		eventFrame:RegisterEvent("TRADE_SKILL_LIST_UPDATE")
		eventFrame:RegisterEvent("NEW_RECIPE_LEARNED")
		eventFrame:RegisterEvent("MERCHANT_SHOW")
		eventFrame:RegisterEvent("MERCHANT_UPDATE")
		eventFrame:RegisterEvent("BAG_UPDATE_DELAYED")
	end
	UpdateIngredientButton()
	QueueRefresh()
end

function module:OnOptionChanged()
	QueueRefresh()
	UpdateIngredientButton()
end

ns:RegisterModule(module)
