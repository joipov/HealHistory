local _, ns = ...

-- Healing-spell identity. Litany of Light refunds mana when the *name* of
-- the heal you just cast differs from the previous healing spell. Ranks of
-- the same spell share a name, so they count as the same heal.

-- Classic and Forever names that are always heals. Tooltip text still
-- catches custom Forever spells this list does not know.
local KNOWN_HEALS = {
	["lesser heal"] = true,
	["heal"] = true,
	["greater heal"] = true,
	["flash heal"] = true,
	["renew"] = true,
	["prayer of healing"] = true,
	["prayer of mending"] = true,
	["holy nova"] = true,
	["circle of healing"] = true,
	["binding heal"] = true,
	["desperate prayer"] = true,
	["lightwell"] = true,
	["penance"] = true,
	["holy word: serenity"] = true,
	["holy word: sanctuary"] = true,
	["flash of light"] = true,
	["holy light"] = true,
	["holy shock"] = true,
	["word of glory"] = true,
	["lay on hands"] = true,
	["holy radiance"] = true,
	["light of dawn"] = true,
	["healing wave"] = true,
	["lesser healing wave"] = true,
	["chain heal"] = true,
	["riptide"] = true,
	["healing surge"] = true,
	["healing rain"] = true,
	["earth shield"] = true,
	["healing touch"] = true,
	["regrowth"] = true,
	["rejuvenation"] = true,
	["swiftmend"] = true,
	["nourish"] = true,
	["lifebloom"] = true,
	["wild growth"] = true,
	["tranquility"] = true,
}

-- Damage spells that happen to heal you. Litany of Light only watches
-- healing spells, so these never belong on the strip.
local NEVER_HEALS = {
	["devouring plague"] = true,
	["vampiric embrace"] = true,
	["vampiric touch"] = true,
}

function ns.FamilyKey(name)
	if type(name) ~= "string" then
		return nil
	end
	name = name:lower()
	name = name:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
	name = name:gsub("^%s+", ""):gsub("%s+$", "")
	name = name:gsub("%s*%(%s*rank%s*%d+%s*%)%s*$", "")
	name = name:gsub("%s+rank%s*%d+%s*$", "")
	if name == "" then
		return nil
	end
	return name
end

function ns.IsKnownHealName(family)
	if type(family) ~= "string" then
		return false
	end
	return KNOWN_HEALS[family] == true
end

function ns.IsNeverHeal(family)
	if type(family) ~= "string" then
		return false
	end
	return NEVER_HEALS[family] == true
end

-- Damage that only heals the caster is a leech (Devouring Plague), not a heal.
-- Holy Nova still counts: it damages enemies and heals allies.
local function IsLeechText(text)
	if not text:find("damage", 1, true) then
		return false
	end
	if not text:find("heal", 1, true) then
		return false
	end
	if not (text:find("caster", 1, true) or text:find("yourself", 1, true)) then
		return false
	end
	if text:find("friendly", 1, true) or text:find("ally", 1, true) or text:find("party", 1, true) then
		return false
	end
	return true
end

-- "health" contains the letters of "heal", so strip it before the word test.
-- Absorb-only spells (Power Word: Shield) are not Litany heals.
function ns.MentionsHeal(text)
	if type(text) ~= "string" or text == "" then
		return false
	end
	text = text:lower()
	text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
	text = text:gsub("health", "")
	if IsLeechText(text) then
		return false
	end
	return text:find("heal", 1, true) ~= nil
end

function ns.CountsAsHeal(family, text)
	if ns.IsNeverHeal(family) then
		return false
	end
	if ns.IsKnownHealName(family) then
		return true
	end
	return ns.MentionsHeal(text)
end

function ns.IsDifferentHeal(previousFamily, newFamily)
	if type(newFamily) ~= "string" or newFamily == "" then
		return false
	end
	if type(previousFamily) ~= "string" or previousFamily == "" then
		return true
	end
	return previousFamily ~= newFamily
end

ns.KNOWN_HEALS = KNOWN_HEALS
