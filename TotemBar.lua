-- Enhance Chamy Pack: Totem bar (click to drop totems)
-- Layout:     [Earth][Fire][Water][Air]  [Calls...] [Totemic Recall]
--            [====== drop all (thin bar) ======][R]
--   * The drop-all bar goes under the icons or above them (Settings > Totems > Totem bar);
--     its extra box [R] at the end casts Totemic Recall
--   * Every piece can be dragged on its own in Move frames mode (Shift+drag moves the
--     whole bar); Settings > Totems > Totem bar > Reset icon positions puts them back
--   * Keys: Game Menu > Options > Keybindings > AddOns > Enhance Chamy Pack (drop all,
--     each element's left / right-click totem, Totemic Recall, the Calls)
--   * Click-casting (like HealBot / VuhDo): each click on an element casts the totem you
--     set for it in Settings: Left, Right, Middle, Shift+Left, Shift+Right, Ctrl+Left,
--     Ctrl+Right. A click can also be set to "remove totem". All of it works in combat.
--   * The icon shows the totem you have down for that element (or the left-click one, dimmed)
--   * The thin bar under the elements drops each element's left-click totem, one per
--     click or key press (Earth, Fire, Water, Air); its segments light up as they go down
--   * Call of the Elements / Ancestors / Spirits: drops 4 totems at once. Which totems each
--     Call drops is the game's own setting (the multi-cast bar); right-click a Call button
--     to change it (out of combat)
--   * Totemic Recall: takes all your totems back
-- Second row: quick totems (Tremor, Poison / Disease Cleansing, Grounding...), click to drop
--
-- Clickable spell buttons are protected by the game: which totem a button drops, and the
-- bar's layout, can only change OUT of combat. In combat everything stays where it is.
-- Slash: /ecp totem debug

local ADDON_NAME, ns = ...

local D = ns.DEFAULTS
D.tbEnabled   = true
D.tbPoint     = { "CENTER", "CENTER", -2.7, -234.6 }
D.tbSize      = 32
D.tbQuickSize = 32
D.tbGap      = 1        -- space between icons (with the same icon unit everywhere: General icon gap)
D.tbVis       = "always"   -- "always", "combat" or "ooc"
D.tbShowQuick = false    -- clicks cover most totems; the quick row is optional
D.tbCalls     = false    -- show Call of the Elements / Ancestors / Spirits buttons (if you know them)
D.tbPreset    = 1
D.tbPos       = {}       -- ["h:piece" / "v:piece"] = { x, y }: where you dragged a piece (undocked)
D.tbDocked    = true     -- true: the bar moves as one; false: each piece moves on its own
D.tbOrient    = "horizontal"   -- "horizontal" or "vertical"
D.tbDropOrder = { "air", "earth", "fire", "water" }   -- the drop-all bar casts in this order (1 first)
D.tbAllSide   = "above"  -- the drop-all bar: "below" the icons or "above" them (vertical: right / left)
D.tbRecallBox = true     -- an extra box at the end of the drop-all bar that casts Totemic Recall
-- The click setup is kept in tbPresets[tbPreset] (one setup; older versions had several).
-- tbPresets and tbQuick are created once at login instead of being filled in from defaults.

-- Display order; slot = the game's totem slot (GetTotemInfo)
local ELEMENTS = {
    { key = "earth", slot = 2, label = "Earth" },
    { key = "fire",  slot = 1, label = "Fire" },
    { key = "water", slot = 3, label = "Water" },
    { key = "air",   slot = 4, label = "Air" },
}
local TOTEMS = {
    earth = { "Strength of Earth Totem", "Stoneskin Totem", "Stoneclaw Totem", "Earthbind Totem", "Tremor Totem" },
    fire  = { "Searing Totem", "Magma Totem", "Flametongue Totem", "Frost Resistance Totem" },   -- Fire Nova is a spell on Forever, not a totem
    water = { "Mana Spring Totem", "Healing Stream Totem", "Poison Cleansing Totem", "Disease Cleansing Totem",
              "Fire Resistance Totem", "Mana Tide Totem" },
    air   = { "Windfury Totem", "Grace of Air Totem", "Grounding Totem", "Tranquil Air Totem",
              "Nature Resistance Totem", "Windwall Totem", "Sentry Totem" },
}
ns.TB_ELEMENTS, ns.TB_TOTEMS = ELEMENTS, TOTEMS

-- Which mouse clicks can cast a totem: key in the preset, attribute prefix and button number
local CLICKS = {
    { key = "left",   label = "Left",        mod = "",       btn = "1" },
    { key = "right",  label = "Right",       mod = "",       btn = "2" },
    { key = "middle", label = "Middle",      mod = "",       btn = "3" },
    { key = "sleft",  label = "Shift+Left",  mod = "shift-", btn = "1" },
    { key = "sright", label = "Shift+Right", mod = "shift-", btn = "2" },
    { key = "cleft",  label = "Ctrl+Left",   mod = "ctrl-",  btn = "1" },
    { key = "cright", label = "Ctrl+Right",  mod = "ctrl-",  btn = "2" },
}
local DESTROY = "__remove"   -- a click set to remove your totem of that element
ns.TB_CLICKS, ns.TB_DESTROY = CLICKS, DESTROY

local function Binds(earth, fire, water, air)
    local function E(t)
        return { left = t[1], right = t[2], middle = t[3], sleft = t[4], cright = DESTROY }
    end
    return { earth = E(earth), fire = E(fire), water = E(water), air = E(air) }
end
local function DefaultPresets()
    return {
        { name = "Totems", binds = Binds(
            { "Strength of Earth Totem", "Tremor Totem", "Stoneskin Totem", "Earthbind Totem" },
            { "Magma Totem", "Searing Totem", "Frost Resistance Totem", "Flametongue Totem" },
            { "Mana Spring Totem", "Poison Cleansing Totem", "Disease Cleansing Totem", "Healing Stream Totem" },
            { "Windfury Totem", "Grace of Air Totem", "Grounding Totem", "Tranquil Air Totem" }) },
    }
end
ns.TB_NewBinds = function() return Binds({}, {}, {}, {}) end

-- Presets saved by the first totem bar (one totem per element) become left-clicks
local NOT_TOTEMS = { ["Fire Nova Totem"] = true }   -- spells on Forever, not totems
local function Upgrade(p)
    if type(p.binds) == "table" then
        for _, t in pairs(p.binds) do
            for k, v in pairs(t) do
                if NOT_TOTEMS[v] then t[k] = nil end
            end
        end
        return
    end
    p.binds = Binds({ p.earth }, { p.fire }, { p.water }, { p.air })
    p.earth, p.fire, p.water, p.air = nil, nil, nil, nil
end
local DEFAULT_QUICK = { "Tremor Totem", "Poison Cleansing Totem", "Disease Cleansing Totem", "Grace of Air Totem", "Grounding Totem" }

local IsSecret = ns.IsSecret

local function Known(name)
    if not name or name == "" then return false end
    local ok, n = pcall(ns.SpellInfo, name)
    return ok and n ~= nil
end
ns.TotemKnown = Known

local function Icon(name)
    local ok, _, icon = pcall(ns.SpellInfo, name)
    if ok and icon then return icon end
    if C_Spell and C_Spell.GetSpellTexture then
        local ok2, t = pcall(C_Spell.GetSpellTexture, name)
        if ok2 and t then return t end
    end
    return 134400   -- question mark
end

local function Preset()
    local db = ns.db
    local list = db.tbPresets
    if not list or #list == 0 then return nil end
    if not list[db.tbPreset] then db.tbPreset = 1 end
    return list[db.tbPreset]
end
ns.TotemPreset = Preset

-- "Windfury Totem III" or "Windfury Totem" is the same totem as "Windfury Totem"
local function SameTotem(active, name)
    if not active or not name or IsSecret(active) then return false end
    return active:sub(1, #name) == name
end

---------------------------------------------------------------------------
-- Frames
---------------------------------------------------------------------------
local bar = CreateFrame("Frame", "EnhanceChamyPackTotemBar", UIParent)
bar:SetSize(200, 40)
bar.protectedHolder = true   -- ApplyLayout leaves it alone in combat
ns.MakeMovable(bar, "tbPoint", "Totem bar", "totembar")

local function Tooltip(b)
    GameTooltip:SetOwner(b, "ANCHOR_TOP")
    if b.element then
        -- every click and what it casts
        GameTooltip:SetText(b.element.label .. " totems")
        local any = false
        for _, c in ipairs(CLICKS) do
            local v = b.binds and b.binds[c.key]
            if v and v ~= "" then
                any = true
                local what = v == DESTROY and ("|cffff6040remove your " .. b.element.label .. " totem|r") or v:gsub(" Totem$", "")
                GameTooltip:AddDoubleLine(c.label, what, 0.6, 0.8, 1, 1, 1, 1)
            end
        end
        if not any then GameTooltip:AddLine("No clicks set: /ecp > Totems > Totem bar", 0.7, 0.7, 0.7) end
        GameTooltip:Show()
        return
    end
    if not b.spell then return end
    local _, _, id = ns.SpellInfo(b.spell)
    if id then GameTooltip:SetSpellByID(id) else GameTooltip:SetText(b.spell) end
    GameTooltip:AddLine("Click: cast " .. b.spell, 0.4, 0.8, 1)
    GameTooltip:Show()
end

-- Saved spots are kept per layout direction (a vertical arrangement isn't a horizontal one)
local function PosKey(key)
    return (ns.db.tbOrient == "vertical" and "v:" or "h:") .. key
end

-- Dragging one piece (Move frames mode). Positions are saved as the piece's top-left
-- from the bar's top center, in the bar's own units. Shift+drag moves the whole bar.
local Layout   -- forward
Movable = function(b, key)
    b.posKey = key
    b:SetMovable(true)
    b:SetScript("OnDragStart", function(self)
        if ns.db.locked or InCombatLockdown() then return end
        -- docked (or Shift held): the whole bar moves
        if ns.db.tbDocked ~= false or IsShiftKeyDown() then
            self.movingBar = true
            bar:GetScript("OnDragStart")(bar)
            return
        end
        self:StartMoving()
    end)
    b:SetScript("OnDragStop", function(self)
        if self.movingBar then
            self.movingBar = nil
            bar:GetScript("OnDragStop")(bar)
            return
        end
        self:StopMovingOrSizing()
        if InCombatLockdown() then return end
        local l, t = self:GetLeft(), self:GetTop()
        local cx, top = bar:GetCenter(), bar:GetTop()
        if l and t and cx and top then
            -- snap to whole pixels in steps of 2 so pieces line up easily
            local x = math.floor((l - cx) / 2 + 0.5) * 2
            local y = math.floor((t - top) / 2 + 0.5) * 2
            ns.db.tbPos[PosKey(key)] = { x, y }
        end
        Layout()
    end)
end

local function NewButton(secure, name, posKey)
    local b = CreateFrame("Button", name, bar, secure and "SecureActionButtonTemplate" or nil)
    -- Spell buttons act on mouse down or up depending on the game's "cast on key down"
    -- setting (ActionButtonUseKeyDown), so they must listen to both
    if secure then b:RegisterForClicks("AnyUp", "AnyDown") else b:RegisterForClicks("AnyUp") end
    b.border = b:CreateTexture(nil, "BACKGROUND")
    b.border:SetPoint("TOPLEFT", -2, 2)
    b.border:SetPoint("BOTTOMRIGHT", 2, -2)
    b.border:SetColorTexture(0, 0, 0, 1)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b.cd = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
    b.cd:SetAllPoints()
    b.cd:SetDrawEdge(false)
    if b.cd.SetHideCountdownNumbers then b.cd:SetHideCountdownNumbers(true) end
    b.time = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.time:SetPoint("BOTTOM", 0, 1)
    b.time:SetFont(STANDARD_TEXT_FONT, 11, "OUTLINE")
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.15)
    b:SetScript("OnEnter", Tooltip)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    if posKey then Movable(b, posKey) end
    return b
end

-- Element buttons
local elemBtns = {}
for i, e in ipairs(ELEMENTS) do
    local b = NewButton(true, "EnhanceChamyPackTotem" .. e.label, e.key)
    b.element = e
    -- In combat the game may hide which totem is down: then its icon and timer go
    -- straight to these widgets (they can draw hidden values), over the dimmed icon
    b.live = b:CreateTexture(nil, "ARTWORK", nil, 2)
    b.live:SetAllPoints()
    b.live:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b.life = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
    b.life:SetAllPoints()
    b.life:SetDrawSwipe(false)
    b.life:SetDrawEdge(false)
    if b.life.SetDrawBling then b.life:SetDrawBling(false) end
    if b.life.SetHideCountdownNumbers then b.life:SetHideCountdownNumbers(false) end
    b:SetAttribute("totem-slot", e.slot)
    elemBtns[i] = b
end

-- Drop every left-click totem, one per click
-- A thin bar of four segments (one per element), lit while that element's totem is down
local allBtn = NewButton(true, "EnhanceChamyPackTotemAll", "all")
allBtn:SetAttribute("type1", "macro")   -- left click: each element's left-click totem
allBtn:SetAttribute("type2", "macro")   -- right click: each element's right-click totem
allBtn.icon:SetColorTexture(0.06, 0.08, 0.12, 1)
allBtn.time:Hide()
allBtn.segs = {}
-- one bar in one color: a section per element, lit while that element's totem is down
local LIT, UNLIT, HALF = { 0.35, 0.78, 1 }, { 0.16, 0.2, 0.27 }, { 0.25, 0.45, 0.6 }
allBtn.colors = { LIT = LIT, UNLIT = UNLIT, HALF = HALF }
for i in ipairs(ELEMENTS) do
    local t = allBtn:CreateTexture(nil, "ARTWORK", nil, 1)
    t:SetColorTexture(UNLIT[1], UNLIT[2], UNLIT[3], 1)
    allBtn.segs[i] = t
end
allBtn:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:SetText("Drop all your totems")
    GameTooltip:AddLine("Each press drops the next element's totem, in your Drop order (Settings > Totems). Left click: each element's left-click totem. Right click: each element's right-click totem. Starts over when you leave combat or wait 6 seconds.", 1, 1, 1, true)
    local key = GetBindingKey and GetBindingKey("CLICK EnhanceChamyPackTotemAll:LeftButton")
    if key then
        GameTooltip:AddLine("Key: " .. key .. " (drops the left-click totems)", 0.6, 0.8, 1, true)
    else
        GameTooltip:AddLine("Set a key: Options > Keybindings > AddOns > Enhance Chamy Pack", 0.6, 0.8, 1, true)
    end
    GameTooltip:Show()
end)

-- Totemic Recall: takes all your totems back
local RECALL = { "Totemic Recall", "Totemic Call" }
local recallBtn = NewButton(true, "EnhanceChamyPackTotemRecall", "recall")
recallBtn:SetAttribute("type1", "spell")

-- The drop-all bar's extra box: Totemic Recall. It's stuck to the end of the bar and
-- moves with it (dragging the box drags the bar).
local recallBox = NewButton(true, "EnhanceChamyPackTotemRecallBox")
recallBox:SetAttribute("type1", "spell")
recallBox.time:Hide()
-- plain like the drop-all bar (no squashed spell picture): a dark box with a lighter fill
recallBox.icon:SetColorTexture(0.06, 0.08, 0.12, 1)
recallBox.fill = recallBox:CreateTexture(nil, "ARTWORK", nil, 1)
recallBox.fill:SetPoint("TOPLEFT", 1, -1)
recallBox.fill:SetPoint("BOTTOMRIGHT", -1, 1)
recallBox.fill:SetColorTexture(0.55, 0.62, 0.72, 1)
recallBox:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:SetText(self.spell or "Totemic Recall")
    GameTooltip:AddLine("Click: take all your totems back", 1, 1, 1)
    GameTooltip:Show()
end)
recallBox:SetScript("OnDragStart", function() allBtn:GetScript("OnDragStart")(allBtn) end)
recallBox:SetScript("OnDragStop", function() allBtn:GetScript("OnDragStop")(allBtn) end)

