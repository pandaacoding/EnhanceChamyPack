-- Enhance Chamy Pack: Totem tracker
-- Shows an icon for each totem you care about (Windfury, Grace of Air, Strength of Earth...).
--  * You have the totem's buff  -> icon lit up, with a clock sweep + time left on the totem
--  * You DON'T have the buff    -> icon greyed out; in combat a red light runs around the border
--  * Your own totems are shown bigger; other Shamans in your group are shown smaller with their name
-- Slash: /ecp totem

local ADDON_NAME, ns = ...

local D = ns.DEFAULTS
D.totemPoint  = { "CENTER", "CENTER", -200, 60 }
D.totemBar    = true
D.totemWatch  = { ["Windfury"] = true, ["Grace of Air"] = true, ["Strength of Earth"] = true, ["Mana Spring"] = true }
D.totemAll    = false     -- true = show every totem, not just the watch list
D.totemOthers = true      -- show other Shamans' totems
D.totemMineAll = true     -- always show ALL of your own totems (e.g. Searing), watch list or not
D.totemRaid   = false     -- false = only your party (totems only buff your party)
D.totemMine   = 56        -- icon size for your totems
D.totemOther  = 36        -- icon size for other Shamans' totems
D.totemFromBuffs = true   -- also show watched totems you're getting the buff from (any Shaman)
D.totemAnts   = "combat"  -- red running border: "combat", "always" or "off"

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
        d = { ids = {}, names = { name, key .. " Totem" }, extraIds = {}, idSet = {},
              nameSet = { [name] = true, [key .. " Totem"] = true }, dbKey = "cdm_" .. key }
        buffDefs[key] = d
    end
    return d
end

-- returns aura, found (aura may be hidden/"secret" in combat; test "found" only)
local function FindTotemAura(key)
    if ns.FindBuff then
        local ok, a, found = pcall(ns.FindBuff, BuffDef(key))
        if ok and found then return a, true end
    end
    if weaponText ~= "" and weaponText:find(key:lower() .. " totem", 1, true) then return nil, true end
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

local function AddOtherTotem(guid, ownerGUID, ownerName, totemName, spellID)
    local key = TotemKey(totemName)
    local element = ELEMENT[key]
    for g, o in pairs(others) do
        if o.ownerGUID == ownerGUID and ((element and o.element == element) or o.key == key) then
            others[g] = nil
        end
    end
    others[guid] = {
        ownerGUID = ownerGUID,
        owner = (ownerName or "?"):match("^[^-]+"),
        key = key,
        element = element or 5,
        start = GetTime(),
        duration = DURATION[key] or 120,
        icon = SpellIcon(spellID),
    }
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("UNIT_AURA")
events:RegisterEvent("UNIT_INVENTORY_CHANGED")
events:RegisterEvent("GROUP_ROSTER_UPDATE")
if CombatLogGetCurrentEventInfo then
    pcall(events.RegisterEvent, events, "COMBAT_LOG_EVENT_UNFILTERED")
end

local AFF_PARTY, AFF_RAID = 0x2, 0x4

events:SetScript("OnEvent", function(_, event, unit)
    if event == "PLAYER_LOGIN" then
        playerGUID = UnitGUID("player")
        ScanAuras()
        pcall(ScanWeapons)
    elseif event == "UNIT_AURA" then
        if unit == "player" then ScanAuras() end
    elseif event == "UNIT_INVENTORY_CHANGED" then
        if unit == "player" then pcall(ScanWeapons) end
    elseif event == "GROUP_ROSTER_UPDATE" then
        if not IsInGroup() then wipe(others) end
    elseif event == "COMBAT_LOG_EVENT_UNFILTERED" then
        local _, sub, _, srcGUID, srcName, srcFlags, _, destGUID, destName, _, _, spellID = CombatLogGetCurrentEventInfo()
        if sub == "SPELL_SUMMON" then
            if srcGUID == playerGUID or not destName or not destName:find("Totem") then return end
            local db = ns.db
            if not db then return end
            local inParty = bit.band(srcFlags or 0, AFF_PARTY) ~= 0
            local inRaid = bit.band(srcFlags or 0, AFF_RAID) ~= 0
            if inParty or (db.totemRaid and inRaid) then
                AddOtherTotem(destGUID, srcGUID, srcName, destName, spellID)
            end
        elseif sub == "UNIT_DIED" or sub == "UNIT_DESTROYED" or sub == "SPELL_INSTAKILL" then
            others[destGUID] = nil
        end
    end
end)

---------------------------------------------------------------------------
-- Icons
---------------------------------------------------------------------------
local bar = CreateFrame("Frame", "EnhanceChamyPackTotemFrame", UIParent)
bar:SetSize(200, 60)
bar:SetFrameStrata("MEDIUM")
ns.MakeMovable(bar, "totemPoint", "Totems", "totems")
bar.title = bar:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
bar.title:SetPoint("BOTTOMLEFT", bar, "TOPLEFT", 0, 6)
bar.title:SetText("TOTEMS")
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
    list[#list + 1] = { owner = "Thrall", key = "Mana Spring", element = 3, start = testStart, duration = 60,
        icon = "Interface\\Icons\\Spell_Nature_ManaRegenTotem", test = true, testIn = true }
