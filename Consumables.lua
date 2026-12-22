-- Enhance Chamy Pack: consumables
-- A row of icons (Settings > Cooldowns > Consumables; move it with Move frames):
--   * Potion: every potion shares one 2 min cooldown, started when you drink one
--   * Rune: Demonic Rune / Dark Rune share their own 2 min cooldown
--   * Buffs you keep up (Well Fed, plus any buff name you add): time left, red when
--     missing
--   * Weapon oil (Wizard Oil, Mana Oil, Shadow Oil...): time left, red when missing
-- Items are found in your bags by name / item type, not from a fixed list of item IDs.
-- For every spec (Enhancement, Elemental, Restoration).

local ADDON_NAME, ns = ...

local D = ns.DEFAULTS
-- a column left of the swing timer / cooldowns, same icon size and opacity to start with (its own size setting)
D.consPoint = { "CENTER", "CENTER", -100.2, -263 }
D.look.cons = { vis = "always", scale = 1, alpha = 0.6 }
D.consPotion = true
D.consRune = true
D.consOil = false
D.consSize = 32
D.consLayout = "column"       -- "row", "column", or "free" (drag each icon anywhere in Move frames)
D.consGap = 1
D.consPos = {}             -- free layout: [icon key] = { x, y } of the icon's center from the group's center
D.consIcons = {}           -- icons seen before (buffs, items), so a missing one still shows its own icon
D.consHideActive = false   -- hide buffs and oil while they're up (show only when missing)
D.consSound = "none"       -- potion / rune ready again
D.consLast = {}            -- [kind] = item ID you used last (that one's icon is shown)
-- consBuffs (the buffs to keep up) has no default here: a default list would come back
-- after you remove a name from it. Until you change it, DEFAULT_BUFFS is used.
local DEFAULT_BUFFS = { "Well Fed" }

local IsSecret = ns.IsSecret
local LENGTH = { potion = 120, rune = 120 }   -- shared cooldowns, in seconds
local OIL_MIN = 30                            -- weapon oils last 30 min
local UNKNOWN = 134400
local RUNES = { ["Demonic Rune"] = true, ["Dark Rune"] = true }
-- Icons for things you haven't had yet: the item's / buff's own icon from the game's
-- data (nothing is listed if the game doesn't know it). Once seen, the real one is kept.
local FALLBACK_ITEM = { potion = 13444, rune = 12662, oil = 20748 }   -- Major Mana Potion, Demonic Rune, Brilliant Mana Oil
local FALLBACK_BUFF = { ["Well Fed"] = "Interface\\Icons\\Spell_Misc_Food" }

function ns.ConsBuffs()
    local db = ns.db
    return db and db.consBuffs or DEFAULT_BUFFS
end
-- the list to change: your own copy from now on
function ns.ConsBuffsEdit()
    local db = ns.db
    if not db.consBuffs then
        db.consBuffs = {}
        for i, n in ipairs(DEFAULT_BUFFS) do db.consBuffs[i] = n end
    end
    return db.consBuffs
end

---------------------------------------------------------------------------
-- Your bags: potions, runes and oils you carry
---------------------------------------------------------------------------
local Container = C_Container or {}
local NumSlots = Container.GetContainerNumSlots or GetContainerNumSlots
local SlotItem = Container.GetContainerItemID or GetContainerItemID
local ItemCooldown = Container.GetItemCooldown or GetItemCooldown

local function ItemName(id)
    local n
    if C_Item and C_Item.GetItemNameByID then n = C_Item.GetItemNameByID(id) end
    if not n and GetItemInfo then n = GetItemInfo(id) end
    if n and IsSecret(n) then n = nil end
    return n
end

local function ItemIcon(id)
    if not id then return nil end
    local ok, t
    if C_Item and C_Item.GetItemIconByID then ok, t = pcall(C_Item.GetItemIconByID, id) end
    if not (ok and t) and GetItemIcon then ok, t = pcall(GetItemIcon, id) end
    if ok and t and not IsSecret(t) then return t end
    return nil
end

local function UseSpell(id)
    local name, spellID
    if C_Item and C_Item.GetItemSpell then name, spellID = C_Item.GetItemSpell(id)
    elseif GetItemSpell then name, spellID = GetItemSpell(id) end
    if IsSecret(name) then name = nil end
    if IsSecret(spellID) then spellID = nil end
    return name, spellID
end

local function Count(id)
    local f = (C_Item and C_Item.GetItemCount) or GetItemCount
    local ok, n = pcall(f, id)
    if ok and type(n) == "number" and not IsSecret(n) then return n end
    return 0
end

-- What kind of consumable an item is (nil = none of ours)
local function Kind(id, name)
    if RUNES[name] then return "rune" end
    local info = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    local classID, subID
    if info then classID, subID = select(6, info(id)) end
    if (classID == 0 and subID == 1) or name:find("Potion") then return "potion" end
    if name:find(" Oil$") then return "oil" end
    return nil
end

local bag = { potion = {}, rune = {}, oil = {} }   -- [kind] = { [itemID] = { name, icon, count } }
local useSpells = {}       -- [use spell ID] = kind (kept after the last one is used up)
local useNames = {}        -- [use spell name] = kind
local itemKind = {}        -- [itemID] = kind
local missingInfo = false

local function ScanBags()
    for _, t in pairs(bag) do wipe(t) end
    missingInfo = false
    if not (NumSlots and SlotItem) then return end
    for b = 0, (NUM_BAG_SLOTS or 4) do
        local okN, n = pcall(NumSlots, b)
        for s = 1, (okN and tonumber(n)) or 0 do
            local okI, id = pcall(SlotItem, b, s)
            if okI and id and not IsSecret(id) then
                local name = ItemName(id)
                if not name then
                    missingInfo = true
                elseif not bag.potion[id] and not bag.rune[id] and not bag.oil[id] then
                    local kind = Kind(id, name)
                    local useName, useId = UseSpell(id)
                    -- only items with a Use: effect (Blackmouth Oil is a reagent)
                    if kind and (useName or useId) then
                        local icon = ItemIcon(id)
                        bag[kind][id] = { name = name, icon = icon or UNKNOWN, count = Count(id) }
                        if icon and not ns.db.consIcons["item:" .. kind] then ns.db.consIcons["item:" .. kind] = icon end
                        itemKind[id] = kind
                        if useId then useSpells[useId] = kind end
                        if useName then useNames[useName] = kind end
                    end
                end
            end
        end
    end
end

local function Total(kind)
    local n = 0
    for _, e in pairs(bag[kind]) do n = n + e.count end
    return n
end

-- The item shown for a kind: the one you used last if you still have it, else (potions)
-- a mana potion, else the one you have most of
local function Pick(kind)
    local db = ns.db
    local last = db.consLast[kind]
    if last and bag[kind][last] then return last, bag[kind][last] end
    local bestId, best
    for id, e in pairs(bag[kind]) do
        local better = not best
            or (kind == "potion" and e.name:find("Mana") and not best.name:find("Mana"))
            or (e.count > best.count and not (kind == "potion" and best.name:find("Mana") and not e.name:find("Mana")))
        if better then bestId, best = id, e end
    end
    return bestId, best
end

---------------------------------------------------------------------------
-- Cooldowns: started when you use one; the game's item cooldown when it can be read
---------------------------------------------------------------------------
local readyAt = {}          -- [kind] = GetTime() it's ready again
local oilUntil = 0          -- weapon oil put on by you (from the cast), until
local lastTotal = {}

local function Used(kind, itemID)
    local db = ns.db
    if kind == "oil" then
        oilUntil = GetTime() + OIL_MIN * 60
    else
        readyAt[kind] = GetTime() + LENGTH[kind]
    end
    if itemID then db.consLast[kind] = itemID end
end

-- Out of combat (and whenever the game lets us read it): the real cooldown
local function SyncCooldown(kind)
    if not ItemCooldown then return end
    local id = ns.db.consLast[kind] or Pick(kind)
    if not id then return end
    local ok, start, duration = pcall(ItemCooldown, id)
    if not ok or IsSecret(start) or IsSecret(duration) or type(duration) ~= "number" then return end
    if duration > 1.5 then
        readyAt[kind] = start + duration
    elseif duration == 0 and readyAt[kind] and InCombatLockdown() == false then
        readyAt[kind] = nil
    end
end

---------------------------------------------------------------------------
-- Buffs and weapon oil
---------------------------------------------------------------------------
local buffSeen = {}         -- [name] = { exp = expirationTime or 0, icon } or false (not on you)

local function ReadBuffs()
    if ns.AurasRestricted and ns.AurasRestricted() then return end
    if not (C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName) then return end
    for _, name in ipairs(ns.ConsBuffs()) do
        local ok, a = pcall(C_UnitAuras.GetAuraDataBySpellName, "player", name, "HELPFUL")
        if ok and not IsSecret(a) then
            if a then
                local exp, icon = a.expirationTime, a.icon
                if not IsSecret(exp) then
                    buffSeen[name] = { exp = exp or 0, icon = (not IsSecret(icon)) and icon or nil }
                    if buffSeen[name].icon then ns.db.consIcons[name] = icon end
                end
            else
                buffSeen[name] = false
            end
        end
    end
end

-- "Brilliant Wizard Oil (29 min)" on a weapon's tooltip
local oilSeen = nil         -- { exp, name } from the tooltip, false = none, nil = can't tell
local UNIT_SEC = { sec = 1, min = 60, hour = 3600, hr = 3600, hrs = 3600 }
local function ReadOil()
    if not ns.GearTooltipLines then return end
    local found, readable = false, false
    for _, slot in ipairs({ 16, 17 }) do
        if GetInventoryItemID("player", slot) then
            local ok, lines = pcall(ns.GearTooltipLines, slot)
            if ok and type(lines) == "table" and #lines > 0 then
                readable = true
                for _, t in ipairs(lines) do
                    local name, n, unit = t:match("^(.-Oil)%s*%((%d+)%s*(%a+)%)")
                    if name and UNIT_SEC[unit] then
                        local exp = GetTime() + tonumber(n) * UNIT_SEC[unit]
                        if not found or exp > found.exp then found = { exp = exp, name = name } end
                    end
                end
            end
        end
    end
    if readable then oilSeen = found end
end

---------------------------------------------------------------------------
-- The icons
---------------------------------------------------------------------------
local frame = CreateFrame("Frame", "EnhanceChamyPackConsumables", UIParent)
frame:SetSize(160, 34)
frame:SetFrameStrata("MEDIUM")
ns.MakeMovable(frame, "consPoint", "Consumables", "cons")

local icons = {}

-- Free layout: drop an icon where it is (Shift+drag, or any other layout, moves the row)
local function DropIcon(b)
    local bx, by = b:GetCenter()
    local fx, fy = frame:GetCenter()
    if bx and fx and b.key then ns.db.consPos[b.key] = { bx - fx, by - fy } end
end

local function Icon(i)
    if icons[i] then return icons[i] end
    local b = CreateFrame("Frame", nil, frame)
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
    local top = CreateFrame("Frame", nil, b)
    top:SetAllPoints()
    top:SetFrameLevel(b.cooldown:GetFrameLevel() + 2)
    b.timer = top:CreateFontString(nil, "OVERLAY")
    b.timer:SetPoint("CENTER")
    b.count = top:CreateFontString(nil, "OVERLAY")
    b.count:SetPoint("BOTTOMRIGHT", -1, 2)
    b:EnableMouse(false)
    b:SetMovable(true)
    b:SetClampedToScreen(true)
    b:RegisterForDrag("LeftButton")
    b:SetScript("OnDragStart", function(self)
        local db = ns.db
        if not db or db.locked then return end
        if db.consLayout == "free" and not IsShiftKeyDown() then
            self.dragging = true
            self:StartMoving()
        else
            frame:GetScript("OnDragStart")(frame)
        end
    end)
    b:SetScript("OnDragStop", function(self)
        local db = ns.db
        if not db or db.locked then return end
        if self.dragging then
            self:StopMovingOrSizing()
            self.dragging = nil
            DropIcon(self)
        else
            frame:GetScript("OnDragStop")(frame)
        end
    end)
    b:SetScript("OnEnter", function(self)
        if not self.tip then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(self.tip)
        if self.tip2 then GameTooltip:AddLine(self.tip2, 0.7, 0.7, 0.7) end
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    icons[i] = b
    return b
end

-- state: "ready" / "up" (full color; "up" shows the time left), "cd" (grey + countdown),
-- "missing" (grey, no time: the buff isn't on you / none in your bags)
local function Paint(b, state, left)
    local grey = state == "cd" or state == "missing"
    b.icon:SetDesaturated(grey)
    if grey then b.icon:SetVertexColor(0.55, 0.55, 0.55) else b.icon:SetVertexColor(1, 1, 1) end
    b.timer:SetTextColor(1, 1, 1)
    b.timer:SetText((state == "cd" or state == "up") and left and left > 0 and ns.FormatTime(left) or "")
    if state == "cd" and b.cdUntil then
        pcall(b.cooldown.SetCooldown, b.cooldown, b.cdUntil - b.cdLen, b.cdLen)
    else
        b.cooldown:SetCooldown(0, 0)
    end
end

local function ItemKindIcon(kind, e)
    local db = ns.db
    return (e and e.icon) or db.consIcons["item:" .. kind]
        or (db.consLast[kind] and ItemIcon(db.consLast[kind])) or ItemIcon(FALLBACK_ITEM[kind])
end

local wasOnCD = {}
local function Update()
    local db = ns.db
    if not db then return end
    if not ns.Allowed("cons") then frame:Hide() return end
    local now = GetTime()
    local showAll = ns.testMode or not db.locked
    local size = db.consSize or 32
    local list = {}

    -- potion and rune: always shown when switched on (grey with "0" when you have none)
    for _, kind in ipairs({ "potion", "rune" }) do
        if db[kind == "potion" and "consPotion" or "consRune"] then
            local id, e = Pick(kind)
            local at = readyAt[kind]
            if at and now >= at then
                readyAt[kind] = nil
                if wasOnCD[kind] and not ns.testMode then ns.PlaySetting(db, "consSound") end
                at = nil
            end
            wasOnCD[kind] = at and true or nil
            local have = Total(kind)
            local state = at and "cd" or (have > 0 and "ready" or "missing")
            local left = at and at - now
            if ns.testMode then state, left = (kind == "potion") and "cd" or "ready", (kind == "potion") and 75 or nil end
            list[#list + 1] = { key = kind, icon = ItemKindIcon(kind, e) or UNKNOWN, state = state, left = left,
                count = have, cdLen = LENGTH[kind],
                tip = kind == "potion" and ("Potion: " .. (e and e.name or "none in your bags")) or ("Rune: " .. (e and e.name or "none in your bags")),
                tip2 = kind == "potion" and "Every potion shares this 2 min cooldown" or "Demonic Rune and Dark Rune share this cooldown" }
        end
    end

    -- buffs
    for i, name in ipairs(ns.ConsBuffs()) do
        local s = buffSeen[name]
        local up = s and (s.exp == 0 or s.exp > now)
        local left = up and s.exp > 0 and s.exp - now or nil
        if ns.testMode then up, left = i % 2 == 1, i % 2 == 1 and 1500 or nil end
        if not (up and db.consHideActive) or showAll then
            local icon = (s and s.icon) or db.consIcons[name]
            if not icon and C_Spell and C_Spell.GetSpellInfo then
                local ok, info = pcall(C_Spell.GetSpellInfo, name)
                if ok and type(info) == "table" and not IsSecret(info.iconID) then icon = info.iconID end
            end
            list[#list + 1] = { key = "buff:" .. name, icon = icon or FALLBACK_BUFF[name] or UNKNOWN,
                state = up and "up" or "missing", left = left, tip = name, tip2 = up and "Up" or "Missing" }
        end
    end

    -- weapon oil: the weapon's tooltip when it shows one, else the oil you put on
    if db.consOil then
        local exp = oilSeen and oilSeen.exp or (oilUntil > now and oilUntil) or nil
        local up = exp and exp > now
        if ns.testMode then up, exp = true, now + 720 end
        if not (up and db.consHideActive) or showAll then
            local id, e = Pick("oil")
            list[#list + 1] = { key = "oil", icon = ItemKindIcon("oil", e) or UNKNOWN, state = up and "up" or "missing",
                left = up and exp - now or nil, count = Total("oil"),
                tip = "Weapon oil: " .. (oilSeen and oilSeen.name or (e and e.name) or "none"),
                tip2 = up and "On your weapon" or "Not on your weapon" }
        end
    end

    -- Layout: a centered row, a centered column, or each icon where you dropped it
    local gap, n = db.consGap or 1, #list
    local step = size + gap
    local total = math.max(size, n * step - gap)
    local layout = db.consLayout or "row"
    if layout == "column" then frame:SetSize(size, total) else frame:SetSize(total, size) end
    for i, it in ipairs(list) do
        local b = Icon(i)
        b.key = it.key
        b:SetSize(size, size)
        b.timer:SetFont(STANDARD_TEXT_FONT, math.floor(size * 0.42), "OUTLINE")
        b.count:SetFont(STANDARD_TEXT_FONT, math.floor(size * 0.32), "OUTLINE")
        if not b.dragging then
            local x, y
            if layout == "column" then
                x, y = 0, total / 2 - size / 2 - (i - 1) * step
            else
                x, y = -total / 2 + size / 2 + (i - 1) * step, 0
                if layout == "free" then
                    local p = db.consPos[it.key]
                    if p then x, y = p[1], p[2] end
                end
            end
            b:ClearAllPoints()
            b:SetPoint("CENTER", frame, "CENTER", x, y)
        end
        b.icon:SetTexture(it.icon)
        b.cdLen = it.cdLen
        b.cdUntil = it.state == "cd" and it.left and now + it.left or nil
        Paint(b, it.state, it.left)
        b.count:SetText(it.count and tostring(it.count) or "")
        b.tip, b.tip2 = it.tip, it.tip2
        b:EnableMouse(not db.locked)   -- Move frames: drag the group (free layout: each icon)
        b:Show()
    end
    for i = n + 1, #icons do icons[i]:Hide() end
    frame:SetShown(n > 0 or showAll)
end
ns.ConsRefresh = function() pcall(Update) end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local bagsDirty = true
local ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_LOGIN", "BAG_UPDATE_DELAYED", "GET_ITEM_INFO_RECEIVED", "PLAYER_REGEN_ENABLED",
                     "PLAYER_EQUIPMENT_CHANGED" }) do
    pcall(ev.RegisterEvent, ev, e)
end
pcall(ev.RegisterUnitEvent, ev, "UNIT_SPELLCAST_SUCCEEDED", "player")
pcall(ev.RegisterUnitEvent, ev, "UNIT_AURA", "player")
pcall(ev.RegisterUnitEvent, ev, "UNIT_INVENTORY_CHANGED", "player")

local function Rescan()
    -- a potion / rune gone from your bags in combat = you used one (in case the cast
    -- itself can't be read)
    ScanBags()
    bagsDirty = missingInfo
    for _, kind in ipairs({ "potion", "rune" }) do
        if lastTotal[kind] and Total(kind) < lastTotal[kind] and InCombatLockdown()
            and not (readyAt[kind] and readyAt[kind] > GetTime()) then
            Used(kind)
        end
        lastTotal[kind] = Total(kind)
        SyncCooldown(kind)
    end
end

local auraAt, oilAt = 0, 0
ev:SetScript("OnEvent", function(_, event, unit, castGUID, spellID)
    if not ns.db then return end
    if event == "UNIT_SPELLCAST_SUCCEEDED" then
        if not spellID or IsSecret(spellID) then return end
        local kind = useSpells[spellID]
        if not kind and C_Spell and C_Spell.GetSpellName then
            local ok, n = pcall(C_Spell.GetSpellName, spellID)
            if ok and n and not IsSecret(n) then kind = useNames[n] end
        end
        if kind then
            -- which item: the one of that kind whose use spell this is
            local itemID
            for id, e in pairs(bag[kind]) do
                local _, sid = UseSpell(id)
                if sid == spellID then itemID = id end
            end
            Used(kind, itemID)
            if kind == "oil" then C_Timer.After(1, ReadOil) end
        end
    elseif event == "UNIT_AURA" then
        auraAt = 0
    elseif event == "UNIT_INVENTORY_CHANGED" or event == "PLAYER_EQUIPMENT_CHANGED" then
        oilAt = 0
    else
        if event == "PLAYER_LOGIN" then C_Timer.After(3, function() bagsDirty = true end) end
        bagsDirty = true
    end
end)

local tick = 0
ev:SetScript("OnUpdate", function(_, elapsed)
    if not ns.db then return end
    tick = tick + elapsed
    if tick < 0.1 then return end
    tick = 0
    local now = GetTime()
    if bagsDirty then pcall(Rescan) end
    if now > auraAt then auraAt = now + 1 pcall(ReadBuffs) end
    if now > oilAt then oilAt = now + 5 pcall(ReadOil) end
    pcall(Update)
end)

ns.OnProfileChanged(function()
    wipe(buffSeen)
    bagsDirty = true
end)
