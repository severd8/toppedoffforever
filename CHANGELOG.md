## 1.24.2

- **Fixed: the wrong Gift of the Wild herb.** A level 60 Druid who hadn't trained Gift of the Wild Rank 2 yet was told to buy Wild Thornroot, even though Rank 1 uses Wild Berries. ToppedOff picked the herb by your level instead of by the rank you know. Now it goes by the ranks you've learned: with only Rank 1 you're told about Wild Berries, and Thornroot in your bags no longer counts toward your Min, since Rank 1 can't use it. Once you learn Rank 2, Thornroot is bought and both herbs count, as you can still cast Rank 1.
- **The same fix for Rebirth seeds and Priest candles.** Rebirth seeds follow the highest Rebirth rank you know. A Priest with Prayer of Shadow Protection before level 60 is now told to buy Sacred Candles, which it needs, rather than Holy Candles.
- **Group buffs check the right reagent.** Clicking Gift of the Wild or a Prayer casts your best rank, so ToppedOff now only offers the group version when you carry that rank's reagent. Before, it could offer a cast that would fail for lack of the right herb or candle.

## 1.24.1

- **Fixed: stat food now follows your talents again.** On Forever, the game reports one specialization per class, so ToppedOff couldn't tell which talent tree you were in. Druids, Priests, Shamans and Paladins all got their class's default stat food. A Restoration Druid, for example, was shown Stamina food instead of Sage's Tea. Now ToppedOff reads the tree you've put the most points in, the same way the talent window counts them, so healers get Healing Power food or tea, casters get Spell Damage, and tanks and melee get theirs. It updates as soon as you change talents. With no points spent, or the same number in two trees, it uses the role you picked for the group, as before. Oil versus stone for hybrids, Paladin auras and the "tank only" checks use the same talent reading, so they're fixed too.

## 1.24.0

- **Warlocks: reminded to make a Firestone or Spellstone.** The stone reminder used to show only while you had one in your bags, so it stayed quiet when you forgot to make one, and also when the one on your weapon was running out. Now it shows whenever your weapon has no stone, or the stone is about to run out. With none in your bags, clicking the icon makes one, and the next click puts it on. It makes the kind you carried last. To always get the same one, type it in the Main hand box with your oil, like "Firestone, Wizard Oil" (Buffs tab, Weapon enhancement). No Soul Shard? The icon turns grey and says so. Don't use stones? Turn off "Firestone or Spellstone too, apart from the oil" there.
- **A Warn time just for the stone.** The stone has its own Warn box next to that switch, so you can choose how many minutes before it runs out you're reminded, apart from the oil.
- **Fixed: "Hide when nothing is missing" left an empty box on screen.** This happened when the position wasn't locked. Now the frame goes away either way. To move it while it's hidden, open the options: the frame shows while they're open, and you can drag it.

## 1.23.0

- **Warlocks: Firestone and Spellstone tracked separately from your oil.** On Forever, a Firestone or Spellstone goes on your weapon alongside a Wizard Oil or Mana Oil. Before, ToppedOff counted any one of them as done, so with a Spellstone on you were never told your oil was missing (and the other way round). Now the oil and the stone each get their own icon, with their own timer, and each icon only goes away when that one is on. Clicking an icon applies that one. The stone you carry is picked up by itself; to choose, type both in the main hand box with a comma, like "Major Spellstone, Brilliant Wizard Oil" (Buffs tab, Weapon enhancement). Don't want stone reminders? Turn off "Firestone or Spellstone too, apart from the oil" there.
- **New option: Hide when nothing is missing.** With food, water and your own items shown as a quick-use bar, the ToppedOff frame used to stay on screen all the time. Turn on "Hide when nothing is missing" (Display tab) and the whole frame goes away once every buff is on and everything is topped off. It comes back as soon as something is missing or about to run out. Off by default.
- **New tip link.** The Ko-fi link in the description now goes to ko-fi.com/severd8.

## 1.22.0

- **Rogues: poisons and sharpening stones tracked separately.** You no longer have to type both into the weapon box. With Instant Poison set (the default) or the box left blank, a sharpening stone, weightstone or oil in your bags now gets its own icon next to the poison, with its own timer. Before, a stone on your weapon counted as your poison, so you weren't told your poison was missing or running out. Now the poison icon only goes away when a poison is on, and the stone icon only when a stone is on. Don't want stone reminders? Turn off "Stone or oil too, apart from the poison" on the Buffs tab under Weapon enhancement. No stone in your bags means no stone icon, so nothing changes if you don't use them.

