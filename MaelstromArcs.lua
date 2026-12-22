-- Enhance Chamy Pack: Maelstrom arcs
-- Two more looks for the Maelstrom count (Settings > Procs / On-Use > Maelstrom > Graphics):
--  * "arc":  one curved bar like "(" or ")", 5 segments filling from the bottom up
--  * "arcs": both "(" and ")"; each moves on its own in Move frames
-- Color, size and thickness are in the same settings.
--
-- Out of combat the stack count is readable, so our own segments light up. In combat
-- Forever hides it: each segment is then drawn by the game (Native.lua), with an
-- "at least i stacks" gate, switched on as combat starts (the game locks it after).

local ADDON_NAME, ns = ...

local D = ns.DEFAULTS
D.mwArcLPoint = { "CENTER", "CENTER", -122.2, -20 }
D.mwArcRPoint = { "CENTER", "CENTER", 130, -20 }
D.mwArcSide   = "left"        -- one arc: "left" = "(" or "right" = ")"
D.mwArcHeight = 160
D.mwArcThick  = 10
D.mwArcColor  = { 0.3, 1, 0.3 }

local MAX = 5
local SPAN = 100              -- degrees of the circle the arc covers
local GAP = 3                 -- pixels between segments
local HALF = math.rad(SPAN / 2)

local IsSecret = ns.IsSecret

---------------------------------------------------------------------------
-- Frames
---------------------------------------------------------------------------
local arcs = {}

local function NewArc(side, key, label)
    local f = CreateFrame("Frame", "EnhanceChamyPackMaelstromArc" .. (side == "left" and "L" or "R"), UIParent)
    f:SetSize(60, 160)
    f.side = side
    f.protectedHolder = true   -- holds game-drawn segments: not moved in combat
    ns.MakeMovable(f, key, label, "mw")
    -- the game-drawn segments go on a layer above ours (so our dark backgrounds never cover them)
    f.top = CreateFrame("Frame", nil, f)
    f.top:SetAllPoints()
    f.top:SetFrameLevel(f:GetFrameLevel() + 10)
    f.segs = {}
    for i = 1, MAX do
        local s = {}
        -- `box` covers the rotated segment; `shape` is the segment's own size. Both are
        -- ours, so they can be resized any time (the game-drawn copy follows them).
        s.box = CreateFrame("Frame", nil, f)
        s.shape = CreateFrame("Frame", nil, s.box)
        s.shape:SetPoint("CENTER")
        s.bg = s.shape:CreateTexture(nil, "BACKGROUND")
        s.bg:SetAllPoints()
        s.lit = s.shape:CreateTexture(nil, "ARTWORK")
        s.lit:SetAllPoints()
        f.segs[i] = s
    end
    f:Hide()
    arcs[side] = f
    return f
end
NewArc("left", "mwArcLPoint", "Maelstrom (")
NewArc("right", "mwArcRPoint", "Maelstrom )")

-- Segment i's angle (degrees) on the circle: from the bottom of the arc up
local function Angle(side, i)
    local a = 180 + SPAN / 2 - (i - 0.5) * (SPAN / MAX)     -- "(": 220 (bottom) .. 140 (top)
    if side == "right" then a = 180 - a end                 -- ")": mirrored
    return a
end

local function Rotate(tex, side, i)
    -- the segment is drawn along the circle's tangent
    pcall(tex.SetRotation, tex, math.rad(Angle(side, i) + 90))
end

local function Color(tex, lit)
    local c = ns.db.mwArcColor or { 0.45, 0.78, 1 }
    if lit then
        tex:SetColorTexture(c[1], c[2], c[3], 1)
    else
        tex:SetColorTexture(c[1] * 0.18, c[2] * 0.18, c[3] * 0.18, 0.75)
    end
end

-- Size and place everything (our frames only, so this works any time)
local function Place(f)
    local db = ns.db
    local H = db.mwArcHeight or 160
    local t = db.mwArcThick or 10
    local R = H / (2 * math.sin(HALF))
    local len = math.max(4, R * math.rad(SPAN / MAX) - GAP)
    local depth = R * (1 - math.cos(HALF))          -- how far the arc bows
    f:SetSize(depth + t + 4, H + t + 4)
    local mid = R - depth / 2                       -- circle center from the frame center
    for i, s in ipairs(f.segs) do
        local a = math.rad(Angle(f.side, i))
        local x = R * math.cos(a) + (f.side == "left" and mid or -mid)
        local y = R * math.sin(a)
        s.box:SetSize(len + t, len + t)
        s.box:ClearAllPoints()
        s.box:SetPoint("CENTER", f, "CENTER", x, y)
        s.shape:SetSize(len, t)
        Rotate(s.bg, f.side, i)
        Rotate(s.lit, f.side, i)
        Color(s.bg, false)
        Color(s.lit, true)
        if s.native and s.native.clip then ns.Native.PlaceGate(s.native.clip) end
        if s.ntex and not InCombatLockdown() then
            local c = db.mwArcColor or { 0.45, 0.78, 1 }
            pcall(s.ntex.SetColorTexture, s.ntex, c[1], c[2], c[3], 1)
        end
    end
