local _, ns = ...

-- Icon strip. A 1x1 origin sits at the saved point; icons grow away from it
-- so the newest heal does not move when the history length changes. The
-- mover and coordinate boxes follow Incoming Text.

local MAX_ICONS = 10
local THICK = 2
local HIT = 6
local ENTER = 0.15
local ENTER_SLIDE = 10
local FADE_DUR = 1.5

local PREVIEW = {
	{ "Flash Heal", "Interface\\Icons\\Spell_Holy_FlashHeal" },
	{ "Greater Heal", "Interface\\Icons\\Spell_Holy_GreaterHeal" },
	{ "Renew", "Interface\\Icons\\Spell_Holy_Renew" },
	{ "Prayer of Healing", "Interface\\Icons\\Spell_Holy_PrayerOfHealing02" },
	{ "Holy Nova", "Interface\\Icons\\Spell_Holy_HolyNova" },
}

local GOLD = { 1, 0.82, 0.20 }
local WARN = { 0.86, 0.25, 0.25 }

local GetTime = GetTime
local GameTooltip = GameTooltip
local issecretvalue = issecretvalue
local canaccessvalue = canaccessvalue

local frame
local body
local edgeV
local edgeH
local coordBar
local pool = {}
local watching = false
local lastAnimKey
local combatStart
local applyingCoords = false
local Paint

local function SecretBlocked(value)
	return issecretvalue(value) and not canaccessvalue(value)
end

local function Cfg()
	return ns.db
end

local function Pixel(value, fallback)
	value = tonumber(value)
	if type(value) ~= "number" or value ~= value then
		return fallback
	end
	value = math.floor(value + 0.5)
	if value < -4000 then
		return -4000
	end
	if value > 4000 then
		return 4000
	end
	return value
end

local function PeakAlpha()
	local db = Cfg()
	local opacity = db and db.opacity
	if type(opacity) ~= "number" then
		return 1
	end
	return opacity / 100
end

local function OffsetFor(index, size, gap, grow)
	local offset = (index - 1) * (size + gap)
	if grow == "RIGHT" then
		return offset, 0
	end
	if grow == "LEFT" then
		return -offset, 0
	end
	if grow == "UP" then
		return 0, offset
	end
	return 0, -offset
end

local function BoxHasFocus()
	if not coordBar then
		return false
	end
	return (coordBar.xBox and coordBar.xBox:HasFocus()) or (coordBar.yBox and coordBar.yBox:HasFocus())
end

local function PaintCoordBar()
	local db = Cfg()
	if not db or not coordBar or BoxHasFocus() then
		return
	end
	local x, y = db.x, db.y
	if frame and frame.IsMoving and frame:IsMoving() then
		local _, _, _, fx, fy = frame:GetPoint(1)
		if not SecretBlocked(fx) and type(fx) == "number" then
			x = fx
		end
		if not SecretBlocked(fy) and type(fy) == "number" then
			y = fy
		end
	end
	coordBar.xBox:SetText(tostring(Pixel(x, 0)))
	coordBar.yBox:SetText(tostring(Pixel(y, 0)))
end

local function SyncCoordSettings()
	local db = Cfg()
	if not db or applyingCoords then
		return
	end
	applyingCoords = true
	if ns.xSetting then
		ns.xSetting:SetValue(db.x)
	end
	if ns.ySetting then
		ns.ySetting:SetValue(db.y)
	end
	applyingCoords = false
end

function ns.ApplyPosition()
	local db = Cfg()
	if not db or not frame then
		return
	end
	db.x = Pixel(db.x, 0)
	db.y = Pixel(db.y, 0)
	frame:ClearAllPoints()
	frame:SetPoint(db.point, UIParent, db.relPoint, db.x, db.y)
	PaintCoordBar()
end

local function CommitCoordBar()
	local db = Cfg()
	if not db or not coordBar then
		return
	end
	db.x = Pixel(coordBar.xBox:GetText(), db.x)
	db.y = Pixel(coordBar.yBox:GetText(), db.y)
	ns.ApplyPosition()
	SyncCoordSettings()
end

