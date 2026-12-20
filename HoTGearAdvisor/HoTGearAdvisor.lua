-- HoT Gear Advisor 1.4.7 community preview. Read-only: never sells, destroys, scraps, equips or moves items.
local ADDON = "HoT Gear Advisor"
BINDING_HEADER_HOTGEARADVISOR = ADDON
BINDING_NAME_HOTGEARADVISOR_CAPTURE = "Capture hovered item to export"
local db, scanner, window, edit, scroll, status, prev, nextPageButton
local cache, exports, page, batch = {}, {}, 1, nil
local exportSummary
local dirtyAt, borderDirty = nil, false
-- Bag snapshots and retry queue are session-only. Keys are complete item links,
-- never base item IDs, so different rolled copies cannot share a reading.
local bagWork={dirty={},snapshots={},active={},pending={},ignored={},full=true,reads=0,snapshotsRead=0,serial=0}
local frame = CreateFrame("Frame")
local comparisonDirty, upgradeAdvisor = false, nil
local colors = {upgrade={0.35,0.87,1},great={0.20,1,0.30}, okay={1,0.80,0.15}, scrap={1,0.18,0.18}, pending={0.65,0.65,0.65}}
local labels = {upgrade="UPGRADE CANDIDATE",great="CRAFT CANDIDATE",okay="OKAY / REVIEW",scrap="SCRAP CANDIDATE",pending="WAITING FOR ROLLS"}
colors.gold={.97,.81,.24}; colors.profile={.3,.8,.45}
labels.gold="UNIVERSAL GOLD - KEEP"; labels.profile="BUILD MATCH - KEEP"
local qualityNames = {[0]="Poor",[1]="Common",[2]="Uncommon",[3]="Rare",[4]="Epic",[5]="Legendary",[6]="Artifact",[7]="Heirloom"}
local armorLoc = {INVTYPE_HEAD=true,INVTYPE_SHOULDER=true,INVTYPE_CHEST=true,INVTYPE_ROBE=true,INVTYPE_WRIST=true,INVTYPE_HAND=true,INVTYPE_WAIST=true,INVTYPE_LEGS=true,INVTYPE_FEET=true}
local affinityArmor = {crusader="Plate",hierophant="Leather",prophet="Cloth",physician="Leather",sorcerer="Cloth",spellbreaker="Mail",soldier="Mail",marauder="Mail",bastion="Plate",champion="Plate",bandit="Leather",skirmisher="Leather",warden="Mail",grove="Mail",faceless="Any"}
local slotNames = {head="INVTYPE_HEAD",helmet="INVTYPE_HEAD",neck="INVTYPE_NECK",shoulder="INVTYPE_SHOULDER",shoulders="INVTYPE_SHOULDER",chest="INVTYPE_CHEST",robe="INVTYPE_ROBE",wrists="INVTYPE_WRIST",wrist="INVTYPE_WRIST",hands="INVTYPE_HAND",gloves="INVTYPE_HAND",waist="INVTYPE_WAIST",belt="INVTYPE_WAIST",legs="INVTYPE_LEGS",leggings="INVTYPE_LEGS",feet="INVTYPE_FEET",boots="INVTYPE_FEET",ring="INVTYPE_FINGER",rings="INVTYPE_FINGER",trinket="INVTYPE_TRINKET",trinkets="INVTYPE_TRINKET",back="INVTYPE_CLOAK",cloak="INVTYPE_CLOAK",staff="INVTYPE_2HWEAPON",bow="INVTYPE_RANGED",ranged="INVTYPE_RANGED"}
local slots = {[1]="Head",[2]="Neck",[3]="Shoulders",[5]="Chest",[6]="Waist",[7]="Legs",[8]="Feet",[9]="Wrists",[10]="Hands",[11]="Ring 1",[12]="Ring 2",[13]="Trinket 1",[14]="Trinket 2",[15]="Back",[16]="Main hand",[17]="Off hand",[18]="Ranged"}

local function say(s)
    if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage("|cff55d6bfHoT Gear Advisor:|r "..s) else print(ADDON..": "..s) end
end
local function trim(s) return (s or ""):gsub("^%s+",""):gsub("%s+$","") end
local function clean(s)
    return trim((s or ""):gsub("|c%x%x%x%x%x%x%x%x",""):gsub("|r",""):gsub("|T.-|t",""):gsub("|H.-|h(.-)|h","%1"):gsub("–","-"):gsub("—","-"):gsub("%s+"," "))
end
local function keyOf(label)
    local k=clean(label):lower():gsub("^%+",""):gsub("^%s+","")
    if k=="critical strike rating" or k=="crit rating" or k=="crit" then return "crit" end
    if k=="bonus healing" or k=="healing" or k=="spell healing" then return "healing" end
    if k=="haste rating" or k=="haste" then return "haste" end
    if k:find("increased armor",1,true) then return "armor%" end
    if k:find("mana per 5",1,true) then return "mp5" end
    if k:find("spell penetration",1,true) then return "spell penetration" end
    if k:find("spell damage",1,true) then return "spell damage" end
    if k:find("spell power",1,true) then return "spell power" end
    if k:find("movement speed",1,true) then return "movement" end
    if k:find("magic find",1,true) then return "magic find" end
    if k:find("more spirit",1,true) or k:find("% spirit",1,true)
        or (k:find("spirit",1,true) and k:find("%",1,true)) then return "spirit%" end
    if k:find("hit rating",1,true) then return "hit" end
    return k
end
local function getRanges()
    if GetItemRollRangesAlwaysShown then local ok,v=pcall(GetItemRollRangesAlwaysShown); if ok then return v==true or v==1 or v=="1" end end
    if GetCVar then local ok,v=pcall(GetCVar,"itemRollRangesAlwaysShown"); if ok then return tostring(v)=="1" end end
    return nil
end
local function setRanges(on)
    if SetItemRollRangesAlwaysShown then return pcall(SetItemRollRangesAlwaysShown,on) end
    if SetCVar then return pcall(SetCVar,"itemRollRangesAlwaysShown",on and "1" or "0") end
