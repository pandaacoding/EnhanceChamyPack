-- Enhance Chamy Pack: what your gear can proc
-- Reads the tooltips of everything you wear (Chance on hit, proc Equip effects, Use
-- effects, weapon enchants). Settings > Procs / On-Use > All lists the buffs found here.
-- (Fight stats moved to their own addon, Enhance Chamy Stats, which has its own copy.)

local ADDON_NAME, ns = ...

local IsSecret = ns.IsSecret

local function ItemName(id)
    if not id then return nil end
    local n
    if C_Item and C_Item.GetItemNameByID then n = C_Item.GetItemNameByID(id) end
    if not n and GetItemInfo then n = GetItemInfo(id) end
    return n or ("item " .. id)
end

-- What a known effect shows up as: buff = a buff we can time; spell = the spell its
-- damage / cast appears under; note = why it can't be seen. Keyed by item or enchant name.
local KNOWN = {
    ["Darkmoon Card: Maelstrom"] = { spell = "Lightning Strike" },
    ["Crusader"]                 = { buff = "Holy Strength" },
    ["Fiery Weapon"]             = { spell = "Fiery Weapon" },
    ["Lifestealing"]             = { spell = "Life Steal" },
    ["Icy Chill"]                = { spell = "Icy Chill" },
    ["Badge of the Swarmguard"]  = { buff = "Insight of the Qiraji" },
    ["Empyrean Demolisher"]      = { buff = "Haste" },
    ["Felstriker"]               = { buff = "Felstriker" },
    ["Deathbringer"]             = { spell = "Shadow Bolt" },
    ["Thunderfury, Blessed Blade of the Windseeker"] = { spell = "Thunderfury" },
    ["Hand of Justice"]          = { note = "extra attacks count as normal melee" },
    ["Ironfoe"]                  = { note = "extra attacks count as normal melee" },
    ["Thrash Blade"]             = { note = "extra attacks count as normal melee" },
    ["Flurry Axe"]               = { note = "extra attacks count as normal melee" },
}
local GEAR_SLOTS = { 1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18 }

local gear = {}                         -- found effects: { item, slot, kind, text, buff, spell, use, avg, note }

local function TooltipLines(slot)
    local lines = {}
    if C_TooltipInfo and C_TooltipInfo.GetInventoryItem then
        local ok, data = pcall(C_TooltipInfo.GetInventoryItem, "player", slot)
        if ok and data and data.lines then
            for _, l in ipairs(data.lines) do
                local t = l.leftText
                if t and not IsSecret(t) then lines[#lines + 1] = t end
            end
            return lines
        end
    end
    -- older clients: read a hidden tooltip
    local tip = _G.EnhanceChamyPackGearTip
        or CreateFrame("GameTooltip", "EnhanceChamyPackGearTip", nil, "GameTooltipTemplate")
    tip:SetOwner(WorldFrame, "ANCHOR_NONE")
    tip:ClearLines()
    pcall(tip.SetInventoryItem, tip, "player", slot)
    for i = 1, tip:NumLines() do
        local fs = _G["EnhanceChamyPackGearTipTextLeft" .. i]
        local t = fs and fs:GetText()
        if t and not IsSecret(t) then lines[#lines + 1] = t end
    end
    tip:Hide()
    return lines
end

-- "dealing 200 to 300 Nature damage" -> 250; "deals 40 Fire damage" -> 40
local function AvgFromText(text)
    local lo, hi = text:match("(%d+) to (%d+)")
    if lo then return (tonumber(lo) + tonumber(hi)) / 2 end
    local n = text:match("(%d+) %a+ damage")
    return n and tonumber(n) or nil
end

-- Equip lines that are procs, not plain stats ("Improves your chance to get a critical strike")
local function IsProcText(text)
    local l = text:lower()
    if l:find("chance on hit") or l:find("chance on melee") or l:find("chance on spell") then return true end
    if not l:find("chance") then return false end
    if l:find("improves your chance") or l:find("increases your chance") then return false end
    return l:find("when you") or l:find("on hit") or l:find(" for %d+ sec") or l:find("grants") or l:find("deal")
end

local missing = false   -- an item's data wasn't loaded yet; scan again later
local function ScanGear()
    if InCombatLockdown() then return false end
    local found = {}
    missing = false
    for _, slot in ipairs(GEAR_SLOTS) do
        local id = GetInventoryItemID("player", slot)
        if id then
            local item = ItemName(id)
            if item:find("^item ") then missing = true end
            local lines = TooltipLines(slot)
            if #lines == 0 then missing = true end
            for _, text in ipairs(lines) do
                local enchant = text:match("^Enchanted: (.+)")
                if enchant and KNOWN[enchant] and (slot == 16 or slot == 17) then
                    local k = KNOWN[enchant]
                    found[#found + 1] = { item = enchant, slot = slot, kind = "enchant", text = text,
                                          buff = k.buff, spell = k.spell, note = k.note }
                elseif text:find("^Use:") then
                    -- the game gives the use effect's name and spell ID; the ID matters for
                    -- common buff names like "Haste" (Manual Crowd Pummeler), which many
                    -- spells share, and in combat, where buffs can't be looked up by name
                    local use, useId
                    if C_Item and C_Item.GetItemSpell then use, useId = C_Item.GetItemSpell(id)
                    elseif GetItemSpell then use, useId = GetItemSpell(id) end
                    if use and IsSecret(use) then use = nil end
                    if IsSecret(useId) or type(useId) ~= "number" then useId = nil end
                    local k = KNOWN[item] or {}
                    found[#found + 1] = { item = item, slot = slot, kind = "use", text = text,
                                          use = use, buff = k.buff or use, spell = k.spell,
                                          buffId = (not k.buff or k.buff == use) and useId or nil }
                elseif text:find("^Chance on hit:") or (text:find("^Equip:") and IsProcText(text)) then
                    local k = KNOWN[item] or {}
                    found[#found + 1] = { item = item, slot = slot, kind = "proc", text = text,
                                          buff = k.buff, spell = k.spell, note = k.note,
                                          avg = k.spell and AvgFromText(text) or nil }
                end
            end
        end
    end
    gear = found
    return true
end

-- Scan now (out of combat) and return the list; scans again a little later if an
-- item's data wasn't loaded yet
ns.GearScan = function()
    ScanGear()
    if missing then C_Timer.After(3, function() if not InCombatLockdown() then ScanGear() end end) end
    return gear
end
ns.GearList = function() return gear end
ns.GearTooltipLines = TooltipLines   -- Consumables.lua reads weapon oils from these