local function SavePosition()
	local db = Cfg()
	if not db or not frame then
		return
	end
	local point, _, relPoint, x, y = frame:GetPoint(1)
	if SecretBlocked(point) or SecretBlocked(relPoint) or SecretBlocked(x) or SecretBlocked(y) then
		return
	end
	if type(point) ~= "string" or type(relPoint) ~= "string" then
		return
	end
	if type(x) ~= "number" or type(y) ~= "number" then
		return
	end
	db.point = point
	db.relPoint = relPoint
	db.x = Pixel(x, db.x)
	db.y = Pixel(y, db.y)
	PaintCoordBar()
	SyncCoordSettings()
end

local function LockFromClick(_, button)
	local db = Cfg()
	if button ~= "RightButton" or not db or db.lockPosition then
		return
	end
	if ns.lockSetting then
		ns.lockSetting:SetValue(true)
		return
	end
	db.lockPosition = true
	ns.ApplyLock()
end

local function OnEdgeEnter(self)
	GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
	GameTooltip:AddLine("Drag to move.")
	GameTooltip:AddLine("Right-click to lock.", 1, 1, 1)
	GameTooltip:Show()
end

local function OnEdgeLeave()
	GameTooltip:Hide()
end

local function OnEdgeDragStart()
	local db = Cfg()
	if not db or db.lockPosition or not frame then
		return
	end
	GameTooltip:Hide()
	frame:StartMoving()
	frame:SetScript("OnUpdate", PaintCoordBar)
end

local function OnEdgeDragStop()
	if not frame then
		return
	end
	frame:SetScript("OnUpdate", nil)
	frame:StopMovingOrSizing()
	SavePosition()
	if watching then
		frame:SetScript("OnUpdate", ns.OnStripUpdate)
	end
end

local function CreateHandle(parent, alpha)
	local handle = CreateFrame("Frame", nil, parent)
	handle:RegisterForDrag("LeftButton")
	handle:SetScript("OnEnter", OnEdgeEnter)
	handle:SetScript("OnLeave", OnEdgeLeave)
	handle:SetScript("OnDragStart", OnEdgeDragStart)
	handle:SetScript("OnDragStop", OnEdgeDragStop)
	handle:SetScript("OnMouseUp", LockFromClick)
	local tex = handle:CreateTexture(nil, "BACKGROUND")
	tex:SetColorTexture(0.05, 0.05, 0.07, alpha)
	tex:SetAllPoints()
	return handle
end

local function PlaceMover(count, size, gap, grow)
	if not body then
		return
	end
	local span = count * size + math.max(0, count - 1) * gap
	local width = size
	local height = size
	if grow == "LEFT" or grow == "RIGHT" then
		width = span
	else
		height = span
	end
	local half = size / 2
	body:ClearAllPoints()
	body:SetSize(width, height)
	edgeV:ClearAllPoints()
	edgeH:ClearAllPoints()
	if grow == "LEFT" then
		body:SetPoint("RIGHT", frame, "CENTER", half, 0)
		edgeV:SetSize(THICK, height)
		edgeV:SetPoint("RIGHT", body, "RIGHT", 0, 0)
		edgeH:SetSize(width, THICK)
		edgeH:SetPoint("BOTTOM", body, "BOTTOM", 0, 0)
	elseif grow == "RIGHT" then
		body:SetPoint("LEFT", frame, "CENTER", -half, 0)
		edgeV:SetSize(THICK, height)
		edgeV:SetPoint("LEFT", body, "LEFT", 0, 0)
		edgeH:SetSize(width, THICK)
		edgeH:SetPoint("BOTTOM", body, "BOTTOM", 0, 0)
	elseif grow == "UP" then
		body:SetPoint("BOTTOM", frame, "CENTER", 0, -half)
		edgeV:SetSize(THICK, height)
		edgeV:SetPoint("LEFT", body, "LEFT", 0, 0)
		edgeH:SetSize(width, THICK)
		edgeH:SetPoint("BOTTOM", body, "BOTTOM", 0, 0)
	else
		body:SetPoint("TOP", frame, "CENTER", 0, half)
		edgeV:SetSize(THICK, height)
		edgeV:SetPoint("LEFT", body, "LEFT", 0, 0)
		edgeH:SetSize(width, THICK)
		edgeH:SetPoint("TOP", body, "TOP", 0, 0)
	end
end

