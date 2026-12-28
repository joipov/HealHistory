-- Unit tests for the client-free part of Heal History.
--   luajit tests/run.lua
--   lua5.1 tests/run.lua
-- Database.lua, Heals.lua, and Profile.lua are plain Lua. Display.lua is run
-- against stand-in frames. The other files are not loaded.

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

test("LoadDB fills defaults", function()
	local db = ns.LoadDB(nil)
	eq(db.enabled, true, "enabled")
	eq(db.showMinimapButton, true, "showMinimapButton")
	eq(db.lockPosition, true, "lockPosition")
	eq(db.grow, "LEFT", "grow")
	eq(db.animation, "slide", "animation")
	eq(db.iconSize, 36, "iconSize")
	eq(db.iconCount, 5, "iconCount")
	eq(db.iconSpacing, 1, "iconSpacing")
	eq(db.iconZoom, 0.08, "iconZoom")
	eq(db.opacity, 100, "opacity")
	eq(db.fadeTime, 10, "fadeTime")
	eq(db.castOpacity, 75, "castOpacity")
	eq(db.keepOpacity, 50, "keepOpacity")
	eq(db.outlineSize, 1, "outlineSize")
	eq(db.outline.r, 0, "outline.r")
	eq(db.outline.g, 0, "outline.g")
	eq(db.outline.b, 0, "outline.b")
	eq(db.highlight, nil, "highlight")
	eq(db.highlightLast, nil, "highlightLast")
	eq(db.highlightSize, nil, "highlightSize")
	eq(db.point, "CENTER", "point")
	eq(db.relPoint, "CENTER", "relPoint")
	eq(db.x, 0, "x")
	eq(db.y, 160, "y")
	eq(db.version, ns.DB_VERSION, "version")
	eq(db.minimapIcon.minimapPos, 175, "minimapPos")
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

test("LoadDB caps icons shown at 10", function()
	eq(ns.LoadDB({ iconCount = 99 }).iconCount, 10)
end)

test("LoadDB clamps cast opacity, previous-heal opacity, and outline size", function()
	local db = ns.LoadDB({ castOpacity = -10, keepOpacity = 200, outlineSize = 9 })
	eq(db.castOpacity, 0, "castOpacity")
	eq(db.keepOpacity, 100, "keepOpacity")
	eq(db.outlineSize, 4, "outlineSize")
end)

test("LoadDB drops last-heal highlight settings on v3 migrate", function()
	local db = ns.LoadDB({
		version = 2,
		highlightLast = true,
		highlightSize = 3,
		highlight = { r = 0.25, g = 0.85, b = 0.35 },
	})
	eq(db.highlightLast, nil, "highlightLast")
	eq(db.highlightSize, nil, "highlightSize")
	eq(db.highlight, nil, "highlight")
	eq(db.version, 3, "version")
end)

test("LoadDB migrates a silent fade to 10 seconds", function()
	eq(ns.LoadDB({ version = 1, fadeTime = 0 }).fadeTime, 10)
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
	eq(ns.IsKnownHealName("devouring plague"), false)
end)

test("MentionsHeal ignores health, absorb-only text, and caster leeches", function()
	eq(ns.MentionsHeal("Heals a friendly target for 500."), true)
	eq(ns.MentionsHeal("Causes Holy damage to enemies and healing to allies."), true)
	eq(ns.MentionsHeal("Instantly heals the caster of 1400."), true)
	eq(ns.MentionsHeal("Absorbs 400 damage."), false)
	eq(ns.MentionsHeal("Restores 200 health."), false)
	eq(ns.MentionsHeal("Afflicts the target with a disease that causes 848 Shadow damage over 24 sec. Damage caused by the Devouring Plague heals the caster."), false)
	eq(ns.MentionsHeal(""), false)
end)

test("Devouring Plague is not a Litany heal", function()
	eq(ns.IsNeverHeal("devouring plague"), true)
	eq(ns.IsNeverHeal("flash heal"), false)
	eq(ns.IsKnownHealName("devouring plague"), false)
	eq(ns.IsKnownHealName("holy nova"), true)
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

test("profile import reads data and never runs code", function()
	ns.db = ns.LoadDB(nil)
	local head = "!JPV:HealHistory!"
	for _, payload in ipairs({
		"{[\"x\"]=(function() return 1 end)()}",
		"{[\"x\"]=(\"y\"):rep(9)}",
		"{[\"x\"]=1}, 2",
		"{[\"x\"]=1",
		"{[\"x\"]=\"open}",
		"{[\"x\"]=nan}",
		"",
	}) do
		eq(ns.ImportProfile(head .. payload), nil, payload)
	end

	local text = "quote \" slash \\ line\nreturn\r zero\0" .. "1 {[]=,}"
	local before, seen = ns.LoadDB, nil
	ns.LoadDB = function(data)
		seen = data
		return data
	end
	ns.db = { text = text, small = -0.00001, [3] = { on = true, off = false, empty = {} } }
	local ok = ns.ImportProfile(ns.ExportProfile())
	ns.LoadDB = before
	eq(ok, true, "import")
	eq(seen.text, text, "text")
	eq(seen.small, -0.00001, "small")
	eq(seen[3].on, true, "on")
	eq(seen[3].off, false, "off")
	eq(next(seen[3].empty), nil, "empty")
end)

-- A stand-in for any client frame, texture, or font string. It counts calls,
-- and keeps scripts, alpha, shown state, and text.
local function MockFrame()
	local f = { calls = {}, scripts = {}, events = {}, shown = true, alpha = 1 }
	local own = {
		SetScript = function(self, name, fn) self.scripts[name] = fn end,
		GetScript = function(self, name) return self.scripts[name] end,
		SetAlpha = function(self, value) self.alpha = value end,
		Show = function(self) self.shown = true end,
		Hide = function(self) self.shown = false end,
		SetText = function(self, value) self.text = value end,
		RegisterEvent = function(self, event) self.events[event] = true end,
		RegisterUnitEvent = function(self, event) self.events[event] = true end,
		UnregisterEvent = function(self, event) self.events[event] = nil end,
		GetFrameLevel = function() return 1 end,
		IsMoving = function() return false end,
		HasFocus = function() return false end,
	}
	return setmetatable(f, { __index = function(_, key)
		if type(key) ~= "string" or not key:match("^%u") then
			return nil
		end
		return function(self, ...)
			self.calls[key] = (self.calls[key] or 0) + 1
			if own[key] then
				return own[key](self, ...)
			end
			if key:match("^Create") then
				return MockFrame()
			end
			return nil
		end
	end })
end

test("the strip sleeps until a fade starts, then only changes opacity", function()
	local now = 100
	local frames, timers = {}, {}
	_G.GetTime = function() return now end
	_G.issecretvalue = function() return false end
	_G.canaccessvalue = function() return true end
	_G.GameTooltip = MockFrame()
	_G.CreateFrame = function()
		local f = MockFrame()
		frames[#frames + 1] = f
		return f
	end
	_G.C_Timer = { NewTimer = function(delay, fn)
		local timer = { delay = delay, fn = fn, Cancel = function(self) self.cancelled = true end }
		timers[#timers + 1] = timer
		return timer
	end }
	ns.db = ns.LoadDB({ animation = "none" })
	ns.db.animation = "none"
	ns.history = {
		{ name = "A", family = "a", status = "success", timestamp = 100 },
		{ name = "B", family = "b", status = "success", timestamp = 97 },
	}
	load("Display.lua")
	ns.InitDisplay()
	local strip = frames[1]
	eq(strip.scripts.OnUpdate, nil, "no frame updates while opacity is constant")
	eq(#timers, 1, "one wake timer")
	eq(timers[1].delay, 7, "wakes when the older heal starts to fade")

	now = 107.75
	timers[1].fn()
	eq(strip.scripts.OnUpdate, ns.OnStripUpdate, "updates during the fade")
	local layouts = strip.calls.Show
	ns.OnStripUpdate()
	eq(strip.calls.Show, layouts, "a fade step does not repaint the strip")
	local icon
	for i = 1, #frames do
		if frames[i].alpha == 0.25 then
			icon = frames[i]
		end
	end
	eq(icon ~= nil, true, "half faded from 50%")

	now = 108.6
	ns.OnStripUpdate()
	eq(#ns.history, 1, "the faded heal is dropped")
	eq(icon.shown, false, "its icon is hidden")
	eq(strip.scripts.OnUpdate, nil, "updates stop after the fade")

	ns.history[2] = { name = "C", family = "c", status = "success", timestamp = now }
	ns.RefreshDisplay()
	local pending = timers[#timers]
	ns.db.enabled = false
	ns.SetDisplayShown(false)
	eq(pending.cancelled, true, "disabling cancels the wake timer")
end)

test("a failed cast brings the last heal back without a second slide", function()
	local frames = {}
	_G.CreateFrame = function()
		local f = MockFrame()
		frames[#frames + 1] = f
		return f
	end
	local function Sliding()
		for i = 2, #frames do
			if frames[i].scripts.OnUpdate then
				return frames[i]
			end
		end
	end
	ns.db = ns.LoadDB({ iconCount = 1 })
	local last = { name = "A", family = "a", status = "success", timestamp = 100 }
	ns.history = { last }
	load("Display.lua")
	ns.InitDisplay()
	Sliding().scripts.OnUpdate(Sliding(), 1)
	eq(Sliding(), nil, "the first slide ends")

	table.insert(ns.history, 1, { name = "B", family = "b", status = "casting", timestamp = 101 })
	ns.RefreshDisplay()
	eq(ns.history[2], last, "a cast keeps the last finished heal at one icon")
	local icon = Sliding()
	eq(icon ~= nil, true, "the new cast slides in")
	table.remove(ns.history, 1)
	ns.RefreshDisplay()
	icon.scripts.OnUpdate(icon, 1)
	eq(icon.alpha, 1, "a cast that fails mid-slide leaves full opacity")
	ns.RefreshDisplay()
	eq(Sliding(), nil, "the last heal does not slide again")
end)

if failed > 0 then
	print(string.format("%d passed, %d failed", passed, failed))
	os.exit(1)
end
print(string.format("%d passed", passed))
