local _, ns = ...

-- Profiles: sets of NraKit's settings, like other addons' (AceDB's) ones. Every character uses
-- one ("Default" unless picked); switching applies its settings at once, as if changed by hand.
--
-- NraKitDB stays the settings in use (the game's Settings panel reads them there): a profile is
-- a saved copy of them. What a profile holds: every feature's on/off switch, every option, and
-- where things are on screen (ns.profiles.AddKey: the lists, the NraKit button...). What it
-- doesn't: your data (goals, reminders, notes, wishlist, sell lists...), which stays as it is.
--
--   NraKitDB.profiles[name] = { [key] = value } -- the saved copies
--   NraKitDB.profileOf[character] = name          -- which one each character uses
--   NraKitDB.profileLoaded = name                 -- whose settings are in NraKitDB now
--
-- Everything there was before profiles became the Default profile.

local profiles = {}
ns.profiles = profiles

local DEFAULT = "Default"

-- Where things are on screen, and settings kept outside the options: they go with a profile too.
local extraKeys = {
	"questTrackerPosition", "remindersTrackerPosition", "farmGoalsTrackerPosition", "nraButtonPosition",
	"alertsPosition", "notifyCardPosition", "turnInQuestsPosition", "unitScanButtonPosition",
	"questTrackerSectionOrder", "farmGoalsView",
}

-- Another key for profiles to hold (a frame's saved place, say).
function profiles.AddKey(key)
	table.insert(extraKeys, key)
end

local listeners = {}
-- fn() after another profile's settings were put in place (frames placed from saved places, the
-- NraKit window redrawn).
function profiles.OnChanged(fn)
	table.insert(listeners, fn)
end

local function Copy(value)
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for key, each in pairs(value) do
		copy[key] = Copy(each)
	end
	return copy
end

-- The keys a profile holds, each with its default (nil: none, for the extras): the features'
-- switches, their options (not the window-only custom ones), then the extras.
local function Keys()
	local keys, defaults, seen = {}, {}, {}
	local function Add(key, default)
		if not seen[key] then
			seen[key] = true
			table.insert(keys, key)
		end
		defaults[key] = default
	end
	for _, module in ipairs(ns.moduleOrder) do
		if not module.alwaysOn then
			Add(module.key, module.default and true or false)
		end
		for _, option in ipairs(module.options or {}) do
			if option.type ~= "custom" then
				local kind = option.type
				Add(option.key, (kind == "number" or kind == "choice" or kind == "sound") and option.default
					or (option.default and true or false))
			end
		end
	end
	for _, key in ipairs(extraKeys) do
		Add(key, nil)
	end
	return keys, defaults
end

local function DB()
	NraKitDB.profiles = NraKitDB.profiles or {}
	NraKitDB.profileOf = NraKitDB.profileOf or {}
	return NraKitDB.profiles, NraKitDB.profileOf
end

-- The settings in use, as a profile.
local function Snapshot()
	local copy = {}
	for _, key in ipairs((Keys())) do
		copy[key] = Copy(NraKitDB[key])
	end
	return copy
end

-- Puts a profile's settings in place (what it lacks: the defaults). live: through ns:SetSetting,
-- so features turn on and off and redraw as when changed by hand; else straight in (at login,
-- before they start).
local function Apply(values, live)
	local keys, defaults = Keys()
	for _, key in ipairs(keys) do
		local value = values[key]
		if value == nil then
			value = defaults[key]
		end
		if live and ns.settings[key] then
			if NraKitDB[key] ~= value then
				ns:SetSetting(key, value)
			end
		else
			NraKitDB[key] = Copy(value)
		end
	end
	if live then
		-- Whatever changed without a setting of its own (places, the tracker's section order).
		for _, module in ipairs(ns.moduleOrder) do
			if module.OnOptionChanged and ns:IsModuleEnabled(module.key) then
				xpcall(module.OnOptionChanged, geterrorhandler(), module)
			end
		end
		if ns.UI.PlaceLists then
			ns.UI.PlaceLists()
		end
		for _, fn in ipairs(listeners) do
			xpcall(fn, geterrorhandler())
		end
	end
end

-- The one this character uses.
function profiles.Current()
	return NraKitDB.profileLoaded or DEFAULT
end

-- A profile's settings (the one in use: as they are now).
function profiles.Get(name)
	if name == profiles.Current() then
		return Snapshot()
	end
	return (DB())[name]
end

function profiles.Exists(name)
	return name == profiles.Current() or (DB())[name] ~= nil
end

-- Every profile's name, Default first, then A to Z.
function profiles.List()
	local list = {}
	for name in pairs((DB())) do
		if name ~= DEFAULT then
			table.insert(list, name)
		end
	end
	table.sort(list, function(a, b)
		return a:lower() < b:lower()
	end)
	table.insert(list, 1, DEFAULT)
	return list
end

-- The characters that use a profile (as far as NraKit has seen them), A to Z.
function profiles.Characters(name)
	local list = {}
	for character, used in pairs(select(2, DB())) do
		if used == name then
			table.insert(list, character)
		end
	end
	table.sort(list)
	return list
end

-- At login, before the features start: this character's profile in place (everything there was
-- before profiles: the Default one).
function profiles.Load()
	local saved, used = DB()
	local loaded = NraKitDB.profileLoaded or DEFAULT
	if not saved[DEFAULT] then
		saved[DEFAULT] = Snapshot()
	end
	NraKitDB.profileLoaded = loaded
	local me = ns:PlayerName()
	local want = me and used[me] or DEFAULT
	if not saved[want] and want ~= loaded then
		want = DEFAULT
	end
	if want ~= loaded then
		saved[loaded] = Snapshot()
		Apply(saved[want], false)
		NraKitDB.profileLoaded = want
	end
	if me then
		used[me] = want
	end
end

-- The profile in use, saved (at logout, and before another is put in place).
local function SaveCurrent()
	local saved = DB()
	saved[profiles.Current()] = Snapshot()
end
profiles.SaveCurrent = SaveCurrent

local function Use(name)
	NraKitDB.profileLoaded = name
	local me = ns:PlayerName()
	if me then
		select(2, DB())[me] = name
	end
end

-- Switches this character to another profile, its settings in place at once.
function profiles.Switch(name)
	if name == profiles.Current() or not (DB())[name] then
		return false
	end
	SaveCurrent()
	Use(name)
	Apply((DB())[name], true)
	ns:Print(("Now using the profile |cffffd100%s|r."):format(name))
	return true
end

local function ValidName(name)
	name = name and strtrim(name) or ""
	if name == "" then
		return nil, "Give it a name."
	end
	if profiles.Exists(name) then
		return nil, ("There's a profile called %s already."):format(name)
	end
	return name
end

-- A new profile, a copy of the one in use, and this character on it. Returns the name, or nil
-- and why not.
function profiles.New(name)
	local valid, why = ValidName(name)
	if not valid then
		return nil, why
	end
	SaveCurrent()
	local saved = DB()
	saved[valid] = Snapshot()
	Use(valid)
	for _, fn in ipairs(listeners) do
		xpcall(fn, geterrorhandler())
	end
	ns:Print(("Now using the profile |cffffd100%s|r (a copy of the one before)."):format(valid))
	return valid
end

-- Another profile's settings into the one in use.
function profiles.CopyFrom(name)
	local values = name ~= profiles.Current() and (DB())[name]
	if not values then
		return false
	end
	Apply(values, true)
	SaveCurrent()
	ns:Print(("Copied the profile |cffffd100%s|r into |cffffd100%s|r."):format(name, profiles.Current()))
	return true
end

-- The profile in use back to NraKit's defaults (every feature off, every place forgotten).
function profiles.Reset()
	Apply({}, true)
	SaveCurrent()
	ns:Print(("The profile |cffffd100%s|r is back to the defaults."):format(profiles.Current()))
end

-- A new name for the profile in use (not Default). Returns the name, or nil and why not.
function profiles.Rename(name)
	local current = profiles.Current()
	if current == DEFAULT then
		return nil, "Default keeps its name."
	end
	local valid, why = ValidName(name)
	if not valid then
		return nil, why
	end
	local saved, used = DB()
	saved[valid] = Snapshot()
	saved[current] = nil
	for character, each in pairs(used) do
		if each == current then
			used[character] = valid
		end
	end
	NraKitDB.profileLoaded = valid
	for _, fn in ipairs(listeners) do
		xpcall(fn, geterrorhandler())
	end
	return valid
end

-- Deletes a profile (not Default, not the one in use); its characters go back to Default.
function profiles.Delete(name)
	if name == DEFAULT or name == profiles.Current() or not (DB())[name] then
		return false
	end
	local saved, used = DB()
	saved[name] = nil
	for character, each in pairs(used) do
		if each == name then
			used[character] = DEFAULT
		end
	end
	for _, fn in ipairs(listeners) do
		xpcall(fn, geterrorhandler())
	end
	return true
end

profiles.DEFAULT = DEFAULT

local logout = CreateFrame("Frame")
logout:RegisterEvent("PLAYER_LOGOUT")
logout:SetScript("OnEvent", function()
	if NraKitDB and NraKitDB.profileLoaded then
		SaveCurrent()
	end
end)

-- /nra profile: which one, the others; /nra profile <name>: switch to it.
ns:RegisterSlashCommand("profile", function(rest)
	local name = rest and strtrim(rest) or ""
	if name == "" then
		ns:Print(("Profile in use: |cffffd100%s|r. Profiles: %s. /nra profile <name> switches; the NraKit window's Profiles page does the rest.")
			:format(profiles.Current(), table.concat(profiles.List(), ", ")))
		return
	end
	for _, each in ipairs(profiles.List()) do
		if each:lower() == name:lower() then
			if each == profiles.Current() then
				ns:Print(("Already using the profile |cffffd100%s|r."):format(each))
			else
				profiles.Switch(each)
			end
			return
		end
	end
	ns:Print(("No profile called %s. Profiles: %s."):format(name, table.concat(profiles.List(), ", ")))
end, {
	summary = "Profiles: which settings this character uses",
	usage = {
		"/nra profile - the profile in use, and the others",
		"/nra profile <name> - switch to another profile",
	},
})
