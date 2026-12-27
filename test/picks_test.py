"""The 0.6.0 picks against a small stand-in for the game: python3 test/picks_test.py
Stack.lua (lines that make room), SpiritTimer.lua and the Low health potion list."""
import os, sys
from lupa import lua51
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
L = lua51.LuaRuntime(unpack_returned_tuples=True)
L.execute(r'''
NOW, said, timers = 1000, {}, {}
local F = {} F.__index = function(t, k) if F[k] then return F[k] end if type(k) == "string" and k:match("^%u") then return function() end end end
frames = {}
function New(kind, name)
  local f = setmetatable({ kind = kind, name = name, points = {}, shown = true, h = 0, scripts = {}, hooks = {}, events = {} }, F)
  if name then _G[name] = f end
  frames[#frames + 1] = f
  return f end
CreateFrame = function(kind, name) return New(kind, name) end
local function run(f, what) if f.scripts[what] then f.scripts[what](f) end for _, h in ipairs(f.hooks[what] or {}) do h(f) end end
function F:GetHeight() return self.h end
function F:SetSize(w, h) self.w, self.h = w, h end
function F:IsShown() return self.shown end
function F:Show() if not self.shown then self.shown = true run(self, "OnShow") end end
function F:Hide() if self.shown then self.shown = false run(self, "OnHide") end end
function F:SetShown(s) if s then self:Show() else self:Hide() end end
function F:ClearAllPoints() self.points = {} end
function F:SetPoint(...) self.points[#self.points + 1] = { ... } end
function F:SetScript(k, fn) self.scripts[k] = fn end
function F:HookScript(k, fn) self.hooks[k] = self.hooks[k] or {}; table.insert(self.hooks[k], fn) end
function F:RegisterEvent(e) self.events[e] = true end
function F:CreateFontString() return New("FontString") end
function F:CreateTexture() return New("Texture") end
function F:SetText(t) self.text = t end
function Fire(e, ...) for _, f in ipairs(frames) do if f.events[e] and f.scripts.OnEvent then f.scripts.OnEvent(f, e, ...) end end end
function Y(f) local p = f.points[1] return p and p[5] end
function Tick(f, n) for _ = 1, n or 1 do if f.shown and f.scripts.OnUpdate then f.scripts.OnUpdate(f, 0.2) end end end
UIParent = New("Frame", "UIParent")
function GetTime() return NOW end
function time() return NOW end
C_Timer = { After = function(_, fn) timers[#timers + 1] = fn end }
function Timers() local t = timers; timers = {}; for _, fn in ipairs(t) do fn() end end
STANDARD_TEXT_FONT = "font"
ns = { say = function(t) said[#said + 1] = t end, plain = function() return true end }
local mods = {}
function ns.Module(key) local m = { key = key, db = {}, on = true }; mods[key] = m; return m end
ns.mods = mods
PocketTweaks = ns
function Said(what) for _, t in ipairs(said) do if t:find(what, 1, true) then return true end end return false end
''')
def load(path, name):
    L.execute('local f = assert(loadstring(...)); f("' + name + '", ns)', open(path, encoding='utf-8').read())
fails = 0
def check(what, got, want):
    global fails
    ok = got == want
    fails += not ok
    print(('ok    ' if ok else 'FAIL  ') + what + ('' if ok else '   got %r, wanted %r' % (got, want)))
ev = L.eval
PUB = os.path.join(ROOT, 'PocketTweaks')

