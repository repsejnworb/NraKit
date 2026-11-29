-- Bag Tithe: the least valuable bag slots, priced at a vendor or (Auctionator) the auction
-- house when that's more; soulbound items at vendor price.

Enum.BagIndex = { Backpack = 0 }
local BAG = {
	{ itemID = 1, stackCount = 20 }, -- Silk Cloth: 1s50c at a vendor, 30s at the auction house
	{ itemID = 2, stackCount = 1 }, -- a grey: 5s at a vendor, no auction price
	{ itemID = 3, stackCount = 1, isBound = true }, -- soulbound: 1s at a vendor (its auction price doesn't count)
}
C_Container.GetContainerNumSlots = function(bag)
	return bag == 0 and #BAG or 0
end
C_Container.GetContainerItemInfo = function(bag, slot)
	local item = bag == 0 and BAG[slot]
	if item then
		return { itemID = item.itemID, stackCount = item.stackCount, isBound = item.isBound, hyperlink = "item:" .. item.itemID }
	end
end
-- The cursor: pick up from a slot, delete what's on it.
local cursor, deleted
C_Container.PickupContainerItem = function(bag, slot)
	if bag == 0 and BAG[slot] then
		cursor = { slot = slot, itemID = BAG[slot].itemID }
	end
end
GetCursorInfo = function()
	if cursor then
		return "item", cursor.itemID
	end
end
ClearCursor = function()
	cursor = nil
end
DeleteCursorItem = function()
	if cursor then
		deleted = table.remove(BAG, cursor.slot)
		cursor = nil
	end
end
InCombatLockdown = function()
	return false
end
ITEM_QUALITY_COLORS = { [1] = { r = 1, g = 1, b = 1, hex = "|cffffffff" } }
CreateAtlasMarkup = function(atlas)
	return "[" .. atlas .. "]"
end
local VENDOR = { [1] = 150, [2] = 500, [3] = 100 }
C_Item.GetItemInfo = function(item)
	local id = tonumber(tostring(item):match("%d+"))
	return "Item " .. id, "item:" .. id, 1, 1, 1, "", "", 20, "", 1, VENDOR[id]
end
local AH = { [1] = 3000, [3] = 999999 }
Auctionator = { API = { v1 = {
	GetAuctionPriceByItemID = function(_, id)
		return AH[id]
	end,
	GetAuctionPriceByItemLink = function(_, link)
		return AH[tonumber(tostring(link):match("%d+"))]
	end,
} } }

return {
	enable = { "bagTithe" },
	run = function(t, ns, wow)

		local function Ranks()
			local ranked = ns.BagTithe.RankSlots()
			return ranked[1], ranked[2], ranked[3] -- slot keys are bag * 1000 + slot: bag 0
		end

		t.test("with auction prices, a valuable trade good isn't junk", function()
			local silk, grey, bound = Ranks()
			t.equal(bound.rank, 1, "the soulbound item: 1s at a vendor (its auction price doesn't count)")
			t.equal(grey.rank, 2, "the grey: 5s")
			t.equal(silk.rank, 3, "the Silk Cloth last: 20 x 30s at the auction house")
			t.equal(silk.value, 20 * 3000, "worth its auction price")
		end)

		t.test("with the option off, vendor prices only", function()
			ns:SetSetting("bagTitheAuction", false)
			local silk, grey = Ranks()
			t.equal(silk.value, 20 * 150, "Silk Cloth at vendor price")
			t.ok(grey.rank < silk.rank, "the grey (5s) still under 20 Silk Cloth (30s)")
			ns:SetSetting("bagTitheAuction", true)
			t.noErrors()
		end)

		local function Activate()
			local button = wow.findAll(function(frame)
				return rawget(frame, "activeGlow") ~= nil
			end)[1]
			button:GetScript("OnClick")(button)
			ns.BagTithe.RefreshNow()
		end
		local Refresh = ns.BagTithe.RefreshNow
		local function Names()
			local names = {}
			for _, row in ipairs(ns.BagTithe.ListRows()) do
				table.insert(names, rawget(row.name, "text"))
			end
			return table.concat(names, ", ")
		end
		local function Dialog()
			return _G.NraKitBagTitheDeleteDialog
		end

		t.test("active, a list beside the bags: least valuable first, with the total", function()
			Activate()
			t.ok(_G.NraKitBagTitheList and _G.NraKitBagTitheList:IsShown(), "shown")
			t.equal(Names(), "Item 3, Item 2, Item 1|cff999999 x20|r", "soulbound 1s, the grey 5s, 20 Silk Cloth")
			t.ok(rawget(_G.NraKitBagTitheList.total, "text"):find("3", 1, true), "3 slots, and their worth")
			ns:SetSetting("bagTitheList", false)
			Refresh()
			t.ok(not _G.NraKitBagTitheList:IsShown(), "the option off: no list")
			ns:SetSetting("bagTitheList", true)
			Refresh()
			t.ok(_G.NraKitBagTitheList:IsShown(), "back")
		end)

		t.test("delete asks first; Cancel keeps it", function()
			local row = ns.BagTithe.ListRows()[2]
			row.delete:GetScript("OnClick")(row.delete)
			t.ok(Dialog():IsShown(), "asks")
			t.ok(rawget(Dialog().title, "text"):find("Delete Item 2?", 1, true), "what it deletes")
			Dialog().cancel:GetScript("OnClick")(Dialog().cancel)
			t.ok(not Dialog():IsShown(), "closed")
			t.equal(#BAG, 3, "nothing deleted")
		end)

		t.test("something worth more than the setting warns harder", function()
			local silk = ns.BagTithe.ListRows()[3]
			t.ok(ns.BagTithe.IsWorthWarning(silk.entry), "20 Silk Cloth at 6g: over 1g")
			t.ok(not ns.BagTithe.IsWorthWarning(ns.BagTithe.ListRows()[2].entry), "the grey at 5s: no")
			silk.delete:GetScript("OnClick")(silk.delete)
			t.ok(rawget(Dialog().note, "text"):find("worth more", 1, true), "says so")
			Dialog():Hide()
		end)

		t.test("Delete deletes that slot's item", function()
			local row = ns.BagTithe.ListRows()[2]
			row.delete:GetScript("OnClick")(row.delete)
			Dialog().delete:GetScript("OnClick")(Dialog().delete)
			t.equal(deleted and deleted.itemID, 2, "the grey is gone")
			t.equal(#BAG, 2, "two left")
			t.equal(cursor, nil, "nothing left on the cursor")
			table.insert(BAG, 2, deleted)
			Refresh()
		end)

		t.test("if the slot holds something else by then, nothing is deleted", function()
			local row = ns.BagTithe.ListRows()[2]
			row.delete:GetScript("OnClick")(row.delete)
			BAG[2] = { itemID = 1, stackCount = 5 } -- the bags were sorted meanwhile
			deleted = nil
			Dialog().delete:GetScript("OnClick")(Dialog().delete)
			t.equal(deleted, nil, "nothing deleted")
			t.ok(wow.printed[#wow.printed]:find("changed", 1, true), "says why: " .. wow.printed[#wow.printed])
			BAG[2] = { itemID = 2, stackCount = 1 }
			Refresh()
		end)

		t.test("Alt+click a row ignores it", function()
			local row = ns.BagTithe.ListRows()[1]
			IsAltKeyDown = function()
				return true
			end
			row:GetScript("OnClick")(row)
			IsAltKeyDown = function()
				return false
			end
			Refresh()
			t.ok(ns.BagTithe:IsIgnored(3), "ignored")
			t.ok(not Names():find("Item 3", 1, true), "off the list")
			ns.BagTithe:SetIgnored(3, false)
			t.noErrors()
		end)
	end,
}
