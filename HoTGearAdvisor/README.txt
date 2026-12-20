HoT Gear Advisor 1.4.7 — Community Beta
========================================
Read-only gearing advisor for The Hour of Twilight (Interface 30300).
No automatic crafting, equipping, destroying, moving, selling or scrapping.
No changes to HoT Stat Weights, talents, gems or other addons.
Neither TBags nor HoT Stat Weights is required; stock Blizzard bags and bank
are mapped independently. TBags and Bagnon's reparented stock item frames
are supported. Default bags, TBags and Bagnon were live-tested during development.
1.4.7 live testing confirmed fresh dungeon loot updates, profile deletion
persistence, topmost Escape dismissal and saved gear across build switches.

INSTALL / UPDATE
Exit the client. Back up Interface/AddOns/HoTGearAdvisor and WTF.
Replace ONLY the HoTGearAdvisor addon folder with the folder in the ZIP.
Keep the existing HoTGearAdvisorDB. Learned ceilings, saved builds and
weights carry over. This update preserves profile scoring and saved sets.
The neutral community edition starts with a disabled "My build"; no
build-based scrap advice until at least one profile has been configured.

SETUP
Click the new circular minimap icon or type /hgear profiles. Right-click
the minimap icon to switch the active build; drag it to reposition. Ctrl+left-click opens the quick reference. It is
also available through Options > AddOns > HoT Gear Advisor.
Click the build selector: DEFAULT STARTERS are separate from YOUR PROFILES.
Click a default name to instantiate a disabled editable profile; checking its
box instantiates/enables it directly. Checkboxes take effect immediately but
never activate another profile. Save any edits before switching. Six starter
profiles are suggestions, not optimized builds. Import/Export shares a
pipe-free HGA2 settings code; intact HGA1 imports are accepted. Imported
profiles start disabled and contain no gear
or account details. Identical saved profile names receive visible IDs in the
selector/confirmation; disabled copies are labeled. To delete a profile,
select it and click Delete Profile. Confirm the selected name. Deletion is
blocked for the active or last profile, and for a profile with existing
saved-set or recently equipped protection. View Set lists the selected
build's counts; hover Remove on an entry to see its build owner. Do not
clear protection unless you actually intend to release that item. An
instantiated starter profile can be removed; the starter template remains.
Removing an enabled inactive filter can change gear advice; no equipment
is moved or destroyed and no other profile is changed.
Create a build, choose any name, four-letter/digit tag and color (for example
Phys Fire / FIRE / EC4899). Check Enable Build Filter, then configure:
  PRIMARY       Required (up to two); Acceptable; Ignore; Blacklist
  SECONDARY     Best; Good; Ignore; Blacklist
Required must be present (both when two are selected, except a verified
single-primary trinket may satisfy one). Acceptable partners count toward
ideal fit. Optional "Require acceptable partner if selected" enforces that
choice when two primaries exist. Good stats contribute weighted points but
do not count as ideal fit; Ignore gives zero weight. Blacklist excludes an
item for that profile only, not all other builds. Gold and genuine special
items remain protected. Armor/weapon types: Ignore, Prefer (soft tie-break),
or Require (hard filter). No automatic plate preference.
Advanced weights: individual 0–10 weights and units for actual equip swaps
(default units 1, armor 100, health/mana 10). Category choices set a default
weight; manually editing the weight does not change category. Save to apply;
Set as Active Build selects the current build. All enabled builds are evaluated
regardless of which is active. Existing lower-ranked nonzero primary stats
migrate to Acceptable; old secondary weights 7–10 => Best, 1–6 => Good.
Existing ranks/units preserved. Optional partner constraint starts OFF
for migrated profiles; choose it explicitly if desired.

