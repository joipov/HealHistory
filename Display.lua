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

local BLACK = { r = 0, g = 0, b = 0 }

local C_Timer = C_Timer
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
local wakeTimer
local lastAnimKey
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
	local border = { parent = parent }
	local function Edge()
		local tex = parent:CreateTexture(nil, "OVERLAY")
		tex:SetColorTexture(BLACK.r, BLACK.g, BLACK.b, 1)
		return tex
	end
	border.top = Edge()
	border.bottom = Edge()
	border.left = Edge()
	border.right = Edge()
	return border
end

local function SizeBorder(border, px)
	local parent = border.parent
	border.top:SetHeight(px)
	border.top:ClearAllPoints()
	border.top:SetPoint("TOPLEFT", parent, "TOPLEFT", -px, px)
	border.top:SetPoint("TOPRIGHT", parent, "TOPRIGHT", px, px)
	border.bottom:SetHeight(px)
	border.bottom:ClearAllPoints()
	border.bottom:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", -px, -px)
	border.bottom:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", px, -px)
	border.left:SetWidth(px)
	border.left:ClearAllPoints()
	border.left:SetPoint("TOPLEFT", parent, "TOPLEFT", -px, px)
	border.left:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", -px, -px)
	border.right:SetWidth(px)
	border.right:ClearAllPoints()
	border.right:SetPoint("TOPRIGHT", parent, "TOPRIGHT", px, px)
	border.right:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", px, -px)
end

local function TintBorder(border, color)
	local r = color and color.r or 0
	local g = color and color.g or 0
	local b = color and color.b or 0
	border.top:SetColorTexture(r, g, b, 1)
	border.bottom:SetColorTexture(r, g, b, 1)
	border.left:SetColorTexture(r, g, b, 1)
	border.right:SetColorTexture(r, g, b, 1)
end

local function ApplyBorder(border, color, px)
	if not px or px < 1 then
		border.top:Hide()
		border.bottom:Hide()
		border.left:Hide()
		border.right:Hide()
		return
	end
	border.top:Show()
	border.bottom:Show()
	border.left:Show()
	border.right:Show()
	SizeBorder(border, px)
	TintBorder(border, color)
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

-- Casting is dim. Newest finished heal is full. Older heals snap to dim
-- as soon as a new one finishes, then expire after fadeTime.
-- Second return is whether the icon is fading and needs OnUpdate. Third is
-- the seconds left before its fade starts; the opacity is constant until then.
local function IconAlpha(entry, isNewest, now, fadeTime, peak, dim, castAlpha)
	if entry.status == "casting" then
		return peak * castAlpha, false
	end
	if isNewest then
		return peak, false
	end
	if fadeTime <= 0 then
		return dim, false
	end
	local age = now - (entry.timestamp or now)
	if age < fadeTime then
		return dim, false, fadeTime - age
	end
	local k = 1 - (age - fadeTime) / FADE_DUR
	if k <= 0 then
		return 0, false
	end
	return dim * k, true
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

-- Drop older heals past fadeTime. The newest finished heal stays. Then drop
-- the oldest if more than iconCount are showing.
local function PruneHistory(history, now, fadeTime, maxIcons, successIndex)
	if fadeTime > 0 then
		local i = 1
		while i <= #history do
			local entry = history[i]
			local keep = entry.status == "casting" or i == successIndex
			if keep then
				i = i + 1
			else
				local age = now - (entry.timestamp or now)
				if age >= fadeTime + FADE_DUR then
					table.remove(history, i)
				else
					i = i + 1
				end
			end
		end
	end
	while #history > maxIcons do
		history[#history] = nil
	end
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

local function CancelWake()
	if wakeTimer then
		wakeTimer:Cancel()
		wakeTimer = nil
	end
end

local function OnWake()
	wakeTimer = nil
	Paint()
end

-- Runs only while an icon is fading, and only changes opacity. Every history
-- or settings change paints in full, so pool[i] still shows history[i] here.
function ns.OnStripUpdate()
	local db = Cfg()
	local history = ns.history
	if not db or not db.enabled or type(history) ~= "table" then
		Paint()
		return
	end
	local now = GetTime()
	local peak = PeakAlpha()
	local dim = peak * ((db.keepOpacity or 50) / 100)
	local castAlpha = (db.castOpacity or 75) / 100
	local fadeTime = db.fadeTime or 0
	local successIndex = LastSuccess(history)
	local fading = false
	for i = 1, math.min(#history, MAX_ICONS) do
		local alpha, ticking = IconAlpha(history[i], i == successIndex, now, fadeTime, peak, dim, castAlpha)
		if alpha <= 0 and i ~= successIndex and history[i].status ~= "casting" then
			-- Fully faded: drop it and lay the strip out again.
			Paint()
			return
		end
		if ticking then
			fading = true
			local iconFrame = pool[i].frame
			if not iconFrame:GetScript("OnUpdate") then
				iconFrame:SetAlpha(alpha)
			end
		end
	end
	if not fading then
		Paint()
	end
end

function ns.OnCombat()
	ns.RefreshDisplay()
end

Paint = function()
	local db = Cfg()
	if not db or not frame then
		return
	end
	CancelWake()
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
	local successIndex = LastSuccess(history)
	PruneHistory(history, now, db.fadeTime or 0, db.iconCount or 5, successIndex)
	successIndex = LastSuccess(history)
	local keepPct = db.keepOpacity or 50
	local dim = peak * (keepPct / 100)
	local castAlpha = (db.castOpacity or 75) / 100
	local outlinePx = db.outlineSize or 1
	local outlineColor = db.outline or BLACK
	local histCount = #history
	local unlocked = not db.lockPosition
	local showPreview = unlocked and histCount == 0
	local count = showPreview and db.iconCount or histCount

	PlaceMover(math.max(count, 1), size, gap, grow)

	local needWatch = false
	local wakeIn
	local newestAlpha = peak

	for i = 1, MAX_ICONS do
		local ic = pool[i]
		if i <= count then
			ic.frame:SetSize(size, size)
			local x, y = OffsetFor(i, size, gap, grow)
			local sliding = ic.frame:GetScript("OnUpdate")
			if not sliding then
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
				local isNewest = i == successIndex
				local alpha, ticking, untilFade = IconAlpha(entry, isNewest, now, db.fadeTime, peak, dim, castAlpha)
				ic.tex:SetVertexColor(1, 1, 1, 1)
				if ic.tex.SetDesaturated then
					ic.tex:SetDesaturated(entry.status == "casting")
				end
				if not sliding then
					ic.frame:SetAlpha(alpha)
				end
				if i == 1 then
					newestAlpha = alpha
				end
				if ticking then
					needWatch = true
				end
				if untilFade and (not wakeIn or untilFade < wakeIn) then
					wakeIn = untilFade
				end
				ApplyBorder(ic.border, outlineColor, outlinePx)
			else
				local preview = PREVIEW[((i - 1) % #PREVIEW) + 1]
				ic.tex:SetTexture(preview[2])
				ic.tex:SetVertexColor(1, 1, 1, 1)
				if ic.tex.SetDesaturated then
					ic.tex:SetDesaturated(false)
				end
				ic.frame:SetAlpha(i == 1 and peak or dim)
				ApplyBorder(ic.border, outlineColor, outlinePx)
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
			PlaySlide(ic, x, y, grow, newestAlpha)
		end
	elseif histCount == 0 then
		lastAnimKey = nil
	end

	if wakeIn then
		wakeTimer = C_Timer.NewTimer(wakeIn, OnWake)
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
			CancelWake()
		end
		return
	end
	ns.InitDisplay()
	ns.RefreshDisplay()
end