local function MakeBorder(parent)
	local border = {}
	local function Edge()
		local tex = parent:CreateTexture(nil, "OVERLAY")
		tex:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1)
		tex:Hide()
		return tex
	end
	border.top = Edge()
	border.bottom = Edge()
	border.left = Edge()
	border.right = Edge()
	border.top:SetHeight(2)
	border.top:SetPoint("TOPLEFT", parent, "TOPLEFT", -1, 1)
	border.top:SetPoint("TOPRIGHT", parent, "TOPRIGHT", 1, 1)
	border.bottom:SetHeight(2)
	border.bottom:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", -1, -1)
	border.bottom:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", 1, -1)
	border.left:SetWidth(2)
	border.left:SetPoint("TOPLEFT", parent, "TOPLEFT", -1, 1)
	border.left:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", -1, -1)
	border.right:SetWidth(2)
	border.right:SetPoint("TOPRIGHT", parent, "TOPRIGHT", 1, 1)
	border.right:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", 1, -1)
	return border
end

local function TintBorder(border, rgb)
	local r, g, b = rgb[1], rgb[2], rgb[3]
	border.top:SetColorTexture(r, g, b, 1)
	border.bottom:SetColorTexture(r, g, b, 1)
	border.left:SetColorTexture(r, g, b, 1)
	border.right:SetColorTexture(r, g, b, 1)
end

local function ShowBorder(border, shown)
	border.top:SetShown(shown)
	border.bottom:SetShown(shown)
	border.left:SetShown(shown)
	border.right:SetShown(shown)
end

local function MakeIcon()
	local ic = {}
	ic.frame = CreateFrame("Frame", nil, frame)
	ic.frame:EnableMouse(false)
	ic.frame:SetFrameLevel(frame:GetFrameLevel() + 4)
	local bg = ic.frame:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	bg:SetColorTexture(0, 0, 0, 0.45)
	ic.bg = bg
	ic.tex = ic.frame:CreateTexture(nil, "ARTWORK")
	ic.tex:SetAllPoints()
	ic.border = MakeBorder(ic.frame)
	ic.frame:Hide()
	return ic
end

