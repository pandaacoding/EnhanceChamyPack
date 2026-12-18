-- Enhance Chamy Pack: Maelstrom Weapon bar + Clearcasting alert
--
-- How this works on WoW: Forever:
--  * Out of combat, the buff is read normally.
--  * In combat, Forever hides these buffs from addons. Blizzard's own Cooldown Manager
--    still sees them, so if Maelstrom Weapon is in the Cooldown Manager's Tracked Buffs,
--    we read the buff from its icon. The stack count may still be hidden ("secret"), so
--    it's only ever handed to StatusBars, which the game fills for us.
--  * "Full stacks" is also checked by asking whether Lightning Bolt is free and instant,
--    which gives a plain yes/no even in combat.

local ADDON_NAME, ns = ...

local D = ns.DEFAULTS
D.mwPoint     = { "CENTER", "CENTER", 0, -104 }
D.mwEnabled   = true
D.mwAlertAt   = 5          -- alert / sound when you reach this many stacks (1-5)
D.mwWidth     = 260
D.mwHeight    = 16
D.mwSound     = "none"     -- sound at full stacks
D.mwSplash    = true       -- "MAELSTROM READY" alert at full stacks
D.mwHideEmpty = true       -- hide out of combat when you have no stacks
D.ccAlert     = true       -- "CLEARCASTING" alert (Elemental Focus)
D.ccSound     = "none"

local MAX = 5   -- Maelstrom Weapon stacks on Forever

local IsSecret = function(v) return ns.IsSecret(v) end
local function Plain(v) if IsSecret(v) then return nil end return v end

local function Set(list)
    local s = {}
    for _, v in ipairs(list) do s[v] = true end
    return s
end

-- Buff definitions
local MW = {
    ids = { 408505, 344179, 53817, 187881 },        -- Forever, retail, Wrath, Legion
    names = { "Maelstrom Weapon" },
    extraIds = { 408498 },                            -- the talent, used by the Cooldown Manager
    dbKey = "mwCdmID",
    knownCdm = 200560,                                -- Maelstrom's Cooldown Manager entry on Forever
}
local CC = {
    ids = { 16246 },
    names = { "Clearcasting" },
    extraIds = {},
    dbKey = "ccCdmID",
}
for _, def in ipairs({ MW, CC }) do
    def.idSet = Set(def.ids)
    for _, id in ipairs(def.extraIds) do def.idSet[id] = true end
    def.nameSet = Set(def.names)
end

---------------------------------------------------------------------------
-- Finding a buff (normal API first, then the Cooldown Manager)
---------------------------------------------------------------------------
local function AurasRestricted()
    if C_Secrets and C_Secrets.ShouldAurasBeSecret then
        local ok, r = pcall(C_Secrets.ShouldAurasBeSecret)
        if ok and not IsSecret(r) and type(r) == "boolean" then return r end
    end
    return InCombatLockdown()
end
ns.AurasRestricted = AurasRestricted

local function ById(ids)
    if not (C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID) then return nil end
    for _, id in ipairs(ids) do
        local ok, a = pcall(C_UnitAuras.GetPlayerAuraBySpellID, id)
        if ok and (IsSecret(a) or a) then return a, true end
    end
    return nil, false
end

local function ByName(names)
    if C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName then
        for _, n in ipairs(names) do
            local ok, a = pcall(C_UnitAuras.GetAuraDataBySpellName, "player", n, "HELPFUL")
            if ok and (IsSecret(a) or a) then return a, true end
        end
    elseif UnitBuff then
        for i = 1, 40 do
            local name, _, count, _, duration, expirationTime = UnitBuff("player", i)
            if not name then break end
            for _, n in ipairs(names) do
                if name == n then return { applications = count, duration = duration, expirationTime = expirationTime }, true end
            end
        end
    end
    return nil, false
end

local VIEWERS = { "BuffIconCooldownViewer", "BuffBarCooldownViewer" }

