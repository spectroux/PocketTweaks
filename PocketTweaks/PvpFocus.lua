-- Focus an enemy player: the enemy player you fight becomes your focus, for 1v1s.
--
-- No addon may set the focus by itself: it is a protected action, done only by a click or a key. So two things:
--
--   * A line near the top, "Focus <name> (60 Rogue)", while an enemy player is your target and nothing hostile is
--     your focus. A click on it focuses them; so does a key bound under Key Bindings, AddOns ("Focus the enemy
--     player"). A soft sound plays the first time a player shows there, once in two minutes a player.
--   * A line for your attack macros, /click PocketTweaksPvpFocusAuto: the macro then focuses the enemy player
--     you attack as well, unless something hostile is your focus already. /pt pvpfocus macro <name> puts it into
--     a macro of yours, unmacro <name> takes it out.
--
-- What the game allows: the line shows and hides by the game's own macro conditions, in a fight too, and is
-- see-through for a mob. Whether the target is a player can only be told outside the secure code, so the macro
-- line is armed as you target an enemy player out of a fight; a target changed mid-fight keeps what was armed
-- before it.
--
--     /pt pvpfocus                    the state
--     /pt pvpfocus test               show the line for 6 seconds
--     /pt pvpfocus y -180             move it (offset from the top)
--     /pt pvpfocus sound on | off
--     /pt pvpfocus macro corruption immo     /pt pvpfocus unmacro corruption

local _, ns = ...

do
    local P = ns.Module("pvpfocus", "Focus an enemy player you target, by a click, a key or your attack macros")
    P.name = "Focus the enemy player"
    P.desc = "While an enemy player is your target and nothing hostile is your focus, a line near the top asks you to focus them: click it or press its key (Key Bindings, AddOns). Your attack macros can do it too: /pt pvpfocus macro <name> adds the line. In a fight the line takes no clicks, so use the key or the macro there; both go by your target as the fight began. Change focus as you like afterwards."

    local SHOW = "[@focus,harm,nodead] hide; [@target,harm,nodead] show; hide"
    local CHECK = "[@focus,harm,nodead] no; [@target,harm,nodead] yes; no"
    local LINE = "/click PocketTweaksPvpFocusAuto"
    local HEARD = 120
    local btn, auto, label, hint, header, Key
    local testing, heard = false, {}

    _G.BINDING_NAME_CLICK_PocketTweaksPvpFocus_LeftButton = "Focus the enemy player"

    local function Y() return tonumber(P.db.y) or -180 end      -- its two lines end at -214, clear of the reminders that start at -215

    -- an enemy player as target: their name, level and class, else nil
    local function Enemy()
        if not UnitExists("target") then return nil end
        local isP, foe = UnitIsPlayer("target"), UnitCanAttack("player", "target")
        if not (ns.plain(isP) and ns.plain(foe)) or not (isP and foe) then return nil end
        local name, level, class = UnitName("target"), UnitLevel("target"), UnitClass("target")
        if not ns.plain(name) or type(name) ~= "string" then name = "them" end
        local what = ns.plain(level) and ns.plain(class) and class and ((level and level > 0 and level or "??") .. " " .. class) or nil
        return name, what
    end

    local function Paint()
        if not btn then return end
        local name, what = Enemy()
        if testing then name, what = "Gankalot", "60 Rogue" end
        if not name or not P.on then btn:SetAlpha(0) return end
        label:SetText("Focus " .. name .. (what and (" (" .. what .. ")") or ""))
        Key()
        btn:SetAlpha(1)
        if P.db.sound ~= false and not testing and (not heard[name] or GetTime() - heard[name] > HEARD) then
            heard[name] = GetTime()
            if PlaySound and SOUNDKIT then pcall(PlaySound, SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or 856, "Master") end
        end
    end

    -- The line takes the mouse only out of a fight and only while it is for an enemy player (or the 6 second
    -- test). It shows by the game's own conditions for any hostile target, see-through for a mob, so a button that
    -- took clicks there would focus the mob under a click or a camera drag. In a fight the mouse is off: the key
    -- and the macro line do it then. Both act only while "armed", which is set out of a fight as an enemy player
    -- becomes the target, and never while the tweak is off.
    local mouse = false
    local function Arm()
        if not auto or InCombatLockdown() then return end
        local armed = (P.on and Enemy() ~= nil) and true or false
        auto:SetAttribute("armed", armed or nil)
        btn:SetAttribute("armed", armed or nil)
        mouse = armed or testing
        btn:EnableMouse(mouse)
    end

    local function Driver()
        if not btn or InCombatLockdown() then return end
        UnregisterStateDriver(btn, "visibility")
        if testing then btn:Show() elseif P.on then RegisterStateDriver(btn, "visibility", SHOW) else btn:Hide() end
    end

    local function Build()
        if btn or InCombatLockdown() then return end
        btn = CreateFrame("Button", "PocketTweaksPvpFocus", UIParent, "SecureActionButtonTemplate")
        btn:SetSize(340, 40)
        btn:SetPoint("TOP", UIParent, "TOP", 0, Y())
        btn:SetFrameStrata("HIGH")
        btn:RegisterForClicks("AnyUp", "AnyDown")
        btn:EnableMouse(false)
        btn:SetAttribute("type", "focus")
        btn:SetAttribute("unit", "target")
        label = btn:CreateFontString(nil, "OVERLAY")
        label:SetFont(STANDARD_TEXT_FONT, 20, "OUTLINE")
        label:SetPoint("TOP", btn, "TOP", 0, 0)
        label:SetTextColor(1, 0.35, 0.3)
        hint = btn:CreateFontString(nil, "OVERLAY")
        hint:SetFont(STANDARD_TEXT_FONT, 11, "OUTLINE")
        hint:SetPoint("TOP", label, "BOTTOM", 0, -3)
        hint:SetTextColor(0.85, 0.85, 0.85)
        hint:SetText("click to focus")
        btn:HookScript("OnShow", Paint)
        btn:SetAlpha(0)
        -- the macro's button: focuses the target only while armed and with nothing hostile as focus
        auto = CreateFrame("Button", "PocketTweaksPvpFocusAuto", UIParent, "SecureActionButtonTemplate")
        auto:RegisterForClicks("AnyUp", "AnyDown")
        auto:SetAttribute("type", "focus")
        auto:SetAttribute("unit", "target")
        header = CreateFrame("Frame", nil, UIParent, "SecureHandlerBaseTemplate")
        header:WrapScript(auto, "OnClick", ([[
            if not self:GetAttribute("armed") then return false end
            if SecureCmdOptionParse("%s") ~= "yes" then return false end
        ]]):format(CHECK))
        -- the line and its key: nothing for a target that was not an enemy player, nor with the tweak off
        header:WrapScript(btn, "OnClick", [[ if not self:GetAttribute("armed") then return false end ]])
        Driver()
    end

    Key = function()
        local k = GetBindingKey and GetBindingKey("CLICK PocketTweaksPvpFocus:LeftButton")
        if not hint then return end
        if mouse then hint:SetText(k and ("click or press " .. k .. " to focus") or "click to focus")
        else hint:SetText(k and ("press " .. k .. " to focus") or "click it after the fight, or set a key for it") end
    end

    -- the macros: the line after the first line (#showtooltip stays first), or taken out
    local function EditLine(name, add)
        if InCombatLockdown() then return "not in a fight" end
        local index = GetMacroIndexByName and GetMacroIndexByName(name)
        if type(index) ~= "number" or index < 1 then return "no macro called " .. name end
        local body = GetMacroBody(name) or ""
        local has = body:find(LINE, 1, true) ~= nil
        if add == has then return add and "has it already" or "did not have it" end
        local out
        if add then
            local first, rest = body:match("^([^\n]*)\n(.*)$")
            if first and first:find("^#show") then out = first .. "\n" .. LINE .. "\n" .. rest else out = LINE .. "\n" .. body end
            if #out > 255 then return "would be over 255 letters" end
        else
            out = body:gsub("\n?" .. LINE:gsub("%p", "%%%0"), "", 1):gsub("^\n", "")
        end
        EditMacro(index, nil, nil, out)
        return add and "added" or "taken out"
    end

    P._test = { Mouse = function() return mouse end }

    function P:Init()
        Build()
        local ev = CreateFrame("Frame")
        for _, e in ipairs({ "PLAYER_TARGET_CHANGED", "PLAYER_FOCUS_CHANGED", "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED", "PLAYER_ENTERING_WORLD", "UNIT_FACTION", "UPDATE_BINDINGS" }) do
            pcall(ev.RegisterEvent, ev, e)
        end
        ev:SetScript("OnEvent", function(_, e, unit)
            if e == "UNIT_FACTION" and unit ~= "target" then return end
            if e == "PLAYER_REGEN_DISABLED" then
                -- fires just before the combat lock: the line takes no clicks in a fight
                if btn then mouse = false; btn:EnableMouse(false); Paint() end
                return
            end
            if not btn then Build() end
            if e == "PLAYER_REGEN_ENABLED" or e == "PLAYER_ENTERING_WORLD" then Driver() end
            if e == "UPDATE_BINDINGS" or e == "PLAYER_ENTERING_WORLD" then Key() end
            Arm()
            Paint()
        end)
    end

    function P:Toggled() Driver(); Arm(); Paint() end

    function P:Status()
        local k = GetBindingKey and GetBindingKey("CLICK PocketTweaksPvpFocus:LeftButton")
        return ("line at %d from the top, key %s, sound %s"):format(Y(), k or "none", P.db.sound == false and "off" or "on")
    end

    function P.Move()
        if not btn or InCombatLockdown() then return false end
        btn:ClearAllPoints(); btn:SetPoint("TOP", UIParent, "TOP", 0, Y())
        return true
    end

    function P:Command(rest)
        local word, arg = (rest or ""):match("^(%S*)%s*(.-)$")
        word = word:lower()
        if word == "test" then
            if InCombatLockdown() then ns.say("not in a fight.") return end
            testing = true; Driver(); Arm(); Paint()
            C_Timer.After(6, function() testing = false; Driver(); Arm(); Paint() end)
        elseif word == "y" and tonumber(arg) then
            P.db.y = math.floor(tonumber(arg))
            ns.say(P.Move() and ("enemy focus line at " .. P.db.y .. " from the top.") or "saved: it moves after the fight.")
        elseif word == "sound" and (arg == "on" or arg == "off") then
            P.db.sound = arg == "on"
            ns.say("enemy focus line: sound " .. arg .. ".")
        elseif (word == "macro" or word == "unmacro") and arg ~= "" then
            for name in arg:gmatch("%S+") do ns.say(("macro %s: %s."):format(name, EditLine(name, word == "macro"))) end
        else
            ns.say("pvpfocus: " .. P:Status() .. ". /pt pvpfocus test | y -180 | sound on|off | macro <names> | unmacro <names>")
        end
    end

    P.options = {
        { type = "toggle", label = "Sound when an enemy player first shows", get = function() return P.db.sound ~= false end,
          set = function(on) P.db.sound = on and true or false end },
        { type = "slider", label = "Distance from the top of the screen", min = 20, max = 600, step = 5,
          get = function() return -Y() end, set = function(v) P.db.y = -v; P.Move() end },
        { type = "button", label = "Show it for 6 seconds", func = function() P:Command("test") end },
    }
end
