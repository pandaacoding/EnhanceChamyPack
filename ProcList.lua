-- Enhance Chamy Pack: dynamic proc list
-- Finds procs on its own, then lets you switch each one on, pick its sound and style
-- (Settings > Procs / On-Use > All):
--   * talents and passive abilities whose text describes a chance / "when you" effect
--   * buffs from the gear you wear (found by Gear.lua's gear scan)
-- Procs you switch on show as icons / text like Clearcasting and Flurry do (Procs.lua
-- draws them; in combat the game draws the icons itself).

local ADDON_NAME, ns = ...

local D = ns.DEFAULTS
D.procs   = {}   -- [buff name] = { on = bool, style = "text"|"icon"|"both", sound = key }
D.procIds = {}   -- [buff name] = { spell IDs seen on you out of combat }

local IsSecret = ns.IsSecret
local UNKNOWN_ICON = 134400

-- Clearcasting and Flurry are watched by Maelstrom.lua (their settings are ccAlert /
-- ccStyle / ccSound and fl...), but listed here with the rest. Maelstrom has its own tab.
local BUILTIN = {
    ["Clearcasting"] = { on = "ccAlert", style = "ccStyle", sound = "ccSound", soundChannel = "ccSoundChannel", soundLoud = "ccSoundLoud", key = "cc" },
    ["Flurry"]       = { on = "flAlert", style = "flStyle", sound = "flSound", soundChannel = "flSoundChannel", soundLoud = "flSoundLoud", key = "fl" },
}
local SKIP = { ["Maelstrom Weapon"] = true }

-- Buff IDs on Forever (from ForeverAuras' SpellNameData) for procs whose names the
-- game may not resolve by itself
local NAME_IDS = {
    ["Holy Strength"]         = { 20007 },
    ["Blackhand's Breadth"]   = { 1318944, 1318945 },
    ["Elemental Devastation"] = { 30160, 30165, 29177, 29178 },
    ["Unleashed Rage"]        = { 30802, 30803, 30804, 30805, 30806, 30807, 30808, 30809, 30810, 30811 },
    ["Berserking"]            = { 20554, 23505, 24378, 1286304 },
    ["Fury of Forgewright"]   = { 15494, 1301046 },
}
-- Talents whose buff has another name
local TALENT_BUFF = {
    ["Elemental Focus"]    = "Clearcasting",
    ["Shamanistic Focus"]  = "Focused",
    ["Eye of the Storm"]   = "Focused Casting",
}
-- Talents that give you a buff when they trigger: always listed once you have a point
-- in them, whatever their text says (e.g. "Your offensive spell crits will increase...")
local PROC_TALENTS = {
    ["Elemental Devastation"] = true, ["Flurry"] = true, ["Unleashed Rage"] = true,
    ["Elemental Focus"] = true, ["Shamanistic Focus"] = true, ["Eye of the Storm"] = true,
    ["Natural Perfection"] = true,
}
-- Enhancement procs always listed (the game doesn't always report these talents).
-- Every other proc is listed only when the game says you have it: a talent with
-- points, a passive in your spellbook, or an effect on your gear.
local SPEC_PROCS = {
    enhance = { "Flurry", "Elemental Devastation" },
}

-- A passive is a proc when its text says what triggers it; plain stat passives
-- ("chance to dodge", "increases your chance to hit") are left out
local TRIGGERS = { "when you", "whenever", "after you", "after landing", "after being", "your next",
                   "crits will", "critical strikes will", "critical strike will", "crit will",
                   "each time", "chance on hit", "chance on melee", "chance when", "chance after",
                   "chance that your", "gives you a %d+%% chance to", "have a %d+%% chance to" }
local NOT_PROC = { "chance to block", "chance to dodge", "chance to parry", "increases your chance",
                   "improves your chance", "chance to hit", "chance to critically" }

local list, byName = {}, {}
local dirty, scanned = true, false
ns.procActive = {}

local function Desc(id)
    if not (C_Spell and C_Spell.GetSpellDescription) then return nil end
    local ok, t = pcall(C_Spell.GetSpellDescription, id)
    if ok and type(t) == "string" and not IsSecret(t) then return t end
    return nil
end

-- A talent is a proc when its text says "chance to" (or another trigger) and it gives
-- something for a while ("for 10 sec", "your next"). Plain stat talents ("Increases
-- your chance to hit by 3%") have no duration and are left out.
local function LooksLikeProc(text)
    if not text then return false end
    local l = text:lower()
    local trig = l:find("chance to", 1, true) ~= nil
    if not trig then
        for _, w in ipairs(TRIGGERS) do
            if l:find(w) then trig = true break end
        end
    end
    if not trig then return false end
    if l:find("for %d+%.?%d* sec") or l:find("your next") then return true end
    for _, x in ipairs(NOT_PROC) do
        if l:find(x, 1, true) and not l:find("when") and not l:find("after") then return false end
    end
    return true
end

local function SpellIdByName(name)
    if C_Spell and C_Spell.GetSpellInfo then
        local ok, info = pcall(C_Spell.GetSpellInfo, name)
        if ok and type(info) == "table" and not IsSecret(info.spellID) then return info.spellID, info.iconID end
    end
    return nil
end

local function Texture(id)
    if not id then return nil end
    local ok, t
    if C_Spell and C_Spell.GetSpellTexture then ok, t = pcall(C_Spell.GetSpellTexture, id) end
    if ok and t and not IsSecret(t) then return t end
    return nil
end

local function Add(name, id, source, note, slot)
    if not name or IsSecret(name) then return end
    name = TALENT_BUFF[name] or name
    if SKIP[name] then return end
    local e = byName[name]
    if not e then
        e = { name = name, ids = {}, source = source, note = note, builtin = BUILTIN[name] }
        byName[name] = e
        list[#list + 1] = e
    end
    if source == "gear" or source == "use" then e.source, e.note, e.slot = source, note or e.note, slot or e.slot end
    local function AddId(i)
        if not i then return end
        for _, v in ipairs(e.ids) do if v == i then return end end
        e.ids[#e.ids + 1] = i
    end
    AddId(id)
    local learned = ns.db.procIds[name]
    if learned then for _, i in ipairs(learned) do AddId(i) end end
    if NAME_IDS[name] then for _, i in ipairs(NAME_IDS[name]) do AddId(i) end end
    if e.builtin and ns.PROC_IDS then for _, i in ipairs(ns.PROC_IDS[e.builtin.key] or {}) do AddId(i) end end
    AddId((SpellIdByName(name)))
    for _, i in ipairs(e.ids) do
        if e.icon then break end
        e.icon = Texture(i)
    end
    if not e.icon and e.slot then
        local ok, t = pcall(GetInventoryItemTexture, "player", e.slot)
        if ok and t and not IsSecret(t) then e.icon = t end
    end
end

---------------------------------------------------------------------------
-- Finding candidates (out of combat)
---------------------------------------------------------------------------
local function ScanPassives()
    if C_SpellBook and C_SpellBook.GetNumSpellBookSkillLines and C_SpellBook.GetSpellBookItemInfo then
        local bank = (Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player) or 0
        for line = 1, C_SpellBook.GetNumSpellBookSkillLines() do
            local info = C_SpellBook.GetSpellBookSkillLineInfo(line)
            if info and not info.shouldHide and not info.offSpecID and line > 1 then
                for i = info.itemIndexOffset + 1, info.itemIndexOffset + info.numSpellBookItems do
                    local it = C_SpellBook.GetSpellBookItemInfo(i, bank)
                    if it and it.spellID and it.isPassive and not it.isOffSpec and it.name
                        and not IsSecret(it.name) and (PROC_TALENTS[it.name] or LooksLikeProc(Desc(it.spellID))) then
                        Add(it.name, it.spellID, "talent")
                    end
                end
            end
        end
    elseif GetNumSpellTabs and GetSpellTabInfo and GetSpellBookItemInfo then
        local book = BOOKTYPE_SPELL or "spell"
        for tab = 1, GetNumSpellTabs() do
            local _, _, offset, num = GetSpellTabInfo(tab)
            for i = offset + 1, (tab > 1) and (offset + num) or offset do
                local kind, id = GetSpellBookItemInfo(i, book)
                if kind == "SPELL" and id and IsPassiveSpell and IsPassiveSpell(i, book) then
                    local name = GetSpellInfo(id)
                    if name and (PROC_TALENTS[name] or LooksLikeProc(Desc(id))) then Add(name, id, "talent") end
                end
            end
        end
    end
end

-- Talents you have points in (passive talents may not be in the spellbook)
local function ScanTalents()
    if not (GetNumTalentTabs and GetNumTalents and GetTalentInfo) then return end
    for tab = 1, GetNumTalentTabs() do
        for i = 1, GetNumTalents(tab) do
            local ok, name, _, _, _, rank = pcall(GetTalentInfo, tab, i)
            if ok and type(name) == "string" and not IsSecret(name) and type(rank) == "number"
                and not IsSecret(rank) and rank > 0 then
                local id = SpellIdByName(name)
                if PROC_TALENTS[name] or (id and LooksLikeProc(Desc(id))) then Add(name, nil, "talent") end
            end
        end
    end
end

local function ScanGearBuffs()
    local ok, gear = pcall(ns.GearScan)
    if not ok or type(gear) ~= "table" then gear = {} end
    for _, e in ipairs(gear) do
        -- on-use effects ("Use:" trinkets) are listed apart from procs
        if e.buff and type(e.buff) == "string" then
            Add(e.buff, e.buffId, e.kind == "use" and "use" or "gear", e.item, e.slot)
        end
    end
end

-- Buffs you have right now: their real spell IDs, for the names we are watching
local function LearnIds()
    if not (C_UnitAuras and C_UnitAuras.GetAuraDataByIndex) then return end
    for i = 1, 60 do
        local ok, a = pcall(C_UnitAuras.GetAuraDataByIndex, "player", i, "HELPFUL")
        if not ok or not a or IsSecret(a) then break end
        local name, id = a.name, a.spellId
        local e = name and not IsSecret(name) and byName[name]
        if e and id and not IsSecret(id) then
            local known = false
            for _, v in ipairs(e.ids) do if v == id then known = true end end
            if not known then
                e.ids[#e.ids + 1] = id
                local t = ns.db.procIds[name] or {}
                t[#t + 1] = id
                ns.db.procIds[name] = t
            end
            e.icon = Texture(id) or e.icon
        end
    end
end

local function Rescan()
    if not ns.db or InCombatLockdown() then return false end
    wipe(list) wipe(byName)
    -- Shaman proc talents are always listed: the game doesn't always say which talents
    -- you have (passives may be missing from the spellbook and the talent list)
    Add("Clearcasting", nil, "talent")
    local _, class = UnitClass("player")
    if class == "SHAMAN" then
        for _, name in ipairs(SPEC_PROCS[ns.Spec and ns.Spec() or "enhance"] or {}) do Add(name, nil, "talent") end
    end
    pcall(ScanPassives)
    pcall(ScanTalents)
    pcall(ScanGearBuffs)
    -- procs switched on earlier that no longer show up (talent respec, gear swap) stay listed
    for name, s in pairs(ns.db.procs) do
        if s.on and not byName[name] then Add(name, nil, "saved") end
    end
    pcall(LearnIds)
    -- talents, then gear procs, then on-use items
    local ORDER = { gear = 2, use = 3 }
    table.sort(list, function(a, b)
        local oa, ob = ORDER[a.source] or 1, ORDER[b.source] or 1
        if oa ~= ob then return oa < ob end
        return a.name < b.name
    end)
    dirty, scanned = false, true
    return true
end

---------------------------------------------------------------------------
-- What the rest of the addon uses
---------------------------------------------------------------------------
function ns.ProcSettings(name)
    local b = BUILTIN[name]
    if b then
        -- Clearcasting / Flurry: the same settings Maelstrom.lua reads
        return setmetatable({}, {
            __index = function(_, k) return b[k] and ns.db[b[k]] end,
            __newindex = function(_, k, v) if b[k] then ns.db[b[k]] = v end end,
        })
    end
    local t = ns.db.procs
    local s = t[name]
    if not s then
        s = { on = false, style = "icon", sound = "none" }
        t[name] = s
    end
    return s
end

function ns.ProcCandidates()
    if dirty or not scanned then Rescan() end
    return list
end
function ns.ProcRescan() dirty = true return Rescan() end

-- /ecp procs debug: what the game tells us about talents (to find why one is missing)
function ns.ProcDebug()
    local P = ns.Print
    P(string.format("procs: talent API: tabs=%s talents=%s info=%s  spellbook API=%s",
        tostring(GetNumTalentTabs ~= nil), tostring(GetNumTalents ~= nil), tostring(GetTalentInfo ~= nil),
        tostring(C_SpellBook and C_SpellBook.GetNumSpellBookSkillLines ~= nil)))
    if GetNumTalentTabs and GetNumTalents and GetTalentInfo then
        local okT, tabs = pcall(GetNumTalentTabs)
        P("  talent tabs: " .. tostring(okT and tabs))
        local have = {}
        for tab = 1, (okT and tonumber(tabs)) or 0 do
            local okN, num = pcall(GetNumTalents, tab)
            for i = 1, (okN and tonumber(num)) or 0 do
                local ok, name, _, _, _, rank = pcall(GetTalentInfo, tab, i)
                if ok and type(name) == "string" and type(rank) == "number" and rank > 0 then
                    have[#have + 1] = name .. " " .. rank
                end
            end
        end
        P("  talents with points: " .. (#have > 0 and table.concat(have, ", ") or "none found"))
    end
    local id = SpellIdByName("Elemental Devastation")
    P("  Elemental Devastation: spell ID by name=" .. tostring(id) .. "  text=" .. tostring(id and Desc(id)))
    local names = {}
    for _, e in ipairs(list) do names[#names + 1] = e.name .. " (" .. tostring(e.source) .. ")" end
    P("  listed: " .. (#names > 0 and table.concat(names, ", ") or "nothing"))
    -- gear effects: which item, and the spell IDs watched for its buff
    for _, e in ipairs(list) do
        if e.source == "gear" or e.source == "use" then
            local ids = {}
            for _, i in ipairs(e.ids) do ids[#ids + 1] = tostring(i) end
            P(string.format("  %s from %s (slot %s): IDs %s", e.name, tostring(e.note), tostring(e.slot),
                #ids > 0 and table.concat(ids, ", ") or "none"))
        end
    end
end

-- Switched-on procs that have a spell ID (so they can be watched)
function ns.ProcExtras()
    if not ns.db then return {} end
    if not scanned then Rescan() end
    local out = {}
    for _, e in ipairs(list) do
        local s = not e.builtin and ns.db.procs[e.name]
        if s and s.on and #e.ids > 0 then
            out[#out + 1] = { key = "x:" .. e.name, name = e.name, ids = e.ids, icon = e.icon or UNKNOWN_ICON,
                              style = s.style or "icon", sound = s.sound or "none", soundChannel = s.soundChannel, soundLoud = s.soundLoud, extra = true }
        end
    end
    return out
end

---------------------------------------------------------------------------
-- Watching the ones that are on
---------------------------------------------------------------------------
-- A proc buff runs out; a buff with no timer is a talent's or rune's own passive aura
-- (it shares the name), not the proc
local function IsPassive(a)
    if IsSecret(a) or type(a) ~= "table" then return false end
    local ok, d, e = pcall(function() return a.duration, a.expirationTime end)
    if not ok or IsSecret(d) or IsSecret(e) then return false end
    return (d == nil or d == 0) and (e == nil or e == 0)
end

local function ById(ids)
    if not (C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID) then return false end
    for _, id in ipairs(ids) do
        local ok, a = pcall(C_UnitAuras.GetPlayerAuraBySpellID, id)
        if ok and (IsSecret(a) or a) and not IsPassive(a) then return true end
    end
    return false
end

local wasOn = {}
local function Poll()
    local db = ns.db
    local now = {}
    for _, p in ipairs(ns.ProcExtras()) do
        local on = ns.testMode or ById(p.ids)
        if not on and not (ns.AurasRestricted and ns.AurasRestricted()) and C_UnitAuras
            and C_UnitAuras.GetAuraDataBySpellName then
            local ok, a = pcall(C_UnitAuras.GetAuraDataBySpellName, "player", p.name, "HELPFUL")
            on = ok and a and not IsSecret(a) and not IsPassive(a) and true or false
        end
        now[p.key] = on and true or false
        if on and not wasOn[p.key] and not ns.testMode then ns.PlaySetting(p, "sound") end
    end
    wasOn = now
    ns.procActive = now
end

-- Scan again soon, then show the new list if the settings window is open
local function RescanSoon(delay)
    C_Timer.After(delay, function()
        if dirty and not InCombatLockdown() and Rescan() and ns.OptionsRefresh then ns.OptionsRefresh() end
    end)
end

-- another profile or spec: its own procs
ns.OnProfileChanged(function()
    dirty = true
    RescanSoon(0.5)
end)

local ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_LOGIN", "SPELLS_CHANGED", "PLAYER_TALENT_UPDATE", "CHARACTER_POINTS_CHANGED", "PLAYER_EQUIPMENT_CHANGED",
                     "ACTIVE_TALENT_GROUP_CHANGED", "RUNE_UPDATED", "PLAYER_REGEN_ENABLED" }) do
    pcall(ev.RegisterEvent, ev, e)
end
ev:RegisterUnitEvent("UNIT_AURA", "player")
-- your own gear only: other group members' inventory changes don't matter here
pcall(ev.RegisterUnitEvent, ev, "UNIT_INVENTORY_CHANGED", "player")
local learnAt = 0
ev:SetScript("OnEvent", function(_, event)
    if not ns.db then return end
    if event == "UNIT_AURA" then
        -- learn real buff IDs while you can read them (throttled)
        if not InCombatLockdown() and scanned and GetTime() > learnAt then
            learnAt = GetTime() + 1
            pcall(LearnIds)
        end
        return
    end
    -- after a fight: rescan only if something changed during it
    if event ~= "PLAYER_REGEN_ENABLED" then dirty = true end
    if not dirty then return end
    if event == "PLAYER_LOGIN" then
        RescanSoon(3)   -- item data needs a moment
    elseif not InCombatLockdown() then
        RescanSoon(1)
    end
end)

local tick = 0
ev:SetScript("OnUpdate", function(_, elapsed)
    if not ns.db then return end
    tick = tick + elapsed
    if tick < 0.2 then return end
    tick = 0
    pcall(Poll)
end)
