-- Enhance Chamy Pack: Track Totems (the totem tracker)
-- Shows an icon for each totem you care about (Windfury, Grace of Air, Strength of Earth...),
-- yours and other Shamans'. This replaces the old Buff bar.
--  * You have the totem's buff  -> icon lit up
--  * You DON'T have the buff    -> icon greyed out (out of range); in combat a red light
--                                  runs around the border
--  * Only your own totems show the clock sweep and time left
--  * Your own totems are shown bigger; other Shamans' totems are slightly smaller, in a
--    row underneath, and only the ones you don't have down yourself
--  * Totems that give no buff (Searing, Magma, Tremor...) always stay in color
--  * Tremor Totem shows each pulse (ring + bar counting to the next pulse)
-- Slash: /ecp totem

local ADDON_NAME, ns = ...

local D = ns.DEFAULTS
D.totemPoint  = { "CENTER", "CENTER", -320, -149.7 }
D.totemBar    = true
D.totemWatch  = { ["Windfury"] = true, ["Grace of Air"] = true, ["Strength of Earth"] = true, ["Mana Spring"] = true }
D.totemAll    = false     -- true = show every totem, not just the watch list
D.totemOthers = true      -- show other Shamans' totems
D.totemMineAll = true     -- always show ALL of your own totems (e.g. Searing), watch list or not
D.totemFrom = "raid"   -- other Shamans' totems from: "group" (your party / your group of
                          -- five in a raid) or "raid" (the whole raid). Solo: only your own.
D.totemMine   = 30        -- icon size for your totems
D.totemOther  = 16        -- icon size for other Shamans' totems (smaller than yours)
D.totemFromBuffs = true   -- also show watched totems you're getting the buff from (any Shaman)
D.totemAnts   = "always"  -- red running border: "combat", "always" or "off"
D.totemBuffSeen = {}      -- totems we've seen give you a buff (others never go grey)
D.tremorPulse = true      -- show Tremor Totem's pulses
D.tremorInterval = 4      -- seconds between Tremor pulses
D.tremorSound = "none"    -- sound on each Tremor pulse

