local _, ns = ...

-- Saved variables: defaults and validation. Plain Lua, so the tests can load
-- it without a client.

local DB_VERSION = 1
local MINIMAP_POS = 175

local POINTS = {
	CENTER = true,
	LEFT = true,
	RIGHT = true,
	TOP = true,
	BOTTOM = true,
	TOPLEFT = true,
	TOPRIGHT = true,
	BOTTOMLEFT = true,
	BOTTOMRIGHT = true,
}

local GROWS = {
	LEFT = true,
	RIGHT = true,
	UP = true,
	DOWN = true,
}

local ANIMS = {
	none = true,
	slide = true,
}

-- Scalars only. Tables are built fresh in EnsureTables.
local defaults = {
	enabled = true,
	showMinimapButton = true,
	debug = false,
	lockPosition = true,
	highlightLast = true,
	grow = "LEFT",
	animation = "slide",
	iconSize = 36,
	iconCount = 5,
	iconSpacing = 1,
	iconZoom = 0.08,
	opacity = 100,
	fadeTime = 0,
	point = "CENTER",
	relPoint = "CENTER",
	x = 0,
	y = 160,
}

local function ClampNumber(value, lo, hi, fallback)
	if type(value) ~= "number" or value ~= value then
		return fallback
	end
	if value < lo then
		return lo
	end
	if value > hi then
		return hi
	end
	return value
end

local function Choice(value, allowed, fallback)
	if type(value) ~= "string" or not allowed[value] then
		return fallback
	end
	return value
end

local function Anchor(value, fallback)
	return Choice(value, POINTS, fallback)
end

local function EnsureTables(db)
	if type(db.minimapIcon) ~= "table" then
		db.minimapIcon = {}
	end
	db.minimapIcon.minimapPos = ClampNumber(db.minimapIcon.minimapPos, 0, 360, MINIMAP_POS)
end

local function CopyDefaults(db)
	for key, value in pairs(defaults) do
		if type(db[key]) ~= type(value) then
			db[key] = value
		end
	end
	EnsureTables(db)
end

local function Validate(db)
	db.grow = Choice(db.grow, GROWS, defaults.grow)
	db.animation = Choice(db.animation, ANIMS, defaults.animation)
	db.iconSize = math.floor(ClampNumber(db.iconSize, 16, 72, defaults.iconSize) + 0.5)
	db.iconCount = math.floor(ClampNumber(db.iconCount, 1, 10, defaults.iconCount) + 0.5)
	db.iconSpacing = math.floor(ClampNumber(db.iconSpacing, 0, 12, defaults.iconSpacing) + 0.5)
	db.iconZoom = ClampNumber(db.iconZoom, 0, 0.20, defaults.iconZoom)
	db.opacity = math.floor(ClampNumber(db.opacity, 10, 100, defaults.opacity) + 0.5)
	db.fadeTime = math.floor(ClampNumber(db.fadeTime, 0, 60, defaults.fadeTime) + 0.5)
	db.point = Anchor(db.point, defaults.point)
	db.relPoint = Anchor(db.relPoint, defaults.relPoint)
	db.x = math.floor(ClampNumber(db.x, -4000, 4000, defaults.x) + 0.5)
	db.y = math.floor(ClampNumber(db.y, -4000, 4000, defaults.y) + 0.5)
	EnsureTables(db)
end

local function MigrateDB(db)
	db.version = DB_VERSION
end

function ns.ResetSettings(db)
	if type(db) ~= "table" then
		return
	end
	for key, value in pairs(defaults) do
		db[key] = value
	end
	Validate(db)
end

function ns.LoadDB(saved)
	ns.firstRun = type(saved) ~= "table"
	local db = ns.firstRun and {} or saved
	MigrateDB(db)
	CopyDefaults(db)
	Validate(db)
	return db
end

ns.defaults = defaults
ns.DB_VERSION = DB_VERSION
