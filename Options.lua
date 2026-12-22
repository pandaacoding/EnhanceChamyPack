-- Enhance Chamy Pack: settings window (/ecp)
-- Tabs: General, Cooldowns, Totems, Procs / On-Use, Display. Every change applies right away.
-- Styled with the Chamy Lab theme (navy and gold).

local ADDON_NAME, ns = ...

-- Built-in sounds plus any from SharedMedia (looked up each time a list opens)
local function SOUND_CHOICES() return ns.SoundChoices() end
local function SOUND_LABELS(v) return ns.SoundLabel(v) end
local STYLE_CHOICES = { "text", "icon", "both" }
local STYLE_LABELS = { text = "Text", icon = "Graphic (icon)", both = "Graphic + text" }
-- "Show" menus everywhere use these words
local VIS_LABELS = { always = "Always", combat = "In combat only", ooc = "Out of combat only", hidden = "Hidden", off = "Off" }
local CHANNEL_CHOICES = { "Master", "SFX", "Dialog", "Ambience", "Music" }
local CHANNEL_LABELS = { Master = "Master", SFX = "Effects", Dialog = "Dialog", Ambience = "Ambience", Music = "Music" }
local LOUD_CHOICES = { 1, 2, 3 }
local LOUD_LABELS = { [1] = "Normal", [2] = "Louder (x2)", [3] = "Loudest (x3)" }
local MW_LOOK_LABELS = { bar = "Horizontal bar", vbar = "Vertical bar", lightning = "Lightning",
                         arcl = "Left arc  (", arcr = "Right arc  )", arcs = "Two arcs  ( )" }
local MW_LOOKS = { "bar", "vbar", "lightning", "arcl", "arcr", "arcs" }
-- one arc is saved as look "arc" + mwArcSide; the menu shows it as Left / Right arc
local function GetMwLook()
    local db = ns.db
    if db.mwLook == "arc" then return db.mwArcSide == "right" and "arcr" or "arcl" end
    return db.mwLook
end
local function SetMwLook(v)
    local db = ns.db
    if v == "arcl" or v == "arcr" then
        db.mwLook, db.mwArcSide = "arc", v == "arcr" and "right" or "left"
    else
        db.mwLook = v
    end
end

---------------------------------------------------------------------------
-- Chamy Lab theme
---------------------------------------------------------------------------
local T = {
    bg         = { 0.031, 0.106, 0.227, 1 },  -- #081b3a background
    bgSoft     = { 0.051, 0.137, 0.278, 1 },  -- #0d2347 panel / soft background
    bgDeep     = { 0.024, 0.078, 0.173, 1 },  -- #06142c darkest background
    line       = { 0.114, 0.227, 0.400, 1 },  -- #1d3a66 border / divider
    text       = { 0.886, 0.910, 0.941, 1 },  -- #e2e8f0 main text
    body       = { 0.796, 0.835, 0.882, 1 },  -- #cbd5e1 body text
    muted      = { 0.624, 0.690, 0.800, 1 },  -- #9fb0cc muted text
    accent     = { 0.984, 0.820, 0.471, 1 },  -- #fbd178 accent gold (headings)
    accentSoft = { 0.851, 0.702, 0.416, 1 },  -- #d9b36a soft gold (small labels)
    onGold     = { 0.031, 0.106, 0.227, 1 },  -- #081b3a text on gold buttons
    gold       = { 0.741, 0.522, 0.098, 1 },  -- #bd8519 deep gold
    blue       = { 0.310, 0.561, 0.910, 1 },  -- #4f8fe8 blue
    code = {
        accent = "|cfffbd178",
        text   = "|cffe2e8f0",
        muted  = "|cff9fb0cc",
    },
}
ns.Theme = T

local FONT_TITLE = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
local BACKDROP = { bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 }

-- Flat fill + 1px border on a frame made with "BackdropTemplate"
local function Skin(f, bg, border)
    f:SetBackdrop(BACKDROP)
    f:SetBackdropColor(unpack(bg))
    f:SetBackdropBorderColor(unpack(border))
end

-- Gold border while the mouse is over a skinned frame
local function HoverBorder(f)
    f:HookScript("OnEnter", function(self) self:SetBackdropBorderColor(unpack(T.accent)) end)
    f:HookScript("OnLeave", function(self)
        self:SetBackdropBorderColor(unpack(self.selected and T.accent or T.line))
    end)
end

local refreshers = {}
local function Refresh()
    if not ns.db then return end
    for _, f in ipairs(refreshers) do f() end
end
ns.OptionsRefresh = Refresh
local function Changed()
    if ns.ApplyLayout then ns.ApplyLayout() end
    if ns.TotemBarRefresh then ns.TotemBarRefresh() end
    if ns.MaelstromRefresh then ns.MaelstromRefresh() end
    Refresh()
end

---------------------------------------------------------------------------
-- Window
---------------------------------------------------------------------------
local win = CreateFrame("Frame", "EnhanceChamyPackOptions", UIParent, "BackdropTemplate")
win:SetSize(580, 620)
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

Skin(win, T.bg, T.line)
do
    local function Band(point, rel, height, color)
        local t = win:CreateTexture(nil, "BORDER")
        t:SetPoint(point, 1, point:find("TOP") and -1 or 1)
        t:SetPoint(rel, -1, point:find("TOP") and -1 or 1)
        t:SetHeight(height)
        t:SetColorTexture(unpack(color))
        return t
    end
    Band("TOPLEFT", "TOPRIGHT", 83, T.bgDeep)          -- header (title + tabs)
    Band("TOPLEFT", "TOPRIGHT", 2, T.accent):SetDrawLayer("BORDER", 1)   -- gold strip along the top
    Band("BOTTOMLEFT", "BOTTOMRIGHT", 47, T.bgDeep)    -- footer (buttons)
    local function Divider(point, y)
        local t = win:CreateTexture(nil, "ARTWORK")
        t:SetPoint(point .. "LEFT", 1, y)
        t:SetPoint(point .. "RIGHT", -1, y)
        t:SetHeight(1)
        t:SetColorTexture(unpack(T.line))
    end
    Divider("TOP", -84)
    Divider("BOTTOM", 48)
end

local title = win:CreateFontString(nil, "OVERLAY")
title:SetFont(FONT_TITLE, 20, "")
title:SetTextColor(unpack(T.accent))
title:SetPoint("TOPLEFT", 18, -16)
title:SetText("Enhance Chamy Pack")

local close = CreateFrame("Button", nil, win)
close:SetSize(24, 24)
close:SetPoint("TOPRIGHT", -8, -10)
close.label = close:CreateFontString(nil, "OVERLAY")
close.label:SetFont(FONT_TITLE, 16, "")
close.label:SetPoint("CENTER")
close.label:SetText("X")
close.label:SetTextColor(unpack(T.muted))
close:SetScript("OnEnter", function(self) self.label:SetTextColor(unpack(T.accent)) end)
close:SetScript("OnLeave", function(self) self.label:SetTextColor(unpack(T.muted)) end)
close:SetScript("OnClick", function() win:Hide() end)

---------------------------------------------------------------------------
-- Widget helpers
---------------------------------------------------------------------------
-- Section headings are accent gold; pass a color for other labels
local function Label(page, x, y, text, template, color)
    local t = page:CreateFontString(nil, "OVERLAY", template or "GameFontNormal")
    t:SetPoint("TOPLEFT", x, y)
    t:SetJustifyH("LEFT")
    t:SetTextColor(unpack(color or T.accent))
    t:SetText(text)
    return t
end

local function Note(page, x, y, width, text)
    local t = Label(page, x, y, text, "GameFontHighlightSmall", T.muted)
    t:SetWidth(width)
    return t
end

-- Flat navy box with a gold check mark when checked
local function CheckBox(parent, size)
    local c = CreateFrame("CheckButton", nil, parent, "BackdropTemplate")
    c:SetSize(size, size)
    Skin(c, T.bgDeep, T.line)
    HoverBorder(c)
    local mark = c:CreateTexture(nil, "ARTWORK")
    mark:SetPoint("TOPLEFT", -3, 3)
    mark:SetPoint("BOTTOMRIGHT", 3, -3)
    mark:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
    mark:SetVertexColor(unpack(T.accent))
    mark:Hide()
    local function Sync() mark:SetShown(c:GetChecked() and true or false) end
    hooksecurefunc(c, "SetChecked", Sync)
    c:HookScript("OnClick", Sync)
    return c
end

local function Check(page, x, y, text, get, set)
    -- 18px box centered where the old 26px template sat, so the layout doesn't move
    local c = CheckBox(page, 18)
    c:SetPoint("TOPLEFT", x + 4, y - 4)
    local t = page:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    t:SetPoint("LEFT", c, "RIGHT", 8, 0)
    t:SetTextColor(unpack(T.body))
    t:SetText(text)
    c:SetScript("OnClick", function(self)
        set(self:GetChecked() and true or false)
        Changed()
    end)
    table.insert(refreshers, function() c:SetChecked(get() and true or false) end)
    return c
end

local function Slider(page, x, y, text, min, max, step, get, set, fmt)
    local label = Label(page, x, y, text, nil, T.accentSoft)
    local s = CreateFrame("Slider", nil, page)
    s:SetOrientation("HORIZONTAL")
    s:SetSize(220, 16)
    s:SetPoint("TOPLEFT", x, y - 20)
    s:SetMinMaxValues(min, max)
    s:SetValueStep(step)
    if s.SetObeyStepOnDrag then s:SetObeyStepOnDrag(true) end
    local thumb = s:CreateTexture(nil, "OVERLAY")
    thumb:SetSize(10, 16)
    thumb:SetColorTexture(unpack(T.accent))
    s:SetThumbTexture(thumb)
    s:EnableMouse(true)
    local track = s:CreateTexture(nil, "BACKGROUND")
    track:SetColorTexture(unpack(T.line))
    track:SetHeight(4)
    track:SetPoint("LEFT")
    track:SetPoint("RIGHT")
    local function Show(v)
        label:SetText(text .. ":  " .. T.code.text .. (fmt and fmt(v) or tostring(v)) .. "|r")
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
local menu = CreateFrame("Frame", "EnhanceChamyPackDropdownList", UIParent, "BackdropTemplate")
menu:SetFrameStrata("FULLSCREEN_DIALOG")
menu:SetClampedToScreen(true)
menu:EnableMouse(true)
menu:Hide()
Skin(menu, T.bgDeep, T.accentSoft)
menu.items = {}
menu.more = menu:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
menu.more:SetPoint("BOTTOMLEFT", 8, 4)
menu.more:SetTextColor(unpack(T.muted))

local MENU_ROWS = 14   -- longer lists scroll with the mouse wheel

-- labels: a table (value -> label), a function (value -> label), or nil (the value itself)
local function LabelOf(labels, v)
    if type(labels) == "function" then return tostring(labels(v)) end
    return tostring(labels and labels[v] or v)
end

