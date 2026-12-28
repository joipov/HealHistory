local _, ns = ...

-- Settings panel, in the Blizzard Settings API.

local Settings = Settings
local SettingsPanel = SettingsPanel
local ColorPickerFrame = ColorPickerFrame
local CreateSettingsButtonInitializer = CreateSettingsButtonInitializer

local GROWS = {
	{ "LEFT", "Left" },
	{ "RIGHT", "Right" },
	{ "UP", "Up" },
	{ "DOWN", "Down" },
}

local ANIMS = {
	{ "slide", "Slide in" },
	{ "none", "None" },
}

local function Clamp(value, lo, hi, fallback)
	value = tonumber(value)
	if not value then
		return fallback
	end
	if value < lo then
		return lo
	elseif value > hi then
		return hi
	end
	return value
end

function ns.OpenSettings()
	if not ns.settingsCategory then
		ns.InitOptions()
	end
	if not ns.settingsCategory then
		ns.Print("Couldn't open settings.")
		return
	end
	Settings.OpenToCategory(ns.settingsCategory:GetID())
end

-- Number boxes by settings row. Blizzard shares its row frames between addons,
-- so the box is not stored on the frame.
local pixelBoxes = {}

function ns.InitOptions()
	if ns.settingsCategory then
		return
	end
	local category = Settings.RegisterVerticalLayoutCategory("Heal History")
	ns.settingsCategory = category

	local optionSettings = {}
	local defaults = ns.defaults

	local function GateOn(initializer)
		if not initializer then
			return
		end
		if initializer.AddModifyPredicate then
			initializer:AddModifyPredicate(function()
				return ns.db and ns.db.enabled
			end)
		end
		if initializer.AddEvaluateStateCVar then
			initializer:AddEvaluateStateCVar("HH_ENABLED")
		end
	end

	local enableSetting = Settings.RegisterAddOnSetting(
		category,
		"HH_ENABLED",
		"enabled",
		ns.db,
		Settings.VarType.Boolean,
		"Enable Heal History",
		defaults.enabled
	)
	optionSettings.enabled = enableSetting
	enableSetting:SetValueChangedCallback(function()
		ns.ApplyWatching()
	end)
	Settings.CreateCheckbox(
		category,
		enableSetting,
		"Icon strip of healing spells you cast. A heal still casting is dim and grey. The newest finished heal is full color. Older heals dim and then drop."
	)

	local lockSetting = Settings.RegisterAddOnSetting(
		category,
		"HH_LOCK",
		"lockPosition",
		ns.db,
		Settings.VarType.Boolean,
		"Lock position",
		defaults.lockPosition
	)
	optionSettings.lockPosition = lockSetting
	ns.lockSetting = lockSetting
	lockSetting:SetValueChangedCallback(function()
		ns.ApplyLock()
	end)
	local lockInit = Settings.CreateCheckbox(
		category,
		lockSetting,
		"Drag the strip while this is off. Type X and Y on the mover or here. Right-click it to lock."
	)
	GateOn(lockInit)

	local function AddPixelBox(var, key, label, tooltip, lo, hi)
		local setting = Settings.RegisterAddOnSetting(
			category,
			var,
			key,
			ns.db,
			Settings.VarType.Number,
			label,
			defaults[key]
		)
		optionSettings[key] = setting
		Settings.SetOnValueChangedCallback(var, function()
			ns.db[key] = math.floor(Clamp(ns.db[key], lo, hi, defaults[key]) + 0.5)
			if ns.ApplyPosition then
				ns.ApplyPosition()
			end
		end)
		local initializer
		if Settings.CreateElementInitializer then
			initializer = Settings.CreateElementInitializer("SettingsListElementTemplate", {
				name = label,
				tooltipText = tooltip,
			})
		end
		if initializer and initializer.InitFrame then
			local origInit = initializer.InitFrame
			function initializer:InitFrame(frame)
				if not frame.cbrHandles and Settings.CreateCallbackHandleContainer then
					frame.cbrHandles = Settings.CreateCallbackHandleContainer()
				end
				origInit(self, frame)
				local box = pixelBoxes[frame]
				if not box then
					box = CreateFrame("EditBox", nil, frame, "InputBoxTemplate")
					box:SetAutoFocus(false)
					box:SetSize(70, 20)
					box:SetMaxLetters(7)
					box:SetPoint("RIGHT", frame, "RIGHT", -16, 0)
					box:SetFontObject(GameFontHighlightSmall)
					box:SetJustifyH("CENTER")
					pixelBoxes[frame] = box
				end
				-- The settings list reuses row frames, so bind this row every time.
				local function Commit()
					local n = tonumber(box:GetText())
					if type(n) == "number" and n == n then
						setting:SetValue(math.floor(Clamp(n, lo, hi, defaults[key]) + 0.5))
					else
						box:SetText(tostring(ns.db[key]))
					end
				end
				box:SetScript("OnEnterPressed", function()
					Commit()
					box:ClearFocus()
				end)
				box:SetScript("OnEscapePressed", function()
					box.reverting = true
					box:SetText(tostring(ns.db[key]))
					box:ClearFocus()
					box.reverting = false
				end)
				box:SetScript("OnEditFocusLost", function()
					if box.reverting then
						return
					end
					Commit()
				end)
				box:Show()
				if not box:HasFocus() then
					box:SetText(tostring(ns.db[key]))
				end
			end
			function initializer:Resetter(frame)
				if frame.cbrHandles then
					frame.cbrHandles:Unregister()
				end
				if pixelBoxes[frame] then
					pixelBoxes[frame]:Hide()
				end
			end
			GateOn(initializer)
			Settings.RegisterInitializer(category, initializer)
		else
			local options = Settings.CreateSliderOptions(lo, hi, 1)
			options:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right, function(value)
				return string.format("%.0f", value)
			end)
			initializer = Settings.CreateSlider(category, setting, options, tooltip)
			GateOn(initializer)
		end
		return setting
	end

	ns.xSetting = AddPixelBox("HH_X", "x", "X", "Horizontal offset in pixels. You can also type this on the unlocked mover.", -4000, 4000)
	ns.ySetting = AddPixelBox("HH_Y", "y", "Y", "Vertical offset in pixels. You can also type this on the unlocked mover.", -4000, 4000)

	local function AddDropdown(var, key, label, tooltip, choices)
		local setting = Settings.RegisterAddOnSetting(
			category,
			var,
			key,
			ns.db,
			Settings.VarType.String,
			label,
			defaults[key]
		)
		optionSettings[key] = setting
		Settings.SetOnValueChangedCallback(var, function()
			ns.RefreshDisplay()
		end)
		local initializer = Settings.CreateDropdownInitializer(setting, function()
			local container = Settings.CreateControlTextContainer()
			for i = 1, #choices do
				container:Add(choices[i][1], choices[i][2])
			end
			return container:GetData()
		end, tooltip)
		GateOn(initializer)
		Settings.RegisterInitializer(category, initializer)
		return setting
	end

	local function AddSlider(var, key, label, tooltip, lo, hi, step, formatter)
		local setting = Settings.RegisterAddOnSetting(
			category,
			var,
			key,
			ns.db,
			Settings.VarType.Number,
			label,
			defaults[key]
		)
		optionSettings[key] = setting
		Settings.SetOnValueChangedCallback(var, function()
			if step >= 1 then
				ns.db[key] = math.floor(Clamp(ns.db[key], lo, hi, defaults[key]) + 0.5)
			else
				ns.db[key] = Clamp(ns.db[key], lo, hi, defaults[key])
			end
			ns.RefreshDisplay()
		end)
		local options = Settings.CreateSliderOptions(lo, hi, step)
		options:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right, formatter or function(value)
			return string.format("%.0f", value)
		end)
		local initializer = Settings.CreateSlider(category, setting, options, tooltip)
		GateOn(initializer)
		return setting
	end

	AddDropdown("HH_GROW", "grow", "Grow", "Direction older heals grow away from the newest icon. The newest icon stays put.", GROWS)
	AddSlider("HH_SIZE", "iconSize", "Icon size", "Size of each spell icon.", 16, 72, 1, function(value)
		return string.format("%.0f px", value)
	end)
	AddSlider("HH_COUNT", "iconCount", "Icons shown", "How many recent heals stay on the strip.", 1, 10, 1)
	AddSlider("HH_SPACING", "iconSpacing", "Icon spacing", "Gap between icons.", 0, 12, 1, function(value)
		return string.format("%.0f px", value)
	end)
	AddSlider("HH_ZOOM", "iconZoom", "Icon zoom", "How much of the icon edge is cropped.", 0, 0.20, 0.01, function(value)
		return string.format("%.0f%%", value * 100)
	end)
	AddSlider("HH_OPACITY", "opacity", "Opacity", "How solid the icons are.", 10, 100, 1, function(value)
		return string.format("%.0f%%", value)
	end)
	AddSlider("HH_FADE", "fadeTime", "Fade time", "Older heals are removed after this many seconds. Oldest also drop when more icons are showing than Icons shown. The newest finished heal stays. 0 keeps older heals until the count cap.", 0, 60, 1, function(value)
		if value <= 0 then
			return "Off"
		end
		return string.format("%.0f s", value)
	end)
	AddSlider("HH_CAST", "castOpacity", "Casting opacity", "Opacity while a heal is still being cast. That icon is also desaturated until it finishes.", 0, 100, 1, function(value)
		return string.format("%.0f%%", value)
	end)
	AddSlider("HH_KEEP", "keepOpacity", "Previous heal opacity", "Older finished heals snap to this as soon as a new heal finishes. The newest stays at full opacity and full color.", 0, 100, 1, function(value)
		return string.format("%.0f%%", value)
	end)
	AddDropdown("HH_ANIM", "animation", "Animation", "How a new heal arrives on the strip.", ANIMS)
	AddSlider("HH_OUTLINE", "outlineSize", "Outline size", "Outline around every icon, in pixels. 0 turns it off.", 0, 4, 1, function(value)
		return string.format("%.0f px", value)
	end)

	local function AddColor(key, label, tooltip)
		local fallback = ns.COLOR_DEFAULTS and ns.COLOR_DEFAULTS[key] or { 1, 1, 1 }
		local function SetColor(r, g, b)
			local row = ns.db[key]
			if type(row) ~= "table" then
				row = {}
				ns.db[key] = row
			end
			row.r = Clamp(r, 0, 1, fallback[1])
			row.g = Clamp(g, 0, 1, fallback[2])
			row.b = Clamp(b, 0, 1, fallback[3])
			ns.RefreshDisplay()
		end
		local function Open()
			local row = ns.db[key]
			local r = row and row.r or fallback[1]
			local g = row and row.g or fallback[2]
			local b = row and row.b or fallback[3]
			ColorPickerFrame:SetupColorPickerAndShow({
				r = r,
				g = g,
				b = b,
				hasOpacity = false,
				swatchFunc = function()
					SetColor(ColorPickerFrame:GetColorRGB())
				end,
				cancelFunc = function()
					SetColor(r, g, b)
				end,
			})
		end
		local initializer = CreateSettingsButtonInitializer(label, "Choose color", Open, tooltip, true)
		GateOn(initializer)
		Settings.RegisterInitializer(category, initializer)
	end

	AddColor("outline", "Outline color", "Color of the outline around every icon.")

	local minimapSetting = Settings.RegisterAddOnSetting(
		category,
		"HH_SHOW_MINIMAP",
		"showMinimapButton",
		ns.db,
		Settings.VarType.Boolean,
		"Minimap button",
		defaults.showMinimapButton
	)
	optionSettings.showMinimapButton = minimapSetting
	minimapSetting:SetValueChangedCallback(function()
		ns.UpdateMinimapButton()
	end)
	Settings.CreateCheckbox(
		category,
		minimapSetting,
		"Button on the minimap. Opens settings. Stays available when the addon is off."
	)

	local layout = SettingsPanel:GetLayout(category)
	layout:AddInitializer(CreateSettingsButtonInitializer(
		"Reset settings",
		"Reset",
		function()
			ns.ResetAllSettings()
		end,
		"Restore Heal History settings to their defaults.",
		true
	))

	ns.AddProfileShareButtons(category)

	Settings.RegisterAddOnCategory(category)

	function ns.ResetAllSettings()
		local db = ns.db
		if not db or not defaults then
			return
		end
		-- SetValue first, so the open panel redraws each changed row.
		for key, setting in pairs(optionSettings) do
			local value = defaults[key]
			if value ~= nil and setting:GetValue() ~= value then
				setting:SetValue(value)
			end
		end
		ns.ResetSettings(db)
		if ns.ApplyPosition then
			ns.ApplyPosition()
		end
		if ns.ApplyWatching then
			ns.ApplyWatching()
		end
		if ns.UpdateMinimapButton then
			ns.UpdateMinimapButton()
		end
		ns.Print("Settings reset.")
	end
