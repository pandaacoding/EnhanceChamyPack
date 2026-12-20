-- Enhance Chamy Pack: Windfury proc sound + "WINDFURY!" flash
-- On WoW: Forever the combat log isn't available to addons, so procs are spotted from
-- the game's own spell events: the Windfury proc spell "succeeds" for the player, and
-- the proc also shows up as a cooldown update.

local ADDON_NAME, ns = ...

local D = ns.DEFAULTS
D.wfEnabled = true
D.wfWeapon  = false    -- Windfury Weapon procs
D.wfTotem   = false    -- Windfury Totem procs
D.wfSound   = "none"
D.wfText    = true     -- flash "WINDFURY!" in the alert area

-- Proc spells (not the casts that put Windfury on your weapon or drop the totem)
local PROC = {
    [439440] = "weapon", [8233] = "weapon", [8236] = "weapon", [10484] = "weapon", [16361] = "weapon",
    [8516] = "totem", [10608] = "totem", [10610] = "totem",
}
local TOTEM_PROC_CATEGORY = 2619

local last = { weapon = 0, totem = 0 }

local function Proc(kind)
    -- the same proc can arrive through both events: count it once
    local now = GetTime()
    if now - last[kind] < 0.25 then return end
    last[kind] = now
    local db = ns.db
    if not db or not db.wfEnabled or not ns.SpecUses("wf") then return end
    if kind == "weapon" and not db.wfWeapon then return end
    if kind == "totem" and not db.wfTotem then return end
    ns.PlaySetting(db, "wfSound")
    if db.wfText and ns.Flash then ns.Flash("WINDFURY!", 1.2) end
end
ns.TestWindfury = function() last.weapon = 0 Proc("weapon") end

local f = CreateFrame("Frame")
pcall(f.RegisterUnitEvent, f, "UNIT_SPELLCAST_SUCCEEDED", "player")
pcall(f.RegisterEvent, f, "SPELL_UPDATE_COOLDOWN")

f:SetScript("OnEvent", function(_, event, ...)
    if event == "UNIT_SPELLCAST_SUCCEEDED" then
        local unit, _, spellID = ...
        if ns.IsSecret(unit) or ns.IsSecret(spellID) or unit ~= "player" then return end
        local kind = PROC[spellID]
        if kind then Proc(kind) end
    elseif event == "SPELL_UPDATE_COOLDOWN" then
        local spellID, baseSpellID, category, recovery, itemID = ...
        for _, v in ipairs({ spellID, baseSpellID, category, recovery, itemID }) do
            if ns.IsSecret(v) then return end
        end
        if spellID == nil or baseSpellID ~= nil or itemID ~= nil or recovery ~= 0 then return end
        if spellID == 439440 and category == 0 then
            Proc("weapon")
        elseif PROC[spellID] == "totem" and category == TOTEM_PROC_CATEGORY then
            Proc("totem")
        end
    end
end)
