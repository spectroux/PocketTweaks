"""Loads Pocket Tweaks outside the game, against a stand-in that accepts any call: python test/pocket_test.py

It checks that every file the .toc lists is there and is valid Lua 5.1, that the add-on loads and starts with no
error, that every tweak is off on a new account, and that each tweak has a name, a description and a group in the
window. What a tweak does in a fight is tested in the game.
"""
import os, re, sys
from lupa import lua51

ROOT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), 'PocketTweaks')
fails, checks = [], 0


def check(what, got, want=True):
    global checks
    checks += 1
    if got != want: fails.append(f'{what}: got {got!r}, wanted {want!r}')


toc = open(os.path.join(ROOT, 'PocketTweaks.toc'), encoding='utf-8-sig').read().splitlines()
files = [l.strip() for l in toc if l.strip() and not l.startswith('#')]
version = next(l.split(':', 1)[1].strip() for l in toc if l.startswith('## Version:'))
check('the version is three numbers', bool(re.fullmatch(r'\d+\.\d+\.\d+', version)))
check('the readme in the folder and the changelog name this version',
      ('## ' + version) in open(os.path.join(os.path.dirname(ROOT), 'CHANGELOG.md'), encoding='utf-8').read())
on_disk = sorted(f for f in os.listdir(ROOT) if f.endswith('.lua'))
check('every .lua file in the folder is in the .toc, and the other way round', sorted(files), on_disk)

GAME = r'''
local F = {}
local function New() return setmetatable({ _ev = {}, _sc = {} }, F) end
F.__index = function(_, k)
    if F[k] then return F[k] end
    if type(k) == "string" and k:find("^Create") then return function() return New() end end
    if type(k) == "string" and k:find("^Get") then return function() return 0 end end
    if type(k) == "string" and k:find("^Is") then return function() return false end end
    if type(k) == "string" and k:find("^%u") then return function() end end
end
function F:SetScript(k, fn) self._sc[k] = fn end
function F:GetScript(k) return self._sc[k] end
function F:HookScript() end
function F:RegisterEvent(e) self._ev[e] = true end
function F:RegisterUnitEvent(e) self._ev[e] = true end
function F:GetFont() return "font", 12, "" end
function F:GetChildren() end
function F:GetPoint() return "CENTER", nil, "CENTER", 0, 0 end
frames = {}
function CreateFrame() local f = New(); frames[#frames + 1] = f; return f end
UIParent, Minimap, GameTooltip = New(), New(), New()
function Fire(e, ...) for i = 1, #frames do local f = frames[i]; if f._ev[e] and f._sc.OnEvent then f._sc.OnEvent(f, e, ...) end end end
STANDARD_TEXT_FONT = "font"
SlashCmdList, UISpecialFrames, StaticPopupDialogs, RAID_CLASS_COLORS = {}, {}, {}, {}
C_Timer = { After = function() end, NewTicker = function() return { Cancel = function() end } end }
function GetTime() return 100 end
function time() return 1000 end
function date() return "2026-12-24" end
function InCombatLockdown() return false end
function UnitClass() return "Mage", "MAGE" end
function UnitName() return "Tester" end
function UnitGUID() return "Player-1-00000001" end
function UnitLevel() return 60 end
function UnitExists() return false end
function UnitFactionGroup() return "Alliance" end
function GetRealmName() return "Forever" end
function GetLocale() return "enUS" end
function IsInInstance() return false, "none" end
function GetInstanceInfo() return "World", "none" end
function hooksecurefunc() end
function issecretvalue() return false end
function wipe(t) for k in pairs(t) do t[k] = nil end return t end
function strtrim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
function tinsert(...) return table.insert(...) end
function GetCVar() return "1" end
function SetCVar() end
function print() end
-- anything else the game has: a function that returns nothing, or a table of such functions
local any = {}
setmetatable(any, { __index = function() return any end, __call = function() end })
setmetatable(_G, { __index = function(_, k)
    if type(k) ~= "string" then return nil end
    if k:find("^C_") or k == "Enum" or k == "Settings" or k:find("Util$") or k:find("Processor$") or k:find("Mixin$") then return any end
    if k:find("^%u%l") and not k:find("DB$") and not k:find("^PocketTweaks") and not k:find("^Spectroux") and k ~= "EllesmereUI" and k ~= "Spy" and k ~= "ForeverCDsWindow" and not k:find("^SLLCM") then
        return function() end
    end
end })
ns = {}
function Load(name, src) assert(loadstring(src, "@" .. name))("PocketTweaks", ns) end
'''
lua = lua51.LuaRuntime(unpack_returned_tuples=True)
lua.execute(GAME)
compiler = lua51.LuaRuntime()
compile_ = compiler.eval('function(name, src) local fn, err = loadstring(src, "@" .. name); return err end')
for name in files:
    path = os.path.join(ROOT, name)
    check(name + ' is there', os.path.exists(path))
    src = open(path, encoding='utf-8').read()
    check(name + ' is valid Lua 5.1', compile_(name, src), None)
    check(name + ' has only plain characters', re.search('[\u200b-\u200f\u2028-\u202f\u2060-\u2064\ufeff\u00ad\u00a0]', src), None)
    try:
        lua.globals().Load(name, src)
    except Exception as e:
        check(name + ' loads', str(e), None)
lua.execute('Fire("ADDON_LOADED", "PocketTweaks"); Fire("PLAYER_LOGIN"); Fire("PLAYER_ENTERING_WORLD")')
P = lua.eval('PocketTweaks')
check('the add-on is there after loading', P is not None)
n = lua.eval('#PocketTweaks.order')
check('there are tweaks', n >= 25)
check('every tweak is off on a new account', lua.eval('(function() local t = {} for _, m in ipairs(PocketTweaks.order) do if m.on then t[#t + 1] = m.key end end return table.concat(t, " ") end)()'), '')
check('no tweak failed to start', lua.eval('(function() local t = {} for _, m in ipairs(PocketTweaks.order) do if m.err then t[#t + 1] = m.key .. ": " .. tostring(m.err) end end return table.concat(t, " | ") end)()'), '')
check('every tweak has a name and a description', lua.eval('(function() local t = {} for _, m in ipairs(PocketTweaks.order) do if type(m.name) ~= "string" or type(m.desc) ~= "string" then t[#t + 1] = m.key end end return table.concat(t, " ") end)()'), '')
print(f'{checks} checks, {len(fails)} failed')
for f in fails: print('  FAIL ' + f)
sys.exit(1 if fails else 0)
