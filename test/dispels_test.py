"""DispelList.lua against a small stand-in for the game: python3 test/dispels_test.py"""
import os
from lupa import lua51
L=lua51.LuaRuntime(unpack_returned_tuples=True)
L.execute(r'''
COMBAT,RAID,HIDDEN,NOW,timers,frames,DRIVE,KNOWN,said=false,false,false,0,{},{},{},{[475]=true},{}
NAMES={player={"Me","MAGE"},party1={"Ginger","PALADIN"}}
local F={} F.__index=function(t,k) if F[k] then return F[k] end if type(k)=="string" and k:match("^%u") and k~="SetAlphaFromBoolean" then return function() end end end
local function guard(f) if COMBAT and f.secure then error("blocked in a fight: "..tostring(f.name or f.kind)) end end
local function taint(f) while f do f.secure=true f=f.parent end end
function New(kind,name,parent,tpl) local f=setmetatable({kind=kind,name=name,parent=parent~=UIParent and parent or nil,scripts={},attr={},ev={},level=1,shown=true,kids={}},F) frames[#frames+1]=f if name then _G[name]=f end
  if tpl and tpl:find("^Secure") then if COMBAT then error("made in a fight") end taint(f) end return f end
CreateFrame=New
function F:CreateTexture() return New("Texture",nil,self) end
function F:CreateFontString() return New("FontString",nil,self) end
function F:SetFont() self.font=true end
function F:SetText(t) assert(self.font) local p=self.parent if HIDDEN and p and p.kind=="AuraButton" then error("auras hidden") end self.text=t end
function F:SetScript(k,f) self.scripts[k]=f end
function F:SetAttribute(k,v) guard(self) self.attr[k]=v end
function F:RegisterEvent(e) self.ev[e]=true end
function F:UnregisterAllEvents() self.ev={} end
function F:GetFrameLevel() return 1 end
function F:GetCenter() return 1280,720 end function F:GetLeft() return 500 end function F:GetTop() return 900 end
function F:SetShown(s) self.shown=s end
function F:SetPoint(p,rel,rp,x,y) guard(self) self.rel,self.x,self.y=rel,x,y end
function F:SetScale(s) guard(self) self.scale=s end
function F:SetAlpha(a) self.alpha=a end function F:SetAlphaFromBoolean(b,x,y) self.alpha=b and x or y end
function F:SetUnit(u) self.unit=u end
function F:UpdateAllAuras() self.read=(self.read or 0)+1 end
function F:AddAuraGroup(k,f,o) assert(not self.rel,"hung before its group") self.filter=f for i=1,10 do o.initializeFrame(New("AuraButton",nil,self)) end end
UIParent=nil local ui=New("Frame") UIParent=ui STANDARD_TEXT_FONT="x"
InCombatLockdown=function() return COMBAT end GetTime=function() return NOW end IsLoggedIn=function() return true end
IsInRaid=function() return RAID end IsPlayerSpell=function(i) return KNOWN[i] or false end
C_Spell={GetSpellName=function(i) return "Spell"..i end}
C_Timer={After=function(_,f) timers[#timers+1]=f end,NewTicker=function() return {Cancel=function() TICKSTOP=true end} end}
function Tick() local n=0 while #timers>0 and n<200 do local t=timers timers={} for _,f in ipairs(t) do f() end n=n+1 end end
RegisterStateDriver=function(f,_,r) guard(f) DRIVE[f]=r end
UnitExists=function(u) return NAMES[u]~=nil end UnitName=function(u) return NAMES[u] and NAMES[u][1] end
UnitClass=function(u) return "x",NAMES[u] and NAMES[u][2] end UnitIsUnit=function(a,b) return a==b end
UnitInRange=function(u) return u~="party1" end RAID_CLASS_COLORS={}
ns={Knows=function(i) return IsPlayerSpell(i) == true end,plain=function() return true end,say=function(s) said[#said+1]=s end,Module=function(k,t) M={key=k,db={},on=false} return M end}
function Fire(e) for _,f in ipairs(frames) do if f.ev[e] then f.scripts.OnEvent(f,e) end end end
function Count(k) local n=0 for _,f in ipairs(frames) do if f.kind==k then n=n+1 end end return n end
''')
src=open(os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))),'PocketTweaks','DispelList.lua')).read()
g=L.globals()
L.execute('function RUN(s) assert(loadstring(s,"DispelList.lua"))("PocketTweaks",ns) end'); g.RUN(src)
n=0
def t(name,code):
    global n; L.execute(code); n+=1; print('ok',name)