local function EnsurePool()
	while #pool < MAX_ICONS do
		pool[#pool + 1] = MakeIcon()
	end
end

local function LastSuccess(history)
	for i = 1, #history do
		local entry = history[i]
		if entry and entry.status == "success" then
			return i, entry
		end
	end
	return nil, nil
end

local function FadeAlpha(entry, now, fadeTime, peak)
	if fadeTime <= 0 or InCombatLockdown() then
		return peak, false
	end
	local born = entry.timestamp or now
	local age = now - born
	if age < fadeTime then
		return peak, false
	end
	local k = 1 - (age - fadeTime) / FADE_DUR
	if k <= 0 then
		return 0, true
	end
	return peak * k, true
end

local function SlideDelta(grow)
	if grow == "LEFT" then
		return ENTER_SLIDE, 0
	end
	if grow == "RIGHT" then
		return -ENTER_SLIDE, 0
	end
	if grow == "UP" then
		return 0, -ENTER_SLIDE
	end
	return 0, ENTER_SLIDE
end

local function RestPoint(ic, x, y)
	ic.frame:ClearAllPoints()
	ic.frame:SetPoint("CENTER", frame, "CENTER", x, y)
end

local function PlaySlide(ic, restX, restY, grow, peak)
	local dx, dy = SlideDelta(grow)
	local elapsed = 0
	ic.frame:SetAlpha(peak * 0.4)
	RestPoint(ic, restX + dx, restY + dy)
	ic.frame:SetScript("OnUpdate", function(self, dt)
		elapsed = elapsed + dt
		local t = elapsed / ENTER
		if t >= 1 then
			t = 1
		end
		local inv = 1 - t
		local ease = 1 - inv * inv * inv
		self:SetAlpha(peak * (0.4 + 0.6 * ease))
		self:ClearAllPoints()
		self:SetPoint("CENTER", frame, "CENTER", restX + dx * (1 - ease), restY + dy * (1 - ease))
		if t >= 1 then
			self:SetScript("OnUpdate", nil)
			self:SetAlpha(peak)
			RestPoint(ic, restX, restY)
		end
	end)
end

local function VisibleCount(db, history, now)
	local maxIcons = db.iconCount
	local fadeTime = db.fadeTime
	local n = math.min(#history, maxIcons)
	if fadeTime > 0 and not InCombatLockdown() then
		local visible = 0
		for i = 1, n do
			local age = now - (history[i].timestamp or now)
			if age < fadeTime + FADE_DUR then
				visible = i
			else
				break
			end
		end
		n = visible
	end
	return n
end

local function StopWatch()
	watching = false
	if frame then
		frame:SetScript("OnUpdate", nil)
	end
end

local function StartWatch()
	if watching or not frame then
		return
	end
	watching = true
	frame:SetScript("OnUpdate", ns.OnStripUpdate)
end

function ns.OnStripUpdate()
	Paint()
end

function ns.OnCombat(entering)
	if entering then
		combatStart = GetTime()
		return
	end
	local start = combatStart or GetTime()
	combatStart = nil
	local dt = GetTime() - start
	local history = ns.history
	if type(history) ~= "table" or dt <= 0 then
		ns.RefreshDisplay()
		return
	end
	for i = 1, #history do
		local entry = history[i]
		if entry and type(entry.timestamp) == "number" then
			entry.timestamp = entry.timestamp + dt
		end
	end
	ns.RefreshDisplay()
end

Paint = function()
	local db = Cfg()
	if not db or not frame then
		return
	end
	if not db.enabled then
		frame:Hide()
		StopWatch()
		return
	end
	frame:Show()
	EnsurePool()

	local size = db.iconSize
	local gap = db.iconSpacing
	local grow = db.grow
	local zoom = db.iconZoom
	local peak = PeakAlpha()
	local now = GetTime()
	local history = ns.history
	if type(history) ~= "table" then
		history = {}
	end
	local histCount = VisibleCount(db, history, now)
	local unlocked = not db.lockPosition
	local showPreview = unlocked and histCount == 0
	local count = showPreview and db.iconCount or histCount

	PlaceMover(math.max(count, 1), size, gap, grow)

	local successIndex = LastSuccess(history)
	local successEntry = successIndex and history[successIndex]
	local pending = history[1]
	local pendingRepeat = pending and pending.status == "casting" and successEntry
		and not ns.IsDifferentHeal(successEntry.family, pending.family)

	local needWatch = false
	if db.fadeTime > 0 and histCount > 0 and not InCombatLockdown() then
		needWatch = true
	end

	for i = 1, MAX_ICONS do
		local ic = pool[i]
		if i <= count then
			ic.frame:SetSize(size, size)
			local x, y = OffsetFor(i, size, gap, grow)
			if not ic.frame:GetScript("OnUpdate") then
				RestPoint(ic, x, y)
			end
			ic.tex:SetTexCoord(zoom, 1 - zoom, zoom, 1 - zoom)
			local entry = history[i]
			local label
			if i <= histCount and entry then
				if entry.icon then
					ic.tex:SetTexture(entry.icon)
				end
				label = entry.name
				local alpha, fading = FadeAlpha(entry, now, db.fadeTime, peak)
				if entry.status == "casting" then
					ic.tex:SetVertexColor(1, 1, 1, 0.85)
					ic.frame:SetAlpha(alpha * 0.85)
				else
					ic.tex:SetVertexColor(1, 1, 1, 1)
					ic.frame:SetAlpha(alpha)
				end
				if fading then
					needWatch = true
				end
				local highlight = db.highlightLast and i == successIndex
				if highlight then
					TintBorder(ic.border, pendingRepeat and WARN or GOLD)
				end
				ShowBorder(ic.border, highlight)
				if pendingRepeat and i == 1 and entry.status == "casting" then
					TintBorder(ic.border, WARN)
					ShowBorder(ic.border, true)
					ic.tex:SetVertexColor(WARN[1], WARN[2], WARN[3], 1)
				end
			else
				local preview = PREVIEW[((i - 1) % #PREVIEW) + 1]
				ic.tex:SetTexture(preview[2])
				ic.tex:SetVertexColor(1, 1, 1, 1)
				ic.frame:SetAlpha(peak * 0.7)
				ShowBorder(ic.border, db.highlightLast and i == 1)
				if db.highlightLast and i == 1 then
					TintBorder(ic.border, GOLD)
				end
				label = preview[1]
			end
			ic.frame:Show()
			ic.label = label
		else
			ic.frame:SetScript("OnUpdate", nil)
			ic.frame:Hide()
			ic.label = nil
		end
	end

	if histCount > 0 and db.animation == "slide" then
		local newest = history[1]
		local key = newest and (newest.timestamp .. ":" .. (newest.family or ""))
		if key and key ~= lastAnimKey then
			lastAnimKey = key
			local ic = pool[1]
			local x, y = OffsetFor(1, size, gap, grow)
			PlaySlide(ic, x, y, grow, peak)
		end
	elseif histCount == 0 then
		lastAnimKey = nil
	end

	if needWatch then
		StartWatch()
	elseif not (frame.IsMoving and frame:IsMoving()) then
		StopWatch()
	end
end

function ns.RefreshDisplay()
	if not frame then
		if ns.db and ns.db.enabled then
			ns.InitDisplay()
		end
		if not frame then
			return
		end
	end
	ns.ApplyLock()
	Paint()
end

function ns.ApplyLock()
	local db = Cfg()
	if not db or not frame then
		return
	end
	local locked = db.lockPosition
	frame:SetMovable(not locked)
	body:EnableMouse(not locked)
	edgeV:EnableMouse(not locked)
	edgeH:EnableMouse(not locked)
	body:SetShown(not locked)
	edgeV:SetShown(not locked)
	edgeH:SetShown(not locked)
	if coordBar then
		coordBar:SetShown(not locked)
	end
	if locked then
		GameTooltip:Hide()
	else
		PaintCoordBar()
	end
end

local function Bind()
	if frame then
		return
	end
	frame = CreateFrame("Frame", "HealHistoryStrip", UIParent)
	frame:SetSize(1, 1)
	frame:SetFrameStrata("MEDIUM")
	frame:SetClampedToScreen(true)
	frame:EnableMouse(false)

	local level = frame:GetFrameLevel()
	body = CreateHandle(frame, 0.55)
	body:SetFrameLevel(level + 1)
	edgeV = CreateHandle(frame, 0.9)
	edgeH = CreateHandle(frame, 0.9)
	edgeV:SetHitRectInsets(-HIT, -HIT, -HIT, -HIT)
	edgeH:SetHitRectInsets(-HIT, -HIT, -HIT, -HIT)
	edgeV:SetFrameLevel(level + 5)
	edgeH:SetFrameLevel(level + 5)

	coordBar = CreateFrame("Frame", nil, frame)
	coordBar:SetSize(168, 18)
	coordBar:SetPoint("BOTTOMLEFT", body, "TOPLEFT", 0, 4)
	coordBar:SetFrameLevel(level + 6)
	coordBar:EnableMouse(true)
	local function MakeCoordBox(labelText)
		local label = coordBar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		label:SetText(labelText)
		local box = CreateFrame("EditBox", nil, coordBar)
		box:SetSize(52, 16)
		box:SetAutoFocus(false)
		box:SetMaxLetters(7)
		box:SetFontObject(GameFontHighlightSmall)
		box:SetJustifyH("CENTER")
		box:SetTextInsets(2, 2, 0, 0)
		local bg = box:CreateTexture(nil, "BACKGROUND")
		bg:SetColorTexture(0, 0, 0, 0.65)
		bg:SetAllPoints()
		box:SetScript("OnEnterPressed", function(self)
			CommitCoordBar()
			self:ClearFocus()
		end)
		box:SetScript("OnEscapePressed", function(self)
			self.reverting = true
			self:ClearFocus()
			self.reverting = false
			PaintCoordBar()
		end)
		box:SetScript("OnEditFocusLost", function(self)
			if self.reverting then
				return
			end
			CommitCoordBar()
		end)
		return label, box
	end
	local xLabel, xBox = MakeCoordBox("X")
	local yLabel, yBox = MakeCoordBox("Y")
	xLabel:SetPoint("LEFT", coordBar, "LEFT", 0, 0)
	xBox:SetPoint("LEFT", xLabel, "RIGHT", 4, 0)
	yLabel:SetPoint("LEFT", xBox, "RIGHT", 8, 0)
	yBox:SetPoint("LEFT", yLabel, "RIGHT", 4, 0)
	coordBar.xBox = xBox
	coordBar.yBox = yBox
end

function ns.InitDisplay()
	if frame or not Cfg() then
		return
	end
	Bind()
	ns.ApplyPosition()
	ns.ApplyLock()
	Paint()
end

function ns.SetDisplayShown(shown)
	if not shown then
		if frame then
			frame:Hide()
			StopWatch()
		end
		return
	end
	ns.InitDisplay()
	ns.RefreshDisplay()
end