end
local function readLines(tip)
    local lines,restriction,checked={},nil,false
    local n=tip:NumLines() or 0
    for i=1,n do
        local left=_G[tip:GetName().."TextLeft"..i]
        local right=_G[tip:GetName().."TextRight"..i]
        local l=left and left:IsShown() and clean(left:GetText()) or ""
        local r=right and right:IsShown() and clean(right:GetText()) or ""
        if l=="Stat Rolls" or l=="Overall Roll" or l=="Build Score" or l:match("^Stat Weights") then break end
        if l~="" or r~="" then lines[#lines+1]=trim(l.." "..r) end
        -- Native tooltip red requirement/type lines can expose unusable gear.
        -- Level is checked separately, so its red color never goes stale.
        for _,part in ipairs({{left,l},{right,r}}) do
            local fs,t=part[1],part[2]
            if fs and t~="" and type(fs.GetTextColor)=="function" then
                local ok,rr,gg,bb=pcall(fs.GetTextColor,fs)
                if ok and type(rr)=="number" and type(gg)=="number" and type(bb)=="number" then
                    checked=true
                    local lower=t:lower()
                    if i>1 and rr>.7 and gg<.35 and bb<.35 and not lower:find("requires level",1,true)
                        and not lower:match("^%s*[%+%-]?%d") then restriction=restriction or ("Client restriction: "..t) end
                end
            end
        end
    end
    return lines,restriction,checked
end
local function parseRoll(line, improvement)
    local prefix,low,high,suffix=line:match("^(.-)%s*[%(%[]%s*([%+%-]?%d+%.?%d*)%%?%s*%-%s*([%+%-]?%d+%.?%d*)%%?%s*[%)%]](.*)$")
    if not prefix then return nil end
    local before,amount,after=prefix:match("^(.-)([%+%-]?%d+%.?%d*)(.*)$")
    local value=tonumber(amount); low=tonumber(low); high=tonumber(high)
    if not value or not low or not high or high<low then return nil end
    local label=trim((before..after):gsub("^%s*%+?%s*",""):gsub("%s+"," "))
    if prefix:lower():find("damage per second",1,true) then label="DPS" end
    if label=="" then return nil end
    local bonus=tonumber(suffix:match("^%s*%+%s*(%d+%.?%d*)"))
    local natural=value
    local estimated=false
    if bonus and improvement>0 then natural=value-bonus
    elseif improvement>0 then
        natural=value/(1+improvement/100)
        estimated=true
    end
    local p
    if high>low and natural>=low-0.51 and natural<=high+0.51 then
        p=math.max(0,math.min(100,(natural-low)*100/(high-low)))
    end
    return {label=label,key=keyOf(label),value=value,low=low,high=high,natural=natural,percent=p,bonus=bonus,estimated=estimated}
end
-- Observed natural roll ceilings. Never mix item levels, rarities, armor types,
-- slots or unique/doubled items. A benchmark is an observed lower bound on
-- the best achievable ceiling, not an assertion about the server's true maximum.
local ceilingIndex={}
local ceilingsDirty=false
local dirtyCeilingGroups={}
local function ceilingKey(info)
    if not info or not info.loc or not info.quality or info.quality<1 or info.quality>4
        or not info.level or not info.subtype then return nil end
    local text=table.concat(info.lines or {}," "):lower()
    if text:find("primaries on this item are doubled",1,true)
        or text:find("equip:",1,true) or text:find("use:",1,true)
        or text:find("set bonus",1,true) or text:find("set:",1,true)
        or text:find("gem socket",1,true) then return nil end
    local loc=info.loc=="INVTYPE_ROBE" and "INVTYPE_CHEST" or info.loc
    return table.concat({loc,tostring(info.level),tostring(info.quality),info.subtype},"/")
end
local function witnessOf(info)
    -- Store only one bounded fingerprint per stat, not a growing list of links.
    local s=info.link or info.name or ""
    if s=="" then return nil end
    local h=0
    for i=1,#s do h=(h*31+s:byte(i))%2147483647 end
    return tostring(h)
end
local function markCeilingDirty(key)
    ceilingsDirty=true
    dirtyCeilingGroups[key]=true
    -- A lower-level benchmark also affects the optional nearby-level filter.
    local loc,level,quality,subtype=key:match("^([^/]+)/(%d+)/([^/]+)/(.+)$")
    if not loc then return end
    for offset=1,3 do
        dirtyCeilingGroups[table.concat({loc,tostring(tonumber(level)+offset),quality,subtype},"/")]=true
    end
    -- A new Epic observation may refine projected lower-rarity candidates
    -- within the exact same level/slot/subtype, without rereading tooltips.
    if tonumber(quality) and tonumber(quality)>1 then
        for q=1,tonumber(quality)-1 do dirtyCeilingGroups[table.concat({loc,level,tostring(q),subtype},"/")]=true end
    end
end
-- Store only observed affinity families attaining the current maximum.
-- Old saved maxima have no provenance until an equal/higher roll range is
-- seen. Never attribute a historical maximum to a lower-affinity observation.
local function affinityLabel(affinity)
    if type(affinity)=="string" and affinityArmor[affinity] then
        return affinity:sub(1,1):upper()..affinity:sub(2)
    end
    return "Unknown"
end
local function ceilingAffinities(record,fallback,compact)
    local names={}
    if record and type(record.affinities)=="table" then
        for affinity,seen in pairs(record.affinities) do
            if seen and affinityArmor[affinity] then names[#names+1]=affinityLabel(affinity) end
        end
    end
    if #names==0 then return affinityLabel(fallback) end
    table.sort(names)
    if compact and #names>3 then return table.concat(names,", ",1,2).." +"..(#names-2) end
    return table.concat(names,", ")
end
local function recordAffinity(record,affinity)
    if not affinity or not affinityArmor[affinity] then return false end
    if type(record.affinities)~="table" then record.affinities={} end
    if record.affinities[affinity] then return false end
    record.affinities[affinity]=true
    return true
end
local function addAffinityToTooltip(tip,info)
    if not info then return end
    tip:AddLine("Affinity (catalyst family): "..affinityLabel(info.affinity),0.62,0.92,0.77,true)
end
-- A joint record is an actually observed primary pair, not two independent
-- maxima assembled from unrelated items. Keep legacy maxima for reference.
local primaryKeys={"agility","intellect","spirit","stamina","strength"}
local function primaryPair(info)
    local keys,highs={},{}
    for _,k in ipairs(primaryKeys) do
        local r=info.by and info.by[k]
        if r then
            if not r.high or r.high<=0 or r.high>=100000000 or not r.low or r.low>r.high then return end
            keys[#keys+1]=k; highs[#highs+1]=r.high
        end
    end
    if #keys~=2 then return end
    return keys[1].."/"..keys[2],keys,highs
end
local function observePair(info,key,group,witness)
    local pair,_,hi=primaryPair(info)
    if not pair then return end
    group.__pairs=group.__pairs or {}
    local record=group.__pairs[pair]
    if not record then
        record={families={},witness=witness,samples=1}
        group.__pairs[pair]=record
        markCeilingDirty(key)
    elseif witness and record.witness and record.witness~=witness and record.samples<2 then
        record.samples=2; markCeilingDirty(key)
    end
    local family=affinityArmor[info.affinity] and info.affinity or "unknown"
    local vectors=record.families[family]
    if not vectors then vectors={}; record.families[family]=vectors end
    -- Retain a bounded-by-observed-frontier set per family. A vector dominated
    -- in both attributes can never win with nonnegative stat weights.
    for _,v in pairs(vectors) do if v[1]>=hi[1] and v[2]>=hi[2] then return end end
    for id,v in pairs(vectors) do if hi[1]>=v[1] and hi[2]>=v[2] then vectors[id]=nil end end
    vectors[tostring(hi[1]).."/"..tostring(hi[2])]=hi
    markCeilingDirty(key)
end
local function primaryBenchmark(info,weights,nearby)
    local pair,keys,hi=primaryPair(info)
    local key=ceilingKey(info)
    if not pair or not key then return end
    if not weights then
        local source=_G.HoTBuildWeights
        weights={}
        for _,k in ipairs(keys) do
            local label=k:sub(1,1):upper()..k:sub(2)
            weights[k]=type(source)=="table" and math.max(0,tonumber(source[label]) or 0)
                or ({spirit=10,stamina=4,intellect=3})[k] or 0
        end
    end
    local w1,w2=weights[keys[1]] or 0,weights[keys[2]] or 0
    if w1+w2<=0 then return end
    local loc,level,quality,subtype=key:match("^([^/]+)/(%d+)/([^/]+)/(.+)$")
    if not loc then return end
    level=tonumber(level)
    local own=hi[1]*w1+hi[2]*w2
    local best,bestHi,bestFamily,bestLevel,known=own,hi,info.affinity,level,false
    for offset=0,(nearby and 3 or 0) do
        local group=ceilingIndex[table.concat({loc,tostring(level-offset),quality,subtype},"/")]
        local record=group and group.__pairs and group.__pairs[pair]
        if record then
            if offset==0 and (record.samples or 1)>=2 then known=true end
            for family,vectors in pairs(record.families) do
                for _,v in pairs(vectors) do
                    local score=v[1]*w1+v[2]*w2
                    if score>best+0.00001 or (score==best and offset==0 and family==info.affinity and bestFamily~=info.affinity) then
                        best,bestHi,bestFamily,bestLevel=score,v,family,level-offset
                    end
                end
            end
        end
    end
    if best<=0 then return end
    return own/best,known or best>own,bestHi,bestFamily,bestLevel,keys,hi
end
-- Record compatible actual natural ranges, separate from old best-of-stat
-- records. A single-primary trinket is a valid signature in its own right.
local function projectionSignature(info)
    local keys,parts={},{}
    for _,k in ipairs(primaryKeys) do
        local r=info.by and info.by[k]
        if r then
            if not r.low or not r.high or r.low>r.high or r.high<=0 then return end
            keys[#keys+1]=k; parts[#parts+1]=k..":"..r.low..":"..r.high
        end
    end
    if #keys~=2 and not (#keys==1 and info.loc=="INVTYPE_TRINKET") then return end
    if not affinityArmor[info.affinity] then return end
    return info.affinity.."|"..table.concat(keys,"/"),table.concat(parts,"|")
end
local function observeProjection(info,key,group)
    local signature,variant=projectionSignature(info)
    if not signature then return end
    group.__ranges=group.__ranges or {}
    local families=group.__ranges[signature]
    if not families then families={};group.__ranges[signature]=families end
    local record=families[variant]
    if not record then
        local n=0;for _ in pairs(families) do n=n+1 end
        -- Cap variant count; unusual new variants still retain legacy ceiling
        -- observations, but cannot manufacture an exact projection.
        if n>=12 then return end
        record={};families[variant]=record
    end
    local changed=false
    for _,r in ipairs(info.rolls) do
        if r.low and r.high and r.high>=r.low and r.high<100000000 then
            local old=record[r.key]
            -- Only a witnessed range, not a synthetic low/high combination.
            if not old or r.high>old[2] or (r.high==old[2] and r.low>old[1]) then
                record[r.key]={r.low,r.high};changed=true
            end
        end
    end
    if changed then markCeilingDirty(key) end
end
-- v1.3.7 observed complete affix combinations. Separate saved index; no
-- mutation of the v1.3.5/v1.3.6 learned ceilings or pairing/projection data.
local endgame={quality={sets={}}}
function endgame.quality.active()
    if HoTGearAdvisorUniversal and HoTGearAdvisorUniversal.communityOnly then return false end
    return UnitName and string.lower(UnitName("player") or "")=="healz"
end
function endgame.quality.nativeWeapon(info)
    local l=info.loc or ""
    return l:find("WEAPON",1,true) or l=="INVTYPE_SHIELD" or l=="INVTYPE_HOLDABLE"
end
function endgame.quality.randomKey(info,k)
    for _,pk in ipairs(primaryKeys) do if pk==k then return false end end
    return k~="armor" and k~="dps" and k~="block" and not (k=="spell power" and endgame.quality.nativeWeapon(info))
end
function endgame.quality.keys(info)
    local keys={}
    for k in pairs(info.by or {}) do
        if endgame.quality.randomKey(info,k) then keys[#keys+1]=k end
    end
    table.sort(keys)
    return keys
end
function endgame.quality.record(groupKey,affinity,pair,keys,rarity)
    if not groupKey or not affinityArmor[affinity] or (pair~="spirit/stamina" and pair~="intellect/spirit")
        or #keys~=rarity-1 then return end
    local key=groupKey.."/"..affinity.."/"..pair
    local sets=endgame.quality.sets[key]
    if type(sets)~="table" then sets={};endgame.quality.sets[key]=sets end
    local sig=table.concat(keys,"|")
    if sets[sig] then return end
    local count=0
    for _ in pairs(sets) do count=count+1 end
    if count>=48 then return end -- bounded memory; observed sample, never exhaustive
    sets[sig]=true
end
function endgame.quality.observe(info)
    if not endgame.quality.active() then return end
    local key=ceilingKey(info)
    if not key then return end
    local pair=primaryPair(info)
    endgame.quality.record(key,info.affinity,pair,endgame.quality.keys(info),info.quality)
end
function endgame.quality.seed()
    if not endgame.quality.active() then return end
    -- Each source row was a complete actual tooltip, not the union in __ranges.
    for _,rows in ipairs({_G.HoTGearAdvisorObservedRanges or {},_G.HoTGearAdvisorHistoricalRanges or {}}) do
        for _,row in ipairs(rows) do
            local info={loc=row[1],level=row[2],quality=row[3],subtype=row[4],affinity=row[5],lines={},by={}}
            for label,range in pairs(row[6]) do
                info.by[keyOf(label)]={low=range[1],high=range[2]}
            end
            endgame.quality.observe(info)
        end
    end
    for _,row in ipairs(_G.HoTGearAdvisorQualityWitnesses or {}) do
        local keys={}
        for _,label in ipairs(row[7]) do keys[#keys+1]=keyOf(label) end
        table.sort(keys)
        local loc=row[1]=="INVTYPE_ROBE" and "INVTYPE_CHEST" or row[1]
        endgame.quality.record(table.concat({loc,tostring(row[2]),tostring(row[3]),row[4]},"/"),row[5],row[6],keys,row[3])
    end
end
local function observeCeilings(info)
    local key=ceilingKey(info)
    if not key or #info.rolls==0 then return end
    endgame.quality.observe(info)
    local group=ceilingIndex[key]
    if not group then group={}; ceilingIndex[key]=group end
    local witness=witnessOf(info)
    observePair(info,key,group,witness)
    observeProjection(info,key,group)
    for _,r in ipairs(info.rolls) do
        if r.high and r.high>0 and r.low and r.low<=r.high and r.key and r.high<100000000 then
            local record=group[r.key]
            if not record then
                group[r.key]={high=r.high,low=r.low,witness=witness,samples=1}
                recordAffinity(group[r.key],info.affinity)
                markCeilingDirty(key)
            else
                if witness and record.witness and witness~=record.witness and (record.samples or 1)<2 then
                    record.samples=2; markCeilingDirty(key)
                end
                if r.high>record.high then
                    record.high,record.low=r.high,r.low
                    record.affinities=nil
                    recordAffinity(record,info.affinity)
                    markCeilingDirty(key)
                elseif r.high==record.high then
                    local changed=recordAffinity(record,info.affinity)
                    if r.low>record.low then record.low=r.low; changed=true end
                    if changed then markCeilingDirty(key) end
                end
            end
        end
    end
end
-- The user's ilvl-300 cloak experiments are concrete joint observations.
-- Old independent ceilings cannot be reconstructed into pairs; preserve them
-- but start the new index with these explicitly exported pair ranges.
local function seedHealzPairs()
    local rows={
        -- rarity, family, primary 1, max, primary 2, max, observed copies
        {1,"prophet","spirit",34,"stamina",31,1},
        {1,"hierophant","spirit",31,"stamina",25,1},
        {2,"crusader","spirit",31,"stamina",35,7},
        {2,"hierophant","spirit",40,"stamina",32,8},
        {3,"crusader","spirit",38,"stamina",43,4},
        {3,"hierophant","spirit",48,"stamina",39,2},
        {4,"crusader","spirit",44,"stamina",51,1},
        {2,"warden","agility",31,"stamina",43,1},
        {3,"warden","agility",38,"stamina",53,1},
        {2,"spellbreaker","intellect",31,"stamina",39,1},
    }
    for _,r in ipairs(rows) do
        local info={loc="INVTYPE_CLOAK",level=300,quality=r[1],subtype="Cloth",affinity=r[2],lines={},by={}}
        info.by[r[3]]={low=0,high=r[4]}
        info.by[r[5]]={low=0,high=r[6]}
        local key=ceilingKey(info)
        ceilingIndex[key]=ceilingIndex[key] or {}
        for n=1,math.min(2,r[7]) do
            observePair(info,key,ceilingIndex[key],"export:cloak:"..r[1]..":"..r[2]..":"..n)
        end
    end
end
local function seedHealzProjections()
    for i,row in ipairs(_G.HoTGearAdvisorObservedRanges or {}) do
        local x={link="export:projection:"..i,loc=row[1],level=row[2],quality=row[3],
            subtype=row[4],affinity=row[5],lines={},by={},rolls={}}
        for label,range in pairs(row[6]) do
            local r={key=keyOf(label),label=label,low=range[1],high=range[2]}
            x.by[r.key]=r;x.rolls[#x.rolls+1]=r
        end
        -- Do not manufacture additional samples in the old ceiling index.
        -- The exported primary/affix profiles serve only as rarity evidence.
        local key=ceilingKey(x)
        if key then
            ceilingIndex[key]=ceilingIndex[key] or {}
            observeProjection(x,key,ceilingIndex[key])
        end
    end
end
-- Rehydrate verified pairs that predate the joint index. Do not convert
-- independent legacy maxima into a fabricated pair or count the same export
-- twice. A witnessed stronger vector is sufficient proof of a weaker budget.
local function seedHealzHistoricalPairs()
    for _,rows in ipairs({_G.HoTGearAdvisorObservedRanges or {},_G.HoTGearAdvisorHistoricalRanges or {}}) do
        for i,row in ipairs(rows) do
            local x={loc=row[1],level=row[2],quality=row[3],subtype=row[4],
                affinity=row[5],lines={},rolls={},by={}}
            for label,range in pairs(row[6]) do
                local r={key=keyOf(label),label=label,low=range[1],high=range[2]}
                x.by[r.key]=r;x.rolls[#x.rolls+1]=r
            end
            local key=ceilingKey(x)
            local pair,_,hi=primaryPair(x)
            if key then
                ceilingIndex[key]=ceilingIndex[key] or {}
                local group=ceilingIndex[key]
                local previous=pair and group.__pairs and group.__pairs[pair]
                local covered=false
                for _,v in pairs(previous and previous.families[x.affinity] or {}) do
                    if v[1]>=hi[1] and v[2]>=hi[2] then covered=true;break end
                end
                if pair and not covered then
                    observePair(x,key,group,"historical:v135:"..(row[7] or tostring(i))..":"..key)
                end
                observeProjection(x,key,group)
                for _,r in ipairs(x.rolls) do
                    local old=group[r.key]
                    if r.high>0 and r.high>=r.low and (not old or r.high>old.high) then
                        group[r.key]={high=r.high,low=r.low,samples=1}
                        recordAffinity(group[r.key],x.affinity);markCeilingDirty(key)
                    elseif old and r.high==old.high and recordAffinity(old,x.affinity) then
                        markCeilingDirty(key)
                    end
                end
            end
        end
    end
end
local function ceilingRatio(info,r)
    if not r or not r.high or r.high<=0 then return nil,nil,false end
    local key=ceilingKey(info)
    local group=key and ceilingIndex[key]
    local record=group and group[r.key]
    if not record or not record.high or record.high<=0 then return 1,r.high,false end
    local best=math.max(r.high,record.high)
    local ratio=r.high/best
    -- A better observed item proves a lower ceiling, even with a small sample.
    local known=ratio<0.999 or (record.samples or 1)>=2
    return ratio,best,known
end
-- Same-tier, actual paired ranges are authoritative. Explicit same-item
-- rarity tests can also demonstrate a weak future budget for that exact
-- natural base. Independent maxima are a caution, never a fabricated pair.
local function primaryBudgetEvidence(info,weights)
    local ratio,known,best,family,level,keys,own=primaryBenchmark(info,weights)
    local detail=ratio and string.format("%.0f%%%s observed same-tier primary-pair budget",ratio*100,known and "" or "~") or "primary-pair budget unavailable"
    local verified=ratio or 1
    if ratio and keys[1]=="spirit" and keys[2]=="stamina"
        and UnitName and string.lower(UnitName("player") or "")=="healz" then
        for _,t in ipairs(_G.HoTGearAdvisorVerifiedTransitions or {}) do
            if info.loc==t[1] and info.level==t[2] and info.subtype==t[3] and info.affinity==t[4]
                and info.quality==t[5] and own[1]==t[6] and own[2]==t[7] then
                local later={loc=info.loc,level=info.level,subtype=info.subtype,
                    quality=t[8],affinity=info.affinity,lines={},by={
                    spirit={low=0,high=t[9]},stamina={low=0,high=t[10]}}}
                local r,k,_,f=primaryBenchmark(later,weights)
                if k and r and r<verified then
                    verified=r
                    detail=string.format("%.0f%% witnessed %s-tier primary-pair budget after rarity upgrade (vs %s)",r*100,({"Common","Uncommon","Rare","Epic"})[t[8]],affinityLabel(f))
                end
            end
        end
    end
    local conflict
    local spirit=info.by and info.by.spirit
    local r,cap=ceilingRatio(info,spirit)
    if r and r<.85 and verified>=.80 then
        conflict=string.format("Spirit range cap %g/%g from individual observations; stronger matching pair not established",spirit.high,cap)
    end
    local nearby,nearKnown=primaryBenchmark(info,weights,true)
    if nearby and nearKnown and nearby<.90 and verified>=.90 then
        conflict=conflict or "stronger nearby lower-ilvl matching pair; exact-tier budget incomplete"
    end
    return verified,known,detail,conflict,ratio
end
local function ceilingDetail(info,compact)
    if not ceilingKey(info) then return "Excluded from normal crafting benchmarks (special item or incomplete metadata)." end
    local out={}
    local groupKey=ceilingKey(info)
    local group=groupKey and ceilingIndex[groupKey]
    local statKeys={"spirit","stamina","intellect","armor","healing","crit","magic find","spirit%","movement"}
    if HoTGearAdvisorUniversal and HoTGearAdvisorUniversal.on(db) then
        statKeys={};for k in pairs(info.by or {}) do statKeys[#statKeys+1]=k end;table.sort(statKeys)
    end
    for _,key in ipairs(statKeys) do
        local r=info.by[key]
        if r then
            local ratio,best,known=ceilingRatio(info,r)
            if ratio then
                local record=group and group[r.key]
                local source
                if record and record.high==best then
                    source=ceilingAffinities(record,r.high==best and info.affinity or nil,compact)
                else source=affinityLabel(info.affinity) end
                out[#out+1]=string.format("%s %g/%g (%d%%)%s [%s]",r.label or key,r.high,best,math.floor(ratio*100+0.5),known and "" or "~",source)
            end
        end
    end
    local profileWeights
    if HoTGearAdvisorUniversal and HoTGearAdvisorUniversal.on(db) then
        local p=HoTGearAdvisorUniversal.active(db)
        profileWeights={}
        local _,keys=primaryPair(info)
        local useful=false
        for _,k in ipairs(keys or {}) do
            local w=p and ((p.required and p.required[k]) and 10 or tonumber(p.weights[k]) or 0) or 0
            profileWeights[k]=w; useful=useful or w>0
        end
        if not useful then for _,k in ipairs(keys or {}) do profileWeights[k]=1 end end
    end
    local ratio,known,best,family,level,keys,own=primaryBenchmark(info,profileWeights)
    local joint
    if ratio then
        joint=string.format("Weighted primary-pair ceiling (ilvl %d): %d%%%s | %s %g, %s %g vs %s %g, %s %g [%s]",level,math.floor(ratio*100+0.5),known and "" or "~",
            keys[1],own[1],keys[2],own[2],keys[1],best[1],keys[2],best[2],affinityLabel(family))
    end
    if joint and not known then joint=joint.." (limited observation; not a perfect-budget claim)"
    elseif joint and ratio>=.999 then joint=joint.." (best observed peers only)" end
    if joint and not (HoTGearAdvisorUniversal and HoTGearAdvisorUniversal.on(db)) and info.by.spirit and UnitName and string.lower(UnitName("player") or "")=="healz" then
        local verified,_,detail,conflict=primaryBudgetEvidence(info)
        if ratio and verified<ratio-.00001 then joint=joint.."\nCrafting budget evidence: "..detail end
        if conflict then joint=joint.."\nBudget caution: "..conflict end
    end
    local individual=#out>0 and ("Observed individual ceilings (not a combined item): "..table.concat(out,"; ")) or nil
    return joint and (joint..(individual and "\n"..individual or "")) or individual
end

-- First tightening pass: only on the Healz recommendation profile. Keep the
-- prior conservative filter available. A lower item-level peer proving a much
-- higher natural max is useful evidence, but is NOT the exact-tier benchmark.
local function filterMode()
    if db and db.filterMode=="conservative" then return "conservative" end
    if db and db.filterMode=="dungeon" then return "dungeon" end
    return "balanced"
end
local function nearbyCeiling(info,r)
    if not r or not r.high or r.high<=0 then return nil end
    local key=ceilingKey(info)
    if not key then return nil end
    local loc,level,quality,subtype=key:match("^([^/]+)/(%d+)/([^/]+)/(.+)$")
    if not loc then return nil end
    level=tonumber(level)
    local best,bestLevel,bestRecord=r.high,level,nil
    for offset=0,3 do
        local group=ceilingIndex[table.concat({loc,tostring(level-offset),quality,subtype},"/")]
        local record=group and group[r.key]
        if record and record.high and record.high>best then
            best,bestLevel,bestRecord=record.high,level-offset,record
        elseif offset==0 and record and record.high==best then bestRecord=record end
    end
    return r.high/best,best,bestLevel,ceilingAffinities(bestRecord,best==r.high and info.affinity or nil)
end
local function naturalKnown(r)
    return r and r.percent~=nil and not r.estimated
end
local function strongSecondary(by)
    -- Healing/Crit stat types are important even with mediocre rolls.
    if by.healing or by.crit or by["% more critical healing"] then return true end
    for _,k in ipairs({"haste","spell power","spell damage","mp5","armor%"}) do
        local r=by[k]
        if naturalKnown(r) and r.percent>=85 then return true end
    end
    return false
end
local function tightenHealz(info,spirit,primary)
    if filterMode()=="conservative" or not naturalKnown(spirit) or (info.improvement or 0)>0 then return end
    local by=info.by
    -- Explicitly restrict the new rules to ordinary armor pieces (and leave
    -- uncertain weapon pairings, necklaces and protected items to old rules).
    if not armorLoc[info.loc] or not ceilingKey(info) or strongSecondary(by) then return end
    -- Preserve exceptional Spirit rolls and high-value secondary combinations.
    if not primary and (by.strength or by.agility) and spirit.percent<95 then
        local bad=by.strength and by.agility and "Strength and Agility" or by.strength and "Strength" or "Agility"
        return "scrap",string.format("Healz: %s is an unwanted primary. Spirit rolled %.0f%% (below 95%%), with no strong healing affix.",bad,spirit.percent)
    end
    if not primary then return end
    local pairRatio,pairKnown,best,family,level,keys,own=primaryBenchmark(info,nil,true)
    if pairKnown and pairRatio<=0.75 and (spirit.percent<95 or (own[1]<=0.80*best[1] and own[2]<=0.80*best[2])) then
        return "scrap",string.format("Healz: weak combined primary ceiling (%d%% of observed %s pair, ilvl %d); no strong healing affix.",math.floor(pairRatio*100+0.5),affinityLabel(family),level)
    end
    -- Second small tightening pass. Require two recognizable low-priority
    -- secondary affixes, including at least one clearly defensive/off-build
    -- affix. Do not discard exceptional bases just for missing Crit/Healing.
    if info.quality==3 and naturalKnown(primary) then
        local dead={["defense rating"]=true,["dodge rating"]=true,["parry rating"]=true,
            ["shield block rating"]=true,["block value"]=true,["armor penetration rating"]=true,
            ["spell penetration"]=true,["attack power"]=true}
        local low,deadCount={},0
        for _,r in ipairs(info.rolls) do
            if dead[r.key] then
                low[#low+1]=r.label or r.key; deadCount=deadCount+1
            elseif (r.key=="hit" or r.key=="mp5" or r.key=="restores health per 5 sec")
                and naturalKnown(r) and r.percent<60 then
                low[#low+1]=r.label or r.key
            end
        end
        if #low>=2 and deadCount>=1 and (spirit.percent<90 or primary.percent<75 or (pairKnown and pairRatio<0.85)) then
            table.sort(low)
            return "scrap","Healz: rare armor has weak/off-build secondary affixes ("..table.concat(low,", ").."); neither Healing nor Crit, and only one Epic affix remains."
        end
    end
    -- Only extreme low-roll cases, not merely middling rolls on viable bases.
    if naturalKnown(primary) and spirit.percent<15 and primary.percent<=35 then
        return "scrap","Healz: extremely low Spirit and other primary rolls; no strong healing affix."
    end
    if type(HoTBuildWeights)=="table" and HoTBuildWeights.armorType=="Plate"
        and info.subtype and info.subtype~="Plate" and spirit.percent<40 then
        return "scrap","Healz: non-Plate, low Spirit roll and no strong healing affix."
    end
end

-- Dungeon mode rejects clearly weak ordinary low-tier bases, not high
-- ceilings or good primary/affix combinations simply because rolls are middling.
local function dungeonBase(info,spirit,primary)
    if filterMode()~="dungeon" or not ceilingKey(info) or (info.improvement or 0)>0
        or not naturalKnown(spirit) or not naturalKnown(primary) then return end
    if not (armorLoc[info.loc] or info.loc=="INVTYPE_CLOAK" or info.loc=="INVTYPE_NECK" or info.loc=="INVTYPE_FINGER") then return end
    if strongSecondary(info.by) or spirit.percent>=90 then return end
    local q=info.quality
    if q==1 and (spirit.percent<80 or primary.percent<75) then
        return "scrap","Dungeon filter: Common base with weak primary rolls and no strong healing affix."
    elseif q==2 and spirit.percent<65 and primary.percent<75 then
        return "scrap","Dungeon filter: Uncommon base with weak primary rolls and no strong healing affix."
    elseif q==3 and spirit.percent<40 and primary.percent<60 then
        return "scrap","Dungeon filter: Rare base with weak primary rolls and no strong healing affix."
    end
end

local dungeonCraftAdvice, projectionDetail
local function analyzeBase(info)
    if filterMode()=="dungeon" and dungeonCraftAdvice then return dungeonCraftAdvice(info) end
    local reasons={}
    local function result(k,why) return k,why end
    if not info.quality or not info.loc then return result("pending","Item information is not cached yet.") end
    if info.quality>=5 then return result("okay","Protected: legendary, artifact or special rarity.") end
    local fullText=table.concat(info.lines," "):lower()
    if fullText:find("primaries on this item are doubled",1,true) or fullText:find("gem socket",1,true) or fullText:find("equip:",1,true) or fullText:find("use:",1,true)
        or fullText:find("set:",1,true) or fullText:find("set bonus",1,true)
        or fullText:find("more spirit",1,true) or fullText:find("movement speed",1,true)
        or fullText:find("magic find",1,true) or fullText:find("more critical healing",1,true)
        or info.by["spirit%"] or info.by["magic find"] or info.by.movement or info.by["% more critical healing"] then
        return result("okay","Protected: socket, special effect, movement, Spirit multiplier or farming stat.")
    end
    if #info.rolls==0 then return result("pending","Natural stat ranges not available yet.")
    end
    local by=info.by
    local spirit=by.spirit
    if not spirit then
        if fullText:find("spirit",1,true) then return result("okay","Spirit is mentioned but its natural roll is unavailable; inspect manually.") end
        return result("scrap","No flat Spirit on this item (Healz profile).")
    end
    local primary=by.stamina or by.intellect
    if filterMode()=="dungeon" then
        for label,key in pairs({["bonus healing"]="healing",["critical strike rating"]="crit",["spell power"]="spell power",["haste rating"]="haste"}) do
            if fullText:find(label,1,true) and not by[key] then
                return result("okay","Useful affix is mentioned but its natural range is unavailable; inspect manually.")
            end
        end
    end
    local tightened,why=tightenHealz(info,spirit,primary)
    if tightened then return result(tightened,why) end
    tightened,why=dungeonBase(info,spirit,primary)
    if tightened then return result(tightened,why) end
    if not primary then return result("okay","Spirit with another primary: off-build/experimental; review.") end
    local healing,crit=by.healing,by.crit
    local desiredCount,highCount=0,0
    for _,k in ipairs({"healing","crit","haste","armor%","spell power","spell damage","mp5","spirit%"}) do
        local r=by[k]
        if r then desiredCount=desiredCount+1; if r.percent and not r.estimated and r.percent>=75 then highCount=highCount+1 end end
    end
    local pairRatio,pairKnown,_,family=primaryBenchmark(info)
    if pairKnown and pairRatio<0.85 then
        if info.quality>=2 and desiredCount==0 and pairRatio<=0.70
            and naturalKnown(spirit) and spirit.percent<50 then
            return result("scrap",string.format("Weak combined primary ceiling (%d%%) and no preferred secondary.",math.floor(pairRatio*100+0.5)))
        end
        return result("okay",string.format("Useful stat types; weighted primary ceiling %d%% vs observed %s pair. Compare actual stats.",math.floor(pairRatio*100+0.5),affinityLabel(family)))
    end
    if not pairKnown then
        return result("okay","Useful primary stats; matching primary-pair ceilings are provisional until comparable items are observed.")
    end
    if spirit.estimated or spirit.percent==nil then return result("okay","Spirit natural roll is uncertain; inspect manually.") end
    if spirit.percent<70 then return result("okay",string.format("Useful stat types and viable ceiling; Spirit roll %.0f%% is low. Review, especially if the actual Spirit is high.",spirit.percent)) end
    local secondarySlots=math.max(0,info.quality-1)
    local missingCore=(healing and 0 or 1)+(crit and 0 or 1)
    local remaining=math.max(0,4-info.quality)
    local cannotComplete=missingCore>remaining
    local matched=info.affinity and (affinityArmor[info.affinity]=="Any" or affinityArmor[info.affinity]==info.subtype)
    local isArmor=armorLoc[info.loc]
    local weakPrimary=not primary.percent or primary.percent<60 or primary.estimated
    local ar=by.armor
    local arBudget,_,arKnown=ceilingRatio(info,ar)
    local weakArmor=isArmor and (not ar or not ar.percent or ar.percent<50 or ar.estimated or not arKnown or arBudget<0.90)
    local weakHealing=(healing and (not healing.percent or healing.percent<70 or healing.estimated)) or (crit and (not crit.percent or crit.percent<70 or crit.estimated))
    for _,r in ipairs({healing or false,crit or false}) do
        if r then local c,_,known=ceilingRatio(info,r); if not known or c<0.90 then weakHealing=true end end
    end
    if spirit.percent>=90 and pairRatio>=0.95 and not weakPrimary and not weakArmor
        and (not isArmor or matched) and not weakHealing and (secondarySlots==0 or (highCount>0 and not cannotComplete)) then
        if info.quality==4 and (not healing or not crit or not healing.percent or not crit.percent or healing.percent<80 or crit.percent<80) then
            return result("okay","Strong base; finished Epic lacks both high Healing and Crit.")
        end
        return result("great",string.format("Preferred primaries, strong observed ceilings and Spirit roll %.0f%%.",spirit.percent))
    end
    if cannotComplete then return result("okay","Cannot finish with both Bonus Healing and Crit; possible temporary upgrade.") end
    if isArmor and not matched then reasons[#reasons+1]="mismatched or unknown armor affinity" end
    if weakPrimary then reasons[#reasons+1]="weak/uncertain other primary" end
    if weakArmor then reasons[#reasons+1]="weak/uncertain armor" end
    if weakHealing then reasons[#reasons+1]="weak/uncertain healing affix" end
    if secondarySlots>0 and highCount==0 then reasons[#reasons+1]="no high preferred affix yet" end
    if spirit.percent<90 then reasons[#reasons+1]=string.format("Spirit %.0f%%",spirit.percent) end
    if #reasons==0 then reasons[1]="promising but not near-perfect" end
    return result("okay",table.concat(reasons,"; ")..".")
end

if HoTGearAdvisorUniversal then
    HoTGearAdvisorUniversal.cap=function(info,r)
        local _,cap,known=ceilingRatio(info,r)
        return cap or r.high,known
    end
    HoTGearAdvisorUniversal.pair=function(info)
        local _,keys,highs=primaryPair(info)
        if not keys then return nil,false end
        local weights={}
        for i,k in ipairs(keys) do weights[k]=1/math.max(highs[i],1) end
        local ratio,known=primaryBenchmark(info,weights)
        return ratio,known
    end
end
local function analyze(info)
    if HoTGearAdvisorUniversal and HoTGearAdvisorUniversal.on(db) then
        HoTGearAdvisorUniversal.learn(db,info)
        info.loot=HoTGearAdvisorUniversal.evaluate(info,db.lootProfilesV140,HoTGearAdvisorUniversal.cap,HoTGearAdvisorUniversal.pair,HoTGearAdvisorUniversal.upgrade)
        return info.loot.state,info.loot.reason
    end
    local state,reason=analyzeBase(info)
    if upgradeAdvisor and info.link and info.loc and state~="pending" then
        return upgradeAdvisor(info,state,reason)
    end
    return state,reason
end

local function scan(link)
    if not link then return nil end
    scanner=scanner or CreateFrame("GameTooltip","HoTGearAdvisorScanner",UIParent,"GameTooltipTemplate")
    local previous=getRanges()
    if previous==false then setRanges(true) end
    local ok,lines,restriction,requirementsChecked=pcall(function()
        scanner:SetOwner(UIParent,"ANCHOR_NONE")
        scanner:ClearLines()
        scanner:SetHyperlink(link)
        return readLines(scanner)
    end)
    scanner:Hide()
    if previous==false then setRanges(false) end
    if not ok then lines={} end
    local name,_,quality,level,minLevel,itemType,subtype,_,loc=GetItemInfo(link)
    if not name and #lines>0 then name=lines[1] end
    if loc=="" then loc=nil end
    local info={name=name or "(uncached item)",link=link,quality=quality,level=level,subtype=subtype,loc=loc,itemType=itemType,lines=lines or {},rolls={},by={},improvement=0,minLevel=tonumber(minLevel),restriction=restriction,requirementsChecked=ok and requirementsChecked or false}
    if type(IsEquippableItem)=="function" then
        local success,answer=pcall(IsEquippableItem,link)
        if success then info.equippable=not not answer and answer~=0 end
    end
    for _,line in ipairs(info.lines) do
        local lower=line:lower()
        local required=tonumber(lower:match("requires%s+level%s*%(?(%d+)"))
        if required then info.minLevel=math.max(info.minLevel or 0,required) end
        local d=lower:match("improved:%s*(%d+)")
        if d then info.improvement=tonumber(d) or 0 end
        if affinityArmor[lower] then info.affinity=lower end
    end
    for _,line in ipairs(info.lines) do
        local r=parseRoll(line,info.improvement)
        if r then info.rolls[#info.rolls+1]=r; info.by[r.key]=r end
    end
    if loc and #info.rolls==0 and GetItemStatGroup then pcall(GetItemStatGroup,link) end
    observeCeilings(info)
    info.state,info.reason=analyze(info)
    return info
end

-- Equipped gear score: normalize the active character's Stat Weights, not raw slot size.
-- Stat fit compares the present stats with the best 2 primary and 3 secondary weights.
-- A perfect roll in a wrong stat contributes no points. The score is diagnostic only.
local mainKeys={intellect=true,strength=true,agility=true,spirit=true,stamina=true}
local tokenLabels={
    ITEM_MOD_HASTE_RATING_SHORT="haste",ITEM_MOD_CRIT_RATING_SHORT="crit",
    ITEM_MOD_CRITICAL_STRIKE_RATING_SHORT="crit",ITEM_MOD_HIT_RATING_SHORT="hit",
    ITEM_MOD_SPELL_POWER_SHORT="spell power",ITEM_MOD_HEALING_DONE_SHORT="healing",
    ITEM_MOD_SPELL_HEALING_DONE_SHORT="healing",ITEM_MOD_SPELL_HEALING_SHORT="healing",
    ITEM_MOD_ARMOR_PCT_SHORT="armor%",
    ITEM_MOD_SPELL_DAMAGE_DONE_SHORT="spell damage",ITEM_MOD_SPELL_PENETRATION_SHORT="spell penetration",
    ITEM_MOD_MANA_REGENERATION_SHORT="mp5",ITEM_MOD_LIFE_LEECH_RATING_SHORT="life leech",
    ITEM_MOD_DEFENSE_SKILL_RATING_SHORT="defense rating",
}
local function normalizedWeightKey(stat,label)
    if tokenLabels[stat] then return tokenLabels[stat] end
    if stat:sub(1,5)=="roll:" then label=stat:sub(6)
    elseif type(label)~="string" or label==stat then
        label=_G[stat] or stat:gsub("^ITEM_MOD_",""):gsub("_SHORT$",""):gsub("_"," ")
    end
    local key=keyOf(label)
    if key=="critical strike" then return "crit" end
    if key=="mana regeneration" or key=="mana regen" or key=="mana per 5" then return "mp5" end
    if key=="life leech rating" or key=="health leech rating" then return "life leech" end
    if key=="defense skill rating" then return "defense rating" end
    if key=="increased armor" then return "armor%" end
    return key
end
local function topWeight(values,n)
    local list={}
    for _,w in pairs(values) do if w>0 then list[#list+1]=w end end
    table.sort(list,function(a,b) return a>b end)
    local total=0
    for i=1,math.min(n,#list) do total=total+list[i] end
    return total
end
local function scoreProfile(source)
    source=source or _G.HoTBuildWeights
    if type(source)~="table" then return nil end
    local p={main={},secondary={},armor=0,armorType=source.armorType or "Any"}
    for _,key in ipairs({"Intellect","Strength","Agility","Spirit","Stamina"}) do
        local v=math.max(0,math.min(10,tonumber(source[key]) or 0))
        if v>0 then p.main[key:lower()]=v end
    end
    if type(source.confirmed)=="table" then
        for stat,label in pairs(source.confirmed) do
            if type(stat)=="string" then
                local key=normalizedWeightKey(stat,label)
                local v=math.max(0,math.min(10,tonumber(source[stat]) or 0))
                if v>0 and not mainKeys[key] and key~="armor" and key~="" then
                    p.secondary[key]=math.max(p.secondary[key] or 0,v)
                end
            end
        end
    end
    p.armor=math.max(0,math.min(10,tonumber(source.armorPriority) or 0))/10
    p.mainMax=topWeight(p.main,2)
    p.secondaryMax=topWeight(p.secondary,3)
    if p.mainMax==0 and p.secondaryMax==0 and p.armor==0 then return nil end
    return p
end
local function rollFraction(r)
    if not r then return nil end
    if r.percent~=nil then return math.max(0,math.min(100,r.percent))/100 end
    if r.low==r.high and r.natural and math.abs(r.natural-r.high)<=0.51 then return 1 end
end
local function weightedGroup(info,values,n,maximum,isMain)
    if maximum==0 then return 0,0,false,true,0,false end
    local present={}
    local pairRatio,pairKnown
    if isMain then pairRatio,pairKnown=primaryBenchmark(info,values) end
    for key,w in pairs(values) do
        local r=info.by[key]
        if r then
            local fraction=rollFraction(r)
            if fraction==nil then return 0,0,false,false end
            local ceiling,_,known=ceilingRatio(info,r)
            if isMain then ceiling,known=pairRatio or 1,pairKnown or false end
            present[#present+1]={weight=w,fraction=fraction,estimated=r.estimated,ceiling=ceiling or 1,known=known}
        end
    end
    table.sort(present,function(a,b)
        if a.weight==b.weight then return a.fraction>b.fraction end
        return a.weight>b.weight
    end)
    local fit,points,approx,budget,provisional=0,0,false,0,false
    for i=1,math.min(n,#present) do
        local x=present[i]
        fit=fit+x.weight
        points=points+x.weight*x.fraction
        approx=approx or x.estimated or false
        budget=budget+x.weight*x.ceiling
        provisional=provisional or not x.known
    end
    return fit/maximum,points/maximum,approx,true,budget/maximum,provisional
end
local function equippedScore(info,p)
    if not p then return nil,"Configure this character's HoT Stat Weights first (/hotsw)." end
    if not info or not info.loc or not info.quality or #info.rolls==0 then return nil,"Roll ranges are unavailable." end
    local full=table.concat(info.lines or {}," "):lower()
    if info.quality>=5 or full:find("primaries on this item are doubled",1,true) or full:find("equip:",1,true) or full:find("use:",1,true)
        or full:find("set bonus",1,true) or full:find("set:",1,true)
        or full:find("gem socket",1,true) then
        return nil,"Special rarity/effect/socket: compare manually; a roll-only score would be misleading."
    end
    local fit,points,total,approx,budget,provisional=0,0,0,false,0,false
    local primaryBudget
    local function add(values,n,maximum,isMain)
        if maximum<=0 then return true end
        local f,v,a,ok,c,u=weightedGroup(info,values,n,maximum,isMain)
        if not ok then return false end
        total=total+1; fit=fit+f; points=points+v; approx=approx or a
        budget=budget+c; provisional=provisional or u
        if isMain and f>0 then primaryBudget=c/f end
        return true
    end
    if not add(p.main,2,p.mainMax,true) or not add(p.secondary,3,p.secondaryMax,false) then
        return nil,"One or more weighted rolls are unreadable."
    end
    if p.armor>0 and (armorLoc[info.loc] or info.loc=="INVTYPE_SHIELD") then
        local r=info.by.armor
        local frac=rollFraction(r)
        if frac==nil then return nil,"Armor roll range is unavailable." end
        local c,_,known=ceilingRatio(info,r)
        total=total+p.armor; fit=fit+p.armor; points=points+p.armor*frac
        budget=budget+p.armor*(c or 1); provisional=provisional or not known
        approx=approx or r.estimated or false
    end
    if total<=0 then return nil,"No configured weights apply to this slot." end
    local match=1
    if armorLoc[info.loc] and p.armorType~="Any" and info.subtype and info.subtype~=p.armorType then match=p.healz and 0.65 or 1/1.10 end
    local roll=fit>0 and points/fit or 0
    local ceiling=fit>0 and budget/fit or 0
    -- A low underlying primary ceiling is not compensated by good secondary rolls.
    if primaryBudget then ceiling=math.min(ceiling,primaryBudget) end
    local budgetWarning
    if p.healz and info.by.spirit then
        local verified,_,detail,conflict=primaryBudgetEvidence(info,p.main)
        ceiling=math.min(ceiling,verified)
        if conflict then provisional=true;budgetWarning=conflict end
    end
    local rarity=p.healz and ({[1]=.85,[2]=.90,[3]=.96,[4]=1})[info.quality] or 1
    -- Optional utility is a desired affix when rolled, never a missing
    -- stat penalty. An unrolled future affix must not lower this priority.
    local score=math.floor(math.min(100,100*fit/total*match*ceiling*(0.65+0.35*roll)*rarity)+0.5)
    -- A no-Spirit ordinary item is the weakest possible fit for Healz, no
    -- matter how well irrelevant stats rolled. Never rank special gear here.
    if p.healz and not info.by.spirit then score=0 end
    local fitPct=math.floor(math.min(100,100*fit/total*match)+0.5)
    local ceilingPct=math.floor(math.min(100,100*ceiling)+0.5)
    local rollPct=fit>0 and math.floor(math.min(100,100*roll)+0.5) or nil
    local why=string.format("Stat fit %d%% | Observed ceiling %d%% | Weighted rolls %s%s",fitPct,ceilingPct,rollPct and tostring(rollPct).."%" or "N/A",match<1 and " | Armor type preference applied" or "")
    if p.healz then
        why=why.." | Healz Spirit-first priority"
        if rarity<1 then why=why.." | Below Epic rarity" end
        if match<1 then why=why.." | Non-Plate forge priority" end
        if info.by.spirit and rollFraction(info.by.spirit) and rollFraction(info.by.spirit)<.695 then
            why=why.." | Spirit below 70% target"
        end
    end
    if budgetWarning then why=why.." | "..budgetWarning end
    if provisional then why=why.." | Provisional benchmark(s)" end
    if approx then why=why.." | Estimated natural roll(s)" end
    -- These are legitimate normal rolled stats. Their weights and roll positions
    -- are scored, but their global scaling/utility is not simulated.
    if info.by["magic find"] or info.by["spirit%"] then
        why=why.." | Percentage affix roll score; not a global scaling calculation"
    end
    return score,why,approx or provisional,fitPct,rollPct,ceilingPct
end
-- Healz-only paper-doll priority uses the same explicit desired stats as the
-- bag policy, independently of whether HoT Stat Weights has every affix set.
-- Other characters keep their own live profile and no Healz defaults leak.
local function priorityScore(info,live)
    if not (UnitName and string.lower(UnitName("player") or "")=="healz") then
        return equippedScore(info,live)
    end
    if not info then return equippedScore(info,live) end
    local p={main={spirit=10,stamina=4,intellect=3},armorType="Plate",healz=true,
        secondary={healing=10,crit=10,haste=8,["spell power"]=8,["spell damage"]=3,
            mp5=2,hit=1,["armor%"]=4,
            ["% more critical healing"]=8,["% more bonus healing"]=10},
        armor=.20}
    -- Optional utility can fill a desired secondary affix slot positively.
    -- It must not set the baseline target or denominator when absent.
    for k,v in pairs(p.secondary) do
        if live and live.secondary[k] then p.secondary[k]=math.max(v,live.secondary[k]) end
    end
    p.mainMax=topWeight(p.main,2);p.secondaryMax=topWeight(p.secondary,3)
    for k,w in pairs({movement=10,["magic find"]=8,["spirit%"]=10}) do
        if info.by[k] then
            p.secondary[k]=math.min(10,math.max(w,live and live.secondary[k] or 0))
        end
    end
    return equippedScore(info,p)
end
local function equippedScoreColor(value)
    if value==nil then return 0.68,0.70,0.74 end
    if value<=70 then return 1,0.38,0.38 end
    if value>=90 then return 0.38,1,0.55 end
    return 1,0.83,0.32
end
-- Native 3.3.5 paper-doll slot buttons. Frame names mapped to real inventory IDs.
local characterButtons={
    [1]="CharacterHeadSlot",[2]="CharacterNeckSlot",[3]="CharacterShoulderSlot",
    [5]="CharacterChestSlot",[6]="CharacterWaistSlot",[7]="CharacterLegsSlot",
    [8]="CharacterFeetSlot",[9]="CharacterWristSlot",[10]="CharacterHandsSlot",
    [11]="CharacterFinger0Slot",[12]="CharacterFinger1Slot",[13]="CharacterTrinket0Slot",
    [14]="CharacterTrinket1Slot",[15]="CharacterBackSlot",[16]="CharacterMainHandSlot",
    [17]="CharacterSecondaryHandSlot",[18]="CharacterRangedSlot"
}
local equippedReadings={}
-- Actual weighted values are separate from the crafting-priority score.
-- Normalize each group by ALL configured weights, exactly as Stat Weights does.
-- Never apply the natural roll estimate to current item values.
local function actualWeightedScore(info,p,v)
    local sum=0
    for _,group in ipairs({p.main,p.secondary}) do
        local total,points=0,0
        for k,w in pairs(group) do total=total+w; points=points+w*(v[k] or 0) end
        if total>0 then sum=sum+points/total end
    end
    sum=sum+(v.armor or 0)*p.armor/10
    if armorLoc[info.loc] and p.armorType==info.subtype then sum=sum*1.10 end
    return sum
end
local function actualValues(info,p,allowSpecial)
    if not info or (not allowSpecial and not ceilingKey(info)) or #info.rolls==0 then return end
    local values,maxima
    if info.actualValues then
        values,maxima=info.actualValues,info.actualMaxima
    else
        values,maxima={},{}
        local function put(k,v)
            if type(v)=="number" and v>=0 then
                values[k]=math.max(values[k] or 0,v)
                maxima[k]=math.max(maxima[k] or 0,v)
            end
        end
        if GetItemStats then
            local ok,stats=pcall(GetItemStats,info.link)
            if ok and type(stats)=="table" then
                for token,v in pairs(stats) do
                    if type(token)=="string" then
                        local k=(token=="RESISTANCE0_NAME" or token=="ITEM_MOD_ARMOR_SHORT") and "armor" or normalizedWeightKey(token,_G[token])
                        put(k,v)
                    end
                end
            end
        end
        -- The hidden tooltip has custom affixes which the stock API may omit.
        for _,line in ipairs(info.lines or {}) do
            local before,amount,after=line:match("^(.-)([%+%-]?%d+%.?%d*)(.*)$")
            if amount and not parseRoll(line,info.improvement) then
                local k=keyOf(trim(before..after))
                if k~="" then put(k,tonumber(amount)) end
            end
        end
        for _,r in ipairs(info.rolls) do
            if type(r.value)=="number" then
                values[r.key]=r.value
                maxima[r.key]=math.max(r.value,(r.high or r.value)*(1+(info.improvement or 0)/100))
            end
        end
        info.actualValues,info.actualMaxima=values,maxima
    end
    -- A missing armor reading on an actual armor piece is not zero armor.
    if (armorLoc[info.loc] or info.loc=="INVTYPE_SHIELD") and p.armor>0 and not values.armor then return end
    return actualWeightedScore(info,p,values),actualWeightedScore(info,p,maxima),values,maxima
end
-- v1.3.6: separate the observed primary budget from ideal affix fit.
-- Read-only diagnostics; no changes to saved ceilings, player weights or gear.
function endgame.active()
    if HoTGearAdvisorUniversal and HoTGearAdvisorUniversal.on(db) then return false end
    return UnitName and string.lower(UnitName("player") or "")=="healz"
end
endgame.weights={spirit=10,stamina=4,intellect=3}
endgame.targets={INVTYPE_FEET="Footwraps of the Lightwell",INVTYPE_CHEST="Pure In Heart",
    INVTYPE_ROBE="Pure In Heart",INVTYPE_SHOULDER="Mantle of the Unwritten Fate"}
endgame.legendary={
    {"footwraps of the lightwell","Priority target: overhealing ward; verify actual absorbs and trade-offs."},
    {"pure in heart","Priority target: Spirit and Spirit-derived healing; compare live sheet."},
    {"mantle of the unwritten fate","Priority target: passive fatal-hit protection; test stack uptime."},
    {"leybound locket of the kirin tor","Support alternative: verify partner uptime and mana savings."},
    {"lightcrozier of shattrath","Staff alternative: compare emergency/echo healing against current artifact."},
    {"martyr's mace of the scarlet crusade","Risky alternative: healing also damages the caster."},
    {"medivh's karazhan treads","Solo alternative: self-healing after large hits."},
    {"spaulders of kalecgos","Mana alternative: mote pickup and instant-heal value."},
    {"spaulders of the shu'halo elder","Solo alternative: Spirit-based self-healing."},
    {"stormcaller's mantle","Conditional alternative: requires Shaman Shield gem."},
    {"val'anyr, hammer of ancient kings","Future one-hand setup: shield proc and two sockets; compare complete loadout."},
    {"veil of minds","Future shield setup: cooldowns and nearby damage reduction."},
    {"wand of the cenarion circle","Ranged alternative: verify direct-heal seed triggers."},
}
function endgame.legendaryNote(info)
    if not endgame.active() or not info or info.quality~=5 then return end
    local name=(info.name or ""):lower()
    for _,entry in ipairs(endgame.legendary) do
        if name:find(entry[1],1,true) then return "Healz Codex: "..entry[2].." Manual review; no automatic BiS claim." end
    end
end
function endgame.equipped(info,p)
    local legacy,why,approx,fit,roll=priorityScore(info,p)
    if not endgame.active() then return legacy,why,approx end
    if not info or not ceilingKey(info) then
        return nil,why,false,nil
    end
    -- Ordinary off-build armor or wrong primary pairs are not assigned a
    -- reassuring quality score merely because unrelated rolls are high.
    local alternateArmor=armorLoc[info.loc] and info.subtype~="Plate"
    local spi=info.by.spirit
    local pair,keys,own=primaryPair(info)
    if not spi or not pair or not (info.by.stamina or info.by.intellect) then
        return nil,"No compatible observed Spirit pair; inspect manually.",false
    end
    local weights=endgame.weights
    local ratio,known,best,family=primaryBenchmark(info,weights)
    if not ratio or not best or not spi.natural or not rollFraction(spi) then
        return nil,"Primary range or comparable budget unavailable.",true
    end
    local current,cap,estimated=0,0,false
    for i,k in ipairs(keys) do
        local r=info.by[k]
        if not r.natural or not rollFraction(r) then return nil,"Primary roll unreadable.",true end
        current=current+r.natural*(weights[k] or 0)
        cap=cap+best[i]*(weights[k] or 0)
        estimated=estimated or r.estimated or false
    end
    if cap<=0 then return nil,"Primary budget unavailable.",true end
    local value=math.floor(math.max(0,math.min(100,100*current/cap))+.5)
    local spiritIndex=keys[1]=="spirit" and 1 or 2
    -- Headroom is a single-stat opportunity, not an invented combined pair.
    local spiritCap=math.max(spi.high,best[spiritIndex])
    local gap=math.max(0,spiritCap-spi.natural)
    local ownGap=math.max(0,spi.high-spi.natural)
    local tier=gap>=12 and "High" or gap>=6 and "Medium" or "Low"
    local conflict=select(4,primaryBudgetEvidence(info,weights))
    local provisional=not known or estimated or conflict~=nil
    local m={gap=gap,ownGap=ownGap,tier=tier,provisional=provisional,spiritCap=spiritCap,
        spiritRoll=math.floor(100*rollFraction(spi)+.5),pairBudget=math.floor(100*ratio+.5),
        legacy=legacy,fit=fit,roll=roll,target=endgame.targets[info.loc],family=family}
    local detail=string.format("Primary quality %d/100 | Spirit natural roll %d%% | Observed primary-pair budget %d%%%s | Spirit headroom +%g base (+%g own range), %s priority%s",
        value,m.spiritRoll,m.pairBudget,known and "" or "~",gap,ownGap,tier,provisional and " (provisional)" or "")
    if legacy~=nil then detail=detail..string.format(" | Ideal-fit diagnostic %d/100; not a replacement score",legacy) end
    if fit then detail=detail..string.format(" | Ideal stat fit %d%%",fit) end
    if roll then detail=detail..string.format(" | Present weighted natural rolls %d%%",roll) end
    if info.quality<4 then detail=detail.." | Below Epic: rarity growth not included" end
    if conflict then detail=detail.." | "..conflict end
    if alternateArmor then
        local key=ceilingKey(info)
        local plate=key and ceilingIndex[(key:gsub("/[^/]+$","/Plate"))]
        local ar=info.by.armor
        local cap=plate and plate.armor and plate.armor.high
        m.alternateArmor=info.subtype
        m.armorNote=info.subtype.." | Healing-first grade uses common observed stat caps across armor types. Paired primary budget stays within type."
        if cap and ar and ar.natural then
            m.armorNote=m.armorNote..string.format(" Natural armor %g vs observed same-tier Plate individual cap %g (not a combined item).",ar.natural,cap)
        else
            m.armorNote=m.armorNote.." Plate armor comparison unavailable."
        end
        detail=detail.." | "..m.armorNote
    end
    if m.target then detail=detail.." | Legendary target: "..m.target end
    return value,detail,provisional,m
end
-- Overall build grade: healing-first heuristic, NOT HPS or a perfect item.
-- Spirit 40%, rolled core/support 50%, Stamina/armor survival 10%.
-- Cross-armor caps are observed independent single-stat amounts, never
-- combined ceilings; paired crafting budgets remain separate.
endgame.quality.defaults={healing=10,crit=10,haste=8,["spell power"]=8,["spell damage"]=3,mp5=2,
    hit=1,["armor%"]=4,["spirit%"]=10,["magic find"]=8,movement=10,
    ["% more critical healing"]=8,["% more bonus healing"]=10}
-- v1.3.9: one common independent stat cap across observed armor types,
-- exact slot/ilvl/rarity only. Does not change or merge saved range groups.
function endgame.quality.crossCap(info,r)
    if not r or not r.high or r.high<=0 then return nil,false end
    local key=ceilingKey(info)
    local cap,known=r.high,false
    local function visit(k)
        local group=ceilingIndex[k]
        local rec=group and group[r.key]
        if rec and rec.high then
            if rec.high>cap then cap=rec.high;known=true end
            if rec.high==cap and (rec.samples or 1)>=2 then known=true end
        end
    end
    if key then
        visit(key)
        if armorLoc[info.loc] then
            for _,sub in ipairs({"Cloth","Leather","Mail","Plate"}) do visit((key:gsub("/[^/]+$","/"..sub))) end
        end
    end
    return cap,known
end
-- Healing-specific, fixed grade weights. The user's /hotsw profile remains
-- intact as an independent raw diagnostic; crafting uses observed ranges.
endgame.quality.healingWeights={healing=10,crit=10,haste=8,["spell power"]=8,
    ["spirit%"]=10,["% more bonus healing"]=10,["% more critical healing"]=8,
    ["spell damage"]=3,mp5=2,hit=1,["armor%"]=1,movement=5,["magic find"]=4}
function endgame.quality.component(info,p)
    local keys=endgame.quality.keys(info)
    local expected=math.max(0,info.quality-1)
    if #keys~=expected then return nil,"Secondary roll count incomplete or unexpected; review manually." end
    if expected==0 then return nil,"No rolled secondaries at this rarity; review rarity potential separately." end
    local weights=endgame.quality.healingWeights
    local sum,points,useful,largest,unwanted,weak=0,0,0,0,{},{}
    local capUncertain=false
    for _,w in pairs(weights) do largest=math.max(largest,w) end
    -- With a live profile all unweighted affixes, including Defense for Healz,
    -- really consume an affix slot. Never treat absence of optional utility as
    -- a missing required affix. Utility can fill a useful slot if present.
    for _,k in ipairs(keys) do
        local r=info.by[k]
        local w=weights[k] or 0
        local frac=rollFraction(r)
        if frac==nil then return nil,"Secondary natural roll unreadable." end
        if w>0 then
            local cap,known=endgame.quality.crossCap(info,r)
            local amount=cap and r.natural and math.min(1,r.natural/cap) or frac
            capUncertain=capUncertain or not known
            sum=sum+w;points=points+w*(.40*frac+.60*amount);useful=useful+1
            if frac<.35 then weak[#weak+1]=(r.label or k) end
        else unwanted[#unwanted+1]=(r.label or k) end
    end
    local best,count=sum,0
    local pair=primaryPair(info)
    local groupKey=ceilingKey(info)
    local key=groupKey and pair and info.affinity and groupKey.."/"..info.affinity.."/"..pair
    local sets=key and endgame.quality.sets[key]
    for sig in pairs(sets or {}) do
        local val,n=0,0
        for k in sig:gmatch("[^|]+") do val=val+(weights[k] or 0);n=n+1 end
        if n==expected then count=count+1;best=math.max(best,val) end
    end
    -- Prior complete witnessed affinity sets remain evidence, but no
    -- affinity bonus enters the healing-first equipped grade. Absolute
    -- stat preference and observed amounts decide its secondary component.
    local coverage=useful/expected
    local affinityFit=best>0 and math.min(coverage,sum/best) or 0
    local absolute=largest>0 and math.min(1,sum/(largest*expected)) or 0
    -- Affinity fit is recorded as a crafting diagnostic only.
    local fit=absolute
    local roll=sum>0 and points/sum or 0
    local result=100*fit*(.35+.65*roll)
    return result,{count=count,fit=affinityFit,absolute=absolute,roll=roll,unwanted=unwanted,weak=weak,
        useful=useful,expected=expected,provisional=count<3 or capUncertain}
end
function endgame.overall(info,p)
    if HoTGearAdvisorUniversal and HoTGearAdvisorUniversal.on(db) then
        local profile=HoTGearAdvisorUniversal.active(db)
        if not info then return nil,"Waiting for item data.",true end
        if HoTGearAdvisorUniversal.special(info) then return nil,"Protected special gear: ordinary crafting quality is not applicable.",true end
        if not HoTGearAdvisorUniversal.configured(profile) then return nil,"No enabled active build configured.",true end
        if not HoTGearAdvisorUniversal.complete(info) then return nil,"Incomplete natural rolls; manual review.",true end
        local m=HoTGearAdvisorUniversal.rate(info,profile,HoTGearAdvisorUniversal.cap)
        if not m.score then return 0,"No preferred stats for "..profile.name,m.approx end
        return m.grade,string.format("%s | %d/%d preferred | %s%d/100 ceiling-relative quality | fit-weighted diagnostic %d/100 (not an upgrade score)",profile.name,m.matched,m.total,m.approx and "~" or "",m.score,m.grade),m.approx
    end
    if not endgame.active() then return endgame.equipped(info,p) end
    local primary,detail,approx,m=endgame.equipped(info,p)
    if primary==nil then return primary,detail,approx,m end
    -- A single observed primary grade remains available even if secondary
    -- metadata is missing; don't give a high overall grade on partial data.
    if not m or info.quality<2 then return nil,detail.." | Overall grade pending complete rolled affixes.",true,m end
    local secondary,sd=endgame.quality.component(info,p)
    if secondary==nil then return nil,detail.." | "..sd,true,m end
    local sr=info.by.spirit
    local spCap,spKnown=endgame.quality.crossCap(info,sr)
    if not spCap or not sr.natural then return nil,detail.." | Spirit value unavailable.",true,m end
    local pr=100*(.70*math.min(1,sr.natural/spCap)+.30*rollFraction(sr))
    approx=approx or not spKnown
    -- Survival only occupies 10% of the grade. Missing Stamina contributes
    -- zero, not an automatic veto. Armor is compared in absolute terms.
    local sta=info.by.stamina
    local staCap,staKnown=endgame.quality.crossCap(info,sta)
    local survival=staCap and sta.natural and 100*math.min(1,sta.natural/staCap) or 0
    if sta then approx=approx or not staKnown or sta.estimated end
    local inherent,inherentLabel,inherentRoll
    if armorLoc[info.loc] or info.loc=="INVTYPE_SHIELD" then
        local r=info.by.armor
        local cap,known=endgame.quality.crossCap(info,r)
        if not cap or not r.natural or rollFraction(r)==nil then return nil,detail.." | Armor range unavailable.",true,m end
        inherent=100*math.min(1,r.natural/cap)
        inherentRoll=math.floor(100*rollFraction(r)+.5)
        inherentLabel="Armor (absolute)"
        survival=.60*survival+.40*inherent
        approx=approx or r.estimated or not known
    elseif endgame.quality.nativeWeapon(info) and info.by["spell power"] then
        local r=info.by["spell power"]
        local cap,known=endgame.quality.crossCap(info,r)
        if not cap or not r.natural or rollFraction(r)==nil then return nil,detail.." | Native spell power range unavailable.",true,m end
        inherent=100*(.30*rollFraction(r)+.70*math.min(1,r.natural/cap))
        inherentRoll=math.floor(100*rollFraction(r)+.5)
        inherentLabel="Native spell power"
        secondary=.80*secondary+.20*inherent
        approx=approx or r.estimated or not known
    end
    local ordinary=.40*pr+.50*secondary+.10*survival
    local rarity=({[2]=.90,[3]=.96,[4]=1})[info.quality] or 1
    local grade=math.floor(math.max(0,math.min(100,ordinary*rarity))+.5)
    approx=approx or sd.provisional
    for _,k in ipairs(endgame.quality.keys(info)) do approx=approx or info.by[k].estimated or false end
    m.primary=primary;m.primaryComponent=math.floor(pr+.5);m.secondary=math.floor(secondary+.5)
    m.inherent=inherent and math.floor(inherent+.5);m.inherentLabel=inherentLabel;m.grade=grade;m.unwanted=sd.unwanted;m.weak=sd.weak
    m.affixSets=sd.count;m.provisional=approx;m.survival=math.floor(survival+.5);m.crossSpiritCap=spCap
    local issue
    if #sd.unwanted>0 then issue="Unweighted: "..table.concat(sd.unwanted,", ")
    end
    if #sd.weak>0 then issue=(issue and issue.."; " or "").."Low secondary rolls: "..table.concat(sd.weak,", ") end
    if inherentRoll and inherentRoll<35 then issue=(issue and issue.."; " or "")..inherentLabel.." natural roll "..inherentRoll.."%" end
    if m.spiritRoll<70 then issue=(issue and issue.."; " or "").."Spirit natural roll "..m.spiritRoll.."%" end
    m.issue=issue or "Good core rolls; compare actual stats and utility"
    if m.alternateArmor then m.issue=m.alternateArmor.." | "..m.issue end
    local breakdown=string.format("Overall build grade %d/100 | Primary component %d/100 (observed primary quality %d/100) | Secondary component %d/100 (%d/%d weighted affixes; %d observed same-affinity set(s))",
        grade,m.primaryComponent,primary,m.secondary,sd.useful,sd.expected,sd.count)
    breakdown=breakdown..string.format(" | Survival component %d/100 (10%% weight) | Spirit cap %g (observed individual, cross-armor where applicable)",m.survival,spCap)
    if inherent then breakdown=breakdown..string.format(" | %s component %d/100 (natural roll %d%%)",inherentLabel,m.inherent,inherentRoll) end
    if info.quality<4 then breakdown=breakdown.." | Below Epic" end
    if approx then breakdown=breakdown.." | Provisional evidence" end
    return grade,breakdown.." | "..m.issue.."\n"..detail,approx,m
end
function endgame.gradeColor(value)
    if not endgame.active() or value==nil then return equippedScoreColor(value) end
    if value<60 then return 1,0.38,0.38 end
    if value<75 then return 1,0.83,0.32 end
    if value<85 then return 0.68,0.93,0.40 end
    return 0.38,1,0.55
end
function endgame.gradeBand(value)
    if value<60 then return "Weak" end
    if value<75 then return "Serviceable" end
    if value<85 then return "Solid" end
    return "Strong"
end
function endgame.rawDetail(info,p)
    if not endgame.active() or not info or not p then return end
    local value=actualValues(info,p,true)
    if value then
        return string.format("Current configured raw score %.1f (not HPS; global scaling and special effects excluded)",value)
    end
end
-- The live unit sheet may include temporary buffs and the old item. These
-- estimates only illustrate a modifier delta at the current sheet scale.
-- Never feed them into the raw score, ceiling observations or automatic cyan.
function endgame.modifierDelta(new,old)
    local out={}
    local function add(k,label,base,unit)
        local delta=(new[k] or 0)-(old[k] or 0)
        if math.abs(delta)<.001 then return end
        local s=string.format("%s %+.1f pp",label,delta)
        if type(base)=="number" and base>0 then
            s=s..string.format(" (~%+.0f %s at current sheet scale; not a swap prediction)",base*delta/100,unit)
        end
        out[#out+1]=s
    end
    local spirit,healing
    if UnitStat then local ok,_,effective=pcall(UnitStat,"player",5); if ok then spirit=effective end end
    if GetSpellBonusHealing then local ok,v=pcall(GetSpellBonusHealing); if ok then healing=v end end
    add("spirit%","More Spirit",spirit,"Spirit")
    add("% more bonus healing","More Bonus Healing",healing,"healing")
    add("% more critical healing","More Critical Healing")
    add("magic find","Magic Find")
    add("movement","Movement Speed")
    return #out>0 and table.concat(out,"; ") or nil
end
-- A competitive completed item with a new healing multiplier deserves a
-- manual look even when the raw numeric/old fixed healing score misses it.
-- No speculative rarities, inferior proven bases or major survival losses.
function endgame.multiplierReview(info,kind,new,old,value,oldValue)
    if not endgame.active() or info.quality~=4 or kind=="weakBudget" or kind=="dead" or kind=="wrongPair"
        or not oldValue or oldValue<=0 or value<oldValue*.90 then return false end
    if not info.by.spirit or not (info.by.stamina or info.by.intellect) then return false end
    if armorLoc[info.loc] and info.subtype~="Plate" then return false end
    for _,k in ipairs({"spirit","stamina","armor"}) do
        if (new[k] or 0)<(old[k] or 0)*.90 then return false end
    end
    for _,k in ipairs({"spirit%","% more bonus healing","% more critical healing"}) do
        if (new[k] or 0)>(old[k] or 0)+.001 then return true end
    end
    return false
end
local compareSlots={
    INVTYPE_HEAD={1},INVTYPE_NECK={2},INVTYPE_SHOULDER={3},INVTYPE_CHEST={5},INVTYPE_ROBE={5},
    INVTYPE_WAIST={6},INVTYPE_LEGS={7},INVTYPE_FEET={8},INVTYPE_WRIST={9},INVTYPE_HAND={10},
    INVTYPE_FINGER={11,12},INVTYPE_TRINKET={13,14},INVTYPE_CLOAK={15},
    INVTYPE_RANGED={18},INVTYPE_RANGEDRIGHT={18},INVTYPE_THROWN={18},INVTYPE_RELIC={18},
    INVTYPE_2HWEAPON={16},INVTYPE_WEAPONMAINHAND={16},INVTYPE_WEAPONOFFHAND={17},INVTYPE_SHIELD={17},INVTYPE_HOLDABLE={17},
}
if HoTGearAdvisorUniversal then
    -- Compare legal actual configurations. All reads come from current worn
    -- references or actual cached bag links; never invent a companion weapon.
    local U=HoTGearAdvisorUniversal
    local function oneHand(x) return x and (x.loc=="INVTYPE_WEAPON" or x.loc=="INVTYPE_WEAPONMAINHAND") end
    local function offHand(x,dual)
        return x and (x.loc=="INVTYPE_SHIELD" or x.loc=="INVTYPE_HOLDABLE" or
            (dual and (x.loc=="INVTYPE_WEAPON" or x.loc=="INVTYPE_WEAPONOFFHAND")))
    end
    local function items(a,b) local x={};if a then x[#x+1]=a end;if b then x[#x+1]=b end;return x end
    U.upgrade=function(info,profile)
        if not GetInventoryItemLink or not U.compatiblePrimary(info,profile) then return false,false end
        local level=UnitLevel and UnitLevel("player")
        local dual=false
        if type(CanDualWield)=="function" then local ok,v=pcall(CanDualWield);dual=ok and v~=nil and v~=false and v~=0 end
        local function worn(slot)
            local link=GetInventoryItemLink("player",slot)
            if not link then
                -- Distinguish an actually empty slot from an uncached item
                -- when the client offers an independent inventory ID/texture.
                local present
                if type(GetInventoryItemID)=="function" then local ok,v=pcall(GetInventoryItemID,"player",slot);present=ok and v and v~=0 end
                if not present and type(GetInventoryItemTexture)=="function" then local ok,v=pcall(GetInventoryItemTexture,"player",slot);present=ok and v end
                if present then return {name="Unread "..(slots[slot] or "slot"),rolls={},by={}},"Equipped reading pending" end
                return nil,nil
            end
            local e=equippedReadings[slot]
            if e and e.link==link and e.info then return e.info,nil end
            return {link=link,name="Unread "..(slots[slot] or "slot"),rolls={},by={}}, "Equipped reading pending"
        end
        local best
        local function offer(old,new,slot,reason)
            -- A no-op is never an upgrade (even when the bag holds an identical copy).
            local same=#old==#new
            if same then for i=1,#old do if old[i].link~=new[i].link then same=false;break end end end
            if same then return end
            local d=U.compare(info,old,new,profile,{level=level,slot=slot,manual=reason})
            best=U.bestComparison(best,d)
        end
        local loc=info.loc
        local weapon=loc=="INVTYPE_WEAPON" or loc=="INVTYPE_2HWEAPON" or loc=="INVTYPE_WEAPONMAINHAND" or loc=="INVTYPE_WEAPONOFFHAND" or loc=="INVTYPE_SHIELD" or loc=="INVTYPE_HOLDABLE"
        if weapon then
            local main,mErr=worn(16);local off,oErr=worn(17)
            local old=items(main,off)
            local err=mErr or oErr
            if off and off.loc=="INVTYPE_2HWEAPON" then err=err or "Two-handed offhand configuration; verify special weapon rules" end
            if main and main.loc=="INVTYPE_2HWEAPON" and off then err=err or "Unusual equipped two-hand/offhand configuration" end
            if loc=="INVTYPE_2HWEAPON" then
                offer(old,{info},"Main hand + off hand",err)
            else
                if oneHand(info) then
                    -- If replacing a two-hander, a one-hander alone can be
                    -- valid. Evaluate available real compatible offhands too.
                    if main and main.loc=="INVTYPE_2HWEAPON" then
                        offer(old,{info},"Main hand + off hand",err)
                        for link in pairs(bagWork.carried or bagWork.active) do
                            local x=cache[link]
                            if link~=info.link and offHand(x,dual) then offer(old,{info,x},"Main hand + off hand",err) end
                        end
                    else
                        offer(old,items(info,off),"Main hand + off hand",err)
                    end
                end
                if offHand(info,dual) then
                    if oneHand(main) then offer(old,{main,info},"Main hand + off hand",err)
                    else
                        local found=false
                        for link in pairs(bagWork.carried or bagWork.active) do
                            local x=cache[link]
                            if link~=info.link and oneHand(x) then found=true;offer(old,{x,info},"Main hand + off hand",err) end
                        end
                        if not found then offer(old,{info},"Main hand + off hand",err or "No verified compatible main-hand companion") end
                    end
                elseif loc=="INVTYPE_WEAPONOFFHAND" then
                    offer(old,items(main,info),"Main hand + off hand","Dual-wield eligibility not verified")
                end
            end
        else
            for _,slot in ipairs(compareSlots[loc] or {}) do
                local old,err=worn(slot)
                offer(items(old),{info},slots[slot],err)
            end
        end
        return best and best.status=="upgrade" or false,best and (best.status=="manual" or best.status=="future") or false,best
    end
end
function endgame.healingPoints(info)
    local v={}
    for _,r in ipairs(info.rolls or {}) do if type(r.value)=="number" then v[r.key]=r.value end end
    return (v.spirit or 0)+.60*(v.healing or 0)+.55*(v.crit or 0)+.50*(v.haste or 0)+.50*(v["spell power"] or 0)
end
function endgame.bagDetails(info)
    if HoTGearAdvisorUniversal and HoTGearAdvisorUniversal.on(db) then return HoTGearAdvisorUniversal.describe(info and info.loot) end
    if not endgame.active() or not info then return {} end
    local out={}
    local legendary=endgame.legendaryNote(info)
    if legendary then out[#out+1]=legendary end
    local base=endgame.legendaryBaseNote and endgame.legendaryBaseNote(info)
    if base then out[#out+1]=base end
    if not info.by or not info.by.spirit or not GetInventoryItemLink then return out end
    local p=scoreProfile()
    local targets=compareSlots[info.loc]
    if not p or not targets then return out end
    local value,_,new=actualValues(info,p,true)
    if not value then return out end
    for _,slot in ipairs(targets) do
        local link=GetInventoryItemLink("player",slot)
        local e=equippedReadings[slot]
        local worn=link and e and e.link==link and e.info
        if worn and link~=info.link and (slot~=16 and slot~=17 or (worn.loc==info.loc and worn.subtype==info.subtype
            and not (info.loc=="INVTYPE_2HWEAPON" and GetInventoryItemLink("player",17)))) then
            local oldValue,_,old=actualValues(worn,p,true)
            if oldValue then
                local deltas={}
                for _,k in ipairs({"spirit","stamina","intellect","healing","spell power","crit","haste","armor","armor%","mp5","spell damage","hit"}) do
                    local d=(new[k] or 0)-(old[k] or 0)
                    if math.abs(d)>.001 then deltas[#deltas+1]=string.format("%s %+g",k,d) end
                end
                out[#out+1]=string.format("Current swap vs %s (%s): raw configured score %.1f vs %.1f | %s%s",
                    slots[slot],worn.name or "worn",value,oldValue,#deltas>0 and table.concat(deltas,", ") or "no flat-stat change",
                    (not ceilingKey(worn) or not ceilingKey(info)) and " | Special effects/sockets not valued; manual comparison" or "")
                if ceilingKey(info) and ceilingKey(worn) then
                    out[#out+1]=string.format("Current healing-stat proxy %.1f vs %.1f (explicit rolls, not HPS; no armor-type bonus)",endgame.healingPoints(info),endgame.healingPoints(worn))
                end
                if ceilingKey(info) and ceilingKey(worn) and info.quality==4 and worn.quality==4 then
                    local ng,_,na=endgame.overall(info,p)
                    local og,_,oa=endgame.overall(worn,p)
                    if ng and og then out[#out+1]=string.format("Build grade (not an upgrade decision): %s%d/100 vs %s%d/100%s",na and "~" or "",ng,oa and "~" or "",og,armorLoc[info.loc] and info.subtype~=worn.subtype and " | Same healing-first grade scale; survival differs" or "") end
                end
                local modifiers=endgame.modifierDelta(new,old)
                if modifiers then out[#out+1]="Modifier/utility trade-off: "..modifiers end
            end
        end
    end
    return out
end
local function protectedLoss(new,old)
    local names={["magic find"]="Magic Find",["spirit%"]="% More Spirit",movement="Movement Speed",
        ["% more critical healing"]="% More Critical Healing",["% more bonus healing"]="% More Bonus Healing"}
    local lost={}
    for k,label in pairs(names) do
        if (new[k] or 0)+0.001<(old[k] or 0) then lost[#lost+1]=label end
    end
    table.sort(lost)
    return #lost>0 and table.concat(lost,", ") or nil
end
local dungeonCompare
upgradeAdvisor=function(info,state,reason)
    if filterMode()=="dungeon" and dungeonCompare then return dungeonCompare(info,state,reason) end
    -- Preserve all special items, and do not guess when a comparison is incomplete.
    local function review(why)
        return "okay",why.." "..reason
    end
    if not GetInventoryItemLink then return state,reason end
    local p=scoreProfile()
    local targets=compareSlots[info.loc]
    local genericWeapon=info.loc=="INVTYPE_WEAPON"
    if genericWeapon and filterMode()=="dungeon" then targets={} end
    for i=1,18 do
        if slots[i] and GetInventoryItemLink("player",i)==info.link then
            return "okay","Same link as equipped; keep for manual comparison."
        end
    end
    if not p or not targets then
        if state=="scrap" then return review("No reliable equipped comparison; inspect manually.") end
        return state,reason
    end
    local value,ceiling,values,maxima=actualValues(info,p)
    if value==nil then
        if state=="scrap" then return review("Actual stats are incomplete; inspect manually.") end
        return state,reason
    end
    -- Only compare like-for-like weapons. A change of weapon setup can alter
    -- talents, dual-wield or shield use; never recommend a swap from that score.
    local unknown,loss,potential,best=genericWeapon,nil,false,nil
    local function offbuildNoSpirit()
        -- A physical weapon is not a Healz alternative simply because its
        -- weapon configuration cannot be compared. Do not override an actual
        -- upgrade, a valuable caster weapon, or unreadable primary stats.
        if filterMode()~="dungeon" or state~="scrap" or values.spirit or not primaryPair(info) or not ceilingKey(info) then return false end
        local loc=info.loc
        if not (loc:find("WEAPON",1,true) or loc:find("RANGED",1,true) or loc=="INVTYPE_THROWN" or armorLoc[loc] or loc=="INVTYPE_CLOAK" or loc=="INVTYPE_NECK" or loc=="INVTYPE_FINGER" or loc=="INVTYPE_SHIELD") then return false end
        for _,k in ipairs({"healing","spell power","spell damage","mp5","spirit%","magic find","movement","% more critical healing"}) do
            if (values[k] or 0)>0 then return false end
        end
        return (values.strength or 0)>0 or (values.agility or 0)>0
    end
    local function dominatedBySpecial(worn)
        -- Only a KNOWN special worn armor item can bypass the special-item
        -- review guard. Every positively weighted raw stat on the candidate,
        -- at its current natural ceiling, must be already matched or beaten.
        if filterMode()~="dungeon" or state~="scrap" or not worn or ceilingKey(worn) or not worn.subtype or not worn.quality or not worn.level
            or not armorLoc[info.loc] or not armorLoc[worn.loc] or not maxima or not primaryPair(info)
            or (worn.level or 0)<(info.level or math.huge) or (worn.quality or 0)<(info.quality or 0)
            or (p.armorType==info.subtype and worn.subtype~=p.armorType) then return false end
        local _,_,old=actualValues(worn,p,true)
        if not old or not old.armor or not maxima.armor or old.armor<maxima.armor then return false end
        local strict=old.armor>maxima.armor
        for _,group in ipairs({p.main,p.secondary}) do
            for k,w in pairs(group) do
                if w>0 then
                    if (old[k] or 0)<(maxima[k] or 0) then return false end
                    if (old[k] or 0)>(maxima[k] or 0) then strict=true end
                end
            end
        end
        return strict
    end
    for _,slot in ipairs(targets) do
        local link=GetInventoryItemLink("player",slot)
        local e=equippedReadings[slot]
        local worn=link and e and e.link==link and e.info
        if not link then
            if slot==16 or slot==17 or slot==18 then unknown=true
            elseif value>0.05 and (not best or value>best.delta) then
                best={slot=slot,old=0,delta=value,name="empty slot"}
            end
        elseif (slot==16 or slot==17) and (not worn or worn.loc~=info.loc) then
            unknown=true
        elseif slot==16 and info.loc=="INVTYPE_2HWEAPON" and GetInventoryItemLink("player",17) then
            unknown=true
        else
            local old,_,oldValues=actualValues(worn,p)
            if old==nil then
                if not dominatedBySpecial(worn) then unknown=true end
            else
                local lost=protectedLoss(values,oldValues)
                local delta=value-old
                if lost then
                    if delta>0.05 or ceiling>=old-0.05 or state~="scrap" then loss=lost end
                elseif delta>0.05 and (not best or delta>best.delta) then
                    best={slot=slot,old=old,delta=delta,name=worn.name or slots[slot]}
                end
                if ceiling>=old-0.05 then potential=true end
            end
        end
    end
    if best then
        local gain=best.old>0 and string.format("+%.1f%%",100*best.delta/best.old) or string.format("+%.1f points",best.delta)
        return "upgrade",string.format("Estimated actual weighted score %.1f vs %.1f (%s) replacing %s (%s). Compare actual stats before equipping. Crafting: %s",value,best.old,gain,slots[best.slot],best.name,reason)
    end
    if loss then return review("Would lose "..loss.." on at least one comparison; preserve utility.") end
    if unknown then
        if state=="scrap" then
            if offbuildNoSpirit() and not potential then return "scrap","Dungeon filter: off-build gear without Spirit or useful caster stats. "..reason end
            return review("Equipped comparison unavailable or special; inspect manually.")
        end
        return state,reason
    end
    if state=="scrap" and potential then
        return review("Current-tier stat ceiling may compete with your equipped gear; inspect manually.")
    end
    return state,reason
end
-- v1.3.5: current equipment and future crafting are deliberately separate.
-- Dungeon is the Healz-specific fast-cleanup policy. Balanced/Conservative
-- retain the previous less selective rules.
do
    local deadAffix={
        ["block rating"]=true,["shield block rating"]=true,["block value"]=true,
        ["parry rating"]=true,["expertise rating"]=true,["expertise"]=true,
        ["armor penetration rating"]=true,["armor penetration"]=true,
        ["attack power"]=true,["% increased weapon damage"]=true,["increased weapon damage"]=true,
    }
    -- Core throughput and utility are first-class regardless of Stat Weights
    -- configuration. Supporting caster/defensive stats are useful but not core.
    local preferred={healing=true,crit=true,haste=true,["spell power"]=true,["spirit%"]=true,
        ["% more critical healing"]=true,["% more bonus healing"]=true,
        ["magic find"]=true,movement=true}
    local supporting={["spell damage"]=true,mp5=true,["armor%"]=true,hit=true}
    local utility={["magic find"]=true,movement=true,["spirit%"]=true,["% more critical healing"]=true,["% more bonus healing"]=true}
    local lowGrowth={[1]=1.74,[2]=1.39,[3]=1.16,[4]=1}
    local midGrowth={[1]=1.83,[2]=1.45,[3]=1.18,[4]=1}
    local highGrowth={[1]=1.98,[2]=1.55,[3]=1.23,[4]=1}
    local function realSpecial(info)
        if (info.quality or 0)>=5 then return true end
        local t=table.concat(info.lines or {}," "):lower()
        return t:find("primaries on this item are doubled",1,true) or t:find("equip:",1,true)
            or t:find("use:",1,true) or t:find("set:",1,true) or t:find("set bonus",1,true)
            or t:find(" artifact",1,true)
    end
    local function hasSocket(info)
        return table.concat(info.lines or {}," "):lower():find("gem socket",1,true)~=nil
    end
    local function weapon(info)
        local l=info.loc or ""
        return l:find("WEAPON",1,true) or l=="INVTYPE_SHIELD" or l=="INVTYPE_HOLDABLE"
    end
    local function complete(info)
        if not info.level or not info.subtype or #info.rolls==0 then return false end
        local n=0
        for _,k in ipairs(primaryKeys) do
            local r=info.by[k]
            if r then
                if not r.low or not r.high or r.high<r.low or type(r.value)~="number" then return false end
                n=n+1
            end
        end
        if n~=2 and not (n==1 and info.loc=="INVTYPE_TRINKET") then return false end
        -- Live cached item metadata lets us check the ordinary affix count.
        -- Inherent armor, DPS, weapon Spell Power and shield Block are not
        -- rolled secondary slots. A plain socket occupies a slot.
        if info.itemType then
            local secondaries=hasSocket(info) and 1 or 0
            for _,r in ipairs(info.rolls) do
                if not mainKeys[r.key] and r.key~="armor" and r.key~="dps" and r.key~="block"
                    and not (r.key=="spell power" and weapon(info)) then secondaries=secondaries+1 end
            end
            if secondaries<math.max(0,info.quality-1) then return false end
            if armorLoc[info.loc] and not info.by.armor then return false end
        end
        -- A named stat whose range is not parsed is not zero. Ignore effect
        -- text (already protected), and distinguish percentage Spirit.
        for _,line in ipairs(info.lines or {}) do
            local t=line:lower()
            if t:find("spirit",1,true) and not t:find("more spirit",1,true)
                and not t:find("spirit%",1,true) and not info.by.spirit then return false end
            for label,k in pairs({["bonus healing"]="healing",["critical strike rating"]="crit",
                ["haste rating"]="haste",["spell power"]="spell power",["movement speed"]="movement",
                ["magic find"]="magic find"}) do
                if t:find(label,1,true) and not info.by[k] and
                    not (label=="bonus healing" and t:find("more bonus healing",1,true) and info.by["% more bonus healing"]) then return false end
            end
        end
        return true
    end
    local function atLeast(r,threshold)
        return naturalKnown(r) and math.floor(r.percent+0.5)>=threshold
    end
    local function coreQuality(info)
        local count,high,goodSupport,dead=0,0,0,0
        for k in pairs(preferred) do
            local r=info.by[k]
            -- Inherent spell power on caster weapons isn't a random affix.
            if r and not (k=="spell power" and weapon(info)) then
                count=count+1
                if atLeast(r,70) then high=high+1 end
            end
        end
        for k in pairs(supporting) do
            local r=info.by[k]
            if atLeast(r,70) then goodSupport=goodSupport+1 end
        end
        for k in pairs(deadAffix) do if info.by[k] then dead=dead+1 end end
        return count,high,goodSupport,dead
    end
    local function strongPrimary(info)
        local sp,other=info.by.spirit,info.by.stamina or info.by.intellect
        if not naturalKnown(sp) or (other and not naturalKnown(other)) then return false end
        local _,high,support=coreQuality(info)
        local op=other and math.floor(other.percent+0.5) or 100
        local sp=math.floor(sp.percent+0.5)
        -- 70 is the normal target. A high Spirit roll can compensate for a
        -- weaker partner; lower-rarity items have additional affix opportunity.
        return sp>=70 and (op>=70 or (sp>=85 and op>=50)
            or (sp>=80 and op>=50 and (high+support>0 or info.quality<=2)))
    end
    -- Check actual rolled affixes, excluding inherent armor/DPS/native
    -- weapon Spell Power. A green check requires >=86% in both desirable
    -- natural primaries and every already-rolled relevant affix. The >=70%
    -- review band can tolerate a limited supporting-roll trade-off.
    local function affixBand(info,threshold,coreOnly)
        local core,count=0,0
        for _,r in ipairs(info.rolls) do
            local k=r.key
            if not mainKeys[k] and k~="armor" and k~="dps" and k~="block"
                and not (k=="spell power" and weapon(info)) then
                if not (preferred[k] or (not coreOnly and supporting[k]))
                    or not atLeast(r,threshold) then return false,core,count end
                count=count+1
                if preferred[k] then core=core+1 end
            end
        end
        return true,core,count
    end
    local function exceptionalNonPlate(info)
        local spirit,other=info.by.spirit,info.by.stamina or info.by.intellect
        if not atLeast(spirit,95) or not atLeast(other,95) then return false end
        -- Natural armor is an inherent roll, not a random affix. All actual
        -- random affixes must be core desired stats and >=95%. No allowance
        -- for off-build/supporting affixes on non-Plate crafting bases.
        local uncertain=false
        for _,r in ipairs(info.rolls) do
            local k=r.key
            if not mainKeys[k] and k~="armor" and k~="dps" and k~="block" then
                if not preferred[k] then return false end
                if not naturalKnown(r) then uncertain=true
                elseif not atLeast(r,95) then return false end
            end
        end
        if uncertain then return nil end
        return true
    end
    local function excellentWeapon(info)
        local spirit=info.by.spirit
        local other=info.by.stamina or info.by.intellect
        local _,high,support,dead=coreQuality(info)
        if not naturalKnown(spirit) then return nil end
        if not other then return spirit.percent>=95 and high>=1 and dead<2 end
        if not naturalKnown(other) then return nil end
        if dead>=2 then return false end
        -- Alternate weapon setups can change overall healing, damage,
        -- talent bonuses and weapon restrictions. Do not hard-reject a proven
        -- high-Spirit caster setup because a supporting primary missed 50%.
        -- Death's Kiss: 84% Spirit, 48% Stamina, 92% Haste, native SP.
        local highCore=false
        for k in pairs(preferred) do
            local r=info.by[k]
            if r and not (k=="spell power" and weapon(info)) and naturalKnown(r)
                 and r.percent>=86 then highCore=true end
        end
        local spellPower=info.by["spell power"]
        local caster=spellPower and type(spellPower.value)=="number" and spellPower.value>0
        if spirit.percent>=80 and highCore and (caster or other.percent>=70 or high>=2) then return true end
        -- A white/green with two desirable rolls leaves room for further
        -- healing affixes; current quality is not the final comparison.
        if strongPrimary(info) and (info.quality<=2 or high>=1 or support>=2) then return true end
        return false
    end
    -- Choose a single matching observed Epic primary-range profile. Different
    -- observed budget variants are not joined. Use the one closest to measured
    -- rarity growth, not always the largest. A conflicting variant is uncertain.
    local function matchingEpic(info)
        local signature=projectionSignature(info)
        local key=ceilingKey(info)
        if not signature or not key or info.quality>=4 then return end
        local loc,level,_,subtype=key:match("^([^/]+)/(%d+)/([^/]+)/(.+)$")
        if not loc then return end
        local group=ceilingIndex[table.concat({loc,level,"4",subtype},"/")]
        local variants=group and group.__ranges and group.__ranges[signature]
        local best,bestCost,bestId
        for id,record in pairs(variants or {}) do
            local cost,ok=0,true
            for _,k in ipairs(primaryKeys) do
                local r=info.by[k]
                if r then
                    local rr=record[k]
                    if not rr or rr[2]<=0 or r.high<=0 then ok=false;break end
                    local ratio=rr[2]/r.high
                    if ratio<lowGrowth[info.quality]*0.90 or ratio>highGrowth[info.quality]*1.10 then ok=false;break end
                    cost=cost+math.abs(ratio-midGrowth[info.quality])
                end
            end
            if ok and (not bestCost or cost<bestCost or (cost==bestCost and id<bestId)) then
                best,bestCost,bestId=record,cost,id
            end
        end
        if best then return best,true end
        -- Older saved versions know joint maxima but not exact low endpoints.
        -- Use one observed vector and infer lows proportionally, never join.
        local pair,keys,own=primaryPair(info)
        local rec=pair and group and group.__pairs and group.__pairs[pair]
        for id,v in pairs(rec and rec.families[info.affinity] or {}) do
            local a,b=v[1]/own[1],v[2]/own[2]
            local q=info.quality
            if a>=lowGrowth[q]*0.90 and a<=highGrowth[q]*1.10 and b>=lowGrowth[q]*0.90 and b<=highGrowth[q]*1.10 then
                local cost=math.abs(a-midGrowth[q])+math.abs(b-midGrowth[q])
                if not bestCost or cost<bestCost or (cost==bestCost and id<bestId) then
                    bestCost,bestId=cost,id
                    best={}
                    for j,k in ipairs(keys) do best[k]={info.by[k].low*v[j]/own[j],v[j]} end
                end
            end
        end
        return best,false
    end
    local function project(info)
        if not ceilingKey(info) or not info.by.spirit or not complete(info) then return end
        local q=info.quality
        local record,exact=matchingEpic(info)
        local values,upper,ceiling={}, {}, {}
        local mixed,uncertain=false,false
        for _,r in ipairs(info.rolls) do
            local f=rollFraction(r)
            if f==nil or r.estimated then
                uncertain=true
            else
                local k=r.key
                local v=r.natural or r.value
                local rr=record and record[k]
                if q==4 then
                    values[k]=v;upper[k]=v;ceiling[k]=r.high
                elseif rr and k~="armor" and k~="dps" then
                    values[k]=rr[1]+(rr[2]-rr[1])*f
                    -- Matching natural range evidence is still an estimate,
                    -- not a guarantee; rounding slack and inferred lows.
                    upper[k]=values[k]+(exact and 1 or 2)
                    ceiling[k]=rr[2]
                elseif k:find("%%") or utility[k] then
                    -- Percentage affixes have their own caps and can stay
                    -- constant across rarities. Do not multiply them blindly.
                    values[k]=v;upper[k]=v;ceiling[k]=r.high
                    mixed=true
                else
                    local m,h=midGrowth[q],highGrowth[q]
                    -- Native weapon SP has its own much smaller rarity
                    -- growth in observed caster weapons. This is an estimate.
                    if k=="spell power" and weapon(info) then
                        m=({[1]=1.17,[2]=1.11,[3]=1.06})[q]
                        h=({[1]=1.26,[2]=1.20,[3]=1.13})[q]
                    end
                    values[k]=v*m;upper[k]=v*h+1;ceiling[k]=r.high*m
                    mixed=true
                end
            end
        end
        if not values.spirit then return end
        return {values=values,upper=upper,ceiling=ceiling,remaining=math.max(0,4-q),
            evidence=record and (exact and "matching observed Epic primary ranges" or "matching observed Epic pair; inferred lows") or "estimated rarity growth; matching Epic ranges not observed",
            mixed=mixed,uncertain=uncertain}
    end
    projectionDetail=function(info)
        if not info.quality or info.quality>=4 or realSpecial(info) then return end
        local x=project(info)
        if not x then return end
        local parts={}
        for _,k in ipairs({"spirit","stamina","intellect","healing","crit","haste","armor","spell power","movement","magic find","spirit%"}) do
            if x.values[k] then
                parts[#parts+1]=string.format("%s ~%.0f%s",k,x.values[k],x.ceiling[k] and string.format(" (cap ~%.0f)",x.ceiling[k]) or "")
            end
        end
        return "Projected Epic (retained natural rolls; not guaranteed): "..table.concat(parts,", ")
            .." | "..x.remaining.." unrolled affix slot(s); optional utility not required or assumed | "..x.evidence
            ..(x.mixed and "; unobserved stats estimated" or "")..(x.uncertain and "; incomplete roll estimates" or "")
    end
    dungeonCraftAdvice=function(info)
        if not info.quality or not info.loc then return "pending","Item information is not cached yet.","uncertain" end
        if realSpecial(info) then return "okay","Protected: legendary, artifact, doubled primaries, set or genuine special effect.","protected" end
        if #info.rolls==0 then return "pending","Natural stat ranges not available yet.","uncertain" end
        if not complete(info) then return "okay","Incomplete primary or affix data; inspect manually.","uncertain" end
        local by,spirit=info.by,info.by.spirit
        if not spirit then
            -- Intellect, Magic Find, movement and plain sockets do not replace
            -- Spirit. Real artifacts/effects were excluded above.
            return "scrap","Healz: no flat Spirit; ordinary off-build gear, regardless of caster stats or utility.","noSpirit"
        end
        if armorLoc[info.loc] and info.subtype~="Plate" and not endgame.active() then
            local other=by.stamina or by.intellect
            if not naturalKnown(spirit) or (other and not naturalKnown(other)) or (info.improvement or 0)>0 then
                return "okay","Non-Plate armor with unreadable/estimated natural primary rolls; inspect before scrapping.","estimate"
            end
            local exception=exceptionalNonPlate(info)
            if exception==nil then return "okay","Non-Plate has exceptional primaries but incomplete core affix rolls; inspect manually.","estimate" end
            if exception then
                return "okay","Exceptional non-Plate: desired primaries and all existing random core affixes 95%+; manual review only.","nonPlateException"
            end
            if endgame.active() then
                return "scrap","Healz: ordinary non-Plate; needs a convincing healing advantage or retained crafting potential versus equipped gear.","nonPlate"
            end
            return "scrap","Healz: non-Plate armor requires both desired primaries and every existing random core affix at 95%+; ordinary non-Plate rejected.","nonPlate"
        end
        if hasSocket(info) then return "okay","Spirit and socket: preserve for special comparison.","protected" end
        local dead={}
        for k in pairs(deadAffix) do if by[k] then dead[#dead+1]=by[k].label or k end end
        table.sort(dead)
        if #dead>=2 then
            return "scrap","Healz: two or more dead secondary affixes ("..table.concat(dead,", ").."); reject crafting base.","dead"
        end
        local other=by.stamina or by.intellect
        local count,high,support,deadCount=coreQuality(info)
        if not naturalKnown(spirit) or (other and not naturalKnown(other)) or (info.improvement or 0)>0 then
            return "okay","Natural rolls or prior enhancement require manual review.","estimate"
        end
        if not other and info.loc~="INVTYPE_TRINKET" then
            if spirit.percent<95 and not (spirit.percent>=85 and high>0) then
                return "scrap","Healz: Spirit with unwanted Strength/Agility; not an exceptional alternative.","wrongPair"
            end
            return "okay","Exceptional Spirit with off-build primary; compare alternate setup.","candidate"
        end
        local sp,op=math.floor(spirit.percent+0.5),other and math.floor(other.percent+0.5) or 100
        local q=info.quality
        local ratio,known,budgetDetail,budgetConflict=primaryBudgetEvidence(info)
        local goodUtility=false
        for k in pairs(utility) do
            local r=by[k]
            if r and naturalKnown(r) and r.percent>=70 then goodUtility=true end
        end
        if ratio<0.80 then
            return "scrap","Healz: inferior crafting base; "..budgetDetail.." (below 80% threshold). High rolls cannot recover this primary budget.","weakBudget"
        end
        if sp<15 and (op<60 or info.loc=="INVTYPE_TRINKET" or high==0) then
            return "scrap","Healz: very low retained Spirit roll; poor crafting base.","weak"
        end
        local primaryStrong=strongPrimary(info)
        local baseStrong=ratio>=0.80
        -- Existing affixes matter. A Common has three chances; a green has
        -- two; a blue one; a finished Epic needs its actual useful affixes.
        local affixesStrong=(q==1)
            or (q==2 and (high>=1 or support>=1 or (sp>=85 and op>=85 and deadCount==0)))
            or (q==3 and high>=1 and deadCount==0)
            or (q==4 and high>=2 and deadCount==0)
        if primaryStrong and baseStrong and affixesStrong and deadCount==0 then
            local detail=string.format("Spirit %.0f%%, partner %.0f%%; %d high core and %d high supporting affix(es); %s.",
                sp,op,high,support,budgetDetail)
            local band,greenCore=affixBand(info,86,false)
            local green=sp>=86 and op>=86 and band
                and (q<=2 or (q==3 and greenCore>=1) or (q==4 and greenCore>=2))
            if budgetConflict then
                return "okay","Strong natural rolls, but "..budgetConflict.."; verify before crafting. "..detail,"strong"
            end
            if not known then
                return "okay","Strong natural rolls but primary budget is provisional; verify the base before investing. "..detail,"strong"
            end
            if ratio<.90 then
                return "okay","Competitive rolls but 80-89% primary budget: review, not a green crafting base. "..detail,"strong"
            end
            if not green then
                return "okay","Review-band rolls (70-85%, or a strong Spirit trade-off); not an 86%+ finished craft base. "..detail,"strong"
            end
            if q<4 then
                return "great","86%+ crafting potential: "..detail.." Retained rolls; "..(4-q).." unrolled Epic affix slot(s).","strong"
            end
            return "great","86%+ finished Epic base for improvement; "..detail,"strong"
        end
        -- Utility is not a substitute for Spirit, but a high utility roll on
        -- Spirit-based gear can matter even with imperfect ordinary rolls.
        if goodUtility and sp>=30 then
            return "okay","Useful high utility roll on Spirit gear; compare against worn utility and retained stats.","candidate"
        end
        if (sp<50 and high==0) or (sp<70 and op<70 and high==0) or (q>=3 and sp<70 and high==0) then
            return "scrap","Healz: weak retained rolls or no high core affix; rarity growth does not reroll existing stats.","weak"
        end
        if q>=3 and high==0 and not (sp>=85 and op>=70 and q==3) then
            return "scrap","Healz: no high core healing affix and too little remaining craft opportunity.","weak"
        end
        return "okay",(budgetConflict and ("Primary budget uncertain: "..budgetConflict.."; do not invest before review.")
            or (known and "Build-compatible primaries; evaluate retained rolls at Epic quality."
            or "Build-compatible primaries; limited ceiling evidence, not a perfect-budget claim.")),"candidate"
    end
    -- Diagnostic only. Generous allowance for unrolled affixes is used to
    -- AVOID over-rejecting promising bases, never to claim a future roll.
    -- Use observed same-slot Epic stat ranges and worn stat values; an unknown
    -- stat pool is not assumed to guarantee the best affix. We add an explicit
    -- uncertainty allowance based on the primary budget when records are sparse.
    local function opportunity(info,p,x,old)
        if x.remaining<=0 then return 0 end
        local denominator=0
        for _,w in pairs(p.secondary) do denominator=denominator+w end
        if denominator<=0 then return 0 end
        local budget=math.max(x.ceiling.spirit or 0,x.ceiling.stamina or 0,x.ceiling.intellect or 0)
        local key=ceilingKey(info)
        local l,il,_,sub=key:match("^([^/]+)/(%d+)/([^/]+)/(.+)$")
        local group=ceilingIndex[table.concat({l,il,"4",sub},"/")] or {}
        local points={}
        for k,w in pairs(p.secondary) do
            if not info.by[k] and not deadAffix[k] then
                local rec=group[k]
                local cap=math.max((rec and rec.high) or 0,old[k] or 0)
                -- Deliberately generous uncertainty margin; not a stated
                -- legal max and not printed as a projected affix.
                if k=="healing" or k=="crit" or k=="haste" then cap=math.max(cap,budget*1.25) end
                points[#points+1]=cap*w/denominator
            end
        end
        table.sort(points,function(a,b)return a>b end)
        local total=0
        for i=1,math.min(x.remaining,#points) do total=total+points[i] end
        if armorLoc[info.loc] and p.armorType==info.subtype then total=total*1.10 end
        return total
    end
    -- Separate healing-oriented comparison from raw Stat Weights armor bonus.
    -- These are relative points, not actual HPS or a global multiplier model.
    local function healingScore(info,v)
        local total=(v.spirit or 0)*1.0+(v.stamina or 0)*0.25+(v.intellect or 0)*0.20
        total=total+(v.healing or 0)*0.60+(v.crit or 0)*0.55+(v.haste or 0)*0.50
        total=total+(v["spell power"] or 0)*0.50+(v["spell damage"] or 0)*0.18+(v.mp5 or 0)*0.15
        return total
    end
    local function healingHeadroom(info,x,old)
        local available={}
        local budget=math.max(x.ceiling.spirit or 0,x.ceiling.stamina or 0,x.ceiling.intellect or 0)
        -- Only an upper screening allowance, not predicted affixes. No future
        -- utility multipliers, no repeated affix and no assumed perfect roll.
        for k,w in pairs({healing=.60,crit=.55,haste=.50}) do
            if not info.by[k] then
                local cap=math.max((old[k] or 0),budget*.80)
                available[#available+1]=cap*w*.80
            end
        end
        table.sort(available,function(a,b)return a>b end)
        local sum=0; for i=1,math.min(x.remaining,#available) do sum=sum+available[i] end
        return sum
    end
    -- v1.3.8: independent manual healing review. Use explicit tooltip
    -- roll values only (no stock API Spell Power/Bonus Healing alias).
    -- No change to ceiling storage, cyan weights or hypothetical new affixes.
    local function explicitRolls(info)
        local v={}
        for _,r in ipairs(info.rolls or {}) do
            if type(r.value)=="number" then v[r.key]=r.value end
        end
        return v
    end
    local function alternateCore(v)
        return (v.healing or 0)*.60+(v.crit or 0)*.55+(v.haste or 0)*.50
            +(v["spell power"] or 0)*.50
    end
    local function alternateReview(info,kind)
        if not endgame.active() or weapon(info) or not ceilingKey(info)
            or not complete(info) or kind=="dead" or kind=="noSpirit" or kind=="estimate" then return end
        local sp=info.by.spirit
        if not naturalKnown(sp) then return end
        local other=info.by.stamina or info.by.intellect
        local _,_,_,dead=coreQuality(info)
        if dead>=2 or (other and not naturalKnown(other)) then return end
        local q=info.quality
        local x=project(info)
        if not x or x.uncertain then return end
        -- Evaluate a finished item as it is; use midpoint retained rolls
        -- for a lower rarity. Do not count unrolled future secondaries.
        local v=q==4 and explicitRolls(info) or x.values
        if not other and q<3 then return end
        if q<4 and other and select(1,primaryBudgetEvidence(info))<.80 then return end
        for _,slot in ipairs(compareSlots[info.loc] or {}) do
            local link=GetInventoryItemLink("player",slot)
            local e=equippedReadings[slot]
            local worn=link and e and e.link==link and e.info
            if worn and worn.link~=info.link and ceilingKey(worn) and worn.by.spirit and (not armorLoc[info.loc] or worn.by.armor) then
                local old=explicitRolls(worn)
                local oldCore,newCore=alternateCore(old),alternateCore(v)
                local oldH=(old.spirit or 0)+oldCore
                local newH=(v.spirit or 0)+newCore
                local spKeep=(v.spirit or 0)>=old.spirit*.90
                local gain=newH-oldH
                local globalGain=false
                for _,k in ipairs({"spirit%","% more bonus healing","% more critical healing"}) do
                    if (v[k] or 0)>(old[k] or 0)+.001 then globalGain=true end
                end
                local highRetainedCore=atLeast(info.by.healing,70) or atLeast(info.by.crit,70)
                    or atLeast(info.by.haste,70) or atLeast(info.by["spell power"],70)
                local substantial=spKeep and gain>=math.max(15,oldH*.12) and newCore-oldCore>=15
                    and (q==4 or highRetainedCore)
                local multiplier=spKeep and q==4 and globalGain and newH>=oldH*.90
                -- A targeted lower-rarity matched-style alternate may be
                -- worth inspecting before investing. Require good actual
                -- retained primaries, no dead affixes and no assumed gain.
                local craft=kind=="nonPlate" and q<=2 and other
                    and sp.percent>=85 and other.percent>=75 and dead==0 and spKeep
                    and (q==1 or atLeast(info.by.healing,70) or atLeast(info.by.crit,70)
                        or atLeast(info.by.haste,70) or atLeast(info.by["spell power"],70)
                        or atLeast(info.by["spirit%"],70) or atLeast(info.by["% more bonus healing"],70)
                        or atLeast(info.by["% more critical healing"],70))
                if substantial or multiplier or craft then
                    local label=craft and not (substantial or multiplier) and "Alternate armor craft review (retained primaries; unrolled affixes NOT assumed)"
                        or (multiplier and not substantial and "Healing modifier alternative" or "Healing-stat alternative")
                    local loss=protectedLoss(v,old)
                    return string.format("%s: %s vs %s (%s); %sSpirit %+.0f, Stamina %+.0f, armor %+.0f; retained healing proxy %.1f vs %.1f (not HPS). Manual review only; %s%s.",
                        label,info.subtype,worn.name or "worn",worn.subtype,q<4 and "estimated Epic " or "",
                        (v.spirit or 0)-old.spirit,(v.stamina or 0)-(old.stamina or 0),
                        (v.armor or 0)-(old.armor or 0),newH,oldH,
                        q<4 and "rarity growth uncertain; no future affixes assumed" or "test actual survival and throughput",
                        loss and ("; loses "..loss) or "")
                end
            end
        end
    end
    local function alternateWeaponReview(info)
        if not endgame.active() or not weapon(info) or not ceilingKey(info) or not complete(info) then return false end
        local by=info.by
        local sp,other,native=by.spirit,by.stamina or by.intellect,by["spell power"]
        if not naturalKnown(sp) or not naturalKnown(other) or not naturalKnown(native) or native.value<=0 then return false end
        local _,_,_,dead=coreQuality(info)
        if dead>=2 then return false end
        -- Finished caster staff with high Spirit, partner and native SP,
        -- plus a high real caster affix. Rare one-hand base must already
        -- have a high Spirit AND a real rolled healing/crit/haste affix.
        if info.loc=="INVTYPE_2HWEAPON" and info.quality==4 and sp.percent>=75
            and other.percent>=70 and native.percent>=85
            and (atLeast(by.healing,70) or atLeast(by.crit,70) or atLeast(by.haste,70) or atLeast(by["spell damage"],70)) then
            return true
        end
        if info.quality==3 and sp.percent>=85
            and (atLeast(by.healing,80) or atLeast(by.crit,80) or atLeast(by.haste,80)) then return true end
        return false
    end
    function endgame.legendaryBaseNote(info)
        if not endgame.active() or not info or info.quality~=4 or not ceilingKey(info) or not complete(info) then return end
        local target=endgame.targets[info.loc]
        local chest=info.loc=="INVTYPE_CHEST" or info.loc=="INVTYPE_ROBE"
        if not target or not (info.affinity=="hierophant" or (not chest and (info.affinity=="faceless" or info.affinity=="physician"))) then return end
        local sp,other=info.by.spirit,info.by.stamina or info.by.intellect
        if not atLeast(sp,85) or not atLeast(other,50) then return end
        local budget,known,_,conflict=primaryBudgetEvidence(info)
        local cap,capKnown=endgame.quality.crossCap(info,sp)
        if not known or budget<.90 or conflict or not capKnown or not cap or not sp.natural or sp.natural<cap*.80 then return end
        local _,_,_,dead=coreQuality(info)
        if dead>0 then return end
        local cores=0
        for _,k in ipairs({"healing","crit","haste","spell power","spirit%","% more bonus healing","% more critical healing"}) do
            if atLeast(info.by[k],70) then cores=cores+1 end
        end
        if cores<2 then return end
        return "Legendary-base review: "..target.."; eligible recorded catalyst, strong retained rolls. Verify effect selection and retained stats before spending currency; not a guaranteed result."
    end
    -- v1.3.9: all armor types share the same role-based comparison.
    -- Independent review and craft decisions; no raw armor score veto.
    local function healingArmorReview(info,state,reason,kind)
        if not endgame.active() or not armorLoc[info.loc] then return end
        if not ceilingKey(info) or kind=="estimate" or kind=="protected" or kind=="uncertain" then return state,reason end
        if kind=="noSpirit" then return end -- preserve stock-API missing-range safeguard
        if kind=="dead" then return state,reason end
        local q=info.quality
        local sp=info.by.spirit
        if not sp or not naturalKnown(sp) then return state,reason end
        local x=project(info)
        if not x or x.uncertain then return state,reason end
        local v=q==4 and explicitRolls(info) or x.values
        local current=explicitRolls(info)
        local other=info.by.stamina or info.by.intellect
        local _,_,_,dead=coreQuality(info)
        if dead>=2 or not info.by.armor then return state,reason end
        local slot=(compareSlots[info.loc] or {})[1]
        local link=slot and GetInventoryItemLink("player",slot)
        local e=slot and equippedReadings[slot]
        local worn=link and e and e.link==link and e.info
        local legendaryBase=endgame.legendaryBaseNote(info)
        if not worn or not worn.by.spirit or not worn.by.armor then
            if legendaryBase then return "okay",legendaryBase end
            if state=="great" or state=="okay" then return state,"No reliable worn armor comparison; crafting quality only. "..reason end
            return state,reason
        end
        local old=explicitRolls(worn)
        local oldH=(old.spirit or 0)+alternateCore(old)
        local newH=(v.spirit or 0)+alternateCore(v)
        local coreGain=alternateCore(v)-alternateCore(old)
        local gain=newH-oldH
        local retained=(v.spirit or 0)/math.max(old.spirit or 0,1)
        local budget,known,budgetDetail,conflict=primaryBudgetEvidence(info)
        local strongCoreCount=0
        for _,k in ipairs({"healing","crit","haste","spell power","spirit%","% more bonus healing","% more critical healing"}) do
            if atLeast(info.by[k],70) then strongCoreCount=strongCoreCount+1 end
        end
        local strongCore=strongCoreCount>0
        local proxyGood=gain>=math.max(15,oldH*.12) and coreGain>=15
        local function liveAmount(fn,...)
            if type(fn)~="function" then return end
            local ok,_,effective=pcall(fn,...)
            if ok and type(effective)=="number" and effective>0 then return effective end
        end
        local liveSpirit=liveAmount(UnitStat,"player",5)
        local limitedWholeSpiritLoss=q==4 and liveSpirit and retained>=.50
            and (old.spirit-(v.spirit or 0))<=liveSpirit*.025
            and strongCoreCount>=2 and gain>=math.max(30,oldH*.25)
        -- Whole-item Spirit can fall modestly when the core compensates.
        -- Finished gear can retain >=70%, or a bounded whole-sheet loss
        -- with two strong core rolls; lower-rarity base uses >=75%.
        -- A very high retained Spirit can compensate for one weaker rolled
        -- healing affix, never for unrolled imagined affixes.
        local highSpiritUseful=sp.percent>=95 and alternateCore(v)>0 and dead==0
        local substantial=proxyGood and (retained>=(q==4 and .70 or .75) or limitedWholeSpiritLoss)
            and (q==4 or strongCore or highSpiritUseful)
            and (q==4 or (other and budget>=.80) or (not other and q>=3))
        local globalGain=false
        for _,k in ipairs({"spirit%","% more bonus healing","% more critical healing"}) do
            if (v[k] or 0)>(old[k] or 0)+.001 then globalGain=true end
        end
        local lost=protectedLoss(v,old)
        local function detail(label)
            return string.format("%s: %s vs %s (%s) | %sSpirit %+.0f, Stamina %+.0f, armor %+.0f | healing-stat proxy %.1f vs %.1f (not HPS)%s%s",
                label,info.subtype,worn.name or "worn",worn.subtype,q<4 and "estimated Epic " or "",
                (v.spirit or 0)-old.spirit,(v.stamina or 0)-(old.stamina or 0),(v.armor or 0)-(old.armor or 0),
                newH,oldH,q<4 and "; rarity growth uncertain; no unrolled affixes counted" or "; verify survival and actual healing",
                (lost and ("; loses "..lost) or "")..(not ceilingKey(worn) and "; worn special effect not valued" or ""))
        end
        -- Cyan is CURRENT actual ordinary gear only. Significant defense
        -- loss remains review, not scrap. Use live whole-character amounts
        -- only if available; fall back to item-relative conservative limits.
        local armorLoss=math.max(0,(old.armor or 0)-(current.armor or 0))
        local staminaLoss=math.max(0,(old.stamina or 0)-(current.stamina or 0))
        local liveArmor=liveAmount(UnitArmor,"player")
        local liveSta=liveAmount(UnitStat,"player",3)
        local defenseOK=armorLoss<=(liveArmor and liveArmor*.10 or (old.armor or 0)*.10)
            and staminaLoss<=(liveSta and liveSta*.08 or (old.stamina or 0)*.10)
            and (current["armor%"] or 0)+5>=(old["armor%"] or 0)
        local actualH=(current.spirit or 0)+alternateCore(current)
        if ceilingKey(worn) and complete(worn) and other and not protectedLoss(current,old) and kind~="wrongPair"
            and defenseOK and (current.spirit or 0)>=(old.spirit or 0)*.85
            and actualH-oldH>=math.max(5,oldH*.05) then
            return "upgrade",string.format("Estimated current healing-stat upgrade: %s vs %s (%s) | Spirit %+g, Stamina %+g, armor %+g | actual healing-stat proxy %.1f vs %.1f (not HPS); verify survival%s",
                info.subtype,worn.name or "worn",worn.subtype,(current.spirit or 0)-old.spirit,(current.stamina or 0)-(old.stamina or 0),
                (current.armor or 0)-(old.armor or 0),actualH,oldH,kind=="weakBudget" and "; inferior crafting base; do not invest" or "")
        end
        -- A strong ordinary crafting base (same-tier budget and retained
        -- rolls) can be green irrespective of armor type or raw armor score.
        if state=="great" and q<4 and other and budget>=.90 and known and not conflict
            and retained>=.80 and (newH>=oldH*.90 or (q==1 and sp.percent>=86)) then
            return "great",detail("Strong crafting base; "..x.remaining.." unrolled Epic affix slot(s)").."; "..reason
        end
        -- Flag a proven strong eligible purple independently of its
        -- immediate swap merit; a special effect is never assumed.
        if legendaryBase then
            return state=="great" and "great" or "okay",detail(legendaryBase)
        end
        if substantial or (q==4 and retained>=.85 and gain>=math.max(5,oldH*.05) and other) then
            return "okay",detail("Healing-stat alternative")..(kind=="weakBudget" and "; inferior crafting budget; do not invest" or "")
        end
        if q==4 and globalGain and retained>=.80 and newH>=oldH*.90 and other then
            return "okay",detail("Healing modifier alternative")
        end
        if q<4 and state=="okay" and other and budget>=.80 and retained>=.85 and dead==0
            and ((q==1 and sp.percent>=65 and other.percent>=70 and retained>=.90)
                or (kind=="strong" and (q==1 or newH>=oldH*.85))
                or (sp.percent>=85 and other.percent>=70 and (q==1 or strongCore))) then
            return "okay",detail("Retained crafting potential; not an immediate upgrade")
        end
        if state=="great" and q==4 and retained>=.90 and newH>=oldH*.95 then
            return "great",detail("Strong finished crafting base; review actual trade-offs")
        end
        -- A good retained Spirit increase with a usable partner can
        -- preserve a lower rarity base even if no healing affix has rolled.
        -- Require a real projected gain, not hypothetical future slots.
        if q<4 and other and budget>=.80 and sp.percent>=60 and dead<2
            and retained>=1.05 and newH>=oldH*1.03 then
            return "okay",detail("Retained Spirit crafting review; future affixes not assumed")
        end
        -- Preserve meaningful utility separately; do not rescue Spiritless
        -- or weak-budget low-rarity bases just for speculative rolls.
        if (q==4 or budget>=.80) and retained>=.85 and dead==0 then
            for k in pairs(utility) do
                if (v[k] or 0)>(old[k] or 0)+.01 and atLeast(info.by[k],70) then return "okay",detail("Useful Spirit-based modifier/utility alternative") end
            end
        end
        return "scrap",reason.." | Retained healing-first comparison does not show a convincing gain or strong crafting base."
    end
    dungeonCompare=function(info,state,reason)
        local _,_,kind=dungeonCraftAdvice(info)
        if kind=="protected" or kind=="uncertain" or state=="pending" then return state,reason end
        if not GetInventoryItemLink then return state,reason end
        for i in pairs(slots) do
            if GetInventoryItemLink("player",i)==info.link then return "okay","Same link as equipped; keep for manual comparison." end
        end
        local mixedState,mixedReason=healingArmorReview(info,state,reason,kind)
        if mixedState then return mixedState,mixedReason end
        local alternate=alternateReview(info,kind)
        if kind=="nonPlate" or kind=="nonPlateException" then
            if alternate then return "okay",alternate end
            return state,reason
        end
        local p=scoreProfile()
        local value,_,values
        if p then value,_,values=actualValues(info,p,true) end
        if kind=="noSpirit" then
            -- A stock API reading of Spirit means tooltip data is incomplete.
            if values and (values.spirit or 0)>0 then return "okay","Spirit is present in actual stats but its roll is missing; inspect manually." end
            return "scrap",reason
        end
        if not p or not value then
            if kind=="dead" or kind=="wrongPair" then return "scrap",reason end
            return "okay","No reliable actual-stat comparison; "..reason
        end
        local targets=compareSlots[info.loc]
        if info.loc=="INVTYPE_WEAPON" then targets={} end
        if not targets then return state,reason end
        local x=project(info)
        local best,unknown,plausible,retainedCompetes,compared,loss=false,false,false,false,false,nil
        local healingPlausible,healingUpgrade,utilityTradeoff=false,false,false
        local multiplierTradeoff=false
        local anyUtilityGain=false
        for _,slot in ipairs(targets) do
            local link=GetInventoryItemLink("player",slot)
            local e=equippedReadings[slot]
            local worn=link and e and e.link==link and e.info
            local weaponMismatch=(slot==16 or slot==17) and (not worn or worn.loc~=info.loc or worn.subtype~=info.subtype)
                or (slot==16 and info.loc=="INVTYPE_2HWEAPON" and GetInventoryItemLink("player",17))
            if not link then
                if slot==16 or slot==17 or slot==18 then unknown=true
                elseif value>0.05 and (not best or value>best.delta) then best={slot=slot,old=0,delta=value,name="empty slot"} end
            elseif weaponMismatch or not worn then unknown=true
            else
                local old,_,oldValues=actualValues(worn,p,true)
                if not old then unknown=true
                else
                    compared=true
                    local lost=protectedLoss(values,oldValues)
                    local delta=value-old
                    -- A raw-score arrow cannot replace a proc, socket, doubled
                    -- primary or artifact; special worn gear is comparison-only.
                    local healerNow,healerOld=healingScore(info,values),healingScore(worn,oldValues)
                    local eligiblePair=info.by.spirit and (info.by.stamina or info.by.intellect or info.loc=="INVTYPE_TRINKET")
                    local typeMatch=not armorLoc[info.loc] or (info.subtype=="Plate" and (not endgame.active() or worn.subtype==info.subtype))
                    local rawGain=delta>0.05 and healerNow>=healerOld*0.97
                    -- If a meaningful actual healer gain is obscured by a
                    -- modest armor-weighted score decrease, require comparable
                    -- survival stats and virtually preserved flat Spirit.
                    local healerGain=healerNow>healerOld*1.05 and delta>=-old*.04
                        and (values.spirit or 0)>=(oldValues.spirit or 0)*.95
                        and (values.stamina or 0)>=(oldValues.stamina or 0)*.90
                        and (values.armor or 0)>=(oldValues.armor or 0)*.90
                    local clearNow=rawGain or healerGain
                    local strength=rawGain and delta/math.max(old,1) or (healerNow-healerOld)/math.max(healerOld,1)
                    if ceilingKey(worn) and not lost and eligiblePair and typeMatch
                        and kind~="dead" and kind~="wrongPair" and clearNow and (not best or strength>(best.strength or 0)) then
                        best={slot=slot,old=old,delta=delta,name=worn.name or slots[slot],strength=strength,
                            healer=not rawGain and {new=healerNow,old=healerOld} or nil}
                    end
                    if ceilingKey(worn) and eligiblePair and kind~="dead" and kind~="wrongPair"
                        and healerNow>healerOld*1.03 then healingUpgrade=true end
                    if lost and (clearNow or healerNow>healerOld) then utilityTradeoff=true end
                    if ceilingKey(worn) and ceilingKey(info) and endgame.multiplierReview(info,kind,values,oldValues,value,old) then
                        multiplierTradeoff=true
                    end
                    if lost then loss=lost end
                    for k in pairs(utility) do
                        if (values[k] or 0)>(oldValues[k] or 0)+0.01 then anyUtilityGain=true end
                    end
                    if x and not x.uncertain then
                        local projected=actualWeightedScore(info,p,x.upper)
                        local generous=projected+opportunity(info,p,x,oldValues)
                        -- Preserve partial evidence and borderline estimates.
                        -- A mediocre base with no real upgrade cannot be rescued
                        -- by perfect maximum rolls it does not actually have.
                        local severelyBehind=not ceilingKey(worn) and armorLoc[info.loc]
                            and (oldValues.spirit or 0)>0 and (x.upper.spirit or 0)<oldValues.spirit*0.72
                            and (x.upper.stamina or x.upper.intellect or 0)<(oldValues.stamina or oldValues.intellect or 0)*0.75
                            and generous<old
                        local margin=(not x.evidence:find("matching observed Epic",1,true)
                            and info.by.spirit.percent>=80) and 0.87 or 0.94
                        if generous>=old*margin and not severelyBehind then plausible=true end
                        if projected>=old*0.98 then retainedCompetes=true end
                        local hProjected=healingScore(info,x.upper)
                        local hGenerous=hProjected+healingHeadroom(info,x,oldValues)
                        -- Compare retained healer stats plus LIMITED unknown
                        -- affix headroom, independent of the raw armor points.
                        if not severelyBehind and hGenerous>=healerOld*.93 then healingPlausible=true end
                    else unknown=true end
                end
            end
        end
        if best then
            if best.healer then
                return "upgrade",string.format("Estimated current healer-stat score %.1f vs %.1f (+%.1f%%) replacing %s (%s); raw weighted score %.1f vs %.1f. Utility preserved; verify actual trade-offs before equipping. Crafting: %s",
                    best.healer.new,best.healer.old,100*(best.healer.new-best.healer.old)/math.max(best.healer.old,1),slots[best.slot],best.name,value,best.old,reason)
            end
            local gain=best.old>0 and string.format("+%.1f%%",100*best.delta/best.old) or string.format("+%.1f points",best.delta)
            return "upgrade",string.format("Estimated actual weighted score %.1f vs %.1f (%s) replacing %s (%s). Compare actual stats before equipping. Crafting: %s",value,best.old,gain,slots[best.slot],best.name,reason)
        end
        if alternate and state~="great" then return "okay",alternate end
        if kind=="estimate" then return "okay",reason end
        if kind=="dead" or kind=="wrongPair" then return "scrap",reason end
        if kind=="weakBudget" then
            if healingUpgrade or utilityTradeoff or anyUtilityGain then
                return "okay","Actual healing or utility trade-off only; not a crafting base. "..reason
            end
            if unknown then return "okay","Actual equipped comparison incomplete; not a crafting base. "..reason end
            return "scrap",reason
        end
        if weapon(info) and (not compared or not ceilingKey(equippedReadings[16] and equippedReadings[16].info)) then
            local excellent=excellentWeapon(info)
            if excellent==false and alternateWeaponReview(info) then
                return "okay","Caster alternate weapon review: strong retained Spirit and actual caster affix(s); compare complete weapon setup and special effects. No predicted upgrade. "..reason
            end
            if excellent==false then return "scrap","Healz: not a strong retained-roll alternate weapon base; "..reason end
            return "okay","Promising alternate weapon setup; actual caster/Spirit trade-off requires manual character-sheet or combat comparison. "..reason
        end
        if healingUpgrade or utilityTradeoff then
            return "okay","Healing or utility trade-off: compare current actual stats manually. "..reason
        end
        if multiplierTradeoff then
            return "okay","Competitive completed item gains a global healing modifier; compare live character sheet. "..reason
        end
        -- A craft recommendation is NOT vetoed by a raw armor-heavy score.
        -- It still needs a sensible budget and a plausible healing improvement,
        -- unless the equipped comparison is unavailable or the ranges provisional.
        if kind=="strong" then
            if healingPlausible or plausible then
                if loss and info.quality==4 then return "okay","Strong finished base, but would lose "..loss.."; compare manually. "..reason end
                return state,"Retained-roll crafting potential; no immediate upgrade claimed. "..reason
            end
            if unknown or (x and not x.uncertain and not x.evidence:find("matching observed Epic",1,true) and info.quality<4) then
                return "okay","Strong base with unconfirmed projected comparison; test before investing. "..reason
            end
            if compared then return "scrap","Strong natural rolls but retained Epic healing potential is reliably below this equipped slot. "..reason end
            return state,reason
        end
        if anyUtilityGain and kind~="weak" then return "okay","Useful Spirit-based utility gain; compare manually. "..reason end
        if kind=="weak" then
            -- Do not rescue poor crafting rolls just for hypothetical new
            -- affixes; the immediate-upgrade check already ran.
            if retainedCompetes or healingUpgrade then return "okay","Current or retained stats may compete; inspect manually. "..reason end
            return "scrap",reason
        end
        if unknown then return "okay","Equipped comparison or projection incomplete; "..reason end
        if healingPlausible or plausible then
            return "okay","Retained Epic healing potential may compete; natural rolls/affixes are not all strong. "..reason
        end
        if compared then return "scrap","Healz: retained Epic healing potential is below equipped gear, even with limited affix headroom. "..reason end
        return state,reason
    end
end

local function profileSignature()
    local p=scoreProfile()
    if not p then return "" end
    local keys={tostring(p.armor),p.armorType}
    for _,group in ipairs({p.main,p.secondary}) do
        for k,v in pairs(group) do keys[#keys+1]=k.."="..v end
    end
    table.sort(keys)
    return table.concat(keys,";")
end
local lastProfileSignature
local scoreFrames={}
local function equippedReading(slot,link,now)
    local e=equippedReadings[slot]
    if not e or e.link~=link then
        e={link=link,nextTry=0,tries=0}
        equippedReadings[slot]=e
    end
    if not e.info or (#e.info.rolls==0 and now>=e.nextTry and e.tries<4) then
        if now<e.nextTry or e.tries>=4 then return e end
        e.info=scan(link)
        comparisonDirty=true
        e.tries=e.tries+1
        e.nextTry=now+2
    end
    return e
end
local function drawEquippedScore(button,value,approx,info)
    local U=HoTGearAdvisorUniversal
    if U and U.on(db) then
        if scoreFrames[button] then scoreFrames[button]:Hide() end
        if not info then U.hide(button,true);return end
        U.paint(button,U.evaluate(info,db.lootProfilesV140,U.cap,U.pair,nil,true),db.style or "marks",true)
        return
    elseif U then U.hide(button,true) end
    local b=scoreFrames[button]
    if not b then
        b=CreateFrame("Frame",nil,button)
        b:EnableMouse(false)
        b:SetFrameLevel((button:GetFrameLevel() or 0)+13)
        b:SetPoint("BOTTOM",button,"BOTTOM",0,2)
        b:SetWidth(26); b:SetHeight(15)
        local bg=b:CreateTexture(nil,"BACKGROUND")
        bg:SetAllPoints(b)
        bg:SetTexture(0.025,0.035,0.045,0.92)
        b.text=b:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
        b.text:SetPoint("CENTER",b,"CENTER",0,0)
        scoreFrames[button]=b
    end
    local r,g,blue=endgame.gradeColor(value)
    b.text:SetText(value~=nil and ((approx and "~" or "")..tostring(value)) or "--")
    b.text:SetTextColor(r,g,blue)
    b:Show()
end
local function updateEquippedScores(now)
    if not db or not db.equippedScores then
        for _,f in pairs(scoreFrames) do f:Hide() end
        if HoTGearAdvisorUniversal then for b in pairs(HoTGearAdvisorUniversal.equippedFrames) do HoTGearAdvisorUniversal.hide(b,true) end end
        return
    end
    local p=scoreProfile()
    local budget=2 -- spread expensive tooltip reads across update ticks
    for slot=1,18 do
        local name=characterButtons[slot]
        local button=name and _G[name]
        if button and button.IsVisible and button:IsVisible() then
            local link=GetInventoryItemLink("player",slot)
            if link then
                local e=equippedReadings[slot]
                local needs=not e or e.link~=link or not e.info or (#e.info.rolls==0 and now>=e.nextTry and e.tries<4)
                if needs and budget>0 and ((HoTGearAdvisorUniversal and HoTGearAdvisorUniversal.on(db)) or p or (UnitName and string.lower(UnitName("player") or "")=="healz")) then
                    e=equippedReading(slot,link,now)
                    budget=budget-1
                end
                local value,why,approx
                if e and e.link==link then value,why,approx=endgame.overall(e.info,p) end
                drawEquippedScore(button,value,approx,e and e.link==link and e.info or nil)
            else
                if scoreFrames[button] then scoreFrames[button]:Hide() end
                if HoTGearAdvisorUniversal then HoTGearAdvisorUniversal.hide(button,true) end
            end
        elseif button then
            if scoreFrames[button] then scoreFrames[button]:Hide() end
            if HoTGearAdvisorUniversal then HoTGearAdvisorUniversal.hide(button,true) end
        end
    end
end
local function showPriorities()
    if not GetInventoryItemLink then return end
    local p=scoreProfile()
    local result,manual={},{}
    for slot,name in pairs(slots) do
        local link=GetInventoryItemLink("player",slot)
        if link then
            local e=equippedReading(slot,link,GetTime())
            local value,_,approx,meta=endgame.overall(e and e.info,p)
            if value~=nil then result[#result+1]={slot=slot,name=name,value=value,approx=approx,meta=meta}
            else manual[#manual+1]=name end
        end
    end
    table.sort(result,function(a,b)
        if a.value==b.value and a.meta and b.meta and a.meta.gap~=b.meta.gap then return a.meta.gap>b.meta.gap end
        return a.value==b.value and a.slot<b.slot or a.value<b.value
    end)
    table.sort(manual)
    if HoTGearAdvisorUniversal and HoTGearAdvisorUniversal.on(db) then say("Active-profile fit-weighted diagnostics, lowest first; inspect dual ratings and actual comparisons.")
    elseif endgame.active() then say("Overall build grades (healing-first, lowest first; inspect actual stats and crafting headroom):")
    else say("Crafting priorities (lowest score first; not actual upgrade scores):") end
    for i=1,math.min(5,#result) do
        local x=result[i]
        if x.meta then
            say(string.format("%s: %s%d/100 | Spirit component %d | secondary %d | +%g base Spirit | %s%s",x.name,x.approx and "~" or "",x.value,
                x.meta.primaryComponent,x.meta.secondary,x.meta.gap,x.meta.issue,x.meta.target and (" | legendary target: "..x.meta.target) or ""))
        else say(x.name..": "..(x.approx and "~" or "")..x.value.."/100") end
    end
    if endgame.active() then
        say("Legendary target plan (separate from ordinary roll headroom): Feet - "..endgame.targets.INVTYPE_FEET.."; Chest - "..endgame.targets.INVTYPE_CHEST.."; Shoulders - "..endgame.targets.INVTYPE_SHOULDER)
    end
    if #manual>0 then say("Manual comparison / special or unreadable: "..table.concat(manual,", ")) end
    if #result==0 then say("No ranked items yet. Open character window or inspect gear.") end
end
local function equippedTooltipSlot(tip,link)
    local owner=tip.GetOwner and tip:GetOwner()
    for id,name in pairs(characterButtons) do
        if owner and owner==_G[name] and GetInventoryItemLink("player",id)==link then return id end
    end
end
local function addEquippedScoreToTooltip(tip,link,slot)
    if not db or not db.equippedScores or tip.hotGearScoreLink==link then return end
    slot=slot or equippedTooltipSlot(tip,link)
    if not slot then return end
    local p=scoreProfile()
    local info
    if (HoTGearAdvisorUniversal and HoTGearAdvisorUniversal.on(db)) or p or (UnitName and string.lower(UnitName("player") or "")=="healz") then
        local e=equippedReading(slot,link,GetTime())
        info=e and e.info
    end
    local value,why,approx,meta=endgame.overall(info,p)
    local r,g,b=endgame.gradeColor(value)
    if HoTGearAdvisorUniversal and HoTGearAdvisorUniversal.on(db) then
        tip.hotGearScoreLink=link
        local U=HoTGearAdvisorUniversal
        if info then
            local e=U.evaluate(info,db.lootProfilesV140,U.cap,U.pair,nil,true)
            U.renderTooltip(tip,info,e,db.lootProfilesV140,true)
            if db.lootProfilesV140.tooltipMode=="detailed" then
                addAffinityToTooltip(tip,info)
                tip:AddLine("Full observed ceiling evidence: /hgear hover or /hgear bags.",.63,.69,.78,true)
            end
        end
        return
    end
    tip.hotGearScoreLink=link
    tip:AddLine(" ")
    tip:AddLine((endgame.active() and "Overall build grade: " or "Crafting priority score: ")..(value~=nil and ((approx and "~" or "")..value.."/100") or "Not ranked"),r,g,b)
    if endgame.active() and value~=nil and meta then
        tip:AddLine(string.format("%s | Spirit %d | Secondary %d | Survival %d%s",endgame.gradeBand(value),meta.primaryComponent,meta.secondary,meta.survival,
            meta.inherent and (" | "..(meta.inherentLabel or "Inherent").." "..meta.inherent) or ""),0.85,0.85,0.85,true)
        tip:AddLine(meta.issue,0.96,0.81,0.58,true)
        if meta.armorNote then tip:AddLine(meta.armorNote,0.96,0.81,0.58,true) end
        tip:AddLine(string.format("Spirit roll %d%%; +%g base Spirit headroom | %d observed affinity set(s)%s",
            meta.spiritRoll,meta.gap,meta.affixSets,approx and " (provisional)" or ""),0.72,0.82,0.92,true)
        if meta.target then tip:AddLine("Legendary target: "..meta.target,0.82,0.72,1,true) end
    else tip:AddLine(why,0.85,0.85,0.85,true) end
    addAffinityToTooltip(tip,info)
    if value~=nil then tip:AddLine(endgame.active() and "Healing-first grade: 40% Spirit, 50% core/secondary, 10% survival; no preferred armor bonus. Not HPS or chance of upgrade. /hgear priorities ranks weakest grades." or "Lower scores suggest crafting priority. Compare actual stats before equipping.",0.68,0.72,0.78,true) end
    local legendary=endgame.legendaryNote(info); if legendary then tip:AddLine(legendary,0.82,0.72,1,true) end
    local raw=endgame.rawDetail(info,p); if raw then tip:AddLine(raw,0.75,0.85,0.95,true) end
    if info then local detail=ceilingDetail(info,true); if detail then tip:AddLine(detail,0.76,0.82,0.90,true) end end
    if info and info.by then
        if info.by["magic find"] then
            tip:AddLine("Protected utility: preserve Magic Find when upgrading this slot.",1,0.83,0.32,true)
        end
        if info.by["spirit%"] then
            tip:AddLine("Protected utility: preserve % More Spirit when upgrading this slot.",1,0.83,0.32,true)
        end
        if info.by.movement then
            tip:AddLine("Movement utility: compare speed before replacing.",1,0.83,0.32,true)
        end
    end
    tip:AddLine("Equipped gear: keep until a suitable replacement is ready.",0.68,0.72,0.78,true)
end

local function formatRoll(r)
    local base=r.estimated and string.format("~%.1f",r.natural) or string.format("%g",r.natural)
    local p=r.percent and string.format("%s%.0f%%",r.estimated and "~" or "",r.percent) or "?"
    if r.estimated or r.bonus then return string.format("%s %g [%g-%g] base %s (%s)",r.label,r.value,r.low,r.high,base,p) end
    return string.format("%s %g [%g-%g] (%s)",r.label,r.value,r.low,r.high,p)
end
local function formatItem(info,where,isEquipped)
    local list={string.format("%s | %s | %s | %s | ilvl %s%s",info.name,qualityNames[info.quality] or "Unknown",info.subtype or "?",info.loc or "?",tostring(info.level or "?"),where and " | "..where or "")}
    if isEquipped then
        list[#list+1]=string.format("Affinity: %s | Improved: %d%% | EQUIPPED - retain until replaced",info.affinity or "unknown",info.improvement or 0)
    else
        list[#list+1]=string.format("Affinity: %s | Improved: %d%% | %s: %s",info.affinity or "unknown",info.improvement or 0,(HoTGearAdvisorUniversal and HoTGearAdvisorUniversal.on(db) and HoTGearAdvisorUniversal.actionLabel(info.loot)) or labels[info.state],info.reason)
    end
    if isEquipped then
        local value,why,approx=endgame.overall(info,scoreProfile())
        list[#list+1]=(endgame.active() and "Overall build grade: " or "Crafting score: ")..(value~=nil and ((approx and "~" or "")..value.."/100") or "Not ranked").." | "..why
    end
    if isEquipped and HoTGearAdvisorUniversal and HoTGearAdvisorUniversal.on(db) then
        local U=HoTGearAdvisorUniversal
        local evaluation=U.evaluate(info,db.lootProfilesV140,U.cap,U.pair,nil,true)
        for _,line in ipairs(U.describe(evaluation)) do list[#list+1]=line end
    elseif isEquipped then
        local note=endgame.legendaryNote(info); if note then list[#list+1]=note end
        local raw=endgame.rawDetail(info,scoreProfile()); if raw then list[#list+1]=raw end
    else
        for _,line in ipairs(endgame.bagDetails(info)) do list[#list+1]=line end
    end
    local detail=ceilingDetail(info); if detail then list[#list+1]=detail end
    if not (HoTGearAdvisorUniversal and HoTGearAdvisorUniversal.on(db)) and not isEquipped and projectionDetail and filterMode()=="dungeon" then
        local detail=projectionDetail(info); if detail then list[#list+1]=detail end
    end
    local formatted={}
    for _,r in ipairs(info.rolls) do formatted[#formatted+1]=formatRoll(r) end
    if #formatted>0 then list[#list+1]=table.concat(formatted,"; ") end
    local extras={}
    for i,line in ipairs(info.lines) do
        if i~=1 and not parseRoll(line,info.improvement) and line~="Soulbound" and not line:match("^Requires Level") and not line:match("^Item Level") and not line:match("^Improved:") then extras[#extras+1]=line end
    end
    if #extras>0 then list[#list+1]="Other: "..table.concat(extras,"; ") end
    if #info.rolls==0 then list[#list+1]="Roll ranges not available; re-scan once server data is loaded." end
    return table.concat(list,"\n")
end

-- Bank addresses are valid only while the actual bank is open. Never infer
-- a bank frame's slot from its visual order; verify container/id and link.
function bagWork.isBank(bag)
    return bag==(BANK_CONTAINER or -1) or (bag>(NUM_BAG_SLOTS or 4) and bag<=(NUM_BAG_SLOTS or 4)+(NUM_BANKBAGSLOTS or 7))
end
function bagWork.validBag(bag)
    return type(bag)=="number" and bag%1==0 and ((bag>=0 and bag<=(NUM_BAG_SLOTS or 4)) or (bagWork.bankOpen and bagWork.isBank(bag)))
end
function bagWork.addresses(bankOnly)
    local out={}
    if not bankOnly then for bag=0,(NUM_BAG_SLOTS or 4) do out[#out+1]=bag end end
    if bagWork.bankOpen then
        out[#out+1]=BANK_CONTAINER or -1
        for bag=(NUM_BAG_SLOTS or 4)+1,(NUM_BAG_SLOTS or 4)+(NUM_BANKBAGSLOTS or 7) do out[#out+1]=bag end
    end
    return out
end
function bagWork.gearLoc(loc,subtype)
    return loc and loc~="" and loc~="INVTYPE_BAG" and loc~="INVTYPE_QUIVER" and loc~="INVTYPE_TABARD" and loc~="INVTYPE_BODY" and not (type(subtype)=="string" and subtype:lower():find("fishing pole",1,true))
end
function bagWork.bankList()
    local out={}
    if not bagWork.bankOpen then return out end
    for _,bag in ipairs(bagWork.addresses(true)) do
        for slot=1,(GetContainerNumSlots(bag) or 0) do
            local link=GetContainerItemLink(bag,slot)
            if link then
                local name,_,_,_,_,_,subtype,_,loc=GetItemInfo(link)
                if not name or bagWork.gearLoc(loc,subtype) then out[#out+1]={link=link,where=string.format("Bank %d slot %d",bag,slot),bank=true} end
            end
        end
    end
    return out
end
local function containerList(filter)
    local out={}
    for bag=0,(NUM_BAG_SLOTS or 4) do
        for slot=1,(GetContainerNumSlots(bag) or 0) do
            local link=GetContainerItemLink(bag,slot)
            if link then
                local name,_,_,_,_,_,subtype,_,loc=GetItemInfo(link)
                if (not name or bagWork.gearLoc(loc,subtype)) and (not filter or not loc or loc=="" or loc==filter or (filter=="INVTYPE_CHEST" and loc=="INVTYPE_ROBE")) then
                    out[#out+1]={link=link,where=string.format("Bag %d slot %d",bag,slot),filter=filter,bag=bag,slot=slot}
                end
            end
        end
    end
    return out
end
local function equipmentList()
    local out={}
    for i=1,18 do
        if slots[i] then local link=GetInventoryItemLink("player",i); if link then out[#out+1]={link=link,where=slots[i],equipped=true,slot=i} end end
    end
    return out
end

-- Cheap address reconciliation, expensive tooltip scans only for missing readings.
-- Use the earliest scheduled deadline: a burst must never postpone work.
local function requestBagScan(bag,now)
    bag=tonumber(bag)
    if bag and bagWork.validBag(bag) then
        bagWork.dirty[bag]=true
    else
        bagWork.full=true
    end
    local due=now+0.04
    if not dirtyAt or due<dirtyAt then dirtyAt=due end
end
local function resetBagScan(now)
    cache={}
    bagWork.dirty,bagWork.snapshots,bagWork.active,bagWork.pending,bagWork.ignored={},{},{},{},{}
    bagWork.carried={}
    bagWork.full=true
    dirtyAt=now
    borderDirty=true
end
local function needsReading(info)
    return not info or not info.quality or not info.loc or not info.rolls or #info.rolls==0 or info.state=="pending" or (HoTGearAdvisorUniversal and HoTGearAdvisorUniversal.on(db) and info.loot and info.loot.uncertain)
end
local function enqueueBagLink(link,now)
    if bagWork.pending[link] or bagWork.ignored[link] or not needsReading(cache[link]) then return end
    local name,_,_,_,_,_,subtype,_,loc=GetItemInfo(link)
    if name and not bagWork.gearLoc(loc,subtype) then
        bagWork.ignored[link]=true
        return
    end
    bagWork.serial=bagWork.serial+1
    bagWork.pending[link]={due=now,tries=0,order=bagWork.serial}
end
local function reconcileBags(now)
    for _,bag in ipairs(bagWork.addresses(false)) do
        if bagWork.full or bagWork.dirty[bag] then
            local links={}
            for slot=1,(GetContainerNumSlots(bag) or 0) do
                local link=GetContainerItemLink(bag,slot)
                if link then links[slot]=link end
            end
            bagWork.snapshots[bag]=links
            bagWork.snapshotsRead=bagWork.snapshotsRead+1
        end
    end
    bagWork.full=false; bagWork.dirty={}
    local active,carried={},{}
    -- Keep readings across moves/rearrangements and across material-stack events.
    for bag,links in pairs(bagWork.snapshots) do
        if bagWork.validBag(bag) then
            for _,link in pairs(links) do active[link]=true;if not bagWork.isBank(bag) then carried[link]=true end end
        else bagWork.snapshots[bag]=nil end
    end
    bagWork.carried=carried
    -- A departed link must not keep a stale reading if it later reappears.
    -- Equipped references have their own independent cache.
    for link in pairs(cache) do if not active[link] then cache[link]=nil end end
    for link in pairs(bagWork.pending) do if not active[link] then bagWork.pending[link]=nil end end
    for link in pairs(bagWork.ignored) do if not active[link] then bagWork.ignored[link]=nil end end
    bagWork.active=active
    -- Some custom upgrades retain the entire link. Confirm current rarity
    -- and ilvl before trusting a prior complete tooltip for an active item.
    if HoTGearAdvisorUniversal and HoTGearAdvisorUniversal.on(db) then
        for link in pairs(active) do
            local info=cache[link]
            if info and info.quality then
                local _,_,q,lv=GetItemInfo(link)
                if (q~=nil and q~=info.quality) or (lv~=nil and info.level and lv~=info.level) then
                    cache[link]=nil;bagWork.pending[link]=nil;bagWork.ignored[link]=nil
                end
            end
        end
    end
    if HoTGearAdvisorUniversal and HoTGearAdvisorUniversal.on(db) then comparisonDirty=true end
    for link in pairs(active) do enqueueBagLink(link,now) end
    borderDirty=true
end
local retryDelays={0.25,0.5,1,2,4,8}
local function processBagReads(now,budget)
    if dirtyAt then
        if now<dirtyAt then return end
        dirtyAt=nil
        reconcileBags(now)
    end
    if not next(bagWork.pending) then return end
    -- The oldest *first attempt* goes first; retries use a separate small budget.
    -- Reserve at least one retry opportunity during a continuous crafting burst.
    local first,retry={},{}
    for link,job in pairs(bagWork.pending) do
        if not bagWork.active[link] or not needsReading(cache[link]) then
            bagWork.pending[link]=nil
        elseif job.due<=now then
            local list=job.tries==0 and first or retry
            list[#list+1]={link=link,job=job}
        end
    end
    local function older(a,b) return a.job.order<b.job.order end
    if #first>1 then table.sort(first,older) end
    if #retry>1 then table.sort(retry,older) end
    local function read(row)
        local link,job=row.link,row.job
        -- Ignore vanished items; only the current snapshot owns queued work.
        if not bagWork.active[link] or bagWork.pending[link]~=job then return end
        local name,_,_,_,_,_,subtype,_,loc=GetItemInfo(link)
        if name and not bagWork.gearLoc(loc,subtype) then
            bagWork.pending[link]=nil; bagWork.ignored[link]=true
            return
        end
        job.tries=job.tries+1
        job.due=now+(retryDelays[job.tries] or math.huge)
        bagWork.reading=link
        local info=scan(link)
        bagWork.reading=nil
        bagWork.reads=bagWork.reads+1
        if info then cache[link]=info; borderDirty=true; if HoTGearAdvisorUniversal and HoTGearAdvisorUniversal.on(db) and info.loc and (info.loc:find("WEAPON",1,true) or info.loc=="INVTYPE_SHIELD" or info.loc=="INVTYPE_HOLDABLE") then comparisonDirty=true end end
        if not needsReading(info) then bagWork.pending[link]=nil end
    end
    local used=0
    local firstBudget=budget
    if #retry>0 then firstBudget=math.max(1,budget-1) end
    for i=1,math.min(#first,firstBudget) do read(first[i]); used=used+1 end
    for i=1,math.min(#retry,budget-used) do read(retry[i]); used=used+1 end
    -- If retries were absent or cheap, use all remaining budget for new gear.
    for i=firstBudget+1,math.min(#first,firstBudget+budget-used) do read(first[i]) end
end
local function wakePendingRolls(itemId,now)
    local id=tonumber(itemId)
    for link,job in pairs(bagWork.pending) do
        if link~=bagWork.reading and (not itemId or not id or tonumber(link:match("item:(%d+)"))==id) then
            -- An actual response can wake a sleeping job, without dropping all
            -- cached stats or restarting unrelated work.
            if job.tries<=#retryDelays then job.due=math.min(job.due,now+0.04)
            elseif not job.finalWake then
                job.finalWake=true; job.due=now+0.1
            end
        end
    end
end
local function readEquippedReferences(now)
    local budget=3
    for slot=1,18 do
        if slots[slot] then
            local link=GetInventoryItemLink("player",slot)
            local e=equippedReadings[slot]
            if not link then
                if e then equippedReadings[slot]=nil; comparisonDirty=true end
            elseif budget>0 and (not e or e.link~=link or not e.info or (#e.info.rolls==0 and e.tries<4 and now>=e.nextTry)) then
                equippedReading(slot,link,now); budget=budget-1
            end
        end
    end
end
local PAGE_SIZE=12
local function buildExportText(allPages)
    local pages=math.max(1,math.ceil(#exports/PAGE_SIZE))
    page=math.max(1,math.min(page,pages))
    local heading=allPages and "All pages" or string.format("Page %d/%d",page,pages)
    local active=HoTGearAdvisorUniversal and HoTGearAdvisorUniversal.on(db) and HoTGearAdvisorUniversal.active(db)
    local parts={string.format("HoT Gear Advisor | %s profile | %s | %d items",active and active.name or "Healz",heading,#exports)}
    parts[#parts+1]="Percentages refer to natural rolls; ~ denotes estimates. Recommendations are advisory."
    if exportSummary then parts[#parts+1]=exportSummary end
    local first=allPages and 1 or (page-1)*PAGE_SIZE+1
    local last=allPages and #exports or math.min(page*PAGE_SIZE,#exports)
    for i=first,last do parts[#parts+1]=exports[i] end
    return table.concat(parts,"\n\n"),pages
end
local function renderPage(allPages)
    if not window then return end
    local text,pages=buildExportText(allPages)
    edit:SetText(text)
    -- Some client builds impose edit-box size limits; never silently omit items.
    if allPages and #edit:GetText()<#text then
        say("This client limits export text size. Use individual pages to copy the complete export.")
        return renderPage(false)
    end
    edit:SetHeight(math.max(390,math.ceil(#text/75)*16+32))
    scroll:SetVerticalScroll(0)
    if allPages then
        status:SetText(string.format("%d item(s) | All pages selected | Ctrl+C to copy",#exports))
    else
        status:SetText(string.format("%d item(s) | Page %d of %d | Ctrl+C to copy",#exports,page,pages))
    end
    if not allPages and page>1 then prev:Enable() else prev:Disable() end
    if not allPages and page<pages then nextPageButton:Enable() else nextPageButton:Disable() end
    window:Show(); edit:SetFocus(); edit:HighlightText()
end
local function makeWindow()
    if window then return end
    window=CreateFrame("Frame","HoTGearAdvisorExportWindow",UIParent)
    window:SetSize(700,530); window:SetPoint("CENTER"); window:SetFrameStrata("DIALOG")
    window:SetBackdrop({bgFile="Interface\\Buttons\\WHITE8X8",edgeFile="Interface\\Tooltips\\UI-Tooltip-Border",edgeSize=14,insets={left=4,right=4,top=4,bottom=4}})
    window:SetBackdropColor(0.025,0.07,0.09,0.97); window:SetBackdropBorderColor(0.2,0.8,0.7,1)
    window:SetMovable(true); window:EnableMouse(true); window:RegisterForDrag("LeftButton")
    window:SetScript("OnDragStart",function(self) self:StartMoving() end)
    window:SetScript("OnDragStop",function(self) self:StopMovingOrSizing() end)
    local title=window:CreateFontString(nil,"OVERLAY","GameFontNormalLarge"); title:SetPoint("TOPLEFT",16,-14); title:SetText("HoT Gear Advisor - copy export")
    local close=CreateFrame("Button",nil,window,"UIPanelCloseButton"); close:SetPoint("TOPRIGHT",-3,-3)
    status=window:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall"); status:SetPoint("TOPLEFT",16,-42)
    scroll=CreateFrame("ScrollFrame","HoTGearAdvisorScroll",window,"UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT",16,-65); scroll:SetPoint("BOTTOMRIGHT",-35,48)
    edit=CreateFrame("EditBox","HoTGearAdvisorText",scroll)
    edit:SetMultiLine(true); edit:SetAutoFocus(false); edit:SetFontObject(GameFontHighlightSmall); edit:SetWidth(645); edit:SetHeight(390); edit:EnableMouse(true)
    if edit.SetMaxLetters then edit:SetMaxLetters(0) end
    edit:SetTextInsets(2,2,2,2); scroll:SetScrollChild(edit)
    if HoTGearAdvisorUniversal and HoTGearAdvisorUniversal.escapeBindEdit then
        HoTGearAdvisorUniversal.escapeBindEdit(edit,window)
    else
        edit:SetScript("OnEscapePressed",function(self) self:ClearFocus(); window:Hide() end)
    end
    local function button(label,x,fn)
        local b=CreateFrame("Button",nil,window,"UIPanelButtonTemplate"); b:SetSize(120,25); b:SetPoint("BOTTOMLEFT",x,13); b:SetText(label); b:SetScript("OnClick",fn); return b
    end
    prev=button("Previous",16,function() page=page-1; renderPage() end)
    nextPageButton=button("Next",142,function() page=page+1; renderPage() end)
    button("Current page",268,function() renderPage(false) end)
    local allButton=button("Select all pages",394,function() renderPage(true) end)
    allButton:SetWidth(145)
    button("Close",550,function() window:Hide() end)
    window:Hide()
end
local function showExport() makeWindow(); renderPage();if HoTGearAdvisorUniversal and HoTGearAdvisorUniversal.escapeShow and window and window.EnableMouse and UIParent then HoTGearAdvisorUniversal.escapeShow(window)end end

-- Bag borders: passive draw-only frames; no click/mouse capture and no item actions.
local borders=setmetatable({}, {__mode="k"})
local discovered=setmetatable({}, {__mode="k"})
local tbagButtons=setmetatable({}, {__mode="k"})
local tbagCount=0
local learned=setmetatable({}, {__mode="k"})
local discoverDirty=true
local lastMapped,lastPainted=0,0
local scanReport=false
local nextDiscovery=0
local lastHoverButton,lastHoverBag,lastHoverSlot
local function callMethod(obj,key,...)
    if not obj or type(obj[key])~="function" then return nil end
    local ok,v=pcall(obj[key],obj,...); if ok then return v end
end
local function numeric(v)
    if type(v)=="string" or type(v)=="number" then return tonumber(v) end
end
local function validAddress(bag,slot)
    bag,slot=numeric(bag),numeric(slot)
    if not bag or not slot or not bagWork.validBag(bag) or slot<1 or slot%1~=0 then return nil end
    local ok,n=pcall(GetContainerNumSlots,bag)
    if ok and n and slot<=n then return bag,slot end
end
local function bagLink(bag,slot)
    if not validAddress(bag,slot) then return nil end
    local ok,link=pcall(GetContainerItemLink,bag,slot)
    if ok then return link end
end
local function frameName(f) return callMethod(f,"GetName") or "(unnamed)" end
local function iconSized(f)
    if not f or not f.CreateTexture or not f.GetFrameLevel or not f.GetWidth then return false end
    local w,h=callMethod(f,"GetWidth"),callMethod(f,"GetHeight")
    return w and h and w>=12 and h>=12 and w<=120 and h<=120
end
-- TBag's frame serial is NOT the bag ID: TInvainerFrame12 is bag 0 in HoT.
-- Both IDs below were confirmed against the live SetBagItem tooltip address.
local function tbagAddress(f)
    local name=frameName(f):lower()
    local prefix=name:match("^(tinvainerframe%d+)item%d+$")
    local bankPrefix=name:match("^(tbnkainerframe%d+)item%d+$")
    prefix=prefix or bankPrefix
    if bankPrefix and not bagWork.bankOpen then return nil end
    if not prefix then return nil end
    local parent=callMethod(f,"GetParent")
    if frameName(parent):lower()~=prefix then return nil end
    local bag,slot=validAddress(callMethod(parent,"GetID"),callMethod(f,"GetID"))
    if bankPrefix and (not bag or not bagWork.isBank(bag))then return nil end
    return bag,slot
end
-- Stock bag header/equipment buttons can expose the same bag ID and slot
-- number as a real item. Never map them, even if generic discovery or tooltip
-- learning claims they resolve to a valid occupied address.
function bagWork.nonItemFrame(f)
    if not f then return true end
    local n=frameName(f):lower()
    local p=frameName(callMethod(f,"GetParent")):lower()
    if n:match("^containerframe%d+") then return not n:match("^containerframe%d+item%d+$") end
    if p:match("^containerframe%d+$") then return not n:match("^"..p.."item%d+$") end
    if n:match("^bankframe") then return not n:match("^bankframeitem%d+$") end
    if n:match("^characterbag%d+slot$") or n:match("^bankframebagslot") or n=="mainmenubarbackpackbutton" then return true end
    return false
end
local function getAddress(f)
    if bagWork.nonItemFrame(f) then return nil end
    if bagWork.bankOpen and frameName(f):lower():match("^bankframeitem%d+$") then return validAddress(BANK_CONTAINER or -1,callMethod(f,"GetID") or tonumber(frameName(f):match("(%d+)$"))) end
    if frameName(f):lower():match("^tinvainerframe%d+item%d+$") or frameName(f):lower():match("^tbnkainerframe%d+item%d+$") then
        return tbagAddress(f)
    end
    local bag=f.bagID or f.bagId or f.BagID or f.bagIndex or f.bag or callMethod(f,"GetBagID") or callMethod(f,"GetBag") or callMethod(f,"GetAttribute","bag") or callMethod(f,"GetAttribute","bagID")
    local slot=f.slotID or f.slotId or f.SlotID or f.slotIndex or f.slot or callMethod(f,"GetSlotID") or callMethod(f,"GetSlot") or callMethod(f,"GetAttribute","slot") or callMethod(f,"GetID")
    local p=callMethod(f,"GetParent")
    local name=frameName(f):lower()
    local pname=p and frameName(p):lower() or ""
    if not numeric(bag) and p and (pname:find("bag",1,true) or pname:find("container",1,true) or pname:find("bank",1,true)) then
        bag=p.bagID or p.bagId or p.bag or callMethod(p,"GetBagID") or callMethod(p,"GetBag") or callMethod(p,"GetID")
    end
    -- The old standard bag buttons expose their bag id from the parent container.
    if not numeric(bag) and name:match("^containerframe%d+item%d+") then bag=callMethod(p,"GetID") end
    return validAddress(bag,slot)
end
-- The advisor's visual layer is independent from the native item rarity border.
-- "marks": red slash, green check, yellow question mark.
-- "badges": small corner symbols for all states. "border": original full rim.
-- "none": tooltip advice only.
local styles={marks=true,badges=true,border=true,none=true}
local function appearance()
    return db and styles[db.style] and db.style or "marks"
end
local MEDIA="Interface\\AddOns\\HoTGearAdvisor\\Media\\"
-- Upgrade marks are drawn with client-native solid textures instead of a new
-- TGA file. This avoids a texture load/cache failure after an addon update.
-- The other familiar marks still use their existing, working assets.
local function drawUpgradeArrow(b,size)
    if not b.arrowParts then
        b.arrowParts={}
        for i=1,7 do
            b.arrowParts[i]=b:CreateTexture(nil,i==1 and "BACKGROUND" or i==2 and "BORDER" or "OVERLAY")
        end
    end
    local scale=size/16
    local function rect(i,x,y,w,h,r,g,blue,a)
        local t=b.arrowParts[i]
        t:ClearAllPoints()
        t:SetPoint("TOPLEFT",b,"BOTTOMLEFT",1+x*scale,1+(16-y)*scale)
        t:SetWidth(w*scale); t:SetHeight(h*scale)
        t:SetTexture(r,g,blue,a); t:Show()
    end
    -- Thin cyan rim, dark backing, then a stepped up-arrow and shaft.
    rect(1,0,0,16,16,0.18,0.66,0.82,1)
    rect(2,1,1,14,14,0.035,0.075,0.105,0.98)
    rect(3,7,2,2,2,0.35,0.87,1,1)
    rect(4,5,4,6,2,0.35,0.87,1,1)
    rect(5,3,6,10,2,0.35,0.87,1,1)
    rect(6,2,8,12,2,0.35,0.87,1,1)
    rect(7,6,10,4,4,0.35,0.87,1,1)
end
local function showParts(parts,show)
    if parts then
        for _,t in ipairs(parts) do
            if show then
                if not callMethod(t,"IsShown") then t:Show() end
            else t:Hide() end
        end
    end
end
local function paintBorder(button,state,info)
    if HoTGearAdvisorUniversal and HoTGearAdvisorUniversal.on(db) then
        if borders[button] then borders[button]:Hide() end
        if not state or not info or not info.loot or not iconSized(button) then HoTGearAdvisorUniversal.hide(button)
        else HoTGearAdvisorUniversal.paint(button,info.loot,appearance()) end
        return
    end
    if HoTGearAdvisorUniversal then HoTGearAdvisorUniversal.hide(button) end
    local b=borders[button]
    local style=appearance()
    if not state or state=="pending" or style=="none" or not colors[state] then
        if b then b:Hide() end
        return
    end
    if not iconSized(button) then return end
    if not b then
        b=CreateFrame("Frame",nil,button)
        b:SetAllPoints(button)
        b:EnableMouse(false)
        b:SetFrameLevel((button:GetFrameLevel() or 0)+12)
        borders[button]=b
    end
    local w,h=button:GetWidth(),button:GetHeight()
    local parentLevel=button:GetFrameLevel() or 0
    if b.hotParentLevel~=parentLevel then
        b:SetFrameLevel(parentLevel+12); b.hotParentLevel=parentLevel
    end
    local nativeArrow=state=="upgrade" and style~="border"
    if b.hotState==state and b.hotStyle==style and b.hotWidth==w and b.hotHeight==h then
        -- TBag may hide/reuse UI regions between updates. Reassert visibility
        -- without clearing cached item readings or rebuilding textures.
        if nativeArrow then showParts(b.arrowParts,true)
        elseif style=="border" then showParts(b.textures,true)
        elseif b.marker and not callMethod(b.marker,"IsShown") then b.marker:Show() end
        if not b:IsVisible() then b:Show() end
        return
    end
    b.hotState,b.hotStyle,b.hotWidth,b.hotHeight=state,style,w,h
    if not nativeArrow then showParts(b.arrowParts,false) end
    if style=="border" then
        if b.marker then b.marker:Hide() end
        if not b.textures then
            b.textures={}
            local function line(a1,a2,a3,a4,horizontal)
                local t=b:CreateTexture(nil,"OVERLAY")
                t:SetPoint(a1,b,a2,0,0); t:SetPoint(a3,b,a4,0,0)
                if horizontal then t:SetHeight(3) else t:SetWidth(3) end
                b.textures[#b.textures+1]=t
            end
            line("TOPLEFT","TOPLEFT","TOPRIGHT","TOPRIGHT",true)
            line("BOTTOMLEFT","BOTTOMLEFT","BOTTOMRIGHT","BOTTOMRIGHT",true)
            line("TOPLEFT","TOPLEFT","BOTTOMLEFT","BOTTOMLEFT",false)
            line("TOPRIGHT","TOPRIGHT","BOTTOMRIGHT","BOTTOMRIGHT",false)
        end
        local c=colors[state]
        for _,t in ipairs(b.textures) do t:SetTexture(c[1],c[2],c[3],1); t:Show() end
    elseif nativeArrow then
        showParts(b.textures,false)
        if b.marker then b.marker:Hide() end
        local size=math.max(12,math.min(20,math.floor(math.min(w,h)*0.53+0.5)))
        drawUpgradeArrow(b,size)
    else
        if b.textures then for _,t in ipairs(b.textures) do t:Hide() end end
        if not b.marker then b.marker=b:CreateTexture(nil,"OVERLAY") end
        local marker=b.marker
        marker:ClearAllPoints()
        if style=="marks" and state=="scrap" then
            marker:SetPoint("CENTER",b,"CENTER",0,0)
            marker:SetWidth(math.max(1,w-4)); marker:SetHeight(math.max(1,h-4))
            marker:SetTexture(MEDIA.."slash.tga")
        else
            local size=math.max(9,math.min(18,math.floor(math.min(w,h)*0.48+0.5)))
            marker:SetPoint("BOTTOMLEFT",b,"BOTTOMLEFT",1,1)
            marker:SetWidth(size); marker:SetHeight(size)
            marker:SetTexture(MEDIA..state..".tga")
        end
        marker:Show()
    end
    b:Show()
end
-- Direct TBag discovery: cheap, read-only checks for visible buttons, without a
-- mouseover, a tooltip hook, or a complete EnumerateFrames sweep.
-- Polling the visible set also handles TBag's own open/reopen and rebuild paths.
local function collectTBagButtons()
    local nextButtons=setmetatable({}, {__mode="k"})
    local count,changed=0,false
    local prefixes={"TInvainerFrame"};if bagWork.bankOpen then prefixes[#prefixes+1]="TBnkainerFrame"end
    for _,prefix in ipairs(prefixes)do
    for index=1,math.max(NUM_CONTAINER_FRAMES or 13,32) do
        local name=prefix..index
        local parent=_G[name]
        local bag=parent and numeric(callMethod(parent,"GetID"))
        if bag and bagWork.validBag(bag) and callMethod(parent,"IsVisible") then
            local ok,n=pcall(GetContainerNumSlots,bag)
            if ok and n and n>0 then
                local max=math.max(n,MAX_CONTAINER_ITEMS or 36)
                for j=1,max do
                    local b=_G[name.."Item"..j]
                    if b and iconSized(b) and callMethod(b,"IsVisible") then
                        local actualBag,slot=tbagAddress(b)
                        if actualBag then
                            local address=actualBag..":"..slot
                            nextButtons[b]=address
                            count=count+1
                            if tbagButtons[b]~=address then changed=true end
                        end
                    end
                end
            end
        end
    end
    end
    if count~=tbagCount then changed=true end
    for b,address in pairs(tbagButtons) do
        if nextButtons[b]~=address then changed=true; break end
    end
    tbagButtons,tbagCount=nextButtons,count
    if changed then borderDirty=true end
end
-- Native/Bagnon direct mapping. Bagnon 3.3.5 reuses global names such as
-- ContainerFrame1Item25 but reparents them under an unnamed frame (live
-- GetID()=1, button:GetID()=9). Do NOT require ContainerFrame1 to be shown.
bagWork.nativeButtons=setmetatable({}, {__mode="k"})
function bagWork.collectNativeButtons()
    local current=setmetatable({}, {__mode="k"})
    local function add(b)
        if b and iconSized(b) and callMethod(b,"IsVisible") then
            local bag,slot=getAddress(b)
            if bag then
                current[b]=bag..":"..slot
                if frameName(b):lower():match("^containerframe%d+item%d+$") and frameName(callMethod(b,"GetParent"))=="(unnamed)" then bagWork.reparentedStock=true end
            end
        end
    end
    -- Scan global item names, not header buttons. Direct address comes from
    -- the actual parent/slot, not the serial suffix in the name.
    local maxSerial=math.max(MAX_CONTAINER_ITEMS or 36,64)
    if bagWork.reparentedStock or (IsAddOnLoaded and IsAddOnLoaded("Bagnon")) then
        local capacity=0
        for _,bag in ipairs(bagWork.addresses(false))do capacity=capacity+(GetContainerNumSlots(bag) or 0)end
        -- Pooled serials can span several bags and be retained after bank close.
        bagWork.nativeHighWater=math.min(512,math.max(bagWork.nativeHighWater or 0,capacity))
        maxSerial=math.max(maxSerial,bagWork.nativeHighWater)
    end
    for i=1,math.max(NUM_CONTAINER_FRAMES or 13,13) do
        local prefix="ContainerFrame"..i.."Item"
        for j=1,maxSerial do
            add(_G[prefix..j])
        end
    end
    if bagWork.bankOpen then
        for j=1,(GetContainerNumSlots(BANK_CONTAINER or -1) or 0) do add(_G["BankFrameItem"..j])end
    end
    local changed=false
    for b,address in pairs(current)do if bagWork.nativeButtons[b]~=address then changed=true;break end end
    if not changed then for b,address in pairs(bagWork.nativeButtons)do if current[b]~=address then changed=true;break end end end
    bagWork.nativeButtons=current
    if changed then borderDirty=true end
end
local function discoverButtons()
    collectTBagButtons()
    bagWork.collectNativeButtons()
    discovered=setmetatable({}, {__mode="k"})
    for b in pairs(bagWork.nativeButtons)do discovered[b]=true end
    -- Custom and unified bags commonly provide bagID/slotID fields or GetBag/GetSlot methods.
    -- Only consider visible, icon-sized frames which can resolve to a real inventory slot.
    if EnumerateFrames then
        local ok,f=pcall(EnumerateFrames)
        local limit=0
        while ok and f and limit<50000 do
            limit=limit+1
            if not discovered[f] and iconSized(f) and callMethod(f,"IsVisible") then
                local n=frameName(f):lower()
                local named=n:match("^tinvainerframe%d+item%d+$") or (bagWork.bankOpen and n:match("^tbnkainerframe%d+item%d+$")) or ((n:find("bag",1,true) or n:find("container",1,true) or n:find("inventory",1,true) or (bagWork.bankOpen and n:find("bank",1,true)))
                    and (n:find("item",1,true) or n:find("slot",1,true) or n:find("button",1,true)))
                local explicit=(f.bagID~=nil or f.bagId~=nil or f.BagID~=nil or f.bagIndex~=nil or f.bag~=nil or f.GetBagID or f.GetBag)
                    and (f.slotID~=nil or f.slotId~=nil or f.SlotID~=nil or f.slotIndex~=nil or f.slot~=nil or f.GetSlotID or f.GetSlot or f.GetID)
                if named or explicit then
                    local bag,slot=getAddress(f); if bag and bagLink(bag,slot) then discovered[f]=true end
                end
            end
            ok,f=pcall(EnumerateFrames,f)
        end
    end
    discoverDirty=false
    nextDiscovery=(GetTime and GetTime() or 0)+0.8
end
local function learnFromTooltip(tip,bag,slot)
    bag,slot=validAddress(bag,slot)
    if not bag then return end
    local link=bagLink(bag,slot); if not link then return end
    local owner=callMethod(tip,"GetOwner")
    local focus=GetMouseFocus and GetMouseFocus()
    local button=iconSized(owner) and not bagWork.nonItemFrame(owner) and owner or (iconSized(focus) and not bagWork.nonItemFrame(focus) and focus or nil)
    if not button then return end
    lastHoverButton,lastHoverBag,lastHoverSlot=button,bag,slot
    learned[button]={bag=bag,slot=slot,link=link}
    local info=cache[link]
    if db and db.enabled and info and info.loc then paintBorder(button,info.state,info) end
    borderDirty=true
end
local function refreshBorders()
    if ceilingsDirty or comparisonDirty then
        local all= comparisonDirty
        local groups=dirtyCeilingGroups
        ceilingsDirty=false; comparisonDirty=false; dirtyCeilingGroups={}
        for _,info in pairs(cache) do
            if info and info.loc and (all or groups[ceilingKey(info)]) then
                info.state,info.reason=analyze(info)
            end
        end
    end
    local seen={}
    lastMapped,lastPainted=0,0
    if db and db.enabled then
        if discoverDirty then discoverButtons() end
        local function mark(b,bag,slot)
            if seen[b] then return end
            if bagWork.nonItemFrame(b) then paintBorder(b,nil);return end
            seen[b]=true
            if not callMethod(b,"IsVisible") then paintBorder(b,nil);return end
            local link=bagLink(bag,slot)
            if not link then paintBorder(b,nil);return end
            lastMapped=lastMapped+1
            local info=cache[link]
            local state=info and info.loc and info.state or nil
            if state and state~="pending" and appearance()~="none" then lastPainted=lastPainted+1 end
            paintBorder(b,state,info)
        end
        for b in pairs(tbagButtons) do local bag,slot=tbagAddress(b); if bag then mark(b,bag,slot) end end
        for b in pairs(bagWork.nativeButtons) do local bag,slot=getAddress(b); if bag then mark(b,bag,slot) end end
        for b in pairs(discovered) do local bag,slot=getAddress(b); if bag then mark(b,bag,slot) end end
        for b,data in pairs(learned) do
            if not seen[b] and not bagWork.nonItemFrame(b) and bagLink(data.bag,data.slot)==data.link then mark(b,data.bag,data.slot) end
        end
    end
    for b in pairs(borders) do if not seen[b] then paintBorder(b,nil) end end
    if HoTGearAdvisorUniversal then for b in pairs(HoTGearAdvisorUniversal.frames) do if not seen[b] then HoTGearAdvisorUniversal.hide(b) end end end
end
local function hoverDetails()
    local lines={"Bag-frame diagnostics (v1.4.7)","Mapped buttons: "..lastMapped.." | painted buttons: "..lastPainted, "Visible TBag slots detected directly: "..tbagCount}
    local pending,ready=0,0
    for _ in pairs(bagWork.pending) do pending=pending+1 end
    for _,info in pairs(cache) do if not needsReading(info) then ready=ready+1 end end
    lines[#lines+1]=(HoTGearAdvisorUniversal and HoTGearAdvisorUniversal.on(db)) and ("Active profile: "..((HoTGearAdvisorUniversal.active(db) or {}).name or "None")) or ("Healz bag filter: "..filterMode())
    lines[#lines+1]=string.format("Session bag tooltip reads: %d | bag snapshots: %d | ready cache: %d | waiting: %d",bagWork.reads,bagWork.snapshotsRead,ready,pending)
    local configured=scoreProfile()
    local found,visible=0,0
    for _,name in pairs(characterButtons) do
        local b=_G[name]
        if b then found=found+1; if callMethod(b,"IsVisible") then visible=visible+1 end end
    end
    lines[#lines+1]="Equipped scores: "..(db and db.equippedScores and "enabled" or "disabled").." | Stat Weights: "..(configured and "configured" or "not configured")
    lines[#lines+1]="Bank open: "..(bagWork.bankOpen and "yes" or "no")
    lines[#lines+1]="Character slots found: "..found.." | visible: "..visible
    local focus=GetMouseFocus and GetMouseFocus()
    local owner=GameTooltip and callMethod(GameTooltip,"GetOwner")
    local function describe(label,f)
        if not f then lines[#lines+1]=label..": none"; return end
        local p=callMethod(f,"GetParent")
        local bag,slot=getAddress(f)
        lines[#lines+1]=label..": "..frameName(f).." ID "..tostring(callMethod(f,"GetID")).." parent "..frameName(p).." ID "..tostring(callMethod(p,"GetID"))
        lines[#lines+1]="Fields: bagID="..tostring(f.bagID).." bag="..tostring(f.bag).." slotID="..tostring(f.slotID).." slot="..tostring(f.slot).." mapped="..tostring(bag)..":"..tostring(slot)
        if learned[f] then lines[#lines+1]="Learned: bag "..learned[f].bag.." slot "..learned[f].slot end
    end
    describe("Mouse focus",focus); describe("Tooltip owner",owner)
    describe("Last bag-tooltip button",lastHoverButton)
    if lastHoverBag then lines[#lines+1]="Last SetBagItem address: "..lastHoverBag..":"..lastHoverSlot end
    local count=0
    for b in pairs(discovered) do
        if count<10 then local bag,slot=getAddress(b); lines[#lines+1]=frameName(b).." "..tostring(bag)..":"..tostring(slot); count=count+1 end
    end
    -- Diagnostic only: find visible, named custom scrapper controls without
    -- calling their handlers. Required before any future destructive-action
    -- confirmation can be investigated against the actual client.
    lines[#lines+1]="Visible scrapper/crafting controls (read-only diagnostics):"
    local foundControls=0
    if EnumerateFrames then
        local ok,f=pcall(EnumerateFrames);local limit=0
        while ok and f and limit<50000 and foundControls<35 do
            limit=limit+1
            local n=frameName(f);local parent=frameName(callMethod(f,"GetParent"))
            local full=(n.." "..parent):lower()
            if n~="" and callMethod(f,"IsVisible") and (full:find("scrap",1,true) or full:find("recycl",1,true) or full:find("forge",1,true) or full:find("craft",1,true)) then
                foundControls=foundControls+1
                lines[#lines+1]=n.." | parent "..parent.." | id "..tostring(callMethod(f,"GetID")).." | click handler "..(callMethod(f,"GetScript","OnClick") and "yes" or "no")
            end
            ok,f=pcall(EnumerateFrames,f)
        end
    end
    if foundControls==0 then lines[#lines+1]="No matching named visible controls found." end
    return table.concat(lines,"\n")
end

local function startBatch(list,reviewOnly)
    if batch then say("An export is running. Use /hgear cancel before starting another."); return end
    exports={}; page=1; exportSummary=nil
    if #list==0 then say("No matching equipment found."); showExport(); return end
    batch={items=list,index=1,tries=0,next=0,results={},reviewOnly=reviewOnly}
    if reviewOnly then
        local unread={}
        for _,row in ipairs(list) do
            local info=cache[row.link]
            if not needsReading(info) then
                batch.results[#batch.results+1]={info=info,where=row.where,equipped=row.equipped,bag=row.bag,slot=row.slot}
            else unread[#unread+1]=row end
        end
        batch.items=unread
        say("Reviewing "..#list.." item(s); "..#unread.." need fresh roll data.")
    else say("Reading "..#list.." item(s). Large batches may take a moment.") end
end
local function enqueueCapture()
    local link
    if GameTooltip and GameTooltip:IsShown() then local _,l=GameTooltip:GetItem(); link=l end
    if not link and ItemRefTooltip and ItemRefTooltip:IsShown() then local _,l=ItemRefTooltip:GetItem(); link=l end
    if not link then say("Hover an item or open its item link tooltip before capturing."); return end
    if batch then say("Wait for the current export to finish."); return end
    batch={items={{link=link,where="Hover"}},index=1,tries=0,next=0,append=true,results={}}
end
HoTGearAdvisor_Capture=enqueueCapture

local function tooltipHook(tip)
    if not db then return end
    local _,link=tip:GetItem()
    if not link then return end
    local equippedSlot=equippedTooltipSlot(tip,link)
    if equippedSlot then
        addEquippedScoreToTooltip(tip,link,equippedSlot)
        return -- no bag SCRAP label on the gear currently worn
    end
    if not db.enabled then return end
    local name,_,_,_,_,_,subtype,_,loc=GetItemInfo(link)
    if name and not bagWork.gearLoc(loc,subtype) then return end
    local info=cache[link]
    if needsReading(info) then info=scan(link); cache[link]=info end
    if not info or not info.loc then return end
    borderDirty=true
    if tip.hotGearAdvisorLink==link then return end
    tip.hotGearAdvisorLink=link
    info.state,info.reason=analyze(info)
    if HoTGearAdvisorUniversal and HoTGearAdvisorUniversal.on(db) then
        local U=HoTGearAdvisorUniversal;U.renderTooltip(tip,info,info.loot,db.lootProfilesV140,false)
        if db.lootProfilesV140.tooltipMode=="detailed" then
            addAffinityToTooltip(tip,info)
            tip:AddLine("Full observed ceiling evidence: /hgear hover or /hgear bags.",.63,.69,.78,true)
        end
        return
    end
    local c=colors[info.state]
    if HoTGearAdvisorUniversal and HoTGearAdvisorUniversal.on(db) and info.loot and not info.loot.gold
        and info.loot.best and (info.state=="profile" or info.state=="okay") then
        c={HoTGearAdvisorUniversal.rgb(info.loot.best.p.color)}
    end
    local label=labels[info.state]
    if HoTGearAdvisorUniversal and HoTGearAdvisorUniversal.on(db) and info.loot then
        label=HoTGearAdvisorUniversal.actionLabel(info.loot) or label
        if info.loot.special then c={1,.949,.627} end
    end
    tip:AddLine(" ")
    tip:AddLine((HoTGearAdvisorUniversal and HoTGearAdvisorUniversal.on(db) and "HoT Gear Advisor: " or "Healz Advisor: ")..label,c[1],c[2],c[3])
    tip:AddLine(info.reason,0.85,0.85,0.85,true)
    for i,line in ipairs(endgame.bagDetails(info)) do
        if not (i==1 and HoTGearAdvisorUniversal and HoTGearAdvisorUniversal.on(db) and line==label) then tip:AddLine(line,0.75,0.85,0.95,true) end
    end
    addAffinityToTooltip(tip,info)
    local detail=ceilingDetail(info,true); if detail then tip:AddLine(detail,0.76,0.82,0.90,true) end
    if not (HoTGearAdvisorUniversal and HoTGearAdvisorUniversal.on(db)) and projectionDetail and filterMode()=="dungeon" then
        local projection=projectionDetail(info); if projection then tip:AddLine(projection,0.68,0.88,0.94,true) end
    end
end
local function help()
    if HoTGearAdvisorUniversal and HoTGearAdvisorUniversal.on(db) then say("/hgear profiles - create/edit/activate build profiles. Gold is universal; cyan compares only active build; red is advisory.") end
    say("/hgear review - export only upgrade, great, review and pending items (uses cached readings).")
    say("/hgear bags [legs|shoulders|chest|etc] - export all bag equipment; /hgear equipped - export equipped gear.")
    say("/hgear hover - capture hovered item (also bind it in Key Bindings); /hgear show - open exports; /hgear clear - clear exports.")
    say("/hgear bank - export open bank; /hgear guide - quick reference. /hgear scan - refresh borders; /hgear debug - copy bag frame diagnostics; /hgear on or off - toggle recommendations.")
    say("/hgear style marks (default), badges, border, or none - change icon appearance only.")
    say("/hgear scores on or off - toggle equipped ratings; /hgear priorities - show weakest equipped diagnostics.")
    say("/hgear ceilings reset - clear learned ceiling benchmarks; scan again to relearn.")
    if not (HoTGearAdvisorUniversal and HoTGearAdvisorUniversal.on(db)) then say("/hgear filter dungeon, balanced or conservative - choose how selective the Healz bag filter is.") end
    if HoTGearAdvisorUniversal and HoTGearAdvisorUniversal.on(db) then say("Cyan arrow=equip; hammer=craft; check=keep; gold=exceptional; pale yellow=protected; red=advisory scrap; yellow ?=review; gray ?=unknown; lock=saved. /hgear minimap on/off. Nothing automatically scrapped or moved.")
    else say("Cyan up arrow=actual upgrade candidate, green check=great crafting base, yellow ?=review, red slash=scrap candidate. Nothing is automatically scrapped or moved.") end
end
SLASH_HOTGEARADVISOR1="/hgear"
SlashCmdList.HOTGEARADVISOR=function(msg)
    local command,arg=trim(msg):lower():match("^(%S*)%s*(.-)$")
    if command=="profiles" and HoTGearAdvisorUniversal and db and db.lootProfilesV140 then
        HoTGearAdvisorUniversal.show(db,function() comparisonDirty=true; borderDirty=true; discoverDirty=true end,say,keyOf)
    elseif command=="minimap" and HoTGearAdvisorUniversal and db and db.lootProfilesV140 then
        local s=db.lootProfilesV140;s.minimap=arg~="off"
        if HoTGearAdvisorUniversal.minimapButton then if s.minimap then HoTGearAdvisorUniversal.minimapButton:Show() else HoTGearAdvisorUniversal.minimapButton:Hide() end end
        say("Minimap icon "..(s.minimap and "shown." or "hidden."))
    elseif command=="mode" and HoTGearAdvisorUniversal and db and db.lootProfilesV140 then
        if arg=="universal" then db.lootProfilesV140.legacy=false
        elseif arg=="legacy" and not HoTGearAdvisorUniversal.communityOnly and string.lower(UnitName("player") or "")=="healz" then db.lootProfilesV140.legacy=true
        else say("Use /hgear mode universal; the prior legacy healer filter is available only on migrated Healz."); return end
        comparisonDirty=true; borderDirty=true; discoverDirty=true
        say("Filter mode: "..(db.lootProfilesV140.legacy and "legacy healer" or "universal profiles"))
    elseif command=="guide" and HoTGearAdvisorUniversal then HoTGearAdvisorUniversal.guide()
    elseif command=="bank" then
        if not bagWork.bankOpen then say("Open the bank before exporting.");return end
        if batch then say("An export is running. Cancel it first.");return end
        startBatch(bagWork.bankList());if batch then batch.bank=true end
    elseif command=="review" then startBatch(containerList(),true)
    elseif command=="bags" or command=="all" then
        local filter=arg~="" and slotNames[arg] or nil
        if arg~="" and not filter then say("Unknown slot: "..arg..". Use /hgear help."); return end
        local list=containerList(filter)
        if command=="all" and not filter then for _,row in ipairs(equipmentList()) do list[#list+1]=row end end
        startBatch(list)
    elseif command=="equipped" or command=="equip" then startBatch(equipmentList())
    elseif command=="hover" or command=="capture" then enqueueCapture()
    elseif command=="show" then showExport()
    elseif command=="clear" then exports={}; page=1; exportSummary=nil; say("Exports cleared.")
    elseif command=="cancel" then batch=nil; say("Export cancelled.")
    elseif command=="debug" then exports={hoverDetails()}; page=1; exportSummary=nil; showExport()
    elseif command=="style" then
        if not db then return end
        if arg=="badge" then arg="badges" end
        if not styles[arg] then
            say("Current icon style: "..appearance()..". Use /hgear style marks, badges, border or none.")
            return
        end
        db.style=arg; borderDirty=true; discoverDirty=true
        say("Icon style: "..arg..". Gear evaluation and tooltip recommendations unchanged.")
    elseif command=="priorities" then showPriorities()
    elseif command=="scores" then
        if not db then return end
        if arg~="on" and arg~="off" then
            say("Equipped scores are "..(db.equippedScores and "on" or "off")..". Use /hgear scores on or off.")
            return
        end
        db.equippedScores=arg=="on"
        if not db.equippedScores then updateEquippedScores(GetTime()) end
        say("Equipped scores "..arg..".")
    elseif command=="filter" then
        if not db then return end
        if HoTGearAdvisorUniversal and HoTGearAdvisorUniversal.on(db) then say("Use /hgear profiles to configure universal filtering."); return end
        if arg~="balanced" and arg~="conservative" and arg~="dungeon" then
            say("Healz bag filter: "..filterMode()..". Use /hgear filter dungeon, balanced or conservative.")
            return
        end
        db.filterMode=arg
        comparisonDirty=true; borderDirty=true
        say("Healz bag filter: "..arg..". Upgrade and utility safeguards active.")
    elseif command=="ceilings" and arg=="reset" then
        if not db then return end
        ceilingIndex={}; db.ceilings=ceilingIndex; equippedReadings={}; comparisonDirty=true; resetBagScan(GetTime()); discoverDirty=true
        say("Observed ceilings cleared. Relearning from equipped items and bags.")
    elseif command=="scan" then equippedReadings={}; comparisonDirty=true; resetBagScan(GetTime()); discoverDirty=true; scanReport=true; say("Refreshing bag recommendations.")
    elseif command=="on" or command=="off" then
        db.enabled=command=="on"; resetBagScan(GetTime()); discoverDirty=true; say("Gear recommendations "..(db.enabled and "enabled" or "disabled").." for this character.")
    else help() end
end

local updateElapsed,tbagElapsed,scoreElapsed=0,0,0
frame:SetScript("OnUpdate",function(_,elapsed)
    updateElapsed=updateElapsed+elapsed
    tbagElapsed=tbagElapsed+elapsed
    scoreElapsed=scoreElapsed+elapsed
    if updateElapsed<0.06 then return end
    updateElapsed=0
    local now=GetTime()
    if tbagElapsed>=0.5 then
        tbagElapsed=0
        if db and db.enabled then
            collectTBagButtons()
            bagWork.collectNativeButtons()
            if tbagCount>0 then borderDirty=true end
        end
    end
    if scoreElapsed>=0.35 then
        scoreElapsed=0
        local signature=profileSignature()
        if signature~=lastProfileSignature then lastProfileSignature=signature; comparisonDirty=true end
        if db and db.enabled then readEquippedReferences(now) end
        if db and HoTGearAdvisorUniversal and HoTGearAdvisorUniversal.on(db) and HoTGearAdvisorUniversal.trackEquipped(db.lootProfilesV140,GetInventoryItemLink) then comparisonDirty=true end
        updateEquippedScores(now)
    end
    if batch and now>=batch.next then
        local row=batch.items[batch.index]
        if row then
            -- Explicit exports remain fresh reads (including items edited in place).
            local info=batch.reviewOnly and cache[row.link] or nil
            if not info or needsReading(info) then info=scan(row.link); cache[row.link]=info end
            if row.equipped and row.slot and GetInventoryItemLink("player",row.slot)==row.link then
                equippedReadings[row.slot]={link=row.link,info=info,nextTry=now+2,tries=1}
                comparisonDirty=true
            end
            if info.state=="pending" and batch.tries<8 then
                batch.tries=batch.tries+1; batch.next=now+0.30
            else
                if bagWork.gearLoc(info.loc,info.subtype) and (not row.filter or info.loc==row.filter or (row.filter=="INVTYPE_CHEST" and info.loc=="INVTYPE_ROBE")) then
                    batch.results[#batch.results+1]={info=info,where=row.where,equipped=row.equipped,bag=row.bag,slot=row.slot}
                elseif not info.loc and info.quality==nil then
                    batch.results[#batch.results+1]={info=info,where=row.where,equipped=row.equipped,bag=row.bag,slot=row.slot}
                end
                batch.index=batch.index+1; batch.tries=0; batch.next=now+0.06; borderDirty=true
            end
        else
            local skipped=0
            for _,r in ipairs(batch.results) do
                r.info.state,r.info.reason=analyze(r.info)
                if batch.reviewOnly and r.info.state=="scrap" then skipped=skipped+1
                else exports[#exports+1]=formatItem(r.info,r.where,r.equipped) end
            end
            if batch.reviewOnly then
                exportSummary=string.format("Review-only export: %d scrap candidates omitted; %d items for review (including pending data).",skipped,#exports)
                say(exportSummary)
            elseif batch.append and exportSummary then exportSummary=nil end
            if batch.append then page=math.max(1,math.ceil(#exports/PAGE_SIZE)) end
            batch=nil; showExport()
        end
    end
    -- Keep bag updates moving even during an export; don't let a batch block
    -- newly crafted gear. Four reads per tick, reduced during export work.
    if db and db.enabled then
        if bagWork.verifyAt and now>=bagWork.verifyAt then bagWork.verifyAt=nil;requestBagScan(nil,now) end
        if bagWork.verifyFinal and now>=bagWork.verifyFinal then bagWork.verifyFinal=nil;requestBagScan(nil,now) end
        processBagReads(now,batch and 2 or 4)
        if scanReport and not dirtyAt then
            local firstPass,waiting=true,0
            for _,job in pairs(bagWork.pending) do
                waiting=waiting+1
                if job.tries==0 then firstPass=false end
            end
            if firstPass then
                scanReport=false; refreshBorders()
                say("Scan complete: "..lastMapped.." inventory buttons mapped, "..lastPainted.." highlighted; "..waiting.." waiting for roll data.")
            end
        end
    end
    if ceilingsDirty or comparisonDirty then borderDirty=true end
    if borderDirty then borderDirty=false; refreshBorders() end
end)
frame:RegisterEvent("PLAYER_LOGIN")
frame:RegisterEvent("BAG_UPDATE")
pcall(frame.RegisterEvent,frame,"PLAYER_EQUIPMENT_CHANGED")
pcall(frame.RegisterEvent,frame,"PLAYER_LEVEL_UP")
pcall(frame.RegisterEvent,frame,"SKILL_LINES_CHANGED")
pcall(frame.RegisterEvent,frame,"UNIT_INVENTORY_CHANGED")
pcall(frame.RegisterEvent,frame,"BANKFRAME_OPENED")
pcall(frame.RegisterEvent,frame,"BANKFRAME_CLOSED")
pcall(frame.RegisterEvent,frame,"PLAYERBANKSLOTS_CHANGED")
pcall(frame.RegisterEvent,frame,"PLAYERBANKBAGSLOTS_CHANGED")
pcall(frame.RegisterEvent,frame,"HOT_ITEM_STAT_GROUP_UPDATE")
frame:SetScript("OnEvent",function(_,event,itemId)
    if event=="PLAYER_LOGIN" then
        HoTGearAdvisorDB=HoTGearAdvisorDB or {}; db=HoTGearAdvisorDB
        local migrated=not (HoTGearAdvisorUniversal and HoTGearAdvisorUniversal.communityOnly) and type(db.ceilings)=="table" and string.lower(UnitName("player") or "")=="healz"
        if type(db.ceilings)~="table" then db.ceilings={} end
        ceilingIndex=db.ceilings
        if endgame.quality.active() and (not HoTGearAdvisorUniversal or migrated) then
            if type(db.qualitySetsV137)~="table" then db.qualitySetsV137={} end
            endgame.quality.sets=db.qualitySetsV137
            endgame.quality.seed()
        end
        if not db.pairBenchmarksIntroduced then
            if (not HoTGearAdvisorUniversal or migrated) and string.lower(UnitName("player") or "")=="healz" then seedHealzPairs() end
            db.pairBenchmarksIntroduced=true
        end
        if not db.projectionsIntroduced then
            if (not HoTGearAdvisorUniversal or migrated) and string.lower(UnitName("player") or "")=="healz" then seedHealzProjections() end
            db.projectionsIntroduced=true
        end
        if not db.historicalPairsV135 and (not HoTGearAdvisorUniversal or migrated) and string.lower(UnitName("player") or "")=="healz" then
            seedHealzHistoricalPairs()
            db.historicalPairsV135=true
        end
        if HoTGearAdvisorUniversal then
            local s=HoTGearAdvisorUniversal.init(db,migrated)
            HoTGearAdvisorUniversal.trackEquipped(s,GetInventoryItemLink)
        end
        if db.enabled==nil then db.enabled=HoTGearAdvisorUniversal~=nil or (string.lower(UnitName("player") or "")=="healz") end
        if not styles[db.style] then db.style="marks" end
        if not db.dungeonFilterIntroduced then
            if db.filterMode~="conservative" then db.filterMode="dungeon" end
            db.dungeonFilterIntroduced=true
        end
        if db.filterMode~="conservative" and db.filterMode~="balanced" and db.filterMode~="dungeon" then db.filterMode="dungeon" end
        if db.equippedScores==nil then db.equippedScores=HoTGearAdvisorUniversal~=nil or (string.lower(UnitName("player") or "")=="healz") end
        for _,tip in ipairs({GameTooltip,ItemRefTooltip}) do
            tip:HookScript("OnTooltipCleared",function(t) t.hotGearAdvisorLink=nil; t.hotGearScoreLink=nil end)
            tip:HookScript("OnTooltipSetItem",tooltipHook)
            if type(tip.SetBagItem)=="function" then pcall(hooksecurefunc,tip,"SetBagItem",learnFromTooltip) end
        end
        for _,fn in ipairs({"ContainerFrame_GenerateFrame","OpenAllBags","ToggleAllBags","OpenBag","ToggleBag"}) do
            if type(_G[fn])=="function" then pcall(hooksecurefunc,fn,function() borderDirty=true; discoverDirty=true end) end
        end
        if type(ContainerFrame_Update)=="function" then pcall(hooksecurefunc,"ContainerFrame_Update",function() borderDirty=true end) end
        if HoTGearAdvisorUniversal and HoTGearAdvisorUniversal.launcher then
            HoTGearAdvisorUniversal.launcher(db,function()comparisonDirty=true;borderDirty=true;discoverDirty=true end,say,keyOf)
        end
        requestBagScan(nil,GetTime()); borderDirty=true
        if HoTGearAdvisorUniversal and HoTGearAdvisorUniversal.on(db) then say("Universal profiles ready. /hgear profiles to configure builds; /hgear help for commands.")
        else say(db.enabled and "Ready on Healz. Type /hgear help." or "Healz profile disabled on this character. /hgear on enables it; exports still work.") end
    elseif event=="PLAYER_LEVEL_UP" or event=="SKILL_LINES_CHANGED" then
        if HoTGearAdvisorUniversal and HoTGearAdvisorUniversal.on(db) then comparisonDirty=true;resetBagScan(GetTime()) end
    elseif event=="PLAYER_EQUIPMENT_CHANGED" then
        if db and HoTGearAdvisorUniversal and HoTGearAdvisorUniversal.on(db) then HoTGearAdvisorUniversal.trackEquipped(db.lootProfilesV140,GetInventoryItemLink) end
        local slot=tonumber(itemId)
        if slot then equippedReadings[slot]=nil else equippedReadings={} end
        comparisonDirty=true
    elseif event=="UNIT_INVENTORY_CHANGED" and itemId=="player" then
        -- Inventory link changes are handled per slot by the polling update.
        -- Keep completed readings for unchanged gear (bag removals need not rescan them).
        for slot,e in pairs(equippedReadings) do
            if e.link~=GetInventoryItemLink("player",slot) then equippedReadings[slot]=nil; comparisonDirty=true end
        end
    elseif event=="BANKFRAME_OPENED" then
        bagWork.bankOpen=true;requestBagScan(nil,GetTime()); discoverDirty=true;borderDirty=true
    elseif event=="BANKFRAME_CLOSED" then
        bagWork.bankOpen=false
        if batch and batch.bank then batch=nil;say("Bank closed; bank export stopped. Reopen to export fresh data.") end
        requestBagScan(nil,GetTime());discoverDirty=true;borderDirty=true
    elseif event=="PLAYERBANKSLOTS_CHANGED" or event=="PLAYERBANKBAGSLOTS_CHANGED" then
        if bagWork.bankOpen then requestBagScan(nil,GetTime());discoverDirty=true;borderDirty=true end
    elseif event=="BAG_UPDATE" then
        if db and db.enabled then
            local now=GetTime()
            requestBagScan(itemId,now)
            if HoTGearAdvisorUniversal and HoTGearAdvisorUniversal.on(db) then
                bagWork.verifyAt=bagWork.verifyAt or now+.55
                bagWork.verifyFinal=now+1.5
            end
            borderDirty=true
            -- TBag's directly mapped frames are stable; don't enumerate all
            -- UI frames on each crafted item. Fallback discovery is throttled.
            if tbagCount==0 and now>=nextDiscovery then discoverDirty=true end
        end
    elseif event=="HOT_ITEM_STAT_GROUP_UPDATE" then
        local now=GetTime()
        for slot,e in pairs(equippedReadings) do
            if (not e.info or #e.info.rolls==0) and (not itemId or tonumber(e.link:match("item:(%d+)"))==tonumber(itemId)) then
                e.nextTry=now
                if e.tries>=4 and not e.finalWake then e.tries=3; e.finalWake=true end
            end
        end
        if db and db.enabled then
            wakePendingRolls(itemId,now)
            if HoTGearAdvisorUniversal and HoTGearAdvisorUniversal.on(db) then
                for link,info in pairs(cache) do
                    if link~=bagWork.reading and (not itemId or tonumber(link:match("item:(%d+)"))==tonumber(itemId)) then
                        local _,_,q,lv=GetItemInfo(link)
                        if (q~=nil and q~=info.quality) or (lv~=nil and info.level and lv~=info.level) then
                            cache[link]=nil;bagWork.pending[link]=nil;bagWork.ignored[link]=nil;requestBagScan(nil,now);borderDirty=true
                        end
                    end
                end
            end
        end
    end
end)
