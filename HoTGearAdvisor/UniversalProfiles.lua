-- HoT Gear Advisor 1.4.7: independently configured build profiles.
-- Read-only: no protected inventory actions, no writes to other addons.
local U={}
U.communityOnly=true
HoTGearAdvisorUniversal=U
local primary={strength=true,agility=true,intellect=true,spirit=true,stamina=true}
local primaryOrder={"strength","agility","intellect","spirit","stamina"}
local palette={"36C96D","438DE8","AA76F2","F29C3F","E46D9F","39B8B3","A9C84C","D1B2F0"}
local catalog={
 strength="Strength", agility="Agility", intellect="Intellect", spirit="Spirit", stamina="Stamina",
 healing="Bonus Healing", crit="Critical Strike", haste="Haste", ["spell power"]="Spell Power",
 ["spell damage"]="Spell Damage", ["spirit%"]="% More Spirit", ["% more bonus healing"]="% More Bonus Healing",
 ["% more critical healing"]="% More Critical Healing", ["magic find"]="Magic Find", movement="Movement Speed",
 armor="Armor", ["armor%"]="% Increased Armor", dps="Weapon DPS", block="Block", hit="Hit", mp5="Mana per 5",
 ["defense rating"]="Defense Rating", ["dodge rating"]="Dodge Rating", ["parry rating"]="Parry Rating",
 ["shield block rating"]="Shield Block Rating", ["block value"]="Block Value", ["attack power"]="Attack Power",
 ["expertise rating"]="Expertise Rating", ["armor penetration rating"]="Armor Penetration Rating",
 ["spell penetration"]="Spell Penetration", ["% more attack power"]="% More Attack Power",
 ["% more critical damage"]="% More Critical Damage", ["% increased weapon damage"]="% Increased Weapon Damage",
 ["% more intellect"]="% More Intellect", ["% more stamina"]="% More Stamina", ["% more strength"]="% More Strength",
 ["% more agility"]="% More Agility", ["mana leech rating"]="Mana Leech Rating", ["life leech"]="Life Leech",
 ["restores health per 5 sec"]="Health per 5", health="Health", mana="Mana",
 ["arcane resistance"]="Arcane Resistance", ["fire resistance"]="Fire Resistance", ["frost resistance"]="Frost Resistance",
 ["nature resistance"]="Nature Resistance", ["shadow resistance"]="Shadow Resistance",
}
local function clamp(x,a,b,default)
 x=tonumber(x); if not x or x~=x then x=default or a end
 return math.max(a,math.min(b,x))
end
local function round(x) return math.floor(x+.5) end
local function trim(s) return (tostring(s or ""):gsub("^%s+",""):gsub("%s+$","")) end
local function validColor(s) s=trim(s):gsub("^#",""):upper(); return #s==6 and s:match("^%x+$") and s or nil end
function U.rgb(s) s=validColor(s) or palette[1]; return tonumber(s:sub(1,2),16)/255,tonumber(s:sub(3,4),16)/255,tonumber(s:sub(5,6),16)/255 end
local function safeName(s)
 s=trim(s):gsub("[|\r\n\t]"," "):sub(1,32)
 return s~="" and s or "New build"
end
local function safeTag(s)
 return trim(s):upper():gsub("[^A-Z0-9]",""):sub(1,4)
end
function U.tag(p)
 local tag=safeTag(p.tag)
 if tag=="" then tag=safeTag(p.name) end
 return tag~="" and tag or "BLD"
end
function U.newProfile(name,color)
 return {name=safeName(name),tag="",color=validColor(color) or palette[1],enabled=false,required={},weights={},units={},categories={},partnerRequired=true,armorMode="Ignore",weaponMode="Ignore",craftFit=80,minCraftLevel=0,minFit=60,minRoll=65,minCeiling=80,armor="Any",weapons="Any"}
end
function U.copy(p)
 local a={};for k,v in pairs(p or {}) do
  if type(v)=="table" then a[k]={}; for x,y in pairs(v) do a[k][x]=y end else a[k]=v end
 end;return a