t('off: nothing is made','M:Init() Tick() assert(Count("AuraContainer")==0 and not M._test.Root())')
t('off: the sample still has a place to show at','M.Sample(true) local f=M._test.Sample() assert(f and f.shown and f.x==-480 and f.y==80,tostring(f and f.x)) M.Sample(false) assert(not f.shown)')
t('on in a fight: waits','COMBAT=true M.on=true M:Toggled() Tick() assert(Count("AuraContainer")==0) COMBAT=false Fire("PLAYER_REGEN_ENABLED") Tick() assert(Count("AuraContainer")==5) assert(not M.rowErr,M.rowErr)')
t('rows hang from each other','local r=M._test.Halves().party.rows for i=2,5 do assert(r[i].container.rel==r[i-1].container) end')
t('buttons cast on their person','local b=M._test.Halves().party.rows[2].button assert(b.attr.unit=="party1" and b.attr.spell1=="Spell475" and b.attr.type2==nil)')
t('named','assert(M._test.Halves().party.rows[2].texts[1].text=="Ginger" and #M._test.Halves().party.rows[2].texts==10)')
t('one half at a time','local h=M._test.Halves() assert(DRIVE[h.party.holder]:find("raid%] hide") and DRIVE[h.raid.holder]:find("raid%] show"))')
t('range fade','M._test.Fade() local r=M._test.Halves().party.rows assert(r[2].container.alpha<1 and r[1].container.alpha==1) M:Command("range off") assert(r[2].container.alpha==1) M:Command("range on")')
t('a raid makes forty, stopping for a fight','for i=1,40 do NAMES["raid"..i]={"R"..i,"MAGE"} end RAID=true Fire("GROUP_ROSTER_UPDATE") local r=M._test.Halves().raid.rows assert(#r==1) COMBAT=true Tick() assert(#r==1) COMBAT=false Fire("PLAYER_REGEN_ENABLED") Tick() assert(#r==40,#r) assert(r[40].container.rel==r[39].container and not M.rowErr)')
t('swap while hidden: named after','COMBAT,HIDDEN=true,true NAMES.raid3={"New","MAGE"} Fire("GROUP_ROSTER_UPDATE") local x=M._test.Halves().raid.rows[3] assert(x.texts[1].text=="R3" and x.container.read) COMBAT,HIDDEN=false,false Fire("PLAYER_REGEN_ENABLED") Tick() assert(x.texts[1].text=="New")')
t('moved, kept, and not in a fight','M:Command("move") assert(M._test.Sample().shown) M._test.Sample().scripts.OnDragStop(M._test.Sample()) assert(M.db.x==-780 and M.db.y==180) M:Command("move") assert(not M._test.Sample().shown) COMBAT=true M:Command("size 150") assert(M._test.Root().scale==1) COMBAT=false Fire("PLAYER_REGEN_ENABLED") assert(M._test.Root().scale==1.5 and M._test.Root().x==-520)')
t('a fight ends moving','M:Command("move") COMBAT=true Fire("PLAYER_REGEN_DISABLED") assert(not M._test.Sample().shown) COMBAT=false Fire("PLAYER_REGEN_ENABLED")')
t('list returns after a fight cut moving short','local h=M._test.Halves() assert(DRIVE[h.raid.holder]:find("show; hide"),DRIVE[h.raid.holder])')
t('off in a fight: hidden when it ends','COMBAT=true M.on=false M:Toggled() COMBAT=false Fire("PLAYER_REGEN_ENABLED") local h=M._test.Halves() assert(DRIVE[h.raid.holder]=="hide" and DRIVE[h.party.holder]=="hide" and TICKSTOP)')
t('no dispel known: hidden','KNOWN={} M.on=true M:Toggled() assert(DRIVE[M._test.Halves().raid.holder]=="hide" and M:Status():find("no dispel learned"))')
t('learned: comes on','KNOWN={[475]=true} Fire("SPELLS_CHANGED") Tick() assert(DRIVE[M._test.Halves().raid.holder]:find("show"))')
t('a look of its own reaches every row there is, and a fault in it harms nothing','SEEN=0 M.SetLook(function(r) SEEN=SEEN+1 assert(r.host and r.back and r.edge and r.icon and r.name and r.time and r.w==190 and r.h==26) end) assert(SEEN>=46,SEEN) M.SetLook(function() error("x") end) assert(M.lookErr) M.SetLook(nil)')
t('a look in a fight waits for its end','SEEN=0 COMBAT=true M.SetLook(function() SEEN=SEEN+1 end) assert(SEEN==0) COMBAT=false Fire("PLAYER_REGEN_ENABLED") Tick() assert(SEEN>=46,SEEN)')
t('a home for the list: used until the player moves it','M.db.x,M.db.y,M.db.size=nil,nil,nil M.SetHome(-300,-120) local r=M._test.Root() assert(r.x==-300 and r.y==-120,tostring(r.x)) M.db.x,M.db.y=-780,180 M.SetHome(-300,-120) assert(r.x==-780 and r.y==180) M.db.x,M.db.y=nil,nil M.SetHome() assert(r.x==-480 and r.y==80)')
t('fade off: every row is made solid once and nothing goes on running','RAID=false TICKSTOP=nil M:Command("range on") local r=M._test.Halves().party.rows M._test.Fade() assert(r[2].container.alpha<1) M:Command("range off") assert(TICKSTOP and r[2].container.alpha==1)')
t('fade off, switched off and on: still nothing runs','local made=0 local was=C_Timer.NewTicker C_Timer.NewTicker=function(...) made=made+1 return was(...) end M.on=false M:Toggled() M.on=true M:Toggled() assert(made==0,made) M:Command("range on") assert(made==1,made) C_Timer.NewTicker=was')
print(n,'pass')
