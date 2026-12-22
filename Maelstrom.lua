-- Enhance Chamy Pack: Maelstrom Weapon bar (or lightning art) + Clearcasting / Flurry alerts
--
-- How this works on WoW: Forever:
--  * Out of combat, the buff is read normally.
--  * In combat, Forever hides these buffs from addons. The Maelstrom graphic (bar,
--    lightning, arcs) is then drawn by the game itself (Native.lua): it fills a bar and
--    lights each piece from the buff's stack count, which stays hidden from us.
--  * Blizzard's own Cooldown Manager still sees the buffs, so if they're in its Tracked
--    Buffs we also read them from its icons (for the alerts). A hidden ("secret") stack
--    count is only ever handed to StatusBars, which the game fills for us.
--  * "Full stacks" is also checked by asking whether Lightning Bolt is free and instant,
--    which gives a plain yes/no even in combat.

local ADDON_NAME, ns = ...

local D = ns.DEFAULTS
-- Each look has its own spot (Move frames), kept when you switch looks
D.mwPoint     = { "CENTER", "CENTER", -2.7, 64 }    -- Bar
D.mwArtPoint  = { "CENTER", "CENTER", 15, 53 }    -- Lightning
D.mwVPoint    = { "CENTER", "CENTER", 107.7, -3.9 }  -- Vertical bar
D.mwBarColor  = { 0.45, 0.78, 1 }                  -- Bar and Vertical bar fill
D.mwEnabled   = true
D.mwAlertAt   = 5          -- alert / sound when you reach this many stacks (1-5)
D.mwWidth     = 260
D.mwVLength   = 120        -- Vertical bar: its own length (Reset positions: the column's height)
D.mwHeight    = 16
D.mwSound     = "alarm"    -- sound at full stacks
D.mwSplash    = true       -- "MAELSTROM READY" alert at full stacks
D.mwHideEmpty = true       -- hide out of combat when you have no stacks
D.mwLook      = "arc"      -- "bar", "vbar" (vertical), "lightning" (the game's Maelstrom art), "arc" or "arcs" (MaelstromArcs.lua)
D.mwArtGlow   = false      -- Lightning look: add light (the art's soft glow) or draw it plainly
D.mwArtAlpha  = 0.8        -- Lightning look: brightness
D.mwArtColor  = { 1, 1, 1 }   -- Lightning look: tint (white = the art's own colors)
D.ccAlert     = true       -- "CLEARCASTING" alert (Elemental Focus)
D.ccSound     = "none"
D.flAlert     = true       -- Flurry alert
D.flSound     = "none"
-- How each proc alert looks: "text" (in the alert text area), "icon" (big spell icon,
-- see Procs.lua) or "both"
D.mwStyle     = "both"
D.ccStyle     = "icon"
D.flStyle     = "icon"

local MAX = 5   -- Maelstrom Weapon stacks on Forever

local IsSecret = ns.IsSecret
local function Plain(v) if IsSecret(v) then return nil end return v end

local function Set(list)
    local s = {}
    for _, v in ipairs(list) do s[v] = true end
    return s
end

-- Buff definitions
local MW = {
    -- Forever, retail, Wrath, Legion. Not 409946: the Maelstrom Aura addon (which works on
    -- Forever) leaves it out too, and watching it kept the lightning lit after the buff
    ids = { 408505, 344179, 53817, 187881 },
    learn = "mwSpellIds",                              -- IDs seen on you out of combat are saved here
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
local FL = {
    ids = { 16257, 16277, 16278, 16279, 16280, 16256, 12966, 12967, 12968, 12969, 12970, 12319, 15088, 17687 },   -- Shaman / Warrior ranks (+ Forever's)
    names = { "Flurry" },
    extraIds = {},
    dbKey = "flCdmID",
}
ns.PROC_IDS = { mw = MW.ids, cc = CC.ids, fl = FL.ids }
ns.MW_IDS = MW.ids   -- for the proc icons and arcs; the same table, so IDs learned later show up there too
for _, def in ipairs({ MW, CC, FL }) do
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

-- The Maelstrom Weapon talent puts a permanent aura on you with the same name as the
-- buff (no stacks, no duration). It must never count as the buff: it's what kept the
-- lightning lit after the stacks were spent.
local function IsPassive(a)
    if IsSecret(a) or type(a) ~= "table" then return false end
    local ok, d, e = pcall(function() return a.duration, a.expirationTime end)
    if not ok or IsSecret(d) or IsSecret(e) then return false end
    return (d == nil or d == 0) and (e == nil or e == 0)
end

-- keepPassive: also accept buffs without a timer (totem buffs last while you're in range)
local function ById(ids, keepPassive)
    if not (C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID) then return nil end
    for _, id in ipairs(ids) do
        local ok, a = pcall(C_UnitAuras.GetPlayerAuraBySpellID, id)
        if ok and (IsSecret(a) or a) and (keepPassive or not IsPassive(a)) then return a, true end
    end
    return nil, false
end

local function ByName(names, keepPassive)
    if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
        -- every buff with the name, skipping the talent's permanent aura
        local want = {}
        for _, n in ipairs(names) do want[n] = true end
        for i = 1, 60 do
            local ok, a = pcall(C_UnitAuras.GetAuraDataByIndex, "player", i, "HELPFUL")
            if not ok or not a then break end
            local name = not IsSecret(a) and a.name   -- an unreadable buff can't be told apart: skip it
            if name and not IsSecret(name) and want[name] and (keepPassive or not IsPassive(a)) then return a, true end
        end
        return nil, false
    elseif C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName then
        for _, n in ipairs(names) do
            local ok, a = pcall(C_UnitAuras.GetAuraDataBySpellName, "player", n, "HELPFUL")
            if ok and (IsSecret(a) or a) then return a, true end
        end
    elseif UnitBuff then
        for i = 1, 40 do
            local name, _, count, _, duration, expirationTime = UnitBuff("player", i)
            if not name then break end
            for _, n in ipairs(names) do
                if name == n and (duration or 0) > 0 then return { applications = count, duration = duration, expirationTime = expirationTime }, true end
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

-- Refresh right away when the Cooldown Manager changes the frame we read (instead of
-- waiting for the next poll). Same idea as the Maelstrom Aura addon.
local hookedCDM = setmetatable({}, { __mode = "k" })
local HOOK_METHODS = { "RefreshData", "RefreshApplications", "SetAuraInstanceInfo", "ClearAuraInstanceInfo",
    "OnUnitAuraAddedEvent", "OnUnitAuraUpdatedEvent", "OnUnitAuraRemovedEvent" }
local function Kick() if ns.MaelstromKick then ns.MaelstromKick() end end
local function HookCDMFrame(fr)
    if not fr or hookedCDM[fr] then return end
    hookedCDM[fr] = true
    for _, m in ipairs(HOOK_METHODS) do
        if type(fr[m]) == "function" then pcall(hooksecurefunc, fr, m, Kick) end
    end
    for _, fs in ipairs({ fr.Applications and fr.Applications.Applications, fr.Icon and fr.Icon.Applications }) do
        if type(fs) == "table" and fs.GetObjectType and fs:GetObjectType() == "FontString" then
            pcall(hooksecurefunc, fs, "SetText", Kick)
        end
    end
end

local function FindCDMFrame(def, quick)
    local want = ns.db[def.dbKey] or def.knownCdm
    -- In combat the frames' IDs can be hidden: use the frame found out of combat
    -- (the Cooldown Manager keeps the same frame for an entry during a fight)
    if quick and def.frame then
        local id = def.frame.cooldownID
        if IsSecret(id) or id == want then return def.frame end
    end
    for _, vname in ipairs(VIEWERS) do
        local viewer = _G[vname]
        if viewer then
            for _, fr in ipairs(ViewerFrames(viewer)) do
                local id = Plain(fr.cooldownID)
                if id and ((want and id == want) or (not quick and EntryMatches(fr, def))) then
                    ns.db[def.dbKey] = id
                    def.frame = fr
                    HookCDMFrame(fr)
                    return fr
                end
            end
        end
    end
end

local function ReadCDMFrame(fr)
    if fr.IsShown then
        local okS, shown = pcall(fr.IsShown, fr)
        if okS and not IsSecret(shown) and shown == false then return nil, false end
    end
    local active = fr.isActive
    if not IsSecret(active) and active == false then return nil, false end
    if fr.IsActive then
        local ok, act = pcall(fr.IsActive, fr)
        if ok and not IsSecret(act) and act == false then return nil, false end
    end
    local iid, unit = fr.auraInstanceID, fr.auraDataUnit
    if IsSecret(unit) or not unit then unit = "player" end
    -- LIVE FIRST: ask the game for the aura itself. Works even when the instance ID
    -- is hidden in combat (we only hand it back to the game). The frame's cached copy
    -- below is only written when the buff is assigned, so it lags behind.
    if (IsSecret(iid) or iid) and C_UnitAuras and C_UnitAuras.GetAuraDataByAuraInstanceID then
        local ok, a = pcall(C_UnitAuras.GetAuraDataByAuraInstanceID, unit, iid)
        if ok and (IsSecret(a) or a) then return a, true end
        if ok and not IsSecret(iid) and not InCombatLockdown() then return nil, false end
    end
    if not InCombatLockdown() then
        if not IsSecret(iid) and iid == nil then return nil, false end
        local set = fr.wasSetFromAura
        if not IsSecret(set) and set == false then return nil, false end
    end
    local a = fr.auraDataCached
    -- a cache written in combat stays hidden afterwards: once buffs read normally
    -- again, it's a leftover, not a live buff
    if IsSecret(a) and not AurasRestricted() then return nil, false end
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
local OnLearn   -- set below (updates the game-drawn Maelstrom bar)

-- Out of combat a buff found by name tells us its real spell ID: remember it, so the
-- game-drawn displays (which match by ID) and the ID lookup find it in combat too
local function Learn(def, a)
    if not def.learn or IsSecret(a) or type(a) ~= "table" or IsPassive(a) then return end
    local id = a.spellId
    if IsSecret(id) or type(id) ~= "number" then return end
    for _, x in ipairs(def.extraIds or {}) do if x == id then return end end
    if def == MW and ns.db.mwPassiveIds and ns.db.mwPassiveIds[id] then return end
    for _, have in ipairs(def.ids) do if have == id then return end end
    table.insert(def.ids, 1, id)
    ns.db[def.learn] = ns.db[def.learn] or {}
    ns.db[def.learn][id] = true
    if OnLearn then OnLearn(def) end
end

local function FindBuff(def)
    local a, found = ById(def.ids, def.keepPassive)
    if found then return a, true end
    if not AurasRestricted() then
        local b, f = ByName(def.names, def.keepPassive)
        if f then Learn(def, b) end
        return b, f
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
-- The frame you move. Each look has its own size and saved spot:
--   Bar          Width x Height         mwPoint
--   Vertical bar Height x Width         mwVPoint   (fills from the bottom up)
--   Lightning    Width x Width/2        mwArtPoint
local LOOKS = {
    bar       = { key = "mwPoint",    label = "Maelstrom bar (horizontal)" },
    vbar      = { key = "mwVPoint",   label = "Maelstrom bar (vertical)" },
    lightning = { key = "mwArtPoint", label = "Maelstrom lightning" },
}
local function IsBar(look) look = look or "bar" return look == "bar" or look == "vbar" end
local function BoxSize(db)
    local w, h = db.mwWidth or 260, db.mwHeight or 16
    if db.mwLook == "lightning" then return w, w / 2 end
    if db.mwLook == "vbar" then return h, db.mwVLength or 120 end
    return w, h
end
local box = CreateFrame("Frame", "EnhanceChamyPackMaelstrom", UIParent)
box:SetSize(260, 16)
box:SetFrameStrata("MEDIUM")
ns.MakeMovable(box, "mwPoint", "Maelstrom bar", "mw")
local bar = CreateFrame("Frame", nil, box)
bar:SetAllPoints(box)

-- switch to the picked look's saved spot and name (out of combat)
local function UseLookSpot(db)
    local l = LOOKS[db.mwLook] or LOOKS.bar
    if box.posKey == l.key or InCombatLockdown() then return end
    box.posKey = l.key
    if ns.SetMovableKey then ns.SetMovableKey(box, l.key) end
    box.moveLabel:SetText(l.label)
    if ns.ApplyLayout then ns.ApplyLayout() end
end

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

-- Lightning look: Blizzard's own Maelstrom Weapon art (the wings of lightning shown
-- at full stacks). One picture per stack, each lit by its own invisible bar, so it
-- works even when the game hides the stack count in combat.
-- game file IDs (as listed by ForeverAuras): Maelstrom Weapon 1-4, then the full picture
local ART_FILES = { 1028136, 1028137, 1028138, 1028139, 450927 }
local art = CreateFrame("Frame", nil, box)
art:SetPoint("TOP")
art:Hide()
art.pieces = {}
for i = 1, MAX do
    local pc = {}
    pc.sb = CreateFrame("StatusBar", nil, art)   -- full when stacks >= i
    pc.sb:SetAllPoints()
    pc.sb:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    pc.sb:SetStatusBarColor(0, 0, 0, 0)
    pc.sb:SetMinMaxValues(i - 1, i)
    pc.clip = CreateFrame("Frame", nil, art)
    if pc.clip.SetClipsChildren then pc.clip:SetClipsChildren(true) end
    pc.clip:SetPoint("TOPLEFT", art, "TOPLEFT")
    pc.clip:SetPoint("BOTTOMRIGHT", pc.sb:GetStatusBarTexture(), "BOTTOMRIGHT")
    pc.clip:SetFrameLevel(art:GetFrameLevel() + 1 + i)
    pc.tex = pc.clip:CreateTexture(nil, "ARTWORK")
    pc.tex:SetAllPoints(art)
    pc.tex:SetTexture(ART_FILES[i])
    art.pieces[i] = pc
end
-- Lightning look style: glow (add light) or plain, brightness, tint. Pictures drawn by
-- the game in combat get it too, out of combat (they can't change while locked).
local artTextures = {}
for i = 1, MAX do artTextures[#artTextures + 1] = art.pieces[i].tex end
local function StyleArt(tex)
    local db = ns.db
    local c = db.mwArtColor or { 1, 1, 1 }
    pcall(tex.SetBlendMode, tex, db.mwArtGlow and "ADD" or "BLEND")
    pcall(tex.SetAlpha, tex, db.mwArtAlpha or 0.8)
    pcall(tex.SetVertexColor, tex, c[1], c[2], c[3])
end
local function StyleAllArt()
    if InCombatLockdown() or not ns.db then return end
    for _, t in ipairs(artTextures) do StyleArt(t) end
end

-- the full picture pulses at 5 stacks
art.pulse = art.pieces[MAX].tex:CreateAnimationGroup()
art.pulse:SetLooping("BOUNCE")
do
    local a = art.pulse:CreateAnimation("Alpha")
    a:SetFromAlpha(1)
    a:SetToAlpha(0.45)
    a:SetDuration(0.5)
end
art.pulse:Play()

---------------------------------------------------------------------------
-- Drawn by the game (Native.lua): in combat, when the stack count is hidden from
-- us, the game itself fills a bar and lights the lightning pieces.
---------------------------------------------------------------------------
local native = { pieces = {} }

-- IDs learned on earlier logins go first
local function LoadLearned(def)
    -- an older version could have learned the talent's own aura: forget it
    local saved = ns.db[def.learn]
    if saved then for _, x in ipairs(def.extraIds or {}) do saved[x] = nil end end
    if def == MW and not ns.db.mwIdsV2 then
        if saved then saved[409946] = nil end
        ns.db.mwIdsV2 = true
    end
    -- IDs found to be the talent's permanent aura (DropPassiveIds) are never watched
    if def == MW and ns.db.mwPassiveIds then
        for i = #def.ids, 1, -1 do
            if ns.db.mwPassiveIds[def.ids[i]] then table.remove(def.ids, i) end
        end
    end
    for id, on in pairs(ns.db[def.learn] or {}) do
        local have = false
        for _, v in ipairs(def.ids) do if v == id then have = true end end
        if on and not have and type(id) == "number" then table.insert(def.ids, 1, id) end
    end
end

OnLearn = function(def)
    if def ~= MW then return end
    if ns.MaelstromArcsSetIDs then ns.MaelstromArcsSetIDs(MW.ids) end
    if native.bar then ns.Native.SetIDs(native.bar, MW.ids) end
    for _, w in pairs(native.pieces) do ns.Native.SetIDs(w, MW.ids) end
end

local function BuildNative()
    if native.tried or not ns.Native or InCombatLockdown() then return end
    native.tried = true
    -- give both looks their size now, whichever is picked (the game-drawn pieces are
    -- anchored once; later size changes go through N.PlaceGate)
    local w = ns.db.mwWidth or 260
    box:SetSize(BoxSize(ns.db))
    art:SetSize(w, w / 2)
    LoadLearned(MW)
    -- Bar look: one fill across the whole bar (stacks / 5) + the stack number
    native.bar = ns.Native.Watch(bar, MW.ids, function(button)
        local fill = CreateFrame("StatusBar", nil, button)
        fill:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
        local c = ns.db.mwBarColor or { 0.45, 0.78, 1 }
        fill:SetStatusBarColor(c[1], c[2], c[3])
        fill:SetOrientation(ns.db.mwLook == "vbar" and "VERTICAL" or "HORIZONTAL")
        fill:SetMinMaxValues(0, MAX)
        fill:SetPoint("TOPLEFT", bar, "TOPLEFT")
        fill:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT")
        fill:SetFrameLevel(bar:GetFrameLevel() + 3)
        native.fill = fill
        button:SetApplicationBar(fill, { maxApplications = MAX })
        local count = button:CreateFontString(nil, "OVERLAY")
        count:SetFont(STANDARD_TEXT_FONT, 14, "OUTLINE")
        native.count = count
        if ns.db.mwLook == "vbar" then count:SetPoint("BOTTOM", bar, "TOP", 0, 6) else count:SetPoint("LEFT", bar, "RIGHT", 8, 0) end
        if button.SetApplicationCount then pcall(button.SetApplicationCount, button, count) end
    end)
    -- "full" glow: the whole bar lit once at 5 stacks. Its own watch: a game-drawn
    -- button drives only ONE stack bar (a second SetApplicationBar replaces the first,
    -- which is what kept the fill above empty)
    native.full = ns.Native.Watch(bar, MW.ids, function(button)
        local full = ns.Native.AtLeast(button, bar, MAX)
        if full then
            local t = full:CreateTexture(nil, "OVERLAY")
            t:SetPoint("TOPLEFT", bar, "TOPLEFT", -4, 4)
            t:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", 4, -4)
            t:SetColorTexture(0.55, 0.85, 1, 0.35)
            native.fullClip = full
        end
    end)
    -- Lightning look: picture i lights up at i stacks or more, each on one game watch
    -- ("at least i"). The pictures build on each other, so at 4 stacks pictures 1-4
    -- show together. An older version showed exactly one picture by nesting a second
    -- watch ("at most i") inside the first, but the game updated that inner watch
    -- late, which left the lower pictures lit for a while after the stacks were spent.
    local function Picture(parent, i)
        local tex = parent:CreateTexture(nil, "ARTWORK")
        tex:SetAllPoints(art)
        tex:SetTexture(ART_FILES[i])
        StyleArt(tex)
        artTextures[#artTextures + 1] = tex
    end
    for i = 1, MAX do
        local w = ns.Native.Watch(art, MW.ids, function(button, w)
            w.clip = ns.Native.AtLeast(button, art, i)
            if w.clip then Picture(w.clip, i) end
        end)
        if w then native.pieces[#native.pieces + 1] = w end
    end
    -- In combat (frames locked) show the look that's picked; decided as combat starts
    -- (the bar frame itself must be visible too, so it's shown here when it will be used)
    local function InCombat(look)
        local db = ns.db
        local cur = db.mwLook or "bar"
        if look == "bar" then cur = IsBar(cur) and "bar" or cur end
        if not (db.mwEnabled and ns.SpecUses("mw") and not ns.testMode and cur == look) then return false end
        -- the fight is starting: "in combat only" counts as shown, "out of combat only" as hidden
        local vis = db.look.mw and db.look.mw.vis or "always"
        if db.locked and (vis == "hidden" or vis == "ooc") then return false end
        box:Show()
        -- Lightning too: the game draws the pieces for the whole fight, the same way as
        -- the arcs (which stay accurate). Our own copy, read from the Cooldown Manager,
        -- lagged behind and left pieces lit after the stacks were spent.
        return true
    end
    ns.Native.ShowInCombat(native.bar, function() return InCombat("bar") end)
    ns.Native.ShowInCombat(native.full, function() return InCombat("bar") end)
    for _, w in pairs(native.pieces) do
        ns.Native.ShowInCombat(w, function() return InCombat("lightning") end)
    end
    -- gaps between the bar's segments, drawn over the native fill
    native.gaps = CreateFrame("Frame", nil, bar)
    native.gaps:SetAllPoints(bar)
    native.gaps:SetFrameLevel(bar:GetFrameLevel() + 8)
    native.gapTex = {}
end

local function NativeReady()
    return native.bar ~= nil or native.pieces[1] ~= nil
end

local segments = {}

local function BuildSegments()
    local db = ns.db
    local max = MAX
    local lightning = db.mwLook == "lightning"
    local vertical = db.mwLook == "vbar"
    UseLookSpot(db)
    box:SetSize(BoxSize(db))
    local c = db.mwBarColor or { 0.45, 0.78, 1 }
    bar.count:ClearAllPoints()
    if vertical then bar.count:SetPoint("BOTTOM", bar, "TOP", 0, 6) else bar.count:SetPoint("LEFT", bar, "RIGHT", 8, 0) end
    if not InCombatLockdown() then
        -- the game-drawn fill follows the look (only while not locked by combat)
        if native.fill then
            pcall(native.fill.SetOrientation, native.fill, vertical and "VERTICAL" or "HORIZONTAL")
            pcall(native.fill.SetStatusBarColor, native.fill, c[1], c[2], c[3])
        end
        if native.count then
            pcall(native.count.ClearAllPoints, native.count)
            if vertical then pcall(native.count.SetPoint, native.count, "BOTTOM", bar, "TOP", 0, 6)
            else pcall(native.count.SetPoint, native.count, "LEFT", bar, "RIGHT", 8, 0) end
        end
    end
    art:SetShown(lightning)
    bar.back:SetShown(not lightning)
    bar.full:SetShown(not lightning)
    bar.count:SetShown(not lightning)
    if lightning then
        local w = db.mwWidth
        art:SetSize(w, w / 2)
        for _, s in ipairs(segments) do s:Hide() end
        for _, p in ipairs(native.pieces) do
            if p and p.clip then ns.Native.PlaceGate(p.clip) end
        end
        if native.gaps then native.gaps:Hide() end
        return
    end
    if native.gaps then
        native.gaps:Show()
        local gapW = ((vertical and db.mwVLength or db.mwWidth) - 3 * (MAX - 1)) / MAX
        for g = 1, MAX - 1 do
            local t = native.gapTex[g] or native.gaps:CreateTexture(nil, "OVERLAY")
            native.gapTex[g] = t
            t:SetColorTexture(0, 0, 0, 1)
            t:ClearAllPoints()
            if vertical then
                t:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 0, g * gapW + (g - 1) * 3)
                t:SetSize(db.mwHeight, 3)
            else
                t:SetPoint("TOPLEFT", bar, "TOPLEFT", g * gapW + (g - 1) * 3, 0)
                t:SetSize(3, db.mwHeight)
            end
        end
    end
    if native.fullClip then ns.Native.PlaceGate(native.fullClip) end
    local gap = 3
    local w = ((vertical and db.mwVLength or db.mwWidth) - gap * (max - 1)) / max
    for i = 1, math.max(max, #segments) do
        local s = segments[i]
        if not s then
            s = CreateFrame("StatusBar", nil, bar)
            s:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
            s.bg = s:CreateTexture(nil, "BACKGROUND")
            s.bg:SetAllPoints()
            s.bg:SetColorTexture(0.08, 0.12, 0.18, 1)
            segments[i] = s
        end
        if i <= max then
            s:ClearAllPoints()
            s:SetStatusBarColor(c[1], c[2], c[3])
            if vertical then
                s:SetOrientation("VERTICAL")
                s:SetSize(db.mwHeight, w)
                s:SetPoint("BOTTOM", bar, "BOTTOM", 0, (i - 1) * (w + gap))
            else
                s:SetOrientation("HORIZONTAL")
                s:SetSize(w, db.mwHeight)
                s:SetPoint("LEFT", bar, "LEFT", (i - 1) * (w + gap), 0)
            end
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
local lastSeen, lastFull, lastCC, lastFL = 0, false, false, false
local lastStacks
local GRACE = 0.4   -- the Cooldown Manager briefly drops the buff while it refreshes

local function UpdateClearcasting()
    local db = ns.db
    local _, found = FindBuff(CC)
    local active = db.ccAlert and found or false
    if ns.testMode then active = db.ccAlert end
    if active and not lastCC then ns.PlaySetting(db, "ccSound") end
    lastCC = active
    ns.ccActive = active
end

local function UpdateFlurry()
    local db = ns.db
    local _, found = FindBuff(FL)
    local active = db.flAlert and found or false
    if ns.testMode then active = db.flAlert end
    if active and not lastFL then ns.PlaySetting(db, "flSound") end
    lastFL = active
    ns.flActive = active
end

-- Out of combat: any Maelstrom ID that's on you with no duration is the talent's own
-- permanent aura, not the buff. The game-drawn pieces must not watch it: the game
-- leaves their fill at the last stack count when it switches to that aura, which
-- kept the full lightning lit in combat after the stacks were spent.
local passiveCheckAt = 0
local function DropPassiveIds()
    local now = GetTime()
    if now < passiveCheckAt or InCombatLockdown() or AurasRestricted() then return end
    passiveCheckAt = now + 2
    if not (C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID) then return end
    local db = ns.db
    db.mwPassiveIds = db.mwPassiveIds or {}
    local changed = false
    for i = #MW.ids, 1, -1 do
        local id = MW.ids[i]
        local ok, a = pcall(C_UnitAuras.GetPlayerAuraBySpellID, id)
        -- (never the last ID: if the game used one ID for both, dropping it would lose the buff)
        if ok and a and not IsSecret(a) and IsPassive(a) and #MW.ids > 1 then
            db.mwPassiveIds[id] = true
            if db.mwSpellIds then db.mwSpellIds[id] = nil end
            table.remove(MW.ids, i)
            changed = true
        end
    end
    if changed then
        MW.idSet = Set(MW.ids)
        for _, x in ipairs(MW.extraIds) do MW.idSet[x] = true end
        if OnLearn then OnLearn(MW) end
    end
end

local function Update()
    local db = ns.db
    pcall(DropPassiveIds)
    pcall(UpdateClearcasting)
    pcall(UpdateFlurry)

    if not (db.mwEnabled and ns.SpecUses("mw")) then
        pcall(box.Hide, box)
        ns.mwActive, ns.mwFull, ns.mwSecret = false, false, false
        return
    end
    local c = db.mwArtColor or { 1, 1, 1 }
    local bc = db.mwBarColor or { 0.45, 0.78, 1 }
    local key = table.concat({ db.mwWidth, db.mwHeight, db.mwVLength or 0, tostring(db.mwLook), tostring(db.mwArtGlow),
        tostring(db.mwArtAlpha), c[1], c[2], c[3], bc[1], bc[2], bc[3] }, ":")
    if builtFor ~= key then
        BuildSegments()
        -- the game-drawn pictures can only be restyled out of combat: until then, try again
        if not InCombatLockdown() then
            StyleAllArt()
            builtFor = key
        end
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

    -- While the game hides buffs (combat), let it draw the stacks itself
    -- In combat the game-drawn pieces are switched on as the fight starts (Native.lua),
    -- so ours must step aside for the whole fight: drawing both let our copy, read from
    -- a lagging source, keep the lightning lit after the stacks were spent.
    local useNative = NativeReady() and not ns.testMode and (AurasRestricted() or InCombatLockdown())
    local lightningLook = db.mwLook == "lightning"
    -- (out of combat only; in combat the game-drawn frames are locked as they were set
    -- when combat started)
    local barLook = IsBar(db.mwLook)
    ns.Native.Show(native.bar, useNative and barLook)
    ns.Native.Show(native.full, useNative and barLook)
    -- Lightning: the game draws the pieces while buffs are hidden (as the arcs do)
    for _, p in ipairs(native.pieces) do ns.Native.Show(p, useNative and lightningLook) end
    if native.gaps then native.gaps:SetShown(useNative and not lightningLook) end
    -- our own segments (and their dark backgrounds) step aside while the game draws,
    -- so nothing of ours can cover the game's fill
    for i = 1, MAX do
        if segments[i] then segments[i]:SetShown(not useNative and not lightningLook) end
    end
    if useNative then
        for i = 1, MAX do
            pcall(segments[i].SetValue, segments[i], 0)
            art.pieces[i].clip:Hide()
        end
        pcall(bar.full.SetValue, bar.full, 0)
        bar.count:SetText("")
        lastStacks = nil
    else

    -- Hand the count straight to the widgets (works even when it's hidden from us)
    if db.mwLook == "lightning" then
        for i = 1, MAX do
            local pc = art.pieces[i]
            if not IsSecret(stacks) then
                -- readable: pictures 1 up to the count, the same as the game draws in combat
                pc.sb:SetMinMaxValues(0, 1)
                pc.sb:SetValue(1)
                pc.clip:SetShown(stacks >= i)
            else
                -- hidden count: the bar trick (shows pictures up to the count)
                pc.sb:SetMinMaxValues(i - 1, i)
                pcall(pc.sb.SetValue, pc.sb, stacks)
                pc.clip:Show()
            end
        end
        -- a new piece fades in and grows (only when we can read the count)
        if not IsSecret(stacks) then
            if lastStacks and stacks > lastStacks and art.pieces[stacks] and ns.PopIn then
                ns.PopIn(art.pieces[stacks].clip)
            end
            lastStacks = stacks
        else
            lastStacks = nil
        end
    end
    for i = 1, MAX do pcall(segments[i].SetValue, segments[i], stacks) end
    pcall(bar.full.SetValue, bar.full, stacks)
    if secret then
        pcall(bar.count.SetText, bar.count, stacks)
    else
        bar.count:SetText(stacks > 0 and stacks or "")
    end
    end   -- not useNative

    -- Alert point reached? Plain count when we can read it. When the game hides it,
    -- the Lightning Bolt check answers "5 stacks"; other alert points use the bar trick.
    local alertAt = math.min(MAX, math.max(1, tonumber(db.mwAlertAt) or MAX))
    local full
    if useNative and not has and alertAt == MAX then
        -- buff hidden in combat: free + instant Lightning Bolt means 5 stacks
        full = LightningBoltReady()
    elseif not secret then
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
    if ns.mwFull and not lastFull then ns.PlaySetting(db, "mwSound") end
    lastFull = ns.mwFull

    local show = ns.testMode or not db.locked or has or UnitAffectingCombat("player") or not db.mwHideEmpty
    -- the arc looks draw in their own frames (MaelstromArcs.lua)
    local arcLook = db.mwLook == "arc" or db.mwLook == "arcs"
    pcall(box.SetShown, box, show and ns.Allowed("mw") and not arcLook)
end

local driver = CreateFrame("Frame")
driver:RegisterEvent("PLAYER_LOGIN")
driver:RegisterEvent("SPELLS_CHANGED")
driver:RegisterUnitEvent("UNIT_AURA", "player")
driver:SetScript("OnEvent", function(_, event)
    if not ns.db then return end
    if event == "UNIT_AURA" then Kick() return end
    do
        FindLightningBolt()
        pcall(FindCDMFrame, MW, false)
        BuildNative()
    end
end)

local tick = 0
-- a buff changed: update soon (after the Cooldown Manager handled it), but no more
-- often than every 15 ms, since these events fire constantly in combat
ns.MaelstromKick = function() tick = math.max(tick, 0.035) end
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
-- another profile: its look for the game-drawn bar
ns.OnProfileChanged(function() if not InCombatLockdown() then pcall(BuildNative) end end)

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
    elseif sub == "debug" then
        local P = ns.Print
        P(string.format("maelstrom: game-drawn bar available=%s  built=%s  restricted now=%s",
            tostring(ns.Native and ns.Native.Available()), tostring(native.bar ~= nil), tostring(AurasRestricted())))
        P("  watching spell IDs: " .. table.concat(MW.ids, ", "))
        P("  the game made the bar's button: " .. tostring(native.bar and native.bar.button ~= nil or false))
        if not AurasRestricted() then
            local a, f = ByName(MW.names)
            if f and not IsSecret(a) and type(a) == "table" then
                P("  your Maelstrom Weapon buff now: spell ID " .. tostring(a.spellId) .. ", " .. tostring(a.applications) .. " stacks")
            else
                P("  no Maelstrom Weapon buff on you right now (get a stack or two, then run this again)")
            end
        end
        local function V(f, m, ...)
            if not f then return "none" end
            local okV, r = pcall(f[m], f, ...)
            if not okV then return "locked" end
            if IsSecret(r) then return "hidden" end
            return tostring(r)
        end
        local w = native.bar
        P(string.format("  bar: visible=%s level=%s  game bar: alpha=%s visible=%s level=%s  game button shown=%s  fill level=%s",
            V(bar, "IsVisible"), V(bar, "GetFrameLevel"),
            V(w and w.container, "GetAlpha"), V(w and w.container, "IsVisible"), V(w and w.container, "GetFrameLevel"),
            V(w and w.button, "IsShown"), V(native.fill, "GetFrameLevel")))
        P("  segment level=" .. V(segments[1], "GetFrameLevel") .. " shown=" .. V(segments[1], "IsShown") .. "  look=" .. tostring(ns.db.mwLook))
        local ok, fr = pcall(FindCDMFrame, MW, InCombatLockdown())
        P("  Cooldown Manager entry: " .. ((ok and fr) and "found" or "not found") .. "  (id " .. tostring(ns.db.mwCdmID) .. ")")
        return
    elseif sub == "look" and (arg == "bar" or arg == "vbar" or arg == "lightning" or arg == "arc" or arg == "arcs" or arg == "arcl" or arg == "arcr") then
        if arg == "arcl" or arg == "arcr" then
            db.mwLook, db.mwArcSide = "arc", arg == "arcr" and "right" or "left"
        else
            db.mwLook = arg
        end
        ns.Print("Maelstrom look: " .. arg)
    elseif sub == "width" and tonumber(arg) then
        db.mwWidth = math.min(500, math.max(80, tonumber(arg)))
    else
        ns.Print("Maelstrom commands (or type /ecp for the settings window):")
        print("  /ecp maelstrom toggle | splash")
        print("  /ecp maelstrom alert <1-5>  - stacks that trigger MAELSTROM READY")
        print("  /ecp maelstrom sound <" .. ns.SoundList() .. ">")
        print("  /ecp maelstrom look bar | vbar | lightning | arcl | arcr | arcs")
        print("  /ecp maelstrom width <80-500>")
        return
    end
    ns.MaelstromRefresh()
end
