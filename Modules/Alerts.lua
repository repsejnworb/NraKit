local _, ns = ...

-- Alerts: how NraKit's messages on screen look, for every feature (Toast.lua draws them). Cards
-- (the default): one stack of translucent cards at the top of the screen; or the Original look,
-- floating text in the middle of the screen. Always on: there's no switch, just the options.
-- Some messages are always cards (notifications, the reminders card): they have buttons, a picture,
-- or a countdown that floating text can't show.

local toast = ns.toast

local module = {
	key = "alerts",
	section = "Alerts & Toasts",
	name = "Alerts & Toasts",
	description = "How NraKit's messages on screen look: goals done, arriving in a zone with quests to hand in, notifications, reminders. Cards at the top of the screen (move them where you like), or the Original floating text.",
	default = true,
	alwaysOn = true,
	options = {
		{
			key = "alertsStyle",
			header = "Look",
			type = "choice",
			name = "Style",
			description = "Cards: translucent cards in one stack, with a picture and a line showing the time left. Original: floating text in the middle of the screen (notifications, reminders and anything with buttons stay cards).",
			default = "cards",
			choices = { { "cards", "Cards" }, { "original", "Original" } },
		},
		{
			-- A card over a bit of "world", redrawn as these settings change (the NraKit window).
			key = "alertsLivePreview",
			type = "custom",
			height = 140,
			Create = function(parent)
				return toast.CreatePreview(parent)
			end,
		},
		{
			key = "alertsOpacity",
			type = "number",
			name = "Background opacity",
			description = "How see-through the cards are: lower shows more of the game behind them.",
			default = 85, min = 40, max = 100, step = 5, format = "%d%%",
		},
		{
			key = "alertsScale",
			type = "number",
			name = "Size",
			description = "How big the cards are.",
			default = 100, min = 70, max = 150, step = 5, format = "%d%%",
		},
		{
			key = "alertsDuration",
			header = "Timing",
			type = "number",
			name = "Show for",
			description = "How long a card stays (the mouse on it keeps it up). Some have their own time: a Farm Goal's, a notification's.",
			default = 8, min = 3, max = 30, step = 1, format = "%ds",
		},
		{
			key = "alertsMax",
			type = "number",
			name = "At most at once",
			description = "How many cards show at once; more wait their turn.",
			default = 3, min = 1, max = 5, step = 1,
		},
	},
}

-- One of each kind, to see what they look like (Preview Alerts, /nra preview alerts), in front of
-- NraKit's windows while they're up.
local PREVIEW_SECONDS = 20
local function Preview()
	toast.InFrontFor(PREVIEW_SECONDS)
	-- Entering a zone, built like the real one: quests, then a reminder and a to-do.
	ns.arrival.Add({
		zone = "Stranglethorn Vale",
		title = "|cffffd100QUESTS (7)|r",
		atlas = "UI-QuestIcon-TurnIn-Normal",
		names = { "Anything of Value", "Bloodscalp Ears", "Zimmix's Great Escape", "Water Elementals", "Excelsior",
			"Tiger Mastery", "Raptor Mastery" },
		order = 1,
		onClick = function() end,
	})
	if ns.reminders and ns.reminders.PreviewArrival then
		ns.reminders.PreviewArrival("Stranglethorn Vale")
	end
	ns.arrival.Flush()
	toast.Show({
		eyebrow = "Goal complete",
		text = "4,000 Silk Cloth",
		detail = "in 1h 15m  ·  worth 84g",
		icon = 132905,
		mood = "good",
		celebrate = true,
	})
	toast.Show({
		card = true,
		eyebrow = "Not learned anymore",
		text = "3 on your bars",
		detail = "Concussion Blow, Improved Revenge, Last Stand",
		icon = "Interface\\Icons\\Ability_Warrior_Revenge",
		mood = "warning",
	})
end

ns:RegisterPreview("alerts", "Alerts: one of each kind of message", Preview)

-- Move: the NraKit window would be in the way, so it goes while you drag and comes back (on
-- Alerts) when you're done.
ns:AddOptionsButton("alerts", "Move Alerts", "Drag where NraKit's alert cards show.", function()
	local window = _G.NraKitOptionsFrame
	local wasOpen = window and window:IsShown()
	if wasOpen then
		window:Hide()
	end
	toast.Move(function()
		if wasOpen then
			ns:OpenSettings(module.name, module.key)
		end
	end)
end, true)
ns:AddOptionsButton("alerts", "Preview Alerts", "Show one of each kind of alert on screen, in front of this window.", Preview, true)

-- A setting changed: the live preview shows it at once.
function module:OnOptionChanged()
	toast.RefreshPreviews()
end

ns:RegisterModule(module)
