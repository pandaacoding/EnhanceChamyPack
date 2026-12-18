-- Enhance Chamy Pack for WoW: Forever (v1.3.0)
--  * Blinking "NOT ATTACKING" / "TOO FAR" / "WRONG WAY" warnings (optional sound)
--  * Swing timer bar
--  * Cooldown tracker: countdown, "soon" warning, glow + sound + splash when ready
--  * Buff bar with totem buffs highlighted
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
    -- default layout matches the "Enhance Chamy Pack HUD" design
    statusPoint = { "CENTER", "CENTER", 0, -75 },
    swingPoint  = { "CENTER", "CENTER", 0, -125 },
    cdPoint     = { "CENTER", "CENTER", 0, -185 },
    buffPoint   = { "BOTTOMLEFT", "BOTTOMLEFT", 40, 150 },
    splashPoint = { "CENTER", "CENTER", 0, 235 },
    locked = true,
    enabled = true,
    showOutOfCombat = false,
    showAttacking = false,
    warnSound = "none",      -- sound when NOT ATTACKING / TOO FAR appears
    swingBar = true,
    buffMode = "all",        -- all / totems / off
    scale = 1.0,
    -- Display settings for each part (Settings > Display)
    -- vis: "always", "combat" (in combat only) or "hidden"
    look = {
        status = { vis = "always", scale = 1, alpha = 1, font = "Morpheus", size = 30, color = { 0.80, 0.07, 0.07 } },
        alert  = { vis = "combat", scale = 1, alpha = 1, font = "Morpheus", size = 34, color = { 1.00, 0.82, 0.29 } },
        swing  = { vis = "combat", scale = 1, alpha = 1 },
        mw     = { vis = "always", scale = 1, alpha = 1 },
        cds    = { vis = "always", scale = 1, alpha = 1 },
        totems = { vis = "always", scale = 1, alpha = 1 },
        buffs  = { vis = "always", scale = 1, alpha = 1 },
    },
    watch = {},              -- extra buff names to highlight
    spells = {},             -- tracked cooldowns: { id = 123, sound = "none" }
    soon = 3,                -- seconds left that count as "ready soon"
    splash = true,           -- big "<Spell> READY" text
    cdHideReady = false,     -- true = only show icons that are on cooldown
    cdIconSize = 48,
    cdLabels = true,         -- spell name under each cooldown icon
    seeded = false,          -- Enhancement skills added on first login
}

ns.DEFAULTS = DEFAULTS

-- Built-in sounds. You can also use any sound kit number, e.g. /ecp cd sound Stormstrike 8959
local SOUNDS = {
    raidwarning = 8959,
    readycheck  = 8960,
    alarm       = 12889,
    alarm2      = 12867,
    whisper     = 3081,
    wolf        = 1018,
}

ns.SOUNDS = SOUNDS

local TOTEM_BUFFS = {
    ["Strength of Earth"] = true, ["Stoneskin"] = true, ["Grace of Air"] = true,
    ["Mana Spring"] = true, ["Healing Stream"] = true, ["Fire Resistance"] = true,
    ["Frost Resistance"] = true, ["Nature Resistance"] = true, ["Tranquil Air"] = true,
    ["Windwall"] = true, ["Grounding Totem Effect"] = true, ["Mana Tide"] = true,
    ["Wrath of Air Totem"] = true, ["Totem of Wrath"] = true, ["Windfury Totem"] = true,
}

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

local function GetBuff(i)
    if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
        local a = C_UnitAuras.GetAuraDataByIndex("player", i, "HELPFUL")
        if not a then return nil end
        return a.name, a.icon, a.applications, a.duration, a.expirationTime
    end
    local name, icon, count, _, duration, expirationTime = UnitBuff("player", i)
    return name, icon, count, duration, expirationTime
end

-- WoW: Forever runs on the modern client, which can hide ("secret") buff and cooldown
-- values from addons during combat. Never do math on those; hand them to widgets instead.
local function IsSecret(v)
    return issecretvalue ~= nil and issecretvalue(v) or false
