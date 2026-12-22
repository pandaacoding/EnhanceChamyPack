-- Enhance Chamy Pack: proc icons + weapon imbue warning
--  * Proc icons: Maelstrom ready and every tracked proc (Clearcasting, Flurry, talents,
--    gear, on-use) as big spell icons with a pulsing glow, for procs whose style is
--    "icon" or "both" (Settings > Procs / On-Use). They fade in and grow when they appear.
--    Maelstrom / Clearcasting / Flurry come from Maelstrom.lua (ns.mwFull, ns.ccActive,
--    ns.flActive); the rest from ProcList.lua. In combat the game draws them (Native.lua).
--  * Imbue warning: "NO WEAPON IMBUE" when a weapon has no temporary enchant
--    (Windfury / Flametongue / Frostbrand / Rockbiter Weapon). Shown always, in combat
--    only, out of combat only, or never (Settings > General, or Display).

local ADDON_NAME, ns = ...

local D = ns.DEFAULTS
D.procPoint  = { "CENTER", "CENTER", 0, -169.7 }
D.procSize   = 56
D.imbuePoint = { "CENTER", "CENTER", 3.3, -127.9 }
D.imbueSound = "none"
D.look.procs = { vis = "always", scale = 0.65, alpha = 0.4 }
D.look.imbue = { vis = "always", scale = 1, alpha = 1, font = "Friz Quadrata", size = 26, color = { 1.00, 0.48, 0.10 } }

local IsSecret = ns.IsSecret

local function SpellTexture(id)
    local ok, t
    if C_Spell and C_Spell.GetSpellTexture then
        ok, t = pcall(C_Spell.GetSpellTexture, id)
    elseif GetSpellTexture then
        ok, t = pcall(GetSpellTexture, id)
    end
    if ok and t and not IsSecret(t) then return t end
    return nil
end

---------------------------------------------------------------------------
-- Proc icons
---------------------------------------------------------------------------
local BASE = {
    { key = "mw", fallback = "Interface\\Icons\\Spell_Shaman_MaelstromWeapon" },
    { key = "cc", fallback = "Interface\\Icons\\Spell_Shadow_ManaBurn" },
    { key = "fl", fallback = "Interface\\Icons\\Ability_GhoulFrenzy" },
}

-- Maelstrom / Clearcasting / Flurry, then every proc switched on in Settings > Procs / On-Use
local function ProcList()
    local out = { BASE[1], BASE[2], BASE[3] }
    for _, p in ipairs(ns.ProcExtras and ns.ProcExtras() or {}) do out[#out + 1] = p end
    return out
end

local holder = CreateFrame("Frame", "EnhanceChamyPackProcFrame", UIParent)
holder:SetSize(200, 56)
holder:SetFrameStrata("HIGH")
ns.MakeMovable(holder, "procPoint", "Proc icons", "procs")

local function IconTexture(p)
    if p.extra then return p.icon end
    if p.tex then return p.tex end
    local ids = ns.PROC_IDS and ns.PROC_IDS[p.key] or {}
    for _, id in ipairs(ids) do
        local t = SpellTexture(id)
        if t then p.tex = t return t end
    end
    return p.fallback
end

local function NewProcIcon()
    local f = CreateFrame("Frame", nil, holder)
    -- Invisible bar: when the game hides the Maelstrom count, the game fills this bar
    -- and the icon only shows across the filled part (same trick as the alert text)
    f.sb = CreateFrame("StatusBar", nil, f)
    f.sb:SetAllPoints()
    f.sb:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    f.sb:SetStatusBarColor(0, 0, 0, 0)
    f.clip = CreateFrame("Frame", nil, f)
    if f.clip.SetClipsChildren then f.clip:SetClipsChildren(true) end

    f.glow = f.clip:CreateTexture(nil, "BACKGROUND")
    f.glow:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
    f.glow:SetBlendMode("ADD")
    f.glow:SetPoint("CENTER", f, "CENTER")
    f.glow:SetVertexColor(1, 0.85, 0.3)
    f.pulse = f.glow:CreateAnimationGroup()
    f.pulse:SetLooping("BOUNCE")
    local a = f.pulse:CreateAnimation("Alpha")
    a:SetFromAlpha(1) a:SetToAlpha(0.3) a:SetDuration(0.45)

    f.border = f.clip:CreateTexture(nil, "BORDER")
    f.border:SetPoint("TOPLEFT", f, "TOPLEFT", -2, 2)
    f.border:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 2, -2)
    f.border:SetColorTexture(0, 0, 0, 1)
    f.icon = f.clip:CreateTexture(nil, "ARTWORK")
    f.icon:SetAllPoints(f)
    f.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    return f
