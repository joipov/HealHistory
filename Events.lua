local ADDON_NAME, ns = ...

-- Cast tracking. A finished healing spell is pushed onto the strip. A heal
-- that is still winding up is shown as pending and dropped if it fails.
-- Channel ticks do not add extra icons. Litany of Light compares names, so
-- the history stores the family key, not only the spell id.

local issecretvalue = issecretvalue
local canaccessvalue = canaccessvalue
local issecrettable = issecrettable
local canaccesstable = canaccesstable
local C_Spell = C_Spell
local C_TooltipInfo = C_TooltipInfo
local GetTime = GetTime

local MAX_HISTORY = 20

local eventFrame = CreateFrame("Frame")
local handlers = {}
local spellCache = {}
local pendingByGUID = {}
local activeChannelSpell
local eventsOn = false

ns.history = {}

local function SecretBlocked(value)
	return issecretvalue(value) and not canaccessvalue(value)
end

function ns.SecretBlocked(value)
	return SecretBlocked(value)
end

function ns.ReadableString(value)
	if type(value) ~= "string" or SecretBlocked(value) then
		return nil
	end
	if value == "" then
		return nil
	end
	return value
end

function ns.ReadableNumber(value)
	if type(value) ~= "number" or SecretBlocked(value) then
		return nil
	end
	return value
end

function ns.CanIndex(value)
	if value == nil or SecretBlocked(value) then
		return false
	end
	if issecrettable(value) and not canaccesstable(value) then
		return false
	end
	return true
end

local function Print(message)
	print("|cff8b5cf6Joipov|r Heal History: " .. tostring(message or ""))
end

ns.Print = Print

function ns.Debug(...)
	if not (ns.db and ns.db.debug) then
		return
	end
	local count = select("#", ...)
	local parts = {}
	for i = 1, count do
		parts[i] = tostring(select(i, ...))
	end
	Print(table.concat(parts, " "))
end

function ns.Welcome()
	local title = C_AddOns.GetAddOnMetadata(ADDON_NAME, "Title") or "Heal History"
	local version = C_AddOns.GetAddOnMetadata(ADDON_NAME, "Version") or "?"
	print(string.format(
		"|cff8b5cf6Joipov|r %s (|cff22d3eev%s|r). Type |cffffffff/hh|r to open settings.",
		title,
		version
	))
end