end
ns.IsSecret = IsSecret

local function PlayAlert(sound)
    if not sound or sound == "none" then return end
    local id = SOUNDS[sound] or tonumber(sound)
    if id then
        PlaySound(id, "Master")
    elseif type(sound) == "string" and sound:find("\\") then
        PlaySoundFile(sound, "Master")
    end
end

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

local function MakeMovable(frame, key, label, lookKey)
    frame.lookKey = lookKey
    frame:SetMovable(true)
    frame:SetClampedToScreen(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", function(self) self:StartMoving() end)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relPoint, x, y = self:GetPoint()
        db[key] = { point, relPoint, x, y }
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
        if db and not db.locked then parent:StartMoving() end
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
end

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

-- Should this part be visible right now? (Display: always / in combat only / hidden)
local function Allowed(key)
    -- Non-Shamans get the totem tracker only
    if not ns.isShaman and key ~= "totems" then return false end
    if not db.locked or testMode then return true end
    local l = db.look[key]
    local v = l and l.vis or "always"
    if v == "hidden" then return false end
    if v == "combat" then return UnitAffectingCombat("player") and true or false end
    return true
end
ns.Allowed = Allowed

local function ColorCode(c)
    return string.format("|cff%02x%02x%02x", c[1] * 255, c[2] * 255, c[3] * 255)
end

local function FontFor(l)
    return FONTS[l.font] or FONT_BIG
end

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
            PlayAlert(db.warnSound)
            lastWarnSound = GetTime()
        end
        warningShown = true
    else
        status.blink:Stop()
        status.text:SetAlpha(1)
        warningShown = false
    end
end

local RED, ORANGE, YELLOW, GREEN = "|cffcc1111", "|cffff7a00", "|cffffdd00", "|cff33ff33"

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
        swing:SetShown(not db.locked)
        if not db.locked then swing:SetValue(0.5) end
        return
    end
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
        NextRow("Stormstrike READY")
    else
        if db.mwEnabled and db.mwSplash then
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
        if db.ccAlert and ns.ccActive then NextRow("CLEARCASTING") end
        if db.splash then
            for _, name in ipairs(readyAlerts) do NextRow(name .. " READY") end
        end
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

local function ShowSplash() end   -- the old one-time splash is now the alert area above

-- Does this tracked skill get a blinking READY alert? (default: Stormstrike only)
local function AlertOn(entry, name)
    if entry.alert == nil then return name == "Stormstrike" end
    return entry.alert
end
ns.AlertOn = function(entry) return AlertOn(entry, (SpellInfo(entry.id))) end

local cdIcons = {}
local RebuildCooldowns -- forward
local SeedEnhancement  -- forward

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
        if e.id == id then Print(name .. " is already tracked") return end
    end
    table.insert(db.spells, { id = id, sound = "none", alert = true })
    Print("now tracking " .. name .. ". Add a sound with: /ecp cd sound " .. name .. " readycheck")
    RebuildCooldowns()
end

local function FindSpellIndex(text)
    text = (text or ""):lower()
    for i, e in ipairs(db.spells) do
        local name = SpellInfo(e.id)
        if (name and name:lower() == text) or tostring(e.id) == text then return i, e, name end
    end
end

-- First login on a Shaman: track the Enhancement skills you actually know
local ENHANCE_SPELLS = { "Stormstrike", "Earth Shock", "Flame Shock", "Grounding Totem", "Shamanistic Rage" }

SeedEnhancement = function()
    if db.seeded then return end
    db.seeded = true
    local _, class = UnitClass("player")
    if class ~= "SHAMAN" or #db.spells > 0 then return end
    local added = {}
    for _, spell in ipairs(ENHANCE_SPELLS) do
        local name, _, id = SpellInfo(spell)
        local known = id and ((IsPlayerSpell and IsPlayerSpell(id)) or (IsSpellKnown and IsSpellKnown(id)))
        if known then
            table.insert(db.spells, { id = id, sound = "none", alert = (name == "Stormstrike") })
            added[#added + 1] = name
        end
    end
    if #added > 0 then
        Print("tracking your Enhancement skills: " .. table.concat(added, ", ") .. ". Change with /ecp cd")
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

    ForwardDrag(b, cds)
    cdIcons[i] = b
    return b
end

RebuildCooldowns = function()
    local size = db.cdIconSize
    for i, e in ipairs(db.spells) do
        local b = cdIcons[i] or NewCDIcon(i)
        local name, icon = SpellInfo(e.id)
        b.index, b.spellID, b.entry, b.name = i, e.id, e, name or "?"
        b.label:SetWidth(size + 14)
        b.label:SetText(db.cdLabels and b.name or "")
        b.icon:SetTexture(icon or 134400)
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
    cds:SetHeight(size + (db.cdLabels and 26 or 4))
end

local function LayoutCooldowns(visible)
    local size, gap = db.cdIconSize, 12
    local n = #visible
    local width = math.max(200, n * (size + gap) - gap)
    cds:SetWidth(width)
    local x = (width - (n * (size + gap) - gap)) / 2
    for _, b in ipairs(visible) do
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", cds, "TOPLEFT", x, -2)
        b:Show()
        x = x + size + gap
    end
end

-- Used when the game hides cooldown numbers from addons: the game's own cooldown
-- swipe and countdown still work, we just can't do the glow / "soon" logic.
local function SecretCooldown(b)
    b.glowAnim:Stop()
    b.glow:Hide()
    b.icon:SetDesaturated(false)
    b.icon:SetVertexColor(1, 1, 1)
    b.timer:SetText("")
    if b.cooldown.SetHideCountdownNumbers then b.cooldown:SetHideCountdownNumbers(false) end
    local s, d = GetCD(b.spellID)
    pcall(b.cooldown.SetCooldown, b.cooldown, s, d)
    b.secret = true
    return true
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
            onCD, remaining, start, duration = (i % 2 == 0), (i % 4 == 0) and 2.4 or 12, now - 3, 15
        end

        if onCD then
            b.wasOnCD = true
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
                b.icon:SetDesaturated(true)
                b.icon:SetVertexColor(0.55, 0.55, 0.55)
                b.timer:SetTextColor(1, 1, 1)
                b.timer:SetText(remaining > 0 and FormatTime(remaining) or "")
            end
        else
            -- READY
            if b.wasOnCD then
                b.wasOnCD = nil
                PlayAlert(b.entry.sound)
            end
            b.cooldown:SetCooldown(0, 0)
            b.timer:SetText("")
            b.icon:SetDesaturated(false)
            b.glow:SetVertexColor(1, 0.85, 0.2)
            local usable, noMana = IsUsable(b.spellID)
            local inRange = hostile and SpellInRange(b.spellID)
            if noMana then
                b.icon:SetVertexColor(0.35, 0.45, 1)
            elseif inRange == false then
                b.icon:SetVertexColor(1, 0.25, 0.25)
            elseif not usable then
                b.icon:SetVertexColor(0.5, 0.5, 0.5)
            else
                b.icon:SetVertexColor(1, 1, 1)
            end
            if usable and AlertOn(b.entry, b.name) then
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
        if not ok then onCD = SecretCooldown(b) end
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
-- 4) Buff bar
---------------------------------------------------------------------------
local ICON_SIZE, ICON_GAP, PER_ROW = 30, 6, 10

local buffs = CreateFrame("Frame", "EnhanceChamyPackBuffFrame", UIParent)
buffs:SetSize(PER_ROW * (ICON_SIZE + ICON_GAP), ICON_SIZE + 20)
buffs:SetFrameStrata("MEDIUM")
buffs.label = buffs:CreateFontString(nil, "OVERLAY", "GameFontNormal")
buffs.label:SetPoint("BOTTOMLEFT", buffs, "TOPLEFT", 0, 2)
buffs.label:SetJustifyH("LEFT")

local buffIcons = {}

local function GetBuffIcon(i)
    if buffIcons[i] then return buffIcons[i] end
    local b = CreateFrame("Frame", nil, buffs)
    b:SetSize(ICON_SIZE, ICON_SIZE)
    b.border = b:CreateTexture(nil, "BACKGROUND")
    b.border:SetPoint("TOPLEFT", -2, 2)
    b.border:SetPoint("BOTTOMRIGHT", 2, -2)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b.count = b:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    b.count:SetPoint("BOTTOMRIGHT", 2, -1)
    b.time = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.time:SetPoint("TOP", b, "BOTTOM", 0, -2)
    b:EnableMouse(true)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT")
        if self.slot then
            GameTooltip:SetInventoryItem("player", self.slot)
        elseif self.auraIndex then
            GameTooltip:SetUnitBuff("player", self.auraIndex)
        end
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    ForwardDrag(b, buffs)
    buffIcons[i] = b
    return b
end

local function PlaceBuffIcon(b, n)
    local col = (n - 1) % PER_ROW
    local row = math.floor((n - 1) / PER_ROW)
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", buffs, "TOPLEFT", col * (ICON_SIZE + ICON_GAP), -row * (ICON_SIZE + 20))
    b:Show()
end

local function UpdateBuffs()
    if db.buffMode == "off" or not Allowed("buffs") then buffs:Hide() return end
    buffs:Show()
    local n, totemNames, now = 0, {}, GetTime()

    for i = 1, 40 do
        local name, icon, count, duration, expirationTime = GetBuff(i)
        if not name then break end
        local isTotem = (TOTEM_BUFFS[name] or db.watch[name]) and true or false
        if isTotem then totemNames[#totemNames + 1] = name end
        if db.buffMode == "all" or isTotem then
            n = n + 1
            local b = GetBuffIcon(n)
            b.auraIndex, b.slot = i, nil
            b.icon:SetTexture(icon)
            b.count:SetText((count and count > 1) and count or "")
            if isTotem then b.border:SetColorTexture(0.1, 1, 0.1, 1) else b.border:SetColorTexture(0, 0, 0, 1) end
            if duration and duration > 0 and expirationTime and expirationTime > 0 then
                b.time:SetText(FormatTime(math.max(0, expirationTime - now)))
            else
                b.time:SetText("")
            end
            PlaceBuffIcon(b, n)
        end
    end

    if GetWeaponEnchantInfo then
        local hasMain, mainExp, _, _, hasOff, offExp = GetWeaponEnchantInfo()
        local function AddWeapon(has, expMs, slot)
            if not has then return end
            n = n + 1
            local b = GetBuffIcon(n)
            b.auraIndex, b.slot = nil, slot
            b.icon:SetTexture(GetInventoryItemTexture("player", slot))
            b.count:SetText("")
            b.border:SetColorTexture(0.2, 0.6, 1, 1)
            b.time:SetText(expMs and FormatTime(expMs / 1000) or "")
            PlaceBuffIcon(b, n)
        end
        AddWeapon(hasMain, mainExp, 16)
        AddWeapon(hasOff, offExp, 17)
    end

    for i = n + 1, #buffIcons do buffIcons[i]:Hide() end

    -- totem buffs are marked by their green border; no text needed
    buffs.label:SetText("")
end

-- Simple buff bar for when the game hides buff details in combat: icons only
local function UpdateBuffsSecret()
    if not Allowed("buffs") then buffs:Hide() return end
    if db.buffMode ~= "all" or not (C_UnitAuras and C_UnitAuras.GetAuraDataByIndex) then return end
    local n = 0
    for i = 1, 40 do
        local a = C_UnitAuras.GetAuraDataByIndex("player", i, "HELPFUL")
        if not a then break end
        n = n + 1
        local b = GetBuffIcon(n)
        b.auraIndex, b.slot = i, nil
        b.icon:SetTexture(a.icon)
        b.count:SetText("")
        b.time:SetText("")
        b.border:SetColorTexture(0, 0, 0, 1)
        PlaceBuffIcon(b, n)
    end
    for i = n + 1, #buffIcons do buffIcons[i]:Hide() end
end

---------------------------------------------------------------------------
-- Layout / lock
---------------------------------------------------------------------------
-- Small bar at the top of the screen while moving frames or in test mode
local panel = CreateFrame("Frame", "EnhanceChamyPackMovePanel", UIParent)
panel:SetSize(520, 62)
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

local function LayoutPanel()
    local unlocked = not db.locked
    panel:SetShown(unlocked or testMode)
    if unlocked then
        panel.title:SetText("Enhance Chamy Pack: drag the blue boxes to move them")
    else
        panel.title:SetText("Enhance Chamy Pack: test mode")
    end
    local shown = {}
    if unlocked then shown[#shown + 1] = panel.lock end
    if testMode then shown[#shown + 1] = panel.stop end
    if unlocked then shown[#shown + 1] = panel.reset end
    shown[#shown + 1] = panel.settings
    for _, b in ipairs({ panel.lock, panel.stop, panel.reset, panel.settings }) do b:Hide() end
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

local function ApplyLayout()
    local unlocked = not db.locked
    for frame, key in pairs(movables) do
        local p = db[key]
        local l = frame.lookKey and db.look[frame.lookKey]
        frame:SetScale(db.scale * (l and l.scale or 1))
        frame:SetAlpha(l and l.alpha or 1)
        frame:ClearAllPoints()
        frame:SetPoint(p[1], UIParent, p[2], p[3], p[4])
        frame:EnableMouse(unlocked)
        frame.bg:SetShown(unlocked)
        frame.moveLabel:SetShown(unlocked)
    end
    cds.hint:SetShown(unlocked)
    LayoutPanel()
    for _, b in ipairs(cdIcons) do b:EnableMouse(unlocked) end
    local sl = db.look.status
    status.text:SetFont(FontFor(sl), sl.size, "THICKOUTLINE")
    RebuildCooldowns()
    UpdateStatus()
    UpdateSwing()
    UpdateCooldowns()
    UpdateAlerts()
    UpdateBuffs()
end

ns.ApplyLayout = function() if loggedIn then ApplyLayout() end end
ns.ResetPositions = ResetPositions
ns.AddSpell = function(spell) AddSpell(spell) end
ns.RemoveSpell = function(i) RemoveSpell(i) end
ns.SpellInfo = SpellInfo
ns.ShowSplash = function(...) ShowSplash(...) end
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
local events = CreateFrame("Frame")
for _, e in ipairs({
    "ADDON_LOADED", "PLAYER_LOGIN", "PLAYER_ENTER_COMBAT", "PLAYER_LEAVE_COMBAT",
    "PLAYER_TARGET_CHANGED", "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED",
    "UI_ERROR_MESSAGE", "UNIT_AURA", "ACTIONBAR_SLOT_CHANGED", "UNIT_INVENTORY_CHANGED",
}) do
    events:RegisterEvent(e)
end
if CombatLogGetCurrentEventInfo then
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
        EnhanceChamyPackDB = EnhanceChamyPackDB or {}
        CopyDefaults(DEFAULTS, EnhanceChamyPackDB)
        db = EnhanceChamyPackDB
        ns.db = db
        MakeMovable(status, "statusPoint", "Attack warning", "status")
        MakeMovable(swing, "swingPoint", "Swing timer", "swing")
        MakeMovable(cds, "cdPoint", "Cooldowns", "cds")
        MakeMovable(buffs, "buffPoint", "Buffs", "buffs")
        MakeMovable(splash, "splashPoint", "Alert text", "alert")
        self:UnregisterEvent("ADDON_LOADED")
        return

    elseif event == "PLAYER_LOGIN" then
        playerGUID = UnitGUID("player")
        local _, class = UnitClass("player")
        ns.isShaman = class == "SHAMAN"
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

    elseif event == "UNIT_AURA" or event == "UNIT_INVENTORY_CHANGED" then
        if ... == "player" and loggedIn then UpdateBuffs() end
        return

    elseif event == "ACTIONBAR_SLOT_CHANGED" then
        FindAttackSlot()
    end

    if loggedIn then UpdateStatus() end
end)

local tFast, tBuff = 0, 0
events:SetScript("OnUpdate", function(_, elapsed)
    if not loggedIn then return end
    tFast = tFast + elapsed
    tBuff = tBuff + elapsed
    if tFast > 0.05 then
        tFast = 0
        pcall(UpdateStatus)
        pcall(UpdateSwing)
        pcall(UpdateCooldowns)
        pcall(UpdateAlerts)
    end
    if tBuff > 0.5 then
        tBuff = 0
        if not pcall(UpdateBuffs) then pcall(UpdateBuffsSecret) end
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
        db.cdIconSize = math.min(80, math.max(20, tonumber(arg)))
        Print("cooldown icon size " .. db.cdIconSize)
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
    elseif cmd == "maelstrom" or cmd == "mw" then
        if ns.MaelstromCommand then ns.MaelstromCommand(rest) end
        return
    elseif cmd == "totem" then
        if ns.TotemCommand then ns.TotemCommand(rest) end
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
        db.splash = not db.splash
        Print("blinking READY alerts for skills " .. (db.splash and "ON" or "OFF"))
    elseif cmd == "warnsound" and rest ~= "" then
        rest = rest:lower()
        if rest ~= "none" and not SOUNDS[rest] and not tonumber(rest) then
            Print("unknown sound. Choose: " .. SoundList())
            return
        end
        db.warnSound = rest
        Print("NOT ATTACKING / TOO FAR sound: " .. rest)
        PlayAlert(rest)
    elseif cmd == "buffs" and (rest == "all" or rest == "totems" or rest == "off") then
        db.buffMode = rest
        Print("buff bar: " .. rest)
    elseif cmd == "watch" and rest ~= "" then
        db.watch[rest] = true
        Print("now highlighting buff: " .. rest)
    elseif cmd == "unwatch" and rest ~= "" then
        db.watch[rest] = nil
        Print("stopped highlighting buff: " .. rest)
    elseif cmd == "scale" and tonumber(rest) then
        db.scale = math.min(3, math.max(0.5, tonumber(rest)))
        Print("scale set to " .. db.scale)
    elseif cmd == "reset" then
        local spells = db.spells
        wipe(EnhanceChamyPackDB)
        CopyDefaults(DEFAULTS, EnhanceChamyPackDB)
        db.spells = spells
        Print("positions and settings reset (your tracked spells were kept).")
    else
        Print("type |cffffff00/ecp|r to open the settings window. Commands:")
        print("  /ecp unlock (or /ecp move) | lock  - move frames, drag spells onto the Cooldowns box")
        print("  /ecp resetpos  - put all frames back where they started")
        print("  /ecp test  - preview everything")
        print("  /ecp cd  - cooldown tracker options (add spells, sounds, 'soon' timer)")
        print("  /ecp totem  - totem tracker options (which totems, icon sizes)")
        print("  /ecp maelstrom  - Maelstrom Weapon bar options")
        print("  /ecp warnsound <" .. SoundList() .. ">  - sound for NOT ATTACKING / TOO FAR")
        print("  /ecp toggle | ooc | swing | timer | splash")
        print("  /ecp buffs all | totems | off    /ecp watch <buff>   /ecp unwatch <buff>")
        print("  /ecp scale <0.5-3>    /ecp reset")
        return
    end
    ApplyLayout()
end
