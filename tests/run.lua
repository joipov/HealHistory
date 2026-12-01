-- Unit tests for the client-free part of Heal History.
--   luajit tests/run.lua
--   lua5.1 tests/run.lua
-- Database.lua, Heals.lua, and Profile.lua are loaded. The other files create frames.

local root = (arg and arg[0] or "tests/run.lua"):match("^(.*)[/\\]tests[/\\]") or "."

local ns = {}
local function load(file)
	local chunk, err = loadfile(root .. "/" .. file)
	assert(chunk, err)
	chunk("HealHistory", ns)
end

load("Database.lua")
load("Heals.lua")
load("Profile.lua")

local passed, failed = 0, 0

local function eq(actual, expected, label)
	if actual ~= expected then
		error(string.format("%s: expected %s, got %s", label or "value", tostring(expected), tostring(actual)), 2)
	end
end

local function test(name, fn)
	local ok, err = pcall(fn)
	if ok then
		passed = passed + 1
	else
		failed = failed + 1
		print("FAIL " .. name .. ": " .. tostring(err))
	end
end

test("LoadDB fills defaults and reports a first run", function()
	local db = ns.LoadDB(nil)
	eq(ns.firstRun, true, "firstRun")
	eq(db.enabled, true, "enabled")
	eq(db.showMinimapButton, true, "showMinimapButton")
	eq(db.lockPosition, true, "lockPosition")
	eq(db.highlightLast, true, "highlightLast")
	eq(db.grow, "LEFT", "grow")
	eq(db.animation, "slide", "animation")
	eq(db.iconSize, 36, "iconSize")
	eq(db.iconCount, 5, "iconCount")
	eq(db.iconSpacing, 1, "iconSpacing")
	eq(db.iconZoom, 0.08, "iconZoom")
	eq(db.opacity, 100, "opacity")
	eq(db.fadeTime, 0, "fadeTime")
	eq(db.point, "CENTER", "point")
	eq(db.relPoint, "CENTER", "relPoint")
	eq(db.x, 0, "x")
	eq(db.y, 160, "y")
	eq(db.version, ns.DB_VERSION, "version")
	eq(db.minimapIcon.minimapPos, 175, "minimapPos")
end)

test("LoadDB reports an existing save", function()
	ns.LoadDB({})
	eq(ns.firstRun, false, "firstRun")
end)

test("LoadDB keeps an explicit disabled state", function()
	eq(ns.LoadDB({ enabled = false }).enabled, false)
end)

test("LoadDB clamps icon size, count, and opacity", function()
	local db = ns.LoadDB({ iconSize = 200, iconCount = 0, opacity = 3 })
	eq(db.iconSize, 72, "iconSize")
	eq(db.iconCount, 1, "iconCount")
	eq(db.opacity, 10, "opacity")
end)

test("LoadDB rejects an unknown grow direction", function()
	eq(ns.LoadDB({ grow = "SIDEWAYS" }).grow, "LEFT")
end)

test("LoadDB clamps the minimap position", function()
	eq(ns.LoadDB({ minimapIcon = { minimapPos = 400 } }).minimapIcon.minimapPos, 360, "minimapPos")
end)

test("FamilyKey strips rank suffixes and color", function()
	eq(ns.FamilyKey("Flash Heal"), "flash heal")
	eq(ns.FamilyKey("Flash Heal (Rank 7)"), "flash heal")
	eq(ns.FamilyKey("Flash Heal Rank 7"), "flash heal")
	eq(ns.FamilyKey("|cffffd100Greater Heal|r"), "greater heal")
	eq(ns.FamilyKey(""), nil)
	eq(ns.FamilyKey(nil), nil)
end)

test("known heal names cover Litany-relevant priest spells", function()
	eq(ns.IsKnownHealName("flash heal"), true)
	eq(ns.IsKnownHealName("greater heal"), true)
	eq(ns.IsKnownHealName("renew"), true)
	eq(ns.IsKnownHealName("holy nova"), true)
	eq(ns.IsKnownHealName("prayer of healing"), true)
	eq(ns.IsKnownHealName("smite"), false)
	eq(ns.IsKnownHealName("power word: shield"), false)
end)

test("MentionsHeal ignores health and absorb-only text", function()
	eq(ns.MentionsHeal("Heals a friendly target for 500."), true)
	eq(ns.MentionsHeal("Causes Holy damage to enemies and healing to allies."), true)
	eq(ns.MentionsHeal("Absorbs 400 damage."), false)
	eq(ns.MentionsHeal("Restores 200 health."), false)
	eq(ns.MentionsHeal(""), false)
end)

test("Litany of Light compares spell names, not ranks", function()
	eq(ns.IsDifferentHeal("flash heal", "greater heal"), true, "swap")
	eq(ns.IsDifferentHeal("flash heal", "flash heal"), false, "repeat")
	eq(ns.IsDifferentHeal(nil, "flash heal"), true, "first")
	eq(ns.IsDifferentHeal("flash heal", nil), false, "missing")
end)

test("profile export roundtrips settings", function()
	ns.db = ns.LoadDB({ iconSize = 48, grow = "UP", x = 40, minimapIcon = { minimapPos = 33 } })
	local str = ns.ExportProfile()
	eq(str:sub(1, 16), "!JPV:HealHistory", "prefix")
	ns.db = ns.LoadDB(nil)
	eq(ns.db.iconSize, 36, "reset")
	eq(ns.ImportProfile(str), true, "import")
	eq(ns.db.iconSize, 48, "iconSize")
	eq(ns.db.grow, "UP", "grow")
	eq(ns.db.x, 40, "x")
	eq(ns.db.minimapIcon.minimapPos, 33, "minimapPos")
end)

test("profile import rejects another addon", function()
	ns.db = ns.LoadDB(nil)
	eq(ns.ImportProfile("!JPV:IncomingText!{iconSize=48}"), nil, "other")
end)

if failed > 0 then
	print(string.format("%d passed, %d failed", passed, failed))
	os.exit(1)
end
print(string.format("%d passed", passed))