end
function U.add(s,p)
 s.nextID=(s.nextID or 0)+1
 local id="p"..s.nextID;s.profiles[id]=p;s.order[#s.order+1]=id
 if not s.active then s.active=id end
 return id
end
-- Separate fit categories from numerical upgrade weights. Legacy profiles
-- infer categories once, preserving their saved rank and unit values.
function U.category(p,k)
 if p.required and p.required[k] and primary[k] then return "Required" end
 if p.categories and p.categories[k] then return p.categories[k] end
 local w=tonumber(p.weights and p.weights[k]) or 0
 if primary[k] then return w>0 and "Acceptable" or "Ignore" end
 return w>=7 and "Best" or w>0 and "Good" or "Ignore"
end
function U.preferred(p,k)
 local c=U.category(p,k);return c=="Required" or c=="Acceptable" or c=="Best"
end
function U.setCategory(p,k,c)
 local valid=primary[k] and {Required=true,Acceptable=true,Ignore=true,Blacklist=true} or {Best=true,Good=true,Ignore=true,Blacklist=true}
 if not valid[c] then return false end
 if U.category(p,k)==c then return true end
 p.categories=p.categories or {};p.required=p.required or {};p.weights=p.weights or {}
 p.categories[k]=c;p.required[k]=c=="Required" and true or nil
 p.weights[k]=(c=="Required" or c=="Best") and 10 or (c=="Acceptable" or c=="Good") and 5 or nil
 return true
end
local function migrateProfile(p)
 p.categories=p.categories or {}
 -- Explicitly store only known categories so newly learned stats default Ignore.
 for k in pairs(p.weights or {}) do if p.categories[k]==nil then p.categories[k]=U.category(p,k) end end
 for k,v in pairs(p.required or {}) do if v then p.categories[k]="Required";p.weights=p.weights or {};p.weights[k]=10 end end
 if p.partnerRequired==nil then p.partnerRequired=false end -- avoid newly excluding migrated gear
 if p.craftFit==nil then p.craftFit=80 end
 if not p.armorMode then p.armorMode=(p.armor and p.armor~="Any") and "Require" or "Ignore" end
 if not p.weaponMode then p.weaponMode=(p.weapons and p.weapons~="" and p.weapons:lower()~="any") and "Require" or "Ignore" end
end
function U.externalStatWeights()
 return type(_G.HoTBuildWeights)=="table" or ((IsAddOnLoaded and (IsAddOnLoaded("HoT_StatWeights") or IsAddOnLoaded("HoTStatWeights"))) and true or false)
end
function U.init(db,migrate)
 if type(db.lootProfilesV140)=="table" then
  local s=db.lootProfilesV140
  if U.communityOnly then s.legacy=false end
  for _,p in pairs(s.profiles or {}) do
   if p.tag==nil then p.tag="" end
   if type(p.units)~="table" then p.units={} end
   if s.schema~=3 then migrateProfile(p) end
  end
  if s.haze==nil then s.haze=false end
  if s.advisorBorders==nil then s.advisorBorders=false end
  if s.tooltipMode~="simple" and s.tooltipMode~="detailed" and s.tooltipMode~="disabled"then s.tooltipMode="simple"end
  if s.statAnalysis==nil then s.statAnalysis=not U.externalStatWeights()end
  s.catalog=s.catalog or {};for k,v in pairs(catalog)do if not s.catalog[k]then s.catalog[k]=v end end
  s.savedSets=s.savedSets or {};s.recent=s.recent or {};s.lastWorn=s.lastWorn or {}
  s.schema=3
  return s
 end
 local s={profiles={},order={},catalog={},goldMin=95,goldCeiling=90,strictGold=false,haze=false,advisorBorders=false,tooltipMode="simple",statAnalysis=not U.externalStatWeights(),schema=3,weaponTypes={},savedSets={},recent={},lastWorn={}}
 for k,v in pairs(catalog) do s.catalog[k]=v end
 db.lootProfilesV140=s
 local p=U.newProfile(migrate and "Healz" or "My build",palette[1])
 if migrate then
  p.enabled=true;p.required.spirit=true
  p.weights={spirit=10,stamina=3,intellect=2,healing=10,crit=10,haste=8,["spell power"]=8,
  ["spirit%"]=10,["% more bonus healing"]=10,["% more critical healing"]=8,movement=5,
  ["magic find"]=4,mp5=2,["spell damage"]=3,hit=1,armor=1,["armor%"]=1}
 end
 if migrate then p.partnerRequired=true;migrateProfile(p) end
 U.add(s,p)
 return s
end
function U.on(db) return db and type(db.lootProfilesV140)=="table" and not db.lootProfilesV140.legacy end
function U.active(db)
 local s=db and db.lootProfilesV140
 return s and s.profiles[s.active]
end
function U.configured(p)
 if not p or not p.enabled then return false end
 for k in pairs(p.categories or {}) do if U.preferred(p,k) then return true end end
 for k in pairs(p.weights or {}) do if U.preferred(p,k) then return true end end
 for _,v in pairs(p.required or {}) do if v then return true end end
 return false
end
function U.learn(db,info)
 local s=db and db.lootProfilesV140;if not s or not info then return end
 s.weaponTypes=s.weaponTypes or {}
 if info.subtype and info.loc and (info.loc:find("WEAPON",1,true) or info.loc:find("RANGED",1,true) or info.loc=="INVTYPE_SHIELD" or info.loc=="INVTYPE_HOLDABLE" or info.loc=="INVTYPE_THROWN" or info.loc=="INVTYPE_RELIC") then s.weaponTypes[info.subtype]=true end
 for _,r in ipairs(info.rolls or {}) do
  if type(r.key)=="string" and #r.key<=100 and not s.catalog[r.key] then s.catalog[r.key]=r.label or r.key end
 end
end
local function typeMatches(p,info)
 local sub=info.subtype or "";local l=info.loc or ""
 local kind,target,mode
 if ({INVTYPE_HEAD=true,INVTYPE_SHOULDER=true,INVTYPE_CHEST=true,INVTYPE_ROBE=true,INVTYPE_WRIST=true,INVTYPE_HAND=true,INVTYPE_WAIST=true,INVTYPE_LEGS=true,INVTYPE_FEET=true})[l] then
  kind="armor";target=p.armor;mode=p.armorMode
 elseif l:find("WEAPON",1,true) or l=="INVTYPE_SHIELD" or l=="INVTYPE_HOLDABLE" or l:find("RANGED",1,true) or l=="INVTYPE_THROWN" or l=="INVTYPE_RELIC" then
  kind="weapon";target=p.weapons;mode=p.weaponMode
 end
 if not kind or not target or target=="" or target:lower()=="any" then return true,false end
 if not mode then mode="Require" end
 local match=false
 for w in target:gmatch("[^,]+") do if trim(w):lower()==sub:lower() then match=true end end
 return mode~="Require" or match,mode=="Prefer" and match
end
local function allowed(p,info) return typeMatches(p,info) end
local function weight(p,k)
 local cat=U.category(p,k)
 if cat=="Required" then return clamp(p.weights and p.weights[k],0,10,10) end
 if cat=="Blacklist" or cat=="Ignore" then return 0 end
 return clamp(p.weights and p.weights[k],0,10,cat=="Best" and 10 or 5)
end
-- Two selected required primaries normally both must appear. Verified
-- single-primary trinkets may satisfy one of the two requirements.
local function constraints(info,p)
 local missing,blocked={},{}
 local by=info.by or {}
 local required,found,accepted,n,hasAcceptable=0,0,0,0,false
 for k in pairs(primary) do
  local c=U.category(p,k)
  if c=="Required" then required=required+1;if by[k] then found=found+1 else missing[#missing+1]=k end end
  if c=="Acceptable" then hasAcceptable=true;if by[k] then accepted=accepted+1 end end
  if by[k] then n=n+1 end
 end
 if required==2 and found==1 and n==1 and info.loc=="INVTYPE_TRINKET" then missing={} end
 local partnerMissing=p.partnerRequired and required==1 and found==1 and n>=2 and hasAcceptable and accepted==0 or false
 for k in pairs(info.by or {}) do if U.category(p,k)=="Blacklist" then blocked[#blocked+1]=k end end
 table.sort(missing);table.sort(blocked)
 return missing,blocked,partnerMissing
end
local function inherent(info,k)
 if k=="armor" or k=="dps" or k=="block" then return true end
 local l=info.loc or ""
 return k=="spell power" and (l:find("WEAPON",1,true) or l=="INVTYPE_SHIELD" or l=="INVTYPE_HOLDABLE")
end
function U.special(info)
 local t=table.concat(info.lines or {}," "):lower()
 return (info.quality or 0)>=5 or t:find("equip:",1,true) or t:find("use:",1,true) or t:find("set:",1,true)
  or t:find("set bonus",1,true) or t:find("gem socket",1,true) or t:find("primaries on this item are doubled",1,true)
  or t:find("artifact",1,true) or t:find("chance on hit:",1,true) or t:find("enchant:",1,true)
end
local function knownRoll(r)
 return r and type(r.natural)=="number" and type(r.high)=="number" and type(r.low)=="number" and r.high>=r.low and not r.estimated
  and (type(r.percent)=="number" or (r.high==r.low and math.abs(r.natural-r.high)<.51))
end
local function naturalPct(r) return r.percent or 100 end
function U.complete(info,actual)
 if not info or not info.loc or not info.level or not info.subtype or not info.quality or # (info.rolls or {})==0 then return false end
 local n,random=0,0
 local seen={}
 for _,r in ipairs(info.rolls) do
  if not r.key or seen[r.key] or (not actual and not knownRoll(r)) or (actual and (type(r.value)~="number" or type(r.low)~="number" or type(r.high)~="number" or r.high<r.low)) then return false end
  seen[r.key]=true
  if primary[r.key] then n=n+1 elseif not inherent(info,r.key) then random=random+1 end
 end
 if n~=2 and not (n==1 and info.loc=="INVTYPE_TRINKET") then return false end
 if random~=math.max(0,info.quality-1) then return false end
 local l=info.loc
 if (l:find("WEAPON",1,true) or l:find("RANGED",1,true) or l=="INVTYPE_THROWN") and not seen.dps then return false end
 if ({INVTYPE_HEAD=true,INVTYPE_SHOULDER=true,INVTYPE_CHEST=true,INVTYPE_ROBE=true,INVTYPE_WRIST=true,INVTYPE_HAND=true,INVTYPE_WAIST=true,INVTYPE_LEGS=true,INVTYPE_FEET=true,INVTYPE_SHIELD=true})[l] and not seen.armor then return false end
 -- Missing displayed numeric roll: review rather than assuming a stat absent.
 for _,line in ipairs(info.lines or {}) do
  local t=line:lower()
  if t:find("spell power",1,true) and not seen["spell power"] then return false end
  if t:match("^%s*%+%d") or t:match("^%s*%d+%%") then
   local found=false
   for _,r in ipairs(info.rolls) do if r.label and t:find(r.label:lower(),1,true) then found=true;break end end
   if not found then return false end
  end
 end
 return true
end
-- Score matching stats only, not unknown future affixes. Fixed native stats
-- enter the denominator only when explicitly selected (e.g. weapon SP/DPS).
function U.rate(info,p,cap)
 local m={matched=0,total=0,score=nil,natural=nil,ceiling=nil,approx=false,missing={},allowed=allowed(p,info),weighted=0,rankSum=0}
 local amount,roll,budget,n=0,0,0,0
 local _,typePreferred=typeMatches(p,info);m.typePreferred=typePreferred;m.good=0
 m.missing,m.blocked,m.partnerMissing=constraints(info,p)
 local requiredStrong=true;m.failures={}
 local highSecondary,highRequired=false,false
 for _,r in ipairs(info.rolls or {}) do
  local w=weight(p,r.key)
  local isPreferred=U.preferred(p,r.key)
  if U.category(p,r.key)=="Good" then m.good=m.good+1 end
  if not inherent(info,r.key) or isPreferred then
   m.total=m.total+1
   if isPreferred then
    m.matched=m.matched+1;m.rankSum=m.rankSum+w
    if knownRoll(r) then
     local c,known=cap(info,r);c=math.max(r.high,c or r.high)
     if c>0 then
      -- Negative rolls (e.g. Magic Find) are bounded at zero, not a high score.
      amount=amount+clamp(r.natural/c,0,1,0)*100
      budget=budget+clamp(r.high/c,0,1,0)*100
      roll=roll+naturalPct(r);n=n+1
      if not known then m.approx=true end
      if U.category(p,r.key)=="Required" then
       if naturalPct(r)<clamp(p.minRoll,0,100,65) then requiredStrong=false;m.failures[#m.failures+1]=string.format("%s roll %d%% below required %d%%",r.label or r.key,round(naturalPct(r)),p.minRoll or 65) end
       if r.high/c*100<clamp(p.minCeiling,0,100,80) then requiredStrong=false;m.failures[#m.failures+1]=string.format("%s range ceiling %d%% below required %d%%",r.label or r.key,round(r.high/c*100),p.minCeiling or 80) end
       if naturalPct(r)>=90 then highRequired=true end
      elseif not primary[r.key] and naturalPct(r)>=70 then highSecondary=true end
      m.weighted=m.weighted+(r.natural/c)*w
     else m.approx=true end
    else m.approx=true end
   end
  end
 end
 if n>0 then m.score=round(amount/n);m.natural=round(roll/n);m.ceiling=round(budget/n) end
 m.fit=m.total>0 and m.matched/m.total or 0
 m.grade=m.score and round(m.fit*m.score) or 0
 m.valid=m.allowed and #m.missing==0 and #m.blocked==0 and not m.partnerMissing and m.matched>0
 m.strong=m.valid and requiredStrong and m.score~=nil and m.fit*100>=clamp(p.minFit,1,100,60)
  and (m.natural or 0)>=clamp(p.minRoll,0,100,65)
  and (m.ceiling or 0)>=clamp(p.minCeiling,0,100,80)
 -- A lower rarity may have a strong existing base despite not yet rolling
 -- the desired secondary types; preserve if its existing rolls support it.
 local q=info.quality or 4
 m.unrolled=math.max(0,4-q)
 m.maxFit=(m.matched+m.unrolled)/math.max(1,m.total+m.unrolled)*100
 local potential=q<4 and (q==1 or highSecondary or highRequired) and m.valid and requiredStrong and m.score and m.natural>=clamp(p.minRoll,0,100,65)
  and m.ceiling>=clamp(p.minCeiling,0,100,80)
  and (m.matched+(4-q))/(math.max(1,m.total+(4-q)))*100>=clamp(p.minFit,1,100,60)
 m.potential=not not potential
 m.review=not m.strong and potential or false
 -- Keep a competitive candidate with less-than-perfect rolls for actual
 -- equip review; low preferred fit/low natural roll need not be saved.
 if m.valid and m.fit>=.5 and m.score and m.score>=85 and m.natural>=50 and (q==4 or highSecondary or highRequired) then m.review=true end
 -- A near-perfect required primary with some room to improve remains
 -- reviewable even when a newly counted acceptable partner has a low roll.
 if q<4 and m.valid and requiredStrong and highRequired and m.score and m.score>=80 and m.maxFit>=clamp(p.minFit,1,100,60) then m.review=true end
 -- The hammer is stricter than a colored review border: good present
 -- preferred rolls, strong fit, valid primaries, and credible room for
 -- an ideal finished item. No additional affix or upgrade is predicted.
 m.belowCraftLevel=(tonumber(p.minCraftLevel) or 0)>0 and (tonumber(info.level) or 0)<p.minCraftLevel
 m.craft=m.strong and q>=1 and q<4 and not m.belowCraftLevel and m.maxFit>=clamp(p.craftFit,1,100,80)
 if m.valid and m.score then
  if m.fit*100<clamp(p.minFit,1,100,60) then m.failures[#m.failures+1]=string.format("fit %d%% below %d%%",round(m.fit*100),p.minFit or 60) end
  if m.natural<clamp(p.minRoll,0,100,65) then m.failures[#m.failures+1]=string.format("mean preferred roll %d%% below %d%%",m.natural,p.minRoll or 65) end
  if m.ceiling<clamp(p.minCeiling,0,100,80) then m.failures[#m.failures+1]=string.format("mean range ceiling %d%% below %d%%",m.ceiling,p.minCeiling or 80) end
  if q<4 and m.maxFit<clamp(p.craftFit,1,100,80) then m.failures[#m.failures+1]=string.format("best-case craft fit %d%% below %d%%",round(m.maxFit),p.craftFit or 80) end
  if q<4 and m.belowCraftLevel then m.failures[#m.failures+1]="Below minimum crafting item level "..p.minCraftLevel end
 end
 return m
end
local function gold(info,s,cap,pair)
 local threshold=clamp(s.goldMin,90,100,95)
 local ceiling=clamp(s.goldCeiling,80,100,90)
 local high,uncertain=true,false
 local variable=0
 for _,r in ipairs(info.rolls or {}) do
  if not knownRoll(r) then return false,false,"Incomplete natural rolls" end
  if r.high>r.low then
   variable=variable+1
   if naturalPct(r)+.00001<threshold then return false,false end
  end
  if r.high>0 then
   local c,known=cap(info,r);c=math.max(r.high,c or r.high)
   if r.high/c*100<ceiling then high=false end
   if not known then uncertain=true end
  else uncertain=true end
 end
 if variable==0 then return false,false end
 local ratio,known=pair(info)
 if ratio and ratio*100<ceiling then high=false end
 if not ratio or not known then uncertain=true end
 local note=high and not uncertain and "Observed ceiling quality corroborated"
  or (not high and "At least one observed ceiling is lower than target" or "Ceiling evidence provisional")
 if s.strictGold and (not high or uncertain) then return false,true,note end
 return true,false,note
end
-- Read-only actual weighted score. Units are independent of rarity, item
-- level, and natural roll ceilings. Rank 0 is ignored; required primaries
-- are rank 10. Unit sizes are configurable per profile.
local defaultUnits={armor=100,health=10,mana=10}
function U.unit(p,k) return clamp(p.units and p.units[k],.01,100000,defaultUnits[k] or 1) end
function U.actualScore(values,p)
 local total=0
 for k,v in pairs(values or {}) do total=total+weight(p,k)*v/U.unit(p,k) end
 return total
end
local function totals(items)
 local out={}
 for _,i in ipairs(items or {}) do
  for _,r in ipairs(i.rolls or {}) do
   if type(r.value)=="number" then out[r.key]=(out[r.key] or 0)+r.value end
  end
 end
 return out
end
local function compatiblePrimary(info,p)
 if not allowed(p,info) then return false end
 local missing,blocked,partnerMissing=constraints(info,p)
 if #missing>0 or #blocked>0 or partnerMissing then return false end
 for k in pairs(info.by or {}) do if U.preferred(p,k) then return true end end
 return false
end
U.compatiblePrimary=compatiblePrimary
-- Actual eligibility is based on level and the native tooltip restriction
-- scan. A missing native check is not proof of usability.
function U.eligibility(info,level)
 if info.minLevel==nil or type(level)~="number" or level<=0 then return "manual","Level requirement not verified" end
 if info.equippable==false then return "manual","Client reports item is not equippable" end
 if info.restriction then return "manual",info.restriction end
 if not info.requirementsChecked then return "manual","Equip restrictions not verified" end
 if info.minLevel>level then return "future","Requires level "..info.minLevel end
 return "ok"
end
local function unique(info)
 local t=table.concat(info.lines or {}," "):lower()
 return t:find("unique%-equipped") or t:find("unique equipped",1,true)
end
-- Distinct complete configurations; unchanged items are omitted on both sides.
-- Special effects, sockets, incomplete values and uncertain global scaling
-- can be diagnosed here, but must never produce a definitive cyan arrow.
function U.compare(info,oldItems,newItems,p,opts)
 opts=opts or {}
 if not U.configured(p) or not U.compatiblePrimary(info,p) then return nil end
 local a,b=totals(newItems),totals(oldItems)
 local av,bv=U.actualScore(a,p),U.actualScore(b,p)
 local d={before=bv,after=av,delta=av-bv,percent=bv>0 and (av-bv)/bv*100 or nil,
  slot=opts.slot,oldItems=oldItems,newItems=newItems,deltas={},status="none"}
 local manual=opts.manual
 local future,globalGain
 local oldLinks,newLinks={},{}
 for _,x in ipairs(oldItems) do if x.link then oldLinks[x.link]=(oldLinks[x.link] or 0)+1 end end
 for _,x in ipairs(newItems) do if x.link then newLinks[x.link]=(newLinks[x.link] or 0)+1 end end
 local function unchanged(x)
  return x.link and oldLinks[x.link] and newLinks[x.link] and oldLinks[x.link]==newLinks[x.link]
 end
 for _,x in ipairs(newItems) do
  if not unchanged(x) then
  local status,why=U.eligibility(x,opts.level)
  if status=="manual" then manual=manual or why elseif status=="future" then future=future or why end
  if unique(x) then manual=manual or "Unique-equipped restriction requires review" end
  if not allowed(p,x) then manual=manual or "Companion weapon type excluded by profile" end
  local _,blocked=constraints(x,p);if #blocked>0 then return nil end
  end
 end
 for _,items in ipairs({oldItems,newItems}) do
  for _,x in ipairs(items) do
   if not unchanged(x) then
    if U.special(x) then manual=manual or "Special effect/socket/legendary trade-off"
    elseif not U.complete(x,true) then manual=manual or "Actual stat data incomplete" end
   end
  end
 end
 local keys={};for k in pairs(a) do keys[k]=true end;for k in pairs(b) do keys[k]=true end
 for k in pairs(keys) do
  local change=(a[k] or 0)-(b[k] or 0)
  if math.abs(change)>.001 then
   d.deltas[#d.deltas+1]={key=k,delta=change,rank=weight(p,k)}
   -- Global percentage effects can multiply the player's entire sheet.
   -- A configured rank alone cannot establish their current combat value.
   if weight(p,k)>0 and (k=="spirit%" or k=="armor%" or k:find("%% more ",1,false) or k=="% increased weapon damage") then
    manual=manual or "Weighted global modifier changed; verify character sheet";if change>0 then globalGain=true end
   end
  end
 end
 table.sort(d.deltas,function(x,y)return x.key<y.key end)
 if manual then
  d.reason=manual
  -- Do not turn every inferior off-build/low-roll item into a manual keep.
  -- A candidate which would gain weighted actual points is protected when
  -- the native check or special effect makes that gain inconclusive.
  if d.delta>.001 or globalGain or opts.manual=="Equipped reading pending" then d.status="manual" end
 elseif d.delta>.001 then
  d.status=future and "future" or "upgrade";d.reason=future
 end
 return d
end
function U.currentUpgrade(info,old,p,opts)
 if old and (info.link==old.link or (info.loc~=old.loc and not ((info.loc=="INVTYPE_CHEST" or info.loc=="INVTYPE_ROBE") and (old.loc=="INVTYPE_CHEST" or old.loc=="INVTYPE_ROBE")))) then return false,false end
 local d=U.compare(info,old and {old} or {},{info},p,opts)
 return d and d.status=="upgrade" or false,d and (d.status=="manual" or d.status=="future") or false,d
end
function U.bestComparison(best,d)
 if not d then return best end
 local rank={upgrade=4,future=3,manual=2,none=1}
 if not best or rank[d.status]>rank[best.status] or (rank[d.status]==rank[best.status] and d.delta>best.delta) then return d end
 return best
end
local function better(a,b)
 if not b then return true end
 if a.m.strong~=b.m.strong then return a.m.strong end
 if a.m.grade~=b.m.grade then return a.m.grade>b.m.grade end
 if a.m.rankSum~=b.m.rankSum then return a.m.rankSum>b.m.rankSum end
 if a.m.typePreferred~=b.m.typePreferred then return a.m.typePreferred end
 return a.id<b.id
end

-- Saved equipment identity is deliberately conservative. Full item payload
-- matches remain protected regardless of location or enabled-filter state.
-- Same base ID but changed payload is only a possible match, never automatic
-- rebinding. Different base IDs after crafting cannot be inferred.
U.gearSlots={[1]="Head",[2]="Neck",[3]="Shoulders",[5]="Chest",[6]="Waist",[7]="Legs",[8]="Feet",[9]="Wrists",[10]="Hands",[11]="Ring 1",[12]="Ring 2",[13]="Trinket 1",[14]="Trinket 2",[15]="Back",[16]="Main hand",[17]="Off hand",[18]="Ranged"}
function U.identity(link)
 if type(link)~="string" then return nil end
 return link:match("|H(item:[^|]+)|h") or link:match("^(item:[^|]+)$")
end
function U.savedCount(s,id)
 local n=0;for _ in pairs((s.savedSets or {})[id] or {})do n=n+1 end;return n
end
-- Only instantiated profiles can be removed: starter templates are immutable.
-- Never release saved/recent gear protection as a side effect of profile deletion.
function U.recentCount(s,id)
 local n=0
 for _,v in pairs(s.recent or {})do if type(v)=="table" and v.build==id then n=n+1 end end
 return n
end
function U.profileLabel(s,id)
 local p=s.profiles[id];if not p then return "Unknown build"end
 for other,v in pairs(s.profiles)do
  if other~=id and v.name==p.name then return p.name.." ["..id.."]"end
 end
 return p.name
end
function U.canDeleteProfile(s,id)
 if not s or not s.profiles or not s.profiles[id]then return false,"Profile no longer exists."end
 local n,found,activeFound=0,false,false
 local seen={}
 for _,pid in ipairs(s.order or {})do
  if s.profiles[pid] and not seen[pid] then
   seen[pid]=true;n=n+1
   if pid==id then found=true end
   if pid==s.active then activeFound=true end
  end
 end
 if not found then return false,"Profile is not in the build list."end
 if n<=1 then return false,"Keep at least one build profile."end
 if not activeFound then return false,"Choose a valid active build first."end
 if id==s.active then return false,"Activate a different build before deleting this profile."end
 local saved,recent=U.savedCount(s,id),U.recentCount(s,id)
 if saved>0 or recent>0 then
  return false,"Cannot delete: "..saved.." saved / "..recent.." recent protected item(s). Review View Set first."
 end
 return true
end
function U.deleteProfile(s,id)
 -- Recheck at commit time; the confirmation may have been left open.
 local ok,reason=U.canDeleteProfile(s,id)
 if not ok then return false,reason end
 s.profiles[id]=nil
 for i=#s.order,1,-1 do if s.order[i]==id then table.remove(s.order,i)end end
 -- Only an empty set can reach here. Other owners, observations, settings and
 -- recent links survive intact; retain lastWorn so a later unequip stays protected.
 if s.savedSets then s.savedSets[id]=nil end
 if s.lastWornBuild==id then s.lastWornBuild=nil end
 return true
end
function U.captureSet(s,id,getLink)
 if not s.profiles[id] or type(getLink)~="function" then return false,"No valid build or equipped data." end
 local items,keys={},{};local n=0
 for slot in pairs(U.gearSlots)do
  local link=getLink("player",slot)
  local key=U.identity(link)
  if key then items[slot]=link;keys[key]=true;n=n+1
  else
   local rawID;if GetInventoryItemID then rawID=GetInventoryItemID("player",slot)end
   local texture;if GetInventoryItemTexture then texture=GetInventoryItemTexture("player",slot)end
   if link or (tonumber(rawID) or 0)>0 or texture then return false,"Equipment not fully loaded (slot "..slot.."); retry." end
  end
 end
 if n==0 then return false,"No equipped gear found." end
 s.savedSets=s.savedSets or {};s.recent=s.recent or {}
 -- Replaced snapshot pieces remain in recent review until explicitly cleared.
 for _,link in pairs(s.savedSets[id] or {})do
  local key=U.identity(link)
  if key and not keys[key] then s.recent[key]={link=link,build=id} end
 end
 s.savedSets[id]=items;return true,n
end
function U.trackEquipped(s,getLink)
 if not s or type(getLink)~="function" then return false end
 s.lastWorn=s.lastWorn or {};s.recent=s.recent or {}
 local changed=false;local now,keys={},{}
 for slot in pairs(U.gearSlots)do
  local link=getLink("player",slot)
  local key=U.identity(link)
  if key then now[slot]=link;keys[key]=true end
 end
 -- Avoid mistaking a fully unloaded character for every item being removed.
 if not next(now) then return false end
 for slot,link in pairs(s.lastWorn)do
  local key=U.identity(link)
  if key and not keys[key] and not s.recent[key] then
   s.recent[key]={link=link,build=s.lastWornBuild};changed=true
  end
 end
 s.lastWorn=now;s.lastWornBuild=s.active
 return changed
end
function U.gearProtection(s,info)
 local key=U.identity(info and info.link)
 if not key then return nil end
 local id=key:match("^item:(%d+)")
 local exact,possible={},{}
 for pid,set in pairs(s.savedSets or {})do
  if s.profiles[pid] then
   for _,link in pairs(set)do
    local k=U.identity(link)
    if k==key then exact[pid]=true
    elseif id and k and k:match("^item:(%d+)")==id then possible[pid]=true end
   end
  end
 end
 local recent=(s.recent or {})[key]
 local r={ids={},possibleIds={},recent=recent~=nil,recentBuild=recent and recent.build}
 for _,pid in ipairs(s.order or {})do
  if exact[pid]then r.ids[#r.ids+1]=pid elseif possible[pid]then r.possibleIds[#r.possibleIds+1]=pid end
 end
 if #r.ids==0 and #r.possibleIds==0 and not r.recent then return nil end
 return r
end
function U.clearRecent(s,key)
 s.recent=s.recent or {};if key then s.recent[key]=nil else s.recent={} end
end

-- A data-only versioned profile code. Export settings, never inventory or
-- saved-set identity. Validate fields before adding a disabled new profile.
local function enc(v)return (tostring(v or ""):gsub("([^%w_.%-])",function(c)return string.format("%%%02X",string.byte(c))end)) end
local function dec(v)
 if v:gsub("%%[%x][%x]",""):find("%%") then return nil end
 local x=v:gsub("%%(%x%x)",function(c)return string.char(tonumber(c,16))end)
 if x:find("[%c]") then return nil end
 return x
end
local function split(v,sep)local a={};for x in (v..sep):gmatch("(.-)"..sep)do a[#a+1]=x end;return a end
local function checksum(v)local n=17;for i=1,#v do n=(n*31+v:byte(i))%65521 end;return string.format("%04X",n)end
local fields={"name","tag","color","partnerRequired","armorMode","armor","weaponMode","weapons","minFit","minRoll","minCeiling","craftFit","minCraftLevel"}
function U.exportBuild(p)
 local a={"HGA2"}
 for _,k in ipairs(fields)do local v=p[k];if k=="partnerRequired"then v=v and "1" or "0" elseif k=="minCraftLevel"then v=v or 0 end;a[#a+1]=enc(v) end
 local keys={};for _,map in ipairs({p.categories or {},p.weights or {},p.required or {},p.units or {}})do for k in pairs(map)do keys[k]=true end end
 local order={};for k in pairs(keys)do order[#order+1]=k end;table.sort(order)
 for _,k in ipairs(order)do a[#a+1]=table.concat({enc(k),enc(U.category(p,k)),enc((p.weights or {})[k] or 0),enc((p.units or {})[k] or U.unit(p,k))},",")end
 local body=table.concat(a,";");return body.."#"..checksum(body)
end
function U.decodeBuild(code)
 code=trim(code);if #code>24000 then return nil,"Build code too long." end
 local body,sum=code:match("^(.*)#(%x%x%x%x)$")
 if not body or checksum(body)~=sum:upper()then return nil,"Invalid or incomplete build code." end
 local sep=body:sub(1,5)=="HGA2;" and ";" or body:sub(1,5)=="HGA1|" and "|"
 if not sep then return nil,"Unsupported build code." end
 local a=split(body,sep)
 if #a<1+#fields or #a>1+#fields+200 then return nil,"Unsupported build code." end
 local p=U.newProfile("Imported build",palette[1])
 for i,k in ipairs(fields)do local v=dec(a[i+1]);if v==nil then return nil,"Invalid field." end;p[k]=v end
 if #p.name<1 or #p.name>32 or not validColor(p.color) or #p.tag>4 or safeTag(p.tag)~=p.tag then return nil,"Invalid name, tag or color." end
 p.name=safeName(p.name);p.color=validColor(p.color)
 if p.partnerRequired~="0" and p.partnerRequired~="1"then return nil,"Invalid partner setting." end
 p.partnerRequired=p.partnerRequired=="1"
 local modes={Ignore=true,Prefer=true,Require=true}
 if not modes[p.armorMode] or not modes[p.weaponMode] or not ({Any=true,Cloth=true,Leather=true,Mail=true,Plate=true})[p.armor] or #p.weapons>4000 or #p.weapons==0 then return nil,"Invalid gear preferences." end
 for _,k in ipairs({"minFit","minRoll","minCeiling","craftFit","minCraftLevel"})do
  local n=tonumber(p[k]);local lo=(k=="minFit" or k=="craftFit") and 1 or 0;local hi=k=="minCraftLevel" and 10000 or 100
  if not n or n~=n or n%1~=0 or n<lo or n>hi then return nil,"Invalid threshold: "..k end;p[k]=n
 end
 local seen={};local count=0
 for i=2+#fields,#a do
  local t=split(a[i],",");if #t~=4 then return nil,"Invalid stat record." end
  local k,c,w,u=dec(t[1]),dec(t[2]),tonumber(dec(t[3]) or ""),tonumber(dec(t[4]) or "")
  if not k or #k==0 or #k>100 or k:find("|",1,true) or seen[k] or not w or w~=w or w<0 or w>10 or w%1~=0 or not u or u~=u or u<.01 or u>100000 then return nil,"Invalid stat preference." end
  local valid=primary[k] and {Required=true,Acceptable=true,Ignore=true,Blacklist=true} or {Best=true,Good=true,Ignore=true,Blacklist=true}
  if not valid[c] then return nil,"Invalid stat category." end
  seen[k]=true;p.categories[k]=c;p.weights[k]=w;p.units[k]=u
  if c=="Required"then p.required[k]=true;count=count+1 end
 end
 if count>2 then return nil,"Too many required primaries." end
 return p
end
function U.importBuild(s,code)
 local p,err=U.decodeBuild(code);if not p then return nil,err end
 for k in pairs(p.categories)do s.catalog[k]=s.catalog[k] or catalog[k] or k end
 p.enabled=false;return U.add(s,p)
end
U.templates={
 {"DEFAULT TANK","TANK","438DE8",{"strength","stamina"},{},{"armor","armor%","defense rating","block","block value","shield block rating","dodge rating","parry rating"},{"hit","expertise rating","attack power"}},
 {"DEFAULT HEALER","HEAL","36C96D",{"spirit"},{"stamina","intellect"},{"healing","crit","haste","spell power","spirit%","% more bonus healing","% more critical healing"},{"mp5","magic find","spell damage","movement"}},
 {"DEFAULT CASTER DPS","CAST","AA76F2",{"intellect"},{"stamina","spirit"},{"spell power","spell damage","crit","haste","hit","% more critical damage"},{"mp5","spell penetration","magic find","movement"}},
 {"DEFAULT STR DPS","STR","E46D61",{"strength"},{"stamina","agility"},{"attack power","crit","hit","expertise rating","dps","% increased weapon damage"},{"haste","armor penetration rating","movement"}},
 {"DEFAULT AGI DPS","AGI","F29C3F",{"agility"},{"stamina","strength"},{"attack power","crit","hit","haste","dps","expertise rating"},{"armor penetration rating","movement"}},
 {"DEFAULT RANGED DPS","RNG","39B8B3",{"agility"},{"stamina","strength"},{"attack power","crit","hit","haste","dps"},{"armor penetration rating","movement"}},
}
function U.fromTemplate(s,index)
 local t=U.templates[index];if not t then return nil end
 local p=U.newProfile(t[1],t[3]);p.tag=t[2];p.templateID=index
 for i,c in ipairs({"Required","Acceptable","Best","Good"})do for _,k in ipairs(t[i+3])do U.setCategory(p,k,c) end end
 return U.add(s,p)
end

function U.evaluate(info,s,cap,pair,upgrade,equipped)
 local e={matches={},all={},state="pending",reason="Waiting for complete natural rolls.",haze=s.haze,advisorBorders=s.advisorBorders==true,equipped=equipped}
 if not info or not info.loc or not info.quality then return e end
 e.special=not not U.special(info)
 e.saved=U.gearProtection(s,info);e.profiles=s.profiles
 local complete=not e.special and U.complete(info)
 local allGold,near,note
 if complete then allGold,near,note=gold(info,s,cap,pair) end
 e.gold=allGold;e.goldNote=note
 local configured=0
 for _,id in ipairs(s.order or {}) do
  local p=s.profiles[id]
  if U.configured(p) then
   configured=configured+1
   local m=U.rate(info,p,cap)
   if not complete then
    m.score=nil;m.natural=nil;m.ceiling=nil;m.approx=true
    m.strong=false;m.review=false;m.craft=false
   end
   local entry={id=id,p=p,m=m}
   e.all[#e.all+1]=entry
   if id==s.active then e.active=entry end
   if m.strong or m.review then
    e.matches[#e.matches+1]=entry
    if better(entry,e.best) then e.best=entry end
    if m.craft and better(entry,e.craftBest) then e.craftBest=entry end
   end
  end
 end
 if not equipped and e.active and upgrade and not e.special and U.complete(info,true) then
  e.upgrade,e.tradeoff,e.comparison=upgrade(info,e.active.p)
  e.future=e.comparison and e.comparison.status=="future"
 end
 if e.saved then e.state="okay";e.reason="Saved set or previously equipped gear; excluded from scrap recommendations. Manual scrapping is still possible."
 elseif e.special then e.state="okay";e.reason="Protected legendary, artifact, socket, set or special effect; manual review."
 elseif allGold then e.state="gold";e.reason="Universal high natural rolls; "..note.."."
 elseif e.upgrade then e.state="upgrade";e.reason="Current weighted-stat upgrade for selected build: "..e.active.p.name.."."
 elseif not complete then
  e.state=#(info.rolls or {})==0 and "pending" or "okay"
  e.reason="Incomplete or uncertain natural rolls; do not scrap.";e.uncertain=true
 elseif e.best then
  e.state=e.best.m.strong and "profile" or "okay";e.reason=(e.best.m.strong and "Build-compatible retained base: " or "Build review: ")..e.best.p.name.."."
  if e.best.m.unrolled>0 then e.reason=e.reason.." "..e.best.m.unrolled.." unrolled Epic affix slot(s); no future affix assumed." end
 elseif e.tradeoff then e.state="okay";e.reason=e.future and "Potential future level upgrade; not currently usable." or "Actual comparison requires manual review."
 elseif near then e.state="okay";e.reason="All natural rolls exceptional; strict gold ceiling check not met. "..note.."."
 elseif configured==0 then e.state="okay";e.reason="No enabled build profile configured; no build-based scrap recommendation."
 else e.state="scrap";e.reason="No strong match across enabled build profiles at current rarity; advisory only." end
 e.display=(equipped and (e.active or e.best)) or (e.upgrade and e.active) or (not e.gold and e.craftBest) or e.best or e.active
 -- Tag is a qualifying build identity, not a label for unwanted gear.
 e.tagEntry=(e.upgrade and e.active) or (equipped and e.active) or (not e.gold and e.craftBest) or e.best
 if e.saved and (#e.saved.ids>0 or (e.saved.recentBuild and s.profiles[e.saved.recentBuild])) then
  local id=e.saved.ids[1] or e.saved.recentBuild;local p=s.profiles[id];local entry
  for _,x in ipairs(e.all)do if x.id==id then entry=x;break end end
  entry=entry or {id=id,p=p,m={matched=0,total=0}}
  e.tagEntry=entry;e.display=entry
 end
 if equipped and e.state=="scrap" then e.state="okay";e.reason="Equipped; low fit for enabled builds. Keep until replacement is verified." end
 -- One action symbol, independent of the border and the two ratings.
 if e.saved then e.action="saved"
 elseif e.special then e.action="protected"
 elseif e.upgrade and not equipped then e.action="upgrade"
 elseif e.gold then e.action="gold"
 elseif e.uncertain or e.state=="pending" then e.action="unknown"
 elseif not equipped and e.future then e.action="future"
 elseif not equipped and e.craftBest then e.action="craft"
 elseif not equipped and e.best and e.best.m.strong and info.quality==4 then e.action="keep"
 elseif e.state=="scrap" and not equipped then e.action="scrap"
 else e.action="review" end
 return e
end
local actionLabel={saved="SAVED GEAR - advisory lock",protected="PROTECTED - review special effect",upgrade="EQUIP - active weighted upgrade",gold="SAVE - exceptional natural rolls",unknown="WAIT - incomplete rolls",future="FUTURE - level requirement",craft="CRAFT - promising rarity upgrade",keep="KEEP - strong finished build match",scrap="SCRAP - advisory",review="REVIEW - no immediate action"}
function U.actionLabel(e) return e and actionLabel[e.action] end
function U.describe(e)
 if not e then return {} end
 local t={}
 if e.action then t[#t+1]=actionLabel[e.action] end
 if e.goldNote then t[#t+1]="Gold evidence: "..e.goldNote end
 if e.saved then
  local names={};for _,id in ipairs(e.saved.ids)do names[#names+1]=e.profiles and e.profiles[id].name or id end
  if #names>0 then t[#t+1]="Saved gear sets: "..table.concat(names,", ") end
  if #e.saved.possibleIds>0 then local possible={};for _,id in ipairs(e.saved.possibleIds)do possible[#possible+1]=(e.profiles[id] or {}).name or id end;t[#t+1]="Possible saved set link match: "..table.concat(possible,", ").." (same base ID; verify manually)." end
  if e.saved.recent then local p=e.saved.recentBuild and e.profiles[e.saved.recentBuild];t[#t+1]="Previously equipped"..(p and (": "..p.name) or "").."; clear review protection intentionally." end
 end
 if e.matches and #e.matches>0 then
  local strong,review={},{}
  for _,x in ipairs(e.matches) do
   local list=x.m.strong and strong or review;list[#list+1]=x.p.name
  end
  if #strong>0 then t[#t+1]="Strong builds: "..table.concat(strong,", ") end
  if #review>0 then t[#t+1]="Other builds to review: "..table.concat(review,", ") end
 end
 if e.upgrade then t[#t+1]="Current upgrade candidate for active profile: "..e.active.p.name end
 local d=e.comparison
 if d then
  local function names(items)
   local n={};for _,x in ipairs(items or {}) do n[#n+1]=x.name or "Unknown" end
   return #n>0 and table.concat(n," + ") or "(empty)"
  end
  t[#t+1]=string.format("Actual swap [%s]: %s -> %s",d.slot or "slot",names(d.oldItems),names(d.newItems))
  t[#t+1]=string.format("Weighted points %.1f -> %.1f (%+.1f%s); not DPS/HPS",d.before,d.after,d.delta,d.percent and string.format(", %+.1f%%",d.percent) or "")
  local changes={}
  for _,v in ipairs(d.deltas or {}) do changes[#changes+1]=string.format("%s %+.1f%s",v.key,v.delta,v.rank==0 and " (unweighted)" or "") end
  if #changes>0 then t[#t+1]="Actual stat changes: "..table.concat(changes,"; ") end
  if d.reason then t[#t+1]="Review: "..d.reason end
 end
 for _,x in ipairs(e.all or {}) do
  local m=x.m
  t[#t+1]=string.format("%s%s: %d/%d preferred | %s ceiling-relative | natural %s | range ceiling %s | %s",
   x.p.name,x==e.active and " (active)" or "",m.matched,m.total,m.score and ((m.approx and "~" or "")..m.score.."/100") or "--",
   m.natural and m.natural.."%" or "--",m.ceiling and m.ceiling.."%" or "--",
   not m.allowed and "type excluded" or #m.blocked>0 and ("blacklisted "..table.concat(m.blocked,", ")) or m.partnerMissing and "no acceptable second primary" or #m.missing>0 and ("missing required "..table.concat(m.missing,", ")) or m.craft and "strong crafting base" or m.strong and "strong fixed rolls" or m.review and (m.potential and "retained crafting review" or "review") or (e.special and "special effect; manual review" or "not a match"))
  if not e.special and not e.uncertain and m.valid and not m.craft and m.failures and #m.failures>0 then t[#t+1]="  Why no hammer/strong match: "..table.concat(m.failures,"; ") end
  if m.good and m.good>0 then t[#t+1]=string.format("  %d supporting stat(s); not counted as ideal fit.",m.good) end
  if m.unrolled and m.unrolled>0 and (m.strong or m.review) then
   t[#t+1]=string.format("  %d unrolled Epic affix slot(s); best-case fit %d/%d if all new affixes are preferred, not guaranteed.",m.unrolled,m.matched+m.unrolled,m.total+m.unrolled)
  end
 end
 return t
end

-- Tooltip presentation is separate from the full diagnostic export.
function U.tooltipRows(e,mode,equipped)
 local rows={}
 if not e or mode=="disabled" then return rows end
 local detailed=mode=="detailed"
 local function row(left,right,color,kind)rows[#rows+1]={left=left,right=right,color=color or "CCD7E4",kind=kind}end
 local function header(t)row(t,nil,"D6B34B","heading")end
 local function pct(v)return v~=nil and (v.."%") or "--"end
 local function quality(m)return m.score and ((m.approx and "~" or "")..m.score.."/100") or "N/A"end
 local function status(m)
  if not m.allowed then return "Type excluded" end
  if #m.blocked>0 then return "Blacklisted "..table.concat(m.blocked,", ")end
  if #m.missing>0 then return "Missing "..table.concat(m.missing,", ")end
  if m.partnerMissing then return "No acceptable primary partner"end
  if m.craft then return "Craft" end
  if m.strong then return "Strong match" end
  if m.review then return "Review" end
  if not m.score then return "Manual review" end
  return "Not a match"
 end
 local actionColors={saved="FFF2A0",protected="FFF2A0",upgrade="45DFFF",gold="F6D04B",craft="E2BA78",keep="55DB91",scrap="EF4444",review="FFD54F",unknown="B7BEC6",future="B7BEC6"}
 row("HoT Gear Advisor: "..(U.actionLabel(e) or "REVIEW"),nil,actionColors[e.action] or "B7BEC6","heading")
 if equipped then row("Equipped gear — retain until verified replacement.")end
 if e.saved then
  local ids={};for _,id in ipairs(e.saved.ids or {})do ids[#ids+1]=(e.profiles[id] or {}).name or id end
  if #ids>0 then row("Saved to: "..table.concat(ids,", "),nil,"FFF2A0")end
  local possible={};for _,id in ipairs(e.saved.possibleIds or {})do possible[#possible+1]=(e.profiles[id] or {}).name or id end
  if #possible>0 then row("Possible saved-set match: "..table.concat(possible,", ").."; verify item identity.",nil,"FFF2A0")end
  if e.saved.recent then local p=e.saved.recentBuild and e.profiles[e.saved.recentBuild];row("Previously equipped"..(p and (": "..p.name) or "").."; protected for review.",nil,"FFF2A0")end
 end
 if e.saved then row("Advisory lock only; manual scrapping is still possible.",nil,"FFF2A0")end
 if e.special and not e.saved then row("Special effect, legendary/artifact, socket or set — manual review.",nil,"FFF2A0")end
 if e.gold then row("Exceptional natural rolls — retain.",nil,"F6D04B")end
 local x=e.display or e.active
 local m=x and x.m
 if x and m then
  row(x.p.name..(x==e.active and " (active)" or ""),nil,x.p.color)
  if m.total and m.total>0 then
   row("Preferred stats",m.matched.."/"..m.total)
   row("Ceiling-relative quality",quality(m))
   if m.natural then row("Natural rolls",pct(m.natural))end
  end
  if not detailed and not e.saved and not e.special and not e.gold and e.action~="upgrade" then
   if e.action=="unknown" or e.action=="future" then row(e.reason or "Manual review.",nil,"FFD54F")
   elseif m.valid==false then row(status(m),nil,"FFD54F")
   elseif m.failures and #m.failures>0 then row(m.failures[1],nil,"FFD54F")end
  end
 end
 local d=e.comparison
 if d then
  if detailed then header("Equipment comparison")
   local function names(items)local n={};for _,it in ipairs(items or {})do n[#n+1]=it.name or "Unknown"end;return #n>0 and table.concat(n," + ") or "(empty)"end
   row((d.slot or "Slot")..": "..names(d.oldItems).." -> "..names(d.newItems))
   row("Weighted points",string.format("%.1f -> %.1f",d.before,d.after))
  end
  if d.percent then row("Active weighted change",string.format("%+.1f%%",d.percent),d.delta>0 and "70D6C7" or "F49A9A")
  else row("Active weighted change",string.format("%+.1f points",d.delta),d.delta>0 and "70D6C7" or "F49A9A")end
  if d.reason then row(d.reason,nil,"FFD54F")end
  if detailed then
   local changes={};for _,v in ipairs(d.deltas or {})do changes[#changes+1]=string.format("%s %+.1f%s",v.key,v.delta,v.rank==0 and " (unweighted)" or "")end
   if #changes>0 then row("Actual stats: "..table.concat(changes,"; "))end
   row("Weighted comparison, not predicted DPS/HPS.",nil,"9DACBD")
  end
 end
 local strong,review={},{}
 for _,v in ipairs(e.matches or {})do if not x or x.id~=v.id then local a=v.m.strong and strong or review;a[#a+1]=v.p.name end end
 if #strong>0 and not detailed then row("Also strong: "..table.concat(strong,", "),nil,"70D6C7")end
 if #review>0 and not detailed then row("Also review: "..table.concat(review,", "),nil,"FFD54F")end
 if detailed then
  header("Build compatibility")
  for _,v in ipairs(e.all or {})do
   local a=v.m;row(v.p.name..(v==e.active and " (active)" or ""),status(a),v.p.color)
   row("  "..a.matched.."/"..a.total.." preferred",quality(a).." quality")
   if a.natural or a.ceiling then row("  Natural roll / range ceiling",pct(a.natural).." / "..pct(a.ceiling))end
   if not e.special and not e.uncertain and a.score and a.valid and not a.craft and a.failures and #a.failures>0 then row("  "..table.concat(a.failures,"; "),nil,"FFD54F")end
   if a.good and a.good>0 then row("  "..a.good.." supporting stat(s); not ideal.",nil,"9DACBD")end
   if a.unrolled and a.unrolled>0 and (a.strong or a.review)then row("  "..a.unrolled.." unrolled affix slot(s); best-case "..(a.matched+a.unrolled).."/"..(a.total+a.unrolled)..", not guaranteed.",nil,"9DACBD")end
  end
  if e.goldNote then row(e.goldNote,nil,"F6D04B")end
 end
 if not x and not e.saved and not e.special and not e.gold then row(e.reason or "Manual review.")end
 return rows
end
function U.statRows(info)
 local rows={};local sum,n,incomplete=0,0,false
 for _,r in ipairs(info and info.rolls or {})do
  if type(r.low)=="number" and type(r.high)=="number" and type(r.value)=="number"then
   local p=r.percent
   local text=string.format("%g-%g",r.low,r.high)
   local color="B7BEC6"
   if type(p)=="number" then
    local rounded=round(clamp(p,0,100,0));local filled=round(rounded*48/100)
    local asset=rounded>=90 and "orange" or rounded>=70 and "purple" or rounded>=50 and "blue" or rounded>=25 and "green" or "gray"
    color=({orange="F29C38",purple="AA76F2",blue="438DE8",green="59C978",gray="AAB1BC"})[asset]
    local function bar(name,width)if width<=0 then return "" end;return "|TInterface\\AddOns\\HoTGearAdvisor\\Media\\roll_"..name..".tga:7:"..width.."|t"end
    text=text.."  "..bar(asset,filled)..bar("track",48-filled).."  "..(r.estimated and "~" or "")..string.format("%3d%%",rounded)
    if knownRoll(r) and r.high>r.low then sum=sum+p;n=n+1 else incomplete=true end
   elseif r.high==r.low and knownRoll(r)then text=text.."  fixed"
   else text=text.."  --";incomplete=true end
   rows[#rows+1]={left=(r.label or r.key).." "..string.format("%g",r.value),right=text,color=color}
  else incomplete=true end
 end
 return rows,n>0 and round(sum/n) or nil,incomplete
end
function U.renderTooltip(tip,info,e,s,equipped)
 local mode=s.tooltipMode or "simple"
 local function add(row)
  local r,g,b=U.rgb(row.color)
  if row.right and tip.AddDoubleLine then tip:AddDoubleLine(row.left,row.right,.78,.84,.92,r,g,b)
  elseif row.right then tip:AddLine(row.left..": "..row.right,r,g,b,true)
  else tip:AddLine(row.left,r,g,b,true)end
 end
 if mode~="disabled" then
  tip:AddLine(" ")
  for _,row in ipairs(U.tooltipRows(e,mode,equipped))do add(row)end
 end
 if s.statAnalysis then
  tip:AddLine(" ");tip:AddLine("HoT Gear Advisor - Stat Analysis",.95,.82,.35)
  local rows,average,partial=U.statRows(info)
  for _,row in ipairs(rows)do add(row)end
  if info and (info.improvement or 0)>0 then tip:AddLine("Displayed values include improvement. Roll % uses natural values; ~ = estimated.",.72,.76,.81,true)end
  if average then add({left=partial and "Known natural rolls (partial)" or "Natural roll average (shown ranges)",right=average.."%",color="D6B34B"})end
  if #rows==0 then tip:AddLine("Roll ranges unavailable; wait for server data.",.72,.76,.81,true)end
  if mode=="disabled" and e and e.display and e.display.m and e.display.m.total>0 then
   local m=e.display.m
   add({left="Preferred stat types",right=m.matched.."/"..m.total,color="CCD7E4"})
   if m.score then add({left="Ceiling-relative quality",right=(m.approx and "~" or "")..m.score.."/100",color="CCD7E4"})end
  end
 end
end

-- Native, noninteractive icon overlays. Independent of legacy TBag textures;
-- no click/drag interception. Full-link cache and mapping remain in core.
U.frames=setmetatable({}, {__mode="k"})
U.equippedFrames=setmetatable({}, {__mode="k"})
function U.hide(button,equipped)
 local f=(equipped and U.equippedFrames or U.frames)[button];if f then f:Hide() end
end
-- Keep the guide and live item overlays identical. No new image assets needed.
function U.drawBadge(f,action,size,compact,equipped,color)
 local offset=equipped and 16 or 2
 if not f.mark then f.mark=f:CreateFontString(nil,"OVERLAY","GameFontNormal");f.mark:SetPoint("TOPRIGHT",f,"TOPRIGHT",-3,-3)end
 local marker=action=="unknown" and "?" or action=="protected" and "!" or action=="future" and "L" or action=="review" and not equipped and "?" or ""
 f.mark:ClearAllPoints();f.mark:SetPoint("TOPRIGHT",f,"TOPRIGHT",-3,-offset-1)
 f.mark:SetText(marker)
 local mr,mg,mb=U.rgb(action=="review" and "FFD54F" or action=="unknown" and "B7BEC6" or action=="protected" and "FFF2A0" or action=="future" and "B7BEC6" or color)
 f.mark:SetTextColor(mr,mg,mb)
 if f.mark.GetFont and f.mark.SetFont then local font=f.mark:GetFont();if font then f.mark:SetFont(font,size<12 and 9 or 11,"OUTLINE")end end
 if not f.markBack then f.markBack=f:CreateTexture(nil,"ARTWORK");f.markBack:SetPoint("TOPRIGHT",f,"TOPRIGHT",-2,-2);f.markBack:SetWidth(9);f.markBack:SetHeight(11);f.markBack:SetTexture(.025,.035,.045,.70) end
 f.markBack:ClearAllPoints();f.markBack:SetPoint("TOPRIGHT",f,"TOPRIGHT",-2,-offset)
 if marker~="" and not compact then f.mark:Show();f.markBack:Show()else f.mark:Hide();f.markBack:Hide()end
 if not f.actionIcon then f.actionIcon=f:CreateTexture(nil,"OVERLAY");f.actionIcon:SetPoint("TOPRIGHT",f,"TOPRIGHT",-2,-2) end
 f.actionIcon:ClearAllPoints();f.actionIcon:SetPoint("TOPRIGHT",f,"TOPRIGHT",-2,-offset)
 f.actionIcon:SetWidth(size);f.actionIcon:SetHeight(size)
 local asset=({craft="hammer",keep="keep",gold="star"})[action]
 if asset then f.actionIcon:SetTexture("Interface\\AddOns\\HoTGearAdvisor\\Media\\"..asset..".tga");f.actionIcon:Show() else f.actionIcon:Hide() end
 if not f.arrow then f.arrow={};for i=1,7 do f.arrow[i]=f:CreateTexture(nil,i==1 and "BACKGROUND" or i==2 and "BORDER" or "OVERLAY") end end
 if action=="upgrade" then
  local sc=size/16
  local function rect(i,x,y,ww,hh,rr,gg,bb,aa)
   local t=f.arrow[i];if t.ClearAllPoints then t:ClearAllPoints() end
   t:SetPoint("TOPLEFT",f,"TOPRIGHT",-size-2+x*sc,-offset-y*sc);t:SetWidth(ww*sc);t:SetHeight(hh*sc);t:SetTexture(rr,gg,bb,aa);t:Show()
  end
  rect(1,0,0,16,16,.18,.66,.82,1);rect(2,1,1,14,14,.035,.075,.105,.98)
  rect(3,7,2,2,2,.35,.87,1,1);rect(4,5,4,6,2,.35,.87,1,1)
  rect(5,3,6,10,2,.35,.87,1,1);rect(6,2,8,12,2,.35,.87,1,1);rect(7,6,10,4,4,.35,.87,1,1)
 else for _,t in ipairs(f.arrow) do t:Hide() end end
 if not f.lock and action=="saved" then f.lock={};for i=1,8 do f.lock[i]=f:CreateTexture(nil,i==1 and "BACKGROUND" or i==2 and "BORDER" or "OVERLAY")end end
 if action=="saved" then
  local sc=size/16
  local function rect(i,x,y,ww,hh,r,g,b,a)
   local t=f.lock[i];if t.ClearAllPoints then t:ClearAllPoints()end
   t:SetPoint("TOPLEFT",f,"TOPRIGHT",-size-2+x*sc,-offset-y*sc);t:SetWidth(ww*sc);t:SetHeight(hh*sc);t:SetTexture(r,g,b,a);t:Show()
  end
  rect(1,0,0,16,16,.8,.7,.46,1);rect(2,1,1,14,14,.035,.075,.105,.98)
  rect(3,5,3,6,2,.96,.87,.67,1);rect(4,4,4,2,5,.96,.87,.67,1);rect(5,10,4,2,5,.96,.87,.67,1)
  rect(6,3,8,10,6,.96,.87,.67,1);rect(7,7,10,2,2,.16,.12,.055,1);rect(8,7.5,12,1,1,.16,.12,.055,1)
 elseif f.lock then for _,t in ipairs(f.lock)do t:Hide()end end
end
function U.paint(button,e,style,equipped)
 local pool=equipped and U.equippedFrames or U.frames
 if not button or not e or style=="none" then if button then U.hide(button,equipped) end;return end
 local w,h=button:GetWidth(),button:GetHeight()
 if not w or not h or w<15 or h<15 then U.hide(button,equipped);return end
 local f=pool[button]
 if not f then
  f=CreateFrame("Frame",nil,button);f:SetAllPoints(button);f:EnableMouse(false);pool[button]=f
  f.edge={}
  local function edge(a,b,axis)
   local t=f:CreateTexture(nil,"OVERLAY");t:SetPoint(a,f,a,0,0);t:SetPoint(b,f,b,0,0)
   if axis=="h" then t:SetHeight(2) else t:SetWidth(2) end
   f.edge[#f.edge+1]=t
  end
  edge("TOPLEFT","TOPRIGHT","h");edge("BOTTOMLEFT","BOTTOMRIGHT","h")
  edge("TOPLEFT","BOTTOMLEFT","v");edge("TOPRIGHT","BOTTOMRIGHT","v")
  f.haze=f:CreateTexture(nil,"BACKGROUND");f.haze:SetAllPoints(f)
  f.slash=f:CreateTexture(nil,"ARTWORK")
  f.slash:SetAllPoints(f);f.slash:SetTexture("Interface\\AddOns\\HoTGearAdvisor\\Media\\slash.tga")
  f.left=f:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall");f.left:SetPoint("BOTTOMLEFT",f,"BOTTOMLEFT",2,1)
  f.right=f:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall");f.right:SetPoint("BOTTOMRIGHT",f,"BOTTOMRIGHT",-2,1)
  for _,t in ipairs({f.left,f.right}) do if t.GetFont and t.SetFont then local font=t:GetFont();if font then t:SetFont(font,8,"OUTLINE") end end end
  f.back=f:CreateTexture(nil,"ARTWORK");f.back:SetPoint("BOTTOMLEFT",f,"BOTTOMLEFT",1,1);f.back:SetPoint("BOTTOMRIGHT",f,"BOTTOMRIGHT",-1,1)
  f.back:SetHeight(8);f.back:SetTexture(.02,.03,.04,.45)
  f.tag=f:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall");f.tag:SetPoint("TOPLEFT",f,"TOPLEFT",2,-2)
  if f.tag.GetFont and f.tag.SetFont then local font=f.tag:GetFont();if font then f.tag:SetFont(font,8,"OUTLINE") end end
  f.mark=f:CreateFontString(nil,"OVERLAY","GameFontNormal");f.mark:SetPoint("TOPRIGHT",f,"TOPRIGHT",-3,-3)
  f.extra=f:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall");f.extra:SetPoint("TOPLEFT",f,"TOPLEFT",2,-12)
  f.more=f:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall");f.more:SetPoint("TOPRIGHT",f,"TOPRIGHT",-2,-18)
  f.goldExtra=f:CreateTexture(nil,"OVERLAY");f.goldExtra:SetPoint("TOPRIGHT",f,"TOPRIGHT",-2,-18);f.goldExtra:SetSize(9,9);f.goldExtra:SetTexture("Interface\\AddOns\\HoTGearAdvisor\\Media\\star.tga")

 end
 f:SetFrameLevel((button:GetFrameLevel() or 0)+15)
 local tag=e.tagEntry
 local color=e.gold and "F6D04B" or e.special and "FFF2A0" or (e.upgrade and tag and tag.p.color) or (tag and tag.p.color and e.best and tag.p.color) or (e.saved and tag and tag.p.color) or "9BA8B8"
 if equipped and not e.gold and not e.special then color=(tag and (tag.m.strong or tag.m.review) and tag.p.color) or "9BA8B8" end
 if not e.gold and not e.special and not e.upgrade then
  if e.state=="pending" then color="999999" elseif e.state=="scrap" and not equipped then color="E34242" end
 end
 local r,g,b=U.rgb(color)
 for _,t in ipairs(f.edge) do t:SetTexture(r,g,b,1);if e.advisorBorders==true or style=="border" then t:Show()else t:Hide()end end
 if e.haze and tag and not e.special and e.state~="scrap" then
  local rr,gg,bb=U.rgb(tag.p.color);f.haze:SetTexture(rr,gg,bb,.17);f.haze:Show()
 else f.haze:Hide() end
 if e.state=="scrap" and not equipped then f.slash:Show() else f.slash:Hide() end
 local x=e.display and e.display.m
 local compact=style=="border" or w<27 or h<27
 if x and x.total>0 and not compact and not e.uncertain and (not equipped or h>=34) then
  f.left:SetText(x.matched.."/"..x.total);f.right:SetText(x.score and ((x.approx and "~" or "")..x.score) or "--")
  local size=w<36 and 7 or 8
  for _,t in ipairs({f.left,f.right}) do if t.GetFont and t.SetFont then local font=t:GetFont();if font then t:SetFont(font,size,"OUTLINE") end end end
  f.left:Show();f.right:Show();f.back:Show()
 else f.left:Hide();f.right:Hide();f.back:Hide() end
 if tag and not compact then
  f.tag:ClearAllPoints();f.tag:SetPoint("TOPLEFT",f,"TOPLEFT",2,equipped and -16 or -2)
  f.tag:SetText(U.tag(tag.p));local rr,gg,bb=U.rgb(tag.p.color);f.tag:SetTextColor(rr,gg,bb)
  if f.tag.GetFont and f.tag.SetFont then local font=f.tag:GetFont();if font then f.tag:SetFont(font,w<36 and 7 or 8,"OUTLINE") end end
  f.tag:Show()
 else f.tag:Hide() end
 local action=e.action or (e.upgrade and "upgrade") or (e.gold and "gold") or (e.special and "protected") or ((e.uncertain or e.state=="pending") and "unknown") or (e.future and "future") or (e.state=="scrap" and "scrap") or "review"
 if equipped and (action=="upgrade" or action=="craft" or action=="scrap") then action="review" end
 local size=math.max(9,math.min(equipped and 11 or 12,math.floor(math.min(w,h)*.32)))
 U.drawBadge(f,action,size,compact,equipped,color)
 local seen={};local count=0
 if tag then seen[tag.id]=true end
 for _,match in ipairs(e.matches or {})do if not seen[match.id] then seen[match.id]=true;count=count+1 end end
 if e.saved then for _,id in ipairs(e.saved.ids or {})do if not seen[id] then seen[id]=true;count=count+1 end end end
 if e.gold and action~="gold" and not compact and not equipped then f.goldExtra:Show()else f.goldExtra:Hide()end
 if tag and count>0 and not compact and not equipped then
  local font=f.extra.GetFont and f.extra:GetFont();if font and f.extra.SetFont then f.extra:SetFont(font,w<36 and 6 or 7,"OUTLINE")end
  f.extra:SetText("+"..count);f.extra:SetTextColor(.82,.86,.91);f.extra:Show()
 else f.extra:Hide()end
 f.more:Hide()
 f:Show()
end

-- Native settings. A single reusable drop-down with paged options avoids
-- depending on third-party libraries or a particular Blizzard menu version.
function U.menu(anchor,choices,onSelect)
 if U.popup and U.popup:IsShown() and U.popup.anchor==anchor then U.popup:Hide();return end
 local f=U.popup
 if not f then
  f=CreateFrame("Frame",nil,UIParent);U.popup=f
  f:SetFrameStrata("TOOLTIP");f:EnableMouse(true)
  f:SetBackdrop({bgFile="Interface\\Buttons\\WHITE8X8",edgeFile="Interface\\Tooltips\\UI-Tooltip-Border",edgeSize=12,insets={left=3,right=3,top=3,bottom=3}})
  f:SetBackdropColor(.035,.065,.085,.99);f:SetBackdropBorderColor(.34,.73,.74,1)
  f.rows={}
  for i=1,12 do
   local b=CreateFrame("Button",nil,f,"UIPanelButtonTemplate");b:SetSize(210,22);b:SetPoint("TOPLEFT",f,"TOPLEFT",5,-5-(i-1)*23);f.rows[i]=b
  end
  f.prev=CreateFrame("Button",nil,f,"UIPanelButtonTemplate");f.prev:SetSize(100,22);f.prev:SetText("Previous");f.prev:SetPoint("BOTTOMLEFT",f,"BOTTOMLEFT",5,5)
  f.next=CreateFrame("Button",nil,f,"UIPanelButtonTemplate");f.next:SetSize(100,22);f.next:SetText("Next");f.next:SetPoint("BOTTOMRIGHT",f,"BOTTOMRIGHT",-5,5)
 end
 f.anchor=anchor;if f.ClearAllPoints then f:ClearAllPoints() end
 f:SetPoint("TOPLEFT",anchor,"BOTTOMLEFT",0,-2)
 if f.SetClampedToScreen then f:SetClampedToScreen(true) end
 local page=1
 local function render()
  local count=math.min(12,#choices-(page-1)*12);f:SetSize(220,10+math.max(1,count)*23+(#choices>12 and 27 or 0))
  for i,b in ipairs(f.rows) do
   local x=choices[(page-1)*12+i]
   if x then b:SetText(x.label);b:SetScript("OnClick",function()f:Hide();onSelect(x.value)end);b:Show() else b:Hide() end
  end
  if #choices>12 then f.prev:Show();f.next:Show() else f.prev:Hide();f.next:Hide() end
 end
 f.prev:SetScript("OnClick",function()page=math.max(1,page-1);render()end)
 f.next:SetScript("OnClick",function()page=math.min(math.ceil(#choices/12),page+1);render()end)
 render();U.escapeShow(f)
end
local function choices(values)
 local t={};for _,v in ipairs(values) do t[#t+1]={label=v,value=v} end;return t
end
local tips={
 Required="Must be present. If two are selected, both must appear (single-primary trinkets are an exception). Required natural rolls must meet Roll %.",
 Acceptable="Preferred alternative primary; counts toward the left-hand ideal fit number.",
 Best="Counts as an ideal stat and contributes weighted points to equipment comparison.",
 Good="Supports the build and adds weighted points, but does not count as ideal. Four ideal stats plus one Good stat show 4/5.",
 Ignore="No weight and not ideal; does not disqualify an item.",
 Blacklist="Rejects the item for this build alone. Other builds and saved, exceptional or special gear remain protected.",
}
function U.tip(frame,title,body)
 if not frame or type(frame.SetScript)~="function" then return end
 frame:SetScript("OnEnter",function(self)
  if not GameTooltip or not GameTooltip.SetOwner then return end
  GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
  local t,b=title,body;if type(title)=="function"then t,b=title() end
  GameTooltip:AddLine(t or "HoT Gear Advisor",.95,.82,.35)
  GameTooltip:AddLine(b or "",1,1,1,true);GameTooltip:Show()
 end)
 frame:SetScript("OnLeave",function()if GameTooltip and GameTooltip.Hide then GameTooltip:Hide()end end)
end
-- One native Escape target. Do NOT re-show it during OnHide: a client may
-- call CloseSpecialWindows repeatedly in the same Escape dispatch. Re-arm on
-- the next frame, after the dispatch ends. No global key / frame hooks.
U.escapeStack={}
local escapeStrata={BACKGROUND=1,LOW=2,MEDIUM=3,HIGH=4,DIALOG=5,FULLSCREEN=6,FULLSCREEN_DIALOG=7,TOOLTIP=8}
function U.escapeTop()
 local a=U.escapeStack
 local best,bestStrata,bestLevel
 for i=#a,1,-1 do
  local f=a[i]
  if not f:IsShown() then table.remove(a,i)
  else
   -- Different strata can place a guide/confirmation above an editor even if
   -- the editor was re-opened more recently. Prefer native visual order when
   -- available; reverse stack order breaks ties or handles older APIs.
   local strata=f.GetFrameStrata and escapeStrata[f:GetFrameStrata()] or 0
   local level=f.GetFrameLevel and f:GetFrameLevel() or 0
   if not best or strata>bestStrata or (strata==bestStrata and strata>0 and level>bestLevel)then
    best,bestStrata,bestLevel=f,strata,level
   end
  end
 end
 return best
end
function U.escapeSync()
 local f=U.escapeFrame
 if not f then return end
 if not U.escapePending and U.escapeTop() then
  if not f:IsShown() then f:Show()end
 elseif f:IsShown() then
  U.escapeGuard=true;f:Hide();U.escapeGuard=false
 end
end
function U.escapeRequest(owner)
 if U.escapePending then return end
 local top=U.escapeTop()
 if not top then
  if owner and owner:IsShown() then owner:Hide()end
  return
 end
 U.escapePending=true
 -- Keep the sentinel hidden throughout this key dispatch, including if an
 -- edit box separately received OnEscapePressed.
 U.escapeSync()
 top:Hide()
 U.escapeRearm:Show()
end
function U.escapeBindEdit(edit,owner)
 edit:SetScript("OnEscapePressed",function(self)
  self:ClearFocus();U.escapeRequest(owner)
 end)
end
function U.escapeInit()
 if U.escapeFrame then return end
 local f=CreateFrame("Frame","HoTGearAdvisorEscapeTarget",UIParent)
 f:SetSize(1,1);f:SetPoint("TOPLEFT",UIParent,"TOPLEFT",0,0);f:EnableMouse(false);f:Hide()
 U.escapeFrame=f
 local rearm=CreateFrame("Frame",nil,UIParent)
 rearm:SetSize(1,1);rearm:SetPoint("TOPLEFT",UIParent,"TOPLEFT",0,0);rearm:EnableMouse(false);rearm:Hide()
 U.escapeRearm=rearm
 rearm:SetScript("OnUpdate",function(self)
  self:Hide();U.escapePending=false;U.escapeSync()
 end)
 UISpecialFrames=UISpecialFrames or {}
 local found=false;for _,name in ipairs(UISpecialFrames)do if name=="HoTGearAdvisorEscapeTarget" then found=true end end
 if not found then UISpecialFrames[#UISpecialFrames+1]="HoTGearAdvisorEscapeTarget"end
 f:SetScript("OnHide",function()
  -- Hiding the whole game UI is not an Escape request.
  if U.escapeGuard or (UIParent and UIParent.IsShown and not UIParent:IsShown())then return end
  U.escapeRequest()
 end)
end
function U.escapeShow(f)
 U.escapeInit()
 if not f.hgaEscape then
  f.hgaEscape=true
  local function hidden(self)
   for i=#U.escapeStack,1,-1 do if U.escapeStack[i]==self then table.remove(U.escapeStack,i)end end
   U.escapeSync()
  end
  if f.HookScript then f:HookScript("OnHide",hidden)
  else local prior=f.GetScript and f:GetScript("OnHide");f:SetScript("OnHide",function(self)if prior then prior(self)end;hidden(self)end)end
 end
 for i=#U.escapeStack,1,-1 do if U.escapeStack[i]==f then table.remove(U.escapeStack,i)end end
 U.escapeStack[#U.escapeStack+1]=f;f:Show();if f.Raise then f:Raise()end;U.escapeSync()
end
local function panel(title,w,h)
 local f=CreateFrame("Frame",nil,UIParent);f:Hide();f:SetSize(w,h);f:SetPoint("CENTER");f:SetFrameStrata("TOOLTIP")
 f:SetBackdrop({bgFile="Interface\\Buttons\\WHITE8X8",edgeFile="Interface\\Tooltips\\UI-Tooltip-Border",edgeSize=14,insets={left=4,right=4,top=4,bottom=4}})
 f:SetBackdropColor(.035,.065,.085,.99);f:SetBackdropBorderColor(.34,.73,.74,1);f:EnableMouse(true)
 if f.SetClampedToScreen then f:SetClampedToScreen(true)end
 CreateFrame("Button",nil,f,"UIPanelCloseButton"):SetPoint("TOPRIGHT",f,"TOPRIGHT",-3,-3)
 local t=f:CreateFontString(nil,"OVERLAY","GameFontNormalLarge");t:SetPoint("TOPLEFT",f,"TOPLEFT",16,-14);t:SetText(title)
 return f
end
local function pLabel(f,text,x,y,w)
 local a=f:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall");a:SetPoint("TOPLEFT",f,"TOPLEFT",x,y);a:SetText(text or "")
 if w then a:SetWidth(w);a:SetJustifyH("LEFT")end;return a
end
local function pButton(f,text,x,y,w,fn)
 local b=CreateFrame("Button",nil,f,"UIPanelButtonTemplate");b:SetSize(w,23);b:SetPoint("TOPLEFT",f,"TOPLEFT",x,y);b:SetText(text);if fn then b:SetScript("OnClick",fn)end;return b
end
function U.scrollTo(sc,value)
 local max=0
 if sc.GetVerticalScrollRange then max=tonumber((sc:GetVerticalScrollRange())) or 0 end
 local child=sc.hgaChild
 if child and child.GetHeight and sc.GetHeight then max=math.max(max,(child:GetHeight() or 0)-(sc:GetHeight() or 0))end
 max=math.max(0,max)
 local v=clamp(value,0,max,0);sc.hgaPosition=v
 if sc.SetVerticalScroll then sc:SetVerticalScroll(v)end
 local bar=sc.hgaBar
 if bar and bar.SetMinMaxValues then bar:SetMinMaxValues(0,max);if bar.SetValue and (not bar.GetValue or bar:GetValue()~=v)then bar:SetValue(v)end end
end
function U.scrollRefresh(sc,child,reset)
 if not sc then return end
 if child then sc.hgaChild=child end
 if sc.UpdateScrollChildRect then sc:UpdateScrollChildRect()end
 local y=reset and 0 or ((sc.GetVerticalScroll and sc:GetVerticalScroll()) or sc.hgaPosition or 0)
 U.scrollTo(sc,y)
end
function U.makeScroll(parent,name)
 local sc=CreateFrame("ScrollFrame",name,parent,"UIPanelScrollFrameTemplate")
 sc.hgaBar=_G[name.."ScrollBar"] or sc.ScrollBar
 if sc.EnableMouseWheel then sc:EnableMouseWheel(true)end
 sc:SetScript("OnMouseWheel",function(self,delta)
  local y=(self.GetVerticalScroll and self:GetVerticalScroll()) or self.hgaPosition or 0
  U.scrollTo(self,y-36*delta)
 end)
 for _,entry in ipairs({{"ScrollUpButton",-32},{"ScrollDownButton",32}})do
  local b=_G[name.."ScrollBar"..entry[1]]
  if b and b.SetScript then local delta=entry[2];b:SetScript("OnClick",function()local y=(sc.GetVerticalScroll and sc:GetVerticalScroll()) or sc.hgaPosition or 0;U.scrollTo(sc,y+delta)end)end
 end
 if sc.HookScript then sc:HookScript("OnShow",function(self)U.scrollRefresh(self)end)end
 return sc
end
function U.tooltipSettings(s,onChange)
 local f=U.tooltipPanel
 if not f then
  f=panel("Tooltip settings",460,249);U.tooltipPanel=f;f.buttons={}
  pLabel(f,"Advisor tooltip mode",16,-45,420)
  for i,mode in ipairs({"simple","detailed","disabled"})do
   local names={simple="Simplified",detailed="Detailed",disabled="Disabled"}
   local b=pButton(f,names[mode],16+(i-1)*142,-65,138,function()f.mode=mode;f.update()end);f.buttons[mode]=b
  end
  f.detail=pLabel(f,"",16,-98,420)
  f.stats=CreateFrame("CheckButton",nil,f,"UICheckButtonTemplate");f.stats:SetSize(23,23);f.stats:SetPoint("TOPLEFT",f,"TOPLEFT",16,-141)
  pLabel(f,"Show Stat Analysis",42,-146,400)
  U.tip(f.stats,"Show Stat Analysis","Independent range/roll breakdown. Disable if another addon already provides it.")
  pLabel(f,"Uses game tooltip ranges, no other addon required. Complete /hgear exports remain unchanged.",16,-169,420)
  pButton(f,"Apply",240,-213,96,function()s.tooltipMode=f.mode;s.statAnalysis=not not f.stats:GetChecked();f:Hide();f.change()end)
  pButton(f,"Cancel",342,-213,96,function()f:Hide()end)
  f.update=function()
   for mode,b in pairs(f.buttons)do if b.LockHighlight and b.UnlockHighlight then if mode==f.mode then b:LockHighlight()else b:UnlockHighlight()end end end
   f.detail:SetText(({simple="Short recommendation, main ratings, key reason and other matching builds.",detailed="Organized comparison, thresholds, individual build results and stat changes.",disabled="No advisor recommendation text. Stat Analysis remains independently optional."})[f.mode])
  end
 end
 f.mode=s.tooltipMode or "simple";f.stats:SetChecked(s.statAnalysis);f.change=onChange;f.update();U.escapeShow(f)
end
function U.confirm(title,body,fn)
 local f=U.confirmPanel
 if not f then
  f=panel("Confirm action",450,160);U.confirmPanel=f
  f.body=pLabel(f,"",16,-49,410)
  f.ok=pButton(f,"Confirm",240,-119,92);pButton(f,"Cancel",337,-119,92,function()f:Hide()end)
  f:SetScript("OnHide",function()f.pendingAction=nil end)
  f.ok:SetScript("OnClick",function()
   if not f:IsShown() or not f.pendingAction then return end
   local action=f.pendingAction;f.pendingAction=nil;f:Hide();action()
  end)
 end
 if f.Raise then f:Raise()end;f.body:SetText(title.."\n"..body);f.pendingAction=fn;U.escapeShow(f)
end
function U.weaponPicker(s,selected,onApply)
 local f=U.weaponPanel
 if not f then
  f=panel("Weapon Preference - select types",510,394);U.weaponPanel=f;f.rows={}
  f.note=pLabel(f,"",16,-43,475)
  local scroll=U.makeScroll(f,"HGAV146WeaponsScroll");f.scroll=scroll;scroll:SetPoint("TOPLEFT",f,"TOPLEFT",16,-67);scroll:SetPoint("BOTTOMRIGHT",f,"BOTTOMRIGHT",-32,50)
  f.child=CreateFrame("Frame",nil,scroll);f.child:SetWidth(450);scroll:SetScrollChild(f.child)
  pButton(f,"Select all",16,-351,95,function()for _,r in ipairs(f.rows)do if r.key then r.check:SetChecked(true)end end end)
  pButton(f,"Clear all",115,-351,95,function()for _,r in ipairs(f.rows)do if r.key then r.check:SetChecked(false)end end end)
  pButton(f,"Apply",305,-351,90,function()
   local list={};for _,r in ipairs(f.rows)do if r.key and r.check:GetChecked()then list[#list+1]=r.key end end
   table.sort(list);f:Hide();f.apply(#list>0 and table.concat(list,", ") or "Any")
  end)
  pButton(f,"Cancel",399,-351,90,function()f:Hide()end)
 end
 f.apply=onApply;f.note:SetText("Choose all applicable types, then Apply. None selected = any type.")
 local known={"One-Handed Axes","Two-Handed Axes","One-Handed Maces","Two-Handed Maces","One-Handed Swords","Two-Handed Swords","Daggers","Fist Weapons","Polearms","Staves","Shields","Miscellaneous","Bows","Guns","Crossbows","Wands","Thrown","Relics"}
 local all,selectedMap={},{}
 for _,k in ipairs(known)do all[k]=true end;for k in pairs(s.weaponTypes or {})do all[k]=true end
 for k in tostring(selected or "Any"):gmatch("[^,]+")do k=trim(k);if k~="Any"then all[k]=true;selectedMap[k]=true end end
 local list={};for k in pairs(all)do list[#list+1]=k end;table.sort(list)
 for i,k in ipairs(list)do
  local r=f.rows[i]
  if not r then
   local x=((i-1)%2)*225;local y=-math.floor((i-1)/2)*25
   local b=CreateFrame("CheckButton",nil,f.child,"UICheckButtonTemplate");b:SetSize(23,23);b:SetPoint("TOPLEFT",f.child,"TOPLEFT",x,y)
   r={check=b,label=pLabel(f.child,"",x+25,y-5,196)};f.rows[i]=r
  end
  r.key=k;r.check:SetChecked(selectedMap[k]);r.label:SetText(k=="Miscellaneous" and "Miscellaneous (offhands)" or k);r.check:Show();r.label:Show()
 end
 for i=#list+1,#f.rows do local r=f.rows[i];r.key=nil;r.check:Hide();r.label:Hide()end
 f.child:SetHeight(math.max(25,math.ceil(#list/2)*25));U.escapeShow(f);U.scrollRefresh(f.scroll,f.child,true)
end
-- Default starters are instantiated only when explicitly opened or enabled.
-- Filter checkboxes never activate a different build.
function U.buildPicker(s,selected,onSelect,onToggle)
 local f=U.buildPanel
 if not f then
  f=panel("Build profiles",500,455);U.buildPanel=f;f.rows={}
  pLabel(f,"Check to enable a filter. Click a name to edit. Save edits before switching.",16,-43,460)
  local sc=U.makeScroll(f,"HGAV146BuildScroll");f.scroll=sc;sc:SetPoint("TOPLEFT",f,"TOPLEFT",16,-73);sc:SetPoint("BOTTOMRIGHT",f,"BOTTOMRIGHT",-32,47)
  f.child=CreateFrame("Frame",nil,sc);f.child:SetWidth(450);sc:SetScrollChild(f.child)
  pButton(f,"Done",390,-418,90,function()f:Hide()end)
 end
 local list={{heading="DEFAULT STARTERS"}}
 local templates={}
 for _,id in ipairs(s.order)do local p=s.profiles[id];if p.templateID and not templates[p.templateID]then templates[p.templateID]=id end end
 for i,t in ipairs(U.templates)do list[#list+1]={template=i,id=templates[i],name=t[1],color=t[3]} end
 list[#list+1]={heading="YOUR PROFILES"}
 for _,id in ipairs(s.order)do local p=s.profiles[id];if not p.templateID or templates[p.templateID]~=id then list[#list+1]={id=id}end end
 local function resolve(row)
  if row.id then return row.id end
  row.id=U.fromTemplate(s,row.template);return row.id
 end
 for i,row in ipairs(list)do
  local r=f.rows[i]
  if not r then
   local y=-26*(i-1)
   local check=CreateFrame("CheckButton",nil,f.child,"UICheckButtonTemplate");check:SetSize(22,22);check:SetPoint("TOPLEFT",f.child,"TOPLEFT",4,y)
   r={check=check,heading=pLabel(f.child,"",5,y-5,440),button=pButton(f.child,"",30,y,410)};f.rows[i]=r
  end
  if row.heading then r.heading:SetText("|cffffd86a"..row.heading.."|r");r.heading:Show();r.check:Hide();r.button:Hide()
  else
   r.heading:Hide();local id=row.id;local p=id and s.profiles[id]
   r.button:SetText("|cff"..(p and p.color or row.color)..(p and U.profileLabel(s,id) or row.name).."|r"..(id==s.active and (U.configured(p) and " (active)" or " (selected)") or "")..(p and not p.enabled and " (disabled)" or "")..(id==selected and " *" or ""))
   r.check:SetChecked(p and p.enabled or false);r.check:Show();r.button:Show()
   r.check:SetScript("OnClick",function(btn)
    local checked=not not btn:GetChecked()
    if not row.id and not checked then return end
    local pid=resolve(row);s.profiles[pid].enabled=checked;onToggle(pid);U.buildPicker(s,selected,onSelect,onToggle)
   end)
   U.tip(r.check,"Enable Build Filter","Checked = evaluate this profile on all loot. Does not switch your active build.")
   r.button:SetScript("OnClick",function()local pid=resolve(row);f:Hide();onSelect(pid)end)
  end
 end
 for i=#list+1,#f.rows do local r=f.rows[i];r.heading:Hide();r.check:Hide();r.button:Hide()end
 f.child:SetHeight(math.max(26,#list*26));U.escapeShow(f);U.scrollRefresh(f.scroll,f.child,false);if f.Raise then f:Raise()end
end
function U.share(s,id,reload,onChange,isImport)
 local f=U.sharePanel
 if not f then
  f=panel("Share a build profile",650,310);U.sharePanel=f
  f.note=pLabel(f,"",16,-45,610)
  local sc=U.makeScroll(f,"HGAV146ShareScroll");f.scroll=sc;sc:SetPoint("TOPLEFT",f,"TOPLEFT",16,-70);sc:SetPoint("BOTTOMRIGHT",f,"BOTTOMRIGHT",-32,57)
  f.edit=CreateFrame("EditBox",nil,sc);f.edit:SetMultiLine(true);f.edit:SetAutoFocus(false);f.edit:SetWidth(600);f.edit:SetHeight(180);f.edit:EnableMouse(true)
  if f.edit.SetFontObject then f.edit:SetFontObject(GameFontHighlightSmall)elseif f.edit.SetFont then f.edit:SetFont("Fonts\\FRIZQT__.TTF",11,"")end
  if f.edit.SetMaxLetters then f.edit:SetMaxLetters(24000)end
  U.escapeBindEdit(f.edit,f)
  sc:SetScrollChild(f.edit)
  f.action=pButton(f,"Import",430,-268,95);pButton(f,"Close",530,-268,95,function()f:Hide()end)
 end
 U.escapeShow(f)
 if isImport then
  f.note:SetText("Paste an HGA2 build code (intact older HGA1 codes also accepted). Import creates a disabled new profile; no saved gear is included.");f.edit:SetText("");f.action:SetText("Import")
  f.action:SetScript("OnClick",function()
   local new,err=U.importBuild(s,f.edit:GetText());if not new then f.note:SetText(err);return end
   f:Hide();reload(new);onChange()
  end)
 else
  f.note:SetText("Ctrl+C to copy the profile code. Saved gear, active state and personal inventory are excluded.")
  f.edit:SetText(U.exportBuild(s.profiles[id]));f.action:SetText("Select all")
  f.action:SetScript("OnClick",function()if f.edit.SetFocus then f.edit:SetFocus();f.edit:HighlightText()end end)
 end
 if f.edit.SetFocus then f.edit:SetFocus();if not isImport then f.edit:HighlightText()end end
 f.edit:SetHeight(math.max(180,math.ceil(#f.edit:GetText()/75)*14));U.scrollRefresh(f.scroll,f.edit,true)
end
function U.viewSet(s,id,onChange)
 if not s.profiles[id]then return end
 local f=U.setPanel
 if not f then
  f=panel("Saved Build Gear",560,465);U.setPanel=f;f.rows={}
  f.note=pLabel(f,"",16,-44,520)
  local sc=U.makeScroll(f,"HGAV146SavedScroll");f.scroll=sc;sc:SetPoint("TOPLEFT",f,"TOPLEFT",16,-77);sc:SetPoint("BOTTOMRIGHT",f,"BOTTOMRIGHT",-32,59)
  f.child=CreateFrame("Frame",nil,sc);f.child:SetWidth(508);sc:SetScrollChild(f.child)
  pButton(f,"Clear saved set",16,-420,134,function()
   local target=f.id;local snapshot=s.savedSets[target];local change=f.change
   if not s.profiles[target] then return end
   U.confirm("Clear saved set for "..U.profileLabel(s,target).."?","Previously equipped review protection is separate. No item will be moved.",function()
    if f.id~=target or not s.profiles[target] or s.savedSets[target]~=snapshot then return end
    s.savedSets[target]=nil;change();U.viewSet(s,target,change)
   end)
  end)
  pButton(f,"Clear recent review",155,-420,154,function()
   local target=f.id;local change=f.change
   U.confirm("Clear all recently equipped protection?","This covers all builds. Saved set items stay protected.",function()
    if f.id~=target or not s.profiles[target] then return end
    U.clearRecent(s);change();U.viewSet(s,target,change)
   end)
  end)
  pButton(f,"Close",430,-420,103,function()f:Hide()end)
 end
 f.id=id;f.change=onChange
 f.note:SetText(U.profileLabel(s,id).." - "..U.savedCount(s,id).." saved, "..U.recentCount(s,id).." recent for this build. Recent list includes all builds.")
 local list={};for i=1,18 do local l=(s.savedSets[id] or {})[i];if l then list[#list+1]={slot=i,link=l}end end
 local recent={};for k,v in pairs(s.recent or {})do recent[#recent+1]={key=k,link=v.link,build=v.build}end
 table.sort(recent,function(a,b)return a.key<b.key end)
 for _,v in ipairs(recent)do list[#list+1]=v end
 for i,v in ipairs(list)do
  local r=f.rows[i];if not r then local y=-(i-1)*26;r={label=pLabel(f.child,"",0,y-5,388),button=pButton(f.child,"Remove",405,y,86)};f.rows[i]=r end
  local name=v.link:match("|h%[(.-)%]|h") or (GetItemInfo and GetItemInfo(v.link)) or U.identity(v.link) or "Unknown item"
  r.label:SetText((v.slot and U.gearSlots[v.slot] or "Recent")..": "..name);r.label:Show();r.button:Show()
  U.tip(r.button,function()
   local owner=v.slot and id or v.build
   local build=owner and s.profiles[owner] and U.profileLabel(s,owner) or "No assigned build"
   return v.slot and "Remove saved-set entry" or "Remove recent review entry",build..": "..name..". Other protections may still apply."
  end)
  r.button:SetScript("OnClick",function()
   local row=v
   U.confirm("Remove review protection?","Other saved set or special protections may still apply.",function()
    if not s.profiles[id] then return end
    if row.slot then
     if not s.savedSets[id] or s.savedSets[id][row.slot]~=row.link then return end
     s.savedSets[id][row.slot]=nil
    elseif s.recent[row.key] and s.recent[row.key].link==row.link then U.clearRecent(s,row.key)
    else return end
    onChange();U.viewSet(s,id,onChange)
   end)
  end)
 end
 for i=#list+1,#f.rows do f.rows[i].label:Hide();f.rows[i].button:Hide()end
 f.child:SetHeight(math.max(25,#list*26));U.escapeShow(f);U.scrollRefresh(f.scroll,f.child,false)
end
function U.guide()
 if U.guidePanel then U.escapeShow(U.guidePanel);return end
 local f=panel("HoT Gear Advisor - Quick Start",645,680);U.guidePanel=f
 local sc=U.makeScroll(f,"HGAV146GuideScroll")
 sc:SetPoint("TOPLEFT",f,"TOPLEFT",12,-42);sc:SetPoint("BOTTOMRIGHT",f,"BOTTOMRIGHT",-32,44)
 local pages={}
 for i=1,2 do local content=CreateFrame("Frame",nil,sc);content:SetWidth(595);pages[i]=content end
 local content=pages[1]
 pLabel(content,"My first addon and a work in progress. Thank you for your feedback!",4,0,585)
 local rows={
  {"upgrade","|cff45DFFF Cyan arrow|r","Usable weighted upgrade for the active build (not DPS/HPS)."},
  {"craft","|cffE2BA78 Hammer|r","Promising lower-rarity crafting base. New affixes unknown."},
  {"keep","|cff55DB91 Check|r","Strong finished Epic base: keep or compare."},
  {"gold","|cffF6D04B Gold star|r","Exceptional natural rolls across all existing stats."},
  {"protected","|cffFFF2A0 Protected|r","Legendary, artifact, socket, set or special effect: review."},
  {"review","|cffFFD54F Review|r","Manual choice; inspect tooltip for the reason."},
  {"unknown","|cffB7BEC6 Waiting|r","Incomplete item data: do not scrap."},
  {"saved","|cffFFFFFF Lock|r","Saved set or previously equipped; advisory lock only."},
  {"scrap","|cffEF4444 Red slash|r","Advisory scrap; verify before manually scrapping."},
  {"future","|cffB7BEC6 Future level|r","Not currently usable at your level."},
 }
 local y=-31;f.badges={}
 for _,r in ipairs(rows)do
  local sample=CreateFrame("Frame",nil,content);sample:SetSize(21,21);sample:SetPoint("TOPLEFT",content,"TOPLEFT",4,y+3);sample:EnableMouse(false)
  f.badges[r[1]]=sample
  if r[1]=="scrap" then local t=sample:CreateTexture(nil,"ARTWORK");t:SetAllPoints(sample);t:SetTexture("Interface\\AddOns\\HoTGearAdvisor\\Media\\slash.tga");sample.slash=t
  else U.drawBadge(sample,r[1],17,false,false,"B7BEC6")end
  pLabel(content,r[2],31,y,122);pLabel(content,r[3],150,y,437);y=y-23
 end
 pLabel(content,"READ THE ITEM",4,y-4,585);y=y-25
 local heal={id="guideheal",p={name="Example Healer",tag="HEAL",color="36C96D"},m={matched=4,total=5,score=96,strong=true}}
 local tank={id="guidetank",p={name="Example Tank",tag="TANK",color="438DE8"},m={matched=3,total=5,score=90,strong=true}}
 local phys={id="guidephys",p={name="Example Physical",tag="PHYS",color="E46D9F"},m={matched=3,total=5,score=83,review=true}}
 local function iconSample(key,entry,action,matches,xx,offset)
  local sample=CreateFrame("Frame",nil,content);sample:SetSize(48,48);sample:SetPoint("TOPLEFT",content,"TOPLEFT",xx,offset);sample:EnableMouse(false)
  local t=sample:CreateTexture(nil,"BACKGROUND");t:SetAllPoints(sample)
  t:SetTexture((GetInventoryItemTexture and GetInventoryItemTexture("player",5)) or "Interface\\Icons\\INV_Misc_QuestionMark")
  U.paint(sample,{state="profile",action=action,tagEntry=entry,best=entry,display=entry,matches=matches},"marks")
  sample.advisorExample=U.frames[sample];U.frames[sample]=nil;f.badges[key]=sample
 end
 iconSample("ratings",heal,"upgrade",{heal},4,y)
 iconSample("multi",heal,"craft",{heal,tank,phys},58,y)
 pLabel(content,"HEAL = displayed build profile. +2 = two additional build profile matches (strong or review). Hover for names; Detailed tooltips show individual ratings.",117,y,470)
 pLabel(content,"4/5 = preferred existing stat types. 96 = ceiling-relative quality. ~ = provisional. Ratings refer to the displayed tag, not upgrade %.",117,y-36,470)
 y=y-80
 pLabel(content,"GETTING STARTED",4,y,585);y=y-23
 local steps={{"Select build / New","Choose a starter or create your own."},{"Name / Tag / Color","Customize identity, stats and preferences."},{"Enable Build Filter / Save","Evaluate this build on loot."},{"Set as Active Build","Select the current build for cyan comparisons."},{"Save Equipped Gear","Adds locks to worn gear; manual scrapping is still possible."}}
 for i,r in ipairs(steps)do pLabel(content,tostring(i)..".",4,y,23);local sample=pButton(content,r[1],24,y+3,186,function()end);sample:EnableMouse(false);pLabel(content,r[2],221,y,365);y=y-(i==5 and 38 or 28) end
 pLabel(content,"Native rarity border is preserved. No automatic item actions.",4,y-3,585)
 content:SetHeight(-y+30)
 content=pages[2];y=0
 local function section(title,body)
  pLabel(content,title,4,y,585);pLabel(content,body,4,y-18,585);y=y-58
 end
 section("BUILD FILTER AND ACTIVE BUILD","Enable Build Filter: evaluate loot for this build. Set as Active Build: actual equip upgrades compare only this one build. Name, tag and color identify profiles.")
 section("PRIMARY AND SECONDARY STATS","Required = must exist; Acceptable = preferred alternate primary. Best = ideal secondary; Good = supporting but not ideal. Ignore = zero priority. Blacklist = disqualify only this profile.")
 section("GEAR PREFERENCES","Any type = unrestricted; Prefer = soft tie-break; Require = hard restriction. Armor/weapon type is not itself a stat. Require acceptable partner controls the second primary.")
 section("FIT, ROLLS AND CEILINGS","Fit % = ideal existing types; Roll % = natural percentile (including required primary gate); Ceiling % = comparable observed maximum. Min craft ilvl suppresses hammers only.")
 section("CRAFTING AND GOLD","Craft fit % = best-case remaining affix fit, never guaranteed. Gold % = exceptional natural rolls, regardless of profile. Strict Gold also requires observed-ceiling evidence.")
 section("ADVANCED WEIGHTS / STAT ANALYSIS","Weights 0-10 and units control actual equip comparison. Tooltip settings: Simplified, Detailed or Disabled. Show Stat Analysis independently displays the game's known natural ranges.")
 section("SAVED GEAR AND IMPORT/EXPORT","Save Equipped Gear adds advisory locks to worn gear; View Set manages saved/recent items. Locks do not block manual scrapping. Share build codes, not gear; imports start disabled.")
 section("DELETE A BUILD","Select the unwanted profile, then Delete Profile. Confirm its name. Active, last remaining, or saved/recent-protected profiles cannot be deleted. Review View Set first; no gear is removed.")
 section("DISPLAY AND MULTI-BUILD","Advisor borders are optional; off preserves native rarity. Colored haze is optional. +N shows extra matching profiles or saved sets in bags. Character icons reserve the top row for item level. Hover for full details.")
 pLabel(content,"COMMANDS",4,y,585);y=y-20
 for _,r in ipairs({{"/hgear profiles","Build settings"},{"/hgear guide","This guide"},{"/hgear bags","Carry bag export"},{"/hgear bank","Open bank export"},{"/hgear scan","Refresh ratings"}})do
  pLabel(content,r[1],4,y,170);pLabel(content,r[2],180,y,410);y=y-17
 end
 content:SetHeight(-y+10)
 f.pageLabel=pLabel(f,"",267,-646,130);f.previous=pButton(f,"Previous",16,-641,105,function()f.setPage(f.page-1)end);f.next=pButton(f,"Next",520,-641,105,function()f.setPage(f.page+1)end)
 f.setPage=function(n)
  n=math.max(1,math.min(2,n));f.page=n
  for i,p in ipairs(pages)do if i==n then p:Show()else p:Hide()end end
  sc:SetScrollChild(pages[n]);f.pageLabel:SetText("Page "..n.." of 2")
  if f.previous.Enable and f.previous.Disable then if n==1 then f.previous:Disable()else f.previous:Enable()end end
  if f.next.Enable and f.next.Disable then if n==2 then f.next:Disable()else f.next:Enable()end end
  U.scrollRefresh(sc,pages[n],true)
 end
 f.pages=pages;f.scroll=sc;U.escapeShow(f);f.setPage(1)
end
function U.show(db,onChange,message,normalize)
 local s=db.lootProfilesV140
 if U.window and U.reload then U.escapeShow(U.window);U.reload(s.active);return end
 local f=CreateFrame("Frame",nil,UIParent);f:Hide()
 f:SetSize(710,670);f:SetPoint("CENTER");f:SetFrameStrata("DIALOG")
 f:SetBackdrop({bgFile="Interface\\Buttons\\WHITE8X8",edgeFile="Interface\\Tooltips\\UI-Tooltip-Border",edgeSize=14,insets={left=4,right=4,top=4,bottom=4}})
 f:SetBackdropColor(.035,.065,.085,.98);f:SetBackdropBorderColor(.34,.73,.74,1)
 f:SetMovable(true);f:EnableMouse(true);f:RegisterForDrag("LeftButton")
 if f.SetClampedToScreen then f:SetClampedToScreen(true) end
 f:SetScript("OnDragStart",function(self)self:StartMoving()end);f:SetScript("OnDragStop",function(self)self:StopMovingOrSizing()end)
 f:SetScript("OnHide",function()if U.popup then U.popup:Hide()end end)
 local function label(parent,text,x,y,font)
  local l=parent:CreateFontString(nil,"OVERLAY",font or "GameFontHighlightSmall");l:SetPoint("TOPLEFT",parent,"TOPLEFT",x,y);l:SetText(text);return l
 end
 local function btn(parent,text,x,y,w,fn)
  local b=CreateFrame("Button",nil,parent,"UIPanelButtonTemplate");b:SetSize(w,23);b:SetPoint("TOPLEFT",parent,"TOPLEFT",x,y);b:SetText(text);b:SetScript("OnClick",fn);return b
 end
 local function box(parent,x,y,w,n)
  local ed=CreateFrame("EditBox",nil,parent,"InputBoxTemplate");ed:SetSize(w,20);ed:SetPoint("TOPLEFT",parent,"TOPLEFT",x,y);ed:SetAutoFocus(false)
  if ed.SetMaxLetters then ed:SetMaxLetters(n or 100) end;ed:SetScript("OnEnterPressed",function(self)self:ClearFocus()end);U.escapeBindEdit(ed,f);return ed
 end
 local function check(parent,text,x,y)
  local b=CreateFrame("CheckButton",nil,parent,"UICheckButtonTemplate");b:SetSize(23,23);b:SetPoint("TOPLEFT",parent,"TOPLEFT",x,y)
  label(parent,text,x+25,y-5);return b
 end
 local selected=s.active or s.order[1]
 local draft,rows={},{}
 local advanced=false
 local reload,save,renderRows
 label(f,"HoT Gear Advisor",16,-13,"GameFontNormalLarge")
 label(f,"Editing build",16,-60)
 CreateFrame("Button",nil,f,"UIPanelCloseButton"):SetPoint("TOPRIGHT",f,"TOPRIGHT",-3,-3)
 local activeLabel=label(f,"",347,-16,"GameFontHighlightSmall");activeLabel:SetWidth(331);activeLabel:SetJustifyH("LEFT")
 local enabledLabel=label(f,"",16,-34);enabledLabel:SetWidth(665);enabledLabel:SetJustifyH("LEFT")
 local enabledHover=CreateFrame("Frame",nil,f);enabledHover:SetPoint("TOPLEFT",f,"TOPLEFT",16,-32);enabledHover:SetSize(665,16);enabledHover:EnableMouse(true)
 local status=label(f,"",16,-646);status:SetWidth(680);status:SetJustifyH("LEFT")
 local dropdown=btn(f,"Select build",98,-53,240,function(self)
  U.buildPicker(s,selected,function(id)reload(id);onChange()end,function(id)onChange();reload(selected);status:SetText("Filter updated. Active build unchanged.")end)
 end)
 btn(f,"New",343,-53,65,function()selected=U.add(s,U.newProfile("Build "..(#s.order+1),palette[#s.order%#palette+1]));reload(selected);onChange()end)
 btn(f,"Clone",412,-53,65,function()if save() then local p=U.copy(s.profiles[selected]);p.name=safeName(p.name.." copy");p.tag="";p.templateID=nil;p.enabled=false;p.color=palette[#s.order%#palette+1];selected=U.add(s,p);reload(selected);onChange()end end)
 btn(f,"Import",486,-53,90,function()U.share(s,selected,reload,onChange,true)end)
 btn(f,"Export",584,-53,103,function()if save()then U.share(s,selected,reload,onChange,false)end end)
 local name=box(f,62,-85,185,32);label(f,"Name",16,-88)
 local iconTag=box(f,295,-85,52,4);label(f,"Tag",259,-88)
 local color=box(f,405,-85,68,7);label(f,"Color",361,-88)
 local enabled=check(f,"Enable Build Filter",510,-83)
 local swatch=btn(f,"",475,-83,26,function()
  local picker=ColorPickerFrame
  if not picker or not picker.SetColorRGB or not picker.GetColorRGB then status:SetText("Color picker unavailable; enter a six-digit hex color.");return end
  local previous=validColor(color:GetText()) or palette[1];local r,g,b=U.rgb(previous)
  picker:Hide();picker.hasOpacity=false;picker.previousValues={r,g,b}
  picker.func=function()local rr,gg,bb=picker:GetColorRGB();color:SetText(string.format("%02X%02X%02X",round(rr*255),round(gg*255),round(bb*255)))end
  picker.cancelFunc=function()color:SetText(previous)end;picker:SetColorRGB(r,g,b);picker:Show()
 end)
 local swatchTex=swatch:CreateTexture(nil,"OVERLAY");swatchTex:SetPoint("TOPLEFT",swatch,"TOPLEFT",4,-4);swatchTex:SetPoint("BOTTOMRIGHT",swatch,"BOTTOMRIGHT",-4,4)
 color:SetScript("OnTextChanged",function()local r,g,b=U.rgb(color:GetText());swatchTex:SetTexture(r,g,b,1)end)
 -- Optional type preferences never change stat-fit fractions.
 local armorMode,weaponMode,armor,weaponTypes
 local function modeName(v)return v=="Ignore" and "Any type" or v end
 label(f,"Armor Preference",16,-119)
 armorMode=btn(f,"Any type",116,-112,91,function(self)U.menu(self,{{label="Any armor type",value="Ignore"},{label="Prefer selected",value="Prefer"},{label="Require selected",value="Require"}},function(v)draft.armorMode=v;self:SetText(modeName(v));if v=="Ignore"then armor:SetText("All armor")else armor:SetText(draft.armor or "Any")end end)end)
 armor=btn(f,"All armor",211,-112,88,function(self)U.menu(self,choices({"Any","Cloth","Leather","Mail","Plate"}),function(v)draft.armor=v;self:SetText(draft.armorMode=="Ignore" and "All armor" or v)end)end)
 label(f,"Weapon Preference",312,-119)
 weaponMode=btn(f,"Any type",419,-112,91,function(self)U.menu(self,{{label="Any weapon type",value="Ignore"},{label="Prefer selected",value="Prefer"},{label="Require selected",value="Require"}},function(v)draft.weaponMode=v;self:SetText(modeName(v))end)end)
 local function weaponText()
  local n=0;for k in tostring(draft.weapons or "Any"):gmatch("[^,]+")do if trim(k)~="Any"then n=n+1 end end
  return n==0 and "All weapons" or (n.." selected")
 end
 weaponTypes=btn(f,"All weapons",516,-112,171,function()U.weaponPicker(s,draft.weapons,function(v)draft.weapons=v;weaponTypes:SetText(weaponText())end)end)
 local savedLabel=label(f,"Saved Gear Set: 0 pieces",16,-148)
 btn(f,"Save Equipped Gear",230,-141,149,function()
  local id=selected
  U.confirm("Save equipment to "..s.profiles[id].name.."?",(id~=s.active and "Warning: this is not the active build. " or "").."This records your currently worn gear; it replaces this build's prior snapshot.",function()
   local ran,ok,n=pcall(U.captureSet,s,id,GetInventoryItemLink);if ran and ok then onChange();savedLabel:SetText("Saved Gear Set: "..U.savedCount(s,selected).." pieces");status:SetText("Saved "..n.." equipped item(s).")elseif ran then status:SetText(tostring(n or "Equipment save failed."))else status:SetText("Equipment save failed: "..tostring(ok))end
  end)
 end)
 btn(f,"View Set",384,-141,84,function()U.viewSet(s,selected,function()onChange();savedLabel:SetText("Saved Gear Set: "..U.savedCount(s,selected).." pieces")end)end)
 btn(f,"Quick Guide",570,-141,117,U.guide)
 local partner=check(f,"Require acceptable partner if selected",16,-170)
 local haze=check(f,"Colored haze",346,-170)
 local mini=check(f,"Minimap icon",510,-170)
 local advisorBorders=check(f,"Advisor borders",346,-197);U.tip(advisorBorders,"Advisor borders","Optional colored advisor rims. Off by default to preserve native item rarity colors.")
 btn(f,"Tooltip settings",16,-197,160,function()U.tooltipSettings(s,onChange)end)
 local advancedBtn;advancedBtn=btn(f,"Advanced weights",524,-197,160,function()
  advanced=not advanced;advancedBtn:SetText(advanced and "Hide advanced weights" or "Advanced weights");renderRows()
 end)
 U.tip(enabled,"Enable Build Filter","Include this build when evaluating loot, even if not currently active.")
 U.tip(armorMode,"Armor Preference","Any type = all armor eligible; Prefer = soft tie-break; Require = only selected material. Does not count as a stat.")
 U.tip(armor,"Armor material","Choose the armor material used by Prefer or Require.")
 U.tip(weaponMode,"Weapon Preference","Any type = all eligible weapon types; Prefer = soft tie-break; Require = only checked weapon types.")
 U.tip(weaponTypes,function()return "Selected weapon types",draft.weapons or "Any"end)
 U.tip(partner,"Acceptable partner","With one required primary and selected acceptable primaries, require a selected partner when two primaries exist.")
 U.tip(advancedBtn,"Advanced weights","Set actual upgrade rank 0-10 and normalization units; ideal-fit categories stay independent.")
 U.tip(enabledHover,"Enabled filters","See the colored tags of all configured enabled filters.")
 -- Current settings stored in draft so changing a category does not discard
 -- changes elsewhere. Advanced inputs write through on focus loss/change.
 local headings=label(f,"Primary stats",22,-232,"GameFontNormal")
 label(f,"Selection",260,-232,"GameFontNormal")
 local rankTitle=label(f,"Weight",548,-232)
 local unitTitle=label(f,"Units",615,-232)
 local scroll=U.makeScroll(f,"HoTGearAdvisorProfileScroll")
 scroll:SetPoint("TOPLEFT",f,"TOPLEFT",16,-252);scroll:SetPoint("BOTTOMRIGHT",f,"BOTTOMRIGHT",-32,145)
 local child=CreateFrame("Frame",nil,scroll);child:SetWidth(650);child:SetHeight(300);scroll:SetScrollChild(child)
 local function captureWeights()
  for _,r in ipairs(rows) do
   if r.key and advanced then
    local cat=U.category(draft,r.key)
    if cat~="Ignore" and cat~="Blacklist" then draft.weights[r.key]=round(clamp(r.rank:GetText(),0,10,draft.weights[r.key] or 0)) end
    draft.units[r.key]=clamp(r.units:GetText(),.01,100000,U.unit(draft,r.key))
   end
  end
 end
 local function keys()
  local out={}
  for _,k in ipairs(primaryOrder) do out[#out+1]=k end
  out[#out+1]="__SECONDARY"
  local secondary={};for k in pairs(s.catalog) do if not primary[k] then secondary[#secondary+1]=k end end
  table.sort(secondary,function(a,b)return (s.catalog[a] or a)<(s.catalog[b] or b)end)
  for _,k in ipairs(secondary)do out[#out+1]=k end;return out
 end
 renderRows=function()
  if advanced then rankTitle:Show();unitTitle:Show()else rankTitle:Hide();unitTitle:Hide()end
  local list=keys()
  for i,k in ipairs(list) do
   local r=rows[i]
   if not r then
    local y=-(i-1)*25
    r={label=label(child,"",6,y-5),choices={},rank=box(child,531,y-2,43,2),units=box(child,590,y-2,52,7)}
    for j=1,4 do
     local index=j
     local b=btn(child,"",215+(j-1)*76,y,74,function()
      if not r.key then return end
      captureWeights()
      U.setCategory(draft,r.key,r.choices[index].category)
      renderRows()
     end)
     U.tip(b,function()local c=b.category or "";return c,tips[c] end);r.choices[j]=b
    end;rows[i]=r
   end
   r.key=k~="__SECONDARY" and k or nil
   r.label:SetText(k=="__SECONDARY" and "|cffffcc66SECONDARY STATS|r" or (s.catalog[k] or k));r.label:Show()
   if r.key then
    local cats=primary[k] and {"Required","Acceptable","Ignore","Blacklist"} or {"Best","Good","Ignore","Blacklist"}
    local selectedCat=U.category(draft,k)
    for j,c in ipairs(cats)do
     local b=r.choices[j];b.category=c;b:SetText((selectedCat==c and "|cff55d6bf" or "|cffb0b6be")..c.."|r");if b.LockHighlight and b.UnlockHighlight then if selectedCat==c then b:LockHighlight() else b:UnlockHighlight() end end;b:Show()
    end
    r.rank:SetText(tostring(draft.weights[k] or 0));r.units:SetText(tostring(U.unit(draft,k)))
    if advanced then r.rank:Show();r.units:Show()else r.rank:Hide();r.units:Hide()end
   else for _,b in ipairs(r.choices)do b:Hide()end;r.rank:Hide();r.units:Hide()end
  end
  for i=#list+1,#rows do local r=rows[i];r.key=nil;r.label:Hide();r.rank:Hide();r.units:Hide();for _,b in ipairs(r.choices)do b:Hide()end end
  child:SetHeight(math.max(1,#list*25));U.scrollRefresh(scroll,child)
 end
 -- Capture the previous weight mode before hiding.
 advancedBtn:SetScript("OnClick",function()captureWeights();advanced=not advanced;advancedBtn:SetText(advanced and "Hide advanced weights" or "Advanced weights");renderRows()end)
 local function num(x,y,desc,w)
  label(f,desc,x,y-4);return box(f,x+(w or 48),y,40,3)
 end
 local fit=num(16,-531,"Fit %",43);local rolls=num(111,-531,"Roll %",48);local ceilings=num(210,-531,"Ceiling %",61);local craftFit=num(326,-531,"Craft fit %",65);local gold=num(455,-531,"Gold %",49)
 local craftLevel=num(16,-560,"Min craft ilvl",84);if craftLevel.SetMaxLetters then craftLevel:SetMaxLetters(5)end
 U.tip(fit,"Ideal fit","Minimum preferred types / existing eligible stat lines.")
 U.tip(rolls,"Natural roll %","Minimum mean preferred natural percentile AND each Required primary roll.")
 U.tip(ceilings,"Range ceiling %","Minimum mean observed ceiling ratio AND each Required primary range ceiling.")
 U.tip(craftFit,"Craft fit %","Minimum best-case fit if every unrolled Epic affix were preferred; not a prediction.")
 U.tip(craftLevel,"Minimum crafting item level","0 = no restriction. Suppresses hammers below this level without suppressing upgrades, review or universal protection.")
 U.tip(gold,"Gold natural rolls","All variable natural rolls must meet this percentage, independently of builds.")
 local strict=check(f,"Strict Gold",567,-529);U.tip(strict,"Strict Gold","Also require corroborated high observed range ceilings; uncertain exceptional items remain review.")
 local stat=box(f,236,-560,260,80);label(f,"Add stat",165,-563)
 btn(f,"Add",505,-558,65,function()
  local text=trim(stat:GetText());local k=normalize(text);if text=="" or not k or k=="" or #k>100 then return end
  captureWeights();s.catalog[k]=s.catalog[k] or text;stat:SetText("");renderRows()
 end)
 label(f,"Best = ideal. Good = support, not ideal fit.",16,-602)
 reload=function(id)
  if id and s.profiles[id] then selected=id end
  if not s.profiles[selected] then selected=s.active or s.order[1]end
  local p=s.profiles[selected];if not p then return end
  draft=U.copy(p);draft.weights=draft.weights or {};draft.units=draft.units or {};draft.categories=draft.categories or {};draft.required=draft.required or {}
  dropdown:SetText(U.profileLabel(s,selected).."  v");local ap=s.profiles[s.active]
  activeLabel:SetText("Currently Active Build: "..(U.configured(ap) and U.profileLabel(s,s.active) or "None"))
  local tags={};local en=0;for _,id in ipairs(s.order)do local v=s.profiles[id];if U.configured(v)then en=en+1;if #tags<9 then tags[#tags+1]="|cff"..v.color..U.tag(v).."|r" end end end
  enabledLabel:SetText("Currently Enabled Filters ("..en.."): "..table.concat(tags,"   ")..(en>#tags and "  +"..(en-#tags) or ""))
  U.tip(enabledHover,function()local all={};for _,id in ipairs(s.order)do local v=s.profiles[id];if U.configured(v)then all[#all+1]=v.name end end;return "Currently enabled filters",#all>0 and table.concat(all,", ") or "None" end)
  savedLabel:SetText("Saved Gear Set: "..U.savedCount(s,selected).." pieces")
  name:SetText(p.name);iconTag:SetText(p.tag or "");color:SetText(p.color);enabled:SetChecked(p.enabled)
  local r,g,b=U.rgb(p.color);swatchTex:SetTexture(r,g,b,1)
  armorMode:SetText(modeName(p.armorMode or "Ignore"));armor:SetText(p.armorMode=="Ignore" and "All armor" or p.armor or "Any");weaponMode:SetText(modeName(p.weaponMode or "Ignore"));weaponTypes:SetText(weaponText())
  partner:SetChecked(p.partnerRequired);haze:SetChecked(s.haze);advisorBorders:SetChecked(s.advisorBorders);mini:SetChecked(s.minimap~=false)
  fit:SetText(tostring(p.minFit));rolls:SetText(tostring(p.minRoll));ceilings:SetText(tostring(p.minCeiling));craftFit:SetText(tostring(p.craftFit or 80));craftLevel:SetText(tostring(p.minCraftLevel or 0));gold:SetText(tostring(s.goldMin));strict:SetChecked(s.strictGold)
  renderRows();scroll:SetVerticalScroll(0);status:SetText("Save or activate to apply. Switching edited builds discards unsaved changes.")
 end
 save=function()
  captureWeights()
  local c=validColor(color:GetText());if not c then status:SetText("Enter a six-digit hex color.");return false end
  local n=0;for k in pairs(primary)do if U.category(draft,k)=="Required" then n=n+1 end end
  if n>2 then status:SetText("Choose at most two required primaries.");return false end
  draft.name=safeName(name:GetText());draft.tag=safeTag(iconTag:GetText());draft.color=c;draft.enabled=not not enabled:GetChecked()
  draft.partnerRequired=not not partner:GetChecked()
  draft.weapons=trim(draft.weapons);if draft.weapons=="" then draft.weapons="Any" end
  draft.minCraftLevel=round(clamp(craftLevel:GetText(),0,10000,0))
  draft.minFit=round(clamp(fit:GetText(),1,100,60));draft.minRoll=round(clamp(rolls:GetText(),0,100,65));draft.minCeiling=round(clamp(ceilings:GetText(),0,100,80));draft.craftFit=round(clamp(craftFit:GetText(),1,100,80))
  s.goldMin=round(clamp(gold:GetText(),90,100,95));s.strictGold=not not strict:GetChecked();s.haze=not not haze:GetChecked();s.advisorBorders=not not advisorBorders:GetChecked();s.minimap=not not mini:GetChecked()
  s.profiles[selected]=U.copy(draft);onChange();if U.minimapButton then if s.minimap then U.minimapButton:Show() else U.minimapButton:Hide()end end
  reload(selected);status:SetText(U.configured(s.profiles[selected]) and "Saved. Gear recommendations refreshed." or "Saved; profile disabled or not configured.");return true
 end
 local deleteBtn=btn(f,"Delete Profile",270,-598,114,function()
  local id=selected
  local ok,reason=U.canDeleteProfile(s,id)
  if not ok then status:SetText(reason);return end
  local target=s.profiles[id];local title=U.profileLabel(s,id)
  local enabledBefore=target.enabled
  U.confirm('Delete "'..title..'"?',(enabledBefore and "This enabled filter will be removed; gear advice may change. " or "This disabled profile will be removed. ").."No items or saved/recent gear protections are removed.",function()
   if selected~=id or s.profiles[id]~=target or target.enabled~=enabledBefore or U.profileLabel(s,id)~=title then
    status:SetText("Profile changed; deletion canceled. Select it and try again.");return
   end
   local removed,err=U.deleteProfile(s,id)
   if not removed then status:SetText(err);return end
   -- Close controls that may still point at the discarded draft/profile.
   for _,panel in ipairs({U.buildPanel or false,U.popup or false,U.weaponPanel or false,U.sharePanel or false,U.setPanel or false})do
    if panel and panel:IsShown() then panel:Hide()end
   end
   reload(s.active);onChange()
   status:SetText("Deleted "..title..". Active build unchanged; gear advice refreshed.")
  end)
 end)
 U.tip(deleteBtn,"Delete Profile","Remove the selected inactive profile after confirmation. If it owns saved/recent protected gear, review View Set first. The last profile cannot be removed.")
 btn(f,"Save",391,-598,65,save)
 local activate=btn(f,"Set as Active Build",462,-598,147,function()if save() and U.configured(s.profiles[selected]) then s.active=selected;onChange();reload(selected);status:SetText("Active build changed.")else status:SetText("Enable and configure this build before activating.")end end)
 U.tip(activate,"Set as Active Build","Enable one configured profile for actual equipped stat comparisons. Other enabled filters remain active.")
 btn(f,"Disable",614,-598,73,function()s.profiles[selected].enabled=false;onChange();reload(selected)end)
 reload(selected);U.reload=reload;U.window=f;U.escapeShow(f)
end
-- Own minimap button, no external dependency; stores angle per character.
function U.launcher(db,onChange,message,normalize)
 local s=db.lootProfilesV140
 if not Minimap then return end
 local function open() U.show(db,onChange,message,normalize) end
 local b=U.minimapButton
 if not b then
  b=CreateFrame("Button","HoTGearAdvisorMinimapButton",Minimap);U.minimapButton=b;b:SetSize(32,32);b:SetFrameStrata("MEDIUM")
  b:EnableMouse(true);b:RegisterForClicks("LeftButtonUp","RightButtonUp");b:RegisterForDrag("LeftButton")
  local icon=b:CreateTexture(nil,"ARTWORK");icon:SetPoint("CENTER",b,"CENTER",0,0);icon:SetSize(26,26);icon:SetTexture("Interface\\AddOns\\HoTGearAdvisor\\Media\\logo.tga")
  -- Custom logo already contains its single gold ring.

  local function position()
   local a=(tonumber(s.minimapAngle) or 220)*math.pi/180
   local rx=(Minimap:GetWidth() or 140)/2+5;local ry=(Minimap:GetHeight() or 140)/2+5
   b:ClearAllPoints();b:SetPoint("CENTER",Minimap,"CENTER",math.cos(a)*rx,math.sin(a)*ry)
  end
  U.positionMinimap=position
  b:SetScript("OnDragStart",function()
   b.dragged=true;b:SetScript("OnUpdate",function()
    if not GetCursorPosition or not Minimap.GetCenter then return end
    local x,y=GetCursorPosition();local scale=Minimap:GetEffectiveScale();local mx,my=Minimap:GetCenter()
    if not mx or not my or not scale or scale==0 then return end
    local dx,dy=x/scale-mx,y/scale-my
    local angle=math.atan2 and math.atan2(dy,dx) or (math.atan(dy/(dx==0 and .0001 or dx))+(dx<0 and math.pi or 0))
    s.minimapAngle=angle*180/math.pi;position()
   end)
  end)
  b:SetScript("OnDragStop",function()b:SetScript("OnUpdate",nil)end)
  b:SetScript("OnMouseDown",function()b.dragged=false end)
  b:SetScript("OnClick",function(self,button)
   if b.dragged then b.dragged=false;return end
   if button=="LeftButton" and IsControlKeyDown and IsControlKeyDown() then U.guide();return end
   if button=="RightButton" then
    local opts={};for _,id in ipairs(s.order)do local p=s.profiles[id];if U.configured(p) then opts[#opts+1]={label=U.profileLabel(s,id)..(s.active==id and " (active)" or ""),value=id}end end
    if #opts==0 then open();return end
    U.menu(self,opts,function(id)s.active=id;onChange();if U.window and U.window:IsShown()then U.reload(id)end;message("Active build: "..s.profiles[id].name)end)
   else open()end
  end)
  b:SetScript("OnEnter",function(self)
   if GameTooltip and GameTooltip.SetOwner then GameTooltip:SetOwner(self,"ANCHOR_LEFT");GameTooltip:AddLine("HoT Gear Advisor",.95,.82,.35);GameTooltip:AddLine("Left-click: Settings",1,1,1);GameTooltip:AddLine("Right-click: Active build",1,1,1);GameTooltip:AddLine("Ctrl+Left-click: Quick guide",1,1,1);GameTooltip:AddLine("Drag: Move icon",.7,.7,.7);GameTooltip:Show()end
  end)
  b:SetScript("OnLeave",function()if GameTooltip and GameTooltip.Hide then GameTooltip:Hide()end end)
  position()
 end
 if s.minimap==false then b:Hide()else b:Show()end
 if not U.optionsPanel and type(InterfaceOptions_AddCategory)=="function" then
  local panel=CreateFrame("Frame",nil,UIParent);U.optionsPanel=panel;panel.name="HoT Gear Advisor"
  local title=panel:CreateFontString(nil,"OVERLAY","GameFontNormalLarge");title:SetPoint("TOPLEFT",panel,"TOPLEFT",16,-16);title:SetText("HoT Gear Advisor")
  local openBtn=CreateFrame("Button",nil,panel,"UIPanelButtonTemplate");openBtn:SetSize(210,26);openBtn:SetPoint("TOPLEFT",panel,"TOPLEFT",16,-50);openBtn:SetText("Open build settings");openBtn:SetScript("OnClick",open)
  local guide=panel:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall");guide:SetPoint("TOPLEFT",panel,"TOPLEFT",16,-90)
  guide:SetText("Cyan arrow: equip | Hammer: craft | Check: keep\nGold: exceptional | Pale yellow: protected | Red: scrap\nYellow ?: review | Gray ?: waiting | Lock: saved set")
  if guide.SetJustifyH then guide:SetJustifyH("LEFT")end
  InterfaceOptions_AddCategory(panel)
 end
end
