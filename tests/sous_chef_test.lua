-- Sous Chef: the open profession's recipes are saved when the window opens, when you learn
-- one and when your skill goes up; not after every craft (the list updates after each one).

local skill = 50
local reads, schematics = 0, 0
C_TradeSkillUI = {
	IsTradeSkillReady = function()
		return true
	end,
	IsTradeSkillLinked = function()
		return false
	end,
	IsTradeSkillGuild = function()
		return false
	end,
	IsNPCCrafting = function()
		return false
	end,
	GetBaseProfessionInfo = function()
		return { profession = 3, skillLevel = skill }
	end,
	GetAllRecipeIDs = function()
		return { 101, 102 }
	end,
	GetRecipeInfo = function(id)
		reads = reads + 1
		return { learned = true, name = "Recipe " .. id, relativeDifficulty = skill < 60 and 1 or 2 }
	end,
	GetRecipeSchematic = function()
		schematics = schematics + 1
		return { reagentSlotSchematics = { { reagentType = 1, quantityRequired = 2, reagents = { { itemID = 2589 } } } } }
	end,
}
Enum.CraftingReagentType = { Basic = 1 }
-- Saving waits half a second; here it runs at once. (Redrawing the profession window's rows,
-- next frame, isn't part of this.)
C_Timer.After = function(delay, fn)
	if delay > 0 then
		fn()
	end
end

return {
	enable = { "sousChef" },
	run = function(t, ns, wow)
		local function Saved()
			for _, character in pairs(NraKitDB.sousChefRecipes or {}) do
				return character[3]
			end
		end

		t.test("opening the window saves the recipes", function()
			wow.fire("TRADE_SKILL_SHOW")
			t.ok(Saved() and Saved()[101], "saved")
			t.equal(Saved()[101].reagents[1].quantity, 2, "with what it needs")
		end)

		t.test("crafting (the list updating) doesn't read them all again", function()
			reads, schematics = 0, 0
			for _ = 1, 5 do
				wow.fire("TRADE_SKILL_LIST_UPDATE")
			end
			t.equal(reads, 0, "skill unchanged: nothing read")
		end)

		t.test("Ingredient List: what to buy for the recipes shown, each meat counted once", function()
			-- Meat 2672 (you have 3), Mild Spices 2678 (vendor; you have 1), Refreshing Spring Water 159.
			local have = { [2672] = 3, [2678] = 1, [159] = 0 }
			C_Item.GetItemCount = function(id)
				return have[id] or 0
			end
			local SCHEMATICS = {
				[301] = { { 2672, 1 }, { 2678, 1 } }, -- spiced meat: 1 meat, 1 spice
				[302] = { { 2672, 1 }, { 159, 2 } }, -- the same meat with water: none left by then
				[303] = { { 3173, 1 }, { 159, 1 } }, -- a meat you don't have
			}
			C_TradeSkillUI.GetRecipeSchematic = function(id)
				local slots = {}
				for _, reagent in ipairs(SCHEMATICS[id] or {}) do
					table.insert(slots, { reagentType = 1, quantityRequired = reagent[2], reagents = { { itemID = reagent[1] } } })
				end
				return { reagentSlotSchematics = slots }
			end
			C_Item.GetItemNameByID = function(id)
				return ({ [2678] = "Mild Spices", [159] = "Refreshing Spring Water" })[id]
			end
			local function Recipe(id, difficulty)
				return { recipeID = id, learned = true, canSkillUp = true, relativeDifficulty = difficulty or 1 }
			end
			local list, recipes = ns.sousChef.IngredientList({ Recipe(301), Recipe(302), Recipe(303) })
			t.equal(#list, 1, "one thing to buy")
			t.equal(list[1].itemID, 2678, "Mild Spices")
			t.equal(list[1].count, 2, "for 3 meat, having 1 spice: 2")
			t.equal(recipes, 1, "for one recipe (the next has no meat left)")

			list = ns.sousChef.IngredientList({ Recipe(302), Recipe(301) })
			t.equal(list[1].itemID, 159, "in the list's order: the water recipe gets the meat")
			t.equal(list[1].count, 6, "3 crafts, 2 water each")

			NraKitDB.sousChefSkillUpOnly = true
			list = ns.sousChef.IngredientList({ Recipe(301, 4) })
			t.equal(#list, 0, "grey (no skill-up): left out, as the option says")

			wipe(wow.printed)
			ns.sousChef.PrintIngredientList({ Recipe(301) })
			t.ok(wow.printed[2] and wow.printed[2]:find("2x Mild Spices", 1, true), "printed: one line per ingredient")
		end)

		t.test("skipping a recipe: left out, its meat free for the next; the panel; shopping", function()
			local have = { [2672] = 3, [2678] = 1, [159] = 0 }
			C_Item.GetItemCount = function(id)
				return have[id] or 0
			end
			local function Recipe(id)
				return { recipeID = id, name = "Recipe " .. id, learned = true, canSkillUp = true, relativeDifficulty = 1, icon = 1 }
			end
			local shown = { Recipe(301), Recipe(302) }
			ns.sousChef.SetSkipped(301, true)
			local list, recipes, skipped = ns.sousChef.IngredientList(shown)
			t.equal(skipped, 1, "one skipped")
			t.equal(list[1] and list[1].itemID, 159, "the next recipe gets the meat: water, not spices")
			wipe(wow.printed)
			ns.sousChef.PrintIngredientList(shown)
			t.ok(wow.printed[1]:find("(1 skipped)", 1, true), "the printed list says so")

			-- The panel, beside the profession window.
			ns.sousChef.ShownRecipes = function()
				return shown
			end
			local professionOpen = true
			ns.sousChef.ProfessionOpen = function()
				return professionOpen
			end
			ns.sousChef.TogglePanel()
			t.ok(NraKitIngredientList:IsShown(), "the panel")
			local function Rows(kind)
				return wow.findAll(function(frame)
					return rawget(frame, kind) ~= nil and wow.visible(frame)
				end)
			end
			t.equal(#Rows("entry"), 1, "one thing to buy")
			t.equal(#Rows("recipe"), 2, "both recipes listed (the skipped one too)")
			local skippedRow
			for _, row in ipairs(Rows("recipe")) do
				if rawget(row, "recipe").info.recipeID == 301 then
					skippedRow = row
				end
			end
			skippedRow.scripts.OnClick(skippedRow)
			t.ok(not ns.sousChef.IsSkipped(301), "ticked back in from the panel")
			t.equal(rawget(Rows("entry")[1], "entry").itemID, 2678, "the list follows: spices again")

			-- Shopping: the profession closed, buying ticks it off, then it closes.
			professionOpen = false
			wow.fire("BAG_UPDATE_DELAYED")
			t.ok(NraKitIngredientList:IsShown(), "stays open as a shopping list")
			have[2678] = 3
			wow.fire("BAG_UPDATE_DELAYED")
			t.equal(rawget(rawget(Rows("entry")[1], "have"), "text"), "bought", "bought: ticked off")
			for _ = 1, 10 do
				wow.advance(0.5)
			end
			t.ok(not NraKitIngredientList:IsShown(), "all bought: it closes")
		end)

		t.test("a skill-up saves them again, the reagents kept", function()
			reads, schematics = 0, 0
			skill = 60
			wow.fire("TRADE_SKILL_LIST_UPDATE")
			t.equal(reads, 2, "read again")
			t.equal(schematics, 0, "the reagents never change: not read again")
			t.equal(Saved()[101].difficulty, 2, "the new colour")
		end)
	end,
}
