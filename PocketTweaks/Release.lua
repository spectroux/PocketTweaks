-- Release at once when you die in a battleground.
--
-- A short moment after you die inside a battleground, your spirit is released for you, so you are
-- at the graveyard in time for the next resurrection. It leaves you alone when:
--     you can bring yourself back (a soulstone, Reincarnation),
--     you are holding Shift as the moment passes,
--     you are anywhere else: the open world, dungeons, raids and arenas are never touched.
--
-- Forever refuses some calls to addons that retail allows. If it refuses this one, the state line
-- says so and the tweak stops trying, so the game's warning appears once at most.
--
-- The behaviour is Leatrix Plus's "Release in PvP"; the code is this addon's own.
--
--     /pt release              the state
--     /pt release delay 1.5    seconds to wait after dying (0 to 3)

local ADDON, ns = ...
local M = ns.Module("release", "Release at once when you die in a battleground")

local DEFAULT_DELAY = 0.5
local released, note = 0, nil

local function Delay()
    local d = tonumber(M.db.delay) or DEFAULT_DELAY
    return math.max(0, math.min(3, d))
end

local function InBattleground()
    local inside, kind = IsInInstance()
    return ns.plain(inside) and ns.plain(kind) and inside and kind == "pvp" or false
end

local function CanSelfRevive()
    local get = C_DeathInfo and C_DeathInfo.GetSelfResurrectOptions
    if not get then return false end
    local ok, options = pcall(get)
    return ok and type(options) == "table" and #options > 0
end

-- Dead and still in the body (a ghost has released already).
local function LyingDead()
    local dead, ghost = UnitIsDead("player"), UnitIsGhost("player")
    if not (ns.plain(dead) and ns.plain(ghost)) then return false end
    return dead and not ghost
end

local function Try()
    if not M.on or ns.Refused("RepopMe") then return end
    if not (InBattleground() and LyingDead()) or CanSelfRevive() then return end
    if IsShiftKeyDown and IsShiftKeyDown() then note = "held back, Shift was down" return end
    local ok, err = pcall(RepopMe)
    if not ok then note = "the release failed: " .. tostring(err) return end
    released = released + 1
    note = nil
end

local function Died()
    if not M.on or ns.Refused("RepopMe") or not InBattleground() then return end
    C_Timer.After(Delay(), Try)
end

function M:Init()
    local ev = CreateFrame("Frame")
    ev:RegisterEvent("PLAYER_DEAD")
    ev:SetScript("OnEvent", Died)
end

function M:Status()
    if ns.Refused("RepopMe") then return "inactive: the game does not let an addon release for you" end
    local s = "released " .. released .. (released == 1 and " time" or " times") .. " this session"
    return note and (s .. " (" .. note .. ")") or s
end

function M:Command(rest)
    local word, arg = (rest or ""):lower():match("^(%S*)%s*(%S*)")
    if word == "delay" and tonumber(arg) then
        M.db.delay = math.max(0, math.min(3, tonumber(arg)))
        ns.say(("release: waits %.1f seconds after you die."):format(Delay()))
    else
        ns.say(("release: %s. Waits %.1f seconds. /pt release delay <seconds>"):format(M:Status(), Delay()))
    end
end

M.name = "Battleground release"
M.desc = "Releases your spirit a moment after you die in a battleground. Not if you can bring yourself back, and not while you hold Shift. Nothing happens anywhere else."
M.options = {
    { type = "slider", label = "Wait after dying (seconds)", min = 0, max = 3, step = 0.5,
      tip = "Hold Shift as this runs out to stay where you are, for a resurrection from a player.",
      get = Delay, set = function(v) M.db.delay = v end },
}