local function RenderMenu()
    local choices, w = menu.choices, menu.width
    local rows = math.min(MENU_ROWS, #choices)
    for r = 1, rows do
        local v = choices[menu.offset + r]
        local b = menu.items[r]
        if not b then
            b = CreateFrame("Button", nil, menu)
            b:SetHeight(20)
            b.hl = b:CreateTexture(nil, "HIGHLIGHT")
            b.hl:SetAllPoints()
            b.hl:SetColorTexture(T.accent[1], T.accent[2], T.accent[3], 0.15)
            b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
            b.text:SetPoint("LEFT", 8, 0)
            b.text:SetPoint("RIGHT", -6, 0)
            b.text:SetJustifyH("LEFT")
            b.text:SetWordWrap(false)
            b.text:SetTextColor(unpack(T.body))
            menu.items[r] = b
        end
        b:SetWidth(w - 4)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", 2, -2 - (r - 1) * 20)
        local label = LabelOf(menu.labels, v)
        b.text:SetText(v == menu.current and (T.code.accent .. label .. "|r") or label)
        b:SetScript("OnClick", function()
            menu:Hide()
            menu.onPick(v)
        end)
        b:Show()
    end
    for r = rows + 1, #menu.items do menu.items[r]:Hide() end
    local scrolls = #choices > MENU_ROWS
    menu.more:SetShown(scrolls)
    if scrolls then
        menu.more:SetText(string.format("Scroll for more  (%d-%d of %d)", menu.offset + 1, menu.offset + rows, #choices))
    end
    menu:SetSize(w, rows * 20 + 4 + (scrolls and 18 or 0))
end

menu:EnableMouseWheel(true)
menu:SetScript("OnMouseWheel", function(self, delta)
    if not self.choices then return end
    local maxOffset = math.max(0, #self.choices - MENU_ROWS)
    self.offset = math.min(maxOffset, math.max(0, self.offset - delta * 3))
    RenderMenu()
end)

-- choices may be a list or a function that returns one
local function OpenMenu(owner, choices, labels, current, onPick, width)
    if type(choices) == "function" then choices = choices() end
    menu.choices, menu.labels, menu.current, menu.onPick = choices, labels, current, onPick
    menu.width = width or owner:GetWidth()
    -- start scrolled so the current choice is visible
    menu.offset = 0
    for i, v in ipairs(choices) do
        if v == current then
            menu.offset = math.max(0, math.min(i - 1, #choices - MENU_ROWS))
            break
        end
    end
    RenderMenu()
    menu:ClearAllPoints()
    menu:SetPoint("TOPLEFT", owner, "BOTTOMLEFT", 0, -2)
    menu.owner = owner
    menu:Show()
end

local function DropdownBox(parent, width, getText, onOpen)
    local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
    b:SetSize(width, 24)
    Skin(b, T.bgDeep, T.line)
    HoverBorder(b)
    b.value = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    b.value:SetPoint("LEFT", 8, 0)
    b.value:SetPoint("RIGHT", -24, 0)
    b.value:SetJustifyH("LEFT")
    b.value:SetTextColor(unpack(T.text))
    local arrow = b:CreateTexture(nil, "OVERLAY")
    arrow:SetTexture("Interface\\Buttons\\UI-ScrollBar-ScrollDownButton-Up")
    arrow:SetDesaturated(true)
    arrow:SetVertexColor(unpack(T.accentSoft))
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
    Label(page, x, y, text, nil, T.accentSoft)
    local b = DropdownBox(page, width or 230,
        function() return LabelOf(labels, get()) end,
        function(self)
            OpenMenu(self, choices, labels, get(), function(v)
                set(v)
                Changed()
            end)
        end)
    b:SetPoint("TOPLEFT", x, y - 18)
    return b
end

-- Navy button; b:SetSelected(true) turns it gold with navy text (tabs, Display list)
local function Button(parent, text, width, onClick)
    local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
    b:SetSize(width, 24)
    Skin(b, T.bgSoft, T.line)
    HoverBorder(b)
    local fs = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    fs:SetPoint("CENTER")
    b:SetFontString(fs)
    fs:SetTextColor(unpack(T.body))
    b:SetText(text)
    b:SetScript("OnClick", onClick)
    function b:SetSelected(on)
        self.selected = on and true or false
        self:SetBackdropColor(unpack(on and T.accent or T.bgSoft))
        self:SetBackdropBorderColor(unpack(on and T.accent or T.line))
        fs:SetTextColor(unpack(on and T.onGold or T.body))
    end
    return b
end

local function DB() return ns.db end

-- Icon size / gap sliders: the shared icon unit when it's on (Cooldowns > Layout), else
-- the part's own setting
local function SizeGet(key) return function() local d = DB() return d.iconLink and d.iconSize or d[key] end end
local function SizeSet(key) return function(v) local d = DB() if d.iconLink then d.iconSize = v else d[key] = v end end end
local function GapGet(key) return function() local d = DB() return d.iconLink and d.iconGap or d[key] end end
local function GapSet(key) return function(v) local d = DB() if d.iconLink then d.iconGap = v else d[key] = v end end end

-- Every sound setting looks the same: Sound | Channel | Loudness, in that order.
-- getT() returns the table holding it; key is the sound's key, and its channel and
-- loudness are key.."Channel" / key.."Loud" unless chKey / loudKey are given.
-- narrow: Channel and Loudness go on a second line (the boxes on the General tab).
-- Picking any of the three plays the sound as it will sound.
local function SoundRow(page, x, y, getT, key, label, narrow, chKey, loudKey)
    chKey = chKey or (key .. "Channel")
    loudKey = loudKey or (key .. "Loud")
    local function Get(k, def)
        local t = getT()
        local v = t and t[k]
        if v == nil then return def end
        return v
    end
    local function Set(k, v)
        local t = getT()
        if t then t[k] = v end
    end
    local function Play() ns.PlayAlert(Get(key, "none"), Get(chKey, "Master"), Get(loudKey, 1)) end
    Dropdown(page, x + 4, y, label or "Sound", SOUND_CHOICES, function() return Get(key, "none") end,
        function(v) Set(key, v) Play() end, 200, SOUND_LABELS)
    local cx, cy = x + 224, y
    if narrow then cx, cy = x + 4, y - 50 end
    Dropdown(page, cx, cy, "Channel", CHANNEL_CHOICES, function() return Get(chKey, "Master") end,
        function(v) Set(chKey, v) Play() end, 110, CHANNEL_LABELS)
    Dropdown(page, cx + 120, cy, "Loudness", LOUD_CHOICES, function() return Get(loudKey, 1) end,
        function(v) Set(loudKey, v) Play() end, 110, LOUD_LABELS)
end
-- The game's color picker, starting at color c; onSet(r, g, b) runs while you pick, and
-- with the old color if you cancel. Works with both the new and the old picker.
local function OpenColorPicker(c, onSet)
    local r0, g0, b0 = c[1], c[2], c[3]
    local function FromPicker() onSet(ColorPickerFrame:GetColorRGB()) end
    local function Cancel() onSet(r0, g0, b0) end
    pcall(ColorPickerFrame.SetFrameStrata, ColorPickerFrame, "FULLSCREEN_DIALOG")
    if ColorPickerFrame.SetupColorPickerAndShow then
        ColorPickerFrame:SetupColorPickerAndShow({ r = r0, g = g0, b = b0, hasOpacity = false,
            swatchFunc = FromPicker, cancelFunc = Cancel })
    else
        ColorPickerFrame.hasOpacity = false
        ColorPickerFrame.func = FromPicker
        ColorPickerFrame.cancelFunc = Cancel
        ColorPickerFrame:SetColorRGB(r0, g0, b0)
        ColorPickerFrame:Hide()
        ColorPickerFrame:Show()
    end
end
local SOUND_NOTE = "Loudness plays the sound up to 3 times at once. Each channel's volume is in the game's Options > Audio."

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
        tabs[n]:SetSelected(n == i)
    end
    Refresh()
end

local TAB_W = 80   -- six tabs across the window

local function NewPage(name)
    local i = #pages + 1
    local p = CreateFrame("Frame", nil, win)
    p:SetPoint("TOPLEFT", 20, -92)
    p:SetPoint("BOTTOMRIGHT", -20, 52)
    p:Hide()
    pages[i] = p
    local t = Button(win, name, TAB_W, function() ShowPage(i) end)
    t:SetWidth(math.max(TAB_W, (t:GetFontString() and t:GetFontString():GetStringWidth() or 0) + 24))
    local x = 16
    for n = 1, i - 1 do x = x + tabs[n]:GetWidth() + 6 end
    t:SetPoint("TOPLEFT", x, -50)
    t.pageName = name
    tabs[i] = t
    return p
end

-- Section tabs inside a page: plain text with a gold underline when selected, so they
-- read as a level below the main tabs. Returns one content frame per section.
local function SubTab(parent, text, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetHeight(24)
    local fs = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    fs:SetPoint("CENTER")
    b:SetFontString(fs)
    b:SetText(text)
    b:SetWidth(math.max(70, (fs:GetStringWidth() or 0) + 24))
    b.line = b:CreateTexture(nil, "ARTWORK")
    b.line:SetHeight(2)
    b.line:SetPoint("BOTTOMLEFT", 4, 0)
    b.line:SetPoint("BOTTOMRIGHT", -4, 0)
    b.line:SetColorTexture(unpack(T.accent))
    b:SetScript("OnClick", onClick)
    b:SetScript("OnEnter", function(self) if not self.selected then fs:SetTextColor(unpack(T.text)) end end)
    b:SetScript("OnLeave", function(self) fs:SetTextColor(unpack(self.selected and T.accent or T.muted)) end)
    function b:SetSelected(on)
        self.selected = on and true or false
        fs:SetTextColor(unpack(on and T.accent or T.muted))
        self.line:SetShown(self.selected)
    end
    return b
end

-- The thin line under a page's section tabs
local function Rule(p)
    local rule = p:CreateTexture(nil, "ARTWORK")
    rule:SetPoint("TOPLEFT", 0, -25)
    rule:SetPoint("TOPRIGHT", 0, -25)
    rule:SetHeight(1)
    rule:SetColorTexture(unpack(T.line))
end

local function Sections(p, names)
    local subs, btns = {}, {}
    Rule(p)
    p.section = 1
    local function Sync()
        for n, s in ipairs(subs) do
            s:SetShown(n == p.section)
            btns[n]:SetSelected(n == p.section)
        end
    end
    local x = 0
    for i, name in ipairs(names) do
        local s = CreateFrame("Frame", nil, p)
        s:SetPoint("TOPLEFT", 0, -40)
        s:SetPoint("BOTTOMRIGHT")
        subs[i] = s
        local b = SubTab(p, name, function()
            p.section = i
            menu:Hide()
            Sync()
            Refresh()
        end)
        b:SetPoint("TOPLEFT", x, 0)
        x = x + b:GetWidth() + 6
        btns[i] = b
    end
    table.insert(refreshers, Sync)
    Sync()
    return subs
end

---------------------------------------------------------------------------
-- General
---------------------------------------------------------------------------
do
    local p = NewPage("General")
    -- Each category in its own box: controls are placed inside the box
    local function Box(x, y, w, h, title)
        local f = CreateFrame("Frame", nil, p, "BackdropTemplate")
        f:SetPoint("TOPLEFT", x, y)
        f:SetSize(w, h)
        Skin(f, T.bgDeep, T.line)
        local t = Label(f, 10, -8, title)
        t:SetTextColor(unpack(T.accent))
        local inner = CreateFrame("Frame", nil, f)
        inner:SetPoint("TOPLEFT", 10, -30)
        inner:SetPoint("BOTTOMRIGHT", -10, 8)
        return inner
    end

    -- Every box: on/off first, then what it shows, then its sound (Sound | Channel | Loudness)
    local attack = Box(0, 0, 262, 218, "Attack warnings")
    Check(attack, 0, 0, "Show NOT ATTACKING / TOO FAR", function() return DB().enabled end, function(v) DB().enabled = v end)
    Check(attack, 0, -26, "Warn before combat starts", function() return DB().showOutOfCombat end, function(v) DB().showOutOfCombat = v end)
    Check(attack, 0, -52, "Show green ATTACKING", function() return DB().showAttacking end, function(v) DB().showAttacking = v end)
    SoundRow(attack, 0, -84, DB, "warnSound", "Warning sound", true)

    local imbueBox = Box(0, -228, 262, 190, "Weapon imbue warning")
    Dropdown(imbueBox, 4, 0, "Show NO WEAPON IMBUE", { "always", "combat", "ooc", "hidden" },
        function() return DB().look.imbue.vis end, function(v) DB().look.imbue.vis = v end, 200, VIS_LABELS)
    SoundRow(imbueBox, 0, -52, DB, "imbueSound", "Warning sound", true)

    local swingBox = Box(274, 0, 266, 66, "Swing timer")
    Check(swingBox, 0, 0, "Swing timer bar", function() return DB().swingBar end, function(v) DB().swingBar = v end)
    Check(swingBox, 136, 0, "Always show", function() return DB().swingAlways end, function(v) DB().swingAlways = v end)

    local sizeBox = Box(274, -76, 266, 140, "Size")
    Slider(sizeBox, 0, 0, "Overall size", 0.5, 2, 0.05, function() return DB().scale end, function(v) DB().scale = v end,
        function(v) return string.format("%.2f", v) end)
    Note(sizeBox, 0, -50, 236, "Fonts, colors, sizes and in-combat-only settings for each part are on the Display tab. Test mode shows every part with sample values.")

    local moveBox = Box(274, -226, 266, 216, "Moving frames")
    Check(moveBox, 0, 0, "Show a grid while moving", function() return DB().grid end, function(v) DB().grid = v end)
    Check(moveBox, 0, -26, "Snap to the grid", function() return DB().gridSnap end, function(v) DB().gridSnap = v end)
    Check(moveBox, 0, -52, "Snap to center and other frames", function() return DB().frameSnap end, function(v) DB().frameSnap = v end)
    Slider(moveBox, 0, -84, "Grid size", 8, 64, 4, function() return DB().gridSize end, function(v) DB().gridSize = v end)
    Note(moveBox, 0, -134, 236, "Click Move frames, drag the blue boxes, then Lock frames. Hold Shift while dropping to place freely. Reset positions puts everything back, lined up.")
end

---------------------------------------------------------------------------
-- Cooldowns: All skills (each with its own Options page) | Layout
---------------------------------------------------------------------------
do
    local p = NewPage("Cooldowns")
    -- Tabs: "All skills" (pick what to track, and the order) and "Layout" (for every
    -- skill). A skill's own ready alert opens from its Options button.
    local cur = "all"          -- "all" | "layout" | a tracked spell ID
    local skills = CreateFrame("Frame", nil, p)
    local layout = CreateFrame("Frame", nil, p)
    local one = CreateFrame("Frame", nil, p)
    local cons = CreateFrame("Frame", nil, p)
    for _, f in ipairs({ skills, layout, one, cons }) do
        f:SetPoint("TOPLEFT", 0, -40)
        f:SetPoint("BOTTOMRIGHT")
    end
    Rule(p)
    local function Open(key) cur = key menu:Hide() Refresh() end
    local function Entry(id)
        for i, e in ipairs(DB().spells) do if e.id == id then return e, i end end
    end

    local FIXED = { { "all", "All skills" }, { "layout", "Layout" }, { "cons", "Consumables" } }
    local fixedTabs, x0 = {}, 0
    for i, f in ipairs(FIXED) do
        local b = SubTab(p, f[2], function() Open(f[1]) end)
        b:SetPoint("TOPLEFT", x0, 0)
        x0 = x0 + b:GetWidth() + 6
        fixedTabs[i] = b
    end
    table.insert(refreshers, function()
        if type(cur) == "number" and not Entry(cur) then cur = "all" end
        for i, f in ipairs(FIXED) do fixedTabs[i]:SetSelected(cur == f[1] or (f[1] == "all" and type(cur) == "number")) end
        skills:SetShown(cur == "all")
        layout:SetShown(cur == "layout")
        cons:SetShown(cur == "cons")
        one:SetShown(type(cur) == "number")
        one.id = type(cur) == "number" and cur or nil
    end)

    -----------------------------------------------------------------------
    -- All skills: tracked ones first (in order), then every other skill with a
    -- cooldown in your spellbook. Tick to track; arrows change the order.
    -----------------------------------------------------------------------
    Note(skills, 0, 0, 530, "Every skill with a cooldown in your spellbook. Tick the ones to track; Options sets each one's ready alert. Drag a tracked skill by its grip to change the order. Scroll for more.")

    local box = CreateFrame("EditBox", nil, skills, "BackdropTemplate")
    box:SetSize(206, 24)
    box:SetPoint("TOPLEFT", 0, -34)
    box:SetAutoFocus(false)
    Skin(box, T.bgDeep, T.line)
    box:SetFontObject("GameFontHighlight")
    box:SetTextColor(unpack(T.text))
    box:SetTextInsets(8, 8, 0, 0)
    box:SetScript("OnEditFocusGained", function(self) self:SetBackdropBorderColor(unpack(T.accent)) end)
    box:SetScript("OnEditFocusLost", function(self) self:SetBackdropBorderColor(unpack(T.line)) end)
    local function AddFromBox()
        local text = box:GetText()
        if menu.owner == box then menu:Hide() end
        if text and text ~= "" then
            ns.AddSpell(tonumber(text) or text)
            box:SetText("")
            box:ClearFocus()
            Changed()
        end
    end
    box:SetScript("OnEnterPressed", AddFromBox)
    box:SetScript("OnEscapePressed", function(self)
        if menu.owner == self then menu:Hide() end
        self:ClearFocus()
    end)
    local add = Button(skills, "Add by name", 100, AddFromBox)
    add:SetPoint("LEFT", box, "RIGHT", 8, 0)
    Note(skills, 324, -40, 210, "Not listed? Type it, or drag it from your spellbook onto the list.")

    -- suggestions from your spellbook while you type
    box:SetScript("OnTextChanged", function(self, userInput)
        if not userInput then return end
        local text = self:GetText() or ""
        local matches = (#text >= 2 and ns.SpellSuggestions) and ns.SpellSuggestions(text, 10) or {}
        if #matches == 0 then
            if menu.owner == self then menu:Hide() end
            return
        end
        local ids, labels = {}, {}
        for _, e in ipairs(matches) do
            ids[#ids + 1] = e.id
            labels[e.id] = (e.icon and ("|T" .. e.icon .. ":16:16:0:0|t ") or "") .. e.name
        end
        OpenMenu(self, ids, labels, nil, function(id)
            ns.AddSpell(id)
            self:SetText("")
            self:ClearFocus()
            Changed()
        end, 260)
    end)

    local ROWS, ROW_H = 10, 30
    local offset = 0          -- first row shows all[offset + 1] (mouse wheel / scroll bar)
    local all = {}
    local list = CreateFrame("Frame", nil, skills)
    list:SetPoint("TOPLEFT", 0, -68)
    list:SetSize(522, ROWS * ROW_H)
    list:EnableMouse(true)
    list:EnableMouseWheel(true)
    local listBg = list:CreateTexture(nil, "BACKGROUND")
    listBg:SetAllPoints()
    listBg:SetColorTexture(unpack(T.bgSoft))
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
    local function MaxOffset() return math.max(0, #all - ROWS) end

    -- scroll bar on the right
    local bar = CreateFrame("Slider", nil, skills)
    bar:SetOrientation("VERTICAL")
    bar:SetPoint("TOPLEFT", list, "TOPRIGHT", 4, 0)
    bar:SetPoint("BOTTOMLEFT", list, "BOTTOMRIGHT", 4, 0)
    bar:SetWidth(10)
    local track = bar:CreateTexture(nil, "BACKGROUND")
    track:SetAllPoints()
    track:SetColorTexture(unpack(T.bgDeep))
    local thumb = bar:CreateTexture(nil, "ARTWORK")
    thumb:SetColorTexture(unpack(T.accentSoft))
    thumb:SetSize(10, 40)
    bar:SetThumbTexture(thumb)
    bar:SetValueStep(1)
    bar:SetObeyStepOnDrag(true)
    bar:SetScript("OnValueChanged", function(_, v, user)
        if not user then return end
        v = math.floor(v + 0.5)
        if v ~= offset then offset = v menu:Hide() Refresh() end
    end)
    list:SetScript("OnMouseWheel", function(_, delta)
        offset = math.min(MaxOffset(), math.max(0, offset - delta))
        menu:Hide()
        Refresh()
    end)

    -- drag a tracked skill by its grip: a gold line shows where it lands
    local marker = list:CreateTexture(nil, "OVERLAY")
    marker:SetHeight(2)
    marker:SetColorTexture(unpack(T.accent))
    marker:Hide()
    local dragFrom
    local function DropSlot()
        local _, cy = GetCursorPosition()
        cy = cy / list:GetEffectiveScale()
        local top = list:GetTop() or cy
        local n = #DB().spells
        local slot = math.floor((top - cy) / ROW_H + 0.5)
        -- tracked skills sit at the top: only land among them
        return math.max(0, math.min(slot, n - offset, ROWS))
    end
    local function StopDrag()
        list:SetScript("OnUpdate", nil)
        marker:Hide()
        local from = dragFrom
        dragFrom = nil
        if not from then Refresh() return end
        local before = offset + DropSlot() + 1
        local to = before > from and before - 1 or before
        ns.MoveSpell(from, to)
        Changed()
    end

    local info = Label(skills, 0, -68 - ROWS * ROW_H - 6, "", nil, T.muted)

    local rows = {}
    for i = 1, ROWS do
        local r = CreateFrame("Frame", nil, list)
        r:SetSize(522, ROW_H - 2)
        r:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
        r:EnableMouse(true)
        r.hover = r:CreateTexture(nil, "BACKGROUND", nil, 1)
        r.hover:SetAllPoints()
        r.hover:SetColorTexture(T.accent[1], T.accent[2], T.accent[3], 0.08)
        r.hover:Hide()
        -- grip (three short lines) = "drag to reorder"; tracked skills only
        r.grip = {}
        for g = 1, 3 do
            local t = r:CreateTexture(nil, "ARTWORK")
            t:SetSize(12, 2)
            t:SetPoint("LEFT", 6, 5 - (g - 1) * 5)
            t:SetColorTexture(unpack(T.muted))
            r.grip[g] = t
        end
        r.check = CheckBox(r, 18)
        r.check:SetPoint("LEFT", 26, 0)
        r.icon = r:CreateTexture(nil, "ARTWORK")
        r.icon:SetSize(22, 22)
        r.icon:SetPoint("LEFT", 52, 0)
        r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        r.name = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        r.name:SetPoint("LEFT", 82, 0)
        r.name:SetWidth(180)
        r.name:SetJustifyH("LEFT")
        r.name:SetWordWrap(false)
        r.opt = Button(r, "Options", 72, function() if r.entry then Open(r.entry.id) end end)
        r.opt:SetPoint("LEFT", 270, 0)
        r.what = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        -- the alert summary stays inside the row: fixed width, wraps to a second line
        r.what:SetPoint("LEFT", 350, 0)
        r.what:SetWidth(166)
        r.what:SetJustifyH("LEFT")
        r.what:SetWordWrap(true)
        pcall(r.what.SetMaxLines, r.what, 2)
        r.what:SetTextColor(unpack(T.muted))
        r.check:SetScript("OnClick", function(self)
            local e = r.entry
            if not e then return end
            if e.index then ns.RemoveSpell(e.index) else ns.AddSpell(e.id) end
            Changed()
        end)
        r:SetScript("OnEnter", function(self)
            self.hover:Show()
            if self.entry and self.entry.index then
                GameTooltip:SetOwner(self, "ANCHOR_LEFT")
                GameTooltip:SetText("Drag to change the order", 1, 1, 1)
                GameTooltip:Show()
            end
        end)
        r:SetScript("OnLeave", function(self) self.hover:Hide() GameTooltip:Hide() end)
        r:RegisterForDrag("LeftButton")
        r:SetScript("OnDragStart", function(self)
            local e = self.entry
            if not (e and e.index) then return end
            menu:Hide()
            dragFrom = e.index
            self:SetAlpha(0.45)
            list:SetScript("OnUpdate", function()
                local slot = DropSlot()
                marker:ClearAllPoints()
                marker:SetPoint("TOPLEFT", list, "TOPLEFT", 0, -slot * ROW_H + 1)
                marker:SetPoint("TOPRIGHT", list, "TOPRIGHT", 0, -slot * ROW_H + 1)
                marker:Show()
            end)
        end)
        r:SetScript("OnDragStop", function(self) self:SetAlpha(1) StopDrag() end)
        r:SetScript("OnReceiveDrag", AcceptDrop)
        r:SetScript("OnMouseUp", AcceptDrop)
        r:EnableMouseWheel(true)
        r:SetScript("OnMouseWheel", function(_, delta) list:GetScript("OnMouseWheel")(list, delta) end)
        rows[i] = r
    end

    table.insert(refreshers, function()
        wipe(all)
        for i, e in ipairs(DB().spells) do
            local name, icon = ns.SpellInfo(e.id)
            local a = ns.SkillAlert(e)
            local what = {}
            if a.sound ~= "none" then what[#what + 1] = "Sound" end
            if a.big then what[#what + 1] = "Icon" end
            if a.text then what[#what + 1] = "READY text" end
            all[#all + 1] = { id = e.id, name = name or tostring(e.id), icon = icon, index = i,
                what = #what > 0 and table.concat(what, ", ") or "No alert" }
        end
        for _, e in ipairs(ns.CooldownSpells and ns.CooldownSpells() or {}) do
            all[#all + 1] = { id = e.id, name = e.name, icon = e.icon }
        end
        offset = math.min(offset, MaxOffset())
        local n = #DB().spells
        for i, r in ipairs(rows) do
            local e = all[offset + i]
            r.entry = e
            r:SetShown(e ~= nil)
            if e then
                local on = e.index ~= nil
                r.check:SetChecked(on)
                r.icon:SetTexture(e.icon or 134400)
                r.name:SetText(on and (e.index .. ".  " .. e.name) or e.name)
                r.name:SetTextColor(unpack(on and T.text or T.body))
                for _, g in ipairs(r.grip) do g:SetShown(on) end
                r.opt:SetShown(on)
                r.what:SetText(on and e.what or "")
                r:SetAlpha(1)
            end
        end
        bar:SetMinMaxValues(0, MaxOffset())
        bar:SetValue(offset)
        bar:SetShown(MaxOffset() > 0)
        info:SetText(#all == 0 and "No skills with a cooldown found yet." or
            string.format("%d tracked, %d more in your spellbook%s", n, #all - n, MaxOffset() > 0 and "  -  scroll for more" or ""))
    end)

    -----------------------------------------------------------------------
    -- One tracked skill: its own ready alert (sound and visuals)
    -----------------------------------------------------------------------
    do
        local icon = one:CreateTexture(nil, "ARTWORK")
        icon:SetSize(36, 36)
        icon:SetPoint("TOPLEFT", 0, 0)
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        local title = Label(one, 46, -2, "", "GameFontNormalLarge")
        local sub = Label(one, 46, -22, "", "GameFontHighlightSmall", T.muted)
        local function E() return (Entry(one.id or 0)) or {} end
        local function Set(key, v) local e = E() if e.id then e[key] = v end end
        local back = Button(one, "< All skills", 100, function() Open("all") end)
        back:SetPoint("TOPRIGHT", 0, 0)
        local stop = Button(one, "Stop tracking", 120, function()
            local _, i = Entry(one.id or 0)
            if i then ns.RemoveSpell(i) cur = "all" Changed() end
        end)
        stop:SetPoint("RIGHT", back, "LEFT", -8, 0)

        -- same order as every page: what shows, then the sound, then Test, then notes
        Label(one, 0, -54, "When it's ready")
        Check(one, 0, -74, "Big icon: pops up in the middle, grows and fades away",
            function() return E().big end, function(v) Set("big", v) end)
        Check(one, 0, -100, "Blinking \"<SKILL> READY\" text (until you use it)",
            function() return E().text end, function(v) Set("text", v) end)
        Check(one, 0, -126, "The icon on the tracker fades in and grows",
            function() return E().pop end, function(v) Set("pop", v) end)

        Label(one, 0, -164, "Sound")
        SoundRow(one, 0, -184, function() return (Entry(one.id or 0)) end, "sound", "Ready sound", false, "channel", "loud")

        local test = Button(one, "Test alert", 110, function()
            if one.id and ns.TestReadyAlert then ns.TestReadyAlert(one.id) end
        end)
        test:SetPoint("TOPLEFT", 0, -244)
        Note(one, 0, -282, 530, "The big icon has its own spot (Move frames > \"Ready icons\"); the READY text shows in the Alert text box. If two skills come off cooldown together, their icons slide apart side by side.")
        Note(one, 0, -322, 530, SOUND_NOTE)
        table.insert(refreshers, function()
            local e, i = Entry(one.id or 0)
            if not e then return end
            ns.SkillAlert(e)
            local name, tex = ns.SpellInfo(e.id)
            icon:SetTexture(tex or 134400)
            title:SetText(name or tostring(e.id))
            sub:SetText(string.format("Tracked skill %d of %d (spell ID %d)", i, #DB().spells, e.id))
        end)
    end

    -----------------------------------------------------------------------
    -- Layout of the cooldown icons
    -----------------------------------------------------------------------
    Slider(layout, 0, 0, "Icon size", 16, 80, 1, SizeGet("cdIconSize"), SizeSet("cdIconSize"))
    Slider(layout, 0, -46, "Gap between icons", 0, 40, 1, GapGet("cdGap"), GapSet("cdGap"))
    -- the same setting as Display > Cooldown icons > Opacity
    Slider(layout, 0, -92, "Opacity", 0.1, 1, 0.05, function() return DB().look.cds.alpha or 1 end,
        function(v) DB().look.cds.alpha = v end, function(v) return string.format("%d%%", v * 100 + 0.5) end)
    Check(layout, 0, -142, "Show skill names under icons", function() return DB().cdLabels end, function(v) DB().cdLabels = v end)
    Check(layout, 0, -168, "Hide icons while they're ready", function() return DB().cdHideReady end, function(v) DB().cdHideReady = v end)
    Check(layout, 0, -194, "Invert icon colors (grey when ready, color on cooldown)", function() return DB().cdInvert end, function(v) DB().cdInvert = v end)
    Slider(layout, 0, -232, "\"Ready soon\" warning (seconds)", 0, 10, 0.5, function() return DB().soon end, function(v) DB().soon = v end)

    -- A centered row, or each icon dragged anywhere (Move frames) with snapping
    Dropdown(layout, 304, 0, "Icon layout", { "row", "free" }, function() return DB().cdLayout end,
        function(v) DB().cdLayout = v end, 130, { row = "Row", free = "Free placement" })
    local resetIcons = Button(layout, "Reset icons", 90, function()
        wipe(DB().cdPos)
        Changed()
        ns.Print("cooldown icons are back in a row.")
    end)
    resetIcons:SetPoint("TOPLEFT", 444, -18)
    Check(layout, 300, -54, "Snap icons to each other", function() return DB().cdSnap end, function(v) DB().cdSnap = v end)
    Note(layout, 300, -84, 230, "Free placement: click Move frames, then drag each icon. Shift+drag moves them all.")
    Check(layout, 300, -128, "Same icon size as the totem bar", function() return DB().iconLink end, function(v)
        local d = DB()
        if v and not d.iconLink then
            -- start from the cooldown icons as you see them now
            local s = d.look.cds and d.look.cds.scale or 1
            d.iconSize, d.iconGap = math.floor(d.cdIconSize * s + 0.5), math.floor((d.cdGap or 1) * s + 0.5)
        end
        d.iconLink = v
    end)
    Note(layout, 300, -154, 230, "Cooldown icons and the totem bar use one icon size and gap, so their rows line up (also with a different Size in Display). Either size slider changes both. Consumables have their own size.")

    -----------------------------------------------------------------------
    -- Consumables: potion / rune cooldowns, buffs to keep up, weapon oil
    -- (their own row of icons; Move frames to place it, Display for size)
    -----------------------------------------------------------------------
    Check(cons, 0, 0, "Potion (all potions share one 2 min cooldown)", function() return DB().consPotion end, function(v) DB().consPotion = v end)
    Check(cons, 0, -26, "Demonic Rune / Dark Rune (their own 2 min cooldown)", function() return DB().consRune end, function(v) DB().consRune = v end)
    Check(cons, 0, -52, "Weapon oil (Wizard Oil, Mana Oil, Shadow Oil...)", function() return DB().consOil end, function(v) DB().consOil = v end)
    Check(cons, 0, -78, "Hide buffs and oil while they're up (show only when missing)", function() return DB().consHideActive end, function(v) DB().consHideActive = v end)
    Slider(cons, 0, -108, "Icon size", 16, 80, 1, function() return DB().consSize or 32 end, function(v) DB().consSize = v end)
    Dropdown(cons, 304, -108, "Layout", { "row", "column", "free" }, function() return DB().consLayout or "row" end,
        function(v) DB().consLayout = v end, 130, { row = "Row", column = "Column", free = "Free placement" })
    local consReset = Button(cons, "Reset icons", 90, function()
        wipe(DB().consPos)
        Changed()
    end)
    consReset:SetPoint("TOPLEFT", 444, -126)
    SoundRow(cons, 0, -158, DB, "consSound", "Potion / rune ready sound")

    Label(cons, 0, -214, "Buffs to keep up (red when missing)", nil, T.accentSoft)
    local BUFF_ROWS = 6
    local buffRows = {}
    for i = 1, BUFF_ROWS do
        local r = CreateFrame("Frame", nil, cons)
        r:SetSize(300, 22)
        r:SetPoint("TOPLEFT", 4, -234 - (i - 1) * 24)
        r.name = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        r.name:SetPoint("LEFT", 0, 0)
        r.name:SetWidth(200)
        r.name:SetJustifyH("LEFT")
        r.del = Button(r, "Remove", 70, function()
            local list = ns.ConsBuffsEdit()
            if r.index then table.remove(list, r.index) end
            Changed()
        end)
        r.del:SetPoint("LEFT", 210, 0)
        buffRows[i] = r
    end
    table.insert(refreshers, function()
        local list = ns.ConsBuffs and ns.ConsBuffs() or {}
        for i, r in ipairs(buffRows) do
            r.index = list[i] and i or nil
            r.name:SetText(list[i] or "")
            r:SetShown(list[i] ~= nil)
        end
    end)
    local addBox = CreateFrame("EditBox", nil, cons, "BackdropTemplate")
    addBox:SetSize(206, 24)
    addBox:SetPoint("TOPLEFT", 330, -232)
    addBox:SetAutoFocus(false)
    addBox:SetMaxLetters(48)
    Skin(addBox, T.bgDeep, T.line)
    addBox:SetFontObject("GameFontHighlight")
    addBox:SetTextColor(unpack(T.text))
    addBox:SetTextInsets(8, 8, 0, 0)
    addBox:SetScript("OnEditFocusGained", function(self) self:SetBackdropBorderColor(unpack(T.accent)) end)
    addBox:SetScript("OnEditFocusLost", function(self) self:SetBackdropBorderColor(unpack(T.line)) end)
    local function AddBuff()
        local name = (addBox:GetText() or ""):match("^%s*(.-)%s*$")
        if name == "" then return end
        local list = ns.ConsBuffsEdit()
        for _, n in ipairs(list) do if n:lower() == name:lower() then addBox:SetText("") return end end
        if #list >= BUFF_ROWS then ns.Print("up to " .. BUFF_ROWS .. " buffs.") return end
        list[#list + 1] = name
        addBox:SetText("")
        addBox:ClearFocus()
        Changed()
    end
    addBox:SetScript("OnEnterPressed", AddBuff)
    addBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    local addBtn = Button(cons, "Add buff", 90, AddBuff)
    addBtn:SetPoint("TOPLEFT", 330, -262)
    Note(cons, 330, -294, 200, "Type the buff's name as it shows on you, e.g. Well Fed or Flask of Supreme Power.")
    Note(cons, 0, -386, 530, "Potions and runes are found in your bags; a cooldown starts when you use one. Grey = on cooldown (with the time left) or missing (none in your bags, buff not on you). Free placement: click Move frames and drag each icon (Shift+drag moves them all). In combat the game hides buffs from addons, so their time is the one read before the fight.")
end

---------------------------------------------------------------------------
-- Totems: Watch list | Options | Tremor
---------------------------------------------------------------------------
do
    local p = NewPage("Totems")
    local opts, tremor, tbar, drop, quick = unpack(Sections(p, { "Options", "Tremor", "Totem bar", "Drop order", "Quick totems" }))

    Check(opts, 0, 0, "Track Totems on", function() return DB().totemBar end, function(v) DB().totemBar = v end)
    Check(opts, 0, -30, "Always show all of my own totems", function() return DB().totemMineAll end, function(v) DB().totemMineAll = v end)
    Check(opts, 0, -56, "Show other Shamans' totems", function() return DB().totemOthers end, function(v) DB().totemOthers = v end)
    Check(opts, 0, -82, "Show totems I'm getting buffs from", function() return DB().totemFromBuffs end, function(v) DB().totemFromBuffs = v end)
    Dropdown(opts, 4, -144, "Red running border when out of range", { "always", "combat", "off" },
        function() return DB().totemAnts end, function(v) DB().totemAnts = v end, 220, VIS_LABELS)
    Slider(opts, 300, 0, "My totem icon size", 20, 96, 2, function() return DB().totemMine end, function(v) DB().totemMine = v end)
    Slider(opts, 300, -50, "Other Shamans' icon size", 16, 96, 2, function() return DB().totemOther end, function(v) DB().totemOther = v end)
    Dropdown(opts, 304, -104, "Other Shamans' totems from", { "group", "raid" },
        function() return DB().totemFrom end, function(v) if v == "raid" or v == "group" then DB().totemFrom = v end end, 220,
        { group = "My group", raid = "Whole raid" })

    -- Watch list
    Label(opts, 0, -204, "Totems to watch (yours and other Shamans')")
    local WATCH = {
        "Windfury", "Grace of Air", "Strength of Earth", "Mana Spring",
        "Healing Stream", "Stoneskin", "Tranquil Air", "Windwall",
        "Nature Resistance", "Fire Resistance", "Frost Resistance", "Mana Tide",
    }
    for i, name in ipairs(WATCH) do
        local col = (i - 1) % 3
        local row = math.floor((i - 1) / 3)
        Check(opts, col * 180, -226 - row * 26, name,
            function() return DB().totemWatch[name] == true end,
            function(v) DB().totemWatch[name] = v end)
    end

    Check(tremor, 0, 0, "Show each Tremor Totem pulse (ring + bar to the next one)", function() return DB().tremorPulse end, function(v) DB().tremorPulse = v end)
    Slider(tremor, 0, -40, "Pulses every", 1, 6, 0.5, function() return DB().tremorInterval end,
        function(v) DB().tremorInterval = v end, function(v) return string.format("%.1f s", v) end)
    SoundRow(tremor, 0, -96, DB, "tremorSound", "Pulse sound")
    Note(tremor, 0, -156, 530, "The game doesn't tell addons when Tremor pulses, so the time is counted from when the totem was dropped. If the ring doesn't match the fear breaking, adjust \"Pulses every\".")
    Note(tremor, 0, -196, 530, SOUND_NOTE)

    -- Totem bar: click to drop totems; one totem per mouse click, per element
    local function Short(name) return (name or ""):gsub(" Totem$", "") end
    local function CurPreset() return ns.TotemPreset and ns.TotemPreset() end
    local function NoCombat()
        if InCombatLockdown() then
            ns.Print("the totem bar can only be changed out of combat.")
            return false
        end
        return true
    end
    Check(tbar, 0, 0, "Totem bar on (click icons to drop totems)", function() return DB().tbEnabled end, function(v) DB().tbEnabled = v end)
    Dropdown(tbar, 304, 0, "Show", { "always", "combat", "ooc" }, function() return DB().tbVis end,
        function(v) DB().tbVis = v end, 200, VIS_LABELS)
    Slider(tbar, 0, -50, "Totem icon size", 16, 80, 1, SizeGet("tbSize"), SizeSet("tbSize"))
    Dropdown(tbar, 304, -50, "Layout", { "horizontal", "vertical" }, function() return DB().tbOrient end,
        function(v) if not InCombatLockdown() then DB().tbOrient = v end end, 200,
        { horizontal = "Horizontal (a row)", vertical = "Vertical (a column)" })

    -- Click grid: one row per mouse click, one column per element
    local ROW0, ROWH, LABELW, BOXW = -128, 28, 86, 108
    for i, e in ipairs(ns.TB_ELEMENTS or {}) do
        Label(tbar, LABELW + (i - 1) * (BOXW + 4), -108, e.label, nil, T.accentSoft)
    end
    for r, c in ipairs(ns.TB_CLICKS or {}) do
        local y = ROW0 - (r - 1) * ROWH
        Label(tbar, 0, y - 5, c.label, nil, T.body)
        for i, e in ipairs(ns.TB_ELEMENTS) do
            local function Get()
                local pr = CurPreset()
                local t = pr and pr.binds and pr.binds[e.key]
                return t and t[c.key] or ""
            end
            local function LabelFor(v)
                if v == nil or v == "" then return "-" end
                if v == ns.TB_DESTROY then return "Remove totem" end
                return Short(v)
            end
            local box = DropdownBox(tbar, BOXW, function() return LabelFor(Get()) end, function(self)
                local choices = { "" }
                for _, name in ipairs(ns.TB_TOTEMS[e.key]) do
                    if ns.TotemKnown(name) then choices[#choices + 1] = name end
                end
                if #choices == 1 then for _, name in ipairs(ns.TB_TOTEMS[e.key]) do choices[#choices + 1] = name end end
                choices[#choices + 1] = ns.TB_DESTROY
                OpenMenu(self, choices, LabelFor, Get(), function(v)
                    local pr = CurPreset()
                    if not (pr and NoCombat()) then return end
                    pr.binds = pr.binds or ns.TB_NewBinds()
                    pr.binds[e.key] = pr.binds[e.key] or {}
                    pr.binds[e.key][c.key] = v
                    Changed()
                end, 150)
            end)
            box:SetPoint("TOPLEFT", LABELW + (i - 1) * (BOXW + 4), y)
        end
    end
    Dropdown(tbar, 4, -330, "Drop-all bar", { "below", "above" }, function() return DB().tbAllSide end,
        function(v) if not InCombatLockdown() then DB().tbAllSide = v end end, 200,
        { below = "Below (vertical: right)", above = "Above (vertical: left)" })
    Check(tbar, 304, -348, "Totemic Recall box at its end", function() return DB().tbRecallBox ~= false end,
        function(v) if not InCombatLockdown() then DB().tbRecallBox = v end end)
    Check(tbar, 0, -392, "Show Call of the Elements / Ancestors / Spirits", function() return DB().tbCalls end, function(v) DB().tbCalls = v end)
    local callBtn = Button(tbar, "Choose Call totems", 150, function()
        if ns.TotemCallSetup then ns.TotemCallSetup() end
    end)
    callBtn:SetPoint("TOPLEFT", 340, -390)
    local resetBtn = Button(tbar, "Reset icon positions", 150, function()
        if InCombatLockdown() then return end
        if ns.TotemBarResetPositions then ns.TotemBarResetPositions() end
    end)
    resetBtn:SetPoint("TOPLEFT", 0, -420)
    Check(tbar, 166, -420, "Move as one piece (off: each piece moves on its own)", function() return DB().tbDocked ~= false end,
        function(v) if not InCombatLockdown() then DB().tbDocked = v end end)

    -- Drop order: which element the drop-all bar casts first (drag the rows)
    do
        local ROW_H = 40
        local LABEL = { earth = "Earth", fire = "Fire", water = "Water", air = "Air" }
        local COLOR = { earth = { 0.65, 0.45, 0.25 }, fire = { 1, 0.4, 0.15 }, water = { 0.3, 0.6, 1 }, air = { 0.75, 0.85, 1 } }
        local function Order()
            local o = DB().tbDropOrder
            if type(o) ~= "table" or #o ~= 4 then
                o = { "earth", "fire", "water", "air" }
                DB().tbDropOrder = o
            end
            return o
        end
        Note(drop, 0, 0, 530, "The drop-all bar drops one totem per press in this order: 1 first, 4 last. Left click drops each element's left-click totem, right click its right-click totem. Drag a row by its grip to change the order.")
        local list = CreateFrame("Frame", nil, drop)
        list:SetPoint("TOPLEFT", 0, -40)
        list:SetSize(220, 4 * ROW_H)
        local marker = list:CreateTexture(nil, "OVERLAY")
        marker:SetHeight(2)
        marker:SetColorTexture(unpack(T.accent))
        marker:Hide()
        local dragFrom
        local function Slot()
            local _, cy = GetCursorPosition()
            cy = cy / list:GetEffectiveScale()
            local top = list:GetTop() or cy
            return math.max(0, math.min(4, math.floor((top - cy) / ROW_H + 0.5)))
        end
        local rows = {}
        for i = 1, 4 do
            local r = CreateFrame("Frame", nil, list, "BackdropTemplate")
            r:SetSize(220, ROW_H - 4)
            r:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
            Skin(r, T.bgDeep, T.line)
            r:EnableMouse(true)
            for g = 1, 3 do
                local t = r:CreateTexture(nil, "ARTWORK")
                t:SetSize(12, 2)
                t:SetPoint("LEFT", 10, 5 - (g - 1) * 5)
                t:SetColorTexture(unpack(T.muted))
            end
            r.num = r:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
            r.num:SetPoint("LEFT", 32, 0)
            r.num:SetTextColor(unpack(T.accent))
            r.num:SetText(i)
            r.swatch = r:CreateTexture(nil, "ARTWORK")
            r.swatch:SetSize(4, ROW_H - 12)
            r.swatch:SetPoint("LEFT", 54, 0)
            r.elem = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
            r.elem:SetPoint("LEFT", 66, 0)
            r.elem:SetWidth(60)
            r.elem:SetJustifyH("LEFT")
            r:SetScript("OnEnter", function(self) self:SetBackdropBorderColor(unpack(T.accent)) end)
            r:SetScript("OnLeave", function(self) self:SetBackdropBorderColor(unpack(T.line)) end)
            r:RegisterForDrag("LeftButton")
            r:SetScript("OnDragStart", function(self)
                dragFrom = i
                self:SetAlpha(0.45)
                list:SetScript("OnUpdate", function()
                    local s = Slot()
                    marker:ClearAllPoints()
                    marker:SetPoint("TOPLEFT", list, "TOPLEFT", 0, -s * ROW_H + 1)
                    marker:SetPoint("TOPRIGHT", list, "TOPRIGHT", 0, -s * ROW_H + 1)
                    marker:Show()
                end)
            end)
            r:SetScript("OnDragStop", function(self)
                self:SetAlpha(1)
                list:SetScript("OnUpdate", nil)
                marker:Hide()
                local from = dragFrom
                dragFrom = nil
                if not from then return end
                local before = Slot() + 1
                local to = before > from and before - 1 or before
                to = math.max(1, math.min(4, to))
                if to ~= from and not InCombatLockdown() then
                    local o = Order()
                    local k = table.remove(o, from)
                    table.insert(o, to, k)
                end
                Changed()
            end)
            rows[i] = r
        end
        -- Key bindings for the drop-all bar, set right here (same as the game's
        -- Keybindings > AddOns > Enhance Chamy Pack)
        local MODS = { LSHIFT = true, RSHIFT = true, LCTRL = true, RCTRL = true, LALT = true, RALT = true }
        local listening
        local function KeyButton(y, label, command)
            Label(drop, 250, y, label, nil, T.accentSoft)
            local b = Button(drop, "", 150, nil)
            b:SetPoint("TOPLEFT", 250, y - 18)
            b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
            local function Show()
                if listening == b then b:SetText("Press a key...") return end
                local key = GetBindingKey(command)
                b:SetText(key or "Not set")
            end
            local function Stop()
                listening = nil
                b:EnableKeyboard(false)
                b:SetScript("OnKeyDown", nil)
                Show()
            end
            b:SetScript("OnClick", function(_, button)
                if InCombatLockdown() then ns.Print("key bindings can only be changed out of combat.") return end
                if button == "RightButton" then
                    -- right click: clear
                    local k1, k2 = GetBindingKey(command)
                    if k1 then SetBinding(k1) end
                    if k2 then SetBinding(k2) end
                    SaveBindings(GetCurrentBindingSet())
                    Stop()
                    return
                end
                listening = b
                b:EnableKeyboard(true)
                b:SetScript("OnKeyDown", function(self, key)
                    if MODS[key] then return end
                    if key == "ESCAPE" then Stop() return end
                    local full = (IsAltKeyDown() and "ALT-" or "") .. (IsControlKeyDown() and "CTRL-" or "")
                        .. (IsShiftKeyDown() and "SHIFT-" or "") .. key
                    local k1, k2 = GetBindingKey(command)
                    if k1 then SetBinding(k1) end
                    if k2 then SetBinding(k2) end
                    if SetBinding(full, command) then
                        SaveBindings(GetCurrentBindingSet())
                        ns.Print(full .. " now drops all your totems.")
                    end
                    Stop()
                end)
                Show()
            end)
            b:SetScript("OnHide", function() if listening == b then Stop() end end)
            table.insert(refreshers, Show)
        end
        KeyButton(-40, "Drop all totems key", "CLICK EnhanceChamyPackTotemAll:LeftButton")
        Note(drop, 250, -92, 280, "Each press drops the next element's left-click totem, in this order. Click the button, then press the key (Shift / Ctrl / Alt combos work). Esc cancels; right-click clears it.")

        table.insert(refreshers, function()
            local o = Order()
            for i, r in ipairs(rows) do
                local k = o[i]
                local c = COLOR[k] or { 1, 1, 1 }
                r.swatch:SetColorTexture(c[1], c[2], c[3], 1)
                r.elem:SetText(LABEL[k] or k)
            end
        end)
    end

    -- Quick totems: second row of the totem bar
    Check(quick, 0, 0, "Show the quick totem row", function() return DB().tbShowQuick end, function(v) DB().tbShowQuick = v end)
    Slider(quick, 304, 0, "Quick totem size", 16, 48, 2, function() return DB().tbQuickSize end, function(v) DB().tbQuickSize = v end)
    Label(quick, 0, -34, "Totems on the quick row (in the order you tick them)")
    local idx = 0
    for _, e in ipairs(ns.TB_ELEMENTS or {}) do
        for _, name in ipairs(ns.TB_TOTEMS[e.key]) do
            local col, row = idx % 3, math.floor(idx / 3)
            idx = idx + 1
            Check(quick, col * 180, -56 - row * 24, Short(name),
                function()
                    for _, n in ipairs(DB().tbQuick or {}) do if n == name then return true end end
                    return false
                end,
                function(v)
                    if InCombatLockdown() then return end
                    local list = DB().tbQuick
                    for k = #list, 1, -1 do if list[k] == name then table.remove(list, k) end end
                    if v then list[#list + 1] = name end
                end)
        end
    end
    Note(quick, 0, -56 - math.ceil(idx / 3) * 24 - 6, 530, "Only totems you know are shown on the bar.")
end

---------------------------------------------------------------------------
-- Procs / On-Use: All | one tab per tracked proc (Maelstrom, Windfury, talents, gear, on-use)
---------------------------------------------------------------------------
do
    local p = NewPage("Procs / On-Use")
    -- Tabs: "All" (pick what to track), then one tab per tracked proc with its
    -- options. Maelstrom and Windfury have their own option pages; every other proc
    -- (Clearcasting, Flurry, talents, gear, enchants) shares one page bound to it.
    local MW_ICON = "Interface\\Icons\\Spell_Shaman_MaelstromWeapon"
    local WF_ICON = "Interface\\Icons\\Spell_Nature_Cyclone"
    local cur = "all"          -- "all" | "mw" | "wf" | a proc's name
    local plist = CreateFrame("Frame", nil, p)
    local mwroot = CreateFrame("Frame", nil, p)
    local wf = CreateFrame("Frame", nil, p)
    local one = CreateFrame("Frame", nil, p)
    for _, f in ipairs({ plist, mwroot, wf, one }) do
        f:SetPoint("TOPLEFT", 0, -40)
        f:SetPoint("BOTTOMRIGHT")
    end
    Rule(p)

    -- what's tracked, in tab order
    local function Tracked()
        local out = {}
        -- Maelstrom and Windfury are Enhancement only (Settings > Profiles > Spec)
        if DB().mwEnabled and ns.SpecUses("mw") then out[#out + 1] = { key = "mw", label = "Maelstrom" } end
        if DB().wfEnabled and ns.SpecUses("wf") then out[#out + 1] = { key = "wf", label = "Windfury" } end
        for _, e in ipairs(ns.ProcCandidates and ns.ProcCandidates() or {}) do
            if ns.ProcSettings(e.name).on then out[#out + 1] = { key = e.name, label = e.name } end
        end
        return out
    end
    local function Open(key) cur = key menu:Hide() Refresh() end

    local tabPool = {}
    local allTab = SubTab(p, "All", function() Open("all") end)
    allTab:SetPoint("TOPLEFT", 0, 0)
    table.insert(refreshers, function()
        local list = Tracked()
        local still = cur == "all"
        for _, t in ipairs(list) do if t.key == cur then still = true end end
        if not still then cur = "all" end
        local x = allTab:GetWidth() + 6
        local curShown = cur == "all"
        for i, t in ipairs(list) do
            local b = tabPool[i]
            if not b then
                b = SubTab(p, "", function(self) Open(self.key) end)
                tabPool[i] = b
            end
            b.key = t.key
            b:SetText(t.label)
            b:SetWidth(math.max(70, (b:GetFontString():GetStringWidth() or 0) + 24))
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", x, 0)
            -- only the tabs that fit in the window; the rest open from their Options
            -- button in All (that page has a back button), so the bar never
            -- runs past the window's edge
            local fits = x + b:GetWidth() <= 530
            b:SetShown(fits)
            if fits then
                x = x + b:GetWidth() + 6
                if t.key == cur then curShown = true end
            end
            b:SetSelected(fits and t.key == cur)
        end
        -- a proc opened from All without a tab of its own: All stays lit
        allTab:SetSelected(cur == "all" or not curShown)
        for i = #list + 1, #tabPool do tabPool[i]:Hide() end
        plist:SetShown(cur == "all")
        mwroot:SetShown(cur == "mw")
        wf:SetShown(cur == "wf")
        one:SetShown(cur ~= "all" and cur ~= "mw" and cur ~= "wf")
        one.name = cur
    end)

    local mw, mwlook = unpack(Sections(mwroot, { "Settings", "Graphics" }))

    -- on/off, what shows, the alert, then its sound, then notes (same order as every page)
    Check(mw, 0, 0, "Show Maelstrom stacks", function() return DB().mwEnabled end, function(v) DB().mwEnabled = v end)
    Check(mw, 0, -26, "Hide out of combat with no stacks", function() return DB().mwHideEmpty end, function(v) DB().mwHideEmpty = v end)
    Check(mw, 0, -52, "MAELSTROM READY alert", function() return DB().mwSplash end, function(v) DB().mwSplash = v end)
    Dropdown(mw, 4, -86, "Alert at", { 1, 2, 3, 4, 5 }, function() return DB().mwAlertAt end, function(v) DB().mwAlertAt = v end, 100,
        { [1] = "1 stack", [2] = "2 stacks", [3] = "3 stacks", [4] = "4 stacks", [5] = "5 stacks" })
    Dropdown(mw, 120, -86, "Alert style", STYLE_CHOICES, function() return DB().mwStyle end,
        function(v) DB().mwStyle = v end, 150, STYLE_LABELS)
    SoundRow(mw, 0, -140, DB, "mwSound", "Alert sound")

    Note(mw, 0, -200, 530, "How the stacks look (bar, lightning, arcs), sizes and colors: the Graphics tab.")

    -- Graphics: bar | vertical bar | lightning | one arc | two arcs; only the picked one's sizes and colors show
    local function ColorRow(parent, x, y, label, getC, setC)
        Label(parent, x, y, label, nil, T.accentSoft)
        local sw = parent:CreateTexture(nil, "ARTWORK")
        sw:SetSize(20, 20)
        sw:SetPoint("TOPLEFT", x, y - 20)
        table.insert(refreshers, function()
            local c = getC()
            sw:SetColorTexture(c[1], c[2], c[3], 1)
        end)
        local function Set(r, g, b) setC({ r, g, b }) Changed() end
        local pick = Button(parent, "Pick", 56, function() OpenColorPicker(getC(), Set) end)
        pick:SetPoint("LEFT", sw, "RIGHT", 8, 0)
        local PRESETS = { { 1, 1, 1 }, { 0.45, 0.78, 1 }, { 0.75, 0.45, 1 }, { 1, 0.82, 0.29 },
                          { 1, 0.48, 0.10 }, { 0.80, 0.07, 0.07 }, { 0.30, 1, 0.30 } }
        for i, c in ipairs(PRESETS) do
            local b = CreateFrame("Button", nil, parent)
            b:SetSize(18, 18)
            b:SetPoint("LEFT", pick, "RIGHT", 10 + (i - 1) * 24, 0)
            local t = b:CreateTexture(nil, "ARTWORK")
            t:SetAllPoints()
            t:SetColorTexture(c[1], c[2], c[3], 1)
            b:SetScript("OnClick", function() Set(c[1], c[2], c[3]) end)
        end
    end

    Dropdown(mwlook, 4, 0, "Graphic", MW_LOOKS, GetMwLook, SetMwLook, 220, MW_LOOK_LABELS)
    local function Group()
        local g = CreateFrame("Frame", nil, mwlook)
        g:SetPoint("TOPLEFT", 0, -60)
        g:SetPoint("BOTTOMRIGHT")
        return g
    end
    local gBar, gVBar, gArt, gArc = Group(), Group(), Group(), Group()
    local function BarColor(g)
        ColorRow(g, 0, -56, "Bar color", function() return DB().mwBarColor or { 0.45, 0.78, 1 } end,
            function(c) DB().mwBarColor = c end)
    end

    -- Horizontal bar
    Slider(gBar, 0, 0, "Width", 80, 500, 10, function() return DB().mwWidth end, function(v) DB().mwWidth = v end)
    Slider(gBar, 300, 0, "Thickness", 8, 40, 2, function() return DB().mwHeight end, function(v) DB().mwHeight = v end)
    BarColor(gBar)

    -- Vertical bar
    Slider(gVBar, 0, 0, "Length", 60, 400, 10, function() return DB().mwVLength or 120 end, function(v) DB().mwVLength = v end)
    Slider(gVBar, 300, 0, "Thickness", 8, 40, 2, function() return DB().mwHeight end, function(v) DB().mwHeight = v end)
    BarColor(gVBar)

    -- Lightning
    Slider(gArt, 0, 0, "Width", 80, 500, 10, function() return DB().mwWidth end, function(v) DB().mwWidth = v end)
    Slider(gArt, 300, 0, "Brightness", 0.2, 1, 0.05, function() return DB().mwArtAlpha or 0.8 end,
        function(v) DB().mwArtAlpha = v end, function(v) return string.format("%d%%", v * 100 + 0.5) end)
    Check(gArt, 0, -56, "Glow (adds light; off = plain)", function() return DB().mwArtGlow end, function(v) DB().mwArtGlow = v end)
    ColorRow(gArt, 0, -92, "Tint (white = the art's own colors)", function() return DB().mwArtColor or { 1, 1, 1 } end,
        function(c) DB().mwArtColor = c end)

    -- Arcs (left, right or both)
    Slider(gArc, 0, 0, "Arc height", 60, 400, 10, function() return DB().mwArcHeight end, function(v) DB().mwArcHeight = v end)
    Slider(gArc, 300, 0, "Arc thickness", 4, 30, 1, function() return DB().mwArcThick end, function(v) DB().mwArcThick = v end)
    ColorRow(gArc, 0, -56, "Arc color", function() return DB().mwArcColor or { 0.45, 0.78, 1 } end,
        function(c) DB().mwArcColor = c end)
    Note(gArc, 0, -112, 530, "Arcs fill from the bottom up, one segment per stack. Two arcs: each one moves on its own in Move frames (\"Maelstrom (\" and \"Maelstrom )\").")

    Note(mwlook, 300, 0, 230, "Each graphic keeps its own spot: move it in Move frames. In combat, what's picked when the fight starts stays until it ends.")
    table.insert(refreshers, function()
        local look = GetMwLook()
        gBar:SetShown(look == "bar")
        gVBar:SetShown(look == "vbar")
        gArt:SetShown(look == "lightning")
        gArc:SetShown(look == "arcl" or look == "arcr" or look == "arcs")
    end)
    Note(mw, 0, -222, 530, "In combat, Forever hides buffs from addons, so the game draws the Maelstrom graphic itself (nothing to set up). MAELSTROM READY in combat comes from Lightning Bolt being free and instant.")
    Note(mw, 0, -262, 530, SOUND_NOTE)

    Check(wf, 0, 0, "Windfury proc alerts", function() return DB().wfEnabled end, function(v) DB().wfEnabled = v end)
    Check(wf, 0, -26, "Windfury Weapon procs", function() return DB().wfWeapon end, function(v) DB().wfWeapon = v end)
    Check(wf, 0, -52, "Windfury Totem procs", function() return DB().wfTotem end, function(v) DB().wfTotem = v end)
    Check(wf, 0, -78, "Flash \"WINDFURY!\" text", function() return DB().wfText end, function(v) DB().wfText = v end)
    SoundRow(wf, 0, -112, DB, "wfSound", "Proc sound")
    local test = Button(wf, "Test alert", 110, function() if ns.TestWindfury then ns.TestWindfury() end end)
    test:SetPoint("TOPLEFT", 0, -172)
    Note(wf, 0, -210, 530, SOUND_NOTE)

    -- All: found automatically from your talents and gear; switch each on or off
    do
        local ROWS, page = 8, 0
        local rows = {}
        Note(plist, 0, 0, 440, "Every proc you can get (talents, gear, enchants), then your on-use items. Tick the ones to track; each one then gets a tab if there's room (always an Options button) for icon, text and sound.")
        local scan = Button(plist, "Rescan", 70, function()
            if InCombatLockdown() then return end
            if ns.GearScan then pcall(ns.GearScan) end
            ns.ProcRescan() Refresh()
        end)
        scan:SetPoint("TOPLEFT", 460, 0)
        local info = Label(plist, 0, -296, "", nil, T.muted)
        local prev = Button(plist, "<", 28, function() page = math.max(0, page - 1) Refresh() end)
        prev:SetPoint("TOPLEFT", 400, -292)
        local nextb = Button(plist, ">", 28, function() page = page + 1 Refresh() end)
        nextb:SetPoint("TOPLEFT", 432, -292)
        for i = 1, ROWS do
            local r = CreateFrame("Frame", nil, plist)
            r:SetSize(530, 28)
            r:SetPoint("TOPLEFT", 0, -34 - (i - 1) * 32)
            r.check = CheckBox(r, 18)
            r.check:SetPoint("LEFT", 2, 0)
            r.icon = r:CreateTexture(nil, "ARTWORK")
            r.icon:SetSize(22, 22)
            r.icon:SetPoint("LEFT", 30, 0)
            r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            r.name = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
            r.name:SetPoint("LEFT", 58, 0)
            r.name:SetWidth(190)
            r.name:SetJustifyH("LEFT")
            r.name:SetWordWrap(false)
            r.name:SetTextColor(unpack(T.body))
            r.opt = Button(r, "Options", 72, function() if r.entry then Open(r.entry.key) end end)
            r.opt:SetPoint("LEFT", 256, 0)
            r.what = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            -- fixed width so a long item name wraps instead of running out of the window
            r.what:SetPoint("LEFT", 336, 0)
            r.what:SetWidth(190)
            r.what:SetJustifyH("LEFT")
            r.what:SetWordWrap(true)
            pcall(r.what.SetMaxLines, r.what, 2)
            r.what:SetTextColor(unpack(T.muted))
            r.check:SetScript("OnClick", function(self)
                local e = r.entry
                if e then e.set(self:GetChecked() and true or false) Changed() end
            end)
            rows[i] = r
        end
        table.insert(refreshers, function()
            -- Maelstrom and Windfury first (Enhancement), then everything found on talents / gear
            local list = {}
            if ns.SpecUses("mw") then
                list[#list + 1] = { key = "mw", name = "Maelstrom Weapon", icon = MW_ICON, what = "stacks, bar, alert",
                  get = function() return DB().mwEnabled end, set = function(v) DB().mwEnabled = v end }
            end
            if ns.SpecUses("wf") then
                list[#list + 1] = { key = "wf", name = "Windfury", icon = WF_ICON, what = "weapon / totem procs",
                  get = function() return DB().wfEnabled end, set = function(v) DB().wfEnabled = v end }
            end
            for _, c in ipairs(ns.ProcCandidates()) do
                local name = c.name
                list[#list + 1] = { key = name, name = name, icon = c.icon, source = c.source,
                    what = c.source == "gear" and (c.note or "gear")
                        or c.source == "use" and ("on-use: " .. (c.note or "item")) or "talent",
                    get = function() return ns.ProcSettings(name).on end,
                    set = function(v) ns.ProcSettings(name).on = v end }
            end
            local pages = math.max(1, math.ceil(#list / ROWS))
            page = math.min(page, pages - 1)
            for i, r in ipairs(rows) do
                local e = list[page * ROWS + i]
                r.entry = e
                r:SetShown(e ~= nil)
                if e then
                    local on = e.get() and true or false
                    r.check:SetChecked(on)
                    r.icon:SetTexture(e.icon or 134400)
                    r.name:SetText(e.name)
                    r.what:SetText(e.what or "")
                    r.opt:SetShown(on)
                end
            end
            info:SetText(#list == 0 and "Nothing found yet (talents and gear load a moment after login). Try Rescan."
                or string.format("%d found  -  page %d / %d", #list, page + 1, pages))
            prev:SetShown(pages > 1)
            nextb:SetShown(pages > 1)
        end)
    end

    -- One proc's options (Clearcasting, Flurry and every proc found on talents / gear)
    do
        local icon = one:CreateTexture(nil, "ARTWORK")
        icon:SetSize(36, 36)
        icon:SetPoint("TOPLEFT", 0, 0)
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        local title = Label(one, 46, -2, "", "GameFontNormalLarge")
        local sub = Label(one, 46, -22, "", "GameFontHighlightSmall", T.muted)
        local function S() return ns.ProcSettings(one.name or "") end
        -- the same layout as a tracked cooldown's page: header, Stop tracking + back,
        -- what shows, then the sound, then notes
        local back = Button(one, "< All", 100, function() Open("all") end)
        back:SetPoint("TOPRIGHT", 0, 0)
        local stop = Button(one, "Stop tracking", 120, function()
            S().on = false
            cur = "all"
            Changed()
        end)
        stop:SetPoint("RIGHT", back, "LEFT", -8, 0)

        Label(one, 0, -54, "When it procs")
        Dropdown(one, 4, -74, "Show as", STYLE_CHOICES, function() return S().style or "icon" end,
            function(v) S().style = v end, 160, STYLE_LABELS)
        Slider(one, 304, -74, "Proc icon size (all procs)", 24, 96, 2, function() return DB().procSize end, function(v) DB().procSize = v end)

        Label(one, 0, -134, "Sound")
        SoundRow(one, 0, -154, S, "sound", "Proc sound")

        Note(one, 0, -214, 530, "Icon: the spell's icon with a pulsing glow, in the Proc icons frame (move it with Move frames; its look is in Display > Proc icons). Text: the proc's name in the alert text area. In combat, Forever hides buffs from addons, so the game draws the icon itself; the text and sound need the buff readable (out of combat).")
        Note(one, 0, -284, 530, SOUND_NOTE)
        table.insert(refreshers, function()
            if not one.name or one.name == "all" then return end
            local e
            for _, c in ipairs(ns.ProcCandidates and ns.ProcCandidates() or {}) do if c.name == one.name then e = c end end
            icon:SetTexture(e and e.icon or 134400)
            title:SetText(one.name)
            sub:SetText(e and (e.source == "gear" and ("from your gear: " .. (e.note or "?"))
                or e.source == "use" and ("on-use: " .. (e.note or "?")) or "from your talents") or "")
        end)
    end

    Slider(plist, 0, -326, "Proc icon size", 24, 96, 2, function() return DB().procSize end, function(v) DB().procSize = v end)
    Note(plist, 0, -376, 530, "Icon style shows the spell's icon with a glow; it fades in and grows when the proc starts (move it with Move frames). In combat, Forever hides these buffs from addons, so the game draws these icons itself (nothing to set up).")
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
        { "mw",     "Maelstrom" },
        { "cds",    "Cooldown icons" },
        { "totems", "Track Totems" },
        { "procs",  "Proc icons" },
        { "imbue",  "Imbue warning" },
        { "cons",   "Consumables" },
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
            b:SetSelected(selected == el[1])
        end)
    end

    local x = 190
    local heading = Label(p, x, 0, "")
    heading:SetFontObject("GameFontNormalLarge")
    heading:SetTextColor(unpack(T.accent))   -- the font object brings its own color
    table.insert(refreshers, function()
        for _, el in ipairs(ELEMENTS) do
            if el[1] == selected then heading:SetText(el[2]) end
        end
    end)
    Dropdown(p, x + 4, -26, "Show", { "always", "combat", "ooc", "hidden" },
        function() return L().vis end, function(v) L().vis = v end, 220, VIS_LABELS)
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
    local pick = Button(textGroup, "Pick color", 100, function() OpenColorPicker(L().color or { 1, 1, 1 }, SetColor) end)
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
    -- Maelstrom: a bar, or the game's lightning art lighting up one piece per stack
    local mwGroup = CreateFrame("Frame", nil, p)
    mwGroup:SetPoint("TOPLEFT", x, -170)
    mwGroup:SetSize(340, 120)
    Dropdown(mwGroup, 4, 0, "Graphic", MW_LOOKS, GetMwLook, SetMwLook, 220, MW_LOOK_LABELS)
    Note(mwGroup, 0, -56, 330, "Sizes and colors for the picked graphic: Procs / On-Use > Maelstrom > Graphics.")
    table.insert(refreshers, function()
        local isText = L().font ~= nil
        textGroup:SetShown(isText)
        mwGroup:SetShown(selected == "mw")
        noText:SetShown(not isText and selected ~= "mw")
    end)
end

---------------------------------------------------------------------------
-- Profiles: which settings this character uses, and one per spec (Dual Spec)
---------------------------------------------------------------------------
do
    local p = NewPage("Profiles")
    local P = function() return ns.Profiles end
    local NONE = "__none"
    local function Names() return P() and P().List() or {} end
    local function WithNone()
        local list = { NONE }
        for _, n in ipairs(Names()) do list[#list + 1] = n end
        return list
    end
    local function NoneLabel(v) return v == NONE and "- (no switch)" or v end
    local function Others()
        local cur, list = P() and P().Current(), {}
        for _, n in ipairs(Names()) do if n ~= cur then list[#list + 1] = n end end
        return list
    end

    -- 1) the profile in use
    Dropdown(p, 4, 0, "Profile in use", Names, function() return P() and P().Current() or "" end,
        function(v) if P() then P().Use(v) end end, 240)
    -- what this profile is for: the melee parts and the starting skills follow it
    Dropdown(p, 274, 0, "Spec for this profile", { "auto", "enhance", "elemental", "resto" },
        function() return DB().spec or "auto" end,
        function(v) DB().spec = v if ns.SpecChanged then ns.SpecChanged() end end, 240, ns.SPEC_LABELS)
    local specInfo = Note(p, 4, -50, 520, "")
    table.insert(refreshers, function()
        local det = ns.DetectedSpec and ns.DetectedSpec()
        local now = ns.Spec and ns.Spec() or "enhance"
        specInfo:SetText("Working as |cffffffff" .. (ns.SPEC_LABELS[now] or now) .. "|r"
            .. (det and (" (your talents: " .. ns.SPEC_LABELS[det] .. ")") or " (no talent points found)")
            .. ". Attack warnings, swing timer, Maelstrom Weapon and Windfury are for Enhancement only. "
            .. "Every setting is saved in the profile: positions, cooldowns, alerts, procs and totems.")
    end)

    -- 2) a new profile (a copy of the one in use)
    Label(p, 0, -100, "New profile", nil, T.accentSoft)
    local box = CreateFrame("EditBox", nil, p, "BackdropTemplate")
    box:SetSize(240, 24)
    box:SetPoint("TOPLEFT", 4, -118)
    box:SetAutoFocus(false)
    box:SetMaxLetters(32)
    Skin(box, T.bgDeep, T.line)
    box:SetFontObject("GameFontHighlight")
    box:SetTextColor(unpack(T.text))
    box:SetTextInsets(8, 8, 0, 0)
    box:SetScript("OnEditFocusGained", function(self) self:SetBackdropBorderColor(unpack(T.accent)) end)
    box:SetScript("OnEditFocusLost", function(self) self:SetBackdropBorderColor(unpack(T.line)) end)
    local function Create()
        local name = (box:GetText() or ""):match("^%s*(.-)%s*$")
        if name == "" or not P() then return end
        if P().New(name) then
            box:SetText("")
            box:ClearFocus()
            P().Use(name)
        else
            ns.Print("there's already a profile called " .. name .. ".")
        end
        Refresh()
    end
    box:SetScript("OnEnterPressed", Create)
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    local createBtn = Button(p, "Create", 90, Create)
    createBtn:SetPoint("LEFT", box, "RIGHT", 10, 0)
    Note(p, 4, -148, 520, "Starts as a copy of the profile in use, then switches to it.")

    -- 3) copy another profile into this one, or delete one
    local copyFrom, deleteName
    Dropdown(p, 4, -176, "Copy settings from", Others, function() return copyFrom or "-" end,
        function(v) copyFrom = v end, 240)
    local copyBtn = Button(p, "Copy into this profile", 170, function()
        if copyFrom and P() and P().CopyFrom(copyFrom) then
            ns.Print("copied the settings of " .. copyFrom .. " into " .. P().Current() .. ".")
            copyFrom = nil
        end
        Refresh()
    end)
    copyBtn:SetPoint("TOPLEFT", 260, -194)

    Dropdown(p, 4, -236, "Delete a profile", Others, function() return deleteName or "-" end,
        function(v) deleteName = v end, 240)
    local delBtn = Button(p, "Delete", 90, function()
        if deleteName and P() and P().Delete(deleteName) then
            ns.Print("deleted profile " .. deleteName .. ".")
            deleteName = nil
        end
        Refresh()
    end)
    delBtn:SetPoint("TOPLEFT", 260, -254)
    Note(p, 4, -286, 520, "The profile in use can't be deleted: switch to another one first.")

    -- 4) Dual Spec: a profile for each spec, switched to automatically
    Label(p, 0, -324, "Dual Spec", nil, T.accent)
    for i = 1, 2 do
        Dropdown(p, 4 + (i - 1) * 270, -348, "Spec " .. i .. " uses", WithNone,
            function() return P() and P().GetSpec(i) or NONE end,
            function(v) if P() then P().SetSpec(i, v ~= NONE and v or nil) end end, 240, NoneLabel)
    end
    local specNote = Note(p, 4, -402, 520, "")
    table.insert(refreshers, function()
        local s = P() and P().ActiveSpec() or 1
        specNote:SetText("You're in spec " .. s .. ". When you change spec, the pack switches to that spec's profile "
            .. "(set one up for each spec, e.g. \"Enhance\" and \"Resto\"). \"- (no switch)\" keeps the profile in use. "
            .. "A switch in combat waits until the fight ends. Each character remembers its own choices.")
    end)
end

---------------------------------------------------------------------------
-- Bottom buttons
---------------------------------------------------------------------------
-- Moving frames needs a clear screen: the window steps aside, and the bar at the top of
-- the screen has Lock / Settings buttons to come back. Test mode keeps the window open.
local moveBtn = Button(win, "Move frames", 140, function()
    ns.db.locked = not ns.db.locked
    Changed()
    if not ns.db.locked then win:Hide() end
end)
moveBtn:SetPoint("BOTTOMLEFT", 16, 16)
table.insert(refreshers, function() moveBtn:SetText(ns.db.locked and "Move frames" or "Lock frames") end)

local testBtn = Button(win, "Test mode", 140, function()
    ns.SetTestMode(not ns.testMode)   -- the window stays open so you can tweak while you watch
    Changed()
end)
testBtn:SetPoint("LEFT", moveBtn, "RIGHT", 10, 0)
table.insert(refreshers, function() testBtn:SetText(ns.testMode and "Stop test" or "Test mode") end)

local resetBtn = Button(win, "Reset positions", 150, function()
    ns.ResetPositions()
    Changed()
end)
resetBtn:SetPoint("LEFT", testBtn, "RIGHT", 10, 0)

-- Non-Shamans only get the totem tracker: show just the Totems and Display tabs
local SHAMAN_ONLY = { General = true, Cooldowns = true, ["Procs / On-Use"] = true }
local function LayoutTabs()
    local x = 16
    for i, t in ipairs(tabs) do
        local show = ns.isShaman or not SHAMAN_ONLY[t.pageName]
        t:SetShown(show)
        if show then
            t:ClearAllPoints()
            t:SetPoint("TOPLEFT", x, -50)
            x = x + t:GetWidth() + 6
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
