-- Lua 5.1, explicit WoW globals. Same layout in every Joipov addon.
std = "lua51"
max_line_length = false
self = false

exclude_files = {
	".release/",
	".annotations/",
	"assets/",
}

files["tests/"] = {
	std = "lua51",
}

-- Globals this addon writes. It writes them through _G, so luacheck does not
-- require them; the list documents intent and catches accidental renames.
globals = {
	"HealHistoryDB",
	"HealHistory_OnAddonCompartmentClick",
	"HealHistory_OnAddonCompartmentEnter",
	"HealHistory_OnAddonCompartmentLeave",
	"SLASH_HEALHISTORY1",
	"SLASH_HEALHISTORY2",
	"StaticPopupDialogs",
	SlashCmdList = { fields = { "HEALHISTORY" } },
}

-- WoW globals this addon reads. Anything else is an error.
read_globals = {
	"issecretvalue",
	"canaccessvalue",
	"issecrettable",
	"canaccesstable",

	"C_AddOns",
	"C_Spell",
	"C_Timer",
	"C_TooltipInfo",
	"LibStub",

	"CreateFrame",
	"GetTime",
	"InCombatLockdown",
	"IsPlayerSpell",
	"IsSpellKnownOrOverridesKnown",
	"TooltipUtil",
	"UnitCastingInfo",
	"UnitChannelInfo",

	"GameTooltip",
	"GetCursorPosition",
	"Minimap",
	"UIParent",
	"OKAY",
	"CANCEL",
	"ChatFontNormal",
	"ReloadUI",
	"StaticPopup_Show",

	"Settings",
	"SettingsPanel",
	"ColorPickerFrame",
	"CreateSettingsButtonInitializer",
	"MinimalSliderWithSteppersMixin",
	"GameFontHighlightSmall",
	"InputBoxTemplate",
	"SettingsListElementTemplate",

	"print",
}