end

local procIcons = {}   -- [proc key] = its icon (each proc keeps its own, so it can glide)
local startedAt = {}   -- [proc key] = when it came up (out of combat: row order)

-- Icons glide to their spot (like the Ready icons) instead of jumping
holder:SetScript("OnUpdate", function(_, elapsed)
    local k = math.min(1, elapsed * 12)
    for _, f in pairs(procIcons) do
        if f:IsShown() and f.tx and f.x ~= f.tx then
            f.x = f.x + (f.tx - f.x) * k
            if math.abs(f.tx - f.x) < 0.5 then f.x = f.tx end
            f:ClearAllPoints()
            f:SetPoint("CENTER", holder, "CENTER", f.x, 0)
        end
    end
end)

-- Clip the icon to the whole icon (plus room for the glow), or to the filled part of
-- the invisible bar when the game hides the count
local function SetClip(f, size, byBar)
    f.clip:ClearAllPoints()
    if byBar then
        f.clip:SetPoint("TOPLEFT", f, "TOPLEFT")
        f.clip:SetPoint("BOTTOMRIGHT", f.sb:GetStatusBarTexture(), "BOTTOMRIGHT")
    else
        local pad = size * 0.5
        f.clip:SetPoint("TOPLEFT", f, "TOPLEFT", -pad, pad)
        f.clip:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", pad, -pad)
    end
end

local function IconStyle(style) return style == "icon" or style == "both" end
local wasShown = {}   -- [proc key] = shown last update (to fade in + grow when it appears)

-- In combat Forever hides proc buffs from addons, so every tracked proc's icon is drawn
-- by the game (Native.lua): the icon sits on a button that only shows while the buff
-- is up. Built out of combat.
local natives = {}

-- Which procs use icons (Settings > Procs / On-Use)
local function Wanted(key, p)
    local db = ns.db
    if p and p.extra then return IconStyle(p.style) end
    if key == "mw" then return db.mwEnabled and ns.SpecUses("mw") and db.mwSplash and IconStyle(db.mwStyle) end
    if key == "cc" then return db.ccAlert and IconStyle(db.ccStyle) end
    return db.flAlert and IconStyle(db.flStyle)
end