READ THE ITEMS
Bag top-left: qualifying short build tag; its color identifies that build.
Native rarity borders are preserved by default. Optional Advisor borders can
be enabled in settings. Only one top-left build tag; +N beneath it counts
additional strong/review matches or confirmed saved-set owners (unique builds).
Hover for names; Detailed mode lists each build's individual fit/quality
and strong or review status. A weak or uncertain item may
have no tag or action symbol; review the tooltip, not just color.
Bottom-left: ideal existing stat types / existing eligible stat lines.
Example: an ordinary common item with two primaries can be 2/2; green with
one secondary can be 3/3; rare 4/4; Epic 5/5. Missing/unrolled affixes are
not counted. Native armor/DPS/SP/block count only if selected as ideal.
Bottom-right: mean natural VALUE divided by the best observed same-slot,
rarity, ilvl and subtype ceiling for the matching ideal stats (0–100).
~ = provisional ranges. This is NOT the item's native roll percentile or
a combat prediction. Hover for native percentiles and ceiling evidence.
Character window: grades against the active build, or confirmed saved-set
owner if locked. The tag and lock sit below the native max-item-level row.
Saved set pieces retain advisory locks while equipped. Equipped items never
get scrap or equip/craft markers; full match lists remain in tooltips.

ACTION SYMBOLS (BAGS)
  Cyan stepped arrow: actual weighted gain for ACTIVE profile, usable now.
  Hammer: strong existing common/uncommon/rare base worth considering for
          a rarity upgrade. Profile-fit, natural-roll and ceiling thresholds
          must pass; best-case fit with remaining affixes must reach craft
          fit threshold (default 80%). Future affixes are NOT predicted.
  Check: strong finished Epic base. Keep, compare or use for planned crafting.
  Gold/star: universal all-existing variable natural rolls >=95% by default.
          Independent of build; includes unwanted stats and native armor/DPS.
          Strict optional gold additionally requires corroborated high
          observed ceilings (>=90%); otherwise high natural rolls reviewed.
          Gold star can coexist with cyan arrow; not proof of best item.
  Pale yellow !: special/legendary/artifact/socket/set/effect; review manually.
  Red slash: ordinary item has no strong or promising configured build match
          and no protected or actual upgrade reason; ADVISORY only.
  Gray ?: incomplete/uncertain roll data. Wait; do not scrap.
  Yellow ?: scored, but requires manual review.
  Lock: saved or previously equipped; excluded from scrap recommendations.
        Manual scrapping is still possible. This is not a game item lock.
  L: prospective actual gain but not yet at required player level.
  No symbol: in compact/limited displays; consult tooltip.
Optional minimum crafting item level (0 = any) suppresses hammers below
that level, not actual upgrades or special protection.
The action and build tag are independent. Upgrade candidates can exist
without strong crafting rolls; a crafting candidate need not beat worn gear.

RARITY RECHECK
When an item gets a new link or rarity/ilvl changes, or a server stat-group
update arrives, the bag item is re-read. Delayed bag metadata checks and
incomplete-roll retries allow time for the server to populate new data.
Rebuild stat counts, natural quality, ceiling quality, every enabled build
match, color/build tag + count and action. E.g. PHYS green with Str/Stam/Hit may
become TANK after adding Defense, remain PHYS after Crit, or suit BOTH.
The active build does not change. If a genuine active upgrade exists,
cyan takes precedence and the tag/ratings identify that comparison.
No assumption about new affix or craft success. /hgear scan refreshes
if a server update was missed or tooltip data is not yet available.

ACTUAL UPGRADES
Uses configured rank * actual stat amount / unit, independently of rarity,
roll percentages and predicted crafts. Compares both rings/trinkets and
complete weapon configurations, including real compatible offhands.
Eligibility, level, dual-wield, special effects, sockets, global percent
modifiers, unique/restriction trade-offs may require manual review.
Raw weighted gain is not HPS/DPS; no universal combat simulator.
Native restriction parsing is English-specific and not exhaustive.
No automatic actions.

SAVED GEAR AND BANK
Save Equipped Gear snapshots the edited build's worn item links after
confirmation. View Set can remove entries, clear a set or clear recently
equipped review protection. Previously worn gear is tracked locally;
protection is independent of whether its filter is enabled. Exact full links
protect matching items; same-base-ID changed links are conservatively flagged
as possible matches. If crafting changes base ID, re-save the new gear.
No automatic equipment swaps; no inactive-build actual loadout comparison.
Bank overlays use verified container/slot addresses while the bank is open.
HoT TBnkainerFrame main-bank and bank-bag addresses are directly supported.
Stock, TBags and Bagnon bank behavior passed earlier live testing.
Storage bags and quivers are not gear.
The lock is a visual advisory marker, NOT a block on manual scrapping.
No items are automatically moved, filled, or destroyed.