local function TooltipLinesToText(data)
	if not ns.CanIndex(data) or type(data.lines) ~= "table" then
		return nil
	end
	if TooltipUtil and TooltipUtil.SurfaceArgs then
		TooltipUtil.SurfaceArgs(data)
	end
	local parts = {}
	for i = 1, #data.lines do
		local line = data.lines[i]
		if ns.CanIndex(line) then
			local left = ns.ReadableString(line.leftText)
			if left then
				parts[#parts + 1] = left
			end
		end
	end
	if #parts == 0 then
		return nil
	end
	return table.concat(parts, " ")
end

local function FetchSpellText(spellID)
	if C_Spell and C_Spell.GetSpellLink and C_TooltipInfo and C_TooltipInfo.GetHyperlink then
		local link = ns.ReadableString(C_Spell.GetSpellLink(spellID))
		if link then
			local text = TooltipLinesToText(C_TooltipInfo.GetHyperlink(link))
			if text then
				return text
			end
		end
	end
	if C_Spell and C_Spell.GetSpellDescription then
		local desc = ns.ReadableString(C_Spell.GetSpellDescription(spellID))
		if desc then
			return desc
		end
	end
	return nil
end

local function PlayerKnows(spellID)
	if IsPlayerSpell and IsPlayerSpell(spellID) then
		return true
	end
	if IsSpellKnownOrOverridesKnown and IsSpellKnownOrOverridesKnown(spellID) then
		return true
	end
	return false
end

local function ClassifyHeal(spellID)
	local id = ns.ReadableNumber(spellID)
	if not id or id <= 0 then
		return nil
	end
	local cached = spellCache[id]
	if cached == false then
		return nil
	end
	if type(cached) == "table" then
		return cached
	end
	if not PlayerKnows(id) then
		return nil
	end
	if C_Spell and C_Spell.IsSpellPassive and C_Spell.IsSpellPassive(id) then
		spellCache[id] = false
		return nil
	end
	if not C_Spell or not C_Spell.GetSpellInfo then
		return nil
	end
	local info = C_Spell.GetSpellInfo(id)
	if not ns.CanIndex(info) then
		return nil
	end
	local name = ns.ReadableString(info.name)
	local family = ns.FamilyKey(name)
	if not family then
		return nil
	end
	local icon = info.iconID
	if SecretBlocked(icon) then
		icon = nil
	end
	if type(icon) ~= "number" and type(icon) ~= "string" then
		icon = nil
	end
	if ns.IsNeverHeal(family) then
		spellCache[id] = false
		return nil
	end
	local heal = ns.IsKnownHealName(family)
	if not heal then
		local text = FetchSpellText(id)
		if not text then
			if C_Spell.RequestLoadSpellData then
				C_Spell.RequestLoadSpellData(id)
			end
			return nil
		end
		heal = ns.MentionsHeal(text)
	end
	if not heal then
		spellCache[id] = false
		return nil
	end
	local row = {
		spellID = id,
		name = name,
		family = family,
		icon = icon,
	}
	spellCache[id] = row
	return row
end

local function TrimHistory()
	local history = ns.history
	while #history > MAX_HISTORY do
		history[#history] = nil
	end
end

local function PushEntry(entry)
	table.insert(ns.history, 1, entry)
	TrimHistory()
	ns.RefreshDisplay()
end

local function RemoveEntry(entry)
	local history = ns.history
	for i = 1, #history do
		if history[i] == entry then
			table.remove(history, i)
			break
		end
	end
	ns.RefreshDisplay()
end

local function FinishPending(castGUID, status)
	local entry = pendingByGUID[castGUID]
	pendingByGUID[castGUID] = nil
	if not entry then
		return
	end
	if status == "success" then
		entry.status = "success"
		entry.timestamp = GetTime()
		ns.RefreshDisplay()
		return
	end
	RemoveEntry(entry)
end

local function MakeEntry(info, status, instant)
	return {
		spellID = info.spellID,
		name = info.name,
		family = info.family,
		icon = info.icon,
		status = status,
		timestamp = GetTime(),
		instant = instant and true or nil,
	}
end

local function BeginHeal(castGUID, spellID)
	local info = ClassifyHeal(spellID)
	if not info then
		return
	end
	if castGUID and pendingByGUID[castGUID] then
		return
	end
	local entry = MakeEntry(info, "casting", false)
	if castGUID then
		pendingByGUID[castGUID] = entry
		entry.castGUID = castGUID
	end
	PushEntry(entry)
	ns.Debug("begin", info.name)
end

local function SucceedHeal(castGUID, spellID)
	if castGUID and pendingByGUID[castGUID] then
		FinishPending(castGUID, "success")
		return
	end
	if activeChannelSpell and spellID == activeChannelSpell then
		return
	end
	local info = ClassifyHeal(spellID)
	if not info then
		return
	end
	for guid, pending in pairs(pendingByGUID) do
		if pending.spellID == spellID or pending.family == info.family then
			FinishPending(guid, "success")
			return
		end
	end
	local history = ns.history
	for i = 1, math.min(#history, 5) do
		local entry = history[i]
		if entry and entry.family == info.family and (entry.status == "casting") then
			entry.status = "success"
			entry.timestamp = GetTime()
			ns.RefreshDisplay()
			return
		end
	end
	PushEntry(MakeEntry(info, "success", true))
	ns.Debug("instant", info.name)
end

function ns.ClearHistory()
	ns.history = {}
	pendingByGUID = {}
	activeChannelSpell = nil
	ns.RefreshDisplay()
end

function ns.ShowTest()
	local now = GetTime()
	ns.history = {
		{
			name = "Flash Heal",
			family = "flash heal",
			icon = "Interface\\Icons\\Spell_Holy_FlashHeal",
			status = "success",
			timestamp = now,
		},
		{
			name = "Greater Heal",
			family = "greater heal",
			icon = "Interface\\Icons\\Spell_Holy_GreaterHeal",
			status = "success",
			timestamp = now - 1,
		},
		{
			name = "Renew",
			family = "renew",
			icon = "Interface\\Icons\\Spell_Holy_Renew",
			status = "success",
			timestamp = now - 2,
		},
		{
			name = "Prayer of Healing",
			family = "prayer of healing",
			icon = "Interface\\Icons\\Spell_Holy_PrayerOfHealing02",
			status = "success",
			timestamp = now - 3,
		},
		{
			name = "Holy Nova",
			family = "holy nova",
			icon = "Interface\\Icons\\Spell_Holy_HolyNova",
			status = "success",
			timestamp = now - 4,
		},
	}
	ns.RefreshDisplay()
end

function ns.ApplyWatching()
	if not ns.db then
		return
	end
	ns.InitDisplay()
	ns.SetDisplayShown(ns.db.enabled)
	if ns.db.enabled then
		if eventsOn then
			return
		end
		eventFrame:RegisterUnitEvent("UNIT_SPELLCAST_START", "player")
		eventFrame:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
		eventFrame:RegisterUnitEvent("UNIT_SPELLCAST_FAILED", "player")
		eventFrame:RegisterUnitEvent("UNIT_SPELLCAST_FAILED_QUIET", "player")
		eventFrame:RegisterUnitEvent("UNIT_SPELLCAST_INTERRUPTED", "player")
		eventFrame:RegisterUnitEvent("UNIT_SPELLCAST_STOP", "player")
		eventFrame:RegisterUnitEvent("UNIT_SPELLCAST_CHANNEL_START", "player")
		eventFrame:RegisterUnitEvent("UNIT_SPELLCAST_CHANNEL_STOP", "player")
		eventFrame:RegisterEvent("PLAYER_REGEN_DISABLED")
		eventFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
		eventsOn = true
	else
		if not eventsOn then
			return
		end
		eventFrame:UnregisterEvent("UNIT_SPELLCAST_START")
		eventFrame:UnregisterEvent("UNIT_SPELLCAST_SUCCEEDED")
		eventFrame:UnregisterEvent("UNIT_SPELLCAST_FAILED")
		eventFrame:UnregisterEvent("UNIT_SPELLCAST_FAILED_QUIET")
		eventFrame:UnregisterEvent("UNIT_SPELLCAST_INTERRUPTED")
		eventFrame:UnregisterEvent("UNIT_SPELLCAST_STOP")
		eventFrame:UnregisterEvent("UNIT_SPELLCAST_CHANNEL_START")
		eventFrame:UnregisterEvent("UNIT_SPELLCAST_CHANNEL_STOP")
		eventFrame:UnregisterEvent("PLAYER_REGEN_DISABLED")
		eventFrame:UnregisterEvent("PLAYER_REGEN_ENABLED")
		eventsOn = false
	end
end

function handlers.ADDON_LOADED(name)
	if name ~= ADDON_NAME then
		return
	end
	eventFrame:UnregisterEvent("ADDON_LOADED")
	_G.HealHistoryDB = ns.LoadDB(_G.HealHistoryDB)
	ns.db = _G.HealHistoryDB
	ns.InitOptions()
	ns.ApplyWatching()
	eventFrame:RegisterEvent("PLAYER_LOGIN")
end

function handlers.PLAYER_LOGIN()
	ns.CreateMinimapButton()
	ns.Welcome()
end

function handlers.UNIT_SPELLCAST_START(_, castGUID, spellID)
	BeginHeal(castGUID, spellID)
end

function handlers.UNIT_SPELLCAST_CHANNEL_START(_, castGUID, spellID)
	local chanID = spellID
	if UnitChannelInfo then
		local _, _, _, _, _, _, _, id = UnitChannelInfo("player")
		if type(id) == "number" then
			chanID = id
		end
	end
	activeChannelSpell = chanID
	BeginHeal(castGUID, chanID)
end

function handlers.UNIT_SPELLCAST_SUCCEEDED(_, castGUID, spellID)
	SucceedHeal(castGUID, spellID)
end

function handlers.UNIT_SPELLCAST_FAILED(_, castGUID)
	FinishPending(castGUID, "failed")
end

function handlers.UNIT_SPELLCAST_FAILED_QUIET(_, castGUID)
	FinishPending(castGUID, "failed")
end

function handlers.UNIT_SPELLCAST_INTERRUPTED(_, castGUID)
	FinishPending(castGUID, "interrupted")
end

function handlers.UNIT_SPELLCAST_STOP(_, castGUID)
	if not castGUID then
		return
	end
	local entry = pendingByGUID[castGUID]
	if not entry or entry.status ~= "casting" then
		return
	end
	local guid = castGUID
	C_Timer.After(0, function()
		if pendingByGUID[guid] and pendingByGUID[guid].status == "casting" then
			FinishPending(guid, "failed")
		end
	end)
end

function handlers.UNIT_SPELLCAST_CHANNEL_STOP(_, castGUID)
	activeChannelSpell = nil
	if castGUID and pendingByGUID[castGUID] then
		FinishPending(castGUID, "success")
	end
end

function handlers.PLAYER_REGEN_DISABLED()
	ns.OnCombat(true)
end

function handlers.PLAYER_REGEN_ENABLED()
	ns.OnCombat(false)
end

eventFrame:SetScript("OnEvent", function(_, event, ...)
	handlers[event](...)
end)
eventFrame:RegisterEvent("ADDON_LOADED")