## 1.21.0

- **Demonic Runes.** Demonic Runes (and Dark Runes, which do the same thing) now have their own row on the Supplies tab, for every class that uses mana. The icon shows how many you carry against your minimum (5 to start, change it with Min), and clicking it uses one. In combat the rune sits on the combat bar next to your mana potion, with its count and cooldown. Runes are on their own cooldown, separate from potions, so you can use both in a fight.
- **A rune is no longer mistaken for a mana potion.** Before, a Demonic Rune could take your mana potion's place, since it restores the same mana as a Superior Mana Potion. Now your mana potion row only ever shows a real potion.

## 1.20.0

- **Rogues: a poison and a sharpening stone on the same weapon.** On Forever, poisons stack with sharpening stones and weightstones. Type both in a weapon's box with a comma between them, like "Instant Poison, Dense Sharpening Stone" (Buffs tab, Weapon enhancement), and each gets its own icon when it's missing or running out. Clicking an icon applies that one. ToppedOff also now reads every enhancement on a weapon instead of just one, so a stone on top of your poison is seen correctly.
- **Separate dungeons and raids.** Well Fed, Elixirs and flasks, and Soulstone used to have one "Only in dungeons and raids" switch. Each now has a choice: Everywhere, In dungeons and raids, Only in raids, or Only in dungeons. So you can save your expensive flasks for raids without being nagged in every dungeon. Your current setting carries over: a switch that was on is now "In dungeons and raids", and one that was off is now "Everywhere". Battlegrounds count as dungeons.
- **Bristle Whisker Catfish counts for Well Fed while you level.** On Forever, Bristle Whisker Catfish and similar foods give Well Fed with a profession skill and 5% more experience from kills. They now count as Well Fed food below max level. Any food with a real stat (Strength, Stamina and so on) still comes first, and these foods also stay in your normal food slot. At max level they're ignored for Well Fed, since there's no experience to gain.

## 1.19.4

- **The combat bar shows how many you have again.** Your potions, Healthstone, bandage and other combat bar items had no number on them during a fight, unless that item was on cooldown. The number was attached to the cooldown swirl, and the game hides the swirl whenever nothing is cooling down, so the number vanished with it. The count now sits on its own layer above the swirl, so it's always shown, and it still updates as you use things.

## 1.19.3

- **The water and food icons now match what they use.** In 1.19.2 the icon showed your conjured water, but its name and count were still your bought water's (for example "Moonberry Juice, 17/20" with 54 Conjured Mineral Water in your bags). Now, when you carry conjured water or food, the icon is named after it, and the count is everything you can drink or eat: conjured plus bought. The tooltip shows the split, such as "54 conjured, 17 Moonberry Juice". With that much to drink you're not shown as low any more. The vendor still restocks your bought water up to your minimum, since conjured water fades.

## 1.19.2

- **Conjured water and food are used first.** Clicking your water or food icon now drinks or eats conjured water and food (from a Mage) before anything you bought. Conjured items are free and disappear when you log out for a while, so they should go first. If you carry several kinds, the best one you can use is picked. The number on the icon still counts your bought water or food, so you're still reminded to restock it, and the tooltip says which conjured item the click will use. If you've run out of bought water but carry conjured water, the icon stays in colour and still drinks it.

## 1.19.1

