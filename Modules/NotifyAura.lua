local _, ns = ...

-- Notify's aura trigger (a state): a buff or debuff on you, or your weapon's enchant (a
-- fishing lure, an oil, a poison), is gained, gone, or running out. Rule fields: on = "aura" |
-- "weapon", name (the aura's, as in its tooltip), when = "gained" | "gone" | "ending",
-- under = seconds (running out).
--
-- Aura details can be secret in combat: then it can't tell, and looks again when it can (often
-- right after the fight). Running out and weapon enchants are looked at as time passes (there's
-- no event for a timer getting low, or a weapon enchant ending).

local notify = ns.notify

local MAINHAND = 16
local GONE_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"
local UNDER = { { 30, "30s" }, { 60, "1 min" }, { 120, "2 min" }, { 300, "5 min" } }

local icons = {} -- rule id -> the aura's icon, last seen (for "gone")

local function IsSecret(value)
	return issecretvalue ~= nil and issecretvalue(value)
end

local function Clock(seconds)
	if seconds >= 60 then
		return math.floor(seconds / 60 + 0.5) .. " min"
	end
	return math.floor(seconds) .. "s"
end

local function Subject(rule)
	return rule.on == "weapon" and "Weapon enchant" or (rule.name or "?")
end

-- Whether you have it (nil: can't tell now), how long it has left (nil: no end), its icon.
local function Find(rule)
	if rule.on == "weapon" then
		local info = C_PaperDollInfo and C_PaperDollInfo.GetTemporaryEnchantmentInfo
			and C_PaperDollInfo.GetTemporaryEnchantmentInfo(INVSLOT_MAINHAND or MAINHAND)
		local icon = GetInventoryItemTexture("player", INVSLOT_MAINHAND or MAINHAND)
		if info then
			if IsSecret(info.remainingTimeMs) then
				return nil
			end
			return true, (info.remainingTimeMs or 0) / 1000, icon
		end
		return false, nil, icon
	end
	if not rule.name then
		return nil
	end
	local data = C_UnitAuras.GetAuraDataBySpellName("player", rule.name, "HELPFUL")
		or C_UnitAuras.GetAuraDataBySpellName("player", rule.name, "HARMFUL")
	if not data then
		return false
	end
	if IsSecret(data.expirationTime) or IsSecret(data.icon) then
		return nil
	end
	local remaining = (data.expirationTime or 0) > 0 and data.expirationTime - GetTime() or nil
	return true, remaining, data.icon
end

notify.RegisterType({
	key = "aura",
	name = "Buff or Debuff",
	order = 3,
	state = true,
	tip = "A buff or debuff on you, or your weapon's enchant (a fishing lure), is gained, gone or running out.",
	fields = {
		{ key = "on", kind = "radio", label = "On", choices = {
			{ "aura", "A Buff or Debuff on You" },
			{ "weapon", "Your Weapon's Enchant", "A fishing lure, an oil, a poison: whatever is on your main hand for a while." },
		} },
		{ key = "name", kind = "text", label = "Name", hint = "As in its tooltip: Well Fed, Arcane Intellect...", pick = "auras", showIf = function(rule)
			return rule.on ~= "weapon"
		end },
		{ key = "when", kind = "radio", label = "When It's", choices = {
			{ "gone", "Gone" },
			{ "ending", "Running Out" },
			{ "gained", "Gained" },
		} },
		{ key = "under", kind = "radio", label = "Under", choices = UNDER, showIf = function(rule)
			return rule.when == "ending"
		end },
	},
	Defaults = function(rule)
		rule.once = false -- Well Fed is gone again next time too
		rule.on, rule.when, rule.under = "aura", "gone", 60
	end,
	Validate = function(rule)
		if rule.on ~= "weapon" and not rule.name then
			return "Type the buff or debuff's name."
		end
	end,
	Events = function(rule)
		return { rule.on == "weapon" and "UNIT_INVENTORY_CHANGED" or "UNIT_AURA" }
	end,
	Ticks = function(rule)
		return rule.on == "weapon" or rule.when == "ending"
	end,
	Test = function(rule)
		local has, remaining, icon = Find(rule)
		if has == nil then
			return nil
		end
		if icon then
			icons[rule.id or 0] = icon
		end
		local subject = Subject(rule)
		local ok, what
		if rule.when == "gained" then
			ok = has
			what = { who = subject, body = "You have it.", mood = "good" }
		elseif rule.when == "ending" then
			ok = has and remaining ~= nil and remaining <= (rule.under or 60)
			what = { who = subject .. ": " .. Clock(math.max(remaining or 0, 0)) .. " left", body = "Running out.", mood = "neutral" }
		else
			ok = not has
			what = { who = subject .. " is gone", mood = "warning" }
		end
		what.tag = rule.on == "weapon" and "Weapon" or "Aura"
		what.icon = icon or icons[rule.id or 0] or GONE_ICON
		return ok, what
	end,
	Sentence = function(rule)
		local subject = rule.on == "weapon" and "your weapon's enchant" or notify.Gold(rule.name or "?")
		if rule.when == "gained" then
			return "you gain " .. subject
		elseif rule.when == "ending" then
			return string.format("%s has under %s left", subject, notify.Gold(Clock(rule.under or 60)))
		end
		return subject .. " is " .. notify.Gold("gone")
	end,
	Sample = function(rule)
		local _, what = notify.Type("aura").Test(rule)
		return what or { who = Subject(rule) .. " is gone", tag = "Aura", mood = "warning", icon = GONE_ICON }
	end,
	Describe = function(rule)
		local subject = Subject(rule)
		if rule.when == "gained" then
			return subject .. " gained", nil
		elseif rule.when == "ending" then
			return string.format("%s under %s left", subject, Clock(rule.under or 60)), nil
		end
		return subject .. " is gone", nil
	end,
})
