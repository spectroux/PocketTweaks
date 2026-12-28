"""MiniDock.lua against a small stand-in for the game: python3 test/minidock_test.py"""
import os, sys
from lupa import lua51
L = lua51.LuaRuntime(unpack_returned_tuples=True)
L.execute(r'''
COMBAT, NOW, OVER, said = false, 0, {}, {}
local F = {} F.__index = function(t, k) if F[k] then return F[k] end if type(k) == "string" and k:match("^%u") then return function() end end end
function New(kind, name, parent)
  local f = setmetatable({ kind = kind, name = name, parent = parent, kids = {}, points = {}, shown = true, alpha = 1, w = 0, h = 0, scale = 1, strata = "LOW", level = 1, scripts = {}, hooks = {} }, F)
  if parent then parent.kids[#parent.kids + 1] = f end
  if name then _G[name] = f end
  return f end
CreateFrame = function(kind, name, parent) return New(kind, name, parent) end
local function guard(f) if COMBAT and f.protected then error("blocked in a fight: " .. tostring(f.name)) end end
local function hooked(f, what, ...) for _, h in ipairs(f.hooks[what] or {}) do h(f, ...) end end
function F:GetName() return self.name end
function F:IsObjectType(k) return self.kind == k end
function F:GetChildren() return unpack(self.kids) end
function F:GetParent() return self.parent end
function F:SetParent(p) guard(self) local old = self.parent if old then for i, k in ipairs(old.kids) do if k == self then table.remove(old.kids, i) break end end end self.parent = p if p then p.kids[#p.kids + 1] = self end hooked(self, "SetParent", p) end
function F:GetWidth() return self.w end function F:GetHeight() return self.h end
function F:SetSize(w, h) guard(self) self.w, self.h = w, h end
function F:GetScale() return self.scale end function F:SetScale(s) self.scale = s end
function F:GetFrameStrata() return self.strata end function F:SetFrameStrata(s) self.strata = s end
function F:GetFrameLevel() return self.level end function F:SetFrameLevel(l) self.level = l end
function F:GetAlpha() return self.alpha end function F:SetAlpha(a) self.alpha = a end
function F:IsShown() return self.shown end
function F:Show() guard(self) self.shown = true hooked(self, "Show") end
function F:Hide() guard(self) self.shown = false hooked(self, "Hide") end
function F:SetShown(s) if s then self:Show() else self:Hide() end end
function F:IsProtected() if self.protected then return true end for _, k in ipairs(self.kids) do if k:IsProtected() then return true end end return false end
function F:GetNumPoints() return #self.points end
function F:GetPoint(i) return unpack(self.points[i] or {}) end
function F:ClearAllPoints() guard(self) self.points = {} end
function F:SetPoint(...) guard(self) self.points[#self.points + 1] = { ... } hooked(self, "SetPoint", ...) end
function F:SetAllPoints(o) self.all = o end
function F:IsMouseOver() return OVER[self] == true or (self.all and OVER[self.all] == true) or false end
function F:CreateTexture() return New("Texture", nil, nil) end
function F:SetScript(k, fn) self.scripts[k] = fn end
function F:RegisterEvent() end
function F:RegisterForDrag(b) self.drag = b or false end
function F:GetTexCoord() return 0, 1, 0, 1 end
function F:SetTexCoord(...) self.coords = { ... } end
function hooksecurefunc(t, k, fn) t.hooks[k] = t.hooks[k] or {}; table.insert(t.hooks[k], fn) end
function InCombatLockdown() return COMBAT end
function wipe(t) for k in pairs(t) do t[k] = nil end return t end
UIParent = New("Frame", "UIParent")
Minimap = New("Frame", "Minimap", UIParent); Minimap.w, Minimap.h = 140, 140
function Btn(name, w, lib) local b = New("Button", name, Minimap); b.w, b.h = w or 31, w or 31; b:SetPoint("CENTER", Minimap, "CENTER", 50, 50)
  if lib then b.icon = New("Texture"); b.border = New("Texture"); b.background = New("Texture"); b.db = {}; b.drag = "LeftButton" end return b end
A = Btn("LibDBIcon10_Zeta", 31, true); B = Btn("LibDBIcon10_Alpha", 31, true); C = Btn("OtherMinimapButton", 32)
Btn("MinimapZoomIn", 32); Btn("TinyPin7", 32); Btn("SmallThing", 12); HID = Btn("HiddenOne", 32); HID.shown = false
C_AddOns = { IsAddOnLoaded = function() return false end }
ns = { say = function(t) said[#said + 1] = t end }
local mods = {}
function ns.Module(key) local m = { key = key, db = {}, on = false }; mods[key] = m; return m end
ns.mods = mods
function print() end
''')
src = open(os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), 'PocketTweaks', 'MiniDock.lua')).read()
L.execute('function RUN(s) assert(loadstring(s, "MiniDock.lua"))("PocketTweaks", ns) end'); L.globals().RUN(src)
L.execute('M = ns.mods.minidock; T = M._test; M:Init(); function Step(dt) T.Tick(nil, dt) end; function At(b) local p = b.points[1]; return p and (p[4] .. "," .. p[5]) end')
ev = L.eval
ok = 0; fails = []
def check(what, got, want=True):
    global ok
    if got == want: ok += 1
    else: fails.append(f'{what}: got {got!r}, wanted {want!r}')