-- Just before combat locks the game-drawn icons: put every wanted proc in its fixed
-- spot (the same order as UpdateProcs uses in combat) and say whether this one shows
local function PlaceForCombat(key)
    local db = ns.db
    local procs = ProcList()
    local this
    for _, p in ipairs(procs) do if p.key == key then this = p end end
    if not this or not (ns.Allowed("procs") and Wanted(key, this)) or ns.testMode or not db.locked then return false end
    local size, gap = db.procSize or 56, 10
    local list = {}
    for _, p in ipairs(procs) do
        if Wanted(p.key, p) then list[#list + 1] = p.key end
    end
    local total = #list * (size + gap) - gap
    local x = -total / 2 + size / 2
    for _, k in ipairs(list) do
        if k == key then
            local w = natives[key]
            if not w then return false end
            w.owner:SetSize(size, size)
            w.owner:ClearAllPoints()
            w.owner:SetPoint("CENTER", holder, "CENTER", x, 0)
            if w.gate then ns.Native.PlaceGate(w.gate) end   -- Maelstrom: the stacks gate follows the size
            holder:Show()   -- its parent must be visible too
            return true
        end
        x = x + size + gap
    end
    return false
end

-- Maelstrom: the game draws the icon too, but only once the buff has at least the
-- alert's number of stacks (Settings > Procs / On-Use > Maelstrom). In combat we can't tell when
-- the stacks are spent (the game hides the buff and a stale copy can linger), so
-- the game's own drawing is what makes the icon go away. One watch per alert number,
-- made when first needed.
local mwNatives = {}
local function MakeNativeMW()
    local db = ns.db
    local n = math.min(5, math.max(1, tonumber(db.mwAlertAt) or 5))
    if mwNatives[n] then natives.mw = mwNatives[n] return end
    local ids = ns.PROC_IDS and ns.PROC_IDS.mw
    if not ids or #ids == 0 then return end
    local anchor = CreateFrame("Frame", nil, holder)
    anchor:SetSize(56, 56)
    anchor:SetPoint("CENTER")
    -- the gate covers the icon plus room for its glow
    local area = CreateFrame("Frame", nil, anchor)
    area:SetPoint("TOPLEFT", anchor, "TOPLEFT", -26, 26)
    area:SetPoint("BOTTOMRIGHT", anchor, "BOTTOMRIGHT", 26, -26)
    local w = ns.Native.Watch(anchor, ids, function(button, w)
        local clip = ns.Native.AtLeast(button, area, n)
        if not clip then return end
        w.gate = clip
        local glow = clip:CreateTexture(nil, "BACKGROUND")
        glow:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
        glow:SetBlendMode("ADD")
        glow:SetVertexColor(1, 0.85, 0.3)
        glow:SetAllPoints(area)
        local pulse = glow:CreateAnimationGroup()
        pulse:SetLooping("BOUNCE")
        local a = pulse:CreateAnimation("Alpha")
        a:SetFromAlpha(1) a:SetToAlpha(0.3) a:SetDuration(0.45)
        pulse:Play()
        local border = clip:CreateTexture(nil, "BORDER")
        border:SetPoint("TOPLEFT", anchor, "TOPLEFT", -2, 2)
        border:SetPoint("BOTTOMRIGHT", anchor, "BOTTOMRIGHT", 2, -2)
        border:SetColorTexture(0, 0, 0, 1)
        local icon = clip:CreateTexture(nil, "ARTWORK")
        icon:SetAllPoints(anchor)
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        icon:SetTexture(IconTexture(BASE[1]))
    end)
    if not w then return end
    w.nids = #ids
    mwNatives[n] = w
    natives.mw = w
    ns.Native.Show(w, false)
    ns.Native.ShowInCombat(w, function() return natives.mw == w and PlaceForCombat("mw") end)
end

local function MakeNative(p)
    if p.key == "mw" then
        if not ns.Native or InCombatLockdown() then return end
        return MakeNativeMW()
    end
    if natives[p.key] or not ns.Native or InCombatLockdown() then return end
    local ids = p.extra and p.ids or (ns.PROC_IDS and ns.PROC_IDS[p.key])
    if not ids or #ids == 0 then return end
    local anchor = CreateFrame("Frame", nil, holder)
    anchor:SetSize(56, 56)
    anchor:SetPoint("CENTER")
    local w = ns.Native.Watch(anchor, ids, function(button)
        local glow = button:CreateTexture(nil, "BACKGROUND")
        glow:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
        glow:SetBlendMode("ADD")
        glow:SetVertexColor(1, 0.85, 0.3)
        glow:SetPoint("TOPLEFT", anchor, "TOPLEFT", -26, 26)
        glow:SetPoint("BOTTOMRIGHT", anchor, "BOTTOMRIGHT", 26, -26)
        local pulse = glow:CreateAnimationGroup()
        pulse:SetLooping("BOUNCE")
        local a = pulse:CreateAnimation("Alpha")
        a:SetFromAlpha(1) a:SetToAlpha(0.3) a:SetDuration(0.45)
        pulse:Play()
        local border = button:CreateTexture(nil, "BORDER")
        border:SetPoint("TOPLEFT", anchor, "TOPLEFT", -2, 2)
        border:SetPoint("BOTTOMRIGHT", anchor, "BOTTOMRIGHT", 2, -2)
        border:SetColorTexture(0, 0, 0, 1)
        local icon = button:CreateTexture(nil, "ARTWORK")
        icon:SetAllPoints(anchor)
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        icon:SetTexture(IconTexture(p))
    end)
    if w then
        w.nids = #ids
        natives[p.key] = w
        ns.Native.Show(w, false)
        local key = p.key
        ns.Native.ShowInCombat(w, function() return PlaceForCombat(key) end)
    end
end

-- Out of combat: make sure every listed proc has its game-drawn icon, and that the
-- icon watches every spell ID we know for it by now
local function BuildNativeIcons()
    if InCombatLockdown() then return end
    for _, p in ipairs(ProcList()) do
        MakeNative(p)
        local w = natives[p.key]
        local ids = p.extra and p.ids or (ns.PROC_IDS and ns.PROC_IDS[p.key])
        if w and ids and w.nids ~= #ids then
            w.nids = #ids
            ns.Native.SetIDs(w, ids)
        end
    end
end

local function UpdateProcs()
    local db = ns.db
    if not ns.Allowed("procs") then
        for _, f in pairs(procIcons) do f:Hide() end
        wipe(startedAt)
        wipe(wasShown)
        pcall(holder.Hide, holder)
        return
    end
    BuildNativeIcons()

    local preview = ns.testMode or not db.locked
    local procs = ProcList()
    local want, anyWanted = {}, false
    for _, p in ipairs(procs) do
        want[p.key] = Wanted(p.key, p) and true or false
        anyWanted = anyWanted or want[p.key]
    end

    local size, gap = db.procSize or 56, 10
    -- In combat (buffs hidden) every wanted proc keeps a fixed spot, and the game
    -- draws Clearcasting / Flurry itself
    local restricted = not preview and ns.AurasRestricted and ns.AurasRestricted()
    local shown = {}
    for _, p in ipairs(procs) do
        local show, byBar = false, false
        if preview then
            -- show where the icons go; all three if no proc uses icons yet
            show = want[p.key] or not anyWanted
        elseif want[p.key] then
            if p.key == "mw" then
                if ns.mwFull then
                    show = true
                elseif ns.mwSecret and ns.mwActive then
                    show, byBar = true, true
                end
            elseif p.extra then
                show = ns.procActive and ns.procActive[p.key] or false
            elseif p.key == "cc" then
                show = ns.ccActive and true or false
            else
                show = ns.flActive and true or false
            end
        end
        local nat = restricted and want[p.key] and natives[p.key]
        if nat then
            shown[#shown + 1] = { p = p, native = nat }
        elseif show or (restricted and want[p.key]) then
            shown[#shown + 1] = { p = p, byBar = byBar, empty = not show }
        end
    end

    -- Out of combat: a centered row in the order the procs came up. The first sits in
    -- the middle; each new one joins on the right and the row slides left to stay
    -- centered. In combat every tracked proc keeps a fixed spot (the game draws them and
    -- won't let them move during the fight).
    local now = GetTime()
    local up = {}
    for i, s in ipairs(shown) do
        local key = s.p.key
        if not s.native and not s.empty then
            up[key] = true
            startedAt[key] = startedAt[key] or (preview and i * 0.001 or now)
        end
        s.order = i
    end
    for key in pairs(startedAt) do if not up[key] then startedAt[key] = nil end end
    if not restricted then
        table.sort(shown, function(a, b)
            local ta, tb = startedAt[a.p.key] or 0, startedAt[b.p.key] or 0
            if ta ~= tb then return ta < tb end
            return a.order < b.order
        end)
    end

    local nowShown = {}
    local usedNative = {}
    local total = #shown * (size + gap) - gap
    pcall(holder.SetSize, holder, math.max(size, total), size)
    local x = -total / 2 + size / 2
    for _, s in ipairs(shown) do
      if s.native then
        -- placed and switched on when combat started (locked now; see PlaceForCombat)
        usedNative[s.native] = true
      elseif not s.empty then
        local f = procIcons[s.p.key] or NewProcIcon()
        procIcons[s.p.key] = f
        f:SetSize(size, size)
        f.tx = x
        if not f:IsShown() or not f.x then
            -- a new icon starts in its spot; the others glide over
            f.x = x
            f:ClearAllPoints()
            f:SetPoint("CENTER", holder, "CENTER", x, 0)
        end
        f.glow:SetSize(size * 1.9, size * 1.9)
        f.icon:SetTexture(IconTexture(s.p))
        SetClip(f, size, s.byBar)
        if s.byBar then
            local at = math.min(5, math.max(1, tonumber(db.mwAlertAt) or 5))
            f.sb:SetMinMaxValues(at - 1, at)
            pcall(f.sb.SetValue, f.sb, ns.mwStacks)
        end
        f:Show()
        if not f.pulse:IsPlaying() then f.pulse:Play() end
        nowShown[s.p.key] = true
        if not wasShown[s.p.key] and ns.PopIn then ns.PopIn(f) end
      end
        x = x + size + gap
    end
    for key, f in pairs(procIcons) do
        if not nowShown[key] then f:Hide() end
    end
    for _, w in pairs(natives) do
        if not usedNative[w] then ns.Native.Show(w, false) end
    end
    for _, w in pairs(mwNatives) do
        if not usedNative[w] then ns.Native.Show(w, false) end
    end
    wasShown = nowShown
    pcall(holder.SetShown, holder, #shown > 0 or not db.locked)
end

---------------------------------------------------------------------------
-- Weapon imbue warning
---------------------------------------------------------------------------
local imbue = CreateFrame("Frame", "EnhanceChamyPackImbueFrame", UIParent)
imbue:SetSize(360, 40)
imbue:SetFrameStrata("HIGH")
ns.MakeMovable(imbue, "imbuePoint", "Imbue warning", "imbue")
imbue.text = imbue:CreateFontString(nil, "OVERLAY")
imbue.text:SetPoint("CENTER")
imbue.text:SetJustifyH("CENTER")
imbue.text:SetShadowOffset(2, -2)
imbue.text:SetShadowColor(0, 0, 0, 1)
imbue.blink = imbue.text:CreateAnimationGroup()
imbue.blink:SetLooping("BOUNCE")
do
    local a = imbue.blink:CreateAnimation("Alpha")
    a:SetFromAlpha(1) a:SetToAlpha(0.35) a:SetDuration(0.6)
end

-- Rank 1 of each weapon imbue: no warning until you've learned one
local IMBUE_SPELLS = { 8017, 8024, 8033, 8232 }   -- Rockbiter, Flametongue, Frostbrand, Windfury Weapon

local function KnowsAnImbue()
    if not IsPlayerSpell then return true end
    for _, id in ipairs(IMBUE_SPELLS) do
        local ok, known = pcall(IsPlayerSpell, id)
        if ok and known == true then return true end
    end
    return false
end

local function IsWeapon(slot)
    local id = GetInventoryItemID("player", slot)
    if not id then return false end
    local info = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if not info then return slot == 16 end
    local classID = select(6, info(id))
    return classID == 2   -- Enum.ItemClass.Weapon
end

-- Returns the warning text, "" when nothing is missing, or nil when we can't tell
local function MissingImbueText()
    if not GetWeaponEnchantInfo then return nil end
    local ok, hasMain, _, _, _, hasOff = pcall(GetWeaponEnchantInfo)
    if not ok or IsSecret(hasMain) or IsSecret(hasOff) then return nil end
    local main = IsWeapon(16) and not hasMain
    local off = IsWeapon(17) and not hasOff
    if main and off then return "NO WEAPON IMBUES" end
    if main then return "MAIN HAND: NO IMBUE" end
    if off then return "OFF HAND: NO IMBUE" end
    return ""
end

local imbueWasMissing = false
local known, knownChecked = false, 0

local function UpdateImbue()
    local db = ns.db
    local l = db.look.imbue
    imbue.text:SetFont(ns.FontFor(l), l.size or 26, "THICKOUTLINE")
    imbue.text:SetTextColor(l.color[1], l.color[2], l.color[3])
    if not ns.Allowed("imbue") then
        imbue.blink:Stop()
        imbue:Hide()
        return
    end
    if ns.testMode or not db.locked then
        imbue.text:SetText("NO WEAPON IMBUE")
        imbue:Show()
        if not imbue.blink:IsPlaying() then imbue.blink:Play() end
        return
    end
    -- learning an imbue is rare: check every few seconds, not every frame
    local now = GetTime()
    if now - knownChecked > 5 then
        known, knownChecked = KnowsAnImbue(), now
    end
    local text = known and MissingImbueText() or nil
    if text and text ~= "" then
        imbue.text:SetText(text)
        imbue:Show()
        if not imbue.blink:IsPlaying() then imbue.blink:Play() end
        if not imbueWasMissing then ns.PlaySetting(db, "imbueSound") end
        imbueWasMissing = true
    else
        imbue.blink:Stop()
        imbue:Hide()
        if text == "" then imbueWasMissing = false end
    end
end

---------------------------------------------------------------------------
-- Driver
---------------------------------------------------------------------------
local function Refresh()
    if not ns.db then return end
    pcall(UpdateProcs)
    pcall(UpdateImbue)
end
ns.ProcsRefresh = Refresh

local driver = CreateFrame("Frame")
local tick = 0
driver:SetScript("OnUpdate", function(_, elapsed)
    tick = tick + elapsed
    if tick < 0.05 then return end
    tick = 0
    Refresh()
end)
