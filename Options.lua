-- Enhance Chamy Pack: settings window (/ecp)
-- Tabs: General, Cooldowns, Totems, Maelstrom. Every change applies right away.

local ADDON_NAME, ns = ...

local SOUND_CHOICES = { "none", "wolf", "readycheck", "raidwarning", "alarm", "alarm2", "whisper" }
local SOUND_LABELS = { none = "None", wolf = "Wolf howl", readycheck = "Ready check", raidwarning = "Raid warning",
    alarm = "Alarm", alarm2 = "Alarm 2", whisper = "Whisper" }
local FONT_TITLE = "Fonts\\MORPHEUS.TTF"

local refreshers = {}
local function Refresh()
    if not ns.db then return end
    for _, f in ipairs(refreshers) do f() end
end
local function Changed()
    if ns.ApplyLayout then ns.ApplyLayout() end
    if ns.MaelstromRefresh then ns.MaelstromRefresh() end
    Refresh()
end

---------------------------------------------------------------------------
-- Window
---------------------------------------------------------------------------
local win = CreateFrame("Frame", "EnhanceChamyPackOptions", UIParent)
win:SetSize(580, 520)
win:SetPoint("CENTER")
win:SetFrameStrata("DIALOG")
win:SetToplevel(true)
win:SetClampedToScreen(true)
win:EnableMouse(true)
win:SetMovable(true)
win:RegisterForDrag("LeftButton")
win:SetScript("OnDragStart", win.StartMoving)
win:SetScript("OnDragStop", win.StopMovingOrSizing)
win:Hide()
tinsert(UISpecialFrames, "EnhanceChamyPackOptions")   -- Esc closes it

do
    local bg = win:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.04, 0.09, 0.10, 0.97)
    local function Edge(p1, p2, w, h)
        local t = win:CreateTexture(nil, "BORDER")
        t:SetColorTexture(0.85, 0.68, 0.25, 0.9)
        t:SetPoint(p1)
        t:SetPoint(p2)
        if w then t:SetWidth(w) end
        if h then t:SetHeight(h) end
    end
    Edge("TOPLEFT", "TOPRIGHT", nil, 2)
    Edge("BOTTOMLEFT", "BOTTOMRIGHT", nil, 2)
    Edge("TOPLEFT", "BOTTOMLEFT", 2, nil)
    Edge("TOPRIGHT", "BOTTOMRIGHT", 2, nil)
end

local title = win:CreateFontString(nil, "OVERLAY")
title:SetFont(FONT_TITLE, 24, "OUTLINE")
title:SetTextColor(1, 0.82, 0.29)
title:SetPoint("TOPLEFT", 18, -14)
title:SetText("Enhance Chamy Pack")

local close = CreateFrame("Button", nil, win, "UIPanelCloseButton")
close:SetPoint("TOPRIGHT", -4, -4)

---------------------------------------------------------------------------
-- Widget helpers
---------------------------------------------------------------------------
local function Label(page, x, y, text, template)
    local t = page:CreateFontString(nil, "OVERLAY", template or "GameFontNormal")
    t:SetPoint("TOPLEFT", x, y)
    t:SetJustifyH("LEFT")
    t:SetText(text)
    return t
end

local function Note(page, x, y, width, text)
    local t = Label(page, x, y, text, "GameFontHighlightSmall")
    t:SetWidth(width)
    t:SetTextColor(0.72, 0.82, 0.84)
    return t
end

local function Check(page, x, y, text, get, set)
    local c = CreateFrame("CheckButton", nil, page, "UICheckButtonTemplate")
    c:SetSize(26, 26)
    c:SetPoint("TOPLEFT", x, y)
    local t = page:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    t:SetPoint("LEFT", c, "RIGHT", 4, 1)
    t:SetText(text)
    c:SetScript("OnClick", function(self)
        set(self:GetChecked() and true or false)
        Changed()
    end)
    table.insert(refreshers, function() c:SetChecked(get() and true or false) end)
    return c