check('off: nothing is touched', (ev('A.parent == Minimap'), ev('#T.order'), ev('T.Dock()')), (True, 0, None))
L.execute('M.on = true; M:Toggled(); Step(0.2)')
check('on: the three add-on buttons are docked, by name, and the game\'s own, a pin, a small one and a hidden one are left',
      (ev('#T.order'), ev('T.order[1] == B'), ev('T.order[2] == C'), ev('T.order[3] == A'), ev('MinimapZoomIn.parent == Minimap'), ev('HID.parent == Minimap')), (3, True, True, True, True, True))
check('each stands in its cell at the chosen size, flat', (ev('At(B)'), ev('At(C)'), ev('B.w'), ev('B.border.shown'), ev('B.drag')), ('3,-3', '29,-3', 24, False, False))
check('the place is under the minimap, as wide as it', (ev('T.Zone().points[1][1]'), ev('T.Zone().points[1][3]'), ev('T.Zone().w'), ev('T.Zone().h')), ('TOPRIGHT', 'BOTTOMRIGHT', 140, 30))
check('with the mouse elsewhere the panel is hidden, not see-through', (ev('T.Dock().shown'), ev('T.Dock().alpha')), (False, 1))
L.execute('OVER[Minimap] = true; Step(0.2)')
check('over the minimap it shows', ev('T.Dock().shown'), True)
L.execute('OVER[Minimap] = nil; OVER[T.Zone()] = true; Step(0.2)')
check('and stays while the mouse is over the dock', ev('T.Dock().shown'), True)
L.execute('OVER[T.Zone()] = nil; Step(0.2)')
check('it lingers a moment', ev('T.Dock().shown'), True)
L.execute('Step(0.3)')
check('then goes', ev('T.Dock().shown'), False)
L.execute('M:Command("always on"); Step(0.2)')
check('always: shown with the mouse elsewhere', ev('T.Dock().shown'), True)
L.execute('A:ClearAllPoints(); A:SetPoint("CENTER", Minimap, "CENTER", 1, 1); A.alpha = 0; Step(0.2)')
check('a button its add-on moved, or another made see-through, is put back', (ev('At(A)'), ev('A.alpha')), ('55,-3', 1))
L.execute('D = Btn("LibDBIcon10_Mid", 31, true); Step(1.0); Step(0.2)')
check('a new button is docked within a second, in its place by name', (ev('#T.order'), ev('T.order[2] == D')), (4, True))
L.execute('for i = 1, 4 do Btn("LibDBIcon10_Row" .. string.char(96 + i), 31, true) end; Step(1.0); Step(0.2)')
check('more than a row wraps, and the place grows', (ev('#T.order'), ev('At(T.order[6])'), ev('T.Zone().h')), (8, '3,-29', 56))
L.execute('D:Hide(); Step(0.2)')
check('one its add-on hides leaves the row', (ev('#T.order'), ev('D.shown')), (7, False))
L.execute('D:Show(); Step(0.2)')
check('and comes back when shown again', ev('#T.order'), 8)
L.execute('M:Command("skip Alpha"); Step(0.2)')
check('skip gives one back to the minimap as it was', (ev('B.parent == Minimap'), ev('B.w'), ev('B.border.shown'), ev('B.drag'), ev('#T.order')), (True, 31, True, 'LeftButton', 7))
L.execute('M:Command("take Alpha"); Step(0.2)')
check('take docks it again', ev('B.parent == T.Dock()'), True)
L.execute('P = Btn("ProtectedMinimapButton", 32); P.protected = true; COMBAT = true; Step(1.0); Step(0.2)')
check('a protected button that turns up in a fight waits', (ev('P.parent == Minimap'), ev('T.held[P]')), (True, None))
L.execute('COMBAT = false; Step(1.0); Step(0.2)')
check('and is docked when the fight ends', ev('P.parent == T.Dock()'), True)
L.execute('COMBAT = true; M:Command("always off"); Step(1.0)')
check('with a protected button in it, the panel is left as it is in a fight', ev('T.Dock().shown'), True)
L.execute('M.on = false; M:Toggled()')
check('off in a fight: the others go back, the protected one waits', (ev('A.parent == Minimap'), ev('P.parent == T.Dock()')), (True, True))
L.execute('COMBAT = false; Step(1.0); Step(0.2)')
check('and goes back as the fight ends', (ev('P.parent == Minimap'), ev('next(T.held)')), (True, None))
check('everything is as it began', (ev('A.w'), ev('A.border.shown'), ev('A.drag'), ev('C.w'), ev('A.points[1][4]')), (31, True, 'LeftButton', 32, 50))
L.execute('A.border.shown = false; M.on = true; M:Toggled(); Step(1.0); Step(0.2); M.on = false; M:Toggled(); Step(1.0)')
check('a border its own add-on had hidden stays hidden after', (ev('A.parent == Minimap'), ev('A.border.shown'), ev('A.background.shown'), ev('B.border.shown')), (True, False, True, True))
print(f'{ok} pass' + (f', {len(fails)} FAIL' if fails else ''))
for f in fails: print('  FAIL ' + f)
sys.exit(1 if fails else 0)