COMMANDS / TEST
/hgear profiles — build settings
/hgear guide — quick reference
/hgear bank — export open bank
/hgear scan — refresh
/hgear bags — export full bag
/hgear equipped — export worn gear
/hgear priorities — rank lowest active fit-weighted equipped diagnostics
/hgear review — review candidates (not a complete bag inventory)
/hgear minimap on or off — toggle minimap launcher
/hgear debug — bag-frame diagnostic
Test one rarity step at a time; export before and after. Verify that hammer,
check, other build tag, gold, review, red slash or unknown marker changes
appropriately. Never bulk scrap without checking new-version advice first.
This release has passed 25 current offline regression scripts, including
stock bags/bank with neither companion addon, TBags, the exact live
Bagnon reparented item naming pattern, moving and reusing slots, bank
round-trips, safe deletion, and the deferred Escape cycle. The packaged
neutral community build is additionally checked for clean startup. These
use mocked client APIs; live testing on the custom 3.3.5 client is required.

1.4.7 CHANGES
- Added named Delete Profile confirmation; duplicate names get distinct IDs
  and disabled copies are labeled. Active/last/protected profiles are blocked.
  No saved/recent gear is unprotected as a deletion side effect.
- Escape uses a one-frame deferred re-arm and native visual order, so the
  same key dispatch does not close multiple advisor windows; actual client
  behavior is pending retest. Focused edit boxes share this handling.
  Closing a confirmation cancels it; stale actions cannot confirm.
- View Set shows selected build saved/recent counts and per-entry owner
  on hover. Stale set/entry confirmations are guarded.
- Guide page 2 explains safe deletion. Scoring/thresholds, HGA2, all
  item icon layouts, stat analysis, and bag discovery rules are unchanged.

1.4.6 CHANGES (carried forward)
- Pipe-free HGA2 profile sharing preserves all settings when copied; valid
  HGA1 codes still import; corrupt codes are rejected by checksum.
- Native item headers and bag slots are excluded. Stock/Bagnon item buttons
  are discovered from actual parent bag IDs and button slot IDs even when
  reparented. A lightweight half-second direct poll handles open/reopen.
- Native character item levels occupy the top row; build tag and lock sit
  below it. Character overlays omit the extra-match count for readability.
  Bag +N is preserved. Smaller action badges and lighter rating strip.
- Stat Analysis uses solid inline texture bars; natural estimates use ~,
  unavailable quality displays N/A, and combined tooltips omit duplicate
  preferred-count rows. Full observed benchmark detail remains in exports.
- Escape dismissal introduced; player reported that the native client
  sometimes closed all advisor windows. 1.4.7 addresses this above.
- Quick Guide wording clarifies build matches, getting started and advisory
  locks. Locked pieces can still be manually scrapped.
- No automatic scrapper integration or destruction warning is enabled.
  Scrapper integration is deferred.

OPTIONAL REGRESSION CHECKLIST FOR BUG REPORTS
1. Exit, back up WTF and existing addon, replace only the addon folder.
   /hgear debug should show v1.4.7. Preserve every existing profile/set.
2. Select disabled imported IRON FORTRESS copy (its unique ID distinguishes
   it from the original); click Delete Profile, Cancel. Verify it persists.
   Repeat and Confirm; only the selected copy disappears. Original enabled
   profile and active build, saved gear and recent locks stay intact.
   Active and protected profiles must refuse deletion. Do not clear locks
   just to test the refusal. Reload to verify deleted copy stays gone.
3. Open Settings + Quick Guide; Escape should close just the highest advisor
   window. Repeat, including a focused import/weight edit and a confirmation.
   Escape must cancel, never apply.
4. Bagnon: open before bank, close/reopen, move ordinary items, switch active
   build, bank open/close, move saved item bank/back and verify locks follow.
   Test Blizzard default and TBags independently; no marks on headers.
5. Verify character top item levels, readable tags/locks, guide pagination,
   independent stat bars without HoT Stat Weights. Compare one real new
   drop and safe rarity step, re-evaluate enabled profiles and cyan upgrade.
6. Run a dungeon, check auto-refresh, no Lua errors or noticeable lag,
   equipped replacement retains recent lock; reload to verify persistence.
   Export /hgear bags and /hgear debug with screenshots if anything differs.
Do not destroy protected gear to test a lock. Scrapper integration and
actual pre-scrap warning are deferred. This is a community beta. Report reproducible issues and always verify
recommendations before scrapping.
