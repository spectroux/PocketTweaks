-- Empty minimap button: keeps the game's expansion button out of sight where it opens nothing.
--
-- The game has a button of its own on the minimap for an expansion's summary page (the garrison report,
-- covenant renown and the like). WoW Forever has no such page, yet the client now and then shows the
-- button anyway: it opens nothing, and its tooltip is an error, because the button has no name to show
-- (Minimap.lua, SetTooltip). EllesmereUI leaves the button to the game on Forever.
--
-- While this tweak is on, a button with no name is made invisible and stops taking the mouse. The game
-- may show it again as often as it likes: it stays out of sight. A button that does have a name (retail,
-- or Forever one day) has a page behind it and is left alone, and so is one this tweak hid once its name
-- arrives. Switch the tweak off and the button is as the game left it.
--
--     /pt landing              the state
--     /pt landing on | off

local ADDON, ns = ...
local M = ns.Module("landing", "Hide the minimap's expansion button where it opens nothing")

local hidden, hooked, waiting = false, false, false

local function Button()
    local b = _G.ExpansionLandingPageMinimapButton
    return type(b) == "table" and b or nil
end

-- The game names the button when there is a page for it to open. No name, no page.
local function Nameless(b)
    local t = b.title
    return not (ns.plain(t) and type(t) == "string" and t ~= "")
end

local function Apply()
    local b = Button()
    if not b then return end
    local want = M.on and Nameless(b)
    if not want and not hidden then return end            -- nothing to hide and nothing of ours to undo
    if InCombatLockdown() and b.IsProtected and b:IsProtected() then waiting = true return end
    waiting = false
    if want then
        b:SetAlpha(0)
        b:EnableMouse(false)
        hidden = true
    elseif hidden then
        b:SetAlpha(1)
        b:EnableMouse(true)
        hidden = false
    end
end

function M:Init()
    local ev = CreateFrame("Frame")
    ev:RegisterEvent("PLAYER_ENTERING_WORLD")
    ev:RegisterEvent("PLAYER_REGEN_ENABLED")
    ev:SetScript("OnEvent", function(_, event)
        if event == "PLAYER_REGEN_ENABLED" then
            if waiting then Apply() end
            return
        end
        local b = Button()
        if b and not hooked then                          -- the game shows it from its own refresh, after ours
            hooked = true
            hooksecurefunc(b, "Show", Apply)
            hooksecurefunc(b, "SetShown", Apply)
        end
        Apply()
        C_Timer.After(1, Apply)
    end)
    Apply()
end

function M:Toggled()
    Apply()
end

function M:Status()
    local b = Button()
    if not b then return "this client has no such button" end
    if waiting then return "waits for the fight to end" end
    if hidden then return "hidden: the button has no page behind it here" end
    if M.on and not Nameless(b) then return "left alone: the button has a page here" end
end

function M:Command()
    ns.say("landing: " .. (M.on and "on" or "off") .. ". " .. (M:Status() or "the button is as the game has it") .. ". /pt landing on | off")
end

M.name = "Hide the dead minimap button"
M.group = "world"
M.desc = "The game's own expansion button on the minimap opens nothing on WoW Forever, and hovering it gives a Lua error. This keeps it invisible and unclickable while it has no page behind it. Where it does have one, it is left alone."