---------------------------------------------------------------------------
-- Call of the Elements / Ancestors / Spirits (the game's multi-cast totem sets)
-- Each Call drops the 4 totems set on its page of the multi-cast action bar:
-- action = offset + (set - 1) * 4 + totem slot (the same math as Blizzard and Dominos)
---------------------------------------------------------------------------
local MC = {}
function MC.Available()
    return type(TOTEM_MULTI_CAST_SUMMON_SPELLS) == "table" and GetMultiCastTotemSpells ~= nil
        and C_ActionBar and C_ActionBar.GetMultiCastBarIndex ~= nil
end
function MC.IsKnown(id)
    if not id then return false end
    if C_SpellBook and C_SpellBook.IsSpellInSpellBook and Enum and Enum.SpellBookSpellBank then
        local ok, yes = pcall(C_SpellBook.IsSpellInSpellBook, id, Enum.SpellBookSpellBank.Player, false)
        if ok then return yes and true or false end
    end
    if IsPlayerSpell then return IsPlayerSpell(id) and true or false end
    return false
end
function MC.Action(set, slot)
    local per = NUM_MULTI_CAST_BUTTONS_PER_PAGE or 4
    local offset = (C_ActionBar.GetMultiCastBarIndex() - 1) * (NUM_ACTIONBAR_BUTTONS or 12)
    return offset + (set - 1) * per + slot
end
-- the totem spell ID set for this Call and totem slot, or nil
function MC.Current(set, slot)
    local ok, kind, id = pcall(GetActionInfo, MC.Action(set, slot))
    if ok and kind == "spell" and id and id > 0 then return id end
    return nil
end
-- totems that can go in a slot (spell IDs)
function MC.Choices(slot)
    local ok, list = pcall(function() return { GetMultiCastTotemSpells(slot) } end)
    return ok and list or {}
end
-- the Calls you know: { set = n, id = spellID }
function MC.Calls()
    local out = {}
    if not MC.Available() then return out end
    for set, id in ipairs(TOTEM_MULTI_CAST_SUMMON_SPELLS) do
        if MC.IsKnown(id) then out[#out + 1] = { set = set, id = id } end
    end
    return out
end
ns.TotemMC = MC

local callBtns = {}
local OpenCallSetup   -- below
local function CallTooltip(b)
    GameTooltip:SetOwner(b, "ANCHOR_TOP")
    GameTooltip:SetSpellByID(b.callId)
    GameTooltip:AddLine(" ")
    for _, e in ipairs(ELEMENTS) do
        local id = MC.Current(b.callSet, e.slot)
        local name = id and C_Spell.GetSpellName(id)
        GameTooltip:AddDoubleLine(e.label, name and (name:gsub(" Totem$", "")) or "-", 0.6, 0.8, 1, 1, 1, 1)
    end
    GameTooltip:AddLine("Right-click: choose its totems (out of combat)", 0.7, 0.7, 0.7)
    GameTooltip:Show()
end
local function CallButton(i)
    local b = callBtns[i]
    if b then return b end
    b = NewButton(true, "EnhanceChamyPackTotemCall" .. i, "call" .. i)
    b:SetAttribute("type1", "spell")
    b:SetScript("OnEnter", CallTooltip)
    b:HookScript("OnClick", function(self, button, down)
        if button == "RightButton" and not down and OpenCallSetup then OpenCallSetup(self) end
    end)
    callBtns[i] = b
    return b
end

-- Quick totems (second row)
local quickBtns = {}

---------------------------------------------------------------------------
-- Layout and spells (out of combat only)
---------------------------------------------------------------------------
local function Dirty() bar.dirty = true end
ns.TotemBarRefresh = Dirty
-- the totem each element drops on a left click (for Settings > Totems > Drop order)
ns.TotemBarLeftSpell = function(key)
    for i, e in ipairs(ELEMENTS) do
        if e.key == key then return elemBtns[i] and elemBtns[i].spell end
    end
end

local function ApplySpells()
    local p = Preset() or {}
    if p.name then Upgrade(p) end
    local byKey, byKey2 = {}, {}
    for i, e in ipairs(ELEMENTS) do
        local b = elemBtns[i]
        local binds = p.binds and p.binds[e.key] or {}
        b.binds = binds
        for _, c in ipairs(CLICKS) do
            local v = binds[c.key]
            if v == "" then v = nil end
            -- Totems are cast by name with no rank, so the game always uses the highest
            -- rank you know (a newly trained rank works right away). Strip a rank if one
            -- ever got saved.
            if v and v ~= DESTROY then v = (v:gsub("%s*%(Rank %d+%)", "")) end
            local typ = (v == DESTROY and "destroytotem") or (v and "spell") or nil
            b:SetAttribute(c.mod .. "type" .. c.btn, typ)
            b:SetAttribute(c.mod .. "spell" .. c.btn, v ~= DESTROY and v or nil)
        end
        local name = binds.left
        if name == "" or name == DESTROY then name = nil end
        b.spell = name
        b.leftIcon = name and Icon(name) or 136235
        if name and Known(name) then byKey[e.key] = name end
        local right = binds.right
        if right and right ~= "" and right ~= DESTROY and Known(right) then byKey2[e.key] = right end
    end
    -- drop-all: the elements in the priority order (Settings > Totems > Drop order);
    -- left click uses each element's left-click totem, right click its right-click one
    local function Sequence(byElement)
        local seq, used = {}, {}
        for _, k in ipairs(ns.db.tbDropOrder or {}) do
            if byElement[k] and not used[k] then seq[#seq + 1] = byElement[k] used[k] = true end
        end
        for _, e in ipairs(ELEMENTS) do   -- any element missing from the saved order goes last
            if byElement[e.key] and not used[e.key] then seq[#seq + 1] = byElement[e.key] end
        end
        return #seq > 0 and ("/castsequence reset=combat/6 " .. table.concat(seq, ", ")) or ""
    end
    allBtn:SetAttribute("macrotext1", Sequence(byKey))
    allBtn:SetAttribute("macrotext2", Sequence(byKey2))
    local recall = RECALL[1]
    for _, name in ipairs(RECALL) do
        if Known(name) then recall = name break end
    end
    if type(TOTEM_MULTI_CAST_RECALL_SPELLS) == "table" and MC.IsKnown(TOTEM_MULTI_CAST_RECALL_SPELLS[1]) then
        recall = C_Spell.GetSpellName(TOTEM_MULTI_CAST_RECALL_SPELLS[1]) or recall
    end
    recallBtn.spell = recall
    recallBtn:SetAttribute("spell1", recall)
    recallBtn.icon:SetTexture(Icon(recall))
    recallBox.spell = recall
    recallBox:SetAttribute("spell1", recall)
end

Layout = function()
    if InCombatLockdown() then Dirty() return end
    bar.dirty = false
    local db = ns.db
    if not db or not db.tbPresets then return end
    ApplySpells()
    local size, qsize = db.tbSize or 32, db.tbQuickSize or 26
    if ns.SyncIconSizes then ns.SyncIconSizes() end
    size = db.tbSize or size
    local GAP, APART = db.tbGap or 2, 6   -- touching borders inside a group; a little apart between groups
    -- border: 1px like the cooldown icons when the icon unit is shared, else 2px
    local edge = db.iconLink and 1 or 2
    local pos = db.tbPos or {}
    local docked = db.tbDocked ~= false
    local vertical = db.tbOrient == "vertical"
    -- a piece goes where you dragged it (undocked), else its spot in the layout
    -- (x, y = top-left from the bar's top center)
    local function Put(b, w, h, x, y)
        b:SetSize(w, h)
        b:ClearAllPoints()
        local p = not docked and b.posKey and (pos[PosKey(b.posKey)] or (not vertical and pos[b.posKey]))
        if p then x, y = p[1], p[2] end
        b:SetPoint("TOPLEFT", bar, "TOP", x, y)
    end

    local n = #ELEMENTS
    local calls = ns.db.tbCalls and MC.Calls() or {}
    local names = {}
    if db.tbShowQuick then
        for _, name in ipairs(db.tbQuick or {}) do
            if Known(name) then names[#names + 1] = name end
        end
    end
    for i, name in ipairs(names) do
        local b = quickBtns[i]
        if not b then
            b = NewButton(true, "EnhanceChamyPackTotemQuick" .. i, "quick" .. i)
            b:SetAttribute("type1", "spell")
            quickBtns[i] = b
        end
        b.spell = name
        b:SetAttribute("spell1", name)
        b.icon:SetTexture(Icon(name))
        b:Show()
    end
    for i = #names + 1, #quickBtns do
        quickBtns[i].spell = nil
        quickBtns[i]:SetAttribute("spell1", nil)
        quickBtns[i]:Hide()
    end
    for i, c in ipairs(calls) do
        local b = CallButton(i)
        b.callSet, b.callId, b.spell = c.set, c.id, C_Spell.GetSpellName(c.id)
        b:SetAttribute("spell1", c.id)
        b.icon:SetTexture(C_Spell.GetSpellTexture(c.id) or 134400)
        b:Show()
    end
    for i = #calls + 1, #callBtns do
        callBtns[i]:SetAttribute("spell1", nil)
        callBtns[i].spell = nil
        callBtns[i]:Hide()
    end
    local side = {}                     -- Calls, then Totemic Recall
    for i = 1, #calls do side[#side + 1] = callBtns[i] end
    side[#side + 1] = recallBtn

    local allT = math.max(6, math.floor(size / 4))   -- the drop-all bar's thickness
    local above = db.tbAllSide == "above"            -- drop-all bar before the icons
    local barStep = allT + GAP                       -- how far the icons move when it's first
    local elemL = n * size + (n - 1) * GAP            -- the element group's length
    local sideL = #side * size + (#side - 1) * GAP
    local quickL = #names * qsize + math.max(0, #names - 1) * GAP
    local W, H
    if not vertical then
        -- [E][F][W][A]  [Calls][Recall]
        -- [== drop all ==][R]     (or above the icons)
        -- [quick totems]
        -- no gap before Recall / Calls: one even row
        W = elemL + GAP + sideL
        H = size + GAP + allT + (#names > 0 and (APART + qsize) or 0)
        local x = -W / 2
        local iconY = above and -barStep or 0
        for i, b in ipairs(elemBtns) do Put(b, size, size, x + (i - 1) * (size + GAP), iconY) end
        Put(allBtn, elemL, allT, x, above and 0 or -(size + GAP))
        for i, seg in ipairs(allBtn.segs) do
            seg:ClearAllPoints()
            seg:SetPoint("TOPLEFT", allBtn, "TOPLEFT", (i - 1) * (size + GAP) + 1, -1)
            seg:SetSize((i < n and size + GAP - 1 or size - 2), allT - 2)
        end
        for i, b in ipairs(side) do Put(b, size, size, x + elemL + GAP + (i - 1) * (size + GAP), iconY) end
        recallBox:SetSize(size, allT)
        recallBox:ClearAllPoints()
        recallBox:SetPoint("TOPLEFT", allBtn, "TOPRIGHT", GAP, 0)
        for i = 1, #names do
            Put(quickBtns[i], qsize, qsize, -quickL / 2 + (i - 1) * (qsize + GAP), -(size + GAP + allT + APART))
        end
    else
        -- [E]|  [quick]
        -- [F]|
        -- [W]|   (| = drop all)
        -- [A]|
        -- [Calls] / [Recall] below    (the drop-all bar can go on the left instead;
        -- its Recall box [R] sits under it)
        W = size + GAP + allT + (#names > 0 and (APART + qsize) or 0)
        H = elemL + APART + sideL
        local x = -W / 2
        local iconX = above and x + barStep or x
        for i, b in ipairs(elemBtns) do Put(b, size, size, iconX, -(i - 1) * (size + GAP)) end
        Put(allBtn, allT, elemL, above and x or x + size + GAP, 0)
        for i, seg in ipairs(allBtn.segs) do
            seg:ClearAllPoints()
            seg:SetPoint("TOPLEFT", allBtn, "TOPLEFT", 1, -((i - 1) * (size + GAP) + 1))
            seg:SetSize(allT - 2, (i < n and size + GAP - 1 or size - 2))
        end
        for i, b in ipairs(side) do Put(b, size, size, iconX, -(elemL + APART + (i - 1) * (size + GAP))) end
        recallBox:SetSize(allT, size)
        recallBox:ClearAllPoints()
        recallBox:SetPoint("TOPLEFT", allBtn, "BOTTOMLEFT", 0, -APART)
        for i = 1, #names do
            Put(quickBtns[i], qsize, qsize, x + size + GAP + allT + APART, -(i - 1) * (qsize + GAP))
        end
    end
    bar:SetSize(W, H)
    bar.rowCount = n + #side
    recallBox:SetShown(db.tbRecallBox ~= false)

    -- Move frames mode: pieces don't cast, they drag. Locked: they cast, no dragging.
    local all = { allBtn, recallBtn, recallBox }
    for _, b in ipairs(elemBtns) do all[#all + 1] = b end
    for _, b in ipairs(callBtns) do all[#all + 1] = b end
    for _, b in ipairs(quickBtns) do all[#all + 1] = b end
    for _, b in ipairs(all) do
        if b.border then
            b.border:ClearAllPoints()
            b.border:SetPoint("TOPLEFT", -edge, edge)
            b.border:SetPoint("BOTTOMRIGHT", edge, -edge)
        end
        b:EnableMouse(true)
        if db.locked then
            b:RegisterForClicks("AnyUp", "AnyDown")
            b:RegisterForDrag()
        else
            b:RegisterForClicks()
            b:RegisterForDrag("LeftButton")
        end
    end

    -- visibility: the game shows / hides it in combat by itself (a state driver)
    local cond = "hide"
    if db.tbEnabled and ns.isShaman then
        if not db.locked or ns.testMode then cond = "show"
        elseif db.tbVis == "combat" then cond = "[combat] show; hide"
        elseif db.tbVis == "ooc" then cond = "[combat] hide; show"
        else cond = "show" end
    end
    if bar.cond ~= cond then
        bar.cond = cond
        RegisterStateDriver(bar, "visibility", cond)
    end
end
ns.TotemBarLayout = function() Layout() end
ns.TotemBarCount = function() return bar.rowCount or 5 end
ns.TotemBarResetPositions = function()
    if InCombatLockdown() then return end
    ns.db.tbPos = {}
    Layout()
end

-- Key bindings (Bindings.xml): names shown in the game's Keybindings menu
BINDING_HEADER_ENHANCECHAMYPACK = "Enhance Chamy Pack"
_G["BINDING_NAME_CLICK EnhanceChamyPackTotemAll:LeftButton"] = "Drop all totems (one per press)"
for _, e in ipairs(ELEMENTS) do
    _G["BINDING_NAME_CLICK EnhanceChamyPackTotem" .. e.label .. ":LeftButton"] = e.label .. " totem (left-click)"
    _G["BINDING_NAME_CLICK EnhanceChamyPackTotem" .. e.label .. ":RightButton"] = e.label .. " totem (right-click)"
end
_G["BINDING_NAME_CLICK EnhanceChamyPackTotemRecall:LeftButton"] = "Totemic Recall"
for i = 1, 3 do
    _G["BINDING_NAME_CLICK EnhanceChamyPackTotemCall" .. i .. ":LeftButton"] = ({ "Call of the Elements", "Call of the Ancestors", "Call of the Spirits" })[i]
end

---------------------------------------------------------------------------
-- Live look: which totems are down, time left, cooldowns (allowed in combat)
---------------------------------------------------------------------------
local active = {}   -- [slot] = { name, start, duration }
local function ReadTotems()
    for slot = 1, 4 do
        local a = active[slot] or {}
        active[slot] = a
        local ok, have, name, start, duration, icon = pcall(GetTotemInfo, slot)
        a.hidden = nil
        if ok and (IsSecret(have) or IsSecret(name)) then
            -- hidden in combat: keep the raw values for the widgets
            a.name, a.hidden = nil, { start = start, duration = duration, icon = icon }
            a.start, a.duration, a.icon = nil, nil, nil
        elseif ok and have and name and name ~= "" then
            a.name, a.start, a.duration, a.icon = name, start, duration, icon
        else
            a.name, a.start, a.duration, a.icon = nil, nil, nil, nil
        end
    end
end

local function TimeLeft(a)
    if not (a and a.start and a.duration) or IsSecret(a.start) or IsSecret(a.duration) then return nil end
    local left = a.start + a.duration - GetTime()
    return left > 0 and left or nil
end

local function ShowTime(b, left)
    if left then
        b.time:SetText(left >= 60 and string.format("%dm", math.ceil(left / 60)) or string.format("%d", math.ceil(left)))
        if left < 10 then b.time:SetTextColor(1, 0.3, 0.2) else b.time:SetTextColor(1, 1, 1) end
    else
        b.time:SetText("")
    end
end

local function ShowCooldown(b)
    if not b.spell then b.cd:Clear() return end
    local ok, c = pcall(function() return C_Spell.GetSpellCooldown(b.spell) end)
    if ok and c and not IsSecret(c.duration) and c.duration and c.duration > 1.5 then
        pcall(b.cd.SetCooldown, b.cd, c.startTime, c.duration)
    elseif ok and c and IsSecret(c.duration) then
        pcall(b.cd.SetCooldown, b.cd, c.startTime, c.duration)   -- the widget can draw hidden values
    else
        b.cd:Clear()
    end
end

local GREEN, ORANGE, BLACK = { 0.2, 0.85, 0.3 }, { 1, 0.55, 0.1 }, { 0, 0, 0 }
local function Border(b, c) b.border:SetColorTexture(c[1], c[2], c[3], 1) end

local function Update()
    if not bar:IsVisible() then return end
    ReadTotems()
    for _, b in ipairs(elemBtns) do
        local a = active[b.element.slot]
        if a.hidden then
            -- the game hides it: the dimmed left-click icon underneath, the totem that's
            -- down (if any) drawn over it, its time left as countdown numbers
            b.icon:SetTexture(b.leftIcon)
            b.icon:SetDesaturated(true)
            b.icon:SetAlpha(0.75)
            Border(b, BLACK)
            ShowTime(b, nil)
            b.live:Show()
            pcall(b.live.SetTexture, b.live, a.hidden.icon)
            pcall(b.life.SetCooldown, b.life, a.hidden.start, a.hidden.duration)
        elseif a.name then
            b.live:Hide()
            b.life:Clear()
            -- the totem you have down for this element: green if it's the left-click one,
            -- orange if it's another (e.g. Tremor dropped with a right-click)
            b.icon:SetTexture((a.icon and not IsSecret(a.icon)) and a.icon or b.leftIcon)
            b.icon:SetDesaturated(false)
            b.icon:SetAlpha(1)
            Border(b, SameTotem(a.name, b.spell) and GREEN or ORANGE)
            ShowTime(b, TimeLeft(a))
        else
            b.live:Hide()
            b.life:Clear()
            b.icon:SetTexture(b.leftIcon)
            b.icon:SetDesaturated(true)
            b.icon:SetAlpha(0.75)
            Border(b, BLACK)
            ShowTime(b, nil)
        end
        ShowCooldown(b)
    end
    ShowCooldown(recallBtn)
    if recallBox:IsShown() then ShowCooldown(recallBox) end
    for i, e in ipairs(ELEMENTS) do
        local a = active[e.slot]
        local c = a.name and LIT or (a.hidden and HALF) or UNLIT
        allBtn.segs[i]:SetColorTexture(c[1], c[2], c[3], 1)
    end
    for _, b in ipairs(callBtns) do
        if b:IsShown() then ShowCooldown(b) end
    end
    for _, b in ipairs(quickBtns) do
        if b:IsShown() and b.spell then
            local found
            for slot = 1, 4 do
                if SameTotem(active[slot].name, b.spell) then found = active[slot] end
            end
            Border(b, found and GREEN or BLACK)
            ShowTime(b, found and TimeLeft(found) or nil)
            ShowCooldown(b)
        end
    end
end

---------------------------------------------------------------------------
-- Driver
---------------------------------------------------------------------------
local driver = CreateFrame("Frame")
local acc, lastLocked, lastTest = 0, nil, nil
driver:RegisterEvent("PLAYER_LOGIN")
driver:RegisterEvent("PLAYER_REGEN_ENABLED")
driver:RegisterEvent("SPELLS_CHANGED")
driver:SetScript("OnEvent", function(_, event)
    local db = ns.db
    if not db then return end
    if event == "PLAYER_LOGIN" then
        ns.TotemBarInitSaved()
        Layout()
    elseif bar.dirty or event == "SPELLS_CHANGED" then
        Layout()
    end
end)
-- The click setup and quick totems, made once per profile
ns.TotemBarInitSaved = function()
    local db = ns.db
    if type(db.tbPresets) ~= "table" or #db.tbPresets == 0 then db.tbPresets = DefaultPresets() end
    -- presets are gone: keep only the setup you were using
    if #db.tbPresets > 1 then
        db.tbPresets = { db.tbPresets[db.tbPreset] or db.tbPresets[1] }
    end
    db.tbPreset = 1
    for _, pr in ipairs(db.tbPresets) do Upgrade(pr) end
    if type(db.tbQuick) ~= "table" then
        db.tbQuick = {}
        for i, n in ipairs(DEFAULT_QUICK) do db.tbQuick[i] = n end
    end
end
ns.OnProfileChanged(function()
    ns.TotemBarInitSaved()
    Dirty()   -- laid out again on the next update (out of combat)
end)
driver:SetScript("OnUpdate", function(_, elapsed)
    local db = ns.db
    if not db or not db.tbPresets then return end
    acc = acc + elapsed
    if acc < 0.1 then return end
    acc = 0
    -- moving frames / test mode changed, or settings changed: lay out again (out of combat)
    if (db.locked ~= lastLocked or ns.testMode ~= lastTest or bar.dirty) and not InCombatLockdown() then
        lastLocked, lastTest = db.locked, ns.testMode
        Layout()
    end
    pcall(Update)
end)

---------------------------------------------------------------------------
-- Call setup window: which totem each Call drops. Every cell is one of the game's
-- multi-cast slots; clicking it sets the slot with a "multispell" spell button (the
-- game's own way, the same as Dominos). Left-click = next totem, right-click = previous.
-- Out of combat only; it closes when combat starts.
---------------------------------------------------------------------------
local setup
local function RefreshSetup()
    if not setup or not setup:IsShown() or InCombatLockdown() then return end
    for _, cell in ipairs(setup.cells) do
        local list = MC.Choices(cell.slot)
        local seq = { 0 }
        for _, id in ipairs(list) do seq[#seq + 1] = id end
        local cur = MC.Current(cell.set, cell.slot) or 0
        local idx = 1
        for k, id in ipairs(seq) do if id == cur then idx = k end end
        local nextId = seq[idx % #seq + 1]
        local prevId = seq[(idx - 2) % #seq + 1]
        cell:SetAttribute("action", MC.Action(cell.set, cell.slot))
        cell:SetAttribute("spell", nextId)    -- left-click (and any click if the game ignores spell2)
        cell:SetAttribute("spell2", prevId)
        if cur > 0 then
            cell.icon:SetTexture(C_Spell.GetSpellTexture(cur) or 134400)
            cell.icon:SetDesaturated(false)
            cell.name:SetText((((C_Spell.GetSpellName(cur) or ""):gsub(" Totem$", ""))))
        else
            cell.icon:SetTexture(136235)
            cell.icon:SetDesaturated(true)
            cell.name:SetText("|cff808080none|r")
        end
    end
end

local function BuildSetup()
    setup = CreateFrame("Frame", "EnhanceChamyPackCallSetup", UIParent, "BackdropTemplate")
    setup:SetFrameStrata("DIALOG")
    setup:SetClampedToScreen(true)
    setup:EnableMouse(true)
    setup:SetMovable(true)
    setup:RegisterForDrag("LeftButton")
    setup:SetScript("OnDragStart", setup.StartMoving)
    setup:SetScript("OnDragStop", setup.StopMovingOrSizing)
    if setup.SetBackdrop then
        setup:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
        setup:SetBackdropColor(0.05, 0.07, 0.12, 0.96)
        setup:SetBackdropBorderColor(0.3, 0.45, 0.7, 1)
    end
    local title = setup:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOPLEFT", 12, -10)
    title:SetText("Call totems")
    local hint = setup:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    hint:SetPoint("TOPLEFT", 12, -28)
    hint:SetText("Click a totem: next one. Right-click: previous.")
    hint:SetTextColor(0.7, 0.7, 0.7)
    local close = CreateFrame("Button", nil, setup, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", 2, 2)

    local CELL, COLW, LABELW = 34, 86, 130
    for i, e in ipairs(ELEMENTS) do
        local h = setup:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        h:SetPoint("TOP", setup, "TOPLEFT", LABELW + (i - 1) * COLW + COLW / 2, -50)
        h:SetText(e.label)
    end
    setup.cells, setup.rows = {}, {}
    local sets = TOTEM_MULTI_CAST_SUMMON_SPELLS or {}
    for set, id in ipairs(sets) do
        local y = -68 - (set - 1) * (CELL + 24)
        local row = setup:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        row:SetPoint("TOPLEFT", 12, y - 10)
        row:SetWidth(LABELW - 16)
        row:SetJustifyH("LEFT")
        row:SetText(C_Spell.GetSpellName(id) or ("Call " .. set))
        setup.rows[set] = row
        for i, e in ipairs(ELEMENTS) do
            local cell = CreateFrame("Button", nil, setup, "SecureActionButtonTemplate")
            cell:SetSize(CELL, CELL)
            cell:SetPoint("TOP", setup, "TOPLEFT", LABELW + (i - 1) * COLW + COLW / 2, y)
            cell:RegisterForClicks("AnyUp")
            cell:SetAttribute("useOnKeyDown", false)
            cell:SetAttribute("type", "multispell")
            cell.set, cell.slot = set, e.slot
            cell.icon = cell:CreateTexture(nil, "ARTWORK")
            cell.icon:SetAllPoints()
            cell.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            local hl = cell:CreateTexture(nil, "HIGHLIGHT")
            hl:SetAllPoints()
            hl:SetColorTexture(1, 1, 1, 0.15)
            cell.name = cell:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            cell.name:SetPoint("TOP", cell, "BOTTOM", 0, -2)
            cell.name:SetWidth(COLW - 4)
            cell.name:SetWordWrap(false)
            cell:HookScript("OnClick", function() C_Timer.After(0.15, RefreshSetup) end)
            setup.cells[#setup.cells + 1] = cell
        end
    end
    setup:SetSize(LABELW + #ELEMENTS * COLW + 8, 76 + #sets * (CELL + 24))
    setup:RegisterEvent("PLAYER_REGEN_DISABLED")
    setup:RegisterEvent("ACTIONBAR_SLOT_CHANGED")
    setup:SetScript("OnEvent", function(self, event)
        if event == "PLAYER_REGEN_DISABLED" then self:Hide() else RefreshSetup() end
    end)
    setup:SetScript("OnShow", RefreshSetup)
    setup:Hide()
end

OpenCallSetup = function(anchor)
    if InCombatLockdown() then
        ns.Print("Call totems can only be changed out of combat.")
        return
    end
    if not MC.Available() then
        ns.Print("this game version has no Call of the Elements totem sets.")
        return
    end
    if not setup then BuildSetup() end
    setup:ClearAllPoints()
    -- placed by coordinates, not anchored to the bar (keeps the two independent)
    local x, y = (anchor or bar):GetCenter()
    local s = (anchor or bar):GetEffectiveScale() / UIParent:GetEffectiveScale()
    if x and y then
        setup:SetPoint("BOTTOM", UIParent, "BOTTOMLEFT", x * s, y * s + 30)
    else
        setup:SetPoint("CENTER")
    end
    setup:Show()
end
ns.TotemCallSetup = function() OpenCallSetup(nil) end

---------------------------------------------------------------------------
-- /ecp totem debug: what each button would do, and why a click might do nothing
---------------------------------------------------------------------------
function ns.TotemBarDebug()
    local P = ns.Print
    P(string.format("totem bar: shown=%s  locked=%s  in combat=%s  cast on key down=%s",
        tostring(bar:IsVisible()), tostring(ns.db.locked), tostring(InCombatLockdown()),
        tostring(GetCVar and GetCVar("ActionButtonUseKeyDown"))))
    for _, b in ipairs(elemBtns) do
        local parts = {}
        for _, c in ipairs(CLICKS) do
            local t = b:GetAttribute(c.mod .. "type" .. c.btn)
            if t then
                parts[#parts + 1] = c.label .. "=" .. (t == "spell" and tostring(b:GetAttribute(c.mod .. "spell" .. c.btn)) or t)
            end
        end
        P(string.format("%s: mouse=%s  %s", b.element.label, tostring(b:IsMouseEnabled()),
            #parts > 0 and table.concat(parts, ", ") or "NO CLICKS SET"))
    end
    P("calls: available=" .. tostring(MC.Available()) .. "  known=" .. #MC.Calls())
    for _, c in ipairs(MC.Calls()) do
        local names = {}
        for _, e in ipairs(ELEMENTS) do
            local id = MC.Current(c.set, e.slot)
            names[#names + 1] = id and C_Spell.GetSpellName(id) or "-"
        end
        P("  " .. (C_Spell.GetSpellName(c.id) or c.id) .. ": " .. table.concat(names, ", "))
    end
    local f = GetMouseFoci and GetMouseFoci()[1] or (GetMouseFocus and GetMouseFocus())
    if f then P("under the mouse now: " .. tostring(f.GetName and f:GetName() or f)) end
end