end

local function Slider(page, x, y, text, min, max, step, get, set, fmt)
    local label = Label(page, x, y, text)
    local s = CreateFrame("Slider", nil, page)
    s:SetOrientation("HORIZONTAL")
    s:SetSize(220, 16)
    s:SetPoint("TOPLEFT", x, y - 20)
    s:SetMinMaxValues(min, max)
    s:SetValueStep(step)
    if s.SetObeyStepOnDrag then s:SetObeyStepOnDrag(true) end
    s:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
    s:EnableMouse(true)
    local track = s:CreateTexture(nil, "BACKGROUND")
    track:SetColorTexture(0.22, 0.30, 0.32, 1)
    track:SetHeight(6)
    track:SetPoint("LEFT")
    track:SetPoint("RIGHT")
    local function Show(v)
        label:SetText(text .. ":  |cffffffff" .. (fmt and fmt(v) or tostring(v)) .. "|r")
    end
    local quiet = false
    s:SetScript("OnValueChanged", function(_, v)
        v = math.floor(v / step + 0.5) * step
        Show(v)
        if not quiet then
            set(v)
            Changed()
        end
    end)
    table.insert(refreshers, function()
        quiet = true
        s:SetValue(get())
        Show(get())
        quiet = false
    end)
    return s
end

-- Dropdowns: one shared pop-up list
local menu = CreateFrame("Frame", "EnhanceChamyPackDropdownList", UIParent)
menu:SetFrameStrata("FULLSCREEN_DIALOG")
menu:SetClampedToScreen(true)
menu:EnableMouse(true)
menu:Hide()
do
    local bg = menu:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.02, 0.05, 0.06, 0.98)
    local edge = menu:CreateTexture(nil, "BORDER")
    edge:SetPoint("TOPLEFT", -1, 1)
    edge:SetPoint("BOTTOMRIGHT", 1, -1)
    edge:SetColorTexture(0.85, 0.68, 0.25, 0.8)
    edge:SetDrawLayer("BACKGROUND", -1)
end
menu.items = {}

local function OpenMenu(owner, choices, labels, current, onPick)
    local w = owner:GetWidth()
    for i, v in ipairs(choices) do
        local b = menu.items[i]
        if not b then
            b = CreateFrame("Button", nil, menu)
            b:SetHeight(20)
            b.hl = b:CreateTexture(nil, "HIGHLIGHT")
            b.hl:SetAllPoints()
            b.hl:SetColorTexture(1, 0.82, 0.29, 0.2)
            b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
            b.text:SetPoint("LEFT", 8, 0)
            menu.items[i] = b
        end
        b:SetWidth(w - 4)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", 2, -2 - (i - 1) * 20)
        local label = tostring(labels and labels[v] or v)
        b.text:SetText(v == current and ("|cffffd100" .. label .. "|r") or label)
        b:SetScript("OnClick", function()
            menu:Hide()
            onPick(v)
        end)
        b:Show()
    end
    for i = #choices + 1, #menu.items do menu.items[i]:Hide() end
    menu:SetSize(w, #choices * 20 + 4)
    menu:ClearAllPoints()
    menu:SetPoint("TOPLEFT", owner, "BOTTOMLEFT", 0, -2)
    menu.owner = owner
    menu:Show()
end

local function DropdownBox(parent, width, getText, onOpen)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(width, 24)
    local bg = b:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.10, 0.16, 0.18, 1)
    local edge = b:CreateTexture(nil, "BACKGROUND", nil, -1)
    edge:SetPoint("TOPLEFT", -1, 1)
    edge:SetPoint("BOTTOMRIGHT", 1, -1)
    edge:SetColorTexture(0.35, 0.45, 0.47, 1)
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.06)
    b.value = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    b.value:SetPoint("LEFT", 8, 0)
    b.value:SetPoint("RIGHT", -24, 0)
    b.value:SetJustifyH("LEFT")
    local arrow = b:CreateTexture(nil, "OVERLAY")
    arrow:SetTexture("Interface\\Buttons\\UI-ScrollBar-ScrollDownButton-Up")
    arrow:SetSize(22, 22)
    arrow:SetPoint("RIGHT", 0, 0)
    b:SetScript("OnClick", function(self)
        if menu:IsShown() and menu.owner == self then
            menu:Hide()
        else
            onOpen(self)
        end
    end)
    table.insert(refreshers, function() b.value:SetText(getText()) end)
    return b