local function ViewerFrames(viewer)
    local list, seen = {}, {}
    local pool = viewer.itemFramePool
    if pool and pool.EnumerateActive then
        for fr in pool:EnumerateActive() do
            list[#list + 1] = fr
            seen[fr] = true
        end
    end
    for _, fr in ipairs({ viewer:GetChildren() }) do
        local cid = fr.cooldownID
        if not seen[fr] and (IsSecret(cid) or cid) then list[#list + 1] = fr end
    end
    return list
end

local function EntryMatches(frame, def)
    local id = Plain(frame.cooldownID)
    if not id or not (C_CooldownViewer and C_CooldownViewer.GetCooldownViewerCooldownInfo) then return false end
    local ok, info = pcall(C_CooldownViewer.GetCooldownViewerCooldownInfo, id)
    if not ok or IsSecret(info) or type(info) ~= "table" then return false end
    local ids = { Plain(info.spellID), Plain(info.overrideSpellID), Plain(info.linkedSpellID) }
    if type(info.linkedSpellIDs) == "table" and not IsSecret(info.linkedSpellIDs) then
        for _, l in ipairs(info.linkedSpellIDs) do ids[#ids + 1] = Plain(l) end
    end
    for _, sid in pairs(ids) do
        if type(sid) == "number" then
            if def.idSet[sid] then return true end
            local n = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(sid)
            if n and not IsSecret(n) and def.nameSet[n] then return true end
        end
    end
    return false
end

local function FindCDMFrame(def, quick)
    local want = ns.db[def.dbKey] or def.knownCdm
    for _, vname in ipairs(VIEWERS) do
        local viewer = _G[vname]
        if viewer then
            for _, fr in ipairs(ViewerFrames(viewer)) do
                local id = Plain(fr.cooldownID)
                if id and ((want and id == want) or (not quick and EntryMatches(fr, def))) then
                    ns.db[def.dbKey] = id
                    return fr
                end
            end
        end
    end
end

local function ReadCDMFrame(fr)
    if fr.IsActive then
        local ok, act = pcall(fr.IsActive, fr)
        if ok and not IsSecret(act) and act == false then return nil, false end
    end
    local iid, unit = fr.auraInstanceID, fr.auraDataUnit
    if IsSecret(unit) or not unit then unit = "player" end
    if not IsSecret(iid) and iid and C_UnitAuras and C_UnitAuras.GetAuraDataByAuraInstanceID then
        local ok, a = pcall(C_UnitAuras.GetAuraDataByAuraInstanceID, unit, iid)
        if ok and (IsSecret(a) or a) then return a, true end
        if ok and not InCombatLockdown() then return nil, false end
    end
    if not InCombatLockdown() and not IsSecret(iid) and iid == nil then return nil, false end
    local a = fr.auraDataCached
    if IsSecret(a) then return a, true end
    if type(a) == "table" then
        -- the cache isn't cleared when the buff ends: ignore an expired one
        local ok, e = pcall(function() return a.expirationTime end)
        if ok and not IsSecret(e) and type(e) == "number" and e > 0 and e < GetTime() then return nil, false end
        return a, true
    end
    return nil, false
end

-- returns aura, found. The aura may be a "secret" table in combat: only use "found"
-- for yes/no tests, never the aura itself.
local function FindBuff(def)
    local a, found = ById(def.ids)
    if found then return a, true end
    if not AurasRestricted() then
        return ByName(def.names)
    end
    local ok, fr = pcall(FindCDMFrame, def, InCombatLockdown())
    if ok and fr then
        local ok2, a2, found2 = pcall(ReadCDMFrame, fr)
        if ok2 and found2 then return a2, true end
    end
    return nil, false
end
ns.FindBuff = FindBuff

---------------------------------------------------------------------------
-- Lightning Bolt check: free + instant means full Maelstrom
---------------------------------------------------------------------------
local LB_RANKS = { 403, 529, 548, 915, 943, 6041, 10391, 10392, 15207, 15208 }
local lbSpell

local function FindLightningBolt()
    if InCombatLockdown() then return end
    for i = #LB_RANKS, 1, -1 do
        local ok, known = pcall(IsPlayerSpell, LB_RANKS[i])
        if ok and known == true then lbSpell = LB_RANKS[i] return end
    end
    if C_Spell and C_Spell.GetSpellInfo then
        local ok, info = pcall(C_Spell.GetSpellInfo, "Lightning Bolt")
        if ok and type(info) == "table" and not IsSecret(info) and Plain(info.spellID) then lbSpell = info.spellID end
    end
end

-- true = free and instant, false = not, nil = can't tell
local function LightningBoltReady()
    if not lbSpell then return nil end
    local isOv = (C_SpellActivationOverlay and C_SpellActivationOverlay.IsSpellOverlayed) or IsSpellOverlayed
    if isOv then
        local ok, ov = pcall(isOv, lbSpell)
        if ok and ov == true then return true end
    end
    if not (C_Spell and C_Spell.GetSpellPowerCost and C_Spell.GetSpellInfo) then return nil end
    local ok, costs = pcall(C_Spell.GetSpellPowerCost, lbSpell)
    if not ok or IsSecret(costs) then return nil end
    if type(costs) == "table" then
        for _, c in ipairs(costs) do
            if IsSecret(c) or type(c) ~= "table" or IsSecret(c.cost) then return nil end
            if type(c.cost) == "number" and c.cost > 0 then return false end
        end
    elseif costs ~= nil then
        return nil
    end
    local okI, info = pcall(C_Spell.GetSpellInfo, lbSpell)
    if not okI or type(info) ~= "table" or IsSecret(info) then return nil end
    local ct = info.castTime
    if IsSecret(ct) or type(ct) ~= "number" then return nil end
    return ct == 0
end

---------------------------------------------------------------------------
-- Bar
---------------------------------------------------------------------------
local bar = CreateFrame("Frame", "EnhanceChamyPackMaelstrom", UIParent)
bar:SetSize(260, 16)
bar:SetFrameStrata("MEDIUM")
ns.MakeMovable(bar, "mwPoint", "Maelstrom", "mw")

bar.back = bar:CreateTexture(nil, "BACKGROUND", nil, 1)
bar.back:SetPoint("TOPLEFT", -2, 2)
bar.back:SetPoint("BOTTOMRIGHT", 2, -2)
bar.back:SetColorTexture(0, 0, 0, 0.7)

bar.count = bar:CreateFontString(nil, "OVERLAY")
bar.count:SetFont(STANDARD_TEXT_FONT, 14, "OUTLINE")
bar.count:SetPoint("LEFT", bar, "RIGHT", 8, 0)

bar.full = CreateFrame("StatusBar", nil, bar)
bar.full:SetPoint("TOPLEFT", -4, 4)
bar.full:SetPoint("BOTTOMRIGHT", 4, -4)
bar.full:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
bar.full:SetStatusBarColor(0.55, 0.85, 1, 0.55)
bar.full:SetFrameLevel(bar:GetFrameLevel())
bar.pulse = bar.full:CreateAnimationGroup()
bar.pulse:SetLooping("BOUNCE")
do
    local a = bar.pulse:CreateAnimation("Alpha")
    a:SetFromAlpha(1)
    a:SetToAlpha(0.25)
    a:SetDuration(0.35)
end
bar.pulse:Play()

local segments = {}

local function BuildSegments()
    local db = ns.db
    local max = MAX
    local gap = 3
    local w = (db.mwWidth - gap * (max - 1)) / max
    bar:SetSize(db.mwWidth, db.mwHeight)
    for i = 1, math.max(max, #segments) do
        local s = segments[i]
        if not s then
            s = CreateFrame("StatusBar", nil, bar)
            s:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
            s:SetStatusBarColor(0.45, 0.78, 1)
            s.bg = s:CreateTexture(nil, "BACKGROUND")
            s.bg:SetAllPoints()
            s.bg:SetColorTexture(0.08, 0.12, 0.18, 1)
            segments[i] = s
        end
        if i <= max then
            s:ClearAllPoints()
            s:SetSize(w, db.mwHeight)
            s:SetPoint("LEFT", bar, "LEFT", (i - 1) * (w + gap), 0)
            s:SetFrameLevel(bar:GetFrameLevel() + 2)
            s:SetMinMaxValues(i - 1, i)   -- segment i fills when stacks >= i
            s:Show()
        else
            s:Hide()
        end
    end
    bar.full:SetMinMaxValues(max - 0.5, max)
end

---------------------------------------------------------------------------
-- Update
---------------------------------------------------------------------------
local builtFor
local lastSeen, lastFull, lastCC = 0, false, false
local GRACE = 0.4   -- the Cooldown Manager briefly drops the buff while it refreshes

local function UpdateClearcasting()
    local db = ns.db
    local _, found = FindBuff(CC)
    local active = db.ccAlert and found or false
    if ns.testMode then active = db.ccAlert end
    if active and not lastCC then ns.PlayAlert(db.ccSound) end
    lastCC = active
    ns.ccActive = active
end

local function Update()
    local db = ns.db
    pcall(UpdateClearcasting)

    if not db.mwEnabled then
        bar:Hide()
        ns.mwActive, ns.mwFull, ns.mwSecret = false, false, false
        return
    end
    local key = db.mwWidth .. ":" .. db.mwHeight
    if builtFor ~= key then
        BuildSegments()
        builtFor = key
    end

    local now = GetTime()
    local stacks, aura, secret, has
    if ns.testMode then
        stacks = math.floor(now / 1.2) % (MAX + 1)
        has = stacks > 0
    else
        aura, has = FindBuff(MW)
        if has then
            lastSeen = now
        elseif InCombatLockdown() and ns.mwActive and now - lastSeen < GRACE then
            return   -- keep showing what we had for a moment
        end
        if has then
            local ok, n = pcall(function() return aura.applications end)
            stacks = ok and n or nil
            if not IsSecret(stacks) and (stacks == nil or stacks == 0) then stacks = 1 end
        else
            stacks = 0
        end
    end
    secret = IsSecret(stacks)

    -- Hand the count straight to the widgets (works even when it's hidden from us)
    for i = 1, MAX do pcall(segments[i].SetValue, segments[i], stacks) end
    pcall(bar.full.SetValue, bar.full, stacks)
    if secret then
        pcall(bar.count.SetText, bar.count, stacks)
    else
        bar.count:SetText(stacks > 0 and stacks or "")
    end

    -- Alert point reached? Plain count when we can read it. When the game hides it,
    -- the Lightning Bolt check answers "5 stacks"; other alert points use the bar trick.
    local alertAt = math.min(MAX, math.max(1, tonumber(db.mwAlertAt) or MAX))
    local full
    if not secret then
        full = stacks >= alertAt
    elseif has and alertAt == MAX then
        full = LightningBoltReady()
    elseif not has then
        full = false
    end
    ns.mwStacks = stacks
    ns.mwActive = has
    ns.mwFull = full == true
    ns.mwSecret = secret and full == nil    -- can't tell: the alert falls back to the bar trick
    if ns.mwFull and not lastFull then ns.PlayAlert(db.mwSound) end
    lastFull = ns.mwFull

    local show = ns.testMode or not db.locked or has or UnitAffectingCombat("player") or not db.mwHideEmpty
    bar:SetShown(show and ns.Allowed("mw"))
end

local driver = CreateFrame("Frame")
driver:RegisterEvent("PLAYER_LOGIN")
driver:RegisterEvent("SPELLS_CHANGED")
driver:RegisterEvent("PLAYER_REGEN_DISABLED")
local hinted = false
driver:SetScript("OnEvent", function(_, event)
    if not ns.db then return end
    if event == "PLAYER_REGEN_DISABLED" then
        -- One reminder per session if Maelstrom can't be seen in combat
        if hinted or not ns.db.mwEnabled then return end
        local ok, known = pcall(IsPlayerSpell, 408498)
        if ok and known == true then
            local okF, fr = pcall(FindCDMFrame, MW, true)
            if not (okF and fr) then
                hinted = true
                ns.Print("to see Maelstrom in combat, open the game's |cffffd100Cooldown Manager|r settings and drag |cffffd100Maelstrom Weapon|r into |cffffd100Tracked Buffs|r.")
            end
        end
    else
        FindLightningBolt()
        pcall(FindCDMFrame, MW, false)
    end
end)

local tick = 0
driver:SetScript("OnUpdate", function(_, elapsed)
    if not ns.db then return end
    tick = tick + elapsed
    if tick < 0.05 then return end
    tick = 0
    pcall(Update)
end)

ns.MaelstromRefresh = function()
    builtFor = nil
    if ns.db then pcall(Update) end
end

---------------------------------------------------------------------------
-- /ecp maelstrom
---------------------------------------------------------------------------
function ns.MaelstromCommand(rest)
    local db = ns.db
    local sub, arg = (rest or ""):match("^(%S*)%s*(.-)$")
    sub = (sub or ""):lower()
    if sub == "toggle" then
        db.mwEnabled = not db.mwEnabled
        ns.Print("Maelstrom bar " .. (db.mwEnabled and "ON" or "OFF"))
    elseif sub == "alert" and tonumber(arg) and tonumber(arg) >= 1 and tonumber(arg) <= 5 then
        db.mwAlertAt = tonumber(arg)
        ns.Print("Maelstrom alert at " .. arg .. " stacks")
    elseif sub == "sound" and arg ~= "" then
        local snd = arg:lower()
        if snd ~= "none" and not ns.SOUNDS[snd] and not tonumber(snd) then
            ns.Print("unknown sound. Choose: " .. ns.SoundList())
            return
        end
        db.mwSound = snd
        ns.PlayAlert(snd)
        ns.Print("full Maelstrom sound: " .. snd)
    elseif sub == "splash" then
        db.mwSplash = not db.mwSplash
        ns.Print("MAELSTROM READY alert " .. (db.mwSplash and "ON" or "OFF"))
    elseif sub == "width" and tonumber(arg) then
        db.mwWidth = math.min(500, math.max(80, tonumber(arg)))
    else
        ns.Print("Maelstrom commands (or type /ecp for the settings window):")
        print("  /ecp maelstrom toggle | splash")
        print("  /ecp maelstrom alert <1-5>  - stacks that trigger MAELSTROM READY")
        print("  /ecp maelstrom sound <" .. ns.SoundList() .. ">")
        print("  /ecp maelstrom width <80-500>")
        return
    end
    ns.MaelstromRefresh()
end