end

function _G.HealHistory_OnAddonCompartmentClick()
	ns.OpenSettings()
end

function _G.HealHistory_OnAddonCompartmentEnter(_, menuButton)
	GameTooltip:SetOwner(menuButton, "ANCHOR_LEFT")
	GameTooltip:AddLine("Heal History")
	GameTooltip:AddLine("Click for settings.", 1, 1, 1)
	GameTooltip:Show()
end

function _G.HealHistory_OnAddonCompartmentLeave()
	GameTooltip:Hide()
end

local function SlashCommand(msg)
	msg = (msg and msg:match("^%s*(.-)%s*$") or ""):lower()
	if msg == "test" then
		ns.ShowTest()
		return
	end
	if msg == "unlock" then
		if not ns.db then
			return
		end
		local nextValue = not ns.db.lockPosition
		if ns.lockSetting then
			ns.lockSetting:SetValue(nextValue)
		else
			ns.db.lockPosition = nextValue
			ns.ApplyLock()
		end
		if nextValue then
			ns.Print("Position locked.")
		else
			ns.Print("Position unlocked. Drag the strip or type X and Y. Right-click the mover to lock.")
		end
		return
	end
	if msg == "reset" then
		ns.InitOptions()
		if ns.ResetAllSettings then
			ns.ResetAllSettings()
		end
		return
	end
	if msg == "debug" then
		if ns.db then
			ns.db.debug = not ns.db.debug
			ns.Print("debug " .. (ns.db.debug and "on" or "off"))
		end
		return
	end
	if msg == "help" then
		ns.Print("Type /hh to open settings. /hh unlock toggles the drag area. /hh reset restores defaults. /hh test shows sample icons. /hh debug toggles debug chat.")
		return
	end
	ns.OpenSettings()
end

_G.SLASH_HEALHISTORY1 = "/hh"
_G.SLASH_HEALHISTORY2 = "/healhistory"
_G.SlashCmdList.HEALHISTORY = SlashCommand
