-- Enhance Chamy Pack for WoW: Forever
--  * Blinking "NOT ATTACKING" / "TOO FAR" / "WRONG WAY" warnings (optional sound)
--  * Swing timer bar
--  * Cooldown tracker: countdown, "soon" warning, glow + sound + splash when ready;
--    icons in a row or placed freely (snapping to each other's edges)
-- Other files: TotemTracker, Maelstrom (+ Clearcasting, Flurry), Windfury, Procs
-- (proc icons, weapon imbue warning), Options (settings window).
-- Slash command: /ecp (opens the settings window)

local ADDON_NAME, ns = ...

local AUTO_ATTACK_ID = 6603
local GCD_SPELL_ID = 61304
local FONT_BIG = "Fonts\\MORPHEUS.TTF"
local FONTS = {
    ["Morpheus"]      = "Fonts\\MORPHEUS.TTF",
    ["Friz Quadrata"] = "Fonts\\FRIZQT__.TTF",
    ["Arial Narrow"]  = "Fonts\\ARIALN.TTF",
    ["Skurri"]        = "Fonts\\SKURRI.TTF",
}   -- the serif font used for the warnings

---------------------------------------------------------------------------
-- Settings
---------------------------------------------------------------------------
local DEFAULTS = {
    -- Default layout (Chamy's HUD): ready icons and alert text up top; under the
    -- character the attack warning, imbue warning and proc icons, then a column of totem
    -- bar, swing timer, cooldowns and consumables; Track Totems to the left.
    -- Offsets are from the screen center (taken from Chamy's own setup).
    statusPoint = { "CENTER", "CENTER", 3.3, -74 },
    swingPoint  = { "CENTER", "CENTER", -4.7, -263 },
    cdPoint     = { "CENTER", "CENTER", 0.3, -286.4 },
    splashPoint = { "CENTER", "CENTER", 15, 160 },
    bigPoint = { "CENTER", "CENTER", 0, 277.2 },   -- big "ready" icons (just above the alert text)
    -- Moving frames (Move frames): grid in the background, snapping on drop
    grid = true,             -- show a grid while frames are unlocked
    gridSize = 32,           -- grid spacing, counted out from the screen center
    gridSnap = true,         -- a dropped frame's center snaps to a nearby grid line
    frameSnap = true,        -- a dropped frame snaps to the screen center and other frames' edges/centers
    locked = true,
    enabled = true,
    showOutOfCombat = false,
    showAttacking = false,
    warnSound = "none",      -- sound when NOT ATTACKING / TOO FAR appears
    swingBar = true,
    swingAlways = true,   -- keep the swing bar on screen when you're not swinging (empty)
    swingWidth = 220,
    scale = 1.0,
    -- Display settings for each part (Settings > Display)
    -- vis: "always", "combat" (in combat only), "ooc" (out of combat only) or "hidden"
    look = {
        status = { vis = "combat", scale = 1, alpha = 1, font = "Friz Quadrata", size = 30, color = { 0.80, 0.07, 0.07 } },
        alert  = { vis = "combat", scale = 1, alpha = 1, font = "Friz Quadrata", size = 34, color = { 0.80, 0.07, 0.07 } },
        swing  = { vis = "combat", scale = 0.8, alpha = 1 },
        mw     = { vis = "always", scale = 1, alpha = 1 },
        cds    = { vis = "always", scale = 1, alpha = 0.6 },
        totems = { vis = "always", scale = 1, alpha = 1 },
    },
    spells = {},             -- tracked cooldowns: { id = 123, sound = "none" }
    soon = 3,                -- seconds left that count as "ready soon"
    splash = true,           -- big "<Spell> READY" text
    cdHideReady = false,     -- true = only show icons that are on cooldown
    -- One icon unit for the cooldown icons and the totem bar, so their rows line up (their
    -- own size / gap settings are set from these, allowing for each one's Size in the
    -- Display tab). Off: each keeps its own size and gap. Consumables have their own size.
    iconLink = true,
    iconSize = 32,
    iconGap = 1,
    cdIconSize = 32,
    cdLabels = false,        -- spell name under each cooldown icon
    cdGap = 1,               -- space between icons (row layout and snapping)
    cdLayout = "row",        -- "row" = centered row, "free" = drag each icon anywhere
    cdSnap = true,           -- free layout: snap a dropped icon to other icons' edges
    cdPos = {},              -- free layout: [spellID] = { x, y } of the icon's center from the group's center
    -- When a tracked skill becomes ready
    -- (each tracked skill has its own sound / channel / loudness / pop / big icon / text;
    --  these older shared settings only seed skills saved by older versions)
    cdAlertMode = "both",
    cdChannel = "SFX",       -- sound channel: its volume slider in the game's Audio settings controls these sounds
    cdLoud = 1,              -- 1-3: the sound is played this many times at once (louder)
    cdPop = true,
    cdBigIcon = true,
    cdInvert = false,        -- icon colors: false = ready in color, on cooldown grey; true = the other way round
    cdSeen = {},             -- [spellID] = cooldown in seconds, seen after you cast it (shared by every profile)
    seeded = false,          -- your spec's skills added on first login
    spec = "auto",           -- what this profile is for: "auto" (from your talents), "enhance", "elemental" or "resto"
}

ns.DEFAULTS = DEFAULTS

-- Built-in sounds: key, label, sound kit ID. Any sound kit number works too,
-- e.g. /ecp cd sound Stormstrike 8959. Sounds from SharedMedia (installed with DBM,
-- Details and many other addons) are added to the lists as well.
local SOUND_LIST = {
    { "wolf",        "Wolf howl",        1018 },
    { "readycheck",  "Ready check",      8960 },
    { "raidwarning", "Raid warning",     8959 },
    { "alarm",       "Alarm",            12889 },
    { "alarm2",      "Alarm 2",          12867 },
    { "whisper",     "Whisper",          3081 },
    { "ping",        "Map ping",         3175 },
    { "bossemote",   "Boss emote",       37666 },
    { "toast",       "Battle.net toast", 18019 },
    { "invite",      "Group invite",     880 },
    { "levelup",     "Level up",         888 },
    { "auction",     "Auction house",    5274 },
    { "epic",        "Epic loot",        31578 },
    { "legendary",   "Legendary loot",   63971 },
}
local SOUNDS, SOUND_LABEL = {}, {}
for _, s in ipairs(SOUND_LIST) do
    SOUNDS[s[1]] = s[3]
    SOUND_LABEL[s[1]] = s[2]
end

ns.SOUNDS = SOUNDS

-- LibSharedMedia, if another addon loaded it (DBM, Details, ...)
local function SharedMedia()
    local LS = _G.LibStub
    if not LS then return nil end
    local ok, lib = pcall(LS, "LibSharedMedia-3.0", true)
    if ok then return lib end
    return nil
end

-- Every sound choice for the settings window: "none", the built-ins, then "lsm:<name>"
ns.SoundChoices = function()
    local list = { "none" }
    for _, s in ipairs(SOUND_LIST) do list[#list + 1] = s[1] end
    local lib = SharedMedia()
    if lib then
        local ok, names = pcall(lib.List, lib, "sound")
        if ok and type(names) == "table" then
            for _, name in ipairs(names) do
                if name ~= "None" then list[#list + 1] = "lsm:" .. name end
            end
        end
    end
    return list
end

ns.SoundLabel = function(v)
    if v == nil or v == "none" then return "None" end
    if type(v) == "string" and v:sub(1, 4) == "lsm:" then return v:sub(5) end
    return SOUND_LABEL[v] or tostring(v)
end

ns.FONT_NAMES = { "Morpheus", "Friz Quadrata", "Arial Narrow", "Skurri" }

local db
local loggedIn = false   -- set at PLAYER_LOGIN; declared up here so every function below sees it

local function CopyDefaults(src, dst)
    for k, v in pairs(src) do
        if type(v) == "table" then
            if type(dst[k]) ~= "table" then dst[k] = {} end
            CopyDefaults(v, dst[k])
        elseif dst[k] == nil then
            dst[k] = v
        end
    end
end

local function Print(msg)
    print("|cff0070ddEnhance Chamy Pack|r: " .. msg)
end

---------------------------------------------------------------------------
-- API helpers (work on old and new clients)
---------------------------------------------------------------------------
local function SpellInfo(spell)
    if C_Spell and C_Spell.GetSpellInfo then
        local i = C_Spell.GetSpellInfo(spell)
        if i then return i.name, i.iconID, i.spellID end
        return nil
    end
    local name, _, icon, _, _, _, id = GetSpellInfo(spell)
    return name, icon, id
end

local function GetCD(id)
    if C_Spell and C_Spell.GetSpellCooldown then
        local c = C_Spell.GetSpellCooldown(id)
        if c then return c.startTime or 0, c.duration or 0, c.isEnabled ~= false end
        return 0, 0, true
    end
    local s, d, e = GetSpellCooldown(id)
    return s or 0, d or 0, e ~= 0 and e ~= false
end

local function IsUsable(id)
    local f = (C_Spell and C_Spell.IsSpellUsable) or IsUsableSpell
    if not f then return true, false end
    local usable, noMana = f(id)
    return usable, noMana
end

local function SpellInRange(id)
    local r
    if C_Spell and C_Spell.IsSpellInRange then
        r = C_Spell.IsSpellInRange(id, "target")
    elseif IsSpellInRange then
        local name = SpellInfo(id)
        if name then r = IsSpellInRange(name, "target") end
    end
    if r == true or r == 1 then return true end
    if r == false or r == 0 then return false end
    return nil
end

local function IsCurrent(spellID)
    local f = (C_Spell and C_Spell.IsCurrentSpell) or IsCurrentSpell
    if not f then return false end
    local ok, r = pcall(f, spellID)
    return ok and r and true or false
end

-- WoW: Forever runs on the modern client, which can hide ("secret") buff and cooldown
-- values from addons during combat. Never do math on those; hand them to widgets instead.
local function IsSecret(v)
    return issecretvalue ~= nil and issecretvalue(v) or false
end
ns.IsSecret = IsSecret

-- Spells cast on enemies; when the game can't say, treat it as one
local function IsHarmful(id)
    local f = (C_Spell and C_Spell.IsSpellHarmful) or IsHarmfulSpell
    if not f then return true end
    local ok, r = pcall(f, id)
    if not ok or IsSecret(r) or r == nil then return true end
    return r == true or r == 1
end

-- channel: "Master", "SFX", "Dialog", "Ambience" or "Music" (each has its own volume
-- slider in the game's Audio settings). times: 1-3 copies at once = louder. WoW gives
-- addons no volume control per sound, so these two are how loudness is set.
local CHANNELS = { Master = true, SFX = true, Dialog = true, Ambience = true, Music = true }
local function PlayAlert(sound, channel, times)
    if not sound or sound == "none" then return end
    channel = CHANNELS[channel] and channel or "Master"
    times = math.max(1, math.min(3, math.floor(tonumber(times) or 1)))
    local play
    if type(sound) == "string" and sound:sub(1, 4) == "lsm:" then
        local lib = SharedMedia()
        local ok, path = false, nil
        if lib then ok, path = pcall(lib.Fetch, lib, "sound", sound:sub(5), true) end
        if ok and path then play = function() PlaySoundFile(path, channel) end end
    else
        local id = SOUNDS[sound] or tonumber(sound)
        if id then
            play = function() PlaySound(id, channel, false) end
        elseif type(sound) == "string" and sound:find("\\") then
            play = function() PlaySoundFile(sound, channel) end
        end
    end
    if play then
        for _ = 1, times do pcall(play) end
    end
end

-- A sound setting saved as t[key], with its channel in t[key .. "Channel"] and its
-- loudness in t[key .. "Loud"] (e.g. warnSound, warnSoundChannel, warnSoundLoud)
local function PlaySetting(t, key)
    if not t then return end
    PlayAlert(t[key], t[key .. "Channel"], t[key .. "Loud"])
end
ns.PlaySetting = PlaySetting

---------------------------------------------------------------------------
-- Fade in + grow animation (ready skills, proc icons)
---------------------------------------------------------------------------
local function ScaleAnim(g, from, to, duration, order)
    local a = g:CreateAnimation("Scale")
    if a.SetScaleFrom then
        a:SetScaleFrom(from, from)
        a:SetScaleTo(to, to)
    else
        a:SetFromScale(from, from)
        a:SetToScale(to, to)
    end
    a:SetDuration(duration)
    a:SetOrder(order)
    if a.SetSmoothing then a:SetSmoothing("OUT") end
    return a
end

local function AlphaAnim(g, from, to, duration, order)
    local a = g:CreateAnimation("Alpha")
    a:SetFromAlpha(from)
    a:SetToAlpha(to)
    a:SetDuration(duration)
    a:SetOrder(order)
    return a
end

-- The frame fades in while it grows from half size to full size
local function PopIn(f)
    if not f.popIn then
        f.popIn = f:CreateAnimationGroup()
        AlphaAnim(f.popIn, 0, 1, 0.3, 1)
        ScaleAnim(f.popIn, 0.4, 1, 0.3, 1)
    end
    f.popIn:Stop()
    f.popIn:Play()
end
ns.PopIn = PopIn

local function FormatTime(sec)
    if sec >= 3600 then return string.format("%dh", math.floor(sec / 3600 + 0.5)) end
    if sec >= 60 then return string.format("%dm", math.floor(sec / 60 + 0.5)) end
    return string.format("%d", math.ceil(sec))
end

local function HostileTarget()
    return UnitExists("target") and UnitCanAttack("player", "target") and not UnitIsDeadOrGhost("target")
end

---------------------------------------------------------------------------
-- Movable frames
---------------------------------------------------------------------------
local movables = {}

---------------------------------------------------------------------------
-- Grid + snapping while frames are unlocked
---------------------------------------------------------------------------
local SNAP_DIST = 10   -- screen units: closer than this snaps
local grid             -- full-screen grid (built the first time it's shown)
local guideV, guideH   -- gold lines showing what a dragged frame will snap to

local function BuildGrid()
    grid = CreateFrame("Frame", nil, UIParent)
    grid:SetAllPoints(UIParent)
    grid:SetFrameStrata("BACKGROUND")
    grid:EnableMouse(false)
    grid.lines = {}
    local function Guide()
        local t = UIParent:CreateTexture(nil, "OVERLAY")
        t:SetColorTexture(0.984, 0.820, 0.471, 0.9)
        t:Hide()
        return t
    end
    guideV, guideH = Guide(), Guide()
end

-- Lines every gridSize units out from the screen center; the center lines are gold
local function DrawGrid()
    if not grid then BuildGrid() end
    local W, H = UIParent:GetWidth(), UIParent:GetHeight()
    local g = math.max(8, db.gridSize or 32)
    local key = W .. "x" .. H .. ":" .. g
    if grid.key == key then return end
    grid.key = key
    for _, t in ipairs(grid.lines) do t:Hide() end
    local n = 0
    local function Line(vertical, pos, center, major)
        n = n + 1
        local t = grid.lines[n]
        if not t then
            t = grid:CreateTexture(nil, "BACKGROUND")
            grid.lines[n] = t
        end
        t:ClearAllPoints()
        if vertical then
            t:SetPoint("TOPLEFT", grid, "TOPLEFT", pos, 0)
            t:SetPoint("BOTTOMLEFT", grid, "BOTTOMLEFT", pos, 0)
            t:SetWidth(center and 2 or 1)
        else
            t:SetPoint("BOTTOMLEFT", grid, "BOTTOMLEFT", 0, pos)
            t:SetPoint("BOTTOMRIGHT", grid, "BOTTOMRIGHT", 0, pos)
            t:SetHeight(center and 2 or 1)
        end
        if center then
            t:SetColorTexture(0.984, 0.820, 0.471, 0.55)
        else
            t:SetColorTexture(1, 1, 1, major and 0.16 or 0.07)
        end
        t:Show()
    end
    for i = 0, math.ceil(W / 2 / g) do
        for _, side in ipairs(i == 0 and { 1 } or { 1, -1 }) do
            local x = W / 2 + side * i * g
            if x >= 0 and x <= W then Line(true, x, i == 0, i % 4 == 0) end
        end
    end
    for i = 0, math.ceil(H / 2 / g) do
        for _, side in ipairs(i == 0 and { 1 } or { 1, -1 }) do
            local y = H / 2 + side * i * g
            if y >= 0 and y <= H then Line(false, y, i == 0, i % 4 == 0) end
        end
    end
end

local function ShowGrid(on)
    if on then
        DrawGrid()
        grid:Show()
    elseif grid then
        grid:Hide()
    end
end

-- A frame's edges in screen units
local function Rect(f)
    local l, r, t, b = f:GetLeft(), f:GetRight(), f:GetTop(), f:GetBottom()
    if not (l and r and t and b) then return nil end
    local s = f:GetScale()
    return l * s, r * s, t * s, b * s
end

-- How far to move so one of "mine" lands on the nearest target (0 if none is close)
local function SnapAxis(mine, targets)
    local bestD, at
    for _, m in ipairs(mine) do
        for _, t in ipairs(targets) do
            local d = t - m
            if math.abs(d) <= SNAP_DIST and (not bestD or math.abs(d) < math.abs(bestD)) then
                bestD, at = d, t
            end
        end
    end
    return bestD or 0, at
end

-- Where a dropped frame should go: its edges or center line up with the screen center
-- or another frame's edges / center; otherwise its center goes to a nearby grid line.
-- Returns the move (dx, dy) and the lines it snapped to (for the gold guides).
local function ComputeSnap(frame)
    if IsShiftKeyDown() then return 0, 0 end   -- Shift: place freely
    local l, r, t, b = Rect(frame)
    if not l then return 0, 0 end
    local cx, cy = (l + r) / 2, (t + b) / 2
    local W, H = UIParent:GetWidth(), UIParent:GetHeight()
    local dx, dy, ax, ay = 0, 0, nil, nil
    if db.frameSnap then
        local xs, ys = { W / 2 }, { H / 2 }
        for f in pairs(movables) do
            if f ~= frame and f:IsShown() then
                local fl, fr, ft, fb = Rect(f)
                if fl then
                    xs[#xs + 1], xs[#xs + 2], xs[#xs + 3] = fl, fr, (fl + fr) / 2
                    ys[#ys + 1], ys[#ys + 2], ys[#ys + 3] = ft, fb, (ft + fb) / 2
                end
            end
        end
        dx, ax = SnapAxis({ cx, l, r }, xs)
        dy, ay = SnapAxis({ cy, t, b }, ys)
    end
    if db.grid and db.gridSnap then
        local g = math.max(8, db.gridSize or 32)
        if not ax then
            local gx = W / 2 + math.floor((cx - W / 2) / g + 0.5) * g
            if math.abs(gx - cx) <= SNAP_DIST then dx, ax = gx - cx, gx end
        end
        if not ay then
            local gy = H / 2 + math.floor((cy - H / 2) / g + 0.5) * g
            if math.abs(gy - cy) <= SNAP_DIST then dy, ay = gy - cy, gy end
        end
    end
    return dx, dy, ax, ay
end

local function ShowGuides(ax, ay)
    if not guideV then BuildGrid() end
    if ax then
        guideV:ClearAllPoints()
        guideV:SetPoint("TOPLEFT", UIParent, "TOPLEFT", ax, 0)
        guideV:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", ax, 0)
        guideV:SetWidth(1)
        guideV:Show()
    else
        guideV:Hide()
    end
    if ay then
        guideH:ClearAllPoints()
        guideH:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 0, ay)
        guideH:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", 0, ay)
        guideH:SetHeight(1)
        guideH:Show()
    else
        guideH:Hide()
    end
end

local function MakeMovable(frame, key, label, lookKey)
    frame.lookKey = lookKey
    frame:SetMovable(true)
    frame:SetClampedToScreen(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", function(self)
        self:StartMoving()
        -- while dragging, show the lines it would snap to
        self.snapWatch = self.snapWatch or CreateFrame("Frame", nil, self)
        self.snapWatch:SetScript("OnUpdate", function()
            local _, _, ax, ay = ComputeSnap(self)
            ShowGuides(ax, ay)
        end)
    end)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        if self.snapWatch then self.snapWatch:SetScript("OnUpdate", nil) end
        ShowGuides(nil, nil)
        -- Save the frame's center in screen (UIParent) units, not in the frame's own
        -- scaled units, so changing its Size later grows it in place instead of moving it.
        local s = self:GetScale()
        local cx, cy = self:GetCenter()
        if cx and cy then
            local dx, dy = ComputeSnap(self)
            cx, cy = cx * s + dx, cy * s + dy
            db[movables[self] or key] = { "CENTER", "BOTTOMLEFT", cx, cy - (self.yShift or 0) }
            self:ClearAllPoints()
            self:SetPoint("CENTER", UIParent, "BOTTOMLEFT", cx / s, cy / s)
        else
            local point, _, relPoint, x, y = self:GetPoint()
            db[movables[self] or key] = { point, relPoint, x * s, y * s - (self.yShift or 0) }
        end
    end)
    frame.bg = frame:CreateTexture(nil, "BACKGROUND")
    frame.bg:SetAllPoints()
    frame.bg:SetColorTexture(0, 0.6, 1, 0.25)
    frame.bg:Hide()
    frame.moveLabel = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    frame.moveLabel:SetPoint("BOTTOM", frame, "TOP", 0, 1)
    frame.moveLabel:SetText(label)
    frame.moveLabel:Hide()
    movables[frame] = key
end

-- Let a child (an icon) drag its parent frame, so you can grab a frame anywhere
local function ForwardDrag(child, parent)
    child:RegisterForDrag("LeftButton")
    child:SetScript("OnDragStart", function()
        if db and not db.locked then parent:GetScript("OnDragStart")(parent) end
    end)
    child:SetScript("OnDragStop", function()
        if db and not db.locked then parent:GetScript("OnDragStop")(parent) end
    end)
end

local function ResetPositions()
    for _, key in pairs(movables) do
        local d = DEFAULTS[key]
        db[key] = { d[1], d[2], d[3], d[4] }
    end
    -- the default spots are Chamy's layout (DEFAULTS); Line up is no longer applied here
end

-- A frame that saves its spot under another key (the Maelstrom bar and the lightning
-- keep separate spots)
ns.SetMovableKey = function(frame, key) if movables[frame] then movables[frame] = key end end

ns.Print, ns.PlayAlert, ns.FormatTime, ns.MakeMovable = Print, PlayAlert, FormatTime, MakeMovable
ns.ForwardDrag = ForwardDrag

---------------------------------------------------------------------------
-- 1) Status warning (NOT ATTACKING / TOO FAR)
---------------------------------------------------------------------------
local status = CreateFrame("Frame", "EnhanceChamyPackStatusFrame", UIParent)
status:SetSize(300, 70)
status:SetFrameStrata("HIGH")

status.text = status:CreateFontString(nil, "OVERLAY")
status.text:SetFont(FONT_BIG, 30, "THICKOUTLINE")
status.text:SetShadowOffset(2, -2)
status.text:SetShadowColor(0, 0, 0, 1)
status.text:SetPoint("CENTER")
status.text:SetJustifyH("CENTER")

status.blink = status.text:CreateAnimationGroup()
status.blink:SetLooping("BOUNCE")
do
    local a = status.blink:CreateAnimation("Alpha")
    a:SetFromAlpha(1)
    a:SetToAlpha(0.2)
    a:SetDuration(0.4)
end

local autoAttacking = false
local tooFarUntil, wrongWayUntil = 0, 0
local attackSlot
local testMode = false
local warningShown, lastWarnSound = false, 0

---------------------------------------------------------------------------
-- Spec: Enhancement, Elemental or Restoration. A profile can name one, or follow your
-- talents ("auto": the tree with the most points). The melee parts (attack warnings,
-- swing timer, Maelstrom Weapon, Windfury) are for Enhancement only.
---------------------------------------------------------------------------
local SPEC_TREES = { "elemental", "enhance", "resto" }   -- the Shaman talent trees, in the game's order
ns.SPEC_LABELS = { auto = "Auto (from talents)", enhance = "Enhancement", elemental = "Elemental", resto = "Restoration" }
local detectedSpec

-- The talent tree with the most points (nil with no points spent)
local function DetectSpec()
    if not (GetNumTalentTabs and GetTalentTabInfo) then return nil end
    local best, bestPts = nil, 0
    for i = 1, math.min(#SPEC_TREES, GetNumTalentTabs() or 0) do
        local r = { pcall(GetTalentTabInfo, i) }
        if r[1] then
            -- newer clients: id, name, description, icon, pointsSpent; older: name, icon, pointsSpent
            local pts = r[6]
            if type(pts) ~= "number" or ns.IsSecret(pts) then pts = r[4] end
            if type(pts) == "number" and not ns.IsSecret(pts) and pts > bestPts then
                best, bestPts = SPEC_TREES[i], pts
            end
        end
    end
    return best
end

-- The spec the pack works for right now
function ns.Spec()
    local s = db and db.spec
    if s and s ~= "auto" and ns.SPEC_LABELS[s] then return s end
    return detectedSpec or "enhance"
end
ns.DetectedSpec = function() return detectedSpec end

-- Parts that only make sense for one spec
local SPEC_ONLY = { status = "enhance", swing = "enhance", mw = "enhance", wf = "enhance" }
function ns.SpecUses(part)
    local only = SPEC_ONLY[part]
    return not only or ns.Spec() == only
end

-- Should this part be visible right now?
-- (Display: always / in combat only / out of combat only / hidden)
local function Allowed(key)
    -- Non-Shamans get the totem tracker only
    if not ns.isShaman and key ~= "totems" then return false end
    -- a part your spec doesn't use stays hidden, even while moving frames
    if not ns.SpecUses(key) then return false end
    if not db.locked or testMode then return true end
    local l = db.look[key]
    local v = l and l.vis or "always"
    if v == "hidden" then return false end
    if v == "combat" then return UnitAffectingCombat("player") and true or false end
    if v == "ooc" then return not UnitAffectingCombat("player") end
    return true
end
ns.Allowed = Allowed

local function ColorCode(c)
    return string.format("|cff%02x%02x%02x", c[1] * 255, c[2] * 255, c[3] * 255)
end

local function FontFor(l)
    return FONTS[l.font] or FONT_BIG
end
ns.FontFor = FontFor

-- Proc alert style: "text", "icon" or "both". Text shows for "text" and "both".
local function TextStyle(style) return style ~= "icon" end

local function FindAttackSlot()
    attackSlot = nil
    for slot = 1, 180 do
        local actionType, id = GetActionInfo(slot)
        if actionType == "spell" and id == AUTO_ATTACK_ID then
            attackSlot = slot
            return
        end
    end
end

local function MeleeRangeCheck()
    if attackSlot and IsActionInRange then
        local r = IsActionInRange(attackSlot)
        if r == true or r == 1 then return true end
        if r == false or r == 0 then return false end
    end
    return nil
end

local function IsAttacking()
    if autoAttacking or IsCurrent(AUTO_ATTACK_ID) then return true end
    if IsAutoRepeatSpell and IsAutoRepeatSpell("Auto Shot") then return true end
    return false
end

local function SetStatus(text, blink)
    if not text then
        status.blink:Stop()
        status.text:SetAlpha(1)
        if db.locked then
            status.text:SetText("")
        else
            status.text:SetText("|cff993333NOT ATTACKING|r")   -- sample so you can see where it sits
        end
        status:SetShown(not db.locked)
        warningShown = false
        return
    end
    status.text:SetText(text)
    status:Show()
    if blink then
        if not status.blink:IsPlaying() then status.blink:Play() end
        if not warningShown and GetTime() - lastWarnSound > 3 then
            PlaySetting(db, "warnSound")
            lastWarnSound = GetTime()
        end
        warningShown = true
    else
        status.blink:Stop()
        status.text:SetAlpha(1)
        warningShown = false
    end
end

local RED, YELLOW, GREEN = "|cffcc1111", "|cffffdd00", "|cff33ff33"

local function UpdateStatus()
    if not Allowed("status") then
        status.blink:Stop()
        status:Hide()
        warningShown = false
        return
    end
    local RED = ColorCode(db.look.status.color)
    if testMode then
        SetStatus(RED .. "NOT ATTACKING|r\n" .. RED .. "TOO FAR|r", true)
        return
    end
    if not db.enabled or not HostileTarget() then
        SetStatus(nil)
        return
    end
    local attacking = IsAttacking()
    if not (UnitAffectingCombat("player") or attacking or db.showOutOfCombat) then
        SetStatus(nil)
        return
    end

    local now = GetTime()
    local inRange = MeleeRangeCheck()
    local tooFar
    if inRange ~= nil then tooFar = not inRange else tooFar = now < tooFarUntil end
    local wrongWay = now < wrongWayUntil and not tooFar

    local lines = {}
    if not attacking then lines[#lines + 1] = RED .. "NOT ATTACKING|r" end
    if tooFar then lines[#lines + 1] = RED .. "TOO FAR|r" end
    if wrongWay then lines[#lines + 1] = YELLOW .. "WRONG WAY|r" end

    if #lines > 0 then
        SetStatus(table.concat(lines, "\n"), true)
    elseif db.showAttacking then
        SetStatus(GREEN .. "ATTACKING|r", false)
    else
        SetStatus(nil)
    end
end

---------------------------------------------------------------------------
-- 2) Swing timer
---------------------------------------------------------------------------
local swing = CreateFrame("StatusBar", "EnhanceChamyPackSwingBar", UIParent)
swing:SetSize(220, 16)
swing:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
swing:SetStatusBarColor(0.85, 0.85, 0.85)
swing:SetMinMaxValues(0, 1)
swing.back = swing:CreateTexture(nil, "BACKGROUND", nil, 1)
swing.back:SetAllPoints()
swing.back:SetColorTexture(0, 0, 0, 0.6)
swing.spark = swing:CreateTexture(nil, "OVERLAY")
swing.spark:SetTexture("Interface\\CastingBar\\UI-CastingBar-Spark")
swing.spark:SetBlendMode("ADD")
swing.spark:SetSize(16, 32)
swing.left = swing:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
swing.left:SetPoint("LEFT", 4, 0)
swing.right = swing:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
swing.right:SetPoint("RIGHT", -4, 0)

local lastSwing, swingSpeed = 0, 0

local function UpdateSwing()
    if not db.swingBar or not Allowed("swing") then swing:Hide() return end
    if testMode then
        swingSpeed, lastSwing = 2.2, GetTime() - ((GetTime() % 2.2))
    end
    local now = GetTime()
    local active = swingSpeed > 0 and (IsAttacking() or testMode) and now - lastSwing < swingSpeed * 2
    if not active then
        -- not swinging: an empty bar showing your weapon speed (or hidden)
        if not db.locked then
            swing:SetValue(0.5)
        else
            swing:SetValue(0)
        end
        swing.spark:Hide()
        swing.left:SetText("")
        local ok, speed = pcall(UnitAttackSpeed, "player")
        swing.right:SetText(ok and type(speed) == "number" and not ns.IsSecret(speed) and string.format("%.1f", speed) or "")
        swing:SetShown(db.swingAlways or not db.locked)
        return
    end
    swing.spark:Show()
    local elapsed = math.min(now - lastSwing, swingSpeed)
    swing:SetValue(elapsed / swingSpeed)
    swing.spark:SetPoint("CENTER", swing, "LEFT", swing:GetWidth() * elapsed / swingSpeed, 0)
    swing.left:SetText(string.format("%.2f", elapsed))
    swing.right:SetText(string.format("%.1f", swingSpeed))
    swing:Show()
end

---------------------------------------------------------------------------
-- 3) Cooldown tracker
---------------------------------------------------------------------------
local cds = CreateFrame("Frame", "EnhanceChamyPackCooldownFrame", UIParent)
cds:SetSize(200, 44)
cds:SetFrameStrata("MEDIUM")
cds.hint = cds:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
cds.hint:SetPoint("TOP", cds, "BOTTOM", 0, -4)
cds.hint:SetText("Drag spells from your spellbook here. Right-click an icon to remove it.")
cds.hint:Hide()

-- Splash text for "<Spell> READY"
-- Alert text area: "<Skill> READY" and "MAELSTROM READY" lines, all in one place,
-- blinking for as long as they're true (until you use the skill / spend the stacks).
local splash = CreateFrame("Frame", "EnhanceChamyPackAlertFrame", UIParent)
splash:SetSize(420, 44)
splash:SetFrameStrata("HIGH")
splash.content = CreateFrame("Frame", nil, splash)
splash.content:SetAllPoints()
splash.blink = splash.content:CreateAnimationGroup()
splash.blink:SetLooping("BOUNCE")
do
    local a = splash.blink:CreateAnimation("Alpha")
    a:SetFromAlpha(1)
    a:SetToAlpha(0.25)
    a:SetDuration(0.45)
end

local alertRows = {}
local function AlertRow(i)
    if alertRows[i] then return alertRows[i] end
    local r = CreateFrame("Frame", nil, splash.content)
    r:SetSize(420, 40)
    -- Invisible bar: when the game hides the real number in combat, the game itself
    -- fills this bar, and the text is only visible across the filled part.
    r.sb = CreateFrame("StatusBar", nil, r)
    r.sb:SetAllPoints()
    r.sb:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    r.sb:SetStatusBarColor(0, 0, 0, 0)
    r.clip = CreateFrame("Frame", nil, r)
    if r.clip.SetClipsChildren then r.clip:SetClipsChildren(true) end
    r.text = r.clip:CreateFontString(nil, "OVERLAY")
    r.text:SetPoint("CENTER", r, "CENTER")
    r.text:SetShadowOffset(2, -2)
    alertRows[i] = r
    return r
end

local function SetRowClip(r, byBar)
    r.clip:ClearAllPoints()
    r.clip:SetPoint("TOPLEFT", r, "TOPLEFT")
    if byBar then
        r.clip:SetPoint("BOTTOMRIGHT", r.sb:GetStatusBarTexture(), "BOTTOMRIGHT")
    else
        r.clip:SetPoint("BOTTOMRIGHT", r, "BOTTOMRIGHT")
    end
end

local readyAlerts = {}   -- names of tracked skills that are ready right now
local flashes = {}       -- short one-off alerts, e.g. "WINDFURY!" = time it ends
ns.Flash = function(text, seconds) flashes[text] = GetTime() + (seconds or 1.2) end

local function UpdateAlerts()
    if not Allowed("alert") then
        splash.blink:Stop()
        splash:Hide()
        return
    end
    local l = db.look.alert
    local font, size, c = FontFor(l), l.size, l.color
    local n = 0
    local function NextRow(text, byBar)
        n = n + 1
        local r = AlertRow(n)
        r:SetSize(420, size + 8)
        r:ClearAllPoints()
        r:SetPoint("TOP", splash.content, "TOP", 0, -(n - 1) * (size + 8))
        r.text:SetFont(font, size, "THICKOUTLINE")
        r.text:SetTextColor(c[1], c[2], c[3])
        r.text:SetText(text)
        SetRowClip(r, byBar)
        r:Show()
        return r
    end

    local now = GetTime()
    for text, ends in pairs(flashes) do
        if now < ends then NextRow(text) else flashes[text] = nil end
    end
    if testMode or not db.locked then
        NextRow("MAELSTROM READY")
        NextRow("STORMSTRIKE READY")
    else
        if db.mwEnabled and db.mwSplash and TextStyle(db.mwStyle) then
            if ns.mwFull then
                NextRow("MAELSTROM READY")
            elseif ns.mwSecret and ns.mwActive then
                -- count hidden and the Lightning Bolt check can't tell: the game fills
                -- an invisible bar and the text shows only across the filled part
                local r = NextRow("MAELSTROM READY", true)
                local at = math.min(5, math.max(1, tonumber(db.mwAlertAt) or 5))
                r.sb:SetMinMaxValues(at - 1, at)
                pcall(r.sb.SetValue, r.sb, ns.mwStacks)
            end
        end
        if db.ccAlert and ns.ccActive and TextStyle(db.ccStyle) then NextRow("CLEARCASTING") end
        if db.flAlert and ns.flActive and TextStyle(db.flStyle) then NextRow("FLURRY") end
        -- procs found on your talents / gear and switched on (Settings > Procs / On-Use)
        for _, p in ipairs(ns.ProcExtras and ns.ProcExtras() or {}) do
            if ns.procActive and ns.procActive[p.key] and TextStyle(p.style) then NextRow(string.upper(p.name)) end
        end
        for _, name in ipairs(readyAlerts) do NextRow(string.upper(name) .. " READY") end
    end
    for i = n + 1, #alertRows do alertRows[i]:Hide() end
    splash:SetHeight(math.max(44, n * (size + 8)))
    if n > 0 then
        splash:Show()
        if not splash.blink:IsPlaying() then splash.blink:Play() end
    else
        splash.blink:Stop()
        splash:SetShown(not db.locked)
    end
end

-- Big "ready" icons: the skill's icon fades in and grows just above the alert text,
-- stays a moment, then fades out while growing a little more
local BIG = 72
local bigHolder = CreateFrame("Frame", "EnhanceChamyPackReadyIcons", UIParent)
bigHolder:SetSize(3 * (BIG + 12) - 12, BIG)   -- room for three side by side
bigHolder:SetFrameStrata("HIGH")
bigHolder:SetPoint("CENTER", UIParent, "CENTER", 0, 215)
-- its own spot: Move frames > "Ready icons" (size / opacity follow the Alert text)
MakeMovable(bigHolder, "bigPoint", "Ready icons", "alert")
local bigIcons = {}
local bigSeq = 0

-- Where each showing icon belongs: one is centered; two or more form a centered row
-- in the order they came up. Icons glide there (OnUpdate below) instead of jumping.
local function PlaceBig()
    local busy = {}
    for _, b in ipairs(bigIcons) do
        if b.busy then busy[#busy + 1] = b end
    end
    table.sort(busy, function(a, b) return (a.started or 0) < (b.started or 0) end)
    local step = BIG + 12
    local first = -(#busy - 1) * step / 2
    for i, b in ipairs(busy) do b.tx = first + (i - 1) * step end
end
bigHolder:SetScript("OnUpdate", function(_, elapsed)
    local k = math.min(1, elapsed * 12)
    for _, b in ipairs(bigIcons) do
        if b.busy and b.tx and b.x ~= b.tx then
            b.x = b.x + (b.tx - b.x) * k
            if math.abs(b.tx - b.x) < 0.5 then b.x = b.tx end
            b:ClearAllPoints()
            b:SetPoint("CENTER", bigHolder, "CENTER", b.x, 0)
        end
    end
end)

local function NewBigIcon()
    local f = CreateFrame("Frame", nil, bigHolder)
    f:SetSize(BIG, BIG)
    f:Hide()
    f.glow = f:CreateTexture(nil, "BACKGROUND")
    f.glow:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
    f.glow:SetBlendMode("ADD")
    f.glow:SetVertexColor(1, 0.85, 0.2)
    f.glow:SetPoint("CENTER")
    f.glow:SetSize(BIG * 1.9, BIG * 1.9)
    f.border = f:CreateTexture(nil, "BORDER")
    f.border:SetPoint("TOPLEFT", -2, 2)
    f.border:SetPoint("BOTTOMRIGHT", 2, -2)
    f.border:SetColorTexture(0, 0, 0, 1)
    f.icon = f:CreateTexture(nil, "ARTWORK")
    f.icon:SetAllPoints()
    f.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    f.anim = f:CreateAnimationGroup()
    AlphaAnim(f.anim, 0, 1, 0.3, 1)
    ScaleAnim(f.anim, 0.4, 1, 0.3, 1)
    AlphaAnim(f.anim, 1, 1, 0.8, 2)      -- hold
    AlphaAnim(f.anim, 1, 0, 0.4, 3)
    ScaleAnim(f.anim, 1, 1.4, 0.4, 3)
    f.anim:SetScript("OnFinished", function()
        f:Hide()
        f.busy = nil
        PlaceBig()   -- the rest close the gap
    end)
    return f
end

local function ShowBigReady(icon)
    if not Allowed("alert") then return end
    local f
    for _, b in ipairs(bigIcons) do
        if not b.busy then f = b break end
    end
    if not f then
        if #bigIcons >= 5 then return end
        f = NewBigIcon()
        bigIcons[#bigIcons + 1] = f
    end
    f.busy = true
    f.icon:SetTexture(icon or 134400)
    -- every icon spawns in the middle; when more than one is up, they slide apart into a
    -- centered row (oldest on the left), so a new one never lands on top of another
    bigSeq = bigSeq + 1
    f.started = bigSeq
    f.x = 0
    f:ClearAllPoints()
    f:SetPoint("CENTER", bigHolder, "CENTER", 0, 0)
    PlaceBig()
    f:Show()
    f.anim:Stop()
    f.anim:Play()
end

-- Does this tracked skill get a blinking READY alert? (default: Stormstrike only)
local function AlertOn(entry, name)
    if entry.alert == nil then return name == "Stormstrike" end
    return entry.alert
end

-- Every tracked skill has its own ready alert (Settings > Cooldowns > a skill's Options):
--   sound, channel, loud    the sound and how loud
--   pop                     the icon on the tracker fades in and grows
--   big                     a big icon above the alert text: fades in, grows and fades away
--   text                    blinking "<SKILL> READY" text
-- Skills saved by older versions get theirs from the old shared settings, once.
local function SkillAlert(entry)
    if entry.big == nil then
        local mode = entry.mode or db.cdAlertMode or "both"
        local on = AlertOn(entry, (SpellInfo(entry.id)))
        local visual = mode ~= "sound"
        entry.pop = visual and db.cdPop ~= false
        entry.big = visual and on and db.cdBigIcon ~= false
        entry.text = visual and on and db.splash ~= false
        if mode == "visual" then entry.sound = "none" end
        entry.channel = entry.channel or db.cdChannel or "Master"
        entry.loud = entry.loud or db.cdLoud or 1
        entry.mode, entry.alert = nil, nil
    end
    entry.sound = entry.sound or "none"
    entry.channel = entry.channel or "Master"
    entry.loud = entry.loud or 1
    return entry
end
ns.SkillAlert = SkillAlert

local cdIcons = {}
local RebuildCooldowns -- forward
local SeedEnhancement  -- forward
local DropCDIcon       -- forward (free layout drag)

local function RemoveSpell(index)
    local entry = table.remove(db.spells, index)
    if entry then Print("stopped tracking " .. (SpellInfo(entry.id) or entry.id)) end
    RebuildCooldowns()
end

local function AddSpell(spell)
    local name, _, id = SpellInfo(spell)
    if not id then
        Print("couldn't find spell: " .. tostring(spell) .. " (check spelling, or drag it from the spellbook)")
        return
    end
    for _, e in ipairs(db.spells) do
        if e.id == id or SpellInfo(e.id) == name then Print(name .. " is already tracked") return end
    end
    local ss = name == "Stormstrike"
    table.insert(db.spells, { id = id, sound = "none", channel = "Master", loud = 1, pop = true, big = ss, text = ss })
    Print("now tracking " .. name .. ". Add a sound with: /ecp cd sound " .. name .. " readycheck")
    RebuildCooldowns()
end

-- Reorder: move the tracked skill at "from" to position "to" (Settings > Cooldowns list)
local function MoveSpell(from, to)
    local n = #db.spells
    if not (from and to) or from < 1 or from > n then return end
    to = math.max(1, math.min(n, to))
    if from == to then return end
    local e = table.remove(db.spells, from)
    table.insert(db.spells, to, e)
    RebuildCooldowns()
end

local function FindSpellIndex(text)
    text = (text or ""):lower()
    for i, e in ipairs(db.spells) do
        local name = SpellInfo(e.id)
        if (name and name:lower() == text) or tostring(e.id) == text then return i, e, name end
    end
end

---------------------------------------------------------------------------
-- Spellbook: suggestions while typing, and "Find my cooldowns"
---------------------------------------------------------------------------
-- Active (non-passive) spells in your spellbook: { id, name, icon }. One entry per
-- name; with several ranks the last (highest) one in the book wins.
local function ScanSpellbook()
    local out, byName = {}, {}
    local function Add(id, name)
        if not id then return end
        if not name then name = SpellInfo(id) end
        if not name then return end
        local e = byName[name]
        if e then
            e.id = id
        else
            e = { id = id, name = name }
            byName[name] = e
            out[#out + 1] = e
        end
    end
    if C_SpellBook and C_SpellBook.GetNumSpellBookSkillLines and C_SpellBook.GetSpellBookItemInfo then
        local bank = (Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player) or 0
        local SPELL = Enum and Enum.SpellBookItemType and Enum.SpellBookItemType.Spell
        for line = 1, C_SpellBook.GetNumSpellBookSkillLines() do
            local info = C_SpellBook.GetSpellBookSkillLineInfo(line)
            if info and not info.shouldHide and not info.offSpecID then
                for i = info.itemIndexOffset + 1, info.itemIndexOffset + info.numSpellBookItems do
                    local it = C_SpellBook.GetSpellBookItemInfo(i, bank)
                    if it and it.spellID and not it.isPassive and not it.isOffSpec
                        and (not SPELL or it.itemType == SPELL) then
                        Add(it.spellID, it.name)
                    end
                end
            end
        end
    elseif GetNumSpellTabs and GetSpellTabInfo and GetSpellBookItemInfo then
        local book = BOOKTYPE_SPELL or "spell"
        for tab = 1, GetNumSpellTabs() do
            local _, _, offset, num = GetSpellTabInfo(tab)
            for i = offset + 1, offset + num do
                local kind, id = GetSpellBookItemInfo(i, book)
                local passive = IsPassiveSpell and IsPassiveSpell(i, book)
                if kind == "SPELL" and id and not passive then Add(id) end
            end
        end
    end
    for _, e in ipairs(out) do e.icon = select(2, SpellInfo(e.id)) end
    return out
end

local function Spellbook()
    local ok, list = pcall(ScanSpellbook)
    return ok and list or {}
end

-- Tracked by ID or by name (another rank of the same skill counts as tracked)
local function IsTracked(id, name)
    name = name or SpellInfo(id)
    for _, e in ipairs(db.spells) do
        if e.id == id or (name and SpellInfo(e.id) == name) then return true end
    end
    return false
end

-- Base cooldown in milliseconds (0 if none or unknown). Some spells (runes) report 0:
-- then the cooldown seen after a cast counts.
local function BaseCooldown(id)
    if GetSpellBaseCooldown then
        local ok, cd = pcall(GetSpellBaseCooldown, id)
        if ok and type(cd) == "number" and not IsSecret(cd) and cd > 0 then return cd end
    end
    local seen = db and db.cdSeen and db.cdSeen[id]
    return seen and seen * 1000 or 0
end

-- Does the spell's tooltip mention a cooldown ("6 sec cooldown")? Read once per spell;
-- the answers are cleared when your spells change.
local tipCooldown = {}
local function TooltipCooldown(id)
    if tipCooldown[id] ~= nil then return tipCooldown[id] end
    local found = false
    if C_TooltipInfo and C_TooltipInfo.GetSpellByID then
        local ok, data = pcall(C_TooltipInfo.GetSpellByID, id)
        if ok and type(data) == "table" and type(data.lines) == "table" then
            for _, l in ipairs(data.lines) do
                for _, t in ipairs({ l.leftText, l.rightText }) do
                    if type(t) == "string" and not IsSecret(t) then
                        local low = t:lower()
                        -- "6 sec cooldown", "1.5 min cooldown" (the global cooldown isn't listed)
                        if low:find("%d") and low:find("cooldown", 1, true) then found = true end
                    end
                end
            end
            tipCooldown[id] = found   -- only keep an answer when the tooltip was there
        end
    end
    return found
end
-- new spells or runes: read the tooltips again
local spellsEvents = CreateFrame("Frame")
spellsEvents:RegisterEvent("SPELLS_CHANGED")
pcall(spellsEvents.RegisterEvent, spellsEvents, "RUNE_UPDATED")
spellsEvents:SetScript("OnEvent", function() wipe(tipCooldown) end)

-- A skill with a real cooldown (longer than the global cooldown), by any of: the game's
-- base cooldown, the tooltip, or a cooldown we saw after you cast it
local function HasCooldown(id)
    return BaseCooldown(id) > 1500 or TooltipCooldown(id)
end

-- Spellbook spells whose names contain the typed text; names that start with it first
ns.SpellSuggestions = function(text, max)
    text = (text or ""):lower()
    if text == "" then return {} end
    local starts, contains = {}, {}
    for _, e in ipairs(Spellbook()) do
        local n = e.name:lower()
        local at = n:find(text, 1, true)
        if at == 1 then starts[#starts + 1] = e elseif at then contains[#contains + 1] = e end
    end
    local function ByName(a, b) return a.name < b.name end
    table.sort(starts, ByName)
    table.sort(contains, ByName)
    local out = {}
    for _, list in ipairs({ starts, contains }) do
        for _, e in ipairs(list) do
            if #out < (max or 10) then out[#out + 1] = e end
        end
    end
    return out
end

-- Spellbook spells with a real cooldown (longer than the global cooldown) not tracked yet
ns.CooldownSpells = function()
    local out = {}
    for _, e in ipairs(Spellbook()) do
        if not IsTracked(e.id, e.name) and HasCooldown(e.id) then out[#out + 1] = e end
    end
    table.sort(out, function(a, b) return a.name < b.name end)
    return out
end

-- First login on a Shaman (each new profile): track your spec's skills that you know.
-- The first one found also gets the big ready icon.
local SPEC_SPELLS = {
    enhance   = { "Stormstrike", "Earth Shock", "Flame Shock", "Grounding Totem", "Shamanistic Rage", "Lava Lash" },
    elemental = { "Lava Burst", "Elemental Mastery", "Flame Shock", "Earth Shock", "Chain Lightning", "Grounding Totem" },
    resto     = { "Nature's Swiftness", "Riptide", "Mana Tide Totem", "Earth Shock", "Grounding Totem" },
}
local SPEC_NAMES = { enhance = "Enhancement", elemental = "Elemental", resto = "Restoration" }

SeedEnhancement = function()
    if db.seeded then return end
    db.seeded = true
    local _, class = UnitClass("player")
    if class ~= "SHAMAN" or #db.spells > 0 then return end
    local added = {}
    local spec = ns.Spec()
    for _, spell in ipairs(SPEC_SPELLS[spec] or SPEC_SPELLS.enhance) do
        local name, _, id = SpellInfo(spell)
        local known = id and ((IsPlayerSpell and IsPlayerSpell(id)) or (IsSpellKnown and IsSpellKnown(id)))
        if known then
            table.insert(db.spells, { id = id, sound = "none", alert = (#added == 0) })
            added[#added + 1] = name
        end
    end
    if #added > 0 then
        Print("tracking your " .. (SPEC_NAMES[spec] or "") .. " skills: " .. table.concat(added, ", ") .. ". Change with /ecp cd")
    end
end

local function AcceptCursorSpell()
    local kind, _, _, spellID = GetCursorInfo()
    if kind == "spell" and spellID then
        ClearCursor()
        AddSpell(spellID)
    end
end

local function NewCDIcon(i)
    local b = CreateFrame("Frame", nil, cds)

    b.glow = b:CreateTexture(nil, "BACKGROUND")
    b.glow:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
    b.glow:SetBlendMode("ADD")
    b.glow:SetPoint("CENTER")
    b.glow:SetVertexColor(1, 0.85, 0.2)
    b.glowAnim = b.glow:CreateAnimationGroup()
    b.glowAnim:SetLooping("BOUNCE")
    local ga = b.glowAnim:CreateAnimation("Alpha")
    ga:SetFromAlpha(1) ga:SetToAlpha(0.35) ga:SetDuration(0.5)

    b.border = b:CreateTexture(nil, "BORDER")
    b.border:SetPoint("TOPLEFT", -1, 1)
    b.border:SetPoint("BOTTOMRIGHT", 1, -1)
    b.border:SetColorTexture(0, 0, 0, 1)

    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    b.cooldown = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
    b.cooldown:SetAllPoints()
    if b.cooldown.SetHideCountdownNumbers then b.cooldown:SetHideCountdownNumbers(true) end
    if b.cooldown.SetDrawEdge then b.cooldown:SetDrawEdge(false) end

    local textHolder = CreateFrame("Frame", nil, b)
    textHolder:SetAllPoints()
    textHolder:SetFrameLevel(b.cooldown:GetFrameLevel() + 2)
    b.timer = textHolder:CreateFontString(nil, "OVERLAY")
    b.timer:SetPoint("CENTER")
    b.label = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.label:SetPoint("TOP", b, "BOTTOM", 0, -3)
    b.label:SetTextColor(0.73, 0.83, 0.84)

    b:SetScript("OnEnter", function(self)
        if not self.spellID then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        if GameTooltip.SetSpellByID then GameTooltip:SetSpellByID(self.spellID) end
        GameTooltip:AddLine("Right-click to stop tracking", 0.6, 0.6, 0.6)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:SetScript("OnMouseUp", function(self, button)
        if button == "RightButton" and self.index then
            RemoveSpell(self.index)
        else
            AcceptCursorSpell()
        end
    end)
    b:SetScript("OnReceiveDrag", AcceptCursorSpell)

    -- Dragging: in the free layout an icon moves on its own (Shift+drag moves the
    -- whole group); in the row layout dragging an icon moves the group.
    b:SetMovable(true)
    b:SetClampedToScreen(true)
    b:RegisterForDrag("LeftButton")
    b:SetScript("OnDragStart", function(self)
        if not db or db.locked then return end
        if db.cdLayout == "free" and not IsShiftKeyDown() then
            self.dragging = true
            self:StartMoving()
        else
            cds:GetScript("OnDragStart")(cds)
        end
    end)
    b:SetScript("OnDragStop", function(self)
        if not db or db.locked then return end
        if self.dragging then
            self:StopMovingOrSizing()
            self.dragging = nil
            DropCDIcon(self)
        else
            cds:GetScript("OnDragStop")(cds)
        end
    end)
    cdIcons[i] = b
    return b
end

RebuildCooldowns = function()
    -- the same skill tracked twice (two ranks): keep the first
    local seen = {}
    for i = #db.spells, 1, -1 do
        local name = SpellInfo(db.spells[i].id)
        if name then seen[name] = (seen[name] or 0) + 1 end
    end
    for i = #db.spells, 1, -1 do
        local name = SpellInfo(db.spells[i].id)
        if name and seen[name] > 1 then
            seen[name] = seen[name] - 1
            table.remove(db.spells, i)
        end
    end
    local size = db.cdIconSize
    for i, e in ipairs(db.spells) do
        local b = cdIcons[i] or NewCDIcon(i)
        local name, icon = SpellInfo(e.id)
        SkillAlert(e)
        b.index, b.spellID, b.entry, b.name = i, e.id, e, name or "?"
        b.label:SetWidth(size + 14)
        b.label:SetText(db.cdLabels and b.name or "")
        b.icon:SetTexture(icon or 134400)
        b.tex = icon or 134400
        b:SetSize(size, size)
        b.glow:SetSize(size * 1.9, size * 1.9)
        b.timer:SetFont(STANDARD_TEXT_FONT, math.floor(size * 0.45), "OUTLINE")
        b.wasOnCD = nil
        b:EnableMouse(not db.locked)
    end
    for i = #db.spells + 1, #cdIcons do
        cdIcons[i]:Hide()
        cdIcons[i].index = nil
    end
    cds:SetHeight(size + (db.cdLabels and 22 or 0))   -- exactly the icons (plus their names)
end

-- Icon positions are the icon's center measured from the group's center, so resizing
-- the group's box never shifts the icons.
local function RowCenterY(size)
    local height = size + (db.cdLabels and 22 or 0)   -- same height RebuildCooldowns gives the group
    return height / 2 - size / 2                       -- icon top at the group's top
end

local function LayoutCooldowns(visible)
    local size, gap = db.cdIconSize, db.cdGap or 12
    if db.cdLayout == "free" then
        -- Icons without a saved spot start where the row layout would put them
        local total = #db.spells * (size + gap) - gap
        for _, b in ipairs(visible) do
            if not b.dragging then
                local p = db.cdPos[b.spellID]
                if not p then
                    p = { -total / 2 + size / 2 + (b.index - 1) * (size + gap), RowCenterY(size) }
                    db.cdPos[b.spellID] = p
                end
                b.cx, b.cy = p[1], p[2]
                b:ClearAllPoints()
                b:SetPoint("CENTER", cds, "CENTER", b.cx, b.cy)
            end
            b:Show()
        end
        cds:SetWidth(math.max(size, total))
        return
    end
    local n = #visible
    local total = n * (size + gap) - gap
    cds:SetWidth(math.max(size, total))   -- the box is exactly the row of icons
    local x, y = -total / 2 + size / 2, RowCenterY(size)
    for _, b in ipairs(visible) do
        b.cx, b.cy = x, y
        b:ClearAllPoints()
        b:SetPoint("CENTER", cds, "CENTER", x, y)
        b:Show()
        x = x + size + gap
    end
end

-- Free layout: nudge a dropped icon onto another icon's edge when it's close
local SNAP = 10
local function SnapCDIcon(b, x, y)
    local size, gap = db.cdIconSize, db.cdGap or 12
    local stepX = size + gap
    local stepY = size + gap + (db.cdLabels and 16 or 0)   -- leave room for the name below
    local bestX, bestDX, bestY, bestDY
    local function TryX(v)
        local d = math.abs(v - x)
        if d <= SNAP and (not bestDX or d < bestDX) then bestX, bestDX = v, d end
    end
    local function TryY(v)
        local d = math.abs(v - y)
        if d <= SNAP and (not bestDY or d < bestDY) then bestY, bestDY = v, d end
    end
    for _, o in ipairs(cdIcons) do
        if o ~= b and o.index and o:IsShown() and o.cx then
            TryX(o.cx) TryX(o.cx + stepX) TryX(o.cx - stepX)   -- line up, or sit right beside it
            TryY(o.cy) TryY(o.cy + stepY) TryY(o.cy - stepY)   -- line up, or sit above / below it
        end
    end
    return bestX or x, bestY or y
end

DropCDIcon = function(b)
    local bx, by = b:GetCenter()
    local gx, gy = cds:GetCenter()
    if bx and gx then
        local x, y = bx - gx, by - gy
        if db.cdSnap then x, y = SnapCDIcon(b, x, y) end
        db.cdPos[b.spellID] = { x, y }
        b.cx, b.cy = x, y
    end
    b:ClearAllPoints()
    b:SetPoint("CENTER", cds, "CENTER", b.cx or 0, b.cy or 0)
end

-- A tracked skill just became ready: its own sound and visuals (Settings > Cooldowns)
local function ReadyAlert(b, test)
    local e = SkillAlert(b.entry)
    if not testMode or test then
        local sound = e.sound
        if test and sound == "none" then sound = nil end
        if sound then PlayAlert(sound, e.channel, e.loud) end
    end
    if e.pop and b:IsShown() then PopIn(b) end
    if e.big then ShowBigReady(b.tex) end
end

-- When each skill will be ready, by spell ID. In combat the game hides cooldown numbers
-- from addons, so this is what tells us a skill just came off cooldown: it's set from
-- the real cooldown while we can see it, and from the cast time + the skill's cooldown
-- length when the skill is used in combat.
local readyAt, cdLength = {}, {}

-- Icon color: ready = full color, on cooldown = grey; Settings > Cooldowns > Layout
-- "Invert icon colors" swaps them. Returns true when the icon is grey.
local function Paint(b, ready)
    local grey = (ready and db.cdInvert) or (not ready and not db.cdInvert) or false
    b.icon:SetDesaturated(grey)
    if grey then b.icon:SetVertexColor(0.55, 0.55, 0.55) else b.icon:SetVertexColor(1, 1, 1) end
    return grey
end

-- Used when the game hides cooldown numbers from addons: the game's own cooldown
-- swipe and countdown still work, the ready alert uses readyAt above.
local function SecretCooldown(b, now)
    b.glowAnim:Stop()
    b.glow:Hide()
    local at0 = readyAt[b.spellID]
    local left = at0 and at0 - now
    Paint(b, not (left and left > 0))
    -- our own countdown (seconds, or minutes when longer) from the time the skill was
    -- cast; the game's countdown numbers only when we don't know it (they show only if
    -- the game's "cooldown numbers" option is on)
    local own = left and left > 0
    b.timer:SetTextColor(1, 1, 1)
    b.timer:SetText(own and FormatTime(left) or "")
    if b.cooldown.SetHideCountdownNumbers then b.cooldown:SetHideCountdownNumbers(own and true or false) end
    local s, d = GetCD(b.spellID)
    pcall(b.cooldown.SetCooldown, b.cooldown, s, d)
    b.secret = true
    local at = readyAt[b.spellID]
    if at and now < at then
        b.wasOnCD = true
        return true
    end
    readyAt[b.spellID] = nil
    b.wasOnCD = nil
    if at then ReadyAlert(b) end   -- only when we know it was on cooldown and that just ended
    -- Fire Nova without your Magma Totem: red, no "READY" text
    if b.name == "Fire Nova" and ns.MyTotemActive and ns.MyTotemActive("Magma") == false then
        if not db.cdInvert then b.icon:SetVertexColor(1, 0.25, 0.25) end
        return false
    end
    local okU, usable = pcall(IsUsable, b.spellID)
    if okU and usable and not IsSecret(usable) and b.entry.text then
        readyAlerts[#readyAlerts + 1] = b.name
    end
    return false
end

-- A tracked skill was cast: remember when it will be ready again
-- After a cast: if the spell went on a real cooldown, remember how long (for spells the
-- game reports no base cooldown for, and for the Cooldowns list)
local function LearnCooldown(spellID)
    C_Timer.After(0.3, function()
        if not db or (InCombatLockdown() and ns.AurasRestricted and ns.AurasRestricted()) then return end
        local ok, s, d = pcall(GetCD, spellID)
        if not ok or IsSecret(s) or IsSecret(d) or type(d) ~= "number" then return end
        if d > 1.6 and d < 3600 then
            db.cdSeen = db.cdSeen or {}
            db.cdSeen[spellID] = math.floor(d * 10 + 0.5) / 10
        end
    end)
end

local function SkillCast(spellID)
    if not spellID or IsSecret(spellID) then return end
    LearnCooldown(spellID)
    local name = SpellInfo(spellID)
    for _, e in ipairs(db.spells) do
        if e.id == spellID or (name and SpellInfo(e.id) == name) then
            local len = cdLength[e.id]
            if not len then
                local base = BaseCooldown(e.id)
                len = base > 0 and base / 1000 or nil
            end
            if len then readyAt[e.id] = GetTime() + len end
        end
    end
end

local function UpdateOneCooldown(i, b, now, gcd, hostile)
        if b.secret then
            b.secret = nil
            if b.cooldown.SetHideCountdownNumbers then b.cooldown:SetHideCountdownNumbers(true) end
        end
        local start, duration, enabled = GetCD(b.spellID)
        local onCD = (duration > gcd and enabled) or not enabled
        local remaining = enabled and math.max(0, start + duration - now) or 0
        if testMode then
            -- every 6 seconds half the skills come off cooldown, so the ready alerts show
            local cycle = 6
            local k = math.floor(now / cycle)
            onCD = (k + i) % 2 == 0
            start, duration, enabled = k * cycle, cycle, true
            remaining = start + duration - now
        end

        if onCD then
            b.wasOnCD = true
            if enabled and duration > gcd and not testMode then
                readyAt[b.spellID] = start + duration
                cdLength[b.spellID] = duration
            end
            b.glowAnim:Stop()
            b.glow:Hide()
            if enabled and duration > 0 then b.cooldown:SetCooldown(start, duration) end
            local soon = remaining > 0 and remaining <= db.soon
            if soon then
                -- READY SOON: brighter icon, orange glow, yellow decimal countdown
                b.icon:SetDesaturated(false)
                b.icon:SetVertexColor(0.8, 0.8, 0.8)
                b.glow:SetVertexColor(1, 0.45, 0)
                b.glow:Show()
                b.timer:SetTextColor(1, 0.9, 0)
                b.timer:SetText(string.format("%.1f", remaining))
            else
                Paint(b, false)
                b.timer:SetTextColor(1, 1, 1)
                b.timer:SetText(remaining > 0 and FormatTime(remaining) or "")
            end
        else
            -- READY
            readyAt[b.spellID] = nil
            if b.wasOnCD then
                b.wasOnCD = nil
                ReadyAlert(b)
            end
            b.cooldown:SetCooldown(0, 0)
            b.timer:SetText("")
            b.glow:SetVertexColor(1, 0.85, 0.2)
            local usable, noMana = IsUsable(b.spellID)
            -- range only counts for spells cast on enemies (a heal is always "out of
            -- range" of a hostile target)
            local inRange = hostile and IsHarmful(b.spellID) and SpellInRange(b.spellID)
            -- Fire Nova needs your Magma Totem down: red (and no glow or alert) without it
            local needsTotem = b.name == "Fire Nova" and ns.MyTotemActive and ns.MyTotemActive("Magma") == false
            if needsTotem then usable = false end
            -- ready: full color (blue = not enough mana, red = can't be cast);
            -- on cooldown: grey (Paint)
            if not Paint(b, true) then
                if needsTotem then
                    b.icon:SetVertexColor(1, 0.25, 0.25)
                elseif noMana then
                    b.icon:SetVertexColor(0.35, 0.45, 1)
                end
            end
            if usable and b.entry.text then
                readyAlerts[#readyAlerts + 1] = b.name
            end
            if usable and inRange ~= false then
                b.glow:Show()
                if not b.glowAnim:IsPlaying() then b.glowAnim:Play() end
            else
                b.glowAnim:Stop()
                b.glow:Hide()
            end
        end
        return onCD
end

local function UpdateCooldowns()
    local now = GetTime()
    local okG, gcd = pcall(function()
        local _, d = GetCD(GCD_SPELL_ID)
        return math.max(d or 0, 1.5) + 0.05
    end)
    if not okG then gcd = 1.55 end
    local hostile = HostileTarget()
    local visible = {}
    wipe(readyAlerts)

    for i = 1, #db.spells do
        local b = cdIcons[i]
        local ok, onCD = pcall(UpdateOneCooldown, i, b, now, gcd, hostile)
        if not ok then onCD = SecretCooldown(b, now) end
        if onCD or not db.cdHideReady or not db.locked then
            visible[#visible + 1] = b
        else
            b:Hide()
        end
    end
    LayoutCooldowns(visible)
    cds:SetShown(Allowed("cds"))
end

---------------------------------------------------------------------------
-- Layout / lock
---------------------------------------------------------------------------
-- Small bar at the top of the screen while moving frames or in test mode
local panel = CreateFrame("Frame", "EnhanceChamyPackMovePanel", UIParent)
panel:SetSize(640, 62)
panel:SetPoint("TOP", UIParent, "TOP", 0, -16)
panel:SetFrameStrata("DIALOG")
panel:Hide()
panel.bg = panel:CreateTexture(nil, "BACKGROUND")
panel.bg:SetAllPoints()
panel.bg:SetColorTexture(0, 0, 0, 0.85)
panel.title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
panel.title:SetPoint("TOP", 0, -8)

local function PanelButton(text, width)
    local b = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    b:SetSize(width, 24)
    b:SetText(text)
    return b
end
panel.lock = PanelButton("Lock frames", 115)
panel.stop = PanelButton("Stop test", 100)
panel.reset = PanelButton("Reset positions", 130)
panel.settings = PanelButton("Settings", 100)
panel.grid = PanelButton("Grid", 70)

local function LayoutPanel()
    local unlocked = not db.locked
    panel:SetShown(unlocked or testMode)
    if unlocked then
        panel.title:SetText("Enhance Chamy Pack: drag the blue boxes (they snap; hold Shift to place freely)")
        panel.grid:SetText(db.grid and "Grid: on" or "Grid: off")
    else
        panel.title:SetText("Enhance Chamy Pack: test mode")
    end
    local shown = {}
    if unlocked then shown[#shown + 1] = panel.lock end
    if testMode then shown[#shown + 1] = panel.stop end
    if unlocked then shown[#shown + 1] = panel.reset end
    if unlocked then shown[#shown + 1] = panel.grid end
    shown[#shown + 1] = panel.settings
    for _, b in ipairs({ panel.lock, panel.stop, panel.reset, panel.grid, panel.settings }) do b:Hide() end
    local total = -8
    for _, b in ipairs(shown) do total = total + b:GetWidth() + 8 end
    local x = -total / 2
    for _, b in ipairs(shown) do
        b:ClearAllPoints()
        b:SetPoint("BOTTOMLEFT", panel, "BOTTOM", x, 8)
        b:Show()
        x = x + b:GetWidth() + 8
    end
end

-- Same icon unit everywhere (iconLink): every part's icon size and gap, divided by that
-- part's own Size (Display), so they come out the same on screen
local function SyncIconSizes()
    if not db.iconLink then return end
    local size, gap = db.iconSize or 32, db.iconGap or 1
    for _, p in ipairs({ { "cds", "cdIconSize", "cdGap" }, { "totembar", "tbSize", "tbGap" } }) do
        local l = db.look[p[1]]
        local s = (l and l.scale) or 1
        db[p[2]], db[p[3]] = size / s, gap / s
    end
end
ns.SyncIconSizes = function() if db then SyncIconSizes() end end

local function ApplyLayout()
    local unlocked = not db.locked
    local combat = InCombatLockdown()
    SyncIconSizes()
    if not combat then swing:SetWidth(db.swingWidth or 220) end
    for frame, key in pairs(movables) do
      -- the totem bar holds clickable spell buttons: the game won't let it move in combat
      if not (frame.protectedHolder and combat) then
        local p = db[key]
        local l = frame.lookKey and db.look[frame.lookKey]
        local s = db.scale * (l and l.scale or 1)
        frame:SetScale(s)
        frame:SetAlpha(l and l.alpha or 1)
        frame:ClearAllPoints()
        -- positions are stored in screen units; SetPoint offsets are in the frame's scaled units
        frame:SetPoint(p[1], UIParent, p[2], p[3] / s, (p[4] + (frame.yShift or 0)) / s)
        frame:EnableMouse(unlocked)
        frame.bg:SetShown(unlocked)
        frame.moveLabel:SetShown(unlocked)
      end
    end
    cds.hint:Hide()   -- no help text under the cooldowns in Move frames
    ShowGrid(unlocked and db.grid)
    if db.cdLayout == "free" then
        cds.hint:SetText("Drag an icon to place it (Shift+drag moves the whole group). Drop spells here from your spellbook. Right-click an icon to remove it.")
    else
        cds.hint:SetText("Drag spells from your spellbook here. Right-click an icon to remove it.")
    end
    -- Locked and not testing: clear the sample text first. The updates below put back
    -- only what's real, so no sample stays on screen even if one of them fails.
    if not unlocked and not testMode then
        status.blink:Stop()
        status.text:SetText("")
        status:Hide()
        swing:Hide()
        splash.blink:Stop()
        for _, r in ipairs(alertRows) do r:Hide() end
        splash:Hide()
    end
    LayoutPanel()
    for _, b in ipairs(cdIcons) do b:EnableMouse(unlocked) end
    local sl = db.look.status
    status.text:SetFont(FontFor(sl), sl.size, "THICKOUTLINE")
    RebuildCooldowns()
    UpdateStatus()
    UpdateSwing()
    UpdateCooldowns()
    UpdateAlerts()
    if ns.ProcsRefresh then ns.ProcsRefresh() end
end

ns.ApplyLayout = function() if loggedIn then ApplyLayout() end end

-- Default layout (Reset positions, and a new profile's first login): one width for the swing timer, cooldown icons, totem bar and Maelstrom
-- bar, stacked under each other (no gaps between icons):
--     proc icons / lightning (top)
--     swing timer
--     cooldowns
--     totem bar
--     Maelstrom bar (bottom)      arcs: "(" and ")" on both sides of the column
-- The column stays centered where the swing timer is. Spots are in UIParent units.
local LINE_W = 260
local function LineUp()
    if InCombatLockdown() or not loggedIn then return end
    local W = LINE_W
    local GAPY = 4
    local function S(k) local l = db.look[k] return db.scale * (l and l.scale or 1) end
    local function Spot(key, x, y) db[key] = { "CENTER", "BOTTOMLEFT", x, y } end

    -- sizes
    local sSw, sCd, sTb, sMw = S("swing"), S("cds"), S("totembar"), S("mw")
    db.swingWidth = W / sSw
    local n = math.max(1, #db.spells)
    local gap = db.cdGap or 1
    db.cdIconSize = math.min(80, math.max(20, (W / sCd - gap * (n - 1)) / n))
    local m = ns.TotemBarCount and ns.TotemBarCount() or 5
    if db.tbOrient ~= "vertical" then
        db.tbSize = math.min(64, math.max(16, (W / sTb - 2 * (m - 1)) / m))
    end
    db.mwWidth = W / sMw
    ApplyLayout()
    if ns.TotemBarRefresh then ns.TotemBarRefresh() end
    if ns.MaelstromRefresh then pcall(ns.MaelstromRefresh) end

    -- the column's center: where the swing timer is now
    local s = swing:GetScale()
    local cx, cy = swing:GetCenter()
    if not cx then cx, cy = UIParent:GetWidth() / 2, UIParent:GetHeight() / 2 - 176 end
    cx, cy = cx * s, cy * s
    local swH = swing:GetHeight() * sSw
    local cdH = (db.cdIconSize + (db.cdLabels and 22 or 0)) * sCd
    local tbF = _G.EnhanceChamyPackTotemBar
    local tbH = (tbF and tbF:GetHeight() or db.tbSize + 10) * sTb
    local mwH = (db.mwHeight or 16) * sMw

    local top = cy + swH / 2
    local y = cy - swH / 2 - GAPY
    Spot("swingPoint", cx, cy)
    Spot("cdPoint", cx, y - cdH / 2)              y = y - cdH - GAPY
    Spot("tbPoint", cx, y - tbH / 2)              y = y - tbH - GAPY
    local bottom = y + GAPY

    -- Maelstrom: every look has its own spot; all of them are set here.
    --   Bar: under the totem bar. Lightning: above the column (W x W/2).
    --   Vertical bar: right of the column, as tall as it. Arcs: both sides.
    local above = top + GAPY
    Spot("mwPoint", cx, y - mwH / 2)
    Spot("mwArtPoint", cx, above + W / 4)
    if db.mwLook == "lightning" then above = above + W / 2 + GAPY end
    local prH = (db.procSize or 56) * S("procs")
    Spot("procPoint", cx, above + prH / 2)

    local colH = top - bottom
    local mid = top - colH / 2
    Spot("mwVPoint", cx + W / 2 + 6 + mwH / 2, mid)
    db.mwVLength = math.max(60, colH / sMw)   -- the vertical bar: as tall as the column

    db.mwArcHeight = math.min(400, math.max(60, colH / sMw))
    local depth = db.mwArcHeight * (1 - math.cos(math.rad(50))) / (2 * math.sin(math.rad(50)))
    local arcW = (depth + (db.mwArcThick or 10) + 4) * sMw
    Spot("mwArcLPoint", cx - W / 2 - 6 - arcW / 2, mid)
    Spot("mwArcRPoint", cx + W / 2 + 6 + arcW / 2, mid)

    if ns.MaelstromRefresh then pcall(ns.MaelstromRefresh) end
    ApplyLayout()
    if ns.TotemBarRefresh then ns.TotemBarRefresh() end
end
ns.LineUp = LineUp
ns.ResetPositions = ResetPositions
ns.AddSpell = function(spell) AddSpell(spell) end
ns.RemoveSpell = function(i) RemoveSpell(i) end
ns.MoveSpell = function(from, to) MoveSpell(from, to) end
-- Settings > Cooldowns > a skill's "Test alert": that skill's ready alert
ns.TestReadyAlert = function(id)
    for _, b in ipairs(cdIcons) do
        if b.index and b.entry and (not id or b.spellID == id) then
            ReadyAlert(b, true)
            if b.entry.text then ns.Flash(string.upper(b.name) .. " READY", 2) end
            return
        end
    end
    Print("track a skill first.")
end
ns.SpellInfo = SpellInfo
ns.SetTestMode = function(on)
    testMode = on and true or false
    ns.testMode = testMode
    if loggedIn then ApplyLayout() end
end

panel.lock:SetScript("OnClick", function()
    db.locked = true
    Print("locked.")
    ApplyLayout()
end)
panel.stop:SetScript("OnClick", function() ns.SetTestMode(false) end)
panel.grid:SetScript("OnClick", function()
    db.grid = not db.grid
    ApplyLayout()
end)
panel.settings:SetScript("OnClick", function() if ns.OpenOptions then ns.OpenOptions(true) end end)
panel.reset:SetScript("OnClick", function()
    ResetPositions()
    Print("frames moved back to their default spots.")
    ApplyLayout()
end)

cds:SetScript("OnReceiveDrag", AcceptCursorSpell)
cds:SetScript("OnMouseUp", function() AcceptCursorSpell() end)

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
---------------------------------------------------------------------------
-- Profiles
-- EnhanceChamyPackDB = {
--   profiles = { [name] = every setting },
--   chars    = { ["Name - Realm"] = { profile = name, spec = { [1] = name, [2] = name } } },
-- }
-- Each character uses one profile; a talent spec (Dual Spec) can have its own, and the
-- pack switches to it when you change spec. What the pack learns about the game (spell
-- IDs, Cooldown Manager entries) isn't a setting: it's shared by every profile.
---------------------------------------------------------------------------
local DEFAULT_PROFILE = "Default"
local root, charKey
local profileHooks = {}
-- modules that keep anything from the settings: called after a profile switch
ns.OnProfileChanged = function(fn) profileHooks[#profileHooks + 1] = fn end

local SHARED = { mwSpellIds = true, mwCdmID = true, ccCdmID = true, flCdmID = true, mwIdsV2 = true, cdSeen = true, consIcons = true,
                 mwPassiveIds = true, totemBuffSeen = true, procIds = true }
local function IsShared(k) return SHARED[k] or (type(k) == "string" and k:find("^cdm_") ~= nil) end

local function DeepCopy(t)
    if type(t) ~= "table" then return t end
    local out = {}
    for k, v in pairs(t) do out[k] = DeepCopy(v) end
    return out
end

-- One-time updates to settings saved by older versions
local function Migrate(d)
    if not d.schema then
        -- the Buff bar was removed (totems live in the totem tracker)
        d.buffPoint, d.buffMode, d.watch = nil, nil, nil
        if d.look then d.look.buffs = nil end
        -- other Shamans' totems: new default size (only if never changed)
        if d.totemOther == 36 then d.totemOther = 44 end
        d.schema = 2
    end
end

local function Char()
    root.chars[charKey] = root.chars[charKey] or {}
    local c = root.chars[charKey]
    c.spec = c.spec or {}
    return c
end

local function FirstProfile()
    if root.profiles[DEFAULT_PROFILE] then return DEFAULT_PROFILE end
    local names = {}
    for n in pairs(root.profiles) do names[#names + 1] = n end
    table.sort(names)
    return names[1]
end

-- Make a profile the live settings (no refresh: see SetProfile)
local function UseProfile(name)
    local p = root.profiles[name]
    if not p then return false end
    if db and db ~= p then
        for k, v in pairs(db) do if IsShared(k) then p[k] = v end end
    end
    CopyDefaults(DEFAULTS, p)
    Migrate(p)
    db = p
    ns.db = p
    Char().profile = name
    return true
end

local function LoadProfiles()
    local saved = EnhanceChamyPackDB
    if type(saved) ~= "table" or type(saved.profiles) ~= "table" then
        -- settings saved before profiles existed become the "Default" profile
        saved = { profiles = { [DEFAULT_PROFILE] = type(saved) == "table" and saved or {} } }
    end
    saved.chars = type(saved.chars) == "table" and saved.chars or {}
    EnhanceChamyPackDB = saved
    root = saved
    if not next(root.profiles) then root.profiles[DEFAULT_PROFILE] = {} end
    charKey = (UnitName("player") or "?") .. " - " .. (GetRealmName and GetRealmName() or "?")
    local want = Char().profile
    if not (want and root.profiles[want]) then want = FirstProfile() end
    UseProfile(want)
end

local function ActiveSpec()
    if C_SpecializationInfo and C_SpecializationInfo.GetActiveSpecGroup then
        local ok, g = pcall(C_SpecializationInfo.GetActiveSpecGroup)
        if ok and type(g) == "number" then return g end
    end
    if GetActiveTalentGroup then
        local ok, g = pcall(GetActiveTalentGroup)
        if ok and type(g) == "number" then return g end
    end
    return 1
end

-- Every part picks up the (new) settings and redraws
local function Reloaded()
    for _, fn in ipairs(profileHooks) do pcall(fn) end
    if loggedIn then ApplyLayout() end
    if ns.TotemBarRefresh then ns.TotemBarRefresh() end
    if ns.MaelstromRefresh then ns.MaelstromRefresh() end
    if ns.OptionsRefresh then ns.OptionsRefresh() end
end

local pendingProfile
local SetProfile
-- Switch the live settings and redraw everything (out of combat: the totem bar and the
-- game-drawn displays can't change in combat, so a switch then waits for it to end)
SetProfile = function(name, quiet)
    if not (root and root.profiles[name]) then return false end
    if ns.db == root.profiles[name] then Char().profile = name return true end
    if InCombatLockdown() then
        pendingProfile = name
        Print("switching to profile |cffffff00" .. name .. "|r when combat ends.")
        return true
    end
    pendingProfile = nil
    UseProfile(name)
    Reloaded()
    if not quiet then Print("profile: |cffffff00" .. name .. "|r") end
    return true
end

-- The profile linked to the spec you're in, if there is one
local function SpecProfile()
    local want = Char().spec[ActiveSpec()]
    if want and root.profiles[want] then return want end
end

ns.Profiles = {
    List = function()
        local names = {}
        for n in pairs(root.profiles) do names[#names + 1] = n end
        table.sort(names)
        return names
    end,
    Current = function() return Char().profile end,
    Use = function(name) return SetProfile(name) end,
    -- a new profile starts as a copy of the current one (or of another profile)
    New = function(name, from)
        name = name and name:match("^%s*(.-)%s*$")
        if not name or name == "" or root.profiles[name] then return false end
        local src = root.profiles[from or Char().profile] or db
        local copy = {}
        for k, v in pairs(src) do if not IsShared(k) then copy[k] = DeepCopy(v) end end
        root.profiles[name] = copy
        return true
    end,
    -- copy another profile's settings into the current one
    CopyFrom = function(from)
        local src = root.profiles[from]
        if not src or src == db or InCombatLockdown() then return false end
        for k in pairs(db) do if not IsShared(k) then db[k] = nil end end
        for k, v in pairs(src) do if not IsShared(k) then db[k] = DeepCopy(v) end end
        local name = Char().profile
        db = nil   -- load the same profile again, with the copied settings
        UseProfile(name)
        Reloaded()
        return true
    end,
    -- the current profile can't be deleted, nor the last one
    Delete = function(name)
        if not root.profiles[name] or name == Char().profile then return false end
        root.profiles[name] = nil
        local fallback = FirstProfile()
        for _, c in pairs(root.chars) do
            if c.profile == name then c.profile = fallback end
            if c.spec then for i, n in pairs(c.spec) do if n == name then c.spec[i] = nil end end end
        end
        return true
    end,
    ActiveSpec = ActiveSpec,
    GetSpec = function(i) return Char().spec[i] end,
    -- link a spec to a profile (nil = no automatic switch); switches now if it's your spec
    SetSpec = function(i, name)
        Char().spec[i] = (name and root.profiles[name]) and name or nil
        if name and i == ActiveSpec() then SetProfile(name) end
    end,
}

-- Talents changed: work out the spec again; if it's different, every part redraws
-- (with "Auto" the melee parts come and go with it)
local function SpecChanged()
    local before = ns.Spec()
    detectedSpec = DetectSpec()
    if ns.Spec() ~= before and loggedIn and not InCombatLockdown() then Reloaded() end
end
ns.SpecChanged = function() if loggedIn and not InCombatLockdown() then Reloaded() end end

local profileEvents = CreateFrame("Frame")
for _, e in ipairs({ "ACTIVE_TALENT_GROUP_CHANGED", "PLAYER_TALENT_UPDATE", "CHARACTER_POINTS_CHANGED" }) do
    pcall(profileEvents.RegisterEvent, profileEvents, e)
end
profileEvents:RegisterEvent("PLAYER_REGEN_ENABLED")
profileEvents:SetScript("OnEvent", function(_, event)
    if not root then return end
    if event == "PLAYER_REGEN_ENABLED" then
        if pendingProfile then SetProfile(pendingProfile) end
        return
    end
    if event == "ACTIVE_TALENT_GROUP_CHANGED" then
        local want = SpecProfile()
        if want then SetProfile(want) end
    end
    SpecChanged()
end)

local events = CreateFrame("Frame")
for _, e in ipairs({
    "ADDON_LOADED", "PLAYER_LOGIN", "PLAYER_ENTER_COMBAT", "PLAYER_LEAVE_COMBAT",
    "PLAYER_TARGET_CHANGED", "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED",
    "UI_ERROR_MESSAGE", "ACTIONBAR_SLOT_CHANGED",
}) do
    events:RegisterEvent(e)
end
-- Swings: the game's own PLAYER_SWING event (WoW: Forever), else the combat log
pcall(events.RegisterUnitEvent, events, "UNIT_SPELLCAST_SUCCEEDED", "player")
local hasSwingEvent = pcall(events.RegisterEvent, events, "PLAYER_SWING")
if not hasSwingEvent and CombatLogGetCurrentEventInfo then
    pcall(events.RegisterEvent, events, "COMBAT_LOG_EVENT_UNFILTERED")
end

local RANGE_ERRORS, FACING_ERRORS = {}, {}
for _, key in ipairs({ "ERR_BADATTACKPOS", "ERR_OUT_OF_RANGE", "SPELL_FAILED_OUT_OF_RANGE" }) do
    if _G[key] then RANGE_ERRORS[_G[key]] = true end
end
for _, key in ipairs({ "ERR_BADATTACKFACING", "SPELL_FAILED_UNIT_NOT_INFRONT" }) do
    if _G[key] then FACING_ERRORS[_G[key]] = true end
end

local playerGUID

events:SetScript("OnEvent", function(self, event, ...)
    if event == "ADDON_LOADED" then
        if ... ~= ADDON_NAME then return end
        LoadProfiles()
        MakeMovable(status, "statusPoint", "Attack warning", "status")
        MakeMovable(swing, "swingPoint", "Swing timer", "swing")
        MakeMovable(cds, "cdPoint", "Cooldowns", "cds")
        MakeMovable(splash, "splashPoint", "Alert text", "alert")
        self:UnregisterEvent("ADDON_LOADED")
        return

    elseif event == "PLAYER_LOGIN" then
        playerGUID = UnitGUID("player")
        local _, class = UnitClass("player")
        ns.isShaman = class == "SHAMAN"
        -- the spec you logged in with may have its own profile (before anything draws)
        local specProfile = SpecProfile()
        if specProfile then UseProfile(specProfile) end
        detectedSpec = DetectSpec()
        FindAttackSlot()
        loggedIn = true
        SeedEnhancement()
        ApplyLayout()
        if not ns.isShaman then
            Print("showing Shaman totems near you. Type |cffffff00/ecp|r for options.")
        elseif #db.spells == 0 then
            Print("type |cffffff00/ecp|r for settings, or |cffffff00/ecp move|r and drag spells from your spellbook onto the Cooldowns box to track them. /ecp for help.")
        end
        return

    elseif event == "PLAYER_ENTER_COMBAT" then
        autoAttacking = true
    elseif event == "PLAYER_LEAVE_COMBAT" then
        autoAttacking = false
    elseif event == "PLAYER_TARGET_CHANGED" then
        tooFarUntil, wrongWayUntil = 0, 0

    elseif event == "UI_ERROR_MESSAGE" then
        local a, b = ...
        local msg = type(b) == "string" and b or a
        if RANGE_ERRORS[msg] then
            tooFarUntil = GetTime() + 2
        elseif FACING_ERRORS[msg] then
            wrongWayUntil = GetTime() + 1.5
        end

    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        local _, _, spellID = ...
        pcall(SkillCast, spellID)

    elseif event == "PLAYER_SWING" then
        -- duration = time to the next swing; swingType 0 = main hand (1 off hand, 2 ranged)
        local duration, swingType = ...
        if ns.IsSecret(duration) or ns.IsSecret(swingType) then return end
        local main = (Enum and Enum.PlayerSwingType and Enum.PlayerSwingType.MainHand) or 0
        if swingType ~= main or type(duration) ~= "number" or duration <= 0 or duration ~= duration or duration == math.huge then return end
        tooFarUntil, wrongWayUntil = 0, 0
        lastSwing = GetTime()
        swingSpeed = duration

    elseif event == "COMBAT_LOG_EVENT_UNFILTERED" then
        local info = { CombatLogGetCurrentEventInfo() }
        local subEvent, sourceGUID = info[2], info[4]
        if sourceGUID ~= playerGUID then return end
        local offHand
        if subEvent == "SWING_DAMAGE" then
            offHand = info[21]
        elseif subEvent == "SWING_MISSED" then
            offHand = info[13]
        else
            return
        end
        tooFarUntil, wrongWayUntil = 0, 0
        if not offHand then
            lastSwing = GetTime()
            swingSpeed = UnitAttackSpeed("player") or 0
        end

    elseif event == "ACTIONBAR_SLOT_CHANGED" then
        FindAttackSlot()
    end

    if loggedIn then UpdateStatus() end
end)

local tFast = 0
events:SetScript("OnUpdate", function(_, elapsed)
    if not loggedIn then return end
    -- the swing bar moves every frame (at 20 updates a second it stuttered)
    pcall(UpdateSwing)
    tFast = tFast + elapsed
    if tFast > 0.05 then
        tFast = 0
        pcall(UpdateStatus)
        pcall(UpdateCooldowns)
        pcall(UpdateAlerts)
    end
end)

---------------------------------------------------------------------------
-- Slash commands
---------------------------------------------------------------------------
local function SoundList()
    local names = {}
    for k in pairs(SOUNDS) do names[#names + 1] = k end
    table.sort(names)
    return "none, " .. table.concat(names, ", ")
end
ns.SoundList = SoundList

local function CooldownCommand(rest)
    local sub, arg = rest:match("^(%S*)%s*(.-)$")
    sub = (sub or ""):lower()

    if sub == "add" and arg ~= "" then
        AddSpell(tonumber(arg) or arg)
    elseif sub == "remove" and arg ~= "" then
        local i = FindSpellIndex(arg)
        if i then RemoveSpell(i) else Print("not tracking: " .. arg) end
    elseif sub == "list" then
        if #db.spells == 0 then Print("no spells tracked yet") end
        for i, e in ipairs(db.spells) do
            print(string.format("  %d. %s  (sound: %s)", i, SpellInfo(e.id) or e.id, e.sound or "none"))
        end
    elseif sub == "sound" and arg ~= "" then
        -- last word is the sound, everything before it is the spell name
        local spell, snd = arg:match("^(.-)%s+(%S+)$")
        local i, e, name = FindSpellIndex(spell)
        if not i then Print("not tracking: " .. tostring(spell)) return end
        snd = snd:lower()
        if snd ~= "none" and not SOUNDS[snd] and not tonumber(snd) then
            Print("unknown sound. Choose: " .. SoundList())
            return
        end
        e.sound = snd
        Print(name .. " ready sound: " .. snd)
        PlayAlert(snd)
    elseif sub == "soon" and tonumber(arg) then
        db.soon = tonumber(arg)
        Print("'ready soon' warning starts at " .. db.soon .. " seconds")
    elseif sub == "size" and tonumber(arg) then
        local v = math.min(80, math.max(16, tonumber(arg)))
        if db.iconLink then db.iconSize = v else db.cdIconSize = v end
        Print((db.iconLink and "icon size (cooldowns and totem bar) " or "cooldown icon size ") .. v)
    elseif sub == "labels" then
        db.cdLabels = not db.cdLabels
        Print("spell names under icons " .. (db.cdLabels and "ON" or "OFF"))
    elseif sub == "hideready" then
        db.cdHideReady = not db.cdHideReady
        Print(db.cdHideReady and "only showing spells that are on cooldown" or "showing all tracked spells")
    else
        Print("cooldown commands:")
        print("  /ecp cd add <spell name or ID>   (or /ecp unlock and drag from spellbook)")
        print("  /ecp cd remove <spell>   /ecp cd list")
        print("  /ecp cd sound <spell> <" .. SoundList() .. ">")
        print("  /ecp cd soon <seconds>   - when the 'ready soon' warning starts (now " .. db.soon .. ")")
        print("  /ecp cd size <20-80>   /ecp cd hideready   /ecp cd labels")
    end
    ApplyLayout()
end

SLASH_ENHANCECHAMYPACK1 = "/ecp"
SLASH_ENHANCECHAMYPACK2 = "/enhancechamypack"
SlashCmdList.ENHANCECHAMYPACK = function(input)
    local cmd, rest = (input or ""):match("^%s*(%S*)%s*(.-)%s*$")
    cmd = (cmd or ""):lower()

    if cmd == "" or cmd == "options" or cmd == "config" or cmd == "settings" then
        if ns.OpenOptions then ns.OpenOptions() end
        return
    elseif cmd == "cd" then
        CooldownCommand(rest)
        return
    elseif cmd == "procs" and rest == "debug" then
        if ns.ProcRescan then ns.ProcRescan() end
        if ns.ProcDebug then ns.ProcDebug() end
    elseif cmd == "maelstrom" or cmd == "mw" then
        if ns.MaelstromCommand then ns.MaelstromCommand(rest) end
        return
    elseif cmd == "totem" then
        if ns.TotemCommand then ns.TotemCommand(rest) end
        return
    elseif cmd == "stats" then
        Print("fight stats are now their own addon, Enhance Chamy Stats: type /ecs.")
        return
    elseif cmd == "unlock" or cmd == "move" then
        db.locked = false
        Print("unlocked: drag the blue boxes to move them, drop spells on Cooldowns. /ecp lock when done.")
    elseif cmd == "resetpos" then
        ResetPositions()
        Print("frames moved back to their default spots.")
    elseif cmd == "lock" then
        db.locked = true
        Print("locked.")
    elseif cmd == "test" then
        ns.SetTestMode(not testMode)
        Print("test mode " .. (testMode and "ON" or "OFF"))
    elseif cmd == "toggle" then
        db.enabled = not db.enabled
        Print("attack warnings " .. (db.enabled and "enabled" or "disabled"))
    elseif cmd == "ooc" then
        db.showOutOfCombat = not db.showOutOfCombat
        Print("warn before combat starts: " .. (db.showOutOfCombat and "ON" or "OFF"))
    elseif cmd == "swing" then
        db.showAttacking = not db.showAttacking
        Print("show green ATTACKING: " .. (db.showAttacking and "ON" or "OFF"))
    elseif cmd == "timer" then
        db.swingBar = not db.swingBar
        Print("swing timer " .. (db.swingBar and "ON" or "OFF"))
    elseif cmd == "splash" then
        -- blinking READY text for every tracked skill (each skill: Settings > Cooldowns)
        local any = false
        for _, e in ipairs(db.spells) do if SkillAlert(e).text then any = true end end
        for _, e in ipairs(db.spells) do e.text = not any end
        Print("blinking READY text for every tracked skill " .. (any and "OFF" or "ON"))
    elseif cmd == "warnsound" and rest ~= "" then
        rest = rest:lower()
        if rest ~= "none" and not SOUNDS[rest] and not tonumber(rest) then
            Print("unknown sound. Choose: " .. SoundList())
            return
        end
        db.warnSound = rest
        Print("NOT ATTACKING / TOO FAR sound: " .. rest)
        PlayAlert(rest)
    elseif cmd == "scale" and tonumber(rest) then
        db.scale = math.min(3, math.max(0.5, tonumber(rest)))
        Print("scale set to " .. db.scale)
    elseif cmd == "spec" then
        local want = (rest or ""):lower()
        local alias = { auto = "auto", enh = "enhance", enhance = "enhance", enhancement = "enhance",
                        ele = "elemental", elemental = "elemental", resto = "resto", restoration = "resto" }
        if alias[want] then
            db.spec = alias[want]
            ns.SpecChanged()
        end
        Print("spec: |cffffff00" .. ns.SPEC_LABELS[db.spec or "auto"] .. "|r, working as "
            .. ns.SPEC_LABELS[ns.Spec()] .. ".  /ecp spec auto | enhance | elemental | resto")
    elseif cmd == "profile" or cmd == "profiles" then
        local P = ns.Profiles
        local sub2, name = (rest or ""):match("^(%S*)%s*(.-)$")
        sub2 = (sub2 or ""):lower()
        if sub2 == "use" and name ~= "" then
            if not P.Use(name) then Print("no profile called " .. name) end
        elseif sub2 == "new" and name ~= "" then
            if P.New(name) then P.Use(name) else Print("can't make a profile called " .. name .. " (it may already exist)") end
        elseif sub2 == "delete" and name ~= "" then
            if P.Delete(name) then Print("deleted profile " .. name) else Print("can't delete " .. name .. " (it's in use, or doesn't exist)") end
        elseif (sub2 == "spec1" or sub2 == "spec2") then
            local i = tonumber(sub2:sub(5))
            P.SetSpec(i, name ~= "" and name or nil)
            Print("spec " .. i .. (P.GetSpec(i) and (" uses profile " .. P.GetSpec(i)) or ": no profile of its own"))
        else
            Print("profile: |cffffff00" .. P.Current() .. "|r (spec " .. P.ActiveSpec() .. ")   profiles: " .. table.concat(P.List(), ", "))
            print("  /ecp profile use <name>  |  new <name> (copy of this one)  |  delete <name>")
            print("  /ecp profile spec1 <name>  |  spec2 <name>  - switch to it in that spec (no name: off)")
        end
    elseif cmd == "reset" then
        -- resets the current profile only (what the pack learned about the game stays)
        local spells = db.spells
        for k in pairs(db) do if not IsShared(k) then db[k] = nil end end
        CopyDefaults(DEFAULTS, db)
        db.spells = spells
        Print("positions and settings of profile |cffffff00" .. Char().profile .. "|r reset (your tracked spells were kept).")
        Reloaded()
    else
        Print("type |cffffff00/ecp|r to open the settings window. Commands:")
        print("  /ecp unlock (or /ecp move) | lock  - move frames, drag spells onto the Cooldowns box")
        print("  /ecp resetpos  - put all frames back where they started")
        print("  /ecp test  - preview everything")
        print("  /ecp cd  - cooldown tracker options (add spells, sounds, 'soon' timer)")
        print("  /ecp totem  - Track Totems and totem bar options")
        print("  /ecp maelstrom  - Maelstrom Weapon bar options")
        print("  /ecp warnsound <" .. SoundList() .. ">  - sound for NOT ATTACKING / TOO FAR")
        print("  /ecp toggle | ooc | swing | timer | splash")
        print("  /ecp profile  - profiles (one per spec with Dual Spec)")
        print("  /ecp spec auto | enhance | elemental | resto  - what this profile is for")
        print("  /ecp scale <0.5-3>    /ecp reset")
        return
    end
    ApplyLayout()
end