end

---------------------------------------------------------------------------
-- Game-drawn segments (combat)
---------------------------------------------------------------------------
local built = false
local function Wanted(side)
    local db = ns.db
    if not (db.mwEnabled and ns.SpecUses("mw")) then return false end
    if db.mwLook == "arcs" then return true end
    if db.mwLook == "arc" then return (db.mwArcSide == "right") == (side == "right") end
    return false
end

local function BuildNative()
    if built or not ns.Native or InCombatLockdown() or not ns.MW_IDS then return end
    built = true
    for side, f in pairs(arcs) do
        Place(f)
        for i, s in ipairs(f.segs) do
            s.native = ns.Native.Watch(f.top, ns.MW_IDS, function(button, w)
                w.clip = ns.Native.AtLeast(button, s.box, i)
                if not w.clip then return end
                local tex = w.clip:CreateTexture(nil, "ARTWORK")
                tex:SetAllPoints(s.shape)
                Rotate(tex, side, i)
                local c = ns.db.mwArcColor or { 0.45, 0.78, 1 }
                tex:SetColorTexture(c[1], c[2], c[3], 1)
                s.ntex = tex
            end)
            if s.native then
                ns.Native.Show(s.native, false)
                ns.Native.ShowInCombat(s.native, function()
                    local db = ns.db
                    if ns.testMode or not Wanted(side) then return false end
                    local vis = db.look.mw and db.look.mw.vis or "always"
                    if db.locked and (vis == "hidden" or vis == "ooc") then return false end
                    f:Show()   -- the frame holding it must be visible before combat locks it
                    return true
                end)
            end
        end
    end
end

ns.MaelstromArcsSetIDs = function(ids)
    for _, f in pairs(arcs) do
        for _, s in ipairs(f.segs) do
            if s.native then ns.Native.SetIDs(s.native, ids) end
        end
    end
end

---------------------------------------------------------------------------
-- Update: which arcs show, and our own segments out of combat
---------------------------------------------------------------------------
local placedFor
local function Update()
    local db = ns.db
    local c = db.mwArcColor or {}
    local key = table.concat({ db.mwArcHeight or 0, db.mwArcThick or 0, c[1] or 0, c[2] or 0, c[3] or 0 }, ":")
    if placedFor ~= key then
        for _, f in pairs(arcs) do Place(f) end
        if not InCombatLockdown() then placedFor = key end
    end

    -- in combat the game-drawn segments show for the whole fight (switched on as it
    -- starts), so ours step aside then too: both at once let ours, read from a lagging
    -- source, keep segments lit after the stacks were spent (same as the lightning)
    local restricted = ((ns.AurasRestricted and ns.AurasRestricted()) or InCombatLockdown()) and not ns.testMode
    local stacks = ns.mwStacks
    local readable = not IsSecret(stacks) and type(stacks) == "number"
    local show = ns.testMode or not db.locked or ns.mwActive or UnitAffectingCombat("player") or not db.mwHideEmpty
    for side, f in pairs(arcs) do
        local on = Wanted(side) and show and ns.Allowed("mw")
        pcall(f.SetShown, f, on)
        for i, s in ipairs(f.segs) do
            -- ours light up when we can read the count; in combat the game draws instead
            s.lit:SetShown(on and not restricted and readable and stacks >= i)
            if s.native and not InCombatLockdown() then ns.Native.Show(s.native, false) end
        end
    end
end

local driver = CreateFrame("Frame")
driver:RegisterEvent("PLAYER_LOGIN")
driver:RegisterEvent("SPELLS_CHANGED")
driver:SetScript("OnEvent", function()
    if ns.db then BuildNative() end
end)
-- another profile: its colors and look
ns.OnProfileChanged(function() if not InCombatLockdown() then pcall(BuildNative) end end)
local tick = 0
driver:SetScript("OnUpdate", function(_, elapsed)
    if not ns.db then return end
    tick = tick + elapsed
    if tick < 0.05 then return end
    tick = 0
    pcall(Update)
end)
