# HoT Gear Advisor

**Version 1.4.7 · Community Beta · The Hour of Twilight**

Spend less time sorting loot and more time playing. HoT Gear Advisor helps you identify gear worth equipping, keeping, upgrading, crafting or reviewing for your own builds — not just your currently equipped role.

It reads gear and displays recommendations. **It never automatically equips, crafts, moves, sells or scraps items.** A lock is an advisory marker, not a mechanical restriction.

## Install through the Hour of Twilight launcher

1. Open the **Hour of Twilight launcher** and click **Addons**.
2. Select **Third Party**.
3. Copy this repository's URL from your browser address bar. Paste it into the source field, then click **Add source**.
4. Click **Install**.
5. Launch the game and enable **HoT Gear Advisor** in your addon list if necessary.

No TBags, Bagnon or HoT Stat Weights installation required. Default bags and bank work independently. TBags and Bagnon are also supported.

### Manual installation

If you prefer, use GitHub's **Code → Download ZIP**, extract it, and copy the inner `HoTGearAdvisor` folder (the one containing `HoTGearAdvisor.toc`) into the game's `Interface/AddOns/` folder. Exit the game before replacing an older addon folder. To preserve your settings when updating, keep your `WTF` folder and back up your existing addon folder first.

## Getting started (about one minute)

1. Click the circular HoT Gear Advisor minimap icon, or type `/hgear profiles` in game.
2. Open the **Editing build** dropdown and select a starter (Tank, Healer, Caster DPS, Strength DPS, Agility DPS or Ranged DPS), or click **New**.
3. Adjust the stats and armor/weapon preferences to match your real build. Starters are examples, not optimized builds.
4. Check **Enable Build Filter**, click **Save**, then **Set as Active Build**.
5. Optionally click **Save Equipped Gear** to mark your current equipment with advisory locks.

You're ready! Open your bags to see item recommendations. Hover over an item for the details. Use **Quick Guide** in settings (or `/hgear guide`) for the interactive two-page icon reference.

**Why aren't ordinary items showing build recommendations yet?** A clean install deliberately begins with a disabled “My build” profile. Configure and enable at least one profile first. This prevents unconfigured builds from generating misleading scrap recommendations.

## Read the icons

| Marker | Meaning |
| --- | --- |
| Cyan up arrow | Weighted equipment upgrade for your active build, usable now |
| Hammer | Promising lower-rarity crafting base; future affixes are not guaranteed |
| Check mark | Strong finished Epic base worth keeping or comparing |
| Gold star | Exceptional natural rolls, regardless of build |
| Yellow question mark | Manual review recommended |
| Gray question mark | Incomplete data; wait and review |
| Exclamation mark | Special item, socket, set or effect; review manually |
| Lock | Saved or previously worn gear; excluded from scrap recommendations |
| Red slash | Advisory scrap candidate; inspect before manually scrapping |
| L | Potential upgrade not yet usable at your level |

A short colored tag (e.g. HEAL or TANK) identifies the displayed profile. **+2** means two additional build profile matches or saved-set owners. A fraction such as **4/5** means four of five eligible existing stat lines are preferred. The bottom-right rating is ceiling-relative quality, not an upgrade percentage. **~** indicates an estimate or provisional evidence.

## Build profiles

- Evaluate several builds at once while keeping one active build for direct equipped-item comparisons.
- Mark primary stats Required, Acceptable, Ignore or Blacklist. Secondary stats can be Best, Good, Ignore or Blacklist.
- Choose armor and weapon preferences, fit and roll thresholds, and advanced stat weights.
- Share settings with **Export** and **Import**. Share codes do not include your equipment or personal inventory. Imported profiles begin disabled.
- Save worn gear; retain locks when swapping equipment or moving items between bags and the bank.
- Manage saved and recently worn gear in **View Set**. Delete unused profiles safely; the active, last remaining or protected profiles cannot be deleted until the relevant constraints are resolved.

## Useful commands

| Command | Purpose |
| --- | --- |
| `/hgear profiles` | Build settings |
| `/hgear guide` | Getting started and icon reference |
| `/hgear scan` | Refresh gear ratings |
| `/hgear bags` | Export current inventory |
| `/hgear equipped` | Export equipped gear |
| `/hgear bank` | Export the open bank |
| `/hgear debug` | Diagnostic information for a bug report |
| `/hgear help` | Command list |

## Important limitations

- Recommendations depend on your profile. Weighted stat improvements are estimates, not a DPS/HPS simulator.
- Observed ceilings and rarity projections may be incomplete, especially on a fresh install. Some custom stats, effects and item restrictions need manual review; English item text is currently expected.
- Gold-quality rolls do not automatically mean a good fit for a build. A crafting recommendation does not guarantee future affixes.
- Locks do **not** prevent manual scrapping. Do not bulk scrap solely from icons. No scrapper integration or pre-scrap popup is enabled.
- Tested on Hour of Twilight's custom 3.3.5 client; not advertised for other game versions. Default bags, TBags and Bagnon passed live testing during development; this is a community beta and other addon combinations may reveal issues.

See [the detailed reference](HoTGearAdvisor/README.txt) for scoring, armor and weapons, upgrade comparisons, profile migration and additional troubleshooting.

## Help make it better

Community feedback is welcome! Use the **Issues** tab here or reply to the HoT Discord addon forum release thread. Please tell us:

- **Version:** (check `/hgear debug`)
- **Bag UI:** default, TBags, Bagnon or another addon
- **What you expected and what happened:**
- **Steps to reproduce:**
- **Screenshot or relevant tooltip / Lua error:**
- **Optional:** profile share code and relevant `/hgear debug` output

For suggestions, explain what problem the feature would solve. For item recommendation reports, include your profile settings and the item tooltip. Review exported text before sharing it, since inventory and diagnostic exports may contain character names, gear and other details.

Thank you for trying HoT Gear Advisor!