- **Ammo only shows on the combat bar when you're running low.** Since 1.19.0 your arrows or bullets sat on the combat bar in every fight, even with a full quiver. Now they only join the bar when you have fewer than your Ammo minimum (Supplies tab) as the fight starts. During that fight the count keeps updating as you shoot, red below your minimum and greyed out at 0. If you drop below your minimum in the middle of a fight, the ammo reminder shows as soon as combat ends, and it's on the combat bar from your next fight (the game doesn't let addons add buttons to the bar during combat).

## 1.19.0

- **Ammo stays on screen in combat.** Your equipped arrows or bullets now sit on the combat bar next to your potions, so you can watch the count while you fight. The number goes red when you drop below your minimum and the icon greys out when you run out. It shows whenever the Ammo check is on (Supplies tab) and you have ammo equipped. Clicking it does nothing.
- **Grilled Squid and every other Forever stat food.** In WoW Forever, Grilled Squid and Hot Smoked Bass give 1% critical strike chance instead of Agility. ToppedOff didn't understand that, so it treated them as plain food. Now critical strike food counts as stat food. Rogues, Hunters, Warriors and other melee pick it right after their main stat (Agility or Strength), and you can choose "Critical strike" in the stat food choice (Supplies tab).
- **Checked against the whole Forever food list.** Every food and drink that makes you Well Fed in Forever is recognised: Strength, Agility, Stamina, Intellect and Spirit foods, attack power, spell damage and healing power foods, and Plated Armorfish's armor (picked for tanks, or choose "Armor").
- **Healing teas and spirit smoothies.** Sage's Tea, Sunny Tea, Wicked Smoothie and the rest are tracked as stat food for healers. They no longer also take the place of your water.
- **All elixirs and flasks are listed.** The Buffs tab now lists elixirs and flasks that don't have "Elixir" or "Flask" in their name, like R.O.I.D.S., Gizzard Gum, Ground Scorpok Assay, Spirit of Zanza and Distilled Firewater, so you can track them too. Flask of Stormwind Tawny (just a drink) is no longer listed.

## 1.18.0

- **Thorns on tanks only.** Druids can now limit the Thorns reminder to tanks: turn on "Only on tanks" under Thorns in the options (Buffs tab, Party buffs). The party reminder then only counts party members who picked the Tank role, and your own Thorns reminder only shows when you're the tank (you picked the Tank role in the group). It's off by default, so nothing changes unless you turn it on.

## 1.17.0

- **Center or right-align your icons.** New "Icon alignment" choice on the Display tab (Size and layout): Left, Center or Right. Left is the default, so nothing moves unless you change it. With Center, each row of icons sits in the middle of the frame, so a short row of buffs lines up neatly over a longer row of supplies; with Right, rows end at the right edge. The in-combat potion bar follows the same setting.

## 1.16.0

- **Gathering tracking reminder.** Miners and Herbalists now get a reminder when Find Minerals or Find Herbs isn't on. Click the icon to turn it on. It shows in dungeons and raids too, since they have herbs and nodes. If you know both, pick which one the click turns on in the options (Buffs tab, Gathering); either one being on counts. You can turn the reminder off there too.

## 1.15.1

- **No poison reminder before you can use poisons.** New Rogues were asked to put Instant Poison on their weapons, which they can't do until level 20. Below 20 the poison reminder is gone; a sharpening stone in your bags is suggested instead, like for any other class. At 20 the poison reminder comes back.

## 1.15.0

- **Food you've run out of is greyed out.** When you eat, drink or sell the last of your food, water, bandages or potions, it still shows at 0/20 to remind you to buy more, but now greyed out, so it doesn't look like you still have some.
- **Shift + right-click it to stop tracking it.** Don't want that food again? Shift + right-click the greyed icon and it goes away for good. The next food (or water, or potion) of that kind you pick up is tracked instead, with the same Min.

## 1.14.3

- **Destroyed food stops showing.** When you destroy the last of your food, water, bandages or potions, ToppedOff stops tracking that item, so it no longer sits on screen at 0/20 asking you to restock something you threw away. Your Min is kept for the next one you carry. Eating, drinking or selling the last one still reminds you, as before.

## 1.14.2

- **Soul Shards in a Soul Bag count.** Items in the extra bag slot after your four bags (where a Soul Bag can go) weren't counted, so Warlocks saw 0 Soul Shards. Everything in that bag now counts for reminders, restocking and the combat bar.

## 1.14.1

- **Attack power food.** Food that gives attack power when you're Well Fed (like Mithril Head Trout) now counts as stat food, where before it was taken for plain food. Rogues and Warriors pick it after their main stat (Agility, Strength), and so do melee Druids, Paladins and Shamans. **Attack power** is also a new choice under "Stat food for" on the Supplies tab.

## 1.14.0

- **Whisper the ones who need your buff.** Turn on "Ctrl + click whispers the ones who need it" under Party buffs (or Party blessings), then Ctrl + click the icon to whisper everyone missing it, or with it running out. While nobody who needs it is in range, the icon stays on screen greyed out, so you can tell them to come closer. Write your own message; {buff} is the buff's name and {name} theirs.
- **Ask for buffs.** A new card on the Buffs tab, off until you turn it on: an icon when you're missing Fortitude, Arcane Intellect, Mark of the Wild or a Blessing and someone in your group can cast it. Click it to whisper them ("Could I get {buff}, please?", or your own message). After you ask, it hides for 2 minutes.
- Nothing is ever whispered without your click, and the same person isn't whispered about the same buff twice within a minute.

## 1.13.2

- **Party buffs wait until someone is in range.** A party buff or blessing (Thorns, Fortitude, Blessing of Might...) no longer shows when nobody who needs it is in range. It comes back as soon as someone who needs it is, checked every second.

## 1.13.1

- **The frame keeps its size in combat.** The combat bar is now the same size as the reminders' frame, so it no longer shrinks when combat starts and grows back when it ends.

## 1.13.0

- **Wrong buffs.** A red icon when a buff is doing you harm: Aspect of the Cheetah or the Pack in a dungeon or raid, Righteous Fury in a group when you aren't the tank, and Blessing of Salvation when you are. Click to take it off; Hunters cast their own Aspect over it. Turn each one off on the Buffs tab. Druids count as the tank when they pick the Tank role.
- **Resurrect.** Priests, Paladins and Shamans get an icon after a fight when someone in the group is dead. It names them, and a click casts Resurrection, Redemption or Ancestral Spirit on the next one in range.
- **Not enough mana.** A buff, party buff, blessing, Shaman weapon buff or resurrect you can't afford yet is greyed out, and its tooltip says what the spell costs. When you're short for the group version (Prayer of Fortitude, Arcane Brilliance, Gift of the Wild) but not the single one, the click buffs your party one at a time instead.
- **A warning time for each buff.** A new **Warn** box beside each buff on the Buffs tab: how many minutes before it runs out that it shows. Give Soulstone or a flask more warning than a 5-minute weapon buff. Left as it is, it follows the Display tab, as before. 0 means only once it's gone.
- **Food and water light up after a fight.** When your health is low your food glows, and when your mana is low your water does: full below half, fading out by 70%. Not while you're already eating or drinking. Turn it off on the Supplies tab (Quick-use bar).
- **Your bank is remembered.** Each time you open it, ToppedOff notes what's inside, so a reminder for something you're low on says "12 more in your bank" wherever you are.
- **Shopping list.** `/topoff shop` lists everything you're short on and how much of it is in your bank. `/topoff check` ends with it too.
- **Soul Shard Max.** Warlocks get a reminder when they carry more than 30 Soul Shards, since they fill your bags. Change the number (or 0 for no most) on the Supplies tab.
- **Food, water, bandages and potions in other languages.** On a game in another language they're now recognised by what they do, where before they were only recognised in English. Stat food is still only recognised in English.

## 1.12.0

- **Position and lock are saved per character.** Move or lock the reminders on one character and your others stay where you put them. Each character starts from where the reminders were before this update.

## 1.11.3

- Release notes only. Nothing else changed.

## 1.11.2

- Release notes only: the oil or stone change is listed under 1.11.1, where it belongs. Nothing else changed.

## 1.11.1

- **Oil or stone follows your spec** for Paladins, Druids, Priests and Shamans: casters and healers get an oil first, melee and tanks a stone (a Retribution Paladin gets the stone). Everyone else still goes by class.

## 1.11.0

- **Sharpening stones, weightstones and oils are tracked when you carry them.** With no item set for a weapon on the Buffs tab, ToppedOff watches that weapon whenever a stone or oil that fits it is in your bags: sharpening stones for swords, axes, daggers and polearms, weightstones for maces and staves, oils for anything. Click the icon to apply your best one. Casters get an oil first, everyone else a stone. Turn it off with the Main hand or Off hand switch.

## 1.10.0

A going-over of the options window: everything shows what's really saved, and settings that do nothing right now say so.

- **Greyed out when it does nothing**: "Show header and frame" until the position is locked (while unlocked the frame always shows), "Keep potions in combat" until Hide in combat is on, and settings under a check that's off, like "Only in dungeons and raids" under Well Fed, or the party settings when no party buff is checked.
- **Separate checks outside dungeons**: while you edit the outside set, the settings both sets share (Min counts, choices, the switches that aren't checks) are greyed out, and the page says why.
- The Lock and Show reminders switches follow `/topoff lock`, `/topoff hide`, the header menu and the minimap button while the window is open.
- A Min box you leave empty (or with something that isn't a number) shows your saved Min again instead of what you typed. 0 now works on every Min: no reminder for that one.
- **Paladin aura**: the list has **Automatic** (the aura for your role) again after you've picked one.
- **Your own items**: type a name and press Enter (or the new **+** button) to add it.
- The settings that apply to every party buff, blessing or elixir sit under a small "For every ..." line, instead of under the last row.
- **Quick-use bar** has its own card on the Supplies tab: it covers food, water and potions as well as your own items.
- Clearer names: "Show only in instances" (Display), "Healthstone in dungeons, if a Warlock is along", "Low bag space", "List my checks", and the Soulstone check. The Gear & bags tab says what the durability warning is set to.
- More tooltips: what Min means, the party and Soulstone settings, the sliders, the weapon and pet food boxes, the chat reminders and the minimap icon. The combat bar's tooltip lists everything that's on it.
- Clicking a setting's name works like clicking its switch.
- A new elixir in your bags shows on the open Buffs tab.

## 1.9.2

- The shared look, updated with BattleText Forever: slider names in the options are white like the other settings.

## 1.9.1

- **Hiding a reminder is now Shift + right-click.** In 1.9.0 a plain right-click hid it, so right-clicking your water or a potion to use it (as you would in your bags) hid it for 10 minutes instead. A plain right-click now casts or uses, like a left-click. `/topoff unhide` still brings hidden ones back.

## 1.9.0

- **Right-click a reminder to hide it** for 10 minutes, or until you change zone. Handy for a buff you don't want right now. `/topoff unhide` brings it back.
- **Party buffs and blessings also show when they're running out** on someone, not only when they're gone. The icon names who and how long is left, and gets the orange, then red, border. Turn it off with "Also when it's running out on someone" on the Buffs tab.
- **Group versions**: when 3 or more in your party (you included) need your buff and you carry the reagent, the click casts Prayer of Fortitude, Prayer of Spirit, Prayer of Shadow Protection, Arcane Brilliance or Gift of the Wild on your party. Turn it off on the Buffs tab.
- **Take what you're short on from the bank**: beside the bank window, a list of reagents, food, potions and your own items below their Min that are in your bank. One click moves enough stacks to your bags. Turn it off on the Supplies tab.
- **Combat bar**: your mana gem is on it now, and any of your own items you mark "Combat" on the Supplies tab.
- **Paladin aura for your role**: until you pick one, the reminder casts Devotion Aura for tanks, Concentration Aura for healers and Retribution Aura for Retribution.
- **Other game languages**: on a game in another language, spell, buff and reagent names come from the game, so those checks work. Food, water and potions are still only recognised in English.
- Weapon enhancements, your pet and your bags update within a moment, like buffs.

## 1.8.2

- **Buffs update right away.** When a buff on you, your pet or your party comes or goes (class buffs, party buffs and blessings, elixirs, Well Fed, Well-Rested, Soulstone), the icons update within a moment. Before, a buff on a party member took up to 5 seconds to show, and your own up to a second. In combat the icons still wait until the fight ends.

## 1.8.1

Fixes for things that never worked on WoW: Forever, because the game doesn't have the older functions they used.

- **Pet is happy** works: Hunters get the reminder when their pet is content or unhappy.
- **Stat food follows your talents**: a Shadow Priest gets spell power food, a Holy Priest healing food, an Enhancement Shaman Strength food and so on. Before, only a group role you'd picked counted, and otherwise your class's default.
- **Party buffs and blessings click someone in range.** The click goes to the first one missing it who's close enough. Before, it could pick someone too far away, and the spell failed with "Out of range". With nobody in range, its tooltip says so.
- The vendor panel shows prices and the repair cost with coin icons instead of "1g 2s 3c".

## 1.8.0

- **Food, water, bandage and potion rows follow your bags.** Each row is now "the best of its kind you're carrying" and says so: **Best food in your bags: Wild Hog Shank**. Sell your old food and buy another and the row changes with it, where before it kept the old item's name unless the new one restored more. With none left it reads **No food in your bags (last: Wild Hog Shank)**. Your Min stays with the row.
- **Items that are just as good count together.** Foods of one tier restore the same under different names. If you carry 10 Wild Hog Shank and 6 of another food that restores as much, the row counts 16, and it stays on the one it was on.
- **Restock buys the best a vendor sells.** For those rows, the Restock button now picks the best food, water, bandage or potion the vendor has that you can use (it reads the item's required level), as long as it's at least as good as what you carry. If the vendor has yours, yours is bought. If it only has one just as good under another name, that one makes up what you're short. A better one is bought up to your Min. The cost is still shown first, and nothing is bought until you click.
- Fixed: items that restore 1,000 or more weren't recognised, because the game writes the number with a comma. Sweet Nectar wasn't seen as water, for one.
- The Supplies tab redraws when your bags change while it's open.

## 1.7.0

- **Well-Rested**, the experience bonus from the Cozy Sleeping Bag, is tracked. If the bag is in your bags, an icon shows when the buff is missing, below 3 stacks (the icon reads 1/3 or 2/3) or running out. Click it to unfurl the bag. Nothing shows without the bag or at the level cap. Turn it off with **Well-Rested** on the Buffs tab (the switch is only there while you carry the bag).

## 1.6.2

- **Tidier logo**: the arrow in the drop is bolder and centred. It's the same everywhere the logo shows: the header above the icons, the settings window, chat lines, the minimap button and the AddOns list.
- The logo file was saved upside down, so in game the drop could show pointing down. It's the right way up now.

## 1.6.1

- The options tab called "Pet & gear" is now "Gear & bags" on classes that have no pet checks (everyone but Hunters and Warlocks).

## 1.6.0

A new look, shared with TauntMaster Forever and Outfitter Forever.

- **New options window**, laid out like TauntMaster Forever's: tabs down the left, settings in cards. Buffs, Supplies, Pet & gear and Profiles are this character's checks; Display and General are shared by all your characters. Every setting is still there.
- Tick boxes are now on/off switches, and a choice of spells opens a list instead of stepping to the next one.
- The header above the icons, the frame around them and the vendor restock panel use the same dark and red colours. The header keeps the logo and name.
- Chat lines start with the logo and "ToppedOff Forever".
- A list you've scrolled down stays where it is when you add or remove an item.

## 1.5.14

Under the hood: a code review, with fixes and lighter work in groups. Nothing changes in how the addon looks or is used.

- Fixed: every time the options window was opened or a tab was clicked, a whole new set of checkboxes and buttons was made and the old set was kept, hidden, until the next `/reload`. The list now reuses them.
- Fixed: changing settings during a fight queued every change, and all of them were re-applied one after another when the fight ended. Each kind of change is now applied once.
- Fixed: the chat reminder on a ready check or on entering a dungeon could fail with an error when the game refused to show your buffs at that moment. It now uses the last check, like the icons do.
- Fixed: if the game hid your buffs from the first moment after logging in or a `/reload`, an error was reported. ToppedOff now waits until it can read them.
- Fixed: with two buffs that count for the same elixir or Well Fed check, one that never expires could be shown as "running out", depending on which the game listed first.
- `/topoff reset` in combat now says the position will reset when combat ends, instead of saying it already has.
- A damaged settings file (a setting of the wrong kind, or a broken entry in your own items or elixirs) no longer causes errors; the damaged part goes back to its default or is dropped.
- Lighter in groups: each member's buffs are read once per check instead of once for every party buff.

## 1.5.13

- Passive spells are no longer checked. On WoW: Forever, Omen of Clarity is passive (always on, nothing to cast), so the reminder to cast it is gone, and so is its row in the options. This applies to any class buff the game marks as passive.

## 1.5.12

- Fixed: right after logging in, food, water, bandages and potions could all show "none in bags yet" until a `/reload`. The game hadn't finished filling in what those items do, and ToppedOff took that as final. It now looks again until the game has caught up (within a few seconds).
- New: when you run out of your best food, water, bandage or potion, the next best one in your bags takes its place, in the reminders and on the combat bar, so there's always something to click. The better one is still what a vendor restocks, and it takes over again when you have some.

## 1.5.11

- Fixed: dragging the ToppedOff window in combat printed "WoW blocked ToppedOffForeverFrame:StopMovingOrSizing()" messages in chat. WoW doesn't allow the window to be moved in combat, so a drag in combat now does nothing and says so in chat. A drag that's still going when combat starts drops the window where it is and saves that spot.

## 1.5.10

- Fixed: gear with a "drinking" or "eating" effect on use (like Skum's Bucket) could be picked as your best water, food or potion, and then asked you to carry 20 of it. Anything you can equip is never tracked now, and gear that was already tracked is dropped. Your Min is kept.

## 1.5.9

- New: **combat bar**. While the reminders are hidden in combat, your healing potion, mana potion, Healthstone and bandage stay on screen in one row, in the same spot. Click to use them. Counts and the potion cooldown update during combat, and an item you run out of turns grey. On by default; turn it off with "Keep potions in combat" under "Hide in combat".

## 1.5.8

- Fixed: food, stat food, water, bandages and potions that the game hadn't finished loading (common right after logging in) were misread and never tracked, so Automatic stat food could show "none in bags" while you had some. ToppedOff now waits for the item to load and checks again.

## 1.5.7

- Fixed: a "GetAuraDataByIndex(): Auras cannot be accessed when secret" error. When the game hides buffs (for example in some instances), ToppedOff now keeps the last buffs it could read instead of erroring, and party buff checks wait until buffs are readable.
- If the game refuses some other read, the error is reported once instead of every few seconds.
- New: **Thorns** is now a party buff for Druids. See who's missing it and click to cast it on them.

## 1.5.6

- Fixed: "ToppedOffForever has been blocked from an action only available to the Blizzard UI" when opening the Game Menu (Escape). The options code re-assigned one of Blizzard's own tables, which made WoW distrust Blizzard's menu code.
- The bag space icon no longer opens your bags when clicked. Opening them from an addon could cause the same kind of blocked-action message later.
- If WoW ever blocks an action and blames ToppedOff, it now says which one in chat, to make reports easy.

## 1.5.5

- Fixed: picking a stat under "Stat food for" still tracked food with a different stat when you had none with your stat. Now only food with the stat you picked is tracked. Automatic still falls back to any stat food.

## 1.5.4

- Fixed: recipes (like "Recipe: Minor Discolored Healing Potion") could be picked as your best food, water or potion, because their tooltip shows the item they make. Recipes are never tracked now, and one that was already tracked is dropped. Your Min is kept.

## 1.5.3

- New: **Priest racial buffs**. Shadowguard (Troll) and Touch of Weakness (Undead) are tracked like your other buffs, and Fear Ward (Dwarf) is available but off by default. They only appear for Priests who have learned them.

## 1.5.2

- The divider between buffs and things to top off is bolder: a thicker gold line with dark edges that runs the full width of the frame, with a bit more space around it.
- Right-clicking the "ToppedOff" header now opens a menu with **Lock** and **Settings**, like TauntMaster Forever.

## 1.5.1

- Food, water, bandages, potions and your own items now show as a **quick-use bar** by default: dimmed when you're stocked, bright with a red count when you're low. Click one to use it. Turn it off with "Always show these, as a quick-use bar" on the Supplies tab. Existing characters keep their current setting.

## 1.5.0

- New: **one-click restock at vendors**. A list beside the vendor window shows everything you're short on (reagents, food, water, potions, your own items, ammo, pet food) that the vendor sells, with the cost. Untick anything you don't want, then click Restock. Multi-rank reagents buy the rank for your level (Holy or Sacred Candles, Wild Berries or Thornroot, Rebirth seeds). Nothing is bought until you click.
- New: **Repair all** button with the cost, at vendors who repair.
- New: **Mage conjures**. Conjured water and food below your Min, and a missing mana gem. Click to conjure your best rank. Conjured items and mana gems are no longer picked as your "best" food, water or mana potion.
- New: **Healthstones**. Warlocks are reminded to make one; everyone else is reminded in dungeons when a Warlock is in the group.
- New: **In raids, check the whole raid** for party buffs, blessings and Soulstone (off by default).
- New: **Profiles** tab. Turn on separate checks outside dungeons and raids for a lighter set while questing, and copy another character's settings.
- Arcane Intellect and Divine Spirit party checks skip Warriors and Rogues.
- Your stat food Min is kept when the stat food changes.

## 1.4.1

- New: **party blessings** for Paladins. Shows how many party members are missing their blessing, and a click blesses the next one in range. Choose the blessing for each class on the Buffs tab (Might for Warriors and Rogues, Wisdom for everyone else by default, or Kings, or none). A Greater Blessing or the same blessing from another Paladin counts.
- Stat food now recognizes **spell power** and **healing** foods, in case Forever adds them. Both are also in the "Stat food for" choices.
- Stat food now follows **your role**, not just your class. Priests, Shamans, Druids and Paladins get food for what they do, read from the talent tree with the most points (or your group role): healers get healing then mana regen, casters (Shadow, Elemental, Balance) get spell power then Intellect, Enhancement and Retribution get Strength, and tanks get Stamina. Mages and Warlocks get spell power then Intellect. The "Stat food for" button shows what was picked, like "Caster: Spell power".
- "Stat food for" is now a dropdown list: keep **Automatic**, or pick any stat yourself (for example Strength for a Protection Paladin). Your pick is saved per character.

## 1.4.0

- New: **party buffs**. See how many party members are missing your Fortitude, Arcane Intellect, Mark of the Wild or Divine Spirit, and click to buff the next one in range.
- New: **elixirs and flasks**. Tick the ones in your bags to be reminded when the buff is missing or running out. Click to drink. Dungeons and raids only by default.
- New: **pet reminders**. Hunters and Warlocks see when their pet isn't out or is dead (click to call, revive or summon; pick your demon). Hunters also see when their pet isn't happy: set a pet food and one click feeds it, with a reminder when the food runs low. Not shown while mounted or resting in town.
- New: **Soulstone** (Warlocks). Reminds you when nobody in the group has one. Click to put yours on the healer, or make one. Dungeons and raids only by default.
- New: **bag space**. Warns when you have fewer than 3 free bag slots. Click to open your bags.
- New: **poison charges** (Rogues). Warns when a poison drops below 10 charges.
- New: **Icons per row** setting (default 8). Long rows wrap instead of stretching the frame.
- The options window is reorganized into three tabs: **Buffs**, **Supplies**, and **Pet & gear**, with aligned Min columns and small X buttons to remove your own items.

## 1.3.0

- New: **Well Fed reminder**. Shows when your stat food buff is missing or running out (orange, then red, like other buffs). Click it to eat your stat food. Not shown while you're eating. On by default in dungeons and raids only; change it under "Stat food buff" in the options.
- New layout: **buffs on the top row** (class buffs, weapon enhancements, Well Fed) and **things to top off on the second row** (reagents, ammo, food, water, bandages, potions, repairs), with a gold divider between them. This replaces the side-by-side separator.

## 1.2.0

- New: **auto-tracked items**. ToppedOff picks the best food, water, bandage, healing potion and mana potion in your bags, plus the best stat food for your class, and reminds you when you're low (Min 20 for food, water and bandages, 10 for stat food, 5 for potions). Better items take over automatically as you level, and your Min is kept. An item stays tracked when you run out, so you know to restock.
- Stat food follows your class: Strength (Warrior), Agility (Rogue, Hunter), Intellect (Mage, Warlock), mana regen (Priest, Shaman), Stamina (Druid, Paladin). Change it with "Stat food for" in the options.
- Water and mana potions are only tracked for classes that use mana.
- Uncheck an auto-tracked item to stop tracking it. Items you've added yourself aren't shown twice.
- New: buffs and weapon enhancements that are running out get an orange border at your warning time, and a red border in the last 20% of it.

## 1.1.1

- The frame now stays pinned by its top-left corner. When a reminder goes away, the icons to its right slide left and the header stays where it is, instead of the whole frame shifting.
- Your own items (food, water, potions, bandages) now sit on the right, with a thin gold separator between them and your buffs and other reminders on the left.

## 1.1.0

- New: click one of your own items' icons to use it: food, drink, potions, and bandages (on yourself).
- New option: "Always show these, with counts" under Your own items. Your items stay on screen even when you have enough; the count is red when you're low and white when you're topped off. Topped-off items aren't listed as missing in chat reminders.

## 1.0.3

- New: the icons sit in a tidy frame with a "ToppedOff" header, in the logo's colors. It's always at least two icons wide and grows as more reminders show up. Drag the header to move it while unlocked; right-click it for options. Turn it off with "Show header and frame".

## 1.0.2

- Fixed: clicking a reminder icon (or pressing its keybinding) did nothing when "Cast action keybinds on key down" was turned on.
- Fixed: clicking a reminder icon did nothing while the reminders were unlocked. The drag box covered the icons.
- New: a "ToppedOff" header bar above the icons, in the logo's colors. Drag it to move the icons while unlocked; right-click it for options.
- Icons are a bit bigger by default (40 instead of 36), and their counts and timers are centered so they fit.
- Options window: the logo is no longer hidden behind the title bar, and crowded rows are tidied up.
- Author name is now severd8.

## 1.0.0 — Initial release

First public release of ToppedOff Forever for WoW: Forever.

- Reminder icons appear only when something needs topping off, and disappear when it's fixed
- Class buffs for every class: missing or about to run out. Click the icon to cast it on yourself
- Raid versions and other players' buffs count (e.g. Arcane Brilliance covers Arcane Intellect)
- Pick which spell to cast for Blessings, Auras, Aspects, Armors and Shaman weapon buffs
- Weapon enhancements: Shaman weapon buffs, Rogue poisons, and any oil or sharpening stone you choose. Click to apply
- Reagents and class items: Soul Shards, teleport runes, candles, symbols, Ankhs, totems, powders and more, with your own minimum counts
- Ammo count for Hunters
- Low durability warning
- Add any item of your own, like food, water or potions, with a minimum count
- Chat reminder on ready checks and when entering a dungeon or raid
- Keybindings to fix the first three reminders
- Options window, minimap button and /topoff commands
