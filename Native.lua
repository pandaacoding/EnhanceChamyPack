-- Enhance Chamy Pack: buffs drawn by the game itself (WoW: Forever)
--
-- In combat Forever hides buff data from addons: an addon can't read whether a buff
-- is up or how many stacks it has. The game can still DRAW that data. An AuraContainer
-- (Blizzard_AuraContainer, the same tool ForeverAuras uses) watches a buff on the
-- player and gives us a button for it:
--  * anything we put on the button shows only while the buff is up
--  * button:SetApplicationBar(bar, { maxApplications = n }) fills our bar by stacks
--  * button:SetApplicationCount(fontString) shows the stack number
-- We never read any of it back; it's only drawn. Containers must be made out of combat.
--
-- Once combat starts the game LOCKS these frames: nothing about them (alpha, place,
-- size) can be changed until combat ends. So whether a watch shows in combat is decided
-- just before the lock, when the game announces combat (PLAYER_REGEN_DISABLED fires
-- before the lockdown starts): see N.ShowInCombat.

local ADDON_NAME, ns = ...

local N = {}
ns.Native = N

local loaded
local function Load()
    if loaded then return true end
    if not (C_AddOns and C_AddOns.IsAddOnLoaded and CreateFrame) then return false end
    if not C_AddOns.IsAddOnLoaded("Blizzard_AuraContainer") then
        if InCombatLockdown() then return false end
        pcall(C_AddOns.LoadAddOn, "Blizzard_AuraContainer")
    end
    loaded = C_AddOns.IsAddOnLoaded("Blizzard_AuraContainer") and CustomAuraContainerAuraProcessingPolicy ~= nil
    return loaded and true or false
end
N.Available = Load

-- Watch one buff on the player. build(button) runs when the game makes the slot's
-- button (maybe later, even in combat): put your textures / bars on the button there.
-- Returns a handle, or nil if this client can't do it (or we're in combat).
function N.Watch(owner, spellIDs, build)
    if InCombatLockdown() or not Load() then return nil end
    local include = {}
    for _, id in ipairs(spellIDs) do include[id] = true end
    local w = { owner = owner }
    local ok = pcall(function()
        local c = CreateFrame("AuraContainer", nil, owner, "CustomAuraContainerTemplate")
        w.container = c
        c:SetEnabled(false)
        -- never take the mouse: even when hidden (alpha 0) it would sit on top of our
        -- frames and catch the drag in Move frames (the proc icons couldn't be moved)
        pcall(c.EnableMouse, c, false)
        c:SetAllPoints(owner)
        c:SetFrameLevel(owner:GetFrameLevel() + 1)
        c:SetAuraProcessingPolicy(CustomAuraContainerAuraProcessingPolicy.None)
        c:AddAuraSlot("Slot", "HELPFUL", {
            candidateFilters = { includeSpellIDs = include },
            initializeFrame = function(button)
                w.button = button
                pcall(button.SetAllPoints, button, c)
                pcall(button.SetFrameLevel, button, c:GetFrameLevel())
                pcall(button.EnableMouse, button, false)
                -- hide the game's own art on the button: we draw our own on top
                local okR, regions = pcall(function() return { button:GetRegions() } end)
                if okR then for _, r in ipairs(regions) do pcall(r.SetAlpha, r, 0) end end
                local okC, kids = pcall(function() return { button:GetChildren() } end)
                if okC then for _, k in ipairs(kids) do pcall(k.SetAlpha, k, 0) pcall(k.EnableMouse, k, false) end end
                w.built = pcall(build, button, w)
            end,
        })
        c:SetUnit("player")
        c:SetAuraSlotFilterString("Slot", "HELPFUL")
        c:SetAuraSlotCandidateFilters("Slot", { includeSpellIDs = include })
        c:Show()
        c:SetEnabled(true)
    end)
    if not ok then return nil end
    return w
end

-- Change which spell IDs a watch looks for (out of combat)
function N.SetIDs(w, spellIDs)
    if not (w and w.container) or InCombatLockdown() then return false end
    local include = {}
    for _, id in ipairs(spellIDs) do include[id] = true end
    return pcall(w.container.SetAuraSlotCandidateFilters, w.container, "Slot", { includeSpellIDs = include })
end

-- Show or hide what a watch draws (the game keeps watching either way).
-- Out of combat only: in combat the frame is locked (use N.ShowInCombat for that).
function N.Show(w, on)
    if not (w and w.container) or InCombatLockdown() then return end
    pcall(w.container.SetAlpha, w.container, on and 1 or 0)
end

-- fn() is asked when combat is about to start: return true to show the watch during
-- the fight (fn may also place the watch's owner frame; it's not locked yet).
-- When combat ends every watch goes back to hidden; the owner's update decides again.
local combatWatches = {}
function N.ShowInCombat(w, fn)
    if w then combatWatches[w] = fn end
end
local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_REGEN_DISABLED")
ev:RegisterEvent("PLAYER_REGEN_ENABLED")
ev:SetScript("OnEvent", function(_, event)
    for w, fn in pairs(combatWatches) do
        local on = false
        if event == "PLAYER_REGEN_DISABLED" then
            local ok, r = pcall(fn, w)
            on = ok and r and true or false
        end
        if w.container then pcall(w.container.SetAlpha, w.container, on and 1 or 0) end
    end
end)

-- On a watch's button: a clip frame covering `target` once the buff has at least n
-- stacks (ForeverAuras' "at least" gate). The game fills an invisible bar n * width
-- wide that ends at target's right edge; the clip runs from (n - 1) widths in to the
-- fill's edge, so it is target-wide at n stacks and empty below.
-- Returns the clip (put your textures in it, anchored to target), or nil.
function N.AtLeast(button, target, n)
    if not button.SetApplicationBar then return nil end
    local gate = CreateFrame("StatusBar", nil, button)
    gate:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    gate:SetStatusBarColor(0, 0, 0, 0)
    gate:SetAlpha(0)
    if not pcall(button.SetApplicationBar, button, gate, { maxApplications = n }) then
        gate:Hide()
        return nil
    end
    local clip = CreateFrame("Frame", nil, button)
    if clip.SetClipsChildren then clip:SetClipsChildren(true) end
    -- The game locks the button's frames later, so everything is anchored once, here,
    -- and sizes follow our own frames: `lead` (ours, never locked) is (n - 1) target
    -- widths wide just left of the target, and the gate runs from it to the target's
    -- right edge. Resizing the target later only needs lead's width (N.PlaceGate).
    local lead
    if n > 1 then
        lead = CreateFrame("Frame", nil, target)
        lead:SetPoint("TOPRIGHT", target, "TOPLEFT")
        lead:SetPoint("BOTTOMRIGHT", target, "BOTTOMLEFT")
        lead:SetWidth(1)
    end
    gate:SetPoint("TOPLEFT", lead or target, "TOPLEFT")
    gate:SetPoint("BOTTOMRIGHT", target, "BOTTOMRIGHT")
    clip:SetPoint("TOPLEFT", target, "TOPLEFT")
    clip:SetPoint("BOTTOMRIGHT", gate:GetStatusBarTexture(), "BOTTOMRIGHT")
    clip.gate, clip.lead, clip.leadN, clip.target = gate, lead, n - 1, target
    N.PlaceGate(clip)
    return clip
end

-- After the target changed size: only our own lead frame changes (works any time)
function N.PlaceGate(clip)
    if not (clip and clip.lead) then return end
    local k = clip.target:GetWidth()
    if k and k > 0 then clip.lead:SetWidth(clip.leadN * k) end
end