end

-- Label above a dropdown box
local function Dropdown(page, x, y, text, choices, get, set, width, labels)
    Label(page, x, y, text)
    local b = DropdownBox(page, width or 230,
        function() local v = get() return tostring(labels and labels[v] or v) end,
        function(self)
            OpenMenu(self, choices, labels, get(), function(v)
                set(v)
                Changed()
            end)
        end)
    b:SetPoint("TOPLEFT", x, y - 18)
    return b
end

local function Button(parent, text, width, onClick)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width, 24)
    b:SetText(text)
    b:SetScript("OnClick", onClick)
    return b
end

local function DB() return ns.db end

---------------------------------------------------------------------------
-- Tabs
---------------------------------------------------------------------------
local pages, tabs = {}, {}
local current = 1

local function ShowPage(i)
    current = i
    menu:Hide()
    for n, p in ipairs(pages) do
        p:SetShown(n == i)
        if tabs[n].sel then tabs[n].sel:SetShown(n == i) end
    end
    Refresh()
end

local function NewPage(name)
    local i = #pages + 1
    local p = CreateFrame("Frame", nil, win)
    p:SetPoint("TOPLEFT", 20, -92)
    p:SetPoint("BOTTOMRIGHT", -20, 52)
    p:Hide()
    pages[i] = p
    local t = Button(win, name, 104, function() ShowPage(i) end)
    t:SetPoint("TOPLEFT", 16 + (i - 1) * 110, -50)
    t.sel = t:CreateTexture(nil, "OVERLAY")
    t.sel:SetColorTexture(1, 0.82, 0.29, 1)
    t.sel:SetHeight(2)
    t.sel:SetPoint("TOPLEFT", t, "BOTTOMLEFT", 4, -2)
    t.sel:SetPoint("TOPRIGHT", t, "BOTTOMRIGHT", -4, -2)
    t.pageName = name
    tabs[i] = t
    return p
end

---------------------------------------------------------------------------
-- General
---------------------------------------------------------------------------
do
    local p = NewPage("General")
    Label(p, 0, 0, "Attack warnings")
    Check(p, 0, -20, "Show NOT ATTACKING / TOO FAR", function() return DB().enabled end, function(v) DB().enabled = v end)
    Check(p, 0, -46, "Warn before combat starts", function() return DB().showOutOfCombat end, function(v) DB().showOutOfCombat = v end)
    Check(p, 0, -72, "Show green ATTACKING while swinging", function() return DB().showAttacking end, function(v) DB().showAttacking = v end)
    Dropdown(p, 4, -104, "Warning sound", SOUND_CHOICES, function() return DB().warnSound end,
        function(v) DB().warnSound = v ns.PlayAlert(v) end, 200, SOUND_LABELS)

    Label(p, 0, -160, "Other parts")
    Check(p, 0, -180, "Swing timer bar", function() return DB().swingBar end, function(v) DB().swingBar = v end)
    Check(p, 0, -206, "Blinking READY alerts for skills", function() return DB().splash end, function(v) DB().splash = v end)
    Dropdown(p, 4, -238, "Buff bar shows", { "all", "totems", "off" }, function() return DB().buffMode end,
        function(v) DB().buffMode = v end, 200, { all = "All my buffs", totems = "Totem buffs only", off = "Off" })

    Slider(p, 300, 0, "Overall size", 0.5, 2, 0.05, function() return DB().scale end, function(v) DB().scale = v end,
        function(v) return string.format("%.2f", v) end)
    Note(p, 300, -60, 230, "Fonts, colors, sizes and in-combat-only settings for each part are on the Display tab.\n\nTo move things, click Move frames below, drag the blue boxes, then click Lock frames.\n\nTest mode shows every part with sample values, so you can see your layout without a fight.")