-- Element for each totem, so a new totem replaces that Shaman's old one of the same element
local ELEMENT = {
    ["Strength of Earth"] = 2, ["Stoneskin"] = 2, ["Earthbind"] = 2, ["Tremor"] = 2, ["Stoneclaw"] = 2,
    ["Grace of Air"] = 4, ["Windfury"] = 4, ["Tranquil Air"] = 4, ["Windwall"] = 4, ["Grounding"] = 4,
    ["Nature Resistance"] = 4, ["Wrath of Air"] = 4, ["Sentry"] = 4,
    ["Mana Spring"] = 3, ["Healing Stream"] = 3, ["Fire Resistance"] = 3, ["Poison Cleansing"] = 3,
    ["Disease Cleansing"] = 3, ["Mana Tide"] = 3,
    ["Searing"] = 1, ["Magma"] = 1, ["Fire Nova"] = 1, ["Flametongue"] = 1, ["Frost Resistance"] = 1,
    ["Totem of Wrath"] = 1,
}
-- How long other Shamans' totems last (yours are read exactly from the game)
local DURATION = {
    ["Earthbind"] = 45, ["Stoneclaw"] = 15, ["Grounding"] = 45, ["Sentry"] = 300,
    ["Mana Spring"] = 60, ["Healing Stream"] = 60, ["Mana Tide"] = 12,
    ["Searing"] = 55, ["Magma"] = 20, ["Fire Nova"] = 5,
}
-- Buff name when it isn't simply the totem name without " Totem"
local BUFF_NAME = {
    ["Grounding"] = "Grounding Totem Effect",
}
-- Spell IDs of the buffs the totems put on you (from ForeverAuras' spell list). With
-- these the game can be asked by ID, which still works when it hides buff names in combat.
-- (The resistance totems are left out: those buff IDs are shared with potions and others.)
local BUFF_IDS = {
    ["Grace of Air"]      = { 8836, 10626, 25360 },
    ["Strength of Earth"] = { 8076, 8162, 8163, 10441, 25362 },
    ["Mana Spring"]       = { 5677, 10491, 10493, 10494, 24853 },
    ["Healing Stream"]    = { 5672, 6371, 6372, 10460, 10461 },
    ["Stoneskin"]         = { 8072, 8156, 8157, 10403, 10404, 10405 },
    ["Windwall"]          = { 15108, 15109, 15110 },
    ["Mana Tide"]         = { 16191, 17355, 17360 },
}
-- Totems known to put a buff on you. Out of range = no buff = grey. Totems without a buff
-- (Searing, Magma, Tremor, Earthbind...) can't be range-checked, so they always stay in
-- color, unless we've seen them give a buff once (saved in db.totemBuffSeen).
local HAS_BUFF = {
    ["Windfury"] = true, ["Grace of Air"] = true, ["Strength of Earth"] = true, ["Stoneskin"] = true,
    ["Mana Spring"] = true, ["Tranquil Air"] = true, ["Windwall"] = true, ["Grounding"] = true,
    ["Nature Resistance"] = true, ["Fire Resistance"] = true, ["Frost Resistance"] = true,
    ["Wrath of Air"] = true, ["Totem of Wrath"] = true, ["Flametongue"] = true,
}
local function GivesBuff(key)
    return HAS_BUFF[key] or (ns.db.totemBuffSeen and ns.db.totemBuffSeen[key]) or false
end

local ELEMENT_COLOR = { { 1, 0.4, 0.1 }, { 0.6, 0.9, 0.3 }, { 0.3, 0.65, 1 }, { 0.85, 0.85, 1 } }

local function TotemKey(name)
    if not name then return nil end
    local n = name:gsub("%s+[IVX]+$", ""):gsub("%s+%d+$", "")
    if n ~= "Totem of Wrath" then n = n:gsub("%s+Totem$", "") end
    return n
end

local function IsWatched(key)
    local db = ns.db
    if db.totemAll then return true end
    local lk = key:lower()
    for k, on in pairs(db.totemWatch) do
        if on and k:lower() == lk then return true end
    end
    return false
end

local function SpellIcon(spellID)
    if not spellID then return nil end
    if C_Spell and C_Spell.GetSpellTexture then return C_Spell.GetSpellTexture(spellID) end
    if GetSpellTexture then return GetSpellTexture(spellID) end
    return select(3, GetSpellInfo(spellID))
end

---------------------------------------------------------------------------
-- Do I have the buff? (auras + weapon enchants, e.g. classic Windfury Totem)
---------------------------------------------------------------------------
local auraNames = {}
local weaponText = ""
local scanTip

local function ScanWeapons()
    local hasMain, _, _, _, hasOff = GetWeaponEnchantInfo()
    if not (hasMain or hasOff) then weaponText = "" return end
    local out = {}
    for _, slot in ipairs({ 16, 17 }) do
        if C_TooltipInfo and C_TooltipInfo.GetInventoryItem then
            local data = C_TooltipInfo.GetInventoryItem("player", slot)
            if data and data.lines then
                for _, line in ipairs(data.lines) do
                    if line.leftText then out[#out + 1] = line.leftText end
                end
            end
        else
            scanTip = scanTip or CreateFrame("GameTooltip", "EnhanceChamyPackScanTip", nil, "GameTooltipTemplate")
            scanTip:SetOwner(WorldFrame, "ANCHOR_NONE")
            scanTip:ClearLines()
            scanTip:SetInventoryItem("player", slot)
            for i = 1, scanTip:NumLines() do
                local fs = _G["EnhanceChamyPackScanTipTextLeft" .. i]
                local t = fs and fs:GetText()
                if t then out[#out + 1] = t end
            end
        end
    end
    weaponText = table.concat(out, "\n"):lower()
end

local aurasSecret = false
local aurasDirty, aurasScannedAt = true, 0

local function ScanAurasUnsafe()
    wipe(auraNames)
    for i = 1, 40 do
        local name
        if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
            local a = C_UnitAuras.GetAuraDataByIndex("player", i, "HELPFUL")
            name = a and a.name
        else
            name = UnitBuff("player", i)
        end
        if not name then break end
        auraNames[#auraNames + 1] = name:lower()
    end
end

-- In combat the game may hide buff names from addons; then ask for the buff by name instead
local function ScanAuras()
    aurasSecret = not pcall(ScanAurasUnsafe)
end

local function HasBuffByName(buffName)
    if C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName then
        local ok, a = pcall(C_UnitAuras.GetAuraDataBySpellName, "player", buffName, "HELPFUL")
        if ok then return a ~= nil end
    end
    if AuraUtil and AuraUtil.FindAuraByName then
        local ok, name = pcall(AuraUtil.FindAuraByName, buffName, "player", "HELPFUL")
        if ok then return name ~= nil end
    end
    return false
end

local lastKnown = {}   -- last in-range answer seen while buffs were readable

-- Find a totem's buff on you; in combat this also asks the game's Cooldown Manager
-- (needs the buff in its Tracked Buffs, same as Maelstrom)
local buffDefs = {}
local function BuffDef(key)
    local d = buffDefs[key]
    if not d then
        local name = BUFF_NAME[key] or key
        -- keepPassive: totem buffs have no timer (they last while you're in range)
        d = { ids = BUFF_IDS[key] or {}, names = { name, key .. " Totem" }, extraIds = {}, idSet = {}, keepPassive = true,
              nameSet = { [name] = true, [key .. " Totem"] = true }, dbKey = "cdm_" .. key }
        for _, id in ipairs(d.ids) do d.idSet[id] = true end   -- (the Cooldown Manager matches by ID)
        buffDefs[key] = d
    end
    return d
end

-- returns aura, found (aura may be hidden/"secret" in combat; test "found" only)
-- Answers are kept for a moment: the tracker redraws ~30 times a second and asking the
-- game (and the Cooldown Manager) for every watched totem each time slowed it down.
-- A buff change (UNIT_AURA) clears them, so a new or lost buff shows on the next redraw.
local auraCache = {}   -- [key] = { at, aura, found }
local AURA_CACHE = 0.2
local function FindTotemAuraNow(key)
    if ns.FindBuff then
        local ok, a, found = pcall(ns.FindBuff, BuffDef(key))
        if ok and found then return a, true end
    end
    if weaponText ~= "" and weaponText:find(key:lower() .. " totem", 1, true) then return nil, true end
    return nil, false
end
local function FindTotemAura(key)
    local now = GetTime()
    local c = auraCache[key]
    if c and now - c.at < AURA_CACHE then return c.aura, c.found end
    local a, found = FindTotemAuraNow(key)
    auraCache[key] = { at = now, aura = a, found = found }
    return a, found
end

-- A watched totem's buff on you, from any Shaman: the buff finder, then your buff names
-- ("Grace of Air", "Windfury Totem ..."), then the weapon ("Windfury Totem" enchant)
local function TotemBuffFound(key)
    local a, found = FindTotemAura(key)
    if found then return a, true end
    if aurasSecret then return nil, false end
    local exact, withTotem = (BUFF_NAME[key] or key):lower(), key:lower() .. " totem"
    for _, n in ipairs(auraNames) do
        if n == exact or n:find(withTotem, 1, true) then return nil, true end
    end
    return nil, false
end

local function HasTotemBuff(key)
    local _, found = FindTotemAura(key)
    if found then return true end
    if aurasSecret then
        if HasBuffByName(BUFF_NAME[key] or key) then return true end
        if HasBuffByName(key .. " Totem") then return true end
        return weaponText ~= "" and weaponText:find(key:lower() .. " totem", 1, true) ~= nil
    end
    local want = (BUFF_NAME[key] or key):lower()
    for _, n in ipairs(auraNames) do
        if n:find(want, 1, true) then return true end
    end
    -- Weapon-enchant totems (Windfury / Flametongue) show "<Name> Totem" on the weapon
    if weaponText ~= "" and weaponText:find(key:lower() .. " totem", 1, true) then return true end
    return false
end

---------------------------------------------------------------------------
-- Other Shamans' totems (from the combat log)
---------------------------------------------------------------------------
local others = {}   -- [totemGUID] = { owner, key, element, start, duration, icon }
local playerGUID
local myTotemGUID = {}  -- [key] = GUID of my totem (from the combat log)
local pulseAt = {}      -- [totemGUID] = last time we SAW it pulse (combat log)

local function AddOtherTotem(guid, ownerGUID, ownerName, totemName, spellID)
    local key = TotemKey(totemName)
    local element = ELEMENT[key]
    for g, o in pairs(others) do
        if o.ownerGUID == ownerGUID and ((element and o.element == element) or o.key == key) then
            others[g] = nil
        end
    end
    others[guid] = {
        guid = guid,
        ownerGUID = ownerGUID,
        owner = (ownerName or "?"):match("^[^-]+"),
        key = key,
        element = element or 5,
        start = GetTime(),
        duration = DURATION[key] or 120,
        icon = SpellIcon(spellID),
    }
end

-- Your own totems, from your casts (always readable). In combat the game can hide the
-- totem slots from addons; then these keep your totems on the bar right away.
local cast = {}   -- [element slot 1-4] = { key, start, duration, icon }
local function OnTotemCast(spellID)
    if not spellID or ns.IsSecret(spellID) then return end
    local name
    if C_Spell and C_Spell.GetSpellName then name = C_Spell.GetSpellName(spellID)
    elseif GetSpellInfo then name = GetSpellInfo(spellID) end
    if not name or ns.IsSecret(name) then return end
    if name == "Totemic Recall" or name == "Totemic Call" then wipe(cast) return end
    if not name:find("Totem") then return end
    local key = TotemKey(name)
    local element = ELEMENT[key]
    if not element then return end
    cast[element] = { key = key, start = GetTime(), duration = DURATION[key] or 120, icon = SpellIcon(spellID) }
end

-- Is your own totem (by key, e.g. "Magma") down right now? From the game's totem slot
-- when it can be read, else from your last cast (in combat). nil = unknown totem.
function ns.MyTotemActive(key)
    local slot = ELEMENT[key]
    if not slot then return nil end
    local now = GetTime()
    if GetTotemInfo then
        local ok, have, name, start, duration = pcall(GetTotemInfo, slot)
        if ok and not (ns.IsSecret(have) or ns.IsSecret(name) or ns.IsSecret(start) or ns.IsSecret(duration)) then
            return (have and name and name ~= "" and TotemKey(name) == key
                and (not duration or duration == 0 or now < start + duration)) and true or false
        end
    end
    local t = cast[slot]
    return (t and t.key == key and now < t.start + t.duration) and true or false
end

local events = CreateFrame("Frame")
pcall(events.RegisterUnitEvent, events, "UNIT_SPELLCAST_SUCCEEDED", "player")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("UNIT_AURA")
events:RegisterEvent("UNIT_INVENTORY_CHANGED")
events:RegisterEvent("GROUP_ROSTER_UPDATE")
if CombatLogGetCurrentEventInfo then
    pcall(events.RegisterEvent, events, "COMBAT_LOG_EVENT_UNFILTERED")
end

local AFF_PARTY, AFF_RAID = 0x2, 0x4

-- the old "Include the whole raid" checkbox became the "Other Shamans' totems from" choice
local function UpgradeSaved()
    if ns.db.totemRaid ~= nil then
        ns.db.totemFrom = ns.db.totemRaid and "raid" or "group"
        ns.db.totemRaid = nil
    end
end
ns.OnProfileChanged(function()
    UpgradeSaved()
    wipe(auraCache)
    wipe(lastKnown)
end)
local FROM_LABEL = { group = "your group", raid = "the whole raid" }

-- Whose totems to show. Totems only buff your own party (your own group of five in a
-- raid), so that's the default. In a raid the combat log marks everyone "raid", even
-- your own group, so the group number is checked from the raid roster. Works the same
-- in the open world, dungeons and raids. Not in a group: only your own totems show.
local function MyRaidGroup(guid)
    for i = 1, (GetNumGroupMembers and GetNumGroupMembers() or 0) do
        if UnitGUID("raid" .. i) == guid then
            local _, _, group = GetRaidRosterInfo(i)
            return group
        end
    end
end

local function InMyGroup(guid, flags)
    if not IsInGroup() then return false end
    if ns.db.totemFrom == "raid" and IsInRaid() then
        return bit.band(flags or 0, AFF_PARTY + AFF_RAID) ~= 0 or MyRaidGroup(guid) ~= nil
    end
    if IsInRaid() then
        local mine = MyRaidGroup(playerGUID)
        return mine ~= nil and MyRaidGroup(guid) == mine
    end
    if bit.band(flags or 0, AFF_PARTY) ~= 0 then return true end
    for i = 1, 4 do
        if UnitGUID("party" .. i) == guid then return true end
    end
    return false
end

-- /ecp totem seen: the last totems the combat log showed other Shamans dropping
local seenLog, logEvents = {}, 0

local function OnCombatLog()
    logEvents = logEvents + 1
    local _, sub, _, srcGUID, srcName, srcFlags, _, destGUID, destName, _, _, spellID = CombatLogGetCurrentEventInfo()
    if ns.IsSecret(sub) then return end
    if sub == "SPELL_SUMMON" then
        if ns.IsSecret(destName) or ns.IsSecret(srcGUID) or not destName or not destName:find("Totem") then return end
        if srcGUID == playerGUID then
            myTotemGUID[TotemKey(destName)] = destGUID
            return
        end
        if ns.IsSecret(srcFlags) then srcFlags = 0 end
        local ok = InMyGroup(srcGUID, srcFlags)
        if ok then AddOtherTotem(destGUID, srcGUID, srcName, destName, spellID) end
        table.insert(seenLog, 1, string.format("%s: %s (%s)", tostring(srcName), destName,
            ok and "shown" or "skipped: not from " .. FROM_LABEL[ns.db.totemFrom or "group"]))
        seenLog[9] = nil
    elseif sub == "UNIT_DIED" or sub == "UNIT_DESTROYED" or sub == "SPELL_INSTAKILL" then
        if ns.IsSecret(destGUID) or not destGUID then return end
        others[destGUID] = nil
        pulseAt[destGUID] = nil
    elseif (sub == "SPELL_CAST_SUCCESS" or sub == "SPELL_DISPEL") and not ns.IsSecret(srcName)
        and srcName and srcName:find("Tremor") then
        local now = GetTime()
        if not pulseAt[srcGUID] or now - pulseAt[srcGUID] > 0.5 then pulseAt[srcGUID] = now end
    end
end

events:SetScript("OnEvent", function(_, event, unit, ...)
    if event == "UNIT_SPELLCAST_SUCCEEDED" then
        local _, spellID = ...
        pcall(OnTotemCast, spellID)
        return
    elseif event == "PLAYER_LOGIN" then
        playerGUID = UnitGUID("player")
        UpgradeSaved()
        ScanAuras()
        pcall(ScanWeapons)
    elseif event == "UNIT_AURA" then
        if unit == "player" then aurasDirty = true end   -- (buff events come constantly in combat: no rescan here)
    elseif event == "UNIT_INVENTORY_CHANGED" then
        if unit == "player" then pcall(ScanWeapons) end
    elseif event == "GROUP_ROSTER_UPDATE" then
        if not IsInGroup() then wipe(others) end
    elseif event == "COMBAT_LOG_EVENT_UNFILTERED" then
        if ns.db then pcall(OnCombatLog) end
    end
end)

---------------------------------------------------------------------------
-- Icons
---------------------------------------------------------------------------
local bar = CreateFrame("Frame", "EnhanceChamyPackTotemFrame", UIParent)
bar:SetSize(200, 60)
bar:SetFrameStrata("MEDIUM")
ns.MakeMovable(bar, "totemPoint", "Track Totems", "totems")
bar.title = bar:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
bar.title:SetPoint("BOTTOMLEFT", bar, "TOPLEFT", 0, 6)
bar.title:SetText("TRACK TOTEMS")
bar.title:SetTextColor(0.73, 0.83, 0.84)

local ANTS = 10
local icons = {}

local function GetIcon(i)
    if icons[i] then return icons[i] end
    local b = CreateFrame("Frame", nil, bar)

    b.border = b:CreateTexture(nil, "BACKGROUND")
    b.border:SetPoint("TOPLEFT", -2, 2)
    b.border:SetPoint("BOTTOMRIGHT", 2, -2)

    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    b.cooldown = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
    b.cooldown:SetAllPoints()
    if b.cooldown.SetHideCountdownNumbers then b.cooldown:SetHideCountdownNumbers(true) end
    if b.cooldown.SetDrawEdge then b.cooldown:SetDrawEdge(false) end

    local top = CreateFrame("Frame", nil, b)
    top:SetAllPoints()
    top:SetFrameLevel(b.cooldown:GetFrameLevel() + 2)
    b.timer = top:CreateFontString(nil, "OVERLAY")
    b.timer:SetPoint("CENTER")
    b.owner = top:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.owner:SetPoint("TOP", b, "BOTTOM", 0, -3)

    -- Tremor pulse: a ring that bursts outward, and a thin bar counting to the next pulse
    b.ring = top:CreateTexture(nil, "OVERLAY")
    b.ring:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
    b.ring:SetBlendMode("ADD")
    b.ring:SetPoint("CENTER")
    b.ring:Hide()
    b.pulseBar = CreateFrame("StatusBar", nil, top)
    b.pulseBar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    b.pulseBar:SetStatusBarColor(0.6, 0.9, 0.3)
    b.pulseBar:SetMinMaxValues(0, 1)
    b.pulseBar:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 0, 0)
    b.pulseBar:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, 0)
    b.pulseBar:SetHeight(4)
    b.pulseBar.bg = b.pulseBar:CreateTexture(nil, "BACKGROUND")
    b.pulseBar.bg:SetAllPoints()
    b.pulseBar.bg:SetColorTexture(0, 0, 0, 0.6)
    b.pulseBar:Hide()

    -- red "running" light around the border
    b.ants = {}
    for a = 1, ANTS do
        local t = top:CreateTexture(nil, "OVERLAY")
        t:SetColorTexture(1, 0.1, 0.1, 1 - (a - 1) / ANTS)
        b.ants[a] = t
    end

    icons[i] = b
    return b
end

-- point on the square border, d measured clockwise from top-left
local function BorderPoint(d, s)
    d = d % (4 * s)
    if d < s then return d, 0 end
    if d < 2 * s then return s, d - s end
    if d < 3 * s then return s - (d - 2 * s), s end
    return 0, s - (d - 3 * s)
end

local function DrawAnts(b, size, now, show)
    if not show then
        for a = 1, ANTS do b.ants[a]:Hide() end
        return
    end
    local s = size + 2
    local head = (now * s * 3) % (4 * s)   -- one lap every ~1.3 s
    local dot = math.max(3, math.floor(size / 10))
    for a = 1, ANTS do
        local x, y = BorderPoint(head - (a - 1) * dot * 0.9, s)
        local t = b.ants[a]
        t:SetSize(dot, dot)
        t:ClearAllPoints()
        t:SetPoint("CENTER", b, "TOPLEFT", x - 1, -(y - 1))
        t:Show()
    end
end

-- Tremor Totem pulses every few seconds. We count from when it was dropped, or from the
-- last pulse the combat log showed us (if the game gives addons the combat log).
local RING_TIME = 0.45
local function DrawPulse(b, t, size, now)
    local db = ns.db
    local interval = db.tremorInterval or 4
    if not (db.tremorPulse and t.key == "Tremor" and t.start and t.start > 0 and interval > 0) then
        b.ring:Hide()
        b.pulseBar:Hide()
        b.pulseKey = nil
        return
    end
    local guid = t.mine and myTotemGUID.Tremor or t.guid
    local base = t.start
    local seen = guid and pulseAt[guid]
    if seen and seen >= t.start then base = seen end
    local since = (now - base) % interval
    local index = math.floor((now - base) / interval)

    b.pulseBar:SetValue(since / interval)
    b.pulseBar:Show()

    if since < RING_TIME then
        local f = since / RING_TIME
        local s = size * (1.25 + f * 0.9)
        b.ring:SetSize(s, s)
        b.ring:SetAlpha(1 - f)
        b.ring:Show()
    else
        b.ring:Hide()
    end

    -- sound once per pulse (only your own Tremor, and not on the very first frame)
    local key = tostring(base) .. ":" .. index
    if b.pulseKey and b.pulseKey ~= key and t.mine and not t.test then
        ns.PlaySetting(db, "tremorSound")
    end
    b.pulseKey = key
end

---------------------------------------------------------------------------
-- Test totems (/ecp test)
---------------------------------------------------------------------------
local testStart
local function TestTotems(list, now)
    testStart = testStart or now
    local you = UnitName("player")
    list[#list + 1] = { mine = true, owner = you, key = "Windfury", element = 4, start = testStart, duration = 120,
        icon = "Interface\\Icons\\Spell_Nature_Windfury", test = true, testIn = true }
    list[#list + 1] = { mine = true, owner = you, key = "Strength of Earth", element = 2, start = testStart, duration = 120,
        icon = "Interface\\Icons\\Spell_Nature_EarthBindTotem", test = true, testIn = false, testCombat = true }
    list[#list + 1] = { mine = true, owner = you, key = "Tremor", element = 2, start = testStart, duration = 120,
        icon = "Interface\\Icons\\Spell_Nature_TremorTotem", test = true, testIn = true }
    list[#list + 1] = { owner = "Thrall", key = "Windfury", element = 4, start = testStart, duration = 120,
        icon = "Interface\\Icons\\Spell_Nature_Windfury", test = true, testIn = true }   -- hidden: you have it
    list[#list + 1] = { owner = "Thrall", key = "Mana Spring", element = 3, start = testStart, duration = 60,
        icon = "Interface\\Icons\\Spell_Nature_ManaRegenTotem", test = true, testIn = true }
end

---------------------------------------------------------------------------
-- Update
---------------------------------------------------------------------------
local list = {}

-- Display order: Earth > Fire > Water > Air (element numbers are 1 Fire, 2 Earth, 3 Water, 4 Air)
local ELEMENT_ORDER = { [2] = 1, [1] = 2, [3] = 3, [4] = 4 }

local function SortTotems(a, b)
    if (a.mine and true or false) ~= (b.mine and true or false) then return a.mine and true or false end
    local oa, ob = ELEMENT_ORDER[a.element] or 9, ELEMENT_ORDER[b.element] or 9
    if oa ~= ob then return oa < ob end
    return (a.owner or "") < (b.owner or "")
end

local buffSeen, iconCache = {}, {}
-- Another Shaman's totem you've stopped getting the buff from stays on the bar, greyed
-- out, for this long. Without the combat log we can't tell "you walked out of range"
-- from "the totem is gone", so it disappears after a while.
local OUT_OF_RANGE_HOLD = 60

local DrawTotem   -- below

local function Update()
    local db = ns.db
    if not db.totemBar or not ns.Allowed("totems") then bar:Hide() return end
    local now = GetTime()
    -- your buffs changed: read them again (at most 20 times a second; buff events
    -- come constantly in combat)
    if aurasDirty and now - aurasScannedAt >= 0.05 then
        aurasDirty, aurasScannedAt = false, now
        ScanAuras()
        wipe(auraCache)
    end
    wipe(list)

    if ns.testMode then
        TestTotems(list, now)
    else
        testStart = nil
        local you = UnitName("player")
        for slot = 1, 4 do
            local ok, have, name, start, duration, icon = pcall(GetTotemInfo, slot)
            local hidden = not ok or ns.IsSecret(have) or ns.IsSecret(name) or ns.IsSecret(start) or ns.IsSecret(duration)
            local t
            if not hidden then
                if have and name and name ~= "" and start and start > 0 then
                    t = { key = TotemKey(name), start = start, duration = duration, icon = icon }
                    cast[slot] = t
                else
                    cast[slot] = nil   -- the game says this slot is empty
                end
            else
                -- the game hides the slot right now (combat): use your last cast
                t = cast[slot]
                if t and now > t.start + t.duration then cast[slot], t = nil, nil end
            end
            if t and (db.totemMineAll or IsWatched(t.key)) then
                list[#list + 1] = { mine = true, owner = you, key = t.key, element = slot,
                    start = t.start, duration = t.duration, icon = t.icon }
            end
        end
        if db.totemOthers then
            for guid, o in pairs(others) do
                if now > o.start + o.duration then
                    others[guid] = nil
                elseif IsWatched(o.key) then
                    list[#list + 1] = o
                end
            end
        end
        -- Watched totems you're getting the buff from but that aren't shown yet
        -- (another Shaman's totem when we can't see who dropped it)
        if db.totemFromBuffs then
            local shown = {}
            for _, t in ipairs(list) do shown[t.key] = true end
            local restricted = aurasSecret or (ns.AurasRestricted and ns.AurasRestricted())
            for key, on in pairs(db.totemWatch) do
                if on and not shown[key] then
                    local a, found = TotemBuffFound(key)
                    if found then
                        buffSeen[key] = now
                        local icon = iconCache[key]
                        if not ns.IsSecret(a) and type(a) == "table" then
                            local ok, ic = pcall(function() return a.icon end)
                            if ok and ic and not ns.IsSecret(ic) then icon = ic iconCache[key] = ic end
                        end
                        list[#list + 1] = { buff = true, owner = "", key = key, element = ELEMENT[key] or 5,
                            icon = icon, inRange = true }
                    elseif buffSeen[key] and now - buffSeen[key] < OUT_OF_RANGE_HOLD then
                        -- lost it (out of range): gray it out (unless the game is hiding buffs right now)
                        list[#list + 1] = { buff = true, owner = "", key = key, element = ELEMENT[key] or 5,
                            icon = iconCache[key], inRange = restricted and true or false }
                    end
                end
            end
        end
    end
    table.sort(list, SortTotems)

    -- Two rows: your totems on top, other Shamans' underneath (same Earth > Fire > Water
    -- > Air order). Another Shaman's totem is skipped if you have the same one down, and
    -- each of their totems is shown once (a named one from the combat log beats a buff-only one).
    local mineRow, otherRow, have = {}, {}, {}
    for _, t in ipairs(list) do
        if t.mine then
            mineRow[#mineRow + 1] = t
            have[t.key] = true
        end
    end
    for pass = 1, 2 do
        for _, t in ipairs(list) do
            local fromBuff = t.buff and true or false
            if not t.mine and fromBuff == (pass == 2) and not have[t.key] then
                have[t.key] = true
                otherRow[#otherRow + 1] = t
            end
        end
    end
    table.sort(otherRow, SortTotems)

    local inCombat = UnitAffectingCombat("player")
    local n, y, width = 0, 0, 0
    for _, row in ipairs({ mineRow, otherRow }) do
        if #row > 0 then
            local x, rowHeight = 0, 0
            for _, t in ipairs(row) do
                n = n + 1
                local b = GetIcon(n)
                local size = t.mine and db.totemMine or db.totemOther
                b:SetSize(size, size)
                b:ClearAllPoints()
                b:SetPoint("TOPLEFT", bar, "TOPLEFT", x, -y)
                x = x + size + 10
                rowHeight = math.max(rowHeight, size + (t.mine and 0 or 14))
                DrawTotem(b, t, size, now, inCombat)
            end
            width = math.max(width, x - 10)
            y = y + rowHeight + 8
        end
    end
    for i = n + 1, #icons do icons[i]:Hide() end

    bar:SetSize(math.max(120, width), math.max(40, y - 8))
    bar:SetShown(n > 0 or not db.locked)
    bar.title:SetShown(db.locked and n > 0)
end

-- One totem icon: picture, timer (yours only), in range / out of range look, Tremor pulse
DrawTotem = function(b, t, size, now, inCombat)
        local db = ns.db
        b.icon:SetTexture(t.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
        b.timer:SetFont(STANDARD_TEXT_FONT, math.floor(size * 0.38), "OUTLINE")
        b.owner:SetText(t.mine and "" or t.owner)

        -- Timer and clock sweep only on your own totems
        local timed = t.mine and not t.buff
        local remaining = timed and math.max(0, t.start + t.duration - now) or 0
        if not timed then
            b.timer:SetText("")
        elseif remaining >= 60 then
            b.timer:SetText(string.format("%d:%02d", math.floor(remaining / 60), math.floor(remaining % 60)))
        else
            b.timer:SetText(string.format("%d", math.ceil(remaining)))
        end
        if remaining <= 10 then b.timer:SetTextColor(1, 0.3, 0.3) else b.timer:SetTextColor(1, 1, 1) end
        if not timed then
            if b.cdStart ~= 0 then b.cooldown:SetCooldown(0, 0) b.cdStart, b.cdDur = 0, 0 end
        elseif b.cdStart ~= t.start or b.cdDur ~= t.duration then
            b.cooldown:SetCooldown(t.start, t.duration)
            b.cdStart, b.cdDur = t.start, t.duration
        end

        local inRange
        if t.test then
            inRange = t.testIn
        elseif t.buff then
            inRange = t.inRange
        else
            inRange = HasTotemBuff(t.key)
            if inRange and not HAS_BUFF[t.key] and db.totemBuffSeen then db.totemBuffSeen[t.key] = true end
            -- In combat Forever can hide buffs from addons. If we can't see the buff,
            -- keep the last answer we had (or assume "in range") instead of a false alarm.
            local restricted = aurasSecret or (ns.AurasRestricted and ns.AurasRestricted())
            if not GivesBuff(t.key) then
                inRange = true   -- no buff to check range with (Searing, Tremor...): keep it in color
            elseif restricted and not inRange then
                local known = lastKnown[t.key]
                if known == nil then known = true end
                inRange = known
            elseif not restricted then
                lastKnown[t.key] = inRange
            end
        end
        local combat = inCombat or (t.test and t.testCombat)

        if inRange then
            local c = ELEMENT_COLOR[t.element] or { 1, 1, 1 }
            b.icon:SetDesaturated(false)
            b.icon:SetVertexColor(1, 1, 1)
            b.border:SetColorTexture(c[1], c[2], c[3], 1)
            DrawAnts(b, size, now, false)
        else
            b.icon:SetDesaturated(true)
            b.icon:SetVertexColor(0.55, 0.55, 0.55)
            local ants = db.totemAnts == "always" or (db.totemAnts == "combat" and combat)
            if ants then
                b.border:SetColorTexture(0.45, 0, 0, 1)
            else
                b.border:SetColorTexture(0, 0, 0, 1)
            end
            DrawAnts(b, size, now, ants)
        end
        DrawPulse(b, t, size, now)
        b:Show()
end

-- Weapon enchants (Windfury Totem): the enchant info is cheap to ask for, so it's
-- checked on every redraw, and the weapon text is read again only when it changes
-- (an enchant appears, ends or is replaced)
local lastEnchant
local function CheckWeapons()
    local ok, hasMain, _, _, mainId, hasOff, _, _, offId = pcall(GetWeaponEnchantInfo)
    if not ok then return end
    local S = ns.IsSecret
    -- hidden from addons right now (combat): leave it to the once-a-second re-read
    if S(hasMain) or S(mainId) or S(hasOff) or S(offId) then return end
    local sig = tostring(hasMain) .. ":" .. tostring(mainId) .. ":" .. tostring(hasOff) .. ":" .. tostring(offId)
    if sig ~= lastEnchant then
        lastEnchant = sig
        pcall(ScanWeapons)
        wipe(auraCache)
    end
end

local tick = 0
events:SetScript("OnUpdate", function(_, elapsed)
    if not ns.db or not GetTotemInfo then return end
    tick = tick + elapsed
    if tick < 0.03 then return end
    tick = 0
    CheckWeapons()
    pcall(Update)
end)

-- weapon enchant text can change without a visible change above: re-read it now and then
C_Timer.NewTicker(1, function() if ns.db then pcall(ScanWeapons) end end)

---------------------------------------------------------------------------
-- /ecp totem
---------------------------------------------------------------------------
function ns.TotemCommand(rest)
    local db = ns.db
    local sub, arg = (rest or ""):match("^(%S*)%s*(.-)$")
    sub = (sub or ""):lower()

    if sub == "add" and arg ~= "" then
        db.totemWatch[TotemKey(arg)] = true
        ns.Print("watching " .. TotemKey(arg))
    elseif sub == "remove" and arg ~= "" then
        local key = TotemKey(arg):lower()
        for k in pairs(db.totemWatch) do
            if k:lower() == key then db.totemWatch[k] = false end
        end
        ns.Print("stopped watching " .. TotemKey(arg))
    elseif sub == "list" then
        local names = {}
        for k, on in pairs(db.totemWatch) do if on then names[#names + 1] = k end end
        table.sort(names)
        ns.Print("watching: " .. (#names > 0 and table.concat(names, ", ") or "nothing") ..
            (db.totemAll and "  (showing ALL totems is on)" or ""))
    elseif sub == "all" then
        db.totemAll = not db.totemAll
        ns.Print(db.totemAll and "showing every totem" or "showing only watched totems")
    elseif sub == "others" then
        db.totemOthers = not db.totemOthers
        ns.Print("other Shamans' totems " .. (db.totemOthers and "shown" or "hidden"))
    elseif sub == "from" and FROM_LABEL[arg:lower()] then
        db.totemFrom = arg:lower()
        ns.Print("other Shamans' totems from " .. FROM_LABEL[db.totemFrom])
    elseif sub == "raid" then
        db.totemFrom = db.totemFrom == "raid" and "group" or "raid"
        ns.Print("other Shamans' totems from " .. FROM_LABEL[db.totemFrom])
    elseif sub == "big" and tonumber(arg) then
        db.totemMine = math.min(96, math.max(20, tonumber(arg)))
        ns.Print("your totem icons: " .. db.totemMine)
    elseif sub == "small" and tonumber(arg) then
        db.totemOther = math.min(96, math.max(16, tonumber(arg)))
        ns.Print("other Shamans' totem icons: " .. db.totemOther)
    elseif sub == "ants" and (arg == "combat" or arg == "always" or arg == "off") then
        db.totemAnts = arg
        ns.Print("red running border: " .. arg)
    elseif sub == "mineall" then
        db.totemMineAll = not db.totemMineAll
        ns.Print(db.totemMineAll and "showing all of your own totems" or "your own totems follow the watch list too")
    elseif sub == "tremor" then
        local n = tonumber(arg)
        if n then
            db.tremorInterval = math.min(10, math.max(1, n))
            ns.Print("Tremor Totem pulses every " .. db.tremorInterval .. " s")
        else
            db.tremorPulse = not db.tremorPulse
            ns.Print("Tremor pulse display " .. (db.tremorPulse and "ON" or "OFF"))
        end
    elseif sub == "calls" then
        if ns.TotemCallSetup then ns.TotemCallSetup() end
        return
    elseif sub == "debug" then
        if ns.TotemBarDebug then ns.TotemBarDebug() end
        return
    elseif sub == "seen" then
        ns.Print(string.format("combat log events received: %d%s", logEvents,
            CombatLogGetCurrentEventInfo and "" or " (the game gives no combat log to addons)"))
        ns.Print(string.format("you're %s; other Shamans' totems: %s, from %s",
            IsInRaid() and "in a raid" or (IsInGroup() and "in a party" or "solo"),
            db.totemOthers and "shown" or "hidden", FROM_LABEL[db.totemFrom or "group"]))
        if #seenLog == 0 then
            print("  no other Shaman's totem seen yet")
        else
            for _, line in ipairs(seenLog) do print("  " .. line) end
        end
        print("  (only watched totems show, and not ones you have down yourself)")
        -- what the buff check sees, for each watched totem
        ScanAuras()
        pcall(ScanWeapons)
        wipe(auraCache)
        for key, on in pairs(db.totemWatch) do
            if on then
                local _, f = TotemBuffFound(key)
                local onWeapon = weaponText ~= "" and weaponText:find(key:lower() .. " totem", 1, true) ~= nil
                print(string.format("  %s: buff %s%s", key, f and "|cff55ff55found|r" or "|cffff5555not found|r",
                    onWeapon and " (on your weapon)" or ""))
            end
        end
        if aurasSecret then
            print("  (the game is hiding buff names right now)")
        else
            print("  your buffs: " .. (#auraNames > 0 and table.concat(auraNames, ", ") or "none"))
        end
        local w = weaponText:gsub("\n", " | ")
        print("  weapon text: " .. (w ~= "" and w:sub(1, 200) or "none"))
        return
    elseif sub == "bar" then
        db.totemBar = not db.totemBar
        ns.Print("Track Totems " .. (db.totemBar and "ON" or "OFF"))
    else
        ns.Print("Track Totems commands:")
        print("  /ecp totem add <totem>  /ecp totem remove <totem>  /ecp totem list")
        print("     e.g. /ecp totem add Mana Spring")
        print("  /ecp totem all  - show every totem, not just watched ones")
        print("  /ecp totem others  - show/hide other Shamans' totems")
        print("  /ecp totem from group | raid  - other Shamans' totems from your group of five,")
        print("     or the whole raid (not in a group: only your own totems show)")
        print("  /ecp totem big <size>  /ecp totem small <size>  - your / their icon size")
        print("  /ecp totem ants combat | always | off  - red running border when you're out of range")
        print("  /ecp totem mineall  - always show all your own totems (on), or only watched ones")
        print("  /ecp totem tremor [seconds]  - Tremor pulse display on/off, or set the pulse time")
        print("  /ecp totem bar  - turn Track Totems on/off")
        print("  /ecp totem debug  - why a totem bar click does nothing")
        print("  /ecp totem seen  - the other Shamans' totems the addon has seen dropped")
        print("  /ecp totem calls  - choose the totems Call of the Elements / Ancestors / Spirits drop")
        return
    end
    Update()
end