end

---------------------------------------------------------------------------
-- Update
---------------------------------------------------------------------------
local list = {}

local function SortTotems(a, b)
    if (a.mine and true or false) ~= (b.mine and true or false) then return a.mine and true or false end
    if a.element ~= b.element then return a.element < b.element end
    return (a.owner or "") < (b.owner or "")
end

local buffSeen, iconCache = {}, {}

local function Update()
    local db = ns.db
    if not db.totemBar or not ns.Allowed("totems") then bar:Hide() return end
    local now = GetTime()
    wipe(list)

    if ns.testMode then
        TestTotems(list, now)
    else
        testStart = nil
        local you = UnitName("player")
        for slot = 1, 4 do
            local have, name, start, duration, icon = GetTotemInfo(slot)
            if have and name and name ~= "" and start and start > 0 then
                local key = TotemKey(name)
                if db.totemMineAll or IsWatched(key) then
                    list[#list + 1] = { mine = true, owner = you, key = key, element = slot,
                        start = start, duration = duration, icon = icon }
                end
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
                    local a, found = FindTotemAura(key)
                    if found then
                        buffSeen[key] = now
                        local icon = iconCache[key]
                        if not ns.IsSecret(a) and type(a) == "table" then
                            local ok, ic = pcall(function() return a.icon end)
                            if ok and ic and not ns.IsSecret(ic) then icon = ic iconCache[key] = ic end
                        end
                        list[#list + 1] = { buff = true, owner = "", key = key, element = ELEMENT[key] or 5,
                            icon = icon, inRange = true }
                    elseif buffSeen[key] and now - buffSeen[key] < 15 then
                        -- just lost it: gray it out (unless the game is hiding buffs right now)
                        list[#list + 1] = { buff = true, owner = "", key = key, element = ELEMENT[key] or 5,
                            icon = iconCache[key], inRange = restricted and true or false }
                    end
                end
            end
        end
    end
    table.sort(list, SortTotems)

    local inCombat = UnitAffectingCombat("player")
    local x, height = 0, 0
    for i, t in ipairs(list) do
        local b = GetIcon(i)
        local size = t.mine and db.totemMine or db.totemOther
        b:SetSize(size, size)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", bar, "TOPLEFT", x, 0)
        x = x + size + 10
        height = math.max(height, size + (t.mine and 0 or 14))

        b.icon:SetTexture(t.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
        b.timer:SetFont(STANDARD_TEXT_FONT, math.floor(size * 0.38), "OUTLINE")
        b.owner:SetText(t.mine and "" or t.owner)

        local remaining = t.buff and 0 or math.max(0, t.start + t.duration - now)
        if t.buff then
            b.timer:SetText("")
        elseif remaining >= 60 then
            b.timer:SetText(string.format("%d:%02d", math.floor(remaining / 60), math.floor(remaining % 60)))
        else
            b.timer:SetText(string.format("%d", math.ceil(remaining)))
        end
        if remaining <= 10 then b.timer:SetTextColor(1, 0.3, 0.3) else b.timer:SetTextColor(1, 1, 1) end
        if t.buff then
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
            -- In combat Forever can hide buffs from addons. If we can't see the buff,
            -- keep the last answer we had (or assume "in range") instead of a false alarm.
            local restricted = aurasSecret or (ns.AurasRestricted and ns.AurasRestricted())
            if restricted and not inRange then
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
        b:Show()
    end
    for i = #list + 1, #icons do icons[i]:Hide() end

    bar:SetSize(math.max(120, x - 10), math.max(40, height))
    bar:SetShown(#list > 0 or not db.locked)
    bar.title:SetShown(db.locked and #list > 0)
end

local tick = 0
events:SetScript("OnUpdate", function(_, elapsed)
    if not ns.db or not GetTotemInfo then return end
    tick = tick + elapsed
    if tick < 0.03 then return end
    tick = 0
    pcall(Update)
end)

-- weapon enchant text can change without an inventory event (totem refresh)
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
    elseif sub == "raid" then
        db.totemRaid = not db.totemRaid
        ns.Print(db.totemRaid and "showing totems from the whole raid" or "showing totems from your party only")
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
    elseif sub == "bar" then
        db.totemBar = not db.totemBar
        ns.Print("totem tracker " .. (db.totemBar and "ON" or "OFF"))
    else
        ns.Print("totem tracker commands:")
        print("  /ecp totem add <totem>  /ecp totem remove <totem>  /ecp totem list")
        print("     e.g. /ecp totem add Mana Spring")
        print("  /ecp totem all  - show every totem, not just watched ones")
        print("  /ecp totem others  - show/hide other Shamans' totems")
        print("  /ecp totem raid  - include the whole raid, not just your party")
        print("  /ecp totem big <size>  /ecp totem small <size>  - your / their icon size")
        print("  /ecp totem ants combat | always | off  - red running border when you're out of range")
        print("  /ecp totem mineall  - always show all your own totems (on), or only watched ones")
        print("  /ecp totem bar  - turn the tracker on/off")
        return
    end
    Update()
end