end

---------------------------------------------------------------------------
-- Cooldowns
---------------------------------------------------------------------------
do
    local p = NewPage("Cooldowns")
    Label(p, 0, 0, "Tracked skills")
    Note(p, 0, -18, 520, "Type a skill name and click Add, or drag a skill from your spellbook onto this list. Alert = blinking \"<Skill> READY\" text while it's ready.")

    local box = CreateFrame("EditBox", nil, p, "InputBoxTemplate")
    box:SetSize(200, 22)
    box:SetPoint("TOPLEFT", 6, -44)
    box:SetAutoFocus(false)
    local function AddFromBox()
        local text = box:GetText()
        if text and text ~= "" then
            ns.AddSpell(tonumber(text) or text)
            box:SetText("")
            box:ClearFocus()
            Changed()
        end
    end
    box:SetScript("OnEnterPressed", AddFromBox)
    box:SetScript("OnEscapePressed", box.ClearFocus)
    local add = Button(p, "Add", 70, AddFromBox)
    add:SetPoint("LEFT", box, "RIGHT", 8, 0)

    local list = CreateFrame("Frame", nil, p)
    list:SetPoint("TOPLEFT", 0, -74)
    list:SetSize(530, 8 * 28)
    list:EnableMouse(true)
    local function AcceptDrop()
        local kind, _, _, spellID = GetCursorInfo()
        if kind == "spell" and spellID then
            ClearCursor()
            ns.AddSpell(spellID)
            Changed()
        end
    end
    list:SetScript("OnReceiveDrag", AcceptDrop)
    list:SetScript("OnMouseUp", AcceptDrop)
    local listBg = list:CreateTexture(nil, "BACKGROUND")
    listBg:SetAllPoints()
    listBg:SetColorTexture(1, 1, 1, 0.04)

    local rows = {}
    for i = 1, 8 do
        local r = CreateFrame("Frame", nil, list)
        r:SetSize(530, 26)
        r:SetPoint("TOPLEFT", 0, -(i - 1) * 28)
        r.icon = r:CreateTexture(nil, "ARTWORK")
        r.icon:SetSize(22, 22)
        r.icon:SetPoint("LEFT", 4, 0)
        r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        r.name = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        r.name:SetPoint("LEFT", r.icon, "RIGHT", 8, 0)
        r.name:SetWidth(150)
        r.name:SetJustifyH("LEFT")
        r.sound = DropdownBox(r, 150,
            function()
                local e = DB().spells[i]
                local v = e and e.sound or "none"
                return "Sound: " .. (SOUND_LABELS[v] or v)
            end,
            function(self)
                local e = DB().spells[i]
                if not e then return end
                OpenMenu(self, SOUND_CHOICES, SOUND_LABELS, e.sound or "none", function(v)
                    e.sound = v
                    ns.PlayAlert(v)
                    Refresh()
                end)
            end)
        r.sound:SetPoint("LEFT", 188, 0)
        r.alert = CreateFrame("CheckButton", nil, r, "UICheckButtonTemplate")
        r.alert:SetSize(24, 24)
        r.alert:SetPoint("LEFT", r.sound, "RIGHT", 6, 0)
        r.alertLabel = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        r.alertLabel:SetPoint("LEFT", r.alert, "RIGHT", 0, 1)
        r.alertLabel:SetText("Alert")
        r.alert:SetScript("OnClick", function(self)
            local e = DB().spells[i]
            if e then e.alert = self:GetChecked() and true or false end
            Changed()
        end)
        r.remove = Button(r, "Remove", 80, function()
            ns.RemoveSpell(i)
            Changed()
        end)
        r.remove:SetPoint("LEFT", r.alertLabel, "RIGHT", 14, -1)
        rows[i] = r
    end
    local empty = Note(list, 8, -8, 500, "No skills tracked yet.")

    table.insert(refreshers, function()
        local spells = DB().spells
        for i, r in ipairs(rows) do
            local e = spells[i]
            if e then
                local name, icon = ns.SpellInfo(e.id)
                r.icon:SetTexture(icon or "Interface\\Icons\\INV_Misc_QuestionMark")
                r.name:SetText(name or tostring(e.id))
                r.alert:SetChecked(ns.AlertOn(e) and true or false)
                r:Show()
            else
                r:Hide()
            end
        end
        empty:SetShown(#spells == 0)
    end)

    Slider(p, 0, -310, "\"Ready soon\" warning (seconds)", 0, 10, 0.5, function() return DB().soon end, function(v) DB().soon = v end)
    Slider(p, 0, -352, "Icon size", 20, 80, 2, function() return DB().cdIconSize end, function(v) DB().cdIconSize = v end)
    Check(p, 290, -310, "Show skill names under icons", function() return DB().cdLabels end, function(v) DB().cdLabels = v end)
    Check(p, 290, -336, "Hide icons while they're ready", function() return DB().cdHideReady end, function(v) DB().cdHideReady = v end)
end

---------------------------------------------------------------------------
-- Totems
---------------------------------------------------------------------------
do
    local p = NewPage("Totems")
    Label(p, 0, 0, "Totems to watch (yours and other Shamans')")
    local WATCH = {
        "Windfury", "Grace of Air", "Strength of Earth", "Mana Spring",
        "Healing Stream", "Stoneskin", "Tranquil Air", "Windwall",
        "Nature Resistance", "Fire Resistance", "Frost Resistance", "Mana Tide",
    }
    for i, name in ipairs(WATCH) do
        local col = (i - 1) % 3
        local row = math.floor((i - 1) / 3)
        Check(p, col * 180, -20 - row * 26, name,
            function() return DB().totemWatch[name] == true end,
            function(v) DB().totemWatch[name] = v end)
    end

    Label(p, 0, -136, "Options")
    Check(p, 0, -156, "Tracker on", function() return DB().totemBar end, function(v) DB().totemBar = v end)
    Check(p, 0, -182, "Always show all of my own totems", function() return DB().totemMineAll end, function(v) DB().totemMineAll = v end)
    Check(p, 0, -208, "Show other Shamans' totems", function() return DB().totemOthers end, function(v) DB().totemOthers = v end)
    Check(p, 0, -234, "Include the whole raid (not just my party)", function() return DB().totemRaid end, function(v) DB().totemRaid = v end)
    Check(p, 300, -262, "Show totems I'm getting buffs from", function() return DB().totemFromBuffs end, function(v) DB().totemFromBuffs = v end)
    Dropdown(p, 4, -266, "Red running border when out of range", { "combat", "always", "off" },
        function() return DB().totemAnts end, function(v) DB().totemAnts = v end, 220,
        { combat = "In combat only", always = "Always", off = "Off" })

    Slider(p, 300, -156, "My totem icon size", 20, 96, 2, function() return DB().totemMine end, function(v) DB().totemMine = v end)
    Slider(p, 300, -206, "Other Shamans' icon size", 16, 96, 2, function() return DB().totemOther end, function(v) DB().totemOther = v end)
end

---------------------------------------------------------------------------
-- Procs: Maelstrom Weapon, Windfury, Clearcasting
---------------------------------------------------------------------------
do
    local p = NewPage("Procs")
    Label(p, 0, 0, "Maelstrom Weapon")
    Check(p, 0, -20, "Show the Maelstrom bar", function() return DB().mwEnabled end, function(v) DB().mwEnabled = v end)
    Check(p, 0, -46, "MAELSTROM READY alert", function() return DB().mwSplash end, function(v) DB().mwSplash = v end)
    Check(p, 0, -72, "Hide out of combat with no stacks", function() return DB().mwHideEmpty end, function(v) DB().mwHideEmpty = v end)
    Dropdown(p, 4, -102, "Alert at", { 1, 2, 3, 4, 5 }, function() return DB().mwAlertAt end, function(v) DB().mwAlertAt = v end, 100,
        { [1] = "1 stack", [2] = "2 stacks", [3] = "3 stacks", [4] = "4 stacks", [5] = "5 stacks" })
    Dropdown(p, 120, -102, "Full-stack sound", SOUND_CHOICES, function() return DB().mwSound end,
        function(v) DB().mwSound = v ns.PlayAlert(v) end, 150, SOUND_LABELS)

    Label(p, 0, -160, "Windfury")
    Check(p, 0, -180, "Windfury proc alerts", function() return DB().wfEnabled end, function(v) DB().wfEnabled = v end)
    Check(p, 0, -206, "Windfury Weapon procs", function() return DB().wfWeapon end, function(v) DB().wfWeapon = v end)
    Check(p, 0, -232, "Windfury Totem procs", function() return DB().wfTotem end, function(v) DB().wfTotem = v end)
    Check(p, 0, -258, "Flash \"WINDFURY!\" text", function() return DB().wfText end, function(v) DB().wfText = v end)
    Dropdown(p, 4, -290, "Proc sound", SOUND_CHOICES, function() return DB().wfSound end,
        function(v) DB().wfSound = v ns.PlayAlert(v) end, 150, SOUND_LABELS)
    local test = Button(p, "Test", 70, function() if ns.TestWindfury then ns.TestWindfury() end end)
    test:SetPoint("TOPLEFT", 166, -308)

    Slider(p, 300, 0, "Maelstrom bar width", 80, 500, 10, function() return DB().mwWidth end, function(v) DB().mwWidth = v end)
    Slider(p, 300, -50, "Maelstrom bar height", 8, 40, 2, function() return DB().mwHeight end, function(v) DB().mwHeight = v end)

    Label(p, 300, -110, "Clearcasting")
    Check(p, 300, -130, "CLEARCASTING alert", function() return DB().ccAlert end, function(v) DB().ccAlert = v end)
    Dropdown(p, 304, -162, "Clearcasting sound", SOUND_CHOICES, function() return DB().ccSound end,
        function(v) DB().ccSound = v ns.PlayAlert(v) end, 200, SOUND_LABELS)

    Note(p, 300, -222, 235, "In combat, Forever hides these buffs from addons. To see them in combat, open the game's Cooldown Manager settings and drag Maelstrom Weapon (and Clearcasting) into Tracked Buffs.")
end

---------------------------------------------------------------------------
-- Display: how each part looks (WeakAuras-style, simplified)
---------------------------------------------------------------------------
do
    local p = NewPage("Display")
    local ELEMENTS = {
        { "status", "Attack warning" },
        { "alert",  "Alert text (READY)" },
        { "swing",  "Swing timer" },
        { "mw",     "Maelstrom bar" },
        { "cds",    "Cooldown icons" },
        { "totems", "Totem icons" },
        { "buffs",  "Buff bar" },
    }
    local selected = "status"
    local function L() return DB().look[selected] end

    for i, el in ipairs(ELEMENTS) do
        local b = Button(p, el[2], 160, function()
            selected = el[1]
            menu:Hide()
            Refresh()
        end)
        b:SetPoint("TOPLEFT", 0, -(i - 1) * 30)
        table.insert(refreshers, function()
            if not ns.isShaman then
                selected = "totems"
                b:SetShown(el[1] == "totems")
                b:ClearAllPoints()
                b:SetPoint("TOPLEFT", 0, 0)
            end
            if selected == el[1] then b:LockHighlight() else b:UnlockHighlight() end
        end)
    end

    local x = 190
    local heading = Label(p, x, 0, "")
    heading:SetFontObject("GameFontNormalLarge")
    table.insert(refreshers, function()
        for _, el in ipairs(ELEMENTS) do
            if el[1] == selected then heading:SetText(el[2]) end
        end
    end)
    Dropdown(p, x + 4, -26, "Show", { "always", "combat", "hidden" },
        function() return L().vis end, function(v) L().vis = v end, 220,
        { always = "Always", combat = "In combat only", hidden = "Hidden" })
    Slider(p, x, -80, "Size", 0.5, 2, 0.05, function() return L().scale end, function(v) L().scale = v end,
        function(v) return string.format("%.2f", v) end)
    Slider(p, x, -124, "Opacity", 0.1, 1, 0.05, function() return L().alpha end, function(v) L().alpha = v end,
        function(v) return string.format("%d%%", v * 100) end)

    -- Text settings (only for parts that are text)
    local textGroup = CreateFrame("Frame", nil, p)
    textGroup:SetPoint("TOPLEFT", x, -170)
    textGroup:SetSize(340, 190)
    Dropdown(textGroup, 4, 0, "Font", ns.FONT_NAMES or { "Morpheus" },
        function() return L().font end, function(v) L().font = v end, 220)
    Slider(textGroup, 0, -54, "Text size", 12, 72, 1, function() return L().size or 30 end, function(v) L().size = v end)

    Label(textGroup, 0, -100, "Color")
    local swatch = textGroup:CreateTexture(nil, "ARTWORK")
    swatch:SetSize(22, 22)
    swatch:SetPoint("TOPLEFT", 0, -120)
    table.insert(refreshers, function()
        local c = L().color
        if c then swatch:SetColorTexture(c[1], c[2], c[3], 1) end
    end)
    local function SetColor(r, g, b)
        L().color = { r, g, b }
        Changed()
    end
    local pick = Button(textGroup, "Pick color", 100, function()
        local c = L().color or { 1, 1, 1 }
        local r0, g0, b0 = c[1], c[2], c[3]
        local function FromPicker()
            local r, g, b = ColorPickerFrame:GetColorRGB()
            SetColor(r, g, b)
        end
        pcall(ColorPickerFrame.SetFrameStrata, ColorPickerFrame, "FULLSCREEN_DIALOG")
        if ColorPickerFrame.SetupColorPickerAndShow then
            ColorPickerFrame:SetupColorPickerAndShow({
                r = r0, g = g0, b = b0, hasOpacity = false,
                swatchFunc = FromPicker,
                cancelFunc = function() SetColor(r0, g0, b0) end,
            })
        else
            ColorPickerFrame.hasOpacity = false
            ColorPickerFrame.func = FromPicker
            ColorPickerFrame.cancelFunc = function() SetColor(r0, g0, b0) end
            ColorPickerFrame:SetColorRGB(r0, g0, b0)
            ColorPickerFrame:Hide()
            ColorPickerFrame:Show()
        end
    end)
    pick:SetPoint("LEFT", swatch, "RIGHT", 10, 0)
    local PRESETS = {
        { 0.80, 0.07, 0.07 }, { 1.00, 0.82, 0.29 }, { 1.00, 1.00, 1.00 },
        { 0.45, 0.78, 1.00 }, { 0.30, 1.00, 0.30 }, { 1.00, 0.48, 0.10 }, { 0.75, 0.45, 1.00 },
    }
    for i, c in ipairs(PRESETS) do
        local b = CreateFrame("Button", nil, textGroup)
        b:SetSize(20, 20)
        b:SetPoint("TOPLEFT", 140 + (i - 1) * 26, -121)
        local t = b:CreateTexture(nil, "ARTWORK")
        t:SetAllPoints()
        t:SetColorTexture(c[1], c[2], c[3], 1)
        b:SetScript("OnClick", function() SetColor(c[1], c[2], c[3]) end)
    end

    local noText = Note(p, x, -176, 330, "This part has no text. Use Size and Opacity above, and Move frames at the bottom to place it.")
    table.insert(refreshers, function()
        local isText = L().font ~= nil
        textGroup:SetShown(isText)
        noText:SetShown(not isText)
    end)
end

---------------------------------------------------------------------------
-- Bottom buttons
---------------------------------------------------------------------------
-- Moving and testing need a clear screen: the window steps aside, and the bar at the
-- top of the screen has Lock / Stop test / Settings buttons to come back.
local moveBtn = Button(win, "Move frames", 140, function()
    ns.db.locked = not ns.db.locked
    Changed()
    if not ns.db.locked then win:Hide() end
end)
moveBtn:SetPoint("BOTTOMLEFT", 16, 16)
table.insert(refreshers, function() moveBtn:SetText(ns.db.locked and "Move frames" or "Lock frames") end)

local testBtn = Button(win, "Test mode", 140, function()
    ns.SetTestMode(not ns.testMode)
    Changed()
    if ns.testMode then win:Hide() end
end)
testBtn:SetPoint("LEFT", moveBtn, "RIGHT", 10, 0)
table.insert(refreshers, function() testBtn:SetText(ns.testMode and "Stop test" or "Test mode") end)

local resetBtn = Button(win, "Reset positions", 150, function()
    ns.ResetPositions()
    Changed()
end)
resetBtn:SetPoint("LEFT", testBtn, "RIGHT", 10, 0)

-- Non-Shamans only get the totem tracker: show just the Totems and Display tabs
local SHAMAN_ONLY = { General = true, Cooldowns = true, Procs = true }
local function LayoutTabs()
    local x = 16
    for i, t in ipairs(tabs) do
        local show = ns.isShaman or not SHAMAN_ONLY[t.pageName]
        t:SetShown(show)
        if show then
            t:ClearAllPoints()
            t:SetPoint("TOPLEFT", x, -50)
            x = x + 110
        elseif current == i then
            current = nil
        end
    end
    if not current then
        for i, t in ipairs(tabs) do
            if t:IsShown() then current = i break end
        end
    end
end

win:SetScript("OnShow", function()
    LayoutTabs()
    ShowPage(current)
end)
win:SetScript("OnHide", function() menu:Hide() end)

function ns.OpenOptions(forceShow)
    if not ns.db then return end
    if win:IsShown() and not forceShow then
        win:Hide()
    else
        win:Show()
    end
end

---------------------------------------------------------------------------
-- Entry in the game's Options > AddOns list
---------------------------------------------------------------------------
pcall(function()
    local p = CreateFrame("Frame")
    p.name = "Enhance Chamy Pack"
    local t = p:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    t:SetPoint("TOPLEFT", 16, -16)
    t:SetText("Enhance Chamy Pack")
    local b = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
    b:SetSize(220, 26)
    b:SetPoint("TOPLEFT", 16, -50)
    b:SetText("Open settings window")
    b:SetScript("OnClick", function()
        if SettingsPanel and SettingsPanel:IsShown() then HideUIPanel(SettingsPanel) end
        if InterfaceOptionsFrame and InterfaceOptionsFrame:IsShown() then InterfaceOptionsFrame:Hide() end
        ns.OpenOptions(true)
    end)
    local n = p:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    n:SetPoint("TOPLEFT", 16, -86)
    n:SetText("You can also type /ecp in chat.")
    if Settings and Settings.RegisterCanvasLayoutCategory then
        local category = Settings.RegisterCanvasLayoutCategory(p, p.name)
        Settings.RegisterAddOnCategory(category)
    elseif InterfaceOptions_AddCategory then
        InterfaceOptions_AddCategory(p)
    end
end)