# --- the columns
load(os.path.join(PUB, 'Stack.lua'), 'PocketTweaks')
L.execute('''
function Line(h, shown) local f = New("Frame"); f.h = h; f.shown = shown and true or false return f end
A, B, C, D = Line(44), Line(40), Line(22), Line(44)
moved = false
ns.Stack("top", A, function() return -315 end)
ns.Stack("top", B, function() return -315 end)
ns.Stack("top", C, function() return -365 end)
ns.Stack("top", D, function() return not moved and -215 or nil end)
''')
L.execute('A:Show()')
check('stack: a line alone stands at its usual place', ev('Y(A)'), -315)
L.execute('B:Show()')
check('stack: a second at the same place steps below the first, with a gap', (ev('Y(A)'), ev('Y(B)')), (-315, -363))
L.execute('C:Show()')
check('stack: and a third, lower one is pushed on by the second', ev('Y(C)'), -407)
L.execute('A:Hide()')
check('stack: when the first goes the others close up to their own places', (ev('Y(B)'), ev('Y(C)')), (-315, -365))
L.execute('D:Show(); A:Show()')
check('stack: lines that do not touch are left where they are', (ev('Y(D)'), ev('Y(A)')), (-215, -315))
L.execute('moved = true; D:ClearAllPoints(); D:SetPoint("TOP", UIParent, "TOP", 0, -320); ns.Stack("top", D, nil); ns.Restack("top")')
check('stack: a line the player placed is left there and nothing moves for it', (ev('Y(D)'), ev('Y(A)'), ev('Y(B)')), (-320, -315, -363))
L.execute('''
U1, U2, U3 = Line(28, true), Line(60, true), Line(24, true)
ns.Stack("under", U3, function() return -150 end)
ns.Stack("under", U2, function() return -150 end)
ns.Stack("under", U1, function() return -115 end)
O1, O2, O3 = Line(30, true), Line(28, true), Line(26, true)
ns.Stack("over", O1, function() return 150 end)
ns.Stack("over", O2, function() return 160 end)
ns.Stack("over", O3, function() return 180 end)
''')
check('stack: below the middle they step down, measured from their centres', (ev('Y(U1)'), ev('Y(U3)'), ev('Y(U2)')), (-115, -150, -196))
check('stack: above the middle they step up', (ev('Y(O1)'), ev('Y(O2)'), ev('Y(O3)')), (150, 183, 214))
L.execute('O1:Hide()')
check('stack: and come back down when the lowest goes', (ev('Y(O2)'), ev('Y(O3)')), (160, 191))

# --- the spirit healer countdown
L.execute('HEAL = 17.2; function GetAreaSpiritHealerTime() return HEAL end')
load(os.path.join(PUB, 'SpiritTimer.lua'), 'PocketTweaks')
L.execute('S = ns.mods.spirit; S:Init()')
check('spirit: nothing is built until a spirit healer is near', ev('S._test.Frame()'), None)
L.execute('Fire("AREA_SPIRIT_HEALER_IN_RANGE"); Tick(S._test.Frame())')
check('spirit: near one, the line counts the seconds, rounded up', (ev('S._test.Frame().shown'), ev('S._test.Text().text')), (True, 'Resurrection in |cffffffff18|r'))
L.execute('HEAL = 3; Tick(S._test.Frame())')
check('spirit: and follows the game', ev('S._test.Text().text'), 'Resurrection in |cffffffff3|r')
L.execute('Fire("PLAYER_UNGHOST"); Tick(S._test.Frame())')
check('spirit: alive again, it goes', ev('S._test.Frame().shown'), False)
L.execute('Fire("AREA_SPIRIT_HEALER_IN_RANGE"); Fire("AREA_SPIRIT_HEALER_OUT_OF_RANGE"); Tick(S._test.Frame())')
check('spirit: out of reach, it goes', ev('S._test.Frame().shown'), False)
L.execute('HEAL = 0; Fire("AREA_SPIRIT_HEALER_IN_RANGE"); Tick(S._test.Frame())')
check('spirit: no time from the game for a moment, the line is blank and waits', (ev('S._test.Frame().shown'), ev('S._test.Text().text')), (True, ''))
L.execute('HEAL = 30; Tick(S._test.Frame())')
check('spirit: and counts again when the next wave starts', ev('S._test.Text().text'), 'Resurrection in |cffffffff30|r')
L.execute('HEAL = 9; S.on = false; Fire("AREA_SPIRIT_HEALER_IN_RANGE"); Tick(S._test.Frame())')
check('spirit: off, nothing shows', ev('S._test.Frame().shown'), False)
L.execute('S.on = true; S:Command("test")')
check('spirit: the sample shows, and ends by itself', ev('S._test.Frame().shown'), True)
L.execute('Fire("AREA_SPIRIT_HEALER_OUT_OF_RANGE"); NOW = NOW + 6; Tick(S._test.Frame(), 2)')
check('spirit: (ended)', ev('S._test.Frame().shown'), False)
L.execute('S:Command("y 60")')
check('spirit: a place of your own is kept and leaves the column', (ev('S.db.y'), ev('Y(S._test.Frame())')), (60, 60))

# --- the potion list
src = open(os.path.join(PUB, 'LowHealth.lua'), encoding='utf-8').read()
import re
row = re.search(r'local POTIONS = (\{.*?\n.*?\})\n', src, re.S).group(1)
ids = [int(x) for x in re.findall(r'\{ (\d+)', row)]
check('lowhealth: every plain potion comes before the first Discolored one', ids.index(118) < ids.index(241650), True)
check('lowhealth: the six Discolored potions and the Combat one are listed', all(i in ids for i in (241650, 247242, 247241, 247240, 247239, 4596, 18839)), True)

print('\n%d failed' % fails)
sys.exit(1 if fails else 0)
