-- Test scenarios for ToppedOff Forever. Run via tests/run.lua (see DEVNOTES.md).
-- Any Lua error aborts with a traceback.
local ADDON = "ToppedOffForever"
local ns = {}
local function load_file(path)
    local f = assert(io.open(path)) local src = f:read("*a") f:close()
    local chunk = assert(loadstring(src, "@" .. path))
    chunk(ADDON, ns)
end
-- Blizzard's global tables: the addon may add to them but must never assign the
-- global itself (even to the same table: that taints it, and WoW then blocks
-- Blizzard UI actions like the Escape menu and blames the addon). While the addon
-- loads, they're served through a guard that fails on any assignment.
local BLIZZARD_GLOBALS = { "StaticPopupDialogs", "UISpecialFrames", "SlashCmdList", "RAID_CLASS_COLORS", "SOUNDKIT" }
local guarded = {}
for _, n in ipairs(BLIZZARD_GLOBALS) do guarded[n] = rawget(_G, n); rawset(_G, n, nil) end
setmetatable(_G, {
    __index = function(_, k) return guarded[k] end,
    __newindex = function(t, k, v)
        if guarded[k] ~= nil then error("assigned Blizzard global " .. k .. " (taints the Blizzard UI)", 2) end
        rawset(t, k, v)
    end,
})
load_file(ADDON_DIR .. "/Theme.lua")
load_file(ADDON_DIR .. "/Core.lua")
load_file(ADDON_DIR .. "/Locale.lua")
load_file(ADDON_DIR .. "/Options.lua")
load_file(ADDON_DIR .. "/Vendor.lua")
load_file(ADDON_DIR .. "/Bank.lua")
setmetatable(_G, nil)
for n, v in pairs(guarded) do rawset(_G, n, v) end
local TO = ns.TO

local function fire(event, ...)
    for _, f in ipairs(ALL_FRAMES) do
        if f.__events and f.__events[event] and f.__scripts.OnEvent then f.__scripts.OnEvent(f, event, ...) end
    end
end
local function tick() for _, fn in ipairs(TICKERS) do fn() end end
local function step(name) print("STEP " .. name) end
local function assertEq(a, b, msg) if a ~= b then error(("ASSERT %s: got %s expected %s"):format(msg, tostring(a), tostring(b)), 2) end end
local function ids()
    local t = {}
    for _, r in ipairs(TO.reminders) do t[r.id] = r end
    return t
end
local function refresh() TO:RequestUpdate() tick() end
local function lastLog(pattern)
    for i = #LOG, 1, -1 do if LOG[i]:find(pattern) then return LOG[i] end end
end

---------------------------------------------------------------------------
step("load + login (mage)")
ToppedOffForeverDB = { iconSize = 36 }   -- settings from 1.0.0
LEARN("Arcane Intellect", "Frost Armor", "Ice Armor", "Teleport: Stormwind", "Slow Fall")
FUTURE = { "Mage Armor", "Arcane Brilliance" }     -- visible in the spellbook but not learned
fire("ADDON_LOADED", ADDON)
fire("PLAYER_LOGIN")
assert(TO.built, "frames not built")
assertEq(TO.char.customAlways, true, "quick-use bar on by default")
TO.char.customAlways = false   -- most scenarios below test the "only when low" behavior
assertEq(TO.db.iconSize, 40, "old default icon size upgraded")
assertEq(TO.db.iconAlign, "left", "icons line up on the left by default, so nothing moves for anyone")
assert(lastLog("ToppedOff Forever|r loaded"), "login message")
fire("PLAYER_ENTERING_WORLD")
tick()

step("missing buffs")
local r = ids()
assert(r["buff:intellect"], "Arcane Intellect missing")
assert(r["buff:armor"], "armor missing")
assertEq(r["buff:armor"].action.spell, "Ice Armor", "prefers Ice Armor over Frost Armor")
assertEq(TO:Knows("Mage Armor"), false, "future spells don't count as learned")
local b1 = TO.buttons[1]
assertEq(b1.__shown, true, "first icon shown")
assertEq(b1.__attrs.type, "spell", "icon casts a spell")
assertEq(b1.__attrs.unit, "player", "cast on yourself")
assertEq(TO.bar.__shown, true, "bar shown with reminders")

step("reagents")
assert(r["reagent:teleport"], "teleport runes low")
assertEq(r["reagent:teleport"].text, "0/2", "rune count text")
assert(r["reagent:feather"], "light feathers (Slow Fall known)")
assertEq(r["reagent:portal"], nil, "no portal check without Portal spells")
assertEq(r["reagent:powder"], nil, "no powder check: Arcane Brilliance not learned")
assertEq(r["buff:intellect"].action.spell, "Arcane Intellect", "intellect spell")
assertEq(b1.__attrs.macrotext, nil, "spell icon has no macro")

step("buffs present, reagents stocked")
STATE.buffs = { ["Arcane Brilliance"] = 1800, ["Ice Armor"] = 0 }   -- raid version counts
STATE.bags = { { id = 1, name = "Rune of Teleportation", count = 5 }, { id = 2, name = "Light Feather", count = 3 },
    { id = 3, name = "Light Feather", count = 4 } }
refresh()
r = ids()
assertEq(r["buff:intellect"], nil, "Arcane Brilliance satisfies Arcane Intellect")
assertEq(r["buff:armor"], nil, "permanent armor is fine")
assertEq(r["reagent:feather"], nil, "stacks add up (7 feathers)")
assertEq(#TO.reminders, 0, "nothing to remind")
assertEq(TO.bar.__shown, false, "bar hidden with no reminders")

step("buff running out")
STATE.buffs["Arcane Brilliance"] = 90
refresh()
r = ids()
assert(r["buff:intellect"], "expiring buff warned")
assertEq(r["buff:intellect"].text, "2m", "time left shown")
STATE.buffs["Arcane Brilliance"] = 1800

step("preferred spell + disabling a check")
TO.char.prefs.armor = "Frost Armor"
STATE.buffs["Ice Armor"] = nil
refresh()
assertEq(ids()["buff:armor"].action.spell, "Frost Armor", "chosen spell used")
TO:SetEnabled("buff:armor", false)
tick()
assertEq(ids()["buff:armor"], nil, "disabled check skipped")
TO:SetEnabled("buff:armor", true)
STATE.buffs["Ice Armor"] = 0

step("combat lockdown")
STATE.buffs["Arcane Brilliance"] = nil
COMBAT = true
BLOCKED = {}
fire("UNIT_AURA", "player")
tick()
fire("BAG_UPDATE_DELAYED")
TO:ApplySettings()
SlashCmdList.TOPPEDOFFFOREVER("reset")
assertEq(#BLOCKED, 0, "protected frame touched in combat: " .. table.concat(BLOCKED, ", "))
assertEq(TO.dirty, true, "update waits for combat to end")
COMBAT = false
fire("PLAYER_REGEN_ENABLED")
tick()
assert(ids()["buff:intellect"], "updated after combat")

step("visibility driver")
assertEq(TO.main.__driver, "[combat] hide; show", "hide in combat by default")
TO.db.hideInCombat = false TO:ApplySettings()
assertEq(TO.main.__driver, "show", "always show")
SlashCmdList.TOPPEDOFFFOREVER("hide")
assertEq(TO.main.__driver, "hide", "hidden")
SlashCmdList.TOPPEDOFFFOREVER("show")
TO.db.hideInCombat = true TO:ApplySettings()

step("only in instances")
TO.db.onlyInInstance = true TO:ApplySettings()
assertEq(TO.bar.__shown, false, "hidden outside instances")
STATE.instance = true
refresh()
assertEq(TO.bar.__shown, true, "shown in instance")
TO.db.onlyInInstance = false TO:ApplySettings()

step("chat reminders")
AFTER = {}
STATE.instance = false
fire("PLAYER_ENTERING_WORLD")
STATE.instance = true
fire("PLAYER_ENTERING_WORLD")
assertEq(#AFTER, 1, "instance reminder scheduled")
AFTER[1]()
assert(lastLog("Entering instance.-Arcane Intellect"), "instance reminder lists missing buff")
fire("READY_CHECK")
assert(lastLog("Ready check.-Arcane Intellect"), "ready check reminder")
TO.db.sound = true
fire("READY_CHECK")
assert(lastLog("^SOUND"), "reminder sound")
TO.db.sound = false
STATE.instance = false

step("custom items")
SlashCmdList.TOPPEDOFFFOREVER("add 20 Conjured Water")
assertEq(#TO.char.custom, 1, "custom item added")
STATE.bags[4] = { id = 4, name = "Conjured Water", count = 5 }
refresh()
assertEq(ids()["custom:conjured water"].text, "5/20", "custom count")
SlashCmdList.TOPPEDOFFFOREVER("add 3 conjured water")
assertEq(#TO.char.custom, 1, "re-adding updates instead of duplicating")
refresh()
assertEq(ids()["custom:conjured water"], nil, "5 >= 3")
-- Always show, even when stocked; click uses the item
TO.char.customAlways = true; refresh()
local w = ids()["custom:conjured water"]
assertEq(w and w.text, "5/3", "stocked item shown with count")
assertEq(w.stocked, true, "marked as topped off")
for _, b in ipairs(TO.buttons) do
    if b.reminder == w then assertEq(b.icon.__alpha, TO.STOCKED_ALPHA, "stocked item dimmed") end
end
local wb
for _, b in ipairs(TO.buttons) do if b.reminder == w then wb = b end end
assertEq(wb.__attrs.type, "item", "click uses the item")
assertEq(wb.__attrs.item, "item:4", "uses it by item ID")
assertEq(wb.__attrs.unit, "player", "on yourself (bandages)")
-- Buffs on the top row, things to top off on the second row, divider between
do
    local lastTop, firstBottom
    for i, b in ipairs(TO.buttons) do
        if b.__shown ~= false and b.reminder then
            if TO:IsBuffReminder(b.reminder) then lastTop = i else firstBottom = firstBottom or i end
        end
    end
    assert(lastTop, "scenario has a buff reminder too")
    assert(firstBottom and firstBottom > lastTop, "top-off items come after buffs")
    assertEq(TO.divider.__shown, true, "divider shown between rows")
end
local mark = #LOG; TO:Remind("Ready check")
for i = mark + 1, #LOG do assert(not LOG[i]:find("Conjured Water"), "topped-off items aren't reported as missing") end
TO.char.customAlways = false; refresh()
assertEq(ids()["custom:conjured water"], nil, "hidden again when stocked")
SlashCmdList.TOPPEDOFFFOREVER("add 20 Conjured Water"); refresh()
local lb
for _, b in ipairs(TO.buttons) do if b.reminder and b.reminder.id == "custom:conjured water" then lb = b end end
assertEq(lb.__attrs.item, "item:4", "low item is clickable too")
SlashCmdList.TOPPEDOFFFOREVER("remove Conjured Water")
assertEq(#TO.char.custom, 0, "custom item removed")
SlashCmdList.TOPPEDOFFFOREVER("add banana")
assert(lastLog("usage"), "bad add shows usage")

step("durability")
STATE.durability = { [1] = 80, [5] = 10 }
refresh()
assertEq(ids().durability.text, "10%", "lowest durability")
STATE.durability = { [1] = 80 }
refresh()
assertEq(ids().durability, nil, "fine durability")

step("weapon: item (rogue-style)")
STATE.class = "ROGUE"
SPELLBOOK, FUTURE = {}, {}
LEARN("Vanish")
fire("SPELLS_CHANGED")
STATE.mh, STATE.oh = 900, 900
STATE.bags = { { id = 10, name = "Instant Poison", count = 5 }, { id = 12, name = "Instant Poison III", count = 5 },
    { id = 20, name = "Flash Powder", count = 1 } }
refresh()
r = ids()
assert(r["weapon:mh"] and r["weapon:oh"], "both weapons need poison")
assertEq(r["weapon:mh"].action.item, "Instant Poison III", "best rank picked")
local wb
for _, b in ipairs(TO.buttons) do if b.reminder and b.reminder.id == "weapon:oh" then wb = b end end
assertEq(wb.__attrs.type, "macro", "weapon uses a macro")
assertEq(wb.__attrs.macrotext, "/use Instant Poison III\n/use 17", "poison on off hand")
assertEq(r["reagent:flash"].text, "1/5", "flash powder low")
STATE.enchant = { mh = 30 * 60 * 1000, oh = 60 * 1000 }
STATE.charges = { mh = 80, oh = 80 }   -- poisons have charges
refresh()
r = ids()
assertEq(r["weapon:mh"], nil, "fresh poison fine")
assertEq(r["weapon:oh"].text, "1m", "expiring poison")
-- Poison charges
STATE.charges = { mh = 6, oh = 30 }
refresh()
r = ids()
assertEq(r["weapon:mh"] and r["weapon:mh"].text, "6c", "low poison charges")
assertEq(r["weapon:mh"].urgentNow, true, "low charges get the red border")
TO.char.mins.charges = 5; refresh()
assertEq(ids()["weapon:mh"], nil, "above your charge minimum")
TO.char.mins.charges = nil; STATE.charges = nil
STATE.bags = {}
STATE.enchant = {}
refresh()
r = ids()
assertEq(r["weapon:mh"].noItem, "Instant Poison", "no poison in bags")
assertEq(r["weapon:mh"].action, nil, "nothing to click without the item")
-- A new Rogue (below 20) can't use poisons yet: no poison reminder
STATE.level = 5
refresh()
r = ids()
assertEq(r["weapon:mh"], nil, "no poison reminder below level 20")
assertEq(r["weapon:oh"], nil, "no off-hand poison reminder below level 20")
STATE.bags = { { id = 10, name = "Instant Poison", count = 5 } }
refresh()
assertEq(ids()["weapon:mh"], nil, "a poison in your bags isn't suggested below level 20 either")
STATE.weaponTypes = { [900] = 15 }   -- daggers
STATE.bags = { { id = 10, name = "Instant Poison", count = 5 }, { id = 2862, name = "Rough Sharpening Stone", count = 2 } }
refresh()
assertEq(ids()["weapon:mh"] and ids()["weapon:mh"].action.item, "Rough Sharpening Stone",
    "a low-level Rogue gets the sharpening stone instead")
STATE.level = 20
refresh()
assertEq(ids()["weapon:mh"].action.item, "Instant Poison", "at 20 the poison is back")
STATE.level, STATE.weaponTypes, STATE.bags = nil, nil, {}
refresh()

step("weapon: a poison and a stone on one weapon (Rogue)")
-- Forever stacks a poison and a sharpening stone on one weapon. The game lists both
-- (C_Item.GetWeaponEnchantInfo); the poison is the one with charges.
STATE.class = "ROGUE"; STATE.level = 60; STATE.mh, STATE.oh = 900, 900
STATE.weaponTypes = { [900] = 15 }   -- daggers
STATE.bags = { { id = 12, name = "Instant Poison III", count = 5 },
    { id = 12404, name = "Dense Sharpening Stone", count = 4 } }
TO.char.checks = {}; TO.char.mins = {}
TO.char.weapon = { mh = "Instant Poison, Dense Sharpening Stone", oh = "Instant Poison" }
local wants = TO:WeaponWants(TO.char.weapon.mh)
assertEq(#wants, 2, "two items for the main hand")
assertEq(wants[2].name, "Dense Sharpening Stone", "the stone, trimmed")
STATE.enchants = { mh = {}, oh = {} }; refresh()
r = ids()
assert(r["weapon:mh"] and r["weapon:mh:2"], "nothing on: an icon for the poison and one for the stone")
assertEq(r["weapon:mh"].label, "Main hand: Instant Poison III", "the first is the poison")
assertEq(r["weapon:mh"].icon, "item:Instant Poison III", "with the poison's icon")
assertEq(r["weapon:mh"].action.item, "Instant Poison III", "and click")
assertEq(r["weapon:mh:2"].label, "Main hand: Dense Sharpening Stone", "the second is the stone")
assertEq(r["weapon:mh:2"].icon, "item:Dense Sharpening Stone", "with the stone's icon")
assertEq(r["weapon:mh:2"].action.item, "Dense Sharpening Stone", "and click")
assertEq(r["weapon:mh:2"].action.slot, 16, "on the main hand")
assert(r["weapon:mh:2"].detail:find("No stone or oil on it", 1, true), "its tooltip says what's missing")
local stoneBtn
for _, b in ipairs(TO.buttons) do if b.reminder and b.reminder.id == "weapon:mh:2" then stoneBtn = b end end
assertEq(stoneBtn and stoneBtn.__attrs.macrotext, "/use Dense Sharpening Stone\n/use 16", "its click puts the stone on the main hand")
assert(r["weapon:oh:2"], "just a poison on the off hand: the stone in your bags gets an icon too")
-- Poison on (it has charges): only the stone is missing
STATE.enchants = { mh = { { 1800000, 80 } }, oh = {} }; refresh()
r = ids()
assertEq(r["weapon:mh"], nil, "the poison is on")
assert(r["weapon:mh:2"], "the stone still isn't")
-- Stone on (no charges): only the poison is missing
STATE.enchants = { mh = { { 1800000, 0 } }, oh = {} }; refresh()
r = ids()
assert(r["weapon:mh"], "the poison isn't on")
assertEq(r["weapon:mh:2"], nil, "the stone is")
-- Both on; the stone running out
STATE.enchants = { mh = { { 1800000, 80 }, { 60 * 1000, 0 } }, oh = { { 1800000, 80 } } }; refresh()
r = ids()
assertEq(r["weapon:mh"], nil, "both on: the poison is fine")
assertEq(r["weapon:mh:2"] and r["weapon:mh:2"].text, "1m", "the stone running out shows its time")
assertEq(r["weapon:mh:2"].expires, 60, "and gets the warning border")
assertEq(r["weapon:oh"], nil, "the off hand's poison is fine")
-- Low charges count only for the poison
STATE.enchants = { mh = { { 1800000, 0 }, { 1800000, 6 } }, oh = { { 1800000, 80 } } }; refresh()
r = ids()
assertEq(r["weapon:mh"] and r["weapon:mh"].text, "6c", "the poison low on charges")
assertEq(r["weapon:mh:2"], nil, "the stone is fine")
-- Just a poison set: a stone on the weapon doesn't count as the poison (issue #14)
TO.char.weapon.mh = "Instant Poison"
STATE.enchants = { mh = { { 1800000, 0 } }, oh = { { 1800000, 80 } } }; refresh()
assert(ids()["weapon:mh"], "a Rogue's poison: a stone on the weapon isn't the poison")
assertEq(ids()["weapon:mh:2"], nil, "and the stone is on")
-- Two that can't go together: only the first is used
assertEq(#TO:WeaponWants("Instant Poison, Deadly Poison"), 1, "two poisons: just the first")
assertEq(#TO:WeaponWants("Dense Sharpening Stone, Brilliant Wizard Oil"), 1, "a stone and an oil: just the first")
assertEq(#TO:WeaponWants("Instant Poison, Dense Sharpening Stone, Deadly Poison"), 1, "three: just the first")
assertEq(TO:WeaponWants(" , ")[1].name, "", "only commas: nothing set")
-- Below level 20 the poison is left out and the stone stays
STATE.level = 15; TO.char.weapon.mh = "Instant Poison, Dense Sharpening Stone"
STATE.enchants = { mh = {}, oh = {} }; refresh()
r = ids()
assertEq(r["weapon:mh"] and r["weapon:mh"].action.item, "Dense Sharpening Stone", "below 20: just the stone")
assertEq(r["weapon:mh:2"], nil, "and no second icon")
STATE.level = 60
-- Permanent enchants (Crusader) aren't weapon buffs
STATE.enchants = { mh = { { 0, 0, 1 } }, oh = {} }; refresh()
assert(ids()["weapon:mh"] and ids()["weapon:mh:2"], "a permanent enchant doesn't count")
-- Hidden by the game: nothing is guessed
STATE.enchantsSecret = true; refresh()
assertEq(ids()["weapon:mh"], nil, "hidden: no reminder")
STATE.enchantsSecret = nil
-- Without the new function: the old one (one per weapon)
local newApi = C_Item.GetWeaponEnchantInfo
C_Item.GetWeaponEnchantInfo = nil
STATE.enchants = nil; STATE.enchant = { mh = 1800000 }; STATE.charges = { mh = 80 }; refresh()
r = ids()
assertEq(r["weapon:mh"], nil, "old function: the poison is seen")
assert(r["weapon:mh:2"], "and the stone missing")
C_Item.GetWeaponEnchantInfo = newApi
-- /topoff check lists both
SlashCmdList.TOPPEDOFFFOREVER("check")
assert(lastLog("Main hand: Dense Sharpening Stone"), "/topoff check names the stone")
STATE.enchant, STATE.charges, STATE.weaponTypes = {}, nil, nil
TO.char.weapon = {}; STATE.bags = {}; refresh()

step("weapon: shield in off hand is skipped")
STATE.oh = 901
refresh()
assertEq(ids()["weapon:oh"], nil, "shield skipped")

step("weapon: spell (shaman)")
STATE.class = "SHAMAN"
SPELLBOOK = {}
LEARN("Rockbiter Weapon", "Flametongue Weapon", "Lightning Shield", "Reincarnation")
fire("SPELLS_CHANGED")
refresh()
r = ids()
assertEq(r["weapon:mh"].action.spell, "Flametongue Weapon", "best weapon spell known")
assert(r["buff:shield"], "Lightning Shield")
assertEq(r["reagent:ankh"].text, "0/1", "ankh")
TO.char.weapon.spell = "Rockbiter Weapon"
refresh()
assertEq(ids()["weapon:mh"].action.spell, "Rockbiter Weapon", "chosen weapon spell")

step("warrior: no weapon item set")
STATE.class = "WARRIOR"
SPELLBOOK = {}
LEARN("Battle Shout")
fire("SPELLS_CHANGED")
STATE.oh = 900
refresh()
r = ids()
assertEq(r["weapon:mh"], nil, "no item set = no weapon reminder")
assertEq(r["buff:shout"], nil, "Battle Shout is off by default")
TO.char.weapon.mh = "Sharpening Stone"
refresh()
assert(ids()["weapon:mh"], "item set = weapon reminder")
-- Nothing set: a stone or oil in your bags is used, the right one for the weapon
TO.char.weapon.mh = nil
STATE.weaponTypes = { [902] = 7, [903] = 4 }   -- a sword, a mace
STATE.mh, STATE.oh = 902, nil
local savedBags = STATE.bags
STATE.bags = { { id = 3239, name = "Rough Weightstone", count = 5 }, { id = 2862, name = "Rough Sharpening Stone", count = 5 },
    { id = 12404, name = "Dense Sharpening Stone", count = 2 } }
refresh()
local wm = ids()["weapon:mh"]
assertEq(wm and wm.action.item, "Dense Sharpening Stone", "sword, nothing set: the best sharpening stone in your bags")
assertEq(wm.label, "Main hand: Dense Sharpening Stone", "named on the icon")
STATE.mh = 903; refresh()
assertEq(ids()["weapon:mh"].action.item, "Rough Weightstone", "a mace gets the weightstone")
STATE.enchant.mh = 1800000; refresh()
assertEq(ids()["weapon:mh"], nil, "enhanced: nothing to do")
STATE.enchant.mh = nil
STATE.bags = { { id = 3239, name = "Rough Weightstone", count = 5 } }; STATE.mh = 902; refresh()
assertEq(ids()["weapon:mh"], nil, "only a weightstone for a sword: no reminder")
STATE.bags = {}; refresh()
assertEq(ids()["weapon:mh"], nil, "nothing in your bags: no reminder")
STATE.bags = { { id = 20748, name = "Brilliant Mana Oil", count = 1 }, { id = 12404, name = "Dense Sharpening Stone", count = 1 } }; refresh()
assertEq(ids()["weapon:mh"].action.item, "Dense Sharpening Stone", "a Warrior reaches for the stone first")
STATE.class = "MAGE"; refresh()
assertEq(ids()["weapon:mh"].action.item, "Brilliant Mana Oil", "a caster for the oil")
STATE.class = "PALADIN"; STATE.talents = { { "Holy", 0 }, { "Protection", 5 }, { "Retribution", 31 } }; refresh()
assertEq(ids()["weapon:mh"].action.item, "Dense Sharpening Stone", "a Retribution Paladin for the stone")
STATE.talents = { { "Holy", 31 }, { "Protection", 0 }, { "Retribution", 5 } }; refresh()
assertEq(ids()["weapon:mh"].action.item, "Brilliant Mana Oil", "a Holy Paladin for the oil")
STATE.talents = nil; refresh()
assertEq(ids()["weapon:mh"].action.item, "Brilliant Mana Oil", "no spec: the class default (oil)")
STATE.class = "WARRIOR"
STATE.bags, STATE.mh, STATE.weaponTypes = savedBags, nil, nil

step("ammo (hunter)")
STATE.class = "HUNTER"
SPELLBOOK = {}
LEARN("Aspect of the Hawk")
fire("SPELLS_CHANGED")
STATE.ammo, STATE.ammoCount = 700, 150
refresh()
assertEq(ids().ammo.text, "150", "low ammo")
STATE.ammoCount = 1000
refresh()
assertEq(ids().ammo, nil, "enough ammo")

step("secret values")
SECRET_MODE = true
refresh()
STATE.durability = { [1] = 10 }
refresh()
TO:Check()
fire("READY_CHECK")
SECRET_MODE = false
refresh()

step("slash commands")
-- A tab asked for before the options window has ever been opened is the one it opens on
assertEq(TO.config, nil, "(the window isn't built until it's first opened)")
TO:ShowOptionsTab("supplies")
SlashCmdList.TOPPEDOFFFOREVER("")
assertEq(TO.optionsTab, "supplies", "the window opens on the tab that was asked for")
assertEq(TO.config.pages.supplies:IsVisible(), true, "(and shows it)")
SlashCmdList.TOPPEDOFFFOREVER("")
assertEq(TO.config:IsShown(), false, "/topoff again closes it")
for _, cmd in ipairs({ "", "", "lock", "unlock", "check", "toggle", "toggle", "help", "reset" }) do
    SlashCmdList.TOPPEDOFFFOREVER(cmd)
end
assertEq(TO.char.locked, false, "unlocked")
assertEq(TO.box.__shown, true, "frame shown when unlocked")
assertEq(TO.header.__point, "TOPRIGHT", "header runs along the top of the frame")
assertEq(TO.box.__frameLevel, 1, "frame sits behind the icons")
SlashCmdList.TOPPEDOFFFOREVER("lock")
TO.shownCount = 0 TO:UpdateHeader()
assertEq(TO.box.__shown, false, "frame hidden when locked with no reminders")
TO.shownCount = 2 TO:UpdateHeader()
assertEq(TO.box.__shown, true, "frame shown with reminders")
TO.db.showHeader = false TO:UpdateHeader()
assertEq(TO.box.__shown, false, "frame can be turned off")
TO.db.showHeader = true

step("options window")
TO:OpenConfig()
assert(TO.config.__shown, "options open")
for _, class in ipairs({ "MAGE", "PRIEST", "DRUID", "WARLOCK", "PALADIN", "HUNTER", "WARRIOR", "SHAMAN", "ROGUE" }) do
    STATE.class = class
    TO:AddCustom("Healing Potion", 3)
    for _, t in ipairs(TO.OPTION_TABS) do TO:ShowOptionsTab(t.key) end
    -- The third tab is "Pet & gear" only for the classes with pet checks
    local pets = class == "HUNTER" or class == "WARLOCK"
    local name = pets and "Pet & gear" or "Gear & bags"
    assertEq(TO.config.tabButtons.more:GetText(), name, class .. ": the third tab's name")
    assertEq(TO.config.pages.more.title:GetText(), name, class .. ": and its page's title")
    assertEq(TO.config.tabButtons.more.icon.__texture,
        "Interface\\Icons\\" .. (pets and "Ability_Hunter_BeastCall" or "Trade_BlackSmithing"), class .. ": and its icon")
    local petCard, note = false, nil
    for _, f in ipairs(ALL_FRAMES) do
        if f.__kind == "FontString" and f:IsVisible() then
            local text = f:GetText() or ""
            if text:find("^Turn this on to have a lighter set of checks") then note = text end
        end
    end
    assert(note and note:find("Supplies and " .. name .. " tabs", 1, true), class .. ": the Profiles note names the tab the same way")
    TO:ShowOptionsTab("more")
    for _, f in ipairs(ALL_FRAMES) do
        if f.__kind == "FontString" and f:IsVisible() and f:GetText() == "PET" then petCard = true end
    end
    assertEq(petCard, pets, class .. ": a Pet card only when there are pet checks")
    TO:ShowOptionsTab("profiles")
end
assertEq(TO.optionsTab, "profiles", "last tab shown")
-- On every tab: flip every switch, pick from every choice box, press every button,
-- and commit every text box (the window's own X, Close and tab buttons aside)
for _, tab in ipairs({ "buffs", "supplies", "more", "profiles", "display", "general" }) do
    TO:ShowOptionsTab(tab)
    assertEq(TO.config.pages[tab]:IsVisible(), true, tab .. " tab shown")
    local function inWindow(f)
        while f do if f == TO.config then return true end f = f.__parent end
        return false
    end
    local visible = {}
    for _, f in ipairs(ALL_FRAMES) do
        if f:IsVisible() and inWindow(f) and f.__parent ~= TO.config.header and f.__parent ~= TO.config.footer
            and not f.selBg then
            visible[#visible + 1] = f
        end
    end
    for _, f in ipairs(visible) do
        if f.__kind == "EditBox" and f.__scripts.OnEnterPressed then
            f.__text = f.__text ~= "" and f.__text or "7"
            f.__scripts.OnEnterPressed(f)
        elseif f.__kind == "Button" and f.__scripts.OnClick and TO.config:IsVisible() then
            f.__scripts.OnClick(f)
        end
    end
    assertEq(TO.config:IsVisible(), true, "the window stays open")
end
tick()
TO:OpenConfig()
assertEq(TO.config.__shown, false, "options toggle closed")
-- The walk above flipped settings; put the defaults back for later steps
TO.char.wellFedWhere, TO.char.elixirWhere, TO.char.soulstoneWhere = "instance", "instance", "instance"
TO.char.customAlways, TO.char.splitProfiles, TO.char.wholeRaid = false, false, false
TO.char.restockAtVendor, TO.char.repairAtVendor = true, true
TO.char.checksOutside = {}
TO.db.hideWhenTopped = false

step("minimap button")
local mm = TO.minimapButton
mm.__scripts.OnClick(mm, "LeftButton")
mm.__scripts.OnClick(mm, "RightButton")
mm.__scripts.OnEnter(mm)
TO.db.minimap = false TO:ApplySettings()
assertEq(mm.__shown, false, "minimap button hidden")

assert(TO.config.logo.__texture:find("Media\\Icon"), "options window shows the logo")
assertEq(TO.config.title:GetText(), "ToppedOff Forever", "and the addon's name")
assertEq(TO.header.text:GetText(), "ToppedOff", "the header bar shows the short name")
assert(TO.header.logo.__texture:find("Media\\Icon"), "header shows the logo")
-- The logo file itself: what the game can load (an uncompressed 32-bit TGA, 64x64), and the
-- right way up. A TGA's rows run bottom to top, so the drop's point (the top of the picture)
-- is in the last rows of the file and its round end in the first.
do
    local f = assert(io.open(ADDON_DIR .. "/Media/Icon.tga", "rb"), "the logo file")
    local data = f:read("*a") f:close()
    assertEq(data:byte(3), 2, "uncompressed true-color TGA")
    assertEq(data:byte(13) + data:byte(14) * 256, 64, "64 wide")
    assertEq(data:byte(15) + data:byte(16) * 256, 64, "64 tall")
    assertEq(data:byte(17), 32, "32-bit, with transparency")
    assertEq(math.floor(data:byte(18) / 32) % 2, 0, "rows stored bottom to top")
    local function blueInRow(row)   -- how much of a stored row is the drop's blue
        local n = 0
        for col = 0, 63 do
            local at = 18 + (row * 64 + col) * 4
            local b, _, r, a = data:byte(at + 1, at + 4)
            if a > 200 and b > 150 and r < 120 then n = n + 1 end
        end
        return n
    end
    local low, high = 0, 0
    for row = 16, 28 do low = low + blueInRow(row) end    -- lower half of the picture
    for row = 36, 48 do high = high + blueInRow(row) end  -- upper half
    assert(low > high * 1.5, "the drop is the right way up: wide below, pointed above (" .. low .. " vs " .. high .. ")")
end
SlashCmdList.TOPPEDOFFFOREVER("lock")
assertEq(LOG[#LOG], "|TInterface\\AddOns\\ToppedOffForever\\Media\\Icon:0|t |cffe8a040ToppedOff Forever|r: locked.",
    "chat lines start with the logo and the addon's name")

step("frame width")
TO.char.locked, TO.db.onlyInInstance = false, false
TO:Layout({ { id = "a", label = "A" } })
assertEq(TO.main.__size[1], 84, "one reminder: still two icons wide")
TO:Layout({ { id = "a", label = "A" }, { id = "b", label = "B" }, { id = "c", label = "C" } })
assertEq(TO.main.__size[1], 128, "three reminders: frame grows")
TO:Layout({})
assertEq(TO.main.__size[1], 84, "no reminders: two icons wide")

step("tooltips")
TO.db.shown = true TO:ApplySettings()
for _, b in ipairs(TO.buttons) do if b.reminder then b.__scripts.OnEnter(b) end end

step("frame pinned by its top-left corner")
TO.main.__left, TO.main.__top = 300, 500
TO.char.point = { "CENTER", "CENTER", 0, -150 }
TO:RestorePosition()
assertEq(TO.char.point[1], "TOPLEFT", "old center position converted")
assertEq(TO.char.point[3], 300, "left edge kept")
assertEq(TO.char.point[4], 500, "top edge kept")
assertEq(TO.main.__point, "TOPLEFT", "frame anchored top-left")
TO.main.__left = 320; TO:SavePosition()
assertEq(TO.char.point[3], 320, "drag saves the top-left corner")
step("auto-tracked best items")
STATE.class = "WARRIOR"; STATE.level = 30; STATE.buffs = {}
TO.char.custom = {}; TO.char.auto = {}; TO.char.statFocus = nil; TO.char.customAlways = false; TO.char.checks = {}
local EAT = " Must remain seated while eating."
STATE.bags = {
    { id = 101, name = "Tough Jerky", count = 4, tip = "Use: Restores 61 health over 18 sec." .. EAT },
    { id = 102, name = "Mutton Chop", count = 30, tip = "Requires Level 25\nUse: Restores 552 health over 21 sec." .. EAT },
    { id = 103, name = "Roasted Quail", count = 5, tip = "Requires Level 35\nUse: Restores 874 health over 24 sec." .. EAT },
    { id = 104, name = "Spiced Wolf Meat", count = 3, tip = "Requires Level 5\nUse: Restores 61 health over 15 sec." .. EAT
        .. " If you spend at least 10 seconds eating you will become well fed and gain 2 Stamina and Spirit for 15 min." },
    { id = 105, name = "Smoked Desert Dumplings", count = 2, tip = "Requires Level 25\nUse: Restores 1392 health over 27 sec." .. EAT
        .. " If you spend at least 10 seconds eating you will become well fed and gain 20 Strength for 15 min." },
    { id = 106, name = "Melon Juice", count = 8, tip = "Requires Level 15\nUse: Restores 835 mana over 27 sec. Must remain seated while drinking." },
    { id = 107, name = "Heavy Linen Bandage", count = 12, tip = "Requires First Aid (40)\nUse: Heals 114 damage over 6 sec." },
    { id = 108, name = "Wool Bandage", count = 2, tip = "Requires First Aid (80)\nUse: Heals 161 damage over 7 sec." },
    { id = 109, name = "Lesser Healing Potion", count = 1, tip = "Requires Level 3\nUse: Restores 140 to 180 health." },
    { id = 110, name = "Healing Potion", count = 2, tip = "Requires Level 12\nUse: Restores 280 to 360 health." },
    { id = 111, name = "Mana Potion", count = 3, tip = "Requires Level 14\nUse: Restores 280 to 360 mana." },
    { id = 112, name = "Rejuvenation Potion", count = 1, tip = "Use: Restores 70 to 90 mana and health." },
}
refresh()
local A = TO.char.auto
assertEq(A.food and A.food.name, "Mutton Chop", "best food you can eat (Quail needs 35)")
assertEq(A.statfood and A.statfood.name, "Smoked Desert Dumplings", "warrior stat food: Strength")
assertEq(A.bandage and A.bandage.name, "Wool Bandage", "best bandage")
assertEq(A.healing and A.healing.name, "Healing Potion", "best healing potion")
assertEq(A.water, nil, "warriors don't track water")
assertEq(A.mana, nil, "warriors don't track mana potions")
assertEq(A.food.min, 20, "food min 20"); assertEq(A.statfood.min, 10, "stat food min 10"); assertEq(A.healing.min, 5, "potion min 5")
local R = ids()
assertEq(R["auto:food"], nil, "30 Mutton Chop >= 20: topped off")
assertEq(R["auto:bandage"].text, "2/20", "bandage count")
assertEq(R["auto:healing"].ownItem, true, "auto items sit with your own items")
-- Stat focus override
TO:SetStatFocus("sta"); refresh()
assertEq(TO.char.auto.statfood.name, "Spiced Wolf Meat", "Stamina focus picks the Stamina food")
TO:SetStatFocus(nil); refresh()
assertEq(TO.char.auto.statfood.name, "Smoked Desert Dumplings", "back to class default")
-- Each slot follows your bags. Out of the best one: the best you still carry takes the slot
A = TO.char.auto
local function takeOut(id)
    for i, e in ipairs(STATE.bags) do
        if e.id == id then return table.remove(STATE.bags, i) end
    end
end
A.bandage.min = 25
local wool = takeOut(108); refresh()
assertEq(A.bandage.name, "Heavy Linen Bandage", "out of the best: the slot is the best you still carry")
assertEq(A.bandage.min, 25, "with the Min you set")
A.bandage.min = 20; refresh()
R = ids()
assertEq(R["auto:bandage"].label, "Heavy Linen Bandage", "the reminder is for that one")
assertEq(R["auto:bandage"].text, "12/20", "with its own count")
assertEq(R["auto:bandage"].action.use, "item:107", "and a click uses it")
assert(not R["auto:bandage"].detail:find("Out of", 1, true), "it isn't a stand-in for anything")
local needs = {}
for _, n in ipairs(TO:RestockNeeds()) do needs[n.label] = n end
assertEq(needs["Heavy Linen Bandage"] and needs["Heavy Linen Bandage"].need, 8, "you're 8 short of it")
assertEq(needs["Heavy Linen Bandage"].slot, "bandage", "(a vendor is asked for its best bandage)")
assertEq(needs["Wool Bandage"], nil, "the one you no longer carry isn't asked for by name")
local linen = takeOut(107); refresh()
assertEq(A.bandage.name, "Heavy Linen Bandage", "none of any kind: the last one you carried is kept")
assertEq(ids()["auto:bandage"].label, "Heavy Linen Bandage", "and named in the reminder")
assertEq(ids()["auto:bandage"].text, "0/20", "shows 0 so you restock")
assertEq(ids()["auto:bandage"].action, nil, "nothing to click")
table.insert(STATE.bags, linen); refresh()
assertEq(ids()["auto:bandage"].label, "Heavy Linen Bandage", "back when you pick some up")
table.insert(STATE.bags, wool); refresh()
assertEq(A.bandage.name, "Wool Bandage", "and the better one takes over as soon as you carry it")
assertEq(ids()["auto:bandage"].label, "Wool Bandage", "in the reminder too")
assertEq(ids()["auto:bandage"].text, "2/20", "with its count")
takeOut(108); refresh()
-- Level up: better food takes over, custom Min kept
A.food.min = 40
STATE.level = 35; refresh()
assertEq(A.food.name, "Roasted Quail", "better food replaces the old one")
assertEq(A.food.min, 40, "your Min is kept")
-- Uncheck = stop tracking
TO:SetEnabled("auto:healing", false); refresh()
assertEq(ids()["auto:healing"], nil, "unchecked slot hidden")
TO:SetEnabled("auto:healing", true)
-- Items you added yourself aren't shown twice
TO:AddCustom("Healing Potion", 5); refresh()
local n = 0
for _, r in ipairs(TO.reminders) do if r.label == "Healing Potion" then n = n + 1 end end
assertEq(n, 1, "no duplicate icon")
TO:RemoveCustom("Healing Potion")
-- Mana users track water and mana potions
STATE.class = "PRIEST"; TO.char.auto = {}; refresh()
assertEq(TO.char.auto.water.name, "Melon Juice", "priest water")
assertEq(TO.char.auto.mana.name, "Mana Potion", "priest mana potion (rejuvenation skipped)")
assertEq(TO.char.auto.statfood.name, "Spiced Wolf Meat", "priest has no mp5/int food here: best of the rest")
table.insert(STATE.bags, { id = 120, name = "Nightfin Soup", count = 4, tip = "Requires Level 35\nUse: Restores 874 health over 27 sec."
    .. EAT .. " If you spend at least 10 seconds eating you will become well fed and restore 8 mana every 5 seconds for 10 min." })
STATE.level = 40; TO.char.auto = {}; refresh()
assertEq(TO.char.auto.statfood.name, "Nightfin Soup", "priest: mana regen food")
table.insert(STATE.bags, { id = 121, name = "Golden Fish Sticks", count = 4, tip = "Requires Level 35\nUse: Restores 1000 health over 27 sec."
    .. EAT .. " If you spend at least 10 seconds eating you will become well fed and gain up to 44 bonus healing and 20 Spirit for 30 min." })
table.insert(STATE.bags, { id = 122, name = "Blackened Basilisk", count = 4, tip = "Requires Level 35\nUse: Restores 1000 health over 27 sec."
    .. EAT .. " If you spend at least 10 seconds eating you will become well fed and gain 23 spell damage and 20 Spirit for 30 min." })
TO.char.auto = {}; refresh()
assertEq(TO.char.auto.statfood.name, "Golden Fish Sticks", "priest prefers healing food")
STATE.class = "MAGE"; TO.char.auto = {}; refresh()
assertEq(TO.char.auto.statfood.name, "Blackened Basilisk", "mage prefers spell power food")
STATE.class = "PRIEST"
TO:SetStatFocus("sp"); refresh()
assertEq(TO.char.auto.statfood.name, "Blackened Basilisk", "Spell power override")
TO:SetStatFocus(nil)
-- Hybrids follow their talents
STATE.talents = { { "Discipline", 5 }, { "Holy", 0 }, { "Shadow", 31 } }; refresh()
assertEq(TO.char.auto.statfood.name, "Blackened Basilisk", "shadow priest: spell power food")
STATE.talents = { { "Discipline", 21 }, { "Holy", 30 }, { "Shadow", 0 } }; refresh()
assertEq(TO.char.auto.statfood.name, "Golden Fish Sticks", "holy priest: healing food")
STATE.class = "SHAMAN"
STATE.talents = { { "Elemental", 0 }, { "Enhancement", 31 }, { "Restoration", 5 } }
table.insert(STATE.bags, { id = 123, name = "Smoked Desert Dumplings", count = 2, tip = "Requires Level 35\nUse: Restores 1392 health over 27 sec."
    .. EAT .. " If you spend at least 10 seconds eating you will become well fed and gain 20 Strength for 15 min." })
refresh()
assertEq(TO.char.auto.statfood.name, "Smoked Desert Dumplings", "enhancement shaman: Strength food")
STATE.talents = { { "Elemental", 31 }, { "Enhancement", 0 }, { "Restoration", 5 } }; refresh()
assertEq(TO.char.auto.statfood.name, "Blackened Basilisk", "elemental shaman: spell power food")
STATE.talents = nil; STATE.roles = { player = "HEALER" }; refresh()
assertEq(TO.char.auto.statfood.name, "Golden Fish Sticks", "no talents: group role (healer)")
STATE.roles = {}; STATE.class = "PRIEST"; refresh()
assertEq(TO.char.auto.statfood.name, "Golden Fish Sticks", "no talents or role: class default (healing)")
-- Attack power food: Rogues and Warriors take it over plain food and Stamina food
table.insert(STATE.bags, { id = 124, name = "Mithril Head Trout", count = 6, tip = "Requires Level 35\nUse: Restores 874 health over 27 sec."
    .. EAT .. " If you spend at least 10 seconds eating you will become well fed and gain 40 Attack Power for 15 min." })
table.insert(STATE.bags, { id = 125, name = "Ranged Fish", count = 6, tip = "Requires Level 35\nUse: Restores 874 health over 27 sec."
    .. EAT .. " If you spend at least 10 seconds eating you will become well fed and gain 40 Ranged Attack Power for 15 min." })
STATE.class = "ROGUE"; TO.char.auto = {}; refresh()
assertEq(TO:ItemKind(124).stats.ap, 40, "attack power food read")
assertEq(TO:ItemKind(124).food, nil, "and not taken for plain food")
assertEq(TO:ItemKind(125).stats, nil, "ranged attack power alone doesn't count")
assertEq(TO.char.auto.statfood.name, "Mithril Head Trout", "rogue: attack power food")
STATE.class = "WARRIOR"; TO.char.auto = {}; refresh()
assertEq(TO.char.auto.statfood.name, "Smoked Desert Dumplings", "warrior: Strength first, then attack power")
TO:SetStatFocus("ap"); refresh()
assertEq(TO.char.auto.statfood.name, "Mithril Head Trout", "Attack power can be picked")
TO:SetStatFocus(nil)
assertEq(TO.STAT_LABELS.ap, "Attack power", "listed in the stat food choice")
table.remove(STATE.bags); table.remove(STATE.bags)
STATE.class = "PRIEST"; TO.char.auto = {}; refresh()
-- Options window lists them
TO:OpenConfig()
TO:BuildChecksList()
STATE.class = "MAGE"; TO.char.auto = {}; STATE.bags = {}; STATE.level = nil; refresh()
step("amounts of a thousand and more, written with a comma")
-- You drank Melon Juice until level 25, sold it and bought Sweet Nectar. The game writes
-- its amount as "1,344", and the water slot has to follow.
STATE.class = "DRUID"; STATE.level = 25; STATE.buffs = {}; TO.char.checks = {}; TO.char.custom = {}
TO.char.auto = { water = { name = "Melon Juice", id = 106, score = 835, min = 30 } }
STATE.bags = {
    { id = 301, name = "Sweet Nectar", count = 40,
        tip = "Requires Level 25\nUse: Restores 1,344 mana over 27 sec. Must remain seated while drinking." },
}
refresh()
assertEq(TO.char.auto.water.name, "Sweet Nectar", "the better water takes over from the one you sold")
assertEq(TO.char.auto.water.score, 1344, "read as 1344, not 344 or nothing")
assertEq(TO.char.auto.water.min, 30, "your Min is kept")
-- The same for food, bandages and potions
STATE.level = 60; TO.char.auto = {}
STATE.bags = {
    { id = 302, name = "Roasted Quail", count = 20, tip = "Requires Level 35\nUse: Restores 874 health over 24 sec." .. EAT },
    { id = 303, name = "Alterac Swiss", count = 20, tip = "Requires Level 45\nUse: Restores 2,148 health over 30 sec." .. EAT },
    { id = 304, name = "Melon Juice", count = 20, tip = "Requires Level 15\nUse: Restores 835 mana over 24 sec. Must remain seated while drinking." },
    { id = 305, name = "Morning Glory Dew", count = 20, tip = "Requires Level 45\nUse: Restores 2,934 mana over 30 sec. Must remain seated while drinking." },
    { id = 306, name = "Heavy Silk Bandage", count = 20, tip = "Requires First Aid (180)\nUse: Heals 640 damage over 8 sec." },
    { id = 307, name = "Heavy Runecloth Bandage", count = 20, tip = "Requires First Aid (260)\nUse: Heals 2,000 damage over 8 sec." },
    { id = 308, name = "Superior Healing Potion", count = 5, tip = "Requires Level 35\nUse: Restores 700 to 900 health." },
    { id = 309, name = "Major Healing Potion", count = 5, tip = "Requires Level 45\nUse: Restores 1,050 to 1,750 health." },
    { id = 310, name = "Superior Mana Potion", count = 5, tip = "Requires Level 41\nUse: Restores 900 to 1,500 mana." },
    { id = 311, name = "Greater Mana Potion", count = 5, tip = "Requires Level 31\nUse: Restores 700 to 900 mana." },
}
refresh()
assertEq(TO.char.auto.food.name, "Alterac Swiss", "food: 2,148 beats 874")
assertEq(TO.char.auto.water.name, "Morning Glory Dew", "water: 2,934 beats 835")
assertEq(TO.char.auto.bandage.name, "Heavy Runecloth Bandage", "bandage: 2,000 beats 640")
assertEq(TO.char.auto.healing.name, "Major Healing Potion", "healing potion: 1,050 to 1,750 beats 700 to 900")
assertEq(TO.char.auto.healing.score, 1400, "the middle of its range")
assertEq(TO.char.auto.mana.name, "Superior Mana Potion", "mana potion: 900 to 1,500 beats 700 to 900")
assertEq(TO.char.auto.mana.score, 1200, "a range with a comma on one side only")
-- And an amount written with a decimal
TO.char.auto = {}
STATE.bags = {
    { id = 312, name = "Ice Cold Milk", count = 20, tip = "Requires Level 5\nUse: Restores 436.8 mana over 21 sec. Must remain seated while drinking." },
    { id = 313, name = "Refreshing Spring Water", count = 20, tip = "Use: Restores 151.2 mana over 18 sec. Must remain seated while drinking." },
}
refresh()
assertEq(TO.char.auto.water.name, "Ice Cold Milk", "decimals are read too")
assertEq(TO.char.auto.water.score, 436.8, "as they're written")

step("the food and water rows follow your bags")
-- You sold your Snapvine Watermelon and Melon Juice and bought Wild Hog Shank and Sweet
-- Nectar. Whatever each restores, the rows are about what you carry now.
local DRINK = " Must remain seated while drinking."
STATE.class = "DRUID"; STATE.level = 25; STATE.buffs = {}; TO.char.checks = {}; TO.char.custom = {}
TO.char.auto = { food = { name = "Snapvine Watermelon", id = 320, score = 900, min = 30 },
    water = { name = "Melon Juice", id = 321, score = 835, min = 20 } }
TO.char.autoMins = {}
STATE.bags = {
    { id = 322, name = "Wild Hog Shank", count = 10, tip = "Use: Restores 841 health over 27 sec." .. EAT .. "\nRequires Level 25" },
    { id = 323, name = "Sweet Nectar", count = 40, tip = "Use: Restores 800 mana over 27 sec." .. DRINK .. "\nRequires Level 25" },
}
refresh()
assertEq(TO.char.auto.food.name, "Wild Hog Shank", "food: the one you carry now, though the old one restored more")
assertEq(TO.char.auto.food.min, 30, "with your Min")
assertEq(TO.char.auto.water.name, "Sweet Nectar", "water too")
assertEq(ids()["auto:food"].label, "Wild Hog Shank", "the reminder names it")
assertEq(ids()["auto:food"].text, "10/30", "and counts it")
-- The Supplies tab says what each row is, and which item that is right now
local function supplyRow(kind)   -- the row for a kind, "food" or "healing potion": its text (colour codes off) and switch
    for _, w in ipairs(TO.config.lists.supplies.child.__children) do
        local text = w.isSwitch and w:IsVisible() and w.label and w.label:GetText()
        text = text and text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
        if text and (text:find("Best " .. kind .. " in your bags", 1, true) == 1
            or text:find("No " .. kind .. " in your bags", 1, true) == 1) then return text, w end
    end
end
local function minBoxOf(sw)   -- the Min box on the switch's row
    for _, w in ipairs(TO.config.lists.supplies.child.__children) do
        if w.__kind == "EditBox" and w:IsVisible() and math.abs(w.__pos[2] - sw.__pos[2]) < 6 and w.__pos[1] > 300 then return w end
    end
end
local supOpen = TO.config and TO.config:IsShown()
if not supOpen then TO:OpenConfig() end
TO:ShowOptionsTab("supplies")
assertEq((supplyRow("food")), "Best food in your bags: Wild Hog Shank", "the food row")
assertEq((supplyRow("water")), "Best water in your bags: Sweet Nectar", "the water row")
assertEq((supplyRow("stat food")), "No stat food in your bags yet", "a row with nothing yet")
assertEq((supplyRow("healing potion")), "No healing potion in your bags yet", "says so for each kind")
assert(supplyRow("bandage") and supplyRow("mana potion"), "bandage and mana potion rows")
local _, potionRow = supplyRow("healing potion")
assert(minBoxOf(potionRow), "a row with nothing yet still has its Min box")
-- It redraws when your bags change while it's open
STATE.bags[1] = { id = 324, name = "Mutton Chop", count = 5, tip = "Use: Restores 552 health over 21 sec." .. EAT }
refresh()
assertEq((supplyRow("food")), "Best food in your bags: Mutton Chop", "a new food shows in the open window")
-- A Min typed now is for the item the row shows now
local _, foodRow = supplyRow("food")
local box = minBoxOf(foodRow)
assert(box, "the food row's Min box")
box:SetText("12"); box.__scripts.OnEnterPressed(box)
assertEq(TO.char.auto.food.min, 12, "the Min goes to the item tracked now")
assertEq(TO.char.autoMins.food, 12, "and is remembered for the next one")
-- Not while you're typing in a box: it waits
STATE.keyboardFocus = box
STATE.bags[1] = { id = 322, name = "Wild Hog Shank", count = 10, tip = "Use: Restores 841 health over 27 sec." .. EAT .. "\nRequires Level 25" }
refresh()
assertEq(TO.char.auto.food.name, "Wild Hog Shank", "(the slot itself has changed)")
assertEq((supplyRow("food")), "Best food in your bags: Mutton Chop", "the list isn't redrawn under your cursor")
STATE.keyboardFocus = nil
refresh()
assertEq((supplyRow("food")), "Best food in your bags: Wild Hog Shank", "and catches up when you're done")
-- None of a kind left: the row says so and names the last one
table.remove(STATE.bags, 2)
refresh()
assertEq(TO.char.auto.water.name, "Sweet Nectar", "out of water: the last one is kept")
assertEq((supplyRow("water")), "No water in your bags (last: Sweet Nectar)", "and the row says you have none")
assertEq(ids()["auto:water"].text, "0/20", "the reminder shows 0")
if not supOpen then TO.config:Hide() end
STATE.class = "MAGE"; TO.char.auto = {}; TO.char.autoMins = {}; STATE.bags = {}; STATE.level = nil; refresh()

step("a vendor is asked for the best of each kind")
STATE.class = "DRUID"; STATE.level = 25; STATE.buffs = {}; TO.char.checks = {}; TO.char.custom = {}
TO.char.auto = {}; TO.char.autoMins = {}; STATE.money = 1000000; STATE.repairCost = 0
local function planText()
    local rows = {}
    for _, row in ipairs(TO:RestockPlan()) do rows[#rows + 1] = row.count .. " " .. row.name end
    table.sort(rows)
    return table.concat(rows, ", ")
end
local MELON = "Requires Level 15\nUse: Restores 835 mana over 24 sec." .. DRINK
local NECTAR = "Requires Level 25\nUse: Restores 1,344 mana over 27 sec." .. DRINK
STATE.merchant = {
    { id = 330, name = "Ice Cold Milk", price = 25, tip = "Requires Level 5\nUse: Restores 436 mana over 21 sec." .. DRINK },
    { id = 331, name = "Melon Juice", price = 100, tip = MELON },
    { id = 332, name = "Sweet Nectar", price = 200, tip = NECTAR },
    { id = 333, name = "Moonberry Juice", price = 400, tip = "Requires Level 35\nUse: Restores 1,992 mana over 30 sec." .. DRINK },
    { id = 334, name = "Tough Hunk of Bread", price = 5, tip = "Use: Restores 61 health over 18 sec." .. EAT },
}
-- A few Melon Juice left over: the vendor's best water you can drink is bought, to your Min
STATE.bags = { { id = 331, name = "Melon Juice", count = 3, tip = MELON } }
refresh()
assertEq(TO.char.auto.water.name, "Melon Juice", "(the slot is the Melon Juice you carry)")
assertEq(planText(), "20 Sweet Nectar", "the best water you can drink, not more of the old one or one you can't use yet")
-- Already on the best: topped up
STATE.bags = { { id = 332, name = "Sweet Nectar", count = 5, tip = NECTAR } }
refresh()
assertEq(planText(), "15 Sweet Nectar", "15 more of the one you carry")
-- Enough of it: nothing
STATE.bags[1].count = 20; refresh()
assertEq(planText(), "", "topped off: nothing to buy")
-- The vendor only has worse: nothing is bought in its place
STATE.bags[1].count = 5
table.remove(STATE.merchant, 3)   -- no Sweet Nectar here
STATE.level = 25; refresh()
assertEq(planText(), "", "a worse water isn't bought instead")
-- You levelled: the better one is offered
STATE.level = 35; refresh()
assertEq(planText(), "20 Moonberry Juice", "at 35 the vendor's Moonberry Juice is the best you can drink")
-- A drink you track yourself is left to your own list
TO:AddCustom("Moonberry Juice", 5); refresh()
assertEq(planText(), "5 Moonberry Juice", "your own item is bought to your own Min, once")
TO:RemoveCustom("Moonberry Juice")
-- The game won't say what an item is (no ID): by name, as before
for _, m in ipairs(STATE.merchant) do m.id = nil end
STATE.level = 25
STATE.merchant[#STATE.merchant + 1] = { name = "Sweet Nectar", price = 200 }
refresh()
assertEq(planText(), "15 Sweet Nectar", "without IDs the item you carry is matched by name")
-- Foods of one tier restore the same under different names. They count together, the row
-- stays on the one it's on, and a vendor's just-as-good one makes up only what you're short.
local SHANK = "Use: Restores 841 health over 27 sec." .. EAT .. "\nRequires Level 25"
STATE.merchant = {}; TO.char.auto = {}; TO.char.autoMins = {}; STATE.level = 25
STATE.bags = { { id = 340, name = "Wild Hog Shank", count = 10, tip = SHANK } }
refresh()
assertEq(TO.char.auto.food.name, "Wild Hog Shank", "(you carry Wild Hog Shank)")
table.insert(STATE.bags, { id = 345, name = "Soft Banana Bread", count = 6, tip = SHANK })
refresh()
assertEq(TO.char.auto.food.name, "Wild Hog Shank", "one just as good doesn't take the row over")
assertEq(ids()["auto:food"].text, "16/20", "but it counts")
assert(ids()["auto:food"].detail:find("6 of them are others just as good", 1, true), "and the tooltip says so: " .. ids()["auto:food"].detail)
assertEq(ids()["auto:food"].action.use, "item:340", "a click eats the one the row is on")
STATE.merchant = { { id = 345, name = "Soft Banana Bread", price = 50, tip = SHANK } }
refresh()
assertEq(planText(), "4 Soft Banana Bread", "a vendor with only the other one: just the 4 you're short")
STATE.bags[2].count = 10; refresh()
assertEq(ids()["auto:food"], nil, "10 and 10: topped off")
assertEq(planText(), "", "and nothing to buy")
-- The vendor has yours too: yours is bought
STATE.bags[2] = nil
STATE.merchant[2] = { id = 340, name = "Wild Hog Shank", price = 50, tip = SHANK }
STATE.merchant[3] = { id = 349, name = "Tel'Abim Banana", price = 50, tip = SHANK }
refresh()
assertEq(planText(), "10 Wild Hog Shank", "of several just as good, the one you carry")
-- You carry none of the kind you last had: the vendor's just-as-good one, to your Min
STATE.bags = {}; STATE.merchant[2] = nil; STATE.merchant[3] = nil
STATE.merchant = { STATE.merchant[1] }
refresh()
assertEq(TO.char.auto.food.name, "Wild Hog Shank", "(out of food: the last one is kept)")
assertEq(planText(), "20 Soft Banana Bread", "all 20, in the other name")
-- With no row yet, of two just as good in your bags the higher item ID is taken (it's steady)
TO.char.auto = {}; STATE.merchant = {}
STATE.bags = { { id = 345, name = "Soft Banana Bread", count = 3, tip = SHANK }, { id = 340, name = "Wild Hog Shank", count = 3, tip = SHANK } }
refresh()
assertEq(TO.char.auto.food.name, "Soft Banana Bread", "a first pick between equals")
refresh(); refresh()
assertEq(TO.char.auto.food.name, "Soft Banana Bread", "and it stays put")
assertEq(ids()["auto:food"].text, "6/20", "both counted")
STATE.merchant = {}; STATE.bags = {}; TO.char.auto = {}; TO.char.autoMins = {}
STATE.class = "MAGE"; STATE.level = nil; refresh()

step("expiring buff borders")
STATE.class = "MAGE"; TO.char.checks = {}; TO.db.warnMinutes = 5
LEARN("Arcane Intellect"); fire("SPELLS_CHANGED"); TO.db.onlyInInstance = false
local function aiButton()
    for _, b in ipairs(TO.buttons) do
        if b.reminder and b.reminder.id == "buff:intellect" then return b end
    end
end
STATE.buffs = { ["Arcane Intellect"] = 200 }; refresh()      -- 3:20 left, warn at 5:00
assert(aiButton(), "expiring buff shown")
assertEq(aiButton().urgency, "expiring", "orange at the warning time")
STATE.buffs = { ["Arcane Intellect"] = 50 }; refresh()       -- under 20% of 5:00 (60 s)
assertEq(aiButton().urgency, "urgent", "red in the last 20%")
STATE.buffs = {}; refresh()
assertEq(aiButton().urgency, nil, "missing buff: normal border")
TO.db.warnMinutes = 3
step("well fed")
STATE.class = "DRUID"; TO.char.checks = {}; TO.db.onlyInInstance = false; TO.db.warnMinutes = 3
TO.char.auto = {}; TO.char.custom = {}; STATE.level = 30; TO.char.wellFedWhere = "instance"
STATE.bags = { { id = 104, name = "Spiced Wolf Meat", count = 6, tip = "Requires Level 5\nUse: Restores 61 health over 15 sec."
    .. " Must remain seated while eating. If you spend at least 10 seconds eating you will become well fed and gain 2 Stamina and Spirit for 15 min." } }
STATE.buffs = {}
STATE.instance = false; refresh()
assertEq(ids().wellfed, nil, "only in dungeons by default")
STATE.instance = true; refresh()
local wf = ids().wellfed
assert(wf, "Well Fed missing in a dungeon")
assertEq(wf.action and wf.action.use, "item:104", "click eats the stat food")
local wfb
for _, b in ipairs(TO.buttons) do if b.reminder == wf then wfb = b end end
assertEq(wfb.__attrs.type, "item", "secure item use")
assertEq(TO:IsBuffReminder(wf), true, "Well Fed sits on the buff row")
STATE.buffs = { ["Well Fed"] = 600 }; refresh()
assertEq(ids().wellfed, nil, "fed: no reminder")
STATE.buffs = { ["Well Fed"] = 30 }; refresh()
assertEq(ids().wellfed.expires, 30, "running out")
STATE.buffs = { ["Food"] = 10 }; refresh()
assertEq(ids().wellfed, nil, "eating right now: no reminder")
STATE.buffs = {}; STATE.bags = {}; refresh()
assertEq(ids().wellfed.noItem, "Spiced Wolf Meat", "no food in bags: greyed, names the food")
TO.char.wellFedWhere = "everywhere"; STATE.instance = false; refresh()
assert(ids().wellfed, "shown everywhere when turned on")
TO:SetEnabled("wellfed", false); refresh()
assertEq(ids().wellfed, nil, "turned off")
TO:SetEnabled("wellfed", true); TO.char.wellFedWhere = "instance"

step("well-rested, from the Cozy Sleeping Bag")
local BAG = { id = 777, name = "Cozy Sleeping Bag", count = 1 }
local function restedButton()
    for _, b in ipairs(TO.buttons) do if b.reminder and b.reminder.id == "rested" then return b end end
end
STATE.bags = {}; STATE.buffs = {}; STATE.buffStacks = {}; STATE.level = 30; refresh()
assertEq(ids().rested, nil, "nothing without the sleeping bag")
STATE.buffs = { ["Well-Rested"] = 60 }; STATE.buffStacks = { ["Well-Rested"] = 1 }; refresh()
assertEq(ids().rested, nil, "nor when the buff is low, without the bag")
-- With the bag: missing
STATE.bags = { BAG }; STATE.buffs = {}; STATE.buffStacks = {}; refresh()
local rest = ids().rested
assert(rest, "missing, with the bag in your bags")
assertEq(rest.label, "Well-Rested", "named after the buff")
assertEq(rest.action and rest.action.use, "item:777", "click uses the sleeping bag")
assertEq(restedButton().__attrs.type, "item", "secure item use")
assertEq(restedButton().__attrs.item, "item:777", "of the bag")
assert(rest.detail:find("^Missing\n"), "says it's missing: " .. rest.detail)
assert(rest.detail:find("Cozy Sleeping Bag", 1, true), "and names the bag")
assertEq(rest.text, nil, "no number on the icon while it's missing")
assertEq(TO:IsBuffReminder(rest), true, "Well-Rested sits on the buff row")
-- One and two stacks: still to top off, with the stacks on the icon
STATE.buffs = { ["Well-Rested"] = 7200 }; STATE.buffStacks = { ["Well-Rested"] = 1 }; refresh()
rest = ids().rested
assertEq(rest and rest.text, "1/3", "one stack of three")
assert(rest.detail:find("^1 of 3 stacks\n"), "the tooltip says so: " .. rest.detail)
assertEq(rest.expires, nil, "not running out")
assertEq(restedButton().urgency, nil, "plain border")
STATE.buffStacks = { ["Well-Rested"] = 2 }; refresh()
assertEq(ids().rested.text, "2/3", "two stacks of three")
-- Three stacks with plenty of time: topped off
STATE.buffStacks = { ["Well-Rested"] = 3 }; refresh()
assertEq(ids().rested, nil, "three stacks, two hours: nothing to do")
STATE.buffs = { ["Well-Rested"] = 28 * 60 }; refresh()
assertEq(ids().rested, nil, "three stacks with 28 minutes left: still fine")
-- Three stacks, running out
STATE.buffs = { ["Well-Rested"] = 150 }; refresh()   -- warn at 3:00
rest = ids().rested
assertEq(rest and rest.text, "3m", "running out: the time left")
assertEq(rest.expires, 150, "with its countdown")
assert(rest.detail:find("^Runs out in 3m\n"), "the tooltip says when: " .. rest.detail)
assertEq(restedButton().urgency, "expiring", "orange border")
STATE.buffs = { ["Well-Rested"] = 20 }; refresh()
assertEq(restedButton().urgency, "urgent", "red at the very end")
-- Low on both: the stacks on the icon, both in the tooltip
STATE.buffs = { ["Well-Rested"] = 150 }; STATE.buffStacks = { ["Well-Rested"] = 2 }; refresh()
rest = ids().rested
assertEq(rest.text, "2/3", "stacks first")
assert(rest.detail:find("2 of 3 stacks\nRuns out in 3m\n"), "both lines: " .. rest.detail)
-- The game doesn't say how many stacks (0): having the buff is at least one
STATE.buffs = { ["Well-Rested"] = 7200 }; STATE.buffStacks = {}; refresh()
assertEq(ids().rested and ids().rested.text, "1/3", "a buff with no count is one stack")
-- At the level cap there's no experience to gain
STATE.buffs = {}; STATE.level = 60; refresh()
assertEq(ids().rested, nil, "nothing at the level cap")
STATE.level = 59; refresh()
assert(ids().rested, "one level below it: shown")
STATE.level = 30
-- Turned off
TO:SetEnabled("rested", false); refresh()
assertEq(ids().rested, nil, "turned off")
TO:SetEnabled("rested", true); refresh()
assert(ids().rested, "and on again")
-- In the options: a switch on the Buffs tab, only while you carry the bag
local function restedSwitch()
    for _, w in ipairs(TO.config.lists.buffs.child.__children) do
        if w.isSwitch and w:IsVisible() and w.label and w.label:GetText() == "Well-Rested" then return w end
    end
end
local wasOpen = TO.config and TO.config:IsShown()
if not wasOpen then TO:OpenConfig() end
TO:ShowOptionsTab("buffs")
local sw = restedSwitch()
assert(sw, "the Buffs tab has a Well-Rested switch while the bag is in your bags")
sw.__scripts.OnClick(sw)
assertEq(TO:IsEnabled("rested", true), false, "the switch turns it off")
sw.__scripts.OnClick(sw)
assertEq(TO:IsEnabled("rested", true), true, "and on")
-- The bag put away (bank): gone
STATE.bags = {}; refresh()
assertEq(ids().rested, nil, "no bag, no reminder")
TO:ShowOptionsTab("buffs")
assertEq(restedSwitch(), nil, "and no switch in the options")
if not wasOpen then TO.config:Hide() end
STATE.buffStacks = nil
STATE.class = "MAGE"; TO.char.auto = {}; STATE.level = nil; refresh()
step("party buffs")
STATE.class = "PRIEST"; SPELLBOOK, FUTURE = {}, {}
LEARN("Power Word: Fortitude", "Inner Fire", "Divine Spirit"); fire("SPELLS_CHANGED")
TO.char.checks = {}; TO.db.onlyInInstance = false; STATE.bags = {}
STATE.buffs = { ["Power Word: Fortitude"] = 1800, ["Inner Fire"] = 600, ["Divine Spirit"] = 1800 }
STATE.party = { "party1", "party2", "party3" }
STATE.partyBuffs = { party1 = { ["Power Word: Fortitude"] = 900, ["Divine Spirit"] = 900 },
    party2 = { ["Prayer of Fortitude"] = 900 }, party3 = {} }
STATE.outOfRange = { party3 = true }
refresh()
local pf = ids()["party:fortitude"]
assertEq(pf, nil, "the one missing it is out of range: no icon")
assertEq(TO.waitingForRange, true, "and range is checked every second")
STATE.outOfRange = {}; refresh()
assertEq(TO.waitingForRange, false, "in range again: back to the usual checks")
pf = ids()["party:fortitude"]
assertEq(pf.action.unit, "party3", "click buffs the member missing it")
local pbtn
for _, b in ipairs(TO.buttons) do if b.reminder == pf then pbtn = b end end
assertEq(pbtn.__attrs.unit, "party3", "secure button targets that member")
assertEq(pbtn.__attrs.spell, "Power Word: Fortitude", "and casts the buff")
assertEq(ids()["party:spirit"].text, "2", "Divine Spirit missing on two")
assertEq(TO:IsBuffReminder(pf), true, "party buffs on the buff row")
STATE.hiddenAuras = { party3 = true }; refresh()
assertEq(ids()["party:fortitude"], nil, "hidden auras: can't tell, don't nag")
STATE.hiddenAuras = {}
TO:SetEnabled("party:fortitude", false); refresh()
assertEq(ids()["party:fortitude"], nil, "party check turned off")
TO:SetEnabled("party:fortitude", true)
STATE.party = {}; refresh()
assertEq(ids()["party:spirit"], nil, "solo: no party check")

step("elixirs and flasks")
STATE.buffs = { ["Power Word: Fortitude"] = 1800, ["Inner Fire"] = 600, ["Divine Spirit"] = 1800 }
STATE.bags = { { id = 301, name = "Elixir of the Mongoose", count = 3, spell = "Elixir of the Mongoose" },
    { id = 302, name = "Flask of Distilled Wisdom", count = 1, spell = "Distilled Wisdom" },
    { id = 303, name = "Heavy Linen Bandage", count = 10 } }
refresh()
local found = TO:BagElixirs()
assertEq(#found, 2, "elixirs and flasks in bags found")
TO.char.elixirs = {}
TO:TrackElixir("Flask of Distilled Wisdom", true)
STATE.instance = true; refresh()
local fl = ids()["elixir:flask of distilled wisdom"]
assert(fl, "tracked flask missing")
assertEq(fl.action.use, "item:302", "click drinks the flask")
STATE.buffs["Distilled Wisdom"] = 3600; refresh()
assertEq(ids()["elixir:flask of distilled wisdom"], nil, "flask buff found by its spell name")
STATE.buffs["Distilled Wisdom"] = 60; refresh()
assertEq(ids()["elixir:flask of distilled wisdom"].expires, 60, "flask running out")
STATE.instance = false; refresh()
assertEq(ids()["elixir:flask of distilled wisdom"], nil, "only in dungeons by default")
TO:TrackElixir("Flask of Distilled Wisdom", false)
assertEq(#TO.char.elixirs, 0, "untracked")

step("pets")
STATE.class = "HUNTER"; SPELLBOOK, FUTURE = {}, {}
LEARN("Call Pet", "Revive Pet", "Feed Pet"); fire("SPELLS_CHANGED")
TO.char.checks = {}; STATE.buffs = {}; STATE.bags = {}; STATE.pet = nil
refresh()
local ps = ids()["pet:summon"]
assert(ps, "no pet out")
assertEq(ps.action.macro, "/cast [@pet,dead] Revive Pet; [nopet] Call Pet", "calls or revives")
STATE.resting = true; refresh()
assertEq(ids()["pet:summon"], nil, "not in towns and inns")
STATE.resting = false; STATE.mounted = true; refresh()
assertEq(ids()["pet:summon"], nil, "not while mounted")
STATE.mounted = false; STATE.pet = "dead"; refresh()
assertEq(ids()["pet:summon"].label, "Pet is dead", "dead pet")
STATE.pet = "alive"; STATE.happiness = 3; refresh()
assertEq(ids()["pet:summon"], nil, "pet out")
assertEq(ids()["pet:happy"], nil, "happy pet")
STATE.happiness = 1; refresh()
local ph = ids()["pet:happy"]
assertEq(ph.label, "Pet is unhappy", "unhappy pet")
assertEq(ph.action.macro, "/cast Feed Pet", "no food set: just Feed Pet")
TO.char.petFood = "Roasted Quail"
STATE.bags = { { id = 401, name = "Roasted Quail", count = 4 } }
refresh()
assertEq(ids()["pet:happy"].action.macro, "/cast Feed Pet\n/use Roasted Quail", "one-click feeding")
assertEq(ids()["pet:food"].text, "4/20", "pet food count")
assertEq(TO:IsBuffReminder(ids()["pet:food"]), false, "pet food on the top-off row")
TO.char.petFood = ""; STATE.happiness = nil; STATE.pet = nil
STATE.class = "WARLOCK"; SPELLBOOK, FUTURE = {}, {}
LEARN("Summon Imp", "Summon Voidwalker", "Drain Soul", "Create Soulstone (Lesser)", "Demon Skin"); fire("SPELLS_CHANGED")
refresh()
assertEq(ids()["pet:summon"].action.spell, "Summon Imp", "warlock summons first demon")
TO.char.prefs.pet = "Summon Voidwalker"; refresh()
assertEq(ids()["pet:summon"].action.spell, "Summon Voidwalker", "preferred demon")

step("soulstone")
STATE.pet = "alive"; STATE.party = { "party1", "party2" }
STATE.partyBuffs = { party1 = {}, party2 = {} }; STATE.roles = { party2 = "HEALER" }
STATE.instance = true
STATE.bags = { { id = 501, name = "Lesser Soulstone", count = 1 } }
refresh()
local ss = ids().soulstone
assert(ss, "no soulstone in group")
assertEq(ss.action.macro, "/use [@party2,help,nodead] Lesser Soulstone", "soulstone on the healer")
STATE.partyBuffs.party2 = { ["Soulstone Resurrection"] = 1800 }; refresh()
assertEq(ids().soulstone, nil, "healer has one")
STATE.partyBuffs.party2 = {}; STATE.bags = {}; refresh()
assertEq(ids().soulstone.action.spell, "Create Soulstone (Lesser)", "none in bags: make one")
STATE.instance = false; refresh()
assertEq(ids().soulstone, nil, "only in dungeons by default")
STATE.party = {}; STATE.roles = {}; STATE.pet = nil

step("bag space")
STATE.class = "MAGE"; SPELLBOOK, FUTURE = {}, {}; fire("SPELLS_CHANGED")
STATE.freeSlots = 2; refresh()
local bs = ids().bags
assertEq(bs and bs.text, "2", "low bag space")
assertEq(TO:IsBuffReminder(bs), false, "bag space on the top-off row")
assertEq(bs.openBags, nil, "bag icon doesn't open bags (that tainted the bag windows)")
STATE.freeSlots = 10; refresh()
assertEq(ids().bags, nil, "enough space")
STATE.freeSlots = nil
step("stat food override menu")
local menu
MenuUtil = { CreateContextMenu = function(owner, fn)
    menu = { radios = {} }
    local root = { CreateTitle = function() end,
        CreateRadio = function(_, text, isSel, onSel) menu.radios[#menu.radios + 1] = { text = text, isSel = isSel, onSel = onSel } end }
    fn(owner, root)
end }
STATE.class = "PALADIN"; STATE.talents = { { "Holy", 0 }, { "Protection", 31 }, { "Retribution", 5 } }
TO.char.statFocus = nil
TO:OpenConfig(); TO:ShowOptionsTab("supplies")
local fbtn
for _, f in ipairs(ALL_FRAMES) do
    if f.__kind == "Button" and f.__shown ~= false and f:IsVisible() and type(f.__text) == "string"
        and f.__text:find("^Tank: Stamina") then fbtn = f end
end
assert(fbtn, "stat food button shows the automatic pick for a Protection Paladin")
fbtn.__scripts.OnClick(fbtn)
assert(menu and #menu.radios == #TO.STAT_KEYS + 1, "menu lists Automatic plus every stat")
assertEq(menu.radios[1].isSel(), true, "Automatic selected")
for _, r in ipairs(menu.radios) do if r.text == "Strength" then r.onSel() end end
assertEq(TO.char.statFocus, "str", "Strength picked")
assertEq(fbtn.__text, "Strength (your pick)", "button shows your pick")
assertEq(TO:StatPriority()[1], "str", "Strength food first")
fbtn.__scripts.OnClick(fbtn); menu.radios[1].onSel()
assertEq(TO.char.statFocus, nil, "back to Automatic")
TO:OpenConfig(); MenuUtil = nil; STATE.talents = nil
step("party blessings")
STATE.class = "PALADIN"; SPELLBOOK, FUTURE = {}, {}
LEARN("Blessing of Might", "Blessing of Wisdom", "Blessing of Kings", "Devotion Aura"); fire("SPELLS_CHANGED")
TO.char.checks = {}; TO.char.blessings = {}; STATE.bags = {}
STATE.buffs = { ["Blessing of Kings"] = 300, ["Devotion Aura"] = 0 }
STATE.party = { "party1", "party2", "party3", "party4" }
STATE.partyClass = { party1 = "WARRIOR", party2 = "MAGE", party3 = "HUNTER", party4 = "ROGUE" }
STATE.partyBuffs = { party1 = {}, party2 = { ["Blessing of Wisdom"] = 300 }, party3 = {},
    party4 = { ["Greater Blessing of Might"] = 900 } }
refresh()
local pb = ids()["party:blessing"]
assertEq(pb and pb.text, "2", "warrior and hunter missing their blessings")
assertEq(pb.action.spell, "Blessing of Might", "warrior gets Might")
assertEq(pb.action.unit, "party1", "on the warrior")
assertEq(TO:BlessingFor("HUNTER"), "Blessing of Wisdom", "hunters default to Wisdom")
-- Per-class choice
TO.char.blessings.WARRIOR = "Kings"; refresh()
assertEq(ids()["party:blessing"].action.spell, "Blessing of Kings", "warriors set to Kings")
TO.char.blessings.WARRIOR = "none"; refresh()
assertEq(ids()["party:blessing"].action.spell, "Blessing of Wisdom", "warriors skipped: hunter next")
assertEq(ids()["party:blessing"].action.unit, "party3", "on the hunter")
TO.char.blessings.HUNTER = "Kings"; STATE.partyBuffs.party3 = { ["Blessing of Kings"] = 300 }; refresh()
assertEq(ids()["party:blessing"], nil, "everyone blessed")
-- Not learned: falls back
TO.char.blessings.MAGE = "Salvation"
assertEq(TO:BlessingFor("MAGE"), "Blessing of Wisdom", "unlearned choice falls back to Wisdom")
-- Hidden class: skipped
STATE.partyClass.party1 = "hidden"; TO.char.blessings.WARRIOR = nil; refresh()
assertEq(ids()["party:blessing"], nil, "hidden class skipped")
-- Options rows
TO:OpenConfig(); TO:ShowOptionsTab("buffs"); TO:OpenConfig()
STATE.party = {}; STATE.partyClass = {}; TO.char.blessings = {}
step("separate checks outside dungeons")
STATE.class = "MAGE"; SPELLBOOK, FUTURE = {}, {}
LEARN("Arcane Intellect", "Ice Armor"); fire("SPELLS_CHANGED")
TO.char.checks, TO.char.checksOutside = {}, {}; TO.db.onlyInInstance = false
STATE.buffs = {}; STATE.bags = {}; STATE.party = {}
TO.char.splitProfiles = true
TO:SetEnabled("buff:armor", false, true)          -- off outside only
STATE.instance = false; refresh()
assertEq(ids()["buff:armor"], nil, "armor off outside")
assert(ids()["buff:intellect"], "intellect follows the dungeon set outside")
STATE.instance = true; refresh()
assert(ids()["buff:armor"], "armor on in dungeons")
TO.char.splitProfiles = false; STATE.instance = false; refresh()
assert(ids()["buff:armor"], "one set again when turned off")
TO.char.checksOutside = {}

step("whole raid")
STATE.class = "PRIEST"; SPELLBOOK, FUTURE = {}, {}
LEARN("Power Word: Fortitude"); fire("SPELLS_CHANGED")
STATE.buffs = { ["Power Word: Fortitude"] = 1800 }
STATE.raid = { "raid1", "raid2", "raid3", "raid4", "raid5", "raid6" }; STATE.raidMe = "raid1"
STATE.party = { "party1" }
STATE.partyBuffs = { party1 = { ["Power Word: Fortitude"] = 900 }, raid2 = {}, raid3 = {},
    raid4 = { ["Prayer of Fortitude"] = 900 }, raid5 = {}, raid6 = {} }
refresh()
assertEq(ids()["party:fortitude"], nil, "raid, whole-raid off: only your group (all buffed)")
TO.char.wholeRaid = true; refresh()
local rf = ids()["party:fortitude"]
assertEq(rf and rf.text, "4", "whole raid: four missing (you're skipped)")
assertEq(rf.label, "Power Word: Fortitude (raid)", "labelled raid")
TO.char.wholeRaid = false; STATE.raid = nil; STATE.raidMe = nil; STATE.party = {}

step("mage conjures")
STATE.class = "MAGE"; SPELLBOOK, FUTURE = {}, {}
LEARN("Arcane Intellect", "Conjure Water", "Conjure Food", "Conjure Mana Jade", "Conjure Mana Agate"); fire("SPELLS_CHANGED")
TO.char.checks = {}; TO.char.auto = {}
STATE.buffs = { ["Arcane Intellect"] = 1800 }
STATE.bags = { { id = 601, name = "Conjured Sparkling Water", count = 5,
    tip = "Use: Restores 2934 mana over 27 sec. Must remain seated while drinking." },
    { id = 602, name = "Conjured Sourdough", count = 30, tip = "Use: Restores 874 health over 27 sec. Must remain seated while eating." } }
refresh()
local cw = ids()["conjure:water"]
assertEq(cw and cw.text, "5/20", "conjured water low")
assertEq(cw.action.spell, "Conjure Water", "click conjures water")
assertEq(ids()["conjure:food"], nil, "30 conjured food is enough")
assertEq(TO.char.auto.water, nil, "conjured water isn't auto-tracked (can't buy it)")
assertEq(ids()["conjure:gem"].action.spell, "Conjure Mana Jade", "best mana gem")
table.insert(STATE.bags, { id = 603, name = "Mana Jade", count = 1 }); refresh()
assertEq(ids()["conjure:gem"], nil, "have the gem")

step("healthstones")
STATE.class = "WARLOCK"; SPELLBOOK, FUTURE = {}, {}
LEARN("Demon Skin", "Create Healthstone (Lesser)", "Create Healthstone (Minor)"); fire("SPELLS_CHANGED")
STATE.bags = {}; STATE.buffs = { ["Demon Skin"] = 0 }; STATE.pet = "alive"
refresh()
assertEq(ids().healthstone.action.spell, "Create Healthstone (Lesser)", "warlock: make the best healthstone")
STATE.bags = { { id = 701, name = "Lesser Healthstone", count = 1 } }; refresh()
assertEq(ids().healthstone, nil, "has one")
STATE.class = "WARRIOR"; SPELLBOOK, FUTURE = {}, {}; fire("SPELLS_CHANGED")
STATE.bags = {}; STATE.party = { "party1" }; STATE.partyClass = { party1 = "WARLOCK" }; STATE.partyBuffs = { party1 = {} }
STATE.instance = true; refresh()
local hs = ids().healthstone
assert(hs and hs.detail:find("Ask Name_party1"), "others: ask the warlock in dungeons")
assertEq(hs.action, nil, "nothing to click")
STATE.instance = false; refresh()
assertEq(ids().healthstone, nil, "not outside dungeons")
STATE.partyClass = {}; STATE.party = {}; STATE.pet = nil

step("copy another character")
TO.db.chars["Alt - Forever"] = { class = "PRIEST", settings = { checks = { ["buff:fortitude"] = false },
    custom = { { name = "Morning Glory Dew", min = 15 } }, blessings = { WARRIOR = "Kings" }, statFocus = "spi",
    auto = { food = { name = "X", id = 1, min = 3 } } } }
local others = TO:OtherCharacters()
assertEq(#others >= 1 and others[1].key, "Alt - Forever", "other character listed")
for _, o in ipairs(others) do assert(o.key ~= TO:CharacterKey(), "you're not in the list") end
assert(TO:CopySettingsFrom("Alt - Forever"), "copied")
assertEq(TO.char.checks["buff:fortitude"], false, "checks copied")
assertEq(TO.char.custom[1].name, "Morning Glory Dew", "own items copied")
assertEq(TO.char.blessings.WARRIOR, "Kings", "blessings copied")
assertEq(TO.char.auto.food, nil, "auto picks not copied (re-picked from your bags)")
TO.char.custom[1].min = 99
assertEq(TO.db.chars["Alt - Forever"].settings.custom[1].min, 15, "a copy, not shared")
assertEq(TO:CopySettingsFrom(TO:CharacterKey()), false, "can't copy yourself")
TO.char.checks = {}; TO.char.custom = {}; TO.char.blessings = {}; TO.char.statFocus = nil
TO.db.chars["Alt - Forever"] = nil

step("vendor restock and repair")
STATE.class = "PRIEST"; SPELLBOOK, FUTURE = {}, {}
LEARN("Prayer of Fortitude", "Levitate"); fire("SPELLS_CHANGED")
TO.char.checks = {}; TO.char.auto = {}
STATE.bags = { { id = 801, name = "Sacred Candle", count = 4 },
    { id = 802, name = "Morning Glory Dew", count = 12, tip = "Requires Level 45\nUse: Restores 2934 mana over 30 sec. Must remain seated while drinking." } }
TO:AddCustom("Morning Glory Dew", 20)
STATE.merchant = {
    { name = "Sacred Candle", price = 500 },
    { name = "Light Feather", price = 10 },
    { name = "Morning Glory Dew", price = 400, stack = 5 },
    { name = "Fancy Thing", price = 1, extended = true },
}
STATE.repairCost = 12345
BOUGHT = {}; REPAIRED = false
-- What the vendor sells for gold; things you can't buy (or that cost something else) are left out
STATE.merchant[5] = { name = "Locked Thing", price = 1, purchasable = false }
local sold = {}
for _, m in ipairs(TO:MerchantItems()) do sold[#sold + 1] = m.index .. ":" .. m.name .. ":" .. m.price .. ":" .. m.stack end
assertEq(table.concat(sold, " "), "1:Sacred Candle:500:1 2:Light Feather:10:1 3:Morning Glory Dew:400:5", "vendor items read")
STATE.merchant[5] = nil
fire("MERCHANT_SHOW")
local vp = TO.vendor
assert(vp and vp.__shown, "restock panel shown")
local plan = vp.plan
local byName = {}
for _, row in ipairs(plan) do byName[row.name] = row end
assertEq(byName["Sacred Candle"].count, 6, "candles: 6 to reach 10")
assertEq(byName["Light Feather"].count, 5, "light feathers: 5")
assertEq(byName["Morning Glory Dew"].lots, 2, "dew sold in 5s: 2 stacks for 8 needed")
assertEq(byName["Morning Glory Dew"].count, 10, "dew: 10 bought")
assertEq(byName["Fancy Thing"], nil, "special-currency items skipped")
-- Untick feathers, then Restock
for _, r in ipairs(vp.rows) do
    if r.row and r.row.name == "Light Feather" then r.__scripts.OnClick(r) end
end
vp.buy.__scripts.OnClick(vp.buy)
local got = table.concat(BOUGHT, " ")
assert(got:find("Sacred Candle:6"), "candles bought in one batch: " .. got)
assert(not got:find("Light Feather"), "unticked row skipped")
assert(select(2, got:gsub("Morning Glory Dew:nil", "")) == 2, "dew bought one stack at a time: " .. got)
vp.repair.__scripts.OnClick(vp.repair)
assertEq(REPAIRED, true, "repair all")
-- Not enough money
BOUGHT = {}; STATE.money = 100
TO:BuyRestock({ { index = 1, name = "Sacred Candle", lots = 6, count = 6, cost = 3000, stack = 1 } })
assertEq(#BOUGHT, 0, "can't afford: nothing bought")
STATE.money = 100000
-- Turned off
TO.char.restockAtVendor, TO.char.repairAtVendor = false, false
TO:UpdateVendorPanel()
assertEq(vp.__shown, false, "hidden when both are off")
TO.char.restockAtVendor, TO.char.repairAtVendor = true, true
fire("MERCHANT_CLOSED")
assertEq(vp.__shown, false, "hidden when the vendor closes")
TO:RemoveCustom("Morning Glory Dew"); STATE.merchant = {}; STATE.repairCost = 0; STATE.bags = {}
step("review fixes")
-- Unticked rows stay unticked when the list refreshes
STATE.class = "PRIEST"; SPELLBOOK, FUTURE = {}, {}
LEARN("Prayer of Fortitude", "Levitate"); fire("SPELLS_CHANGED")
TO.char.checks, TO.char.checksOutside, TO.char.auto = {}, {}, {}
STATE.level = 60; STATE.bags = {}; STATE.money = 100000
STATE.merchant = { { name = "Sacred Candle", price = 500 }, { name = "Holy Candle", price = 300 },
    { name = "Light Feather", price = 10 } }
fire("MERCHANT_SHOW")
local vp = TO.vendor
for _, r in ipairs(vp.rows) do
    if r.row and r.row.name == "Light Feather" then r.__scripts.OnClick(r) end
end
fire("BAG_UPDATE_DELAYED")
local fe
for _, r in ipairs(vp.rows) do if r.row and r.row.name == "Light Feather" then fe = r end end
assertEq(fe:IsOn(), false, "switching a row off survives a refresh")
BOUGHT = {}; vp.buy.__scripts.OnClick(vp.buy)
assert(not table.concat(BOUGHT, " "):find("Light Feather"), "unticked row not bought after a refresh")
-- Reagent rank by level
local names = {}
for _, row in ipairs(vp.plan) do names[row.name] = true end
assert(names["Sacred Candle"] and not names["Holy Candle"], "level 60: Sacred Candles")
STATE.level = 50; fire("MERCHANT_SHOW")
names = {}
for _, row in ipairs(TO.vendor.plan) do names[row.name] = true end
assert(names["Holy Candle"] and not names["Sacred Candle"], "level 50: Holy Candles")
-- Restock uses the dungeon set even with separate outside checks
TO.char.splitProfiles = true; TO:SetEnabled("reagent:candle", false, true); STATE.instance = false
fire("MERCHANT_SHOW")
names = {}
for _, row in ipairs(TO.vendor.plan) do names[row.name] = true end
assert(names["Holy Candle"], "candles still restocked (dungeon set)")
TO.char.splitProfiles = false; TO.char.checksOutside = {}
-- Only shown rows are bought
STATE.merchant = {}
for i = 1, 16 do STATE.merchant[i] = { name = "Thing " .. i, price = 1 } end
for i = 1, 16 do TO:AddCustom("Thing " .. i, 1) end
fire("MERCHANT_SHOW")
assertEq(#TO.vendor.plan, 12, "plan capped to the rows shown")
for i = 1, 16 do TO:RemoveCustom("Thing " .. i) end
fire("MERCHANT_CLOSED"); STATE.merchant = {}
-- Mana gems aren't tracked as mana potions
STATE.class = "MAGE"; SPELLBOOK, FUTURE = {}, {}; LEARN("Conjure Mana Citrine"); fire("SPELLS_CHANGED")
TO.char.auto = {}; STATE.level = 60
STATE.bags = { { id = 901, name = "Mana Citrine", count = 1, tip = "Use: Restores 775 to 925 mana." },
    { id = 902, name = "Greater Mana Potion", count = 3, tip = "Requires Level 41\nUse: Restores 700 to 900 mana." } }
refresh()
assertEq(TO.char.auto.mana.name, "Greater Mana Potion", "mana gem isn't the mana potion")
-- Stat food Min survives a stat change
local EAT2 = " Must remain seated while eating."
STATE.class = "WARRIOR"; TO.char.auto = {}
STATE.bags = { { id = 911, name = "Spiced Wolf Meat", count = 3, tip = "Use: Restores 61 health over 15 sec." .. EAT2
    .. " If you spend at least 10 seconds eating you will become well fed and gain 2 Stamina and Spirit for 15 min." } }
refresh()
TO.char.auto.statfood.min = 25
TO:SetStatFocus("spi"); refresh()
assertEq(TO.char.auto.statfood.min, 25, "your stat food Min is kept")
TO:SetStatFocus(nil); TO.char.autoMins = {}
-- Arcane Intellect isn't asked for on Warriors
STATE.class = "MAGE"; SPELLBOOK, FUTURE = {}, {}; LEARN("Arcane Intellect"); fire("SPELLS_CHANGED")
STATE.buffs = { ["Arcane Intellect"] = 1800 }; STATE.bags = {}
STATE.party = { "party1", "party2" }; STATE.partyClass = { party1 = "WARRIOR", party2 = "PRIEST" }
STATE.partyBuffs = { party1 = {}, party2 = {} }
refresh()
local ai = ids()["party:intellect"]
assertEq(ai and ai.text, "1", "only the priest needs Intellect")
assertEq(ai.action.unit, "party2", "click buffs the priest")
STATE.party = {}; STATE.partyClass = {}; STATE.level = nil
step("header right-click menu")
local items = {}
MenuUtil = { CreateContextMenu = function(owner, fn)
    items = {}
    local root = { CreateTitle = function(_, t) items[#items + 1] = { kind = "title", text = t } end,
        CreateCheckbox = function(_, t, isSel, onSel) items[#items + 1] = { kind = "check", text = t, isSel = isSel, onSel = onSel } end,
        CreateButton = function(_, t, fn2) items[#items + 1] = { kind = "button", text = t, fn = fn2 } end }
    fn(owner, root)
end }
local header
for _, f in ipairs(ALL_FRAMES) do
    if f.__scripts.OnMouseUp and f.__scripts.OnDragStart and f.__parent == TO.box then header = f end
end
assert(header, "header found")
TO.char.locked = false
header.__scripts.OnMouseUp(header, "RightButton")
assertEq(items[1].text, "ToppedOff Forever", "menu title")
assertEq(items[2].text, "Lock", "lock checkbox")
assertEq(items[2].isSel(), false, "unlocked")
items[2].onSel()
assertEq(TO.char.locked, true, "locked from the menu")
assertEq(items[3].text, "Settings", "settings button")
if TO.config and TO.config:IsShown() then TO:OpenConfig() end
items[3].fn()
assertEq(TO.config.__shown, true, "settings opened")
items[3].fn()
assertEq(TO.config.__shown, true, "Settings again keeps it open")
TO:OpenConfig(); TO:SetLocked(false); MenuUtil = nil
step("priest racial buffs")
STATE.class = "PRIEST"; SPELLBOOK, FUTURE = {}, {}
LEARN("Power Word: Fortitude", "Inner Fire", "Shadowguard", "Fear Ward"); fire("SPELLS_CHANGED")
TO.char.checks = {}; STATE.party = {}; STATE.bags = {}
STATE.buffs = { ["Power Word: Fortitude"] = 1800, ["Inner Fire"] = 600 }
refresh()
assertEq(ids()["buff:shadowguard"].action.spell, "Shadowguard", "Troll priest: Shadowguard missing")
assertEq(ids()["buff:touchweak"], nil, "no Touch of Weakness if not learned")
assertEq(ids()["buff:fearward"], nil, "Fear Ward off by default")
STATE.buffs.Shadowguard = 400; refresh()
assertEq(ids()["buff:shadowguard"], nil, "Shadowguard up")
-- Options list only the racials you have
if not (TO.config and TO.config:IsShown()) then TO:OpenConfig() end
TO:ShowOptionsTab("buffs")
local sawTouch, sawGuard = false, false
for _, f in ipairs(ALL_FRAMES) do
    if f.__kind == "FontString" and f:IsVisible() and f.__text then
        if f.__text:find("^Touch of Weakness") then sawTouch = true end
        if f.__text:find("^Shadowguard") then sawGuard = true end
    end
end
assert(sawGuard and not sawTouch, "only learned racial buffs listed")
TO:OpenConfig()
step("recipes aren't tracked")
STATE.class = "WARRIOR"; SPELLBOOK, FUTURE = {}, {}; fire("SPELLS_CHANGED")
TO.char.checks, TO.char.auto, TO.char.autoMins = {}, {}, {}
STATE.level = 10; STATE.buffs = {}
STATE.bags = { { id = 950, name = "Recipe: Minor Discolored Healing Potion", count = 1,
    tip = "Use: Teaches you how to make Minor Discolored Healing Potion.\nMinor Discolored Healing Potion\nUse: Restores 70 to 90 health." } }
-- An older version already picked it
TO.char.auto.healing = { name = "Recipe: Minor Discolored Healing Potion", id = 950, score = 80, min = 5 }
refresh()
assertEq(TO.char.auto.healing, nil, "recipe dropped from healing potions")
assertEq(ids()["auto:healing"], nil, "no recipe icon")
assertEq(TO.char.autoMins.healing, 5, "your Min kept")
table.insert(STATE.bags, { id = 951, name = "Minor Healing Potion", count = 3, tip = "Use: Restores 70 to 90 health." })
refresh()
assertEq(TO.char.auto.healing.name, "Minor Healing Potion", "the real potion is tracked")
-- Tracked recipe no longer in bags: dropped too
TO.char.auto.healing = { name = "Recipe: Something", id = 999, score = 80, min = 5 }
refresh()
assertEq(TO.char.auto.healing.name, "Minor Healing Potion", "recipe out of bags dropped")
STATE.bags = {}; STATE.level = nil; TO.char.auto = {}; TO.char.autoMins = {}
step("gear isn't tracked")
STATE.class = "PRIEST"; SPELLBOOK, FUTURE = {}, {}; fire("SPELLS_CHANGED")
TO.char.checks, TO.char.auto, TO.char.autoMins = {}, {}, {}
STATE.level = 30; STATE.buffs = {}
local bucketTip = "Held In Off-hand\nUse: Restores 1344 mana over 24 sec. Must remain seated while drinking."
-- In your bags: an off-hand with a drink effect, and real water that restores less
STATE.bags = {
    { id = 970, name = "Skum's Bucket", count = 1, tip = bucketTip, equipLoc = "INVTYPE_HOLDABLE" },
    { id = 971, name = "Melon Juice", count = 12, tip = "Use: Restores 835 mana over 24 sec. Must remain seated while drinking." },
}
refresh()
assertEq(TO.char.auto.water.name, "Melon Juice", "gear skipped, real water tracked")
-- Only the bucket: nothing tracked
STATE.bags = { STATE.bags[1] }; TO.char.auto = {}
refresh()
assertEq(TO.char.auto.water, nil, "gear alone isn't water")
assertEq(ids()["auto:water"], nil, "no water icon for gear")
-- An older version already picked it, and it's equipped now (not in your bags)
STATE.bags = {}; STATE.gear = { [970] = "INVTYPE_HOLDABLE" }
TO.char.auto.water = { name = "Skum's Bucket", id = 970, score = 1344, min = 20 }
refresh()
assertEq(TO.char.auto.water, nil, "equipped gear dropped from water")
assertEq(ids()["auto:water"], nil, "no icon for dropped gear")
assertEq(TO.char.autoMins.water, 20, "your Min kept")
-- Real water you ran out of is kept while you carry no other
TO.char.auto.water = { name = "Melon Juice", id = 971, score = 835, min = 20 }
refresh()
assertEq(TO.char.auto.water.name, "Melon Juice", "water you ran out of is kept, with nothing else to drink")
STATE.bags = {}; STATE.gear = nil; STATE.level = nil; TO.char.auto = {}; TO.char.autoMins = {}
step("picked stat food is strict")
STATE.class = "DRUID"; SPELLBOOK, FUTURE = {}, {}; fire("SPELLS_CHANGED")
TO.char.checks, TO.char.auto, TO.char.autoMins = {}, {}, {}
STATE.level = 20; STATE.buffs = {}; STATE.talents = nil
STATE.bags = { { id = 960, name = "Spiced Wolf Meat", count = 8, tip = "Use: Restores 58 health over 18 sec."
    .. " Must remain seated while eating. If you spend at least 10 seconds eating you will become well fed and gain 1 Agility for 15 min." } }
TO:SetStatFocus("agi"); refresh()
assertEq(TO.char.auto.statfood.name, "Spiced Wolf Meat", "Agility picked: Agility food tracked")
TO:SetStatFocus("sta"); refresh()
assertEq(TO.char.auto.statfood, nil, "Stamina picked, only Agility food: nothing tracked")
assertEq(ids()["auto:statfood"], nil, "no stat food icon")
TO:SetStatFocus(nil); refresh()
assertEq(TO.char.auto.statfood.name, "Spiced Wolf Meat", "Automatic falls back to any stat food")
STATE.bags = {}; STATE.level = nil; TO.char.auto = {}
step("passive spells need no reminder")
-- On Forever, Omen of Clarity is a passive: it's in the spellbook, always on, and can't be cast
STATE.class = "DRUID"; SPELLBOOK, FUTURE = {}, {}
TO.char.checks = {}; STATE.buffs = {}
LEARN("Mark of the Wild", "Omen of Clarity")
fire("SPELLS_CHANGED"); refresh()
assert(ids()["buff:omen"], "castable Omen of Clarity (the classic one): reminded when it's missing")
assert(ids()["buff:mark"] or ids()["buff:motw"] or ids()["buff:wild"], "Mark of the Wild reminder")
PASSIVE["Omen of Clarity"] = true
fire("SPELLS_CHANGED"); refresh()
assertEq(ids()["buff:omen"], nil, "passive Omen of Clarity: no reminder")
assertEq(TO:Knows("Omen of Clarity"), true, "it's still a spell you have")
local markStill = false
for id in pairs(ids()) do if id:find("^buff:") then markStill = true end end
assert(markStill, "the castable buffs are still checked")
SlashCmdList.TOPPEDOFFFOREVER("check")
assert(lastLog("Omen of Clarity: passive, always on"), "/topoff check says it's passive, not \"not learned\"")
local function optionsRow(text)
    for _, f in ipairs(ALL_FRAMES) do
        if f.isSwitch and f:IsVisible() and f.label and f.label:GetText() and f.label:GetText():find(text, 1, true) then
            return f
        end
    end
end
if not (TO.config and TO.config:IsShown()) then TO:OpenConfig() end
TO:ShowOptionsTab("buffs")
assert(optionsRow("Mark of the Wild"), "the options list your castable buffs")
assertEq(optionsRow("Omen of Clarity"), nil, "and leave out the passive one")
TO:OpenConfig()
-- A passive that needs a reagent still gets its reagent check (Reincarnation and Ankhs)
STATE.class = "SHAMAN"; SPELLBOOK, FUTURE = {}, {}
TO.char.checks = {}; STATE.bags = {}
LEARN("Reincarnation"); PASSIVE["Reincarnation"] = true
fire("SPELLS_CHANGED"); refresh()
assertEq(ids()["reagent:ankh"] and ids()["reagent:ankh"].text, "0/1", "passive Reincarnation still needs an Ankh")
PASSIVE = {}; SPELLBOOK, FUTURE = {}, {}; STATE.class = "DRUID"; TO.char.checks = {}
fire("SPELLS_CHANGED"); refresh()
step("moving the window and combat")
local dragHeader
for _, f in ipairs(ALL_FRAMES) do
    if f.__scripts.OnMouseUp and f.__scripts.OnDragStart and f.__parent == TO.box then dragHeader = f end
end
assert(dragHeader, "header found")
TO.char.locked = false
-- Out of combat: a drag moves the window and saves where it ends up
TO.main.__left, TO.main.__top = 300, 400
dragHeader.__scripts.OnDragStart(dragHeader)
assertEq(TO.main.__moving, true, "drag starts out of combat")
dragHeader.__scripts.OnDragStop(dragHeader)
assertEq(TO.main.__moving, false, "drag ends")
assertEq(TO.char.point[3], 300, "position saved")
-- In combat: dragging touches nothing protected, and says why
COMBAT = true; BLOCKED = {}
dragHeader.__scripts.OnDragStart(dragHeader)
assert(LOG[#LOG]:find("can't be moved in combat"), "says why it won't move")
dragHeader.__scripts.OnDragStop(dragHeader)
assertEq(#BLOCKED, 0, "dragging in combat touched protected things: " .. table.concat(BLOCKED, ", "))
assertEq(TO.main.__moving, false, "no drag in combat")
COMBAT = false; fire("PLAYER_REGEN_ENABLED"); tick()
-- Combat starts in the middle of a drag: the window is dropped and saved before lockdown
TO.main.__left, TO.main.__top = 500, 600
dragHeader.__scripts.OnDragStart(dragHeader)
fire("PLAYER_REGEN_DISABLED")
assertEq(TO.main.__moving, false, "drag ended as combat starts")
assertEq(TO.char.point[3], 500, "position saved as combat starts")
COMBAT = true; BLOCKED = {}
dragHeader.__scripts.OnDragStop(dragHeader)
assertEq(#BLOCKED, 0, "releasing the mouse in combat touched protected things: " .. table.concat(BLOCKED, ", "))
-- Locked: no drag
COMBAT = false; fire("PLAYER_REGEN_ENABLED"); tick()
TO.char.locked = true
dragHeader.__scripts.OnDragStart(dragHeader)
assertEq(TO.main.__moving, false, "locked window doesn't move")
TO.char.locked = false; TO.main.__left, TO.main.__top = nil, nil
step("blocked-action report")
local mark = #LOG
fire("ADDON_ACTION_FORBIDDEN", "ToppedOffForever", "UseContainerItem()")
assert(LOG[#LOG]:find("WoW blocked UseContainerItem"), "names the blocked function")
fire("ADDON_ACTION_FORBIDDEN", "SomeOtherAddon", "Foo()")
assert(not LOG[#LOG]:find("Foo"), "other addons ignored")
step("hidden auras don't error")
STATE.class = "DRUID"; SPELLBOOK, FUTURE = {}, {}
LEARN("Mark of the Wild", "Thorns"); fire("SPELLS_CHANGED")
TO.char.checks = {}; STATE.bags = {}; STATE.party = { "party1", "party2" }
STATE.partyClass = {}; STATE.partyBuffs = { party1 = { ["Mark of the Wild"] = 900 }, party2 = { ["Thorns"] = 500 } }
STATE.buffs = { ["Mark of the Wild"] = 1800, ["Thorns"] = 500 }
refresh()
local th = ids()["party:thorns"]
assertEq(th and th.text, "1", "Thorns on the party: one missing")
assertEq(th.action.unit, "party1", "click thorns the one missing it")
STATE.aurasLocked = true
refresh()   -- must not error
assertEq(TO.buffs["thorns"] ~= nil, true, "last readable buffs kept")
assertEq(ids()["party:thorns"], nil, "party auras hidden: no guessing")
STATE.aurasLocked = false; STATE.party = {}
step("Thorns only on tanks")
STATE.party = { "party1", "party2", "party3" }; STATE.partyClass = {}; STATE.roles = { party2 = "TANK" }
STATE.partyBuffs = { party1 = { ["Mark of the Wild"] = 900 }, party2 = { ["Mark of the Wild"] = 900 },
    party3 = { ["Mark of the Wild"] = 900 } }
STATE.buffs = { ["Mark of the Wild"] = 1800 }
TO.char.thornsTankOnly = false; refresh()
assertEq(ids()["party:thorns"] and ids()["party:thorns"].text, "3", "setting off: everyone missing Thorns counts")
assertEq(ids()["buff:thorns"] ~= nil, true, "setting off: your own Thorns reminder shows")
TO.char.thornsTankOnly = true; refresh()
local tth = ids()["party:thorns"]
assertEq(tth and tth.text, "1", "tanks only: just the tank counts")
assertEq(tth.action.unit, "party2", "click puts Thorns on the tank")
assertEq(ids()["buff:thorns"], nil, "tanks only: no Thorns on yourself when you aren't the tank")
assertEq(ids()["party:motw"], nil, "other party buffs aren't affected (all have Mark)")
STATE.roles = { player = "TANK" }; refresh()
assertEq(ids()["buff:thorns"] ~= nil, true, "you're the tank: your own Thorns reminder shows")
assertEq(ids()["party:thorns"], nil, "no other tanks: no party Thorns reminder")
STATE.roles = { party2 = "TANK" }; STATE.partyBuffs.party2["Thorns"] = 600; refresh()
assertEq(ids()["party:thorns"], nil, "the tank has Thorns: nothing to do")
TO.char.thornsTankOnly = false; STATE.roles = {}; STATE.party = {}; STATE.buffs = {}
step("errors reported once")
local reported = 0
geterrorhandler = function() return function() reported = reported + 1 end end
local real = TO.CheckDurability
TO.CheckDurability = function() error("boom") end
refresh(); refresh(); refresh()
assertEq(reported, 1, "same error reported once")
TO.CheckDurability = real; geterrorhandler = nil
refresh()
step("stat food: Automatic falls back to any stat food, even one that loads late")
STATE.class = "PALADIN"; STATE.level = 30; STATE.talents = nil; STATE.roles = {}; STATE.buffs = {}
TO.char.auto = {}; TO.char.statFocus = nil
STATE.uncached = { [130] = true }
STATE.bags = {
    { id = 130, name = "Spiced Wolf Meat", count = 7, tip = "Use: Restores 58 health over 18 sec. Must remain seated while eating."
        .. " If you spend at least 10 seconds eating you will become well fed and gain 1 Agility for 15 min."
        .. " Additionally, experience gained from kills is increased by 5%. (1 Sec Cooldown)" },
}
refresh()
assertEq(TO:AutoStatPriority()[1], "sta", "paladin with no role: Stamina first")
assertEq(TO.char.auto.statfood, nil, "not loaded yet: not judged")
assertEq(STATE.requested and STATE.requested[130], true, "asked the game to load it")
STATE.uncached = nil
fire("GET_ITEM_INFO_RECEIVED", 130, true)
tick()
assertEq(TO.char.auto.statfood and TO.char.auto.statfood.name, "Spiced Wolf Meat", "Agility food is the fallback for Stamina")
step("supplies are found after a fresh login, when their tooltips fill in late")
-- Right after logging in, the game has the items but not yet the text of what
-- they do ("Use: ..."). They mustn't be written off as nothing.
STATE.class = "PRIEST"; STATE.level = 20; STATE.buffs = {}; STATE.uncached = nil
TO.char.auto = {}; TO.char.custom = {}; TO.char.customAlways = true
STATE.bags = {
    { id = 150, name = "Lesser Healing Potion", count = 1, tip = "Requires Level 3\nUse: Restores 140 to 180 health." },
    { id = 151, name = "Minor Healing Potion", count = 4, tip = "Use: Restores 70 to 90 health." },
    { id = 152, name = "Lesser Mana Potion", count = 1, tip = "Requires Level 14\nUse: Restores 140 to 180 mana." },
    { id = 153, name = "Melon Juice", count = 25, tip = "Requires Level 15\nUse: Restores 835 mana over 27 sec. Must remain seated while drinking." },
    { id = 154, name = "Strange Dust", count = 3, tip = "Crafting Reagent" },
}
-- 1. The game says the use text is still loading: wait for it
STATE.spellsLoading = { [150] = true, [151] = true, [152] = true, [153] = true }
refresh()
assertEq(TO.char.auto.healing, nil, "not judged while its use text is loading")
assertEq(STATE.requestedSpells and STATE.requestedSpells[50150], true, "asked the game to load it")
STATE.spellsLoading = nil
FAKE_TIME = FAKE_TIME + 5; tick()   -- (nothing announces it; the bags are looked at every few seconds)
assertEq(TO.char.auto.healing and TO.char.auto.healing.name, "Lesser Healing Potion", "found once it has loaded")
assertEq(TO.char.auto.mana and TO.char.auto.mana.name, "Lesser Mana Potion", "mana potion too")
assertEq(TO.char.auto.water and TO.char.auto.water.name, "Melon Juice", "and water")
-- 2. The game says everything is loaded, but the tooltip is still missing that line
TO.char.auto = {}
STATE.bags[1].id, STATE.bags[2].id, STATE.bags[3].id, STATE.bags[4].id = 160, 161, 162, 163   -- (items not seen before)
STATE.thinTooltips = { [160] = true, [161] = true, [162] = true, [163] = true }
refresh()
assertEq(TO.char.auto.healing, nil, "nothing to go on yet")
STATE.thinTooltips = nil
FAKE_TIME = FAKE_TIME + 5; tick()
assertEq(TO.char.auto.healing and TO.char.auto.healing.name, "Lesser Healing Potion", "found once the tooltip is complete")
assertEq(TO.char.auto.water and TO.char.auto.water.name, "Melon Juice", "water too")
assertEq(ids()["auto:healing"].text, "1/5", "and shown")
-- An item that really is nothing to track stops being re-read after a while
for _ = 1, 30 do FAKE_TIME = FAKE_TIME + 5; tick() end
STATE.tooltipReads = 0
for _ = 1, 6 do FAKE_TIME = FAKE_TIME + 5; tick() end
assertEq(STATE.tooltipReads, 0, "settled: no tooltip is read again")

step("out of your best potion: the next best in your bags")
STATE.bags[1].count = 0
table.remove(STATE.bags, 1)   -- you drank the Lesser Healing Potion
refresh()
assertEq(TO.char.auto.healing.name, "Minor Healing Potion", "the slot is now the best potion you still carry")
assertEq(ids()["auto:healing"].label, "Minor Healing Potion", "and that's the one shown")
assertEq(ids()["auto:healing"].text, "4/5", "with its count")
assertEq(ids()["auto:healing"].action.use, "item:161", "and used when you click")
TO.db.shown = true; TO.db.hideInCombat = true; TO.db.combatBar = true; TO.db.onlyInInstance = false
TO:ApplySettings(); refresh()
assertEq(TO.combat.buttons[1]:GetAttribute("item"), "item:161", "the combat bar has it too")
-- You also track Minor Healing Potion yourself: it isn't shown a second time
TO:AddCustom("Minor Healing Potion", 5); refresh()
local shownTimes = 0
for _, r in ipairs(TO.reminders) do if r.label == "Minor Healing Potion" then shownTimes = shownTimes + 1 end end
assertEq(shownTimes, 1, "no duplicate icon")
assertEq(ids()["auto:healing"], nil, "(the slot's own icon steps aside for yours)")
TO:RemoveCustom("Minor Healing Potion")
TO.char.customAlways = false

step("combat bar: potions, Healthstone and bandage stay in combat")
STATE.class = "PRIEST"; STATE.level = 40; STATE.buffs = {}; STATE.uncached = nil
TO.db.shown = true; TO.db.hideInCombat = true; TO.db.combatBar = true; TO.db.onlyInInstance = false
TO.char.auto = {}; TO.char.custom = {}
local EAT2 = " Must remain seated while eating."
STATE.bags = {
    { id = 140, name = "Haunch of Meat", count = 12, tip = "Use: Restores 243 health over 21 sec." .. EAT2 },
    { id = 141, name = "Healing Potion", count = 3, tip = "Use: Restores 280 to 360 health." },
    { id = 142, name = "Mana Potion", count = 2, tip = "Use: Restores 280 to 360 mana." },
    { id = 143, name = "Healthstone", count = 1, tip = "Use: Instantly restores 500 health." },
    { id = 144, name = "Heavy Linen Bandage", count = 8, tip = "Use: Heals 114 damage over 6 sec." },
}
TO:ApplySettings(); refresh()
local CB = TO.combat
assertEq(CB.__driver, "[combat] show; hide", "combat bar shows only in combat")
assertEq(CB.count, 4, "healing potion, mana potion, Healthstone, bandage")
local function cbItem(i) return CB.buttons[i]:GetAttribute("item") end
assertEq(cbItem(1), "item:141", "healing potion first")
assertEq(cbItem(2), "item:142", "then mana potion")
assertEq(cbItem(3), "item:143", "then Healthstone")
assertEq(cbItem(4), "item:144", "then bandage")
assertEq(CB.buttons[1]:GetAttribute("type"), "item", "click uses the item")
assertEq(CB.buttons[1].text:GetText(), 3, "count shown")
-- The count must be drawn even with no cooldown running: WoW hides an idle
-- cooldown frame, so the count can't live on it
local function drawnOn(region, button)
    local f = region
    while f and f ~= button do
        if f.__shown == false then return false end
        f = f.__parent
    end
    return f == button
end
for i = 1, CB.count do
    assert(drawnOn(CB.buttons[i].text, CB.buttons[i]), "combat bar count " .. i .. " is hidden with no cooldown running")
end
-- The same size as the reminders' frame, so nothing jumps in and out of combat
assertEq(CB.__size[1], TO.main.__size[1], "combat bar: same width as the reminders")
assertEq(CB.__size[2], TO.main.__size[2], "combat bar: same height as the reminders")
-- In combat: counts update, nothing protected is touched
COMBAT = true; BLOCKED = {}
fire("PLAYER_REGEN_DISABLED")
STATE.bags[2].count = 2
fire("BAG_UPDATE_DELAYED")
STATE.itemCD = { [141] = 1000 }
fire("BAG_UPDATE_COOLDOWN")
tick()
assertEq(#BLOCKED, 0, "combat bar touched protected things in combat: " .. table.concat(BLOCKED, ", "))
assertEq(CB.buttons[1].text:GetText(), 2, "count updates in combat")
table.remove(STATE.bags, 3)   -- drank the last mana potion
fire("BAG_UPDATE_DELAYED")
assert(drawnOn(CB.buttons[1].text, CB.buttons[1]), "count still drawn while the potion is on cooldown")
assert(drawnOn(CB.buttons[3].text, CB.buttons[3]), "count drawn on an item with no cooldown, in combat")
assertEq(CB.buttons[2].text:GetText(), 0, "used up")
assertEq(CB.buttons[2].icon.__desat, true, "used up: greyed out")
COMBAT = false; fire("PLAYER_REGEN_ENABLED"); tick(); STATE.itemCD = nil
assertEq(CB.count, 3, "after combat the bar is rebuilt without the used-up potion")
-- Warriors: no mana potion; settings that turn it off
STATE.class = "WARRIOR"; TO.char.auto = {}; refresh()
for i = 1, CB.count do assert(cbItem(i) ~= "item:142", "warriors don't get mana potions") end
TO.db.combatBar = false; TO:ApplySettings(); refresh()
assertEq(CB.__driver, "hide", "combat bar off")
TO.db.combatBar = true; TO.db.hideInCombat = false; TO:ApplySettings(); refresh()
assertEq(CB.__driver, "hide", "not needed when the reminders stay in combat")
TO.db.hideInCombat = true; STATE.bags = {}; TO:ApplySettings(); refresh()
assertEq(CB.__driver, "hide", "nothing to show")
step("settings changed in combat are applied once")
STATE.class = "WARRIOR"; TO.char.auto = {}; TO.db.combatBar = true; TO.db.hideInCombat = true; refresh()
COMBAT = true; BLOCKED = {}; fire("PLAYER_REGEN_DISABLED")
local updates, realUpdate = 0, TO.Update
TO.Update = function(...) updates = updates + 1 return realUpdate(...) end
for _ = 1, 25 do TO:ApplySettings() end
SlashCmdList.TOPPEDOFFFOREVER("reset")
assert(lastLog("position will reset when combat ends"), "/topoff reset in combat says it waits")
assertEq(updates, 0, "nothing is redrawn in combat")
assertEq(#TO.pending.keys, 3, "one waiting job per kind of change, not one per change")
assertEq(#BLOCKED, 0, "no protected calls in combat: " .. table.concat(BLOCKED, ", "))
COMBAT = false; fire("PLAYER_REGEN_ENABLED")
assertEq(updates, 1, "and redrawn once when combat ends")
assertEq(TO.pending, nil, "nothing left waiting")
TO.Update = realUpdate
-- Jobs run in the order they were first asked for (the frames are built before anything is done to them)
COMBAT = true
local ran = {}
TO:RunOutOfCombat("first", function() ran[#ran + 1] = "first, as asked the first time" end)
TO:RunOutOfCombat("second", function() ran[#ran + 1] = "second" end)
TO:RunOutOfCombat("first", function() ran[#ran + 1] = "first" end)
COMBAT = false; TO:FlushPending()
assertEq(table.concat(ran, ", "), "first, second", "the latest request of each kind, in the order first asked")
SlashCmdList.TOPPEDOFFFOREVER("reset")
assert(lastLog("position reset."), "out of combat it resets right away")

step("each group member's buffs are read once per check")
STATE.class = "DRUID"; SPELLBOOK, FUTURE = {}, {}
LEARN("Mark of the Wild", "Thorns"); fire("SPELLS_CHANGED")
TO.char.checks = {}; STATE.bags = {}; STATE.party = { "party1", "party2" }
STATE.partyClass = {}; STATE.partyBuffs = { party1 = { ["Mark of the Wild"] = 900 }, party2 = { ["Thorns"] = 500 } }
STATE.buffs = { ["Mark of the Wild"] = 1800, ["Thorns"] = 500 }
local reads, realAura = {}, C_UnitAuras.GetAuraDataByIndex
C_UnitAuras.GetAuraDataByIndex = function(unit, i, ...)
    if i == 1 then reads[unit] = (reads[unit] or 0) + 1 end
    return realAura(unit, i, ...)
end
refresh()
assertEq(ids()["party:thorns"] and ids()["party:thorns"].text, "1", "two party buff checks ran")
assertEq(ids()["party:motw"] and ids()["party:motw"].text, "1", "(Mark of the Wild too)")
assertEq(reads.party1, 1, "party1's buffs read once for both checks")
assertEq(reads.party2, 1, "party2's buffs read once for both checks")
assertEq(TO.unitBuffs, nil, "and not kept for the next check")
STATE.partyBuffs.party2["Mark of the Wild"] = 900
refresh()
assertEq(ids()["party:motw"], nil, "the next check reads them afresh")
-- A member whose buffs the game hides is looked at once too, and not guessed at
STATE.hiddenAuras = { party1 = true }; reads = {}
refresh()
assertEq(reads.party1, 1, "hidden buffs: one look")
assertEq(ids()["party:thorns"], nil, "hidden buffs: no guessing")
STATE.hiddenAuras = {}
-- Offline, dead or out of sight: can't be buffed now, so not counted
STATE.partyBuffs = { party1 = {}, party2 = {} }
refresh()
assertEq(ids()["party:motw"].text, "2", "both in reach: both counted")
for _, why in ipairs({ "offline", "dead", "unseen" }) do
    STATE[why] = { party1 = true }
    refresh()
    assertEq(ids()["party:motw"].text, "1", why .. ": not counted")
    assertEq(ids()["party:motw"].action.unit, "party2", why .. ": the click goes to the other one")
    STATE[why] = {}
end
C_UnitAuras.GetAuraDataByIndex = realAura; STATE.party = {}; STATE.partyBuffs = {}

step("a buff that doesn't run out counts, whichever aura is found first")
STATE.class = "WARRIOR"; SPELLBOOK, FUTURE = {}, {}; fire("SPELLS_CHANGED")
TO.char.checks = {}; TO.char.wellFedWhere = "everywhere"; TO.db.warnMinutes = 5
STATE.buffs = { ["Well Fed"] = 0 }
refresh()
assertEq(ids()["wellfed"], nil, "a Well Fed that never expires is not 'running out'")
STATE.buffs = { ["Well Fed"] = 60 }
refresh()
assert(ids()["wellfed"], "one minute left is")
TO.char.elixirs = { { name = "Elixir of Fortitude", auras = { "Health", "Health II" } } }; TO.char.elixirWhere = "everywhere"
for _, both in ipairs({ { 0, 60 }, { 60, 0 } }) do
    STATE.buffs = { ["Health"] = both[1], ["Health II"] = both[2], ["Well Fed"] = 0 }
    refresh()
    assertEq(ids()["elixir:elixir of fortitude"], nil, "elixir aura that never expires, found " .. (both[1] == 0 and "first" or "last"))
end
STATE.buffs = {}; TO.char.wellFedWhere = "instance"; TO.char.elixirs = {}; TO.char.elixirWhere = "instance"

step("a refused read doesn't break the ready check reminder")
STATE.class = "PRIEST"; SPELLBOOK, FUTURE = {}, {}; LEARN("Power Word: Fortitude"); fire("SPELLS_CHANGED")
TO.char.checks = {}; STATE.buffs = {}; refresh()
assert(ids()["buff:fortitude"], "Fortitude is missing")
local realBuild = TO.BuildReminders
TO.BuildReminders = function() error("Auras cannot be accessed") end
local okRemind, errRemind = pcall(TO.Remind, TO, "Ready check")
TO.BuildReminders = realBuild
assert(okRemind, "Remind must not throw: " .. tostring(errRemind))
assert(lastLog("Ready check — missing: .*Fortitude"), "and it reports the last check instead")

step("buffs hidden from the first look: no error and no guessing")
local lastList, lastBuffs, hiddenErrors = TO.reminders, TO.buffs, 0
TO.buffs, TO.errorsSeen = nil, nil
geterrorhandler = function() return function() hiddenErrors = hiddenErrors + 1 end end
STATE.aurasLocked = true
refresh()
assertEq(hiddenErrors, 0, "no error when your buffs have never been readable")
assertEq(TO.reminders, lastList, "the reminders are left as they were")
STATE.aurasLocked = false; geterrorhandler = nil
refresh()
assert(TO.buffs and TO.reminders ~= lastList, "and checked again once the game shows them")

step("option tooltips")
STATE.class = "PALADIN"; SPELLBOOK, FUTURE = {}, {}
LEARN("Blessing of Might", "Blessing of Wisdom", "Seal of Righteousness", "Seal of the Crusader"); fire("SPELLS_CHANGED")
TO.char.checks = {}; TO.char.splitProfiles = false; MenuUtil = nil
STATE.bags = {}; TO.char.auto = {}; refresh()
TO:AddCustom("Healing Potion", 3)
if not (TO.config and TO.config:IsShown()) then TO:OpenConfig() end
-- The widgets of the list that's showing
local function listWidgets() return TO.config.lists[TO.optionsTab].child.__children end
local function kindOf(w)
    if w.isSwitch then return "switch" end
    if w.__kind == "EditBox" then return "box" end
    if w.__kind == "Button" then return rawget(w, "keys") and "choice" or "button" end
    return w.__kind
end
local function shownText(w) return w.label and w.label:GetText() or w.__text or "" end
local tipLines
rawset(GameTooltip, "AddLine", function(_, text, r, g, b, wrap)
    tipLines[#tipLines + 1] = text .. (r and (" [" .. r .. g .. b .. (wrap and " wrap" or "") .. "]") or "")
end)
local function hover(kind, text)   -- every tooltip of the visible widgets with this text, top to bottom
    local found, shown = {}, nil
    for _, w in ipairs(listWidgets()) do
        if kindOf(w) == kind and w:IsVisible() and shownText(w):find(text, 1, true) then
            tipLines = {}
            GameTooltip.__shown = false
            if w.__scripts.OnEnter then w.__scripts.OnEnter(w) end
            shown = GameTooltip.__shown
            if w.__scripts.OnLeave then w.__scripts.OnLeave(w) end
            assertEq(GameTooltip.__shown, false, text .. ": tooltip hidden when the mouse leaves")
            found[#found + 1] = { y = w.__pos[2], tip = table.concat(tipLines, " / ") }
        end
    end
    table.sort(found, function(x, y) return x.y > y.y end)
    for i, f in ipairs(found) do found[i] = f.tip end
    return table.concat(found, " || "), shown
end
TO:ShowOptionsTab("supplies")
local tipText, tipShown = hover("switch", "Always show food")
assertEq(tipText:find("Always show food, water, potions and your own items / Show them even when you have enough", 1, true), 1, "switch: title, then the tip")
assert(tipText:find("%[111 wrap%]$"), "the tip is white and wraps")
assertEq(tipShown, true, "and the tooltip is shown")
assertEq(hover("switch", "Healing Potion"), "", "a switch without a tip has no tooltip")
assertEq(hover("button", "X"), "Remove / Stop checking Healing Potion. [111 wrap]", "the X says what it does")
assertEq(hover("button", "+"), "Add / Add this item to your list. [111 wrap]", "and so does the +")
assertEq(hover("box", "20"):find("Min / You're reminded when you have fewer than this", 1, true) ~= nil, true, "Min boxes say what Min means")
assertEq(hover("choice", ": "):find("Stat food / Automatic picks food for your role, and falls back to any stat food. Pick a stat", 1, true), 1,
    "stat food choice: title and explanation")
for _, w in ipairs(listWidgets()) do
    if kindOf(w) == "button" and w:IsVisible() then
        assertEq(table.concat(w.__size, "x"), "20x20", shownText(w) .. " button size")
    end
end
-- Hovering a button lights it up, and leaving puts it back
for _, name in ipairs({ "+", "X" }) do
    for _, w in ipairs(listWidgets()) do
        if kindOf(w) == "button" and w:IsVisible() and shownText(w) == name then
            w.__scripts.OnEnter(w)
            local lit = table.concat(w.bg.__color or {}, ",")
            w.__scripts.OnLeave(w)
            assert(lit ~= table.concat(w.bg.__color or {}, ","), name .. " button lights up under the mouse")
        end
    end
end
-- Switches do what they show
local function switch(text)
    for _, f in ipairs(ALL_FRAMES) do
        if f.isSwitch and f:IsVisible() and f.label and (f.label:GetText() or ""):find(text, 1, true) then return f end
    end
end
local function click(w) w.__scripts.OnClick(w) end
local healing = switch("Healing Potion")
assertEq(healing:IsOn(), true, "a check starts on")
click(healing)
assertEq(healing:IsOn(), false, "a click turns the switch off")
assertEq(TO:IsEnabled("custom:healing potion", true), false, "and the check with it")
click(healing)
assertEq(healing:IsOn() and TO:IsEnabled("custom:healing potion", true), true, "and on again")
TO:ShowOptionsTab("general")
local minimap = switch("Show minimap icon")
TO.db.minimap = true; TO:OpenConfig(); TO:OpenConfig()
assertEq(minimap:IsOn(), true, "a display switch shows the saved setting")
click(minimap)
assertEq(TO.db.minimap, false, "and saves a click")
TO:OpenConfig(); TO.db.minimap = true; TO:OpenConfig()   -- changed while the window was closed
assertEq(minimap:IsOn(), true, "reopening the window shows the setting as it is now")
TO:ShowOptionsTab("buffs")
-- A card is as tall as its rows: title, three rows (Blessing, Aura, Righteous Fury), the
-- note about the Warn boxes, padding
local firstCard
for _, w in ipairs(listWidgets()) do
    if w.__kind == "Texture" and w:IsVisible() and w.__pos and w.__pos[2] == 0 and w.__width then firstCard = w end
end
assertEq(firstCard and firstCard.__height, 28 + 3 * 26 + 18 + 6, "a card wraps its rows")
assertEq(hover("choice", "Blessing of Might"):find("Spell to cast / Click to choose which spell the reminder casts. [111 wrap] || Blessing to give Warriors in your party [111 wrap] || Blessing to give ", 1, true), 1,
    "a spell choice, then the blessing choices, which show only their tip")
rawset(GameTooltip, "AddLine", nil)
TO:RemoveCustom("Healing Potion"); TO:OpenConfig()

step("the options lists reuse their rows")
if TO.config and TO.config:IsShown() then TO:OpenConfig() end
MenuUtil = nil
-- Everything a row shows or does, for every visible widget in the list that's showing
local function listState()
    local function text(fs)
        local width = fs.__width ~= 0 and fs.__width or nil   -- 0 = as wide as its text, like one never set
        return table.concat({ tostring(fs.__text), tostring(width), tostring(fs.__justify), tostring(fs.__wrap),
            fs.__tcolor and table.concat(fs.__tcolor, "/") or "-" }, " ")
    end
    local out = {}
    for _, w in ipairs(listWidgets()) do
        if w.label then w.label.__owner = w end
    end
    for _, w in ipairs(listWidgets()) do
        if w.__owner then   -- a switch's label is listed with its switch
            if w:IsVisible() and not w.__owner:IsVisible() then out[#out + 1] = "LABEL LEFT BEHIND " .. tostring(w.__text) end
        elseif w:IsVisible() then
            local scripts = {}
            for k, fn in pairs(w.__scripts) do scripts[#scripts + 1] = k .. ((fn == w.madeEnter or fn == w.madeLeave) and "=own" or "") end
            table.sort(scripts)
            out[#out + 1] = table.concat({ kindOf(w), tostring(w.__point),
                w.__pos and table.concat(w.__pos, ",") or "-",
                w.__size and table.concat(w.__size, "x") or (w.__kind ~= "FontString" and (tostring(w.__width) .. "x" .. tostring(w.__height)) or "-"),
                tostring(w.on), tostring(w.__numeric), tostring(rawget(w, "menuTitle")),
                w.__color and table.concat(w.__color, "/") or "-",
                w.__kind == "FontString" and text(w) or tostring(w.__text),
                w.label and (w.label:IsVisible() and text(w.label) or "LABEL HIDDEN") or "", table.concat(scripts, ",") }, " | ")
        end
    end
    table.sort(out)
    return table.concat(out, "\n")
end
local function freshList(tab)   -- a list with nothing to reuse
    TO.optionsTab = tab
    local list = TO.config.lists[tab].child
    for _, w in ipairs(list.__children) do w:Hide() end
    list.pool = {}
    TO:ShowOptionsTab(tab)
    return listState()
end
TO:OpenConfig()
TO:AddCustom("Healing Potion", 3)
local CLASSES = { "PALADIN", "HUNTER", "MAGE", "WARLOCK", "ROGUE", "DRUID" }
for i, class in ipairs(CLASSES) do
    for _, split in ipairs({ false, true }) do
        for _, t in ipairs(TO.OPTION_TABS) do
            STATE.class = class; TO.char.splitProfiles = split
            local fresh = freshList(t.key)
            -- Then a list whose rows were made for another class and the other profile setting
            STATE.class = CLASSES[i % #CLASSES + 1]; TO.char.splitProfiles = not split
            freshList(t.key)
            STATE.class = CLASSES[(i + 1) % #CLASSES + 1]
            TO:ShowOptionsTab(t.key)
            STATE.class = class; TO.char.splitProfiles = split
            TO:ShowOptionsTab(t.key)
            local reused = listState()
            if reused ~= fresh then   -- say which rows differ
                local seen, diff = {}, {}
                for line in fresh:gmatch("[^\n]+") do seen[line] = (seen[line] or 0) + 1 end
                for line in reused:gmatch("[^\n]+") do
                    if (seen[line] or 0) > 0 then seen[line] = seen[line] - 1 else diff[#diff + 1] = "reused: " .. line end
                end
                for line, n in pairs(seen) do for _ = 1, n do diff[#diff + 1] = "new:    " .. line end end
                error(class .. " " .. t.key .. (split and " (split)" or "") .. ": reused rows differ from new ones\n"
                    .. table.concat(diff, "\n"))
            end
        end
    end
end
TO.char.splitProfiles = false
-- An item added and removed: the rows that shuffled up look like new ones
STATE.class = "MAGE"
local before = freshList("supplies")
TO:AddCustom("Wild Berries", 5); TO:ShowOptionsTab("supplies")
assert(listState() ~= before, "(the added item shows)")
TO:RemoveCustom("Healing Potion"); TO:ShowOptionsTab("supplies")
TO:RemoveCustom("Wild Berries"); TO:AddCustom("Healing Potion", 3); TO:ShowOptionsTab("supplies")
assertEq(listState(), before, "after adding and removing items the list is as it was")
for _, t in ipairs(TO.OPTION_TABS) do TO:ShowOptionsTab(t.key) end
local frames = #ALL_FRAMES
for _ = 1, 3 do
    for _, t in ipairs({ "buffs", "supplies", "more", "profiles", "display", "general" }) do TO:ShowOptionsTab(t) end
    TO:OpenConfig(); TO:OpenConfig()
end
assertEq(#ALL_FRAMES, frames, "opening the window and switching tabs makes no new frames")
-- A list drawn again while you're on it stays where you'd scrolled to; reopening starts at the top
STATE.class = "PALADIN"
TO:ShowOptionsTab("buffs")
local buffsList = TO.config.lists.buffs
assert(buffsList.bar:IsShown(), "a long list gets a scroll bar")
buffsList.__scripts.OnMouseWheel(buffsList, -1); buffsList.__scripts.OnMouseWheel(buffsList, -1)
assertEq(buffsList.__scroll, 80, "the mouse wheel scrolls the list")
TO:RefreshConfig()
assertEq(buffsList.__scroll, 80, "drawn again: still where you were")
TO:ShowOptionsTab("supplies"); TO:ShowOptionsTab("buffs")
assertEq(buffsList.__scroll, 0, "another tab and back: at the top")
buffsList.__scripts.OnMouseWheel(buffsList, -1)
TO:OpenConfig(); TO:OpenConfig()
assertEq(buffsList.__scroll, 0, "closed and reopened: at the top")
for _ = 1, 40 do buffsList.__scripts.OnMouseWheel(buffsList, -1) end
local _, deepest = buffsList.bar:GetMinMaxValues()
assertEq(buffsList.__scroll, deepest, "it stops at the bottom")
TO:ShowOptionsTab("profiles")
assertEq(TO.config.lists.profiles.bar:IsShown(), false, "a short list has no scroll bar")
TO:RemoveCustom("Healing Potion"); TO:OpenConfig()

step("a damaged settings file falls back to defaults")
local savedDB, savedChar = ToppedOffForeverDB, ToppedOffForeverCharDB
ToppedOffForeverDB = "oops"
ToppedOffForeverCharDB = { checks = 7, customAlways = "yes", prefs = "x", elixirs = { 5, { name = "Elixir of the Mongoose" }, { name = false } },
    auto = { food = 3, water = { name = "Spring Water", min = 4 } },
    custom = { "junk", { name = 5, min = 2 }, { name = "Sacred Candle", min = "7" }, { name = "Rune of Portals" } } }
fire("ADDON_LOADED", ADDON)
assertEq(type(TO.db), "table", "a settings file that isn't a table is replaced")
assertEq(TO.db.iconSize, 40, "with the defaults")
assertEq(type(TO.char.checks), "table", "a wrong-typed table is replaced")
assertEq(TO.char.customAlways, true, "a wrong-typed setting gets its default")
assertEq(type(TO.char.prefs), "table", "(every one of them)")
assertEq(#TO.char.elixirs, 1, "elixirs that can't be used are dropped")
assertEq(TO.char.elixirs[1].name, "Elixir of the Mongoose", "and the good one kept")
assertEq(#TO.char.custom, 2, "list entries that can't be used are dropped")
assertEq(TO.char.custom[1].name .. " " .. TO.char.custom[1].min, "Sacred Candle 7", "a Min saved as text is read as a number")
assertEq(TO.char.custom[2].min, 20, "a missing Min gets the Add box's default")
assertEq(TO.char.auto.food, nil, "a damaged auto-tracked item is dropped")
assertEq(TO.char.auto.water.name, "Spring Water", "good ones are kept")
STATE.class = "PRIEST"; STATE.bags = {}
refresh()   -- and the checks run on what's left
assertEq(ids()["custom:sacred candle"] and ids()["custom:sacred candle"].text, "0/7", "the repaired item is checked")
ToppedOffForeverDB, ToppedOffForeverCharDB = savedDB, savedChar
fire("ADDON_LOADED", ADDON)
refresh()

step("dungeons and raids: a choice for Well Fed, elixirs and Soulstone")
-- Saves from before 1.20.0 had true/false "Only in dungeons and raids" switches
savedDB, savedChar = ToppedOffForeverDB, ToppedOffForeverCharDB
ToppedOffForeverCharDB = { wellFedInstanceOnly = false, elixirInstanceOnly = true }
fire("ADDON_LOADED", ADDON)
assertEq(TO.char.wellFedWhere, "everywhere", "a switch that was off: everywhere")
assertEq(TO.char.elixirWhere, "instance", "one that was on: dungeons and raids")
assertEq(TO.char.soulstoneWhere, "instance", "never set: the default, dungeons and raids")
assertEq(TO.char.wellFedInstanceOnly, nil, "the old setting is gone")
assertEq(TO.char.elixirInstanceOnly, nil, "(each of them)")
ToppedOffForeverCharDB = { wellFedWhere = "raid", wellFedInstanceOnly = false, elixirWhere = "nonsense" }
fire("ADDON_LOADED", ADDON)
assertEq(TO.char.wellFedWhere, "raid", "a new setting wins over an old one")
assertEq(TO.char.elixirWhere, "instance", "a value that can't be used gets the default")
ToppedOffForeverDB, ToppedOffForeverCharDB = savedDB, savedChar
fire("ADDON_LOADED", ADDON)
-- Where each choice shows
local PLACES = { { "open world", false, nil }, { "dungeon", true, "party" }, { "raid", true, "raid" },
    { "battleground", true, "pvp" } }
local EXPECT = {
    everywhere = { true, true, true, true },
    instance = { false, true, true, true },
    raid = { false, false, true, false },
    dungeon = { false, true, false, true },
}
for where, want in pairs(EXPECT) do
    for i, place in ipairs(PLACES) do
        STATE.instance, STATE.instanceType = place[2], place[3]
        TO.char.wellFedWhere = where
        assertEq(TO:WhereOK("wellFedWhere"), want[i], where .. " in a " .. place[1])
    end
end
-- The checks follow it
STATE.class = "WARRIOR"; STATE.buffs = {}; STATE.bags = {}; TO.char.checks = {}; TO.char.auto = {}
TO.char.elixirs = { { name = "Elixir of the Mongoose", auras = { "Elixir of the Mongoose" } } }
TO.char.wellFedWhere, TO.char.elixirWhere = "raid", "raid"
STATE.instance, STATE.instanceType = true, "party"; refresh()
assertEq(ids().wellfed, nil, "raids only: no Well Fed reminder in a dungeon")
assertEq(ids()["elixir:elixir of the mongoose"], nil, "nor an elixir one")
STATE.instanceType = "raid"; refresh()
assert(ids().wellfed, "raids only: Well Fed in a raid")
assert(ids()["elixir:elixir of the mongoose"], "and the elixir")
TO.char.wellFedWhere = "dungeon"; refresh()
assertEq(ids().wellfed, nil, "dungeons only: not in a raid")
STATE.instanceType = "party"; refresh()
assert(ids().wellfed, "dungeons only: in a dungeon")
-- Soulstone too
STATE.class = "WARLOCK"; SPELLBOOK, FUTURE = {}, {}; LEARN("Create Soulstone (Minor)"); fire("SPELLS_CHANGED")
STATE.party = { "party1" }; TO.char.soulstoneWhere = "raid"; refresh()
assertEq(ids().soulstone, nil, "Soulstone raids only: not in a dungeon")
STATE.instanceType = "raid"; refresh()
assert(ids().soulstone, "Soulstone raids only: in a raid")
STATE.party = {}; SPELLBOOK, FUTURE = {}, {}; fire("SPELLS_CHANGED")
-- The choice in the options
STATE.class = "WARRIOR"; TO:OpenConfig(); TO:ShowOptionsTab("buffs")
local boxes = {}
for _, w in ipairs(listWidgets()) do if w.isWhere and w:IsVisible() then boxes[w.isWhere] = w end end
assert(boxes.wellFedWhere and boxes.elixirWhere, "a choice under Well Fed and under elixirs")
assertEq(#boxes.wellFedWhere.keys, 4, "four choices")
assertEq(boxes.wellFedWhere.labels[boxes.wellFedWhere.getter()], "Only in dungeons", "it shows the saved one")
boxes.wellFedWhere.setter("raid")
assertEq(TO.char.wellFedWhere, "raid", "picking one saves it")
TO:OpenConfig()
-- Copying a character saved before 1.20.0
TO.db.chars["Old - Forever"] = { class = "WARRIOR", settings = { wellFedInstanceOnly = false, soulstoneInstanceOnly = true } }
TO.char.wellFedWhere, TO.char.soulstoneWhere, TO.char.elixirWhere = "raid", "raid", "raid"
assert(TO:CopySettingsFrom("Old - Forever"), "copied")
assertEq(TO.char.wellFedWhere, "everywhere", "their old switch off: everywhere")
assertEq(TO.char.soulstoneWhere, "instance", "their old switch on: dungeons and raids")
assertEq(TO.char.elixirWhere, "raid", "not saved there: yours is kept")
TO.db.chars["Old - Forever"] = nil
TO.char.wellFedWhere, TO.char.elixirWhere, TO.char.soulstoneWhere = "instance", "instance", "instance"
TO.char.elixirs = {}; TO.char.checks = {}; TO.char.auto = {}
STATE.instance, STATE.instanceType = false, nil; refresh()

step("position and lock are saved per character")
savedDB, savedChar = ToppedOffForeverDB, ToppedOffForeverCharDB
ToppedOffForeverDB = { locked = true, point = { "TOPLEFT", "BOTTOMLEFT", 111, 222 } }   -- from before 1.x: account-wide
ToppedOffForeverCharDB = nil
fire("ADDON_LOADED", ADDON)
assertEq(TO.char.locked, true, "an existing character keeps its old lock")
assertEq(TO.char.point[3] .. " " .. TO.char.point[4], "111 222", "and its old position")
TO.char.point[3] = 333
assertEq(ToppedOffForeverDB.point[3], 111, "moving one character doesn't move the account's")
ToppedOffForeverCharDB = { locked = false, point = { "TOPLEFT", "BOTTOMLEFT", 5, 6 } }   -- an alt with its own
fire("ADDON_LOADED", ADDON)
assertEq(TO.char.locked, false, "a character's own lock wins")
assertEq(TO.char.point[3], 5, "and its own position")
ToppedOffForeverDB, ToppedOffForeverCharDB = savedDB, savedChar
fire("ADDON_LOADED", ADDON)
refresh()

step("only API that Forever has")
-- Forever (build 1.60.1) has none of these globals; the stub doesn't define them either
assertEq(GetPetHappiness or GetSpecialization or GetTalentTabInfo or IsPlayerSpell or GetCoinTextureString, nil,
    "old globals stay out of the stub")
-- Party blessings: UnitInRange is always hidden, so the blessing's own range decides who's clicked
STATE.class = "PALADIN"; SPELLBOOK, FUTURE = {}, {}
LEARN("Blessing of Might", "Blessing of Wisdom"); fire("SPELLS_CHANGED")
TO.char.checks = {}; TO.char.blessings = {}; STATE.bags = {}; STATE.buffs = { ["Blessing of Might"] = 300 }
STATE.party = { "party1", "party2" }
STATE.partyClass = { party1 = "WARRIOR", party2 = "HUNTER" }
STATE.partyBuffs = { party1 = {}, party2 = {} }
STATE.outOfRange = { party1 = true }; refresh()
local bl = ids()["party:blessing"]
assertEq(bl and bl.text, "2", "both are missing a blessing")
assertEq(bl.action.unit, "party2", "the click goes to the one in range")
assertEq(bl.action.spell, "Blessing of Wisdom", "with that one's blessing")
STATE.outOfRange = { party1 = true, party2 = true }; refresh()
assertEq(ids()["party:blessing"], nil, "nobody in range: no icon")
STATE.outOfRange = { party1 = true }; refresh()
assertEq(ids()["party:blessing"].action.unit, "party2", "back when someone comes in range")
STATE.party, STATE.partyClass, STATE.partyBuffs, STATE.outOfRange = {}, {}, {}, {}
-- A spell the spellbook scan missed still counts when the game says you know it
SPELLS["Hidden Rank Spell"] = { id = 99001, icon = "icon" }
assertEq(TO:Knows("Hidden Rank Spell"), false, "unknown spell")
STATE.knownOnly = { ["Hidden Rank Spell"] = true }
assertEq(TO:Knows("Hidden Rank Spell"), true, "known through C_SpellBook.IsSpellKnown")
STATE.knownOnly = nil
-- Your own aura as a hidden value: no error
STATE.playerAurasHidden = true
TO:ScanBuffs()
STATE.playerAurasHidden = nil
assertEq(type(TO.buffs), "table", "hidden aura read without an error")
-- Vendor money is shown as coins
STATE.merchant = { { name = "Something", price = 10 } }; STATE.repairCost = 12345
TO.char.repairAtVendor = true
fire("MERCHANT_SHOW")
assertEq(TO.vendor.repair:GetText(), "Repair all (coins:12345)", "repair cost as coins")
fire("MERCHANT_CLOSED")
STATE.merchant, STATE.repairCost = {}, 0

step("a buff you cast shows within a moment")
local function runAfter() local list = AFTER AFTER = {} for _, fn in ipairs(list) do fn() end end
STATE.class = "DRUID"; SPELLBOOK, FUTURE = {}, {}
LEARN("Mark of the Wild", "Thorns"); fire("SPELLS_CHANGED")
TO.char.checks = {}; STATE.bags = {}; STATE.buffs = {}
STATE.party = { "party1" }; STATE.partyClass = { party1 = "WARRIOR" }; STATE.partyBuffs = { party1 = {} }
refresh()
assert(ids()["buff:motw"] and ids()["party:motw"], "Mark of the Wild missing on you and the warrior")
AFTER, TO.soonPending = {}, false
-- You cast it on yourself: the icon goes without waiting for the next tick
STATE.buffs = { ["Mark of the Wild"] = 1800 }
fire("UNIT_AURA", "player")
assertEq(#AFTER, 1, "one quick update scheduled")
fire("UNIT_AURA", "player")
assertEq(#AFTER, 1, "changes close together are one update")
runAfter()
assertEq(ids()["buff:motw"], nil, "your own buff seen right away")
-- On the warrior: a party member's buffs are watched too
STATE.partyBuffs.party1 = { ["Mark of the Wild"] = 1800, ["Thorns"] = 600 }
fire("UNIT_AURA", "party1"); runAfter()
assertEq(ids()["party:motw"], nil, "the warrior's buff seen right away")
assertEq(ids()["party:thorns"], nil, "and Thorns")
-- Units the checks don't read don't cause updates
fire("UNIT_AURA", "nameplate3"); fire("UNIT_AURA", "target")
assertEq(#AFTER, 0, "other units ignored")
STATE.raid = { "raid1", "raid2", "raid3" }; STATE.raidMe = "raid1"
fire("UNIT_AURA", "raid3")
assertEq(#AFTER, 0, "a raid member outside your group is ignored")
TO.char.wholeRaid = true
fire("UNIT_AURA", "raid3")
assertEq(#AFTER, 1, "unless the whole raid is checked")
TO.char.wholeRaid = false; STATE.raid, STATE.raidMe = nil, nil; runAfter()
-- In combat it waits: secure icons can't change until the fight ends
STATE.partyBuffs.party1 = {}
COMBAT = true; BLOCKED = {}
fire("UNIT_AURA", "party1"); runAfter()
assertEq(#BLOCKED, 0, "nothing protected touched in combat")
assertEq(ids()["party:motw"], nil, "not updated in combat")
COMBAT = false; fire("PLAYER_REGEN_ENABLED"); tick()
assert(ids()["party:motw"], "updated when combat ends")
STATE.party, STATE.partyClass, STATE.partyBuffs = {}, {}, {}

step("weapon, pet and bag changes show within a moment too")
AFTER, TO.soonPending = {}, false
fire("UNIT_INVENTORY_CHANGED", "player")
assertEq(#AFTER, 1, "a weapon enhancement change is one quick update")
runAfter()
fire("UNIT_PET", "player"); fire("BAG_UPDATE_DELAYED")
assertEq(#AFTER, 1, "pet and bags too, together")
runAfter()

step("Paladin aura for your role, until you pick one")
STATE.class = "PALADIN"; SPELLBOOK, FUTURE = {}, {}
LEARN("Devotion Aura", "Retribution Aura", "Concentration Aura"); fire("SPELLS_CHANGED")
TO.char.checks, TO.char.prefs = {}, {}; STATE.buffs = {}
local aura = TO.CLASS_BUFFS.PALADIN[2]
STATE.talents = { { "Holy", 0 }, { "Protection", 31 }, { "Retribution", 5 } }
assertEq(TO:BuffPreference(aura), "Devotion Aura", "tank: Devotion")
STATE.talents = { { "Holy", 31 }, { "Protection", 0 }, { "Retribution", 5 } }
assertEq(TO:BuffPreference(aura), "Concentration Aura", "healer: Concentration")
STATE.talents = { { "Holy", 0 }, { "Protection", 5 }, { "Retribution", 31 } }
assertEq(TO:BuffPreference(aura), "Retribution Aura", "Retribution: Retribution Aura")
refresh()
assertEq(ids()["buff:aura"].action.spell, "Retribution Aura", "the click casts it")
TO.char.prefs.aura = "Devotion Aura"
assertEq(TO:BuffPreference(aura), "Devotion Aura", "your own pick wins")
TO.char.prefs = {}; STATE.talents = nil

step("Shift + right-click a reminder to hide it")
STATE.class = "MAGE"; SPELLBOOK, FUTURE = {}, {}
LEARN("Arcane Intellect"); fire("SPELLS_CHANGED")
TO.char.checks = {}; STATE.buffs = {}; STATE.bags = {}
refresh()
local hb
for _, b in ipairs(TO.buttons) do if b.reminder and b.reminder.id == "buff:intellect" then hb = b end end
assert(hb, "Arcane Intellect icon shown")
assertEq(hb.__attrs["shift-type2"], "", "Shift + right-click doesn't cast")
assertEq(hb.__attrs["*type2"], nil, "a plain right-click casts, like a left-click")
AFTER, TO.soonPending = {}, false
hb.__scripts.PostClick(hb, "RightButton", false)
assertEq(TO.snoozed["buff:intellect"], nil, "a plain right-click doesn't hide (it drinks your water, say)")
SHIFT = true
hb.__scripts.PostClick(hb, "RightButton", true)
assertEq(TO.snoozed["buff:intellect"], nil, "nothing on the press, only on the release")
hb.__scripts.PostClick(hb, "LeftButton", false)
assertEq(TO.snoozed["buff:intellect"], nil, "a Shift + left-click casts, it doesn't hide")
hb.__scripts.PostClick(hb, "RightButton", false)
SHIFT = false
assert(lastLog("Arcane Intellect hidden for 10 minutes"), "says so in chat")
runAfter()
assertEq(ids()["buff:intellect"], nil, "hidden")
FAKE_TIME = FAKE_TIME + 601; refresh()
assert(ids()["buff:intellect"], "back after 10 minutes")
TO:Snooze(ids()["buff:intellect"]); runAfter()
fire("ZONE_CHANGED_NEW_AREA"); runAfter()
assert(ids()["buff:intellect"], "back in a new zone")
TO:Snooze(ids()["buff:intellect"]); runAfter()
SlashCmdList.TOPPEDOFFFOREVER("unhide"); runAfter()
assert(ids()["buff:intellect"], "back with /topoff unhide")
assert(lastLog("hidden reminders are back"), "and says so")

step("whispers: Ctrl + click a party buff, and asking for buffs")
STATE.class = "PRIEST"; SPELLBOOK, FUTURE = {}, {}
LEARN("Power Word: Fortitude"); fire("SPELLS_CHANGED")
TO.char.checks = {}; TO.char.partyExpiring = false; TO.char.groupBuffs = false; STATE.bags = {}
STATE.buffs = { ["Power Word: Fortitude"] = 1800 }
STATE.party = { "party1", "party2" }
STATE.partyClass = { party1 = "WARRIOR", party2 = "MAGE" }
STATE.partyBuffs = { party1 = {}, party2 = {} }
TO.char.whisperOffer, TO.char.offerMessage, TO.char.askBuffs, TO.char.askMessage = false, "", false, ""
WHISPERS = {}
local function btnFor(id)
    for _, b in ipairs(TO.buttons) do if b.reminder and b.reminder.id == id then return b end end
end
refresh()
local wb = btnFor("party:fortitude")
assertEq(wb.reminder.whisper, nil, "whispers off: nothing to whisper")
assertEq(wb.__attrs["ctrl-type1"], nil, "and Ctrl + click casts as before")
STATE.outOfRange = { party1 = true, party2 = true }; refresh()
assertEq(ids()["party:fortitude"], nil, "whispers off: hidden while nobody is in range")
TO.char.whisperOffer = true; refresh()
wb = btnFor("party:fortitude")
assert(wb, "whispers on: shown while nobody is in range")
assertEq(wb.reminder.outOfRange, true, "greyed out")
assertEq(wb.icon.__desat, true, "the icon is grey")
assertEq(wb.reminder.action, nil, "no cast")
assertEq(TO.waitingForRange, true, "range still checked every second")
assertEq(wb.__attrs["ctrl-type1"], "", "Ctrl + left-click doesn't cast")
assertEq(wb.__attrs["ctrl-type2"], "", "Ctrl + right-click doesn't cast")
wb.__scripts.PostClick(wb, "LeftButton", false)
assertEq(#WHISPERS, 0, "a plain click doesn't whisper")
CTRL = true
wb.__scripts.PostClick(wb, "LeftButton", true)
assertEq(#WHISPERS, 0, "nothing on the press")
wb.__scripts.PostClick(wb, "LeftButton", false)
CTRL = false
assertEq(#WHISPERS, 2, "both who need it are whispered")
assertEq(WHISPERS[1].chatType, "WHISPER", "as a whisper")
assertEq(WHISPERS[1].target, "Name_party1", "to them")
assertEq(WHISPERS[1].text, "I have Power Word: Fortitude for you. Come in range and I'll cast it.", "default message")
assert(lastLog("whispered Name_party1, Name_party2"), "says so in chat")
CTRL = true; wb.__scripts.PostClick(wb, "RightButton", false); CTRL = false
assertEq(#WHISPERS, 2, "not again within a minute")
assert(lastLog("less than a minute ago"), "says why")
FAKE_TIME = FAKE_TIME + 61
TO.char.offerMessage = "{name}, {buff} is up!"
STATE.outOfRange = {}; refresh()
wb = btnFor("party:fortitude")
assertEq(wb.reminder.outOfRange, nil, "in range: not grey")
assertEq(wb.reminder.action.unit, "party1", "and a click casts")
assertEq(wb.__attrs["ctrl-type1"], "", "Ctrl + click still whispers")
CTRL = true; wb.__scripts.PostClick(wb, "LeftButton", false); CTRL = false
assertEq(WHISPERS[3].text, "Name_party1, Power Word: Fortitude is up!", "your own message, filled in")
wb.__scripts.OnEnter(wb)
TO.char.whisperOffer, TO.char.offerMessage = false, ""
STATE.partyBuffs = { party1 = { ["Power Word: Fortitude"] = 1800 }, party2 = { ["Power Word: Fortitude"] = 1800 } }
-- Asking: a Mage is in the party and you're missing Arcane Intellect
WHISPERS = {}
refresh()
assertEq(ids()["ask:intellect"], nil, "asking off: no icon")
TO.char.askBuffs = true; refresh()
local ab = btnFor("ask:intellect")
assert(ab, "missing Arcane Intellect with a Mage along: an icon")
assertEq(ab.reminder.label, "Ask for Arcane Intellect", "named")
assertEq(TO:IsBuffReminder(ab.reminder), true, "on the buff row")
assertEq(ids()["ask:fortitude"], nil, "your own class's buff: you cast it yourself")
assertEq(ids()["ask:motw"], nil, "no Druid along: nobody to ask")
ab.__scripts.OnEnter(ab)
ab.__scripts.PostClick(ab, "LeftButton", true)
assertEq(#WHISPERS, 0, "nothing on the press")
ab.__scripts.PostClick(ab, "LeftButton", false)
assertEq(#WHISPERS, 1, "a click asks")
assertEq(WHISPERS[1].target, "Name_party2", "the Mage")
assertEq(WHISPERS[1].text, "Could I get Arcane Intellect, please?", "default message")
assert(lastLog("asked Name_party2 for Arcane Intellect"), "says so in chat")
runAfter()
assertEq(ids()["ask:intellect"], nil, "hidden for a while after asking")
FAKE_TIME = FAKE_TIME + 121; refresh()
assert(ids()["ask:intellect"], "back after 2 minutes if you still don't have it")
STATE.buffs["Arcane Brilliance"] = 3600; refresh()
assertEq(ids()["ask:intellect"], nil, "the group version counts")
STATE.buffs["Arcane Brilliance"] = nil
STATE.partyClass.party2 = "WARRIOR"; STATE.partyClass.party1 = "PALADIN"; refresh()
assertEq(ids()["ask:intellect"], nil, "no Mage: nothing to ask")
assertEq(ids()["ask:blessing"].label, "Ask for a Blessing", "a Paladin: ask for a Blessing")
STATE.class = "WARRIOR"; STATE.partyClass.party2 = "MAGE"; refresh()
assertEq(ids()["ask:intellect"], nil, "Warriors don't ask for Intellect")
TO.char.askBuffs = false
STATE.class = "PRIEST"; STATE.party, STATE.partyClass, STATE.partyBuffs, STATE.outOfRange = {}, {}, {}, {}
WHISPERS = {}

step("party buffs running out")
TO.db.warnMinutes = 3
TO.char.partyExpiring, TO.char.groupBuffs = true, true   -- (the options tests above click every switch)
STATE.class = "DRUID"; SPELLBOOK, FUTURE = {}, {}
LEARN("Mark of the Wild"); fire("SPELLS_CHANGED")
TO.char.checks = {}; STATE.buffs = { ["Mark of the Wild"] = 1800 }
STATE.party = { "party1", "party2" }; STATE.partyClass = { party1 = "WARRIOR", party2 = "MAGE" }
STATE.partyBuffs = { party1 = { ["Mark of the Wild"] = 100 }, party2 = { ["Mark of the Wild"] = 1700 } }
refresh()
local pm = ids()["party:motw"]
assertEq(pm and pm.text, "1", "one running out")
assert(pm.detail:find("Running out on: Name_party1 %(2m%)"), "named with the time left")
assertEq(pm.expires, 100, "orange or red border, like your own buffs")
assertEq(pm.action.unit, "party1", "click renews it")
STATE.partyBuffs.party2 = {}; refresh()
pm = ids()["party:motw"]
assertEq(pm.text, "2", "missing and running out together")
assertEq(pm.action.unit, "party2", "the one missing it comes first")
assertEq(pm.expires, nil, "no countdown border while someone is missing it")
TO.char.partyExpiring = false; refresh()
assertEq(ids()["party:motw"].text, "1", "turned off: only missing")
TO.char.partyExpiring = true
-- Paladin blessings too
STATE.class = "PALADIN"; SPELLBOOK, FUTURE = {}, {}
LEARN("Blessing of Might", "Blessing of Wisdom"); fire("SPELLS_CHANGED")
TO.char.checks, TO.char.blessings = {}, {}; STATE.buffs = { ["Blessing of Might"] = 300 }
STATE.partyBuffs = { party1 = { ["Greater Blessing of Might"] = 60 }, party2 = { ["Blessing of Wisdom"] = 280 } }
refresh()
local bp = ids()["party:blessing"]
assertEq(bp and bp.text, "1", "the warrior's blessing is running out")
assert(bp.detail:find("Running out: Name_party1 %(Might, 1m%)"), "which blessing and when")
assertEq(bp.action.unit, "party1", "click renews it")
STATE.party, STATE.partyClass, STATE.partyBuffs = {}, {}, {}

step("group version when your party needs it")
STATE.class = "PRIEST"; SPELLBOOK, FUTURE = {}, {}
LEARN("Power Word: Fortitude", "Prayer of Fortitude"); fire("SPELLS_CHANGED")
TO.char.checks = {}; STATE.buffs = { ["Power Word: Fortitude"] = 1800 }
STATE.bags = { { id = 911, name = "Sacred Candle", count = 5 } }
STATE.party = { "party1", "party2", "party3" }
STATE.partyClass = { party1 = "WARRIOR", party2 = "MAGE", party3 = "ROGUE" }
STATE.partyBuffs = { party1 = {}, party2 = {}, party3 = {} }
refresh()
local gp = ids()["party:fortitude"]
assertEq(gp.action.spell, "Prayer of Fortitude", "three need it: Prayer of Fortitude")
assertEq(gp.action.unit, "player", "cast on yourself, covers the party")
assert(gp.clickText:find("3 need it"), "says how many")
STATE.bags = {}; refresh()
assertEq(ids()["party:fortitude"].action.spell, "Power Word: Fortitude", "no candles: one at a time")
STATE.bags = { { id = 911, name = "Sacred Candle", count = 5 } }
STATE.partyBuffs.party3 = { ["Power Word: Fortitude"] = 1800 }; refresh()
assertEq(ids()["party:fortitude"].action.spell, "Power Word: Fortitude", "two need it: one at a time")
STATE.buffs = {}; refresh()
assertEq(ids()["party:fortitude"].action.spell, "Prayer of Fortitude", "you count too")
TO.char.groupBuffs = false; refresh()
assertEq(ids()["party:fortitude"].action.spell, "Power Word: Fortitude", "turned off")
TO.char.groupBuffs = true
-- Only those who'd get something from it count: Divine Spirit skips Warriors and Rogues
LEARN("Divine Spirit", "Prayer of Spirit"); fire("SPELLS_CHANGED")
STATE.buffs = { ["Power Word: Fortitude"] = 1800, ["Divine Spirit"] = 1800 }; refresh()
assertEq(ids()["party:spirit"].action.spell, "Divine Spirit", "the warrior and rogue don't count: one at a time")
TO.char.checks["party:spirit"] = false
STATE.party, STATE.partyClass, STATE.partyBuffs, STATE.bags = {}, {}, {}, {}

step("mana gem and your own items on the combat bar")
STATE.class = "MAGE"; TO.char.auto = {}; TO.char.custom = {}
STATE.bags = { { id = 8008, name = "Mana Ruby", count = 1 }, { id = 921, name = "Thistle Tea", count = 3 } }
TO:AddCustom("Thistle Tea", 1)
TO:ScanBags()
local function combatNames()
    local t = {}
    for _, it in ipairs(TO:CombatItems()) do t[#t + 1] = it.name end
    return table.concat(t, ",")
end
assertEq(combatNames(), "Mana Ruby", "the mana gem is on the bar")
TO.char.custom[1].combat = true
assertEq(combatNames(), "Mana Ruby,Thistle Tea", "and an item you marked")
TO:OpenConfig(); TO:ShowOptionsTab("supplies"); TO:OpenConfig()
TO:RemoveCustom("Thistle Tea"); STATE.bags = {}

step("Demonic and Dark Runes: their own slot, not a mana potion")
STATE.class = "WARLOCK"; STATE.level = 60; TO.char.auto = {}; TO.char.custom = {}; TO.char.checks = {}
TO.char.autoMins = {}; TO.char.customAlways = false
local RUNE_TIP = "Binds when picked up\nUse: Restores 900 to 1500 mana at the cost of 600 to 1000 life. (2 Min Cooldown)"
STATE.bags = {
    { id = 12662, name = "Demonic Rune", count = 3, tip = RUNE_TIP },
    { id = 6149, name = "Greater Mana Potion", count = 5, tip = "Requires Level 31\nUse: Restores 700 to 900 mana." },
}
refresh()
assertEq(TO.char.auto.rune and TO.char.auto.rune.name, "Demonic Rune", "the rune has its own slot")
assertEq(TO.char.auto.mana and TO.char.auto.mana.name, "Greater Mana Potion",
    "the rune (1200 mana) doesn't take the mana potion slot from an 800 potion")
assertEq(TO.char.auto.rune.min, 5, "rune min 5")
R = ids()
assertEq(R["auto:rune"].text, "3/5", "3 of 5 runes")
assert(R["auto:rune"].detail:find("best Demonic or Dark Rune", 1, true), "named as runes")
assertEq(R["auto:rune"].action.use, "item:12662", "click uses the rune")
-- Dark Rune does the same: both count, and the slot keeps the one it's on
table.insert(STATE.bags, { id = 20520, name = "Dark Rune", count = 4, tip = RUNE_TIP })
TO.char.auto.rune.min = 10; refresh()
assertEq(ids()["auto:rune"].text, "7/10", "Demonic and Dark Runes count together")
-- Without a mana potion, the rune still isn't taken for one (read by its tooltip too)
STATE.bags = { { id = 12662, name = "Demonic Rune", count = 3, tip = RUNE_TIP } }
TO.char.auto = {}; refresh()
assertEq(TO.char.auto.mana, nil, "a rune is never the mana potion")
assertEq(TO.char.auto.rune.name, "Demonic Rune", "it's the rune")
-- A rune an older version put in the mana potion slot is taken out of it
TO.char.auto = { mana = { name = "Demonic Rune", id = 12662, score = 1200, min = 5 } }; refresh()
assertEq(TO.char.auto.mana, nil, "an old rune in the mana potion slot is dropped")
assertEq(TO.char.autoMins.mana, 5, "its Min is kept")
-- Same in another game language: known by its item ID
STATE.locale = "deDE"; TO.char.auto = {}
STATE.bags = { { id = 20520, name = "Dunkle Rune", count = 2, tip = "Benutzen: Stellt 900 bis 1500 Mana wieder her." } }
refresh()
assertEq(TO.char.auto.rune and TO.char.auto.rune.name, "Dunkle Rune", "German client: found by item ID")
STATE.locale = nil
-- Out of runes: the slot stays, greyed, and says to get more (no vendor sells them)
STATE.bags = {}; TO.char.auto = { rune = { name = "Demonic Rune", id = 12662, score = 1200, min = 5 } }
refresh()
R = ids()
assertEq(R["auto:rune"].text, "0/5", "none left")
assert(R["auto:rune"].detail:find("Get more", 1, true) and not R["auto:rune"].detail:find("Buy more", 1, true),
    "runes drop: get more, not buy more")
-- Warriors and Rogues don't track them
STATE.class = "WARRIOR"; STATE.bags = { { id = 12662, name = "Demonic Rune", count = 3, tip = RUNE_TIP } }
TO.char.auto = {}; refresh()
assertEq(TO.char.auto.rune, nil, "no mana, no rune slot")
STATE.class = "WARLOCK"
-- On the combat bar, after the mana potion
STATE.bags = {
    { id = 12662, name = "Demonic Rune", count = 3, tip = RUNE_TIP },
    { id = 6149, name = "Greater Mana Potion", count = 5, tip = "Requires Level 31\nUse: Restores 700 to 900 mana." },
}
TO.char.auto = {}; refresh(); TO:ScanBags()
local cnames = {}
for _, it in ipairs(TO:CombatItems()) do cnames[#cnames + 1] = it.name end
assertEq(table.concat(cnames, ","), "Greater Mana Potion,Demonic Rune", "the rune is on the combat bar")
STATE.bags = {}; TO.char.auto = {}

step("ammo on the combat bar only when you're low")
STATE.class = "HUNTER"; TO.char.auto = {}; TO.char.custom = {}; TO.char.checks = {}
TO.db.shown = true; TO.db.hideInCombat = true; TO.db.combatBar = true; TO.db.onlyInInstance = false
STATE.bags = { { id = 141, name = "Healing Potion", count = 3, tip = "Use: Restores 280 to 360 health." } }
-- Tyler's case: 1050 arrows across his bags, minimum 400: no ammo on the bar
TO.char.mins.ammo = 400
STATE.ammo, STATE.ammoCount = 700, 1050
TO:ApplySettings(); refresh()
local CB = TO.combat
assertEq(CB.__driver, "[combat] show; hide", "combat bar shows in combat")
assertEq(CB.count, 1, "plenty of ammo: only the healing potion")
assertEq(CB.buttons[2] and CB.buttons[2]:IsShown(), CB.buttons[2] and false, "no ammo button")
STATE.ammoCount = 400; refresh()
assertEq(CB.count, 1, "exactly the minimum: not low yet")
-- Below the minimum before the fight: it's on the bar
STATE.ammoCount = 399; refresh()
assertEq(CB.count, 2, "healing potion and ammo")
local ab = CB.buttons[2]
assertEq(ab.itemID, 700, "low ammo is on the bar")
assertEq(ab.ammo, true, "marked as ammo")
assertEq(ab:GetAttribute("type"), nil, "clicking ammo does nothing")
assertEq(ab.text:GetText(), 399, "ammo count shown")
assert(ab.text.__tcolor[2] < 1, "below minimum: red")
COMBAT = true; BLOCKED = {}; fire("PLAYER_REGEN_DISABLED")
STATE.ammoCount = 150
fire("UNIT_INVENTORY_CHANGED", "player")
assertEq(#BLOCKED, 0, "nothing protected touched in combat: " .. table.concat(BLOCKED, ", "))
assertEq(ab.text:GetText(), 150, "ammo count updates as you shoot")
STATE.ammoCount = 0; fire("BAG_UPDATE_DELAYED")
assertEq(ab.text:GetText(), 0, "out of ammo")
assertEq(ab.icon.__desat, true, "out of ammo: greyed out")
COMBAT = false; fire("PLAYER_REGEN_ENABLED"); tick()
-- Restocked: it leaves the bar
STATE.ammoCount = 1050; refresh()
assertEq(CB.count, 1, "restocked: ammo leaves the bar")
-- Minimum 0 means no reminder: never on the bar
TO.char.mins.ammo = 0; STATE.ammoCount = 10; refresh()
assertEq(CB.count, 1, "minimum 0: not on the bar")
TO.char.mins.ammo = nil
-- Ammo check off, or nothing equipped: no ammo on the bar
TO.char.checks.ammo = false; refresh()
assertEq(CB.count, 1, "ammo check off: not on the bar")
TO.char.checks.ammo = nil; STATE.ammo = nil; refresh()
assertEq(CB.count, 1, "no ammo equipped: not on the bar")
assertEq(CB.buttons[2].ammo, nil, "the spare button forgets it was ammo")
STATE.ammo, STATE.ammoCount, STATE.bags = nil, nil, {}

step("take what you're short on from the bank")
STATE.class = "PRIEST"; SPELLBOOK, FUTURE = {}, {}
LEARN("Prayer of Fortitude"); fire("SPELLS_CHANGED")
TO.char.checks, TO.char.auto, TO.char.custom = {}, {}, {}
STATE.bags = { { id = 931, name = "Sacred Candle", count = 4 } }
STATE.bank = { [6] = { { id = 931, name = "Sacred Candle", count = 20 }, { id = 932, name = "Light Feather", count = 10 } } }
MOVED = {}
TO.char.bankRestock = true   -- (the options tests above click every switch)
fire("BANKFRAME_OPENED")
local bk = TO.bankPanel
assertEq(bk and bk.__shown, true, "the panel shows beside the bank")
assertEq(#bk.plan, 1, "only what you're short on (no Levitate: no feathers)")
assertEq(bk.plan[1].take .. " " .. bk.plan[1].need, "20 6", "a whole stack for the 6 you need")
bk.take.__scripts.OnClick()
assertEq(MOVED[1], "Sacred Candle:20", "moved to your bags")
assert(lastLog("took 20 Sacred Candle from the bank"), "says so")
fire("BAG_UPDATE_DELAYED")
assertEq(bk.__shown, false, "topped off: the panel goes")
fire("BANKFRAME_CLOSED")
STATE.bank[6][1].moved = nil; STATE.bags = { { id = 931, name = "Sacred Candle", count = 4 } }
TO.char.bankRestock = false
fire("BANKFRAME_OPENED")
assertEq(bk.__shown, false, "turned off: no panel")
fire("BANKFRAME_CLOSED")
TO.char.bankRestock = true; STATE.bank = nil; STATE.bags = {}

step("other game languages")
local spellRefs, itemRefs = TO:NameRefs()
for _, ref in ipairs(spellRefs) do assert(TO.SPELL_IDS[ref[3]], "no spell ID for " .. ref[3]) end
for _, ref in ipairs(itemRefs) do assert(TO.ITEM_IDS[ref[3]], "no item ID for " .. ref[3]) end
TO:Localize()
assertEq(TO.CLASS_BUFFS.MAGE[1].cast[1], "Arcane Intellect", "an English game is left alone")
STATE.locale = "deDE"
STATE.spellNames, STATE.itemNames = {}, {}
for name, id in pairs(TO.SPELL_IDS) do STATE.spellNames[id] = "DE " .. name end
for name, id in pairs(TO.ITEM_IDS) do if name ~= "Arcane Powder" then STATE.itemNames[id] = "DE " .. name end end
TO:Localize()
assertEq(TO.CLASS_BUFFS.MAGE[1].cast[1], "DE Arcane Intellect", "spell names from the game")
assertEq(TO.CLASS_BUFFS.MAGE[1].group.spell, "DE Arcane Brilliance", "group versions too")
assertEq(TO.BLESSING_SPELLS.Kings, "DE Blessing of Kings", "blessings")
assertEq(TO.PET_SPELLS.call, "DE Call Pet", "pet spells")
assertEq(TO.CLASS_REAGENTS.WARLOCK[1].items[1], "DE Soul Shard", "item names from the game")
assertEq(TO.RANK_REAGENTS[1].spell, "DE Gift of the Wild", "rank reagents: the spell")
assertEq(TO.RANK_REAGENTS[1].ranks[2][2], "DE Wild Thornroot", "and each rank's item")
assertEq(TO.CLASS_REAGENTS.MAGE[3].items[1], "Arcane Powder", "one not loaded yet stays English for now")
STATE.itemNames[17020] = "DE Arcane Powder"
fire("GET_ITEM_INFO_RECEIVED", 17020)
assertEq(TO.CLASS_REAGENTS.MAGE[3].items[1], "DE Arcane Powder", "and is filled in when it loads")
STATE.class = "MAGE"; SPELLBOOK, FUTURE = {}, {}
LEARN("DE Arcane Intellect"); fire("SPELLS_CHANGED")
TO.char.checks = {}; STATE.buffs = {}; refresh()
assertEq(ids()["buff:intellect"].action.spell, "DE Arcane Intellect", "the check works in that language")
STATE.buffs = { ["DE Arcane Intellect"] = 1800 }; refresh()
assertEq(ids()["buff:intellect"], nil, "and sees the buff")

step("options: greyed out when they'd do nothing, and always showing what's saved")
-- (English names again for the rest)
STATE.locale = nil
for _, list in pairs(TO.nameRefs) do for _, ref in ipairs(list) do ref[1][ref[2]] = ref[3] end end
if not TO.config:IsShown() then TO:OpenConfig() end
TO:ShowOptionsTab("display")
TO.char.locked, TO.db.hideInCombat = false, true; TO:OpenConfig(); TO:OpenConfig()
local frameSw, potionsSw = switch("Show header and frame"), switch("Keep potions in combat")
assertEq(frameSw.disabled, true, "header and frame: greyed out while unlocked (it always shows then)")
local before = TO.db.showHeader
click(frameSw)
assertEq(TO.db.showHeader, before, "and a click does nothing")
click(switch("Lock position"))
assertEq(TO.char.locked and frameSw.disabled, false, "locking makes it a real choice")
assertEq(potionsSw.disabled, false, "potions in combat: on while reminders hide in combat")
click(switch("Hide in combat"))
assertEq(potionsSw.disabled, true, "greyed out once they don't hide")
click(switch("Hide in combat"))
SlashCmdList.TOPPEDOFFFOREVER("unlock")
assertEq(switch("Lock position"):IsOn(), false, "/topoff unlock with the window open: the switch follows")
SlashCmdList.TOPPEDOFFFOREVER("hide")
assertEq(switch("Show reminders"):IsOn(), false, "and /topoff hide")
SlashCmdList.TOPPEDOFFFOREVER("show")
-- Min boxes put the saved number back when what's typed can't be used
STATE.class = "PRIEST"; SPELLBOOK, FUTURE = {}, {}
LEARN("Power Word: Fortitude", "Prayer of Fortitude", "Divine Spirit"); fire("SPELLS_CHANGED")
TO.char.checks, TO.char.mins = {}, {}
TO:ShowOptionsTab("supplies")
local candleBox
for _, w in ipairs(listWidgets()) do
    if w.__kind == "EditBox" and w:IsVisible() and w.__text == "10" and w.__pos[1] > 400 then candleBox = w end
end
assert(candleBox, "the candles' Min box")
candleBox:SetText(""); candleBox.__scripts.OnEditFocusLost(candleBox)
assertEq(candleBox.__text, "10", "an empty box shows the saved Min again")
candleBox:SetText("007"); candleBox.__scripts.OnEditFocusLost(candleBox)
assertEq(TO.char.mins["reagent:candle"] .. " " .. candleBox.__text, "7 7", "a new Min is saved and shown as saved")
candleBox:SetText("0"); candleBox.__scripts.OnEditFocusLost(candleBox)
assertEq(TO.char.mins["reagent:candle"], 0, "0 is allowed (no reminder)")
TO.char.mins = {}
-- Enter in the item box adds it
TO:ShowOptionsTab("supplies")
local nameBox
for _, w in ipairs(listWidgets()) do
    if w.__kind == "EditBox" and w:IsVisible() and w.__text == "" and w.__pos[1] < 100 then nameBox = w end
end
nameBox:SetText("Major Healing Potion"); nameBox.__scripts.OnEnterPressed(nameBox)
assertEq(TO.char.custom[#TO.char.custom].name, "Major Healing Potion", "Enter in the item box adds it")
TO:RemoveCustom("Major Healing Potion")
-- Party settings grey out when no party buff is checked
TO:ShowOptionsTab("buffs")
local expSw = switch("Also when it's running out")
assertEq(expSw.disabled, false, "party settings on while a party buff is checked")
click(switch("Power Word: Fortitude on your party")); click(switch("Divine Spirit on your party"))
assertEq(expSw.disabled, true, "greyed out with none checked")
click(switch("Power Word: Fortitude on your party"))
assertEq(expSw.disabled, false, "back when one is")
TO.char.checks = {}
-- A switch put back to its default isn't saved
TO:ShowOptionsTab("buffs")
click(switch("Inner Fire")); click(switch("Inner Fire"))
assertEq(TO.char.checks["buff:innerfire"], nil, "off and on again: nothing saved, the default applies")
-- Editing the checks for outside dungeons: what's shared is greyed out
TO.char.splitProfiles = true; TO.editOutside = true
TO:ShowOptionsTab("buffs")
assertEq(switch("Inner Fire").disabled, false, "outside: the on/off checks can be changed")
local whereBox
for _, w in ipairs(listWidgets()) do if w.isWhere == "wellFedWhere" and w:IsVisible() then whereBox = w end end
assertEq(whereBox and whereBox.disabled, true, "shared settings are greyed out")
click(switch("Inner Fire"))
assertEq(TO.char.checksOutside["buff:innerfire"], false, "and an outside check is saved as outside")
TO.char.splitProfiles, TO.editOutside, TO.char.checksOutside = false, false, {}
-- Paladin aura: Automatic is a choice of its own
STATE.class = "PALADIN"; SPELLBOOK, FUTURE = {}, {}
LEARN("Devotion Aura", "Retribution Aura"); fire("SPELLS_CHANGED")
STATE.talents = { { "Holy", 0 }, { "Protection", 31 }, { "Retribution", 0 } }
TO.char.prefs = {}
TO:ShowOptionsTab("buffs")
local auraBox
for _, w in ipairs(listWidgets()) do if kindOf(w) == "choice" and w:IsVisible() and (w.__text or ""):find("Aura") then auraBox = w end end
assertEq(auraBox.__text, "Automatic: Devotion Aura", "Automatic shows what it picks")
auraBox.Choose("Retribution Aura")
assertEq(TO.char.prefs.aura, "Retribution Aura", "a pick is saved")
auraBox.Choose(false)
assertEq(TO.char.prefs.aura, nil, "and Automatic clears it again")
STATE.talents = nil
-- A new elixir in your bags shows on the open Buffs tab
STATE.bags = {}; refresh()
TO:ShowOptionsTab("buffs")
STATE.bags = { { id = 941, name = "Elixir of Fortitude", count = 1 } }
refresh()
assert(switch("Elixir of Fortitude"), "a new elixir shows in the open window")
STATE.bags = {}
TO:OpenConfig()

step("wrong buffs: Cheetah in a dungeon, Righteous Fury off-tank, Salvation on the tank")
STATE.class = "HUNTER"; SPELLBOOK, FUTURE = {}, {}
LEARN("Aspect of the Hawk", "Aspect of the Cheetah", "Aspect of the Pack"); fire("SPELLS_CHANGED")
TO.char.checks, TO.char.prefs = {}, {}
STATE.buffs = { ["Aspect of the Cheetah"] = 0 }; STATE.instance = false; refresh()
assertEq(ids()["wrong:cheetah"], nil, "out in the world Cheetah is fine")
STATE.instance = true; refresh()
local wb = ids()["wrong:cheetah"]
assert(wb and wb.urgentNow, "in a dungeon: a red icon")
assertEq(wb.action.spell, "Aspect of the Hawk", "click casts your own Aspect over it")
TO.char.prefs.aspect = "Aspect of the Pack"; refresh()
assertEq(ids()["wrong:cheetah"].action.spell, "Aspect of the Hawk", "not another wrong one, even if it's your pick")
assert(TO:IsBuffReminder(wb), "in the buff row")
TO.char.checks["wrong:cheetah"] = false; refresh()
assertEq(ids()["wrong:cheetah"], nil, "can be turned off")
TO.char.checks, TO.char.prefs = {}, {}
STATE.class = "PALADIN"; SPELLBOOK, FUTURE = {}, {}
LEARN("Righteous Fury", "Blessing of Might"); fire("SPELLS_CHANGED")
STATE.buffs = { ["Righteous Fury"] = 1700, ["Blessing of Might"] = 1700 }
STATE.talents = { { "Holy", 31 }, { "Protection", 0 }, { "Retribution", 0 } }
refresh()
local rf = ids()["wrong:rfury"]
assert(rf, "a Holy Paladin with Righteous Fury in a dungeon")
assertEq(rf.action.macro, "/cancelaura Righteous Fury", "click takes it off")
STATE.talents = { { "Holy", 0 }, { "Protection", 31 }, { "Retribution", 0 } }; refresh()
assertEq(ids()["wrong:rfury"], nil, "the tank wants it")
STATE.buffs["Blessing of Salvation"] = 300; refresh()
assertEq(ids()["wrong:salvation"].action.macro, "/cancelaura Blessing of Salvation", "Salvation on the tank")
STATE.talents = nil; refresh()
assertEq(ids()["wrong:salvation"] or ids()["wrong:rfury"], nil, "no talents: no telling, no warning")
STATE.class = "DRUID"; SPELLBOOK, FUTURE = {}, {}; fire("SPELLS_CHANGED")
STATE.buffs = { ["Greater Blessing of Salvation"] = 900 }; refresh()
assertEq(ids()["wrong:salvation"], nil, "a Druid isn't the tank unless they pick the role")
STATE.roles = { player = "TANK" }; refresh()
assert(ids()["wrong:salvation"], "with the Tank role: the Greater one counts too")
STATE.roles, STATE.instance, STATE.buffs = {}, false, {}

step("not enough mana: greyed out, and one at a time instead of the group version")
STATE.class = "PRIEST"; SPELLBOOK, FUTURE = {}, {}
LEARN("Power Word: Fortitude", "Prayer of Fortitude"); fire("SPELLS_CHANGED")
TO.char.checks, TO.char.groupBuffs = {}, true
STATE.bags = { { id = 911, name = "Sacred Candle", count = 5 } }
STATE.party = { "party1", "party2", "party3" }
STATE.partyClass = { party1 = "WARRIOR", party2 = "MAGE", party3 = "ROGUE" }
STATE.partyBuffs = { party1 = {}, party2 = {}, party3 = {} }
STATE.noMana = { ["Prayer of Fortitude"] = true }; STATE.manaCost = { ["Prayer of Fortitude"] = 1695 }
refresh()
local nm = ids()["party:fortitude"]
assertEq(nm.action.spell, "Power Word: Fortitude", "short of mana for Prayer: the single buff instead")
assertEq(nm.action.unit, "party1", "on the first one who needs it")
assert(nm.detail:find("Not enough mana for Prayer of Fortitude, so one at a time", 1, true), "says why")
assertEq(nm.noMana, nil, "the single one can be afforded")
local mine = ids()["buff:fortitude"]
assertEq(mine.noMana, nil, "your own buff is affordable")
STATE.noMana["Power Word: Fortitude"] = true; STATE.manaCost["Power Word: Fortitude"] = 400; refresh()
nm, mine = ids()["party:fortitude"], ids()["buff:fortitude"]
assertEq(nm.action.spell, "Prayer of Fortitude", "neither affordable: the group version, greyed")
assertEq(nm.noMana, true, "greyed out")
assert(mine.detail:find("Not enough mana for Power Word: Fortitude (it costs 400)", 1, true), "with its cost")
local fb
for _, b in ipairs(TO.buttons) do if b.reminder and b.reminder.id == "buff:fortitude" then fb = b end end
assertEq(fb.icon.__desat, true, "the icon is grey")
STATE.noMana, STATE.manaCost = nil, nil; refresh()
assertEq(ids()["buff:fortitude"].noMana, nil, "with mana again: back to normal")

step("resurrect dead party members")
LEARN("Resurrection"); fire("SPELLS_CHANGED")
STATE.dead = { party2 = true, party3 = true }; STATE.outOfRange = { party2 = true }; refresh()
local rz = ids()["rez"]
assertEq(rz and rz.text, "2", "two dead")
assert(rz.detail:find("Dead: Name_party2, Name_party3", 1, true), "named")
assertEq(rz.action.spell .. " " .. rz.action.unit, "Resurrection party3", "click brings back the one in range")
assertEq(ids()["party:fortitude"].text, "1", "the dead aren't counted for buffs")
STATE.feign = { party3 = true }; refresh()
assertEq(ids()["rez"].action, nil, "Feign Death isn't dead; the other is too far")
STATE.feign = {}
STATE.noMana = { Resurrection = true }; refresh()
assertEq(ids()["rez"].noMana, true, "not enough mana for it: greyed")
STATE.noMana = nil
TO.char.checks.rez = false; refresh()
assertEq(ids()["rez"], nil, "can be turned off")
TO.char.checks = {}
STATE.dead, STATE.outOfRange = {}, {}
STATE.party, STATE.partyClass, STATE.partyBuffs, STATE.bags = {}, {}, {}, {}

step("a warning time for each buff")
STATE.buffs = { ["Power Word: Fortitude"] = 600 }; TO.db.warnMinutes = 3; refresh()
assertEq(ids()["buff:fortitude"], nil, "10 minutes left, 3 minute warning: nothing yet")
TO.char.warn["buff:fortitude"] = 15; refresh()
local wf = ids()["buff:fortitude"]
assertEq(wf and wf.warn, 900, "its own 15 minutes")
local wbtn
for _, b in ipairs(TO.buttons) do if b.reminder == wf then wbtn = b end end
assertEq(wbtn.urgency, "expiring", "orange: the border follows its own time too")
TO.char.warn["buff:fortitude"] = 0; STATE.buffs["Power Word: Fortitude"] = 30; refresh()
assertEq(ids()["buff:fortitude"], nil, "0: only once it's gone")
TO.char.warn = {}
if not (TO.config and TO.config:IsShown()) then TO:OpenConfig() end
TO:ShowOptionsTab("buffs")
local warnBox
for _, w in ipairs(listWidgets()) do
    if w.__kind == "EditBox" and w:IsVisible() and w.__text == "3" and not warnBox then warnBox = w end
end
assert(warnBox, "a Warn box beside the buff")
warnBox:SetText("12"); warnBox.__scripts.OnEditFocusLost(warnBox)
assertEq(TO.char.warn["buff:fortitude"], 12, "saved for that buff")
warnBox:SetText("3"); warnBox.__scripts.OnEditFocusLost(warnBox)
assertEq(TO.char.warn["buff:fortitude"], nil, "the Display tab's time again: nothing saved")
TO:OpenConfig()
STATE.buffs = {}

step("too many Soul Shards")
STATE.class = "WARLOCK"; SPELLBOOK, FUTURE = {}, {}
LEARN("Drain Soul"); fire("SPELLS_CHANGED")
TO.char.checks, TO.char.mins = {}, {}
STATE.bags = { { id = 6265, name = "Soul Shard", count = 20 }, { id = 6265, name = "Soul Shard", count = 14 } }
refresh()
local sm = ids()["reagent:shard:max"]
assertEq(sm and sm.text, "34/30", "34, more than the Max of 30")
assert(sm.detail:find("destroy 4", 1, true), "says how many to get rid of")
assertEq(ids()["reagent:shard"], nil, "and not low")
TO.char.mins["reagent:shard:max"] = 0; refresh()
assertEq(ids()["reagent:shard:max"], nil, "a Max of 0: no limit")
TO.char.mins = {}
TO.char.checks["reagent:shard"] = false; refresh()
assertEq(ids()["reagent:shard:max"], nil, "off with the Soul Shard check")
TO.char.checks = {}; STATE.bags = {}
-- Shards in a Soul Bag in the extra bag slot (bag 5) count too
STATE.extraBag = { { id = 6265, name = "Soul Shard", count = 3 }, { id = 6265, name = "Soul Shard", count = 2 } }
refresh()
assertEq(ids()["reagent:shard"], nil, "5 shards in the Soul Bag: not low")
assertEq(TO:BagCount({ "Soul Shard" }), 5, "all counted")
STATE.extraBag = nil

step("what's in your bank, remembered")
STATE.class = "PRIEST"; SPELLBOOK, FUTURE = {}, {}
LEARN("Prayer of Fortitude"); fire("SPELLS_CHANGED")
TO.char.checks, TO.char.auto, TO.char.custom = {}, {}, {}
TO.char.bankRestock = false   -- remembered even with the bank list off
STATE.bags = { { id = 931, name = "Sacred Candle", count = 4 } }
STATE.bank = { [6] = { { id = 931, name = "Sacred Candle", count = 20 }, { id = 931, name = "Sacred Candle", count = 5 } } }
fire("BANKFRAME_OPENED"); fire("BANKFRAME_CLOSED")
STATE.bank = nil
assertEq(TO.char.bankItems["sacred candle"], 25, "counted while it was open")
refresh()
assert(ids()["reagent:candle"].detail:find("25 more in your bank", 1, true), "and named in the reminder, away from it")
LOG = {}
SlashCmdList.TOPPEDOFFFOREVER("shop")
assert(lastLog("shopping list:"), "/topoff shop")
assert(lastLog("6 %a+ Candle .*all in your bank"), "what you need, and that the bank has it (any rank)")
STATE.bags = { { id = 931, name = "Sacred Candle", count = 40 } }; LOG = {}
SlashCmdList.TOPPEDOFFFOREVER("shop")
assert(lastLog("nothing, you're topped off"), "nothing to buy")
LOG = {}
SlashCmdList.TOPPEDOFFFOREVER("check")
assert(lastLog("shopping list"), "/topoff check ends with it too")
TO.char.bankItems, TO.char.bankRestock, STATE.bags = {}, true, {}

step("food and water light up when health or mana is low")
STATE.class = "MAGE"; TO.char.auto, TO.char.custom = {}, {}; TO.char.checks = {}
TO.char.customAlways, TO.char.glowLow = true, true
STATE.bags = {
    { id = 7951, name = "Wild Hog Shank", count = 20, tip = "Use: Restores 294 health over 21 sec. Must remain seated while eating." },
    { id = 7952, name = "Melon Juice", count = 20, tip = "Use: Restores 835 mana over 27 sec. Must remain seated while drinking." },
}
STATE.healthPct, STATE.manaPct = 0.4, 1; refresh()
local function glowOf(id)
    for _, b in ipairs(TO.buttons) do
        if b.reminder and b.reminder.id == id then
            local a = b.glow.__alpha
            return issecretvalue(a) and a.v or a
        end
    end
end
assertEq(glowOf("auto:food"), 1, "40% health: the food glows")
assertEq(glowOf("auto:water"), 0, "full mana: the water doesn't")
STATE.manaPct = 0.6; fire("UNIT_POWER_UPDATE", "player")
assertEq(glowOf("auto:water"), 0.5, "60% mana: half a glow, straight from the event")
STATE.buffs = { Food = 20 }; refresh()
assertEq(glowOf("auto:food"), 0, "already eating: no glow")
STATE.buffs = {}
TO.char.glowLow = false; refresh()
assertEq(glowOf("auto:food"), 0, "turned off")
TO.char.glowLow = true; STATE.healthPct, STATE.manaPct = nil, nil; STATE.bags = {}; TO.char.customAlways = false

step("food and water in another language")
STATE.locale = "deDE"
STATE.spellNames = { [433] = "Essen", [430] = "Trinken", [746] = "Erste Hilfe", [439] = "Heiltrank", [437] = "Mana wiederherstellen" }
ITEM_SPELL_TRIGGER_ONUSE, ITEM_MIN_LEVEL = "Benutzen:", "Benötigt Stufe %d"
STATE.bags = {
    { id = 7961, name = "Wildschweinhaxe", count = 20, spell = "Essen",
      tip = "Benötigt Stufe 25\nBenutzen: Stellt im Verlauf von 21 Sek. 294 Punkt(e) Gesundheit wieder her." },
    { id = 7962, name = "Brot", count = 20, spell = "Essen",
      tip = "Benutzen: Stellt im Verlauf von 18 Sek. 61 Punkt(e) Gesundheit wieder her." },
    { id = 7963, name = "Melonensaft", count = 5, spell = "Trinken",
      tip = "Benutzen: Stellt im Verlauf von 27 Sek. 835 Punkt(e) Mana wieder her." },
    { id = 7964, name = "Heiltrank", count = 3, spell = "Heiltrank",
      tip = "Benutzen: Stellt 455 bis 585 Punkt(e) Gesundheit wieder her." },
    { id = 7965, name = "Gewürztes Wolfsfleisch", count = 5, spell = "Essen",
      tip = "Benutzen: Stellt im Verlauf von 21 Sek. 294 Punkt(e) Gesundheit wieder her. Wenn Ihr mindestens 10 Sek. esst, erhaltet Ihr 8 Ausdauer für 15 Min." },
}
TO.char.auto = {}; refresh()
assertEq(TO.char.auto.food and TO.char.auto.food.name, "Wildschweinhaxe", "the biggest food, from its Use line")
assertEq(TO.char.auto.food.score, 294, "the amount, not the seconds")
assertEq(TO:ItemKind(7961).level, 25, "and its level, in that language")
assertEq(TO.char.auto.water and TO.char.auto.water.name, "Melonensaft", "water")
assertEq(TO.char.auto.healing and TO.char.auto.healing.score, 520, "a potion: the middle of its range")
assertEq(TO:ItemKind(7965).food, nil, "stat food isn't taken for plain food")
STATE.locale, STATE.spellNames, ITEM_SPELL_TRIGGER_ONUSE, ITEM_MIN_LEVEL = nil, nil, nil, nil
STATE.bags = {}; TO.char.auto = {}
step("destroying the last of a food stops its reminder")
-- You destroyed your only Haunch of Meat: the row named it at 0/20 until 1.14.3
local HAUNCH = "Use: Restores 243 health over 21 sec." .. EAT
STATE.class = "WARRIOR"; STATE.level = 20; TO.char.checks = {}; TO.char.custom = {}
TO.char.auto = {}; TO.char.autoMins = {}; TO.char.customAlways = true
STATE.bags = { { id = 9140, name = "Haunch of Meat", count = 1, tip = HAUNCH } }
refresh()
assertEq(TO.char.auto.food and TO.char.auto.food.name, "Haunch of Meat", "(tracked)")
TO.char.auto.food.min = 15
-- Eaten: it stays, that's when you need the reminder
STATE.bags = {}; refresh()
assertEq(ids()["auto:food"] and ids()["auto:food"].text, "0/15", "eaten: still reminds you, 0/15")
-- Destroyed: the confirm names it, then the item goes
STATE.bags = { { id = 9140, name = "Haunch of Meat", count = 1, tip = HAUNCH } }; refresh()
fire("DELETE_ITEM_CONFIRM", "Haunch of Meat", 1, 0, 0)
DeleteCursorItem()
STATE.bags = {}; fire("BAG_UPDATE_DELAYED"); refresh()
assertEq(TO.char.auto.food, nil, "destroyed the last one: not tracked any more")
assertEq(ids()["auto:food"], nil, "and not shown")
assertEq(TO.char.autoMins.food, 15, "your Min is kept for the next food")
STATE.bags = { { id = 9141, name = "Wild Hog Shank", count = 3, tip = "Use: Restores 294 health over 21 sec." .. EAT } }
refresh()
assertEq(TO.char.auto.food and TO.char.auto.food.min, 15, "the next food takes your Min")
-- Destroying some of a stack keeps it; and the mark wears off, so eating the rest later doesn't drop it
fire("DELETE_ITEM_CONFIRM", "Wild Hog Shank", 1, 0, 0); DeleteCursorItem()
STATE.bags[1].count = 1; refresh()
assertEq(TO.char.auto.food and TO.char.auto.food.name, "Wild Hog Shank", "some left: still tracked")
FAKE_TIME = FAKE_TIME + TO.DESTROY_WINDOW + 1
STATE.bags = {}; refresh()
assertEq(TO.char.auto.food and TO.char.auto.food.name, "Wild Hog Shank", "eaten later: still tracked")
-- A confirm you cancelled doesn't count for a later destroy without one
fire("DELETE_ITEM_CONFIRM", "Wild Hog Shank", 1, 0, 0)
FAKE_TIME = FAKE_TIME + 200; DeleteCursorItem(); refresh()
assertEq(TO.char.auto.food and TO.char.auto.food.name, "Wild Hog Shank", "an old confirm doesn't count")
STATE.bags = {}; TO.char.auto = {}; TO.char.autoMins = {}; TO.char.customAlways = false; STATE.level = nil

step("food you've run out of is greyed, and Shift + right-click forgets it")
-- You ate your last Dwarven Mild: it stays as a reminder, but greyed out
local MILD = "Use: Restores 1392 health over 27 sec." .. EAT
STATE.class = "WARRIOR"; STATE.level = 40; TO.char.checks = {}; TO.char.custom = {}
TO.char.auto = {}; TO.char.autoMins = {}; TO.char.customAlways = true
STATE.bags = { { id = 9150, name = "Dwarven Mild", count = 3, tip = MILD } }
refresh()
local function foodButton()
    for _, b in ipairs(TO.buttons) do
        if b:IsShown() and b.reminder and b.reminder.id == "auto:food" then return b end
    end
end
assertEq(foodButton().reminder.forget, nil, "(carrying some: a Shift + right-click hides it for a while, as before)")
assertEq(foodButton().icon.__desat and true or false, false, "(and it's in colour)")
STATE.bags = {}; refresh()
local fb = foodButton()
assert(fb, "ate the last one: still shown, to remind you")
assertEq(fb.reminder.text, "0/20", "at 0")
assertEq(fb.icon.__desat and true or false, true, "greyed out")
assertEq(fb.reminder.forget, "food", "and can be forgotten")
assert(fb.reminder.detail:find("Shift + right-click to stop tracking it", 1, true), "the tooltip says how")
TO.char.auto.food.min = 12
SHIFT = true; fb.__scripts.PostClick(fb, "RightButton", false); SHIFT = false
refresh()
assertEq(TO.char.auto.food, nil, "Shift + right-click: no longer tracked")
assertEq(TO.snoozed["auto:food"], nil, "(forgotten, not just hidden for 10 minutes)")
assertEq(foodButton(), nil, "and gone from the bar")
assertEq(TO.char.autoMins.food, 12, "your Min is kept")
STATE.bags = { { id = 9151, name = "Wild Hog Shank", count = 3, tip = "Use: Restores 294 health over 21 sec." .. EAT } }
refresh()
assertEq(TO.char.auto.food and TO.char.auto.food.name, "Wild Hog Shank", "the next food you carry is picked")
assertEq(TO.char.auto.food.min, 12, "with your Min")
STATE.bags = {}; TO.char.auto = {}; TO.char.autoMins = {}; TO.char.customAlways = false; STATE.level = nil

step("gathering tracking: Find Minerals and Find Herbs")
STATE.class = "WARRIOR"; STATE.buffs = {}; STATE.bags = {}; TO.char.checks = {}
SPELLBOOK, FUTURE = {}, {}
LEARN("Battle Shout")
fire("SPELLS_CHANGED"); refresh()
assertEq(ids().track, nil, "no gathering skill: no tracking reminder")
LEARN("Find Minerals")
STATE.tracking = { { name = "Find Minerals", active = false, spellID = 2580 }, { name = "Track Humanoids", active = true } }
fire("SPELLS_CHANGED"); refresh()
local tr = ids().track
assert(tr, "a Miner not tracking minerals is reminded")
assertEq(tr.label, "Find Minerals", "named after the spell")
assertEq(tr.action.spell, "Find Minerals", "the click casts it")
assertEq(TO:IsBuffReminder(tr), true, "on the buff row")
local tb
for _, b in ipairs(TO.buttons) do if b.reminder and b.reminder.id == "track" then tb = b end end
assertEq(tb.__attrs.spell, "Find Minerals", "the button casts Find Minerals")
STATE.tracking[1].active = true
fire("MINIMAP_UPDATE_TRACKING"); refresh()
assertEq(ids().track, nil, "tracking minerals: no reminder")
STATE.tracking[1].active = false
STATE.instance = true; refresh()
assert(ids().track, "in dungeons too: they have herbs and nodes")
STATE.instance = nil; refresh()
assert(ids().track, "and outside")
-- Both skills: one tracking at a time, either counts; you pick which the click turns on
LEARN("Find Herbs")
STATE.tracking[2] = { name = "Find Herbs", active = true, spellID = 2383 }
fire("SPELLS_CHANGED"); refresh()
assertEq(ids().track, nil, "tracking herbs counts too")
STATE.tracking[2].active = false; refresh()
assertEq(ids().track.action.spell, "Find Minerals", "both known: the first by default")
TO.char.prefs.track = "Find Herbs"; refresh()
assertEq(ids().track.action.spell, "Find Herbs", "your pick")
-- A client that shows tracking as a buff
STATE.tracking = nil; STATE.buffs = { ["Find Herbs"] = 0 }; refresh()
assertEq(ids().track, nil, "tracking shown as a buff counts")
STATE.buffs = {}
TO:SetEnabled("track", false); refresh()
assertEq(ids().track, nil, "can be turned off")
TO:SetEnabled("track", true)
TO:OpenConfig(); TO:BuildChecksList()
TO.char.prefs.track = nil; STATE.tracking = nil
SPELLBOOK, FUTURE = {}, {}; fire("SPELLS_CHANGED"); refresh()

step("icon alignment: left by default, or centered")
TO.db.iconAlign = "left"   -- the options test above clicked through the choices
TO.char.locked, TO.db.onlyInInstance, TO.db.iconSize, TO.db.iconsPerRow = false, false, 40, 2
local three = { { id = "a", label = "A" }, { id = "b", label = "B" }, { id = "c", label = "C" } }
local function xOf(i) return TO.buttons[i].__pos[1] end
TO:Layout(three)
assertEq(TO.main.__size[1], 84, "two per row: two icons wide")
assertEq(xOf(1) .. "," .. xOf(2) .. "," .. xOf(3), "0,44,0", "left: each row starts at the left edge")
TO.db.iconAlign = "center"
TO:Layout(three)
assertEq(TO.main.__size[1], 84, "centering doesn't change the frame's size")
assertEq(xOf(1) .. "," .. xOf(2) .. "," .. xOf(3), "0,44,22", "center: the short row sits in the middle")
TO.db.iconAlign = "right"
TO:Layout(three)
assertEq(xOf(1) .. "," .. xOf(2) .. "," .. xOf(3), "0,44,44", "right: the short row ends at the right edge")
TO.db.iconAlign = "center"
TO.db.iconsPerRow = 8
TO:Layout({ { id = "a", label = "A" } })
assertEq(xOf(1), 22, "center: one icon in the middle of the two-icon-wide frame")
TO:Layout({ { id = "a", label = "A" }, { id = "b", label = "B" } })
assertEq(xOf(1) .. "," .. xOf(2), "0,44", "a full row is the same either way")
-- Buffs and things to top off are separate rows: each is centered on its own
local mixed = { { id = "buff:x", label = "X", kind = "buff" }, { id = "b", label = "B" }, { id = "c", label = "C" },
    { id = "d", label = "D" } }
local isBuff = TO.IsBuffReminder
TO.IsBuffReminder = function(_, r) return r.kind == "buff" end
TO:Layout(mixed)
TO.IsBuffReminder = isBuff
assertEq(TO.main.__size[1], 128, "three to top off: three icons wide")
assertEq(xOf(1), 44, "the lone buff is centered over them")
assertEq(xOf(2) .. "," .. xOf(3) .. "," .. xOf(4), "0,44,88", "the full row fills the width")
TO.db.iconAlign = "middle"   -- not a choice: treated as left
TO:Layout({ { id = "a", label = "A" } })
assertEq(xOf(1), 0, "an unknown value lines up on the left")
-- The combat bar follows the setting too
TO.db.iconAlign = "center"; TO.db.shown = true; TO.db.hideInCombat = true; TO.db.combatBar = true
TO.mainSize = { 172, 40 }
local combatItems = TO.CombatItems
TO.CombatItems = function() return { { id = 141, name = "Healing Potion", slot = { label = "Healing potion" } } } end
TO:LayoutCombatBar()
assertEq(TO.combat.__size[1], 172, "combat bar: as wide as the reminders")
assertEq(TO.combat.buttons[1].__pos[1], 66, "combat bar: its potion is centered")
TO.db.iconAlign = "right"; TO:LayoutCombatBar()
assertEq(TO.combat.buttons[1].__pos[1], 132, "combat bar: on the right")
TO.db.iconAlign = "left"; TO:LayoutCombatBar()
assertEq(TO.combat.buttons[1].__pos[1], 0, "combat bar: left again")
TO.CombatItems = combatItems
-- The option on the Display tab
if not TO.config:IsShown() then TO:OpenConfig() end
TO:ShowOptionsTab("display")
local alignDD
for _, f in ipairs(ALL_FRAMES) do if f.isAlign then alignDD = f end end
assert(alignDD, "Display tab has an Icon alignment choice")
TO:OpenConfig(); TO:OpenConfig()
assertEq(alignDD:GetText(), "Left", "shows Left by default")
click(alignDD)
assertEq(TO.db.iconAlign, "center", "picking Center saves it")
assertEq(alignDD:GetText(), "Center", "and shows it")
click(alignDD)
assertEq(TO.db.iconAlign, "right", "then Right")
assertEq(alignDD:GetText(), "Right", "and shows it")
click(alignDD)
assertEq(TO.db.iconAlign, "left", "and back to Left")
TO.db.iconsPerRow = 8

step("Forever stat food: every Well Fed stat, from the game's own tooltips")
-- Real WoW Forever "Use:" lines (Wowhead's WoW Forever item tooltips), one per wording
local FS = "Must remain seated while eating. If you spend at least 10 sec eating, you will become well fed and gain "
local XP = " for 15 min. Additionally, experience gained from kills is increased by 5%."
local DRINK = "Must remain seated while drinking. If you spend at least 10 sec eating, you will become well fed and gain "
local FOREVER_FOOD = {
    -- id, name, use line, stat, amount (nil = not stat food)
    { 13928, "Grilled Squid", "Restores 2065 health over 30 sec. " .. FS .. "1% Critical Strike chance" .. XP, "crit", 1 },
    { 13929, "Hot Smoked Bass", "Restores 2065 health over 30 sec. " .. FS .. "1% Critical Strike chance" .. XP, "crit", 1 },
    { 13934, "Mightfish Steak", "Restores 2065 health over 30 sec. " .. FS .. "40 Attack Power" .. XP, "ap", 40 },
    { 13935, "Baked Salmon", "Restores 2065 health over 30 sec. " .. FS .. "28 Spell Damage" .. XP, "sp", 28 },
    { 250071, "Steaming Stag Steak", "Restores 2065 health over 30 sec. " .. FS .. "20 Strength" .. XP, "str", 20 },
    { 250072, "Swiftstrike Steak", "Restores 2065 health over 30 sec. " .. FS .. "20 Agility" .. XP, "agi", 20 },
    { 250068, "Savory Turtle Stew", "Restores 2065 health over 30 sec. " .. FS .. "20 Stamina" .. XP, "sta", 20 },
    { 250075, "Prehistoric Pulled Raptor", "Restores 2065 health over 30 sec. " .. FS .. "20 Intellect" .. XP, "int", 20 },
    { 249870, "Sage's Tea", "Restores 2821 mana over 30 sec. " .. DRINK .. "44 Healing Power" .. XP, "heal", 44 },
    { 249876, "Wicked Smoothie", "Restores 2821 mana over 30 sec. " .. DRINK .. "20 Spirit" .. XP, "spi", 20 },
    { 286152, "Plated Armorfish", "Restores 1338 health over 30 sec. Must remain seated while eating. If you spend at least 10 sec eating you will become well fed and gain 150 Armor" .. XP, "armor", 150 },
    { 238638, "Filet o' Flank", "Restores 2452 health over 30 sec. Must remain seated while eating. If you spend at least 10 sec eating you will become Well Fed and gain 25 Agility and 10 Stamina for 15 min.", "agi", 25 },
    { 21023, "Dirge's Kickin' Chimaerok Chops", "Restores 2452 health over 30 sec. Must remain seated while eating. If you spend at least 10 seconds eating you will become well fed and gain 25 Stamina for 15 min.", "sta", 25 },
    { 16971, "Clamlette Surprise", "Restores 1338 health over 30 sec. Must remain seated while eating. If you spend at least 10 seconds eating you will become well fed and gain 12 Stamina and Spirit for 15 min.", "spi", 12 },
    -- Profession skill or movement speed only: experience food (and still plain food)
    { 8957, "Spinefin Halibut", "Restores 1338 health over 30 sec. " .. FS .. "18 Fishing Skill" .. XP, "xp", 5 },
    { 267341, "Sweetpaw Jam", "Restores 2065 health over 30 sec. " .. FS .. "15% movement speed while in Hyjal" .. XP, "xp", 5 },
    -- Not stat food: no Well Fed at all
    { 4599, "Cured Ham Steak", "Restores 1392 health over 30 sec. Must remain seated while eating." },
}
STATE.class = "ROGUE"; STATE.level = 60; STATE.buffs = {}; STATE.talents = nil; STATE.roles = {}
TO.char.auto = {}; TO.char.statFocus = nil
STATE.bags = {}
for _, f in ipairs(FOREVER_FOOD) do
    STATE.bags[#STATE.bags + 1] = { id = f[1], name = f[2], count = 5, tip = "Requires Level 55\nUse: " .. f[3] }
end
refresh()
for _, f in ipairs(FOREVER_FOOD) do
    local k = TO:ItemKind(f[1])
    if f[4] then
        assert(k.stats, f[2] .. " is read as stat food")
        assertEq(k.stats[f[4]], f[5], f[2] .. ": " .. f[4])
        if f[4] ~= "xp" then
            assertEq(k.food, nil, f[2] .. " isn't taken for plain food")
            assertEq(k.water, nil, f[2] .. " isn't taken for water")
        end
    else
        assertEq(k.stats, nil, f[2] .. " has no stat to track")
    end
end
assertEq(TO:ItemKind(238638).stats.sta, 10, "Filet o' Flank: both stats")
assertEq(TO:ItemKind(16971).stats.sta, 12, "Clamlette Surprise: Stamina and Spirit")
assertEq(TO:ItemKind(8957).food, 1338, "Fishing food is still food")
assertEq(TO.STAT_LABELS.crit, "Critical strike", "Critical strike in the stat food choice")
assertEq(TO.STAT_LABELS.armor, "Armor", "Armor in the stat food choice")
-- Rogue: Agility first, then critical strike
assertEq(TO.char.auto.statfood.name, "Filet o' Flank", "rogue: the best Agility food")
local function without(...)
    local drop = {}
    for _, id in ipairs({ ... }) do drop[id] = true end
    local out = {}
    for _, b in ipairs(STATE.bags) do if not drop[b.id] then out[#out + 1] = b end end
    STATE.bags = out
end
without(238638, 250072)
TO.char.auto = {}; refresh()
assertEq(TO:ItemKind(13928).stats.crit, 1, "Grilled Squid read")
assert(TO.char.auto.statfood.name == "Grilled Squid" or TO.char.auto.statfood.name == "Hot Smoked Bass",
    "rogue without Agility food: the critical strike food")
assertEq(TO.autoHave.statfood, 10, "Grilled Squid and Hot Smoked Bass count together")
-- Critical strike can be picked; a Warrior takes it after Strength
STATE.class = "WARRIOR"; TO.char.auto = {}; refresh()
assertEq(TO.char.auto.statfood.name, "Steaming Stag Steak", "warrior: Strength first")
TO:SetStatFocus("crit"); refresh()
assert(TO.char.auto.statfood.name == "Grilled Squid" or TO.char.auto.statfood.name == "Hot Smoked Bass",
    "Critical strike picked: the squid")
TO:SetStatFocus(nil)
without(250071); TO.char.auto = {}; refresh()
assert(TO.char.auto.statfood.name == "Grilled Squid" or TO.char.auto.statfood.name == "Hot Smoked Bass",
    "warrior: critical strike before attack power")
-- Healers take the tea; it isn't their water
STATE.class = "PRIEST"; STATE.talents = { { "Discipline", 21 }, { "Holy", 30 }, { "Shadow", 0 } }
TO.char.auto = {}; refresh()
assertEq(TO.char.auto.statfood.name, "Sage's Tea", "holy priest: the healing tea")
assertEq(TO.char.auto.water, nil, "stat tea and smoothie aren't counted as water")
-- Tanks: armor food counts
STATE.class = "PALADIN"; STATE.talents = { { "Holy", 0 }, { "Protection", 31 }, { "Retribution", 5 } }
STATE.bags = { { id = 286152, name = "Plated Armorfish", count = 5, tip = "Use: " .. FOREVER_FOOD[11][3] } }
TO.char.auto = {}; refresh()
assertEq(TO.char.auto.statfood.name, "Plated Armorfish", "protection paladin: armor food")
STATE.talents = nil; STATE.bags = {}; TO.char.auto = {}; refresh()

step("talent tree with the most points: a Restoration Druid takes Sage's Tea")
do
-- On Forever every class has one specialization (the class), so the tree comes from the
-- talent config's groups and their spent points (C_Traits), as Blizzard's talent window reads them
local TEA = { id = 249870, name = "Sage's Tea", count = 10, tip = "Requires Level 45\nUse: Restores 3,525 mana over 30 sec. "
    .. "Must remain seated while drinking. If you spend at least 10 sec eating, you will become well fed and gain "
    .. "44 Healing Power for 15 min. Additionally, experience gained from kills is increased by 5%. (1 Sec Cooldown)" }
local STEW = { id = 250068, name = "Savory Turtle Stew", count = 30, tip = "Requires Level 55\nUse: Restores 2065 health over 30 sec. "
    .. FS .. "20 Stamina" .. XP }
STATE.class = "DRUID"; STATE.level = 60; STATE.buffs = {}; STATE.roles = {}; TO.char.statFocus = nil
STATE.bags = { TEA, STEW }
STATE.talents = { { "Balance", 0 }, { "Feral Combat", 5 }, { "Restoration", 31 } }
TO.char.auto = {}; refresh()
assertEq(TO:TopTalentTree(), "Restoration", "the tree with the most points")
assertEq((TO:PlayerSpecRole()), "healer", "restoration druid: healer")
assertEq(TO.char.auto.statfood.name, "Sage's Tea", "restoration druid: the healing tea, not the Stamina stew")
-- Switching trees follows: Feral takes the Stamina food again
STATE.talents = { { "Balance", 0 }, { "Feral Combat", 31 }, { "Restoration", 5 } }; refresh()
assertEq(TO.char.auto.statfood.name, "Savory Turtle Stew", "feral druid: the Stamina food")
STATE.talents = { { "Balance", 0 }, { "Feral Combat", 0 }, { "Restoration", 51 } }; refresh()
assertEq(TO.char.auto.statfood.name, "Sage's Tea", "back to restoration: the tea again")
-- A tie or no points: no tree, so the group role decides
STATE.talents = { { "Balance", 10 }, { "Feral Combat", 0 }, { "Restoration", 10 } }
assertEq(TO:TopTalentTree(), nil, "a tie names no tree")
STATE.talents = { { "Balance", 0 }, { "Feral Combat", 0 }, { "Restoration", 0 } }
assertEq(TO:TopTalentTree(), nil, "no points: no tree")
STATE.roles = { player = "HEALER" }
assertEq((TO:PlayerSpecRole()), "healer", "no points: the group role")
-- The class's single specialization ("Druid") isn't taken for a tree
STATE.roles = {}
assertEq(TO:PlayerSpecRole(), nil, "no points and no role: no role")
STATE.talents = nil; STATE.bags = {}; TO.char.auto = {}; refresh()
end

step("experience-only Well Fed food (Bristle Whisker Catfish) while leveling")
-- Forever's own tooltip (warcraft.wiki.gg, Forever version of item 4593)
local CATFISH = { id = 4593, name = "Bristle Whisker Catfish", count = 10, tip = "Requires Level 15\nUse: Restores 531 "
    .. "health over 24 sec. Must remain seated while eating. If you spend at least 10 seconds eating you will become "
    .. "well fed and gain 8 Fishing Skill for 15 min. Additionally, experience gained from kills is increased by 5%." }
local STEAK = { id = 250072, name = "Swiftstrike Steak", count = 3, tip = "Requires Level 55\nUse: "
    .. FOREVER_FOOD[6][3] }
STATE.class = "ROGUE"; STATE.level = 30; STATE.maxLevel = 60; STATE.buffs = {}
TO.char.auto = {}; TO.char.statFocus = nil; TO.char.checks = {}; TO.char.wellFedWhere = "everywhere"
STATE.bags = { CATFISH }
refresh()
local ck = TO:ItemKind(4593)
assert(ck.stats and ck.xpOnly, "the catfish is read as experience food")
assertEq(ck.stats.xp, 5, "5% experience")
assertEq(ck.food, 531, "and it's still food")
assertEq(TO.char.auto.statfood and TO.char.auto.statfood.name, "Bristle Whisker Catfish", "leveling: it's your Well Fed food")
assertEq(TO.char.auto.food and TO.char.auto.food.name, "Bristle Whisker Catfish", "and your normal food")
local wf = ids()["wellfed"]
assert(wf, "Well Fed reminder while leveling")
assertEq(wf.action and wf.action.use, "item:4593", "the click eats the catfish")
assertEq(wf.icon, "item:Bristle Whisker Catfish", "its icon")
assert(wf.detail:find("Eat Bristle Whisker Catfish (10 in your bags)", 1, true), "its name and count in the tooltip")
-- A food with a real stat wins, whatever its stat
STATE.level = 58; STATE.bags = { CATFISH, STEAK }; TO.char.auto = {}; refresh()
assertEq(TO.char.auto.statfood.name, "Swiftstrike Steak", "real stat food comes first")
STATE.class = "MAGE"; STATE.bags = { CATFISH }; TO.char.auto = {}; refresh()
STATE.bags = { CATFISH, STEAK }; refresh()
assertEq(TO.char.auto.statfood.name, "Swiftstrike Steak", "even a stat your class doesn't use beats experience only")
-- A stat you picked yourself: not experience food
STATE.class = "ROGUE"; STATE.bags = { CATFISH }; TO.char.auto = {}; TO:SetStatFocus("agi"); refresh()
assertEq(TO.char.auto.statfood, nil, "a picked stat: the catfish isn't taken")
TO:SetStatFocus(nil); refresh()
assertEq(TO.char.auto.statfood and TO.char.auto.statfood.name, "Bristle Whisker Catfish", "back on Automatic")
-- At the level cap there's no experience to gain: it's dropped
STATE.level = 60; refresh()
assertEq(TO.char.auto.statfood, nil, "level cap: the catfish stops being Well Fed food")
assertEq(TO.char.auto.food and TO.char.auto.food.name, "Bristle Whisker Catfish", "but it's still your food")
assertEq(ids()["wellfed"] and ids()["wellfed"].action, nil, "no catfish to eat for Well Fed")
STATE.level = nil; STATE.maxLevel = nil; STATE.bags = {}; TO.char.auto = {}; TO.char.wellFedWhere = "instance"; refresh()

step("Forever elixirs and flasks without Elixir or Flask in their name")
STATE.class = "WARRIOR"
STATE.bags = { { id = 8410, name = "R.O.I.D.S.", count = 2, spell = "Rage of Ages" },
    { id = 20079, name = "Spirit of Zanza", count = 1, spell = "Spirit of Zanza" },
    { id = 246948, name = "Distilled Firewater", count = 3, spell = "Distilled Firewater" },
    { id = 274274, name = "Flask of Natural Aggression", count = 1, spell = "Natural Aggression" },
    { id = 2593, name = "Flask of Stormwind Tawny", count = 4 },
    { id = 2287, name = "Haunch of Meat", count = 4 } }
refresh()
local names = {}
for _, e in ipairs(TO:BagElixirs()) do names[e.name] = true end
assert(names["R.O.I.D.S."], "R.O.I.D.S. listed")
assert(names["Spirit of Zanza"], "Spirit of Zanza listed")
assert(names["Distilled Firewater"], "Distilled Firewater listed")
assert(names["Flask of Natural Aggression"], "Forever flask listed")
assertEq(names["Flask of Stormwind Tawny"], nil, "Flask of Stormwind Tawny is just a drink")
assertEq(names["Haunch of Meat"], nil, "food isn't an elixir")
TO.char.elixirs = {}; TO.char.elixirWhere = "everywhere"
TO:TrackElixir("R.O.I.D.S.", true); refresh()
assert(ids()["elixir:r.o.i.d.s."], "R.O.I.D.S. missing: reminder")
STATE.buffs = { ["Rage of Ages"] = 3000 }; refresh()
assertEq(ids()["elixir:r.o.i.d.s."], nil, "its buff found by its spell name")
TO.char.elixirs = {}; TO.char.elixirWhere = "instance"; STATE.buffs = {}; STATE.bags = {}; refresh()

step("conjured water and food are used first")
STATE.class = "PRIEST"; SPELLBOOK, FUTURE = {}, {}; fire("SPELLS_CHANGED")
STATE.buffs = {}; TO.char.checks = {}; TO.char.auto = {}; TO.char.custom = {}; TO.char.customAlways = true
local SIT_DRINK = " Must remain seated while drinking."
STATE.bags = { { id = 1645, name = "Moonberry Juice", count = 17, tip = "Use: Restores 1992 mana over 30 sec." .. SIT_DRINK },
    { id = 8079, name = "Conjured Crystal Water", count = 20, tip = "Requires Level 55\nUse: Restores 4200 mana over 30 sec." .. SIT_DRINK },
    { id = 8078, name = "Conjured Sparkling Water", count = 5, tip = "Requires Level 45\nUse: Restores 2934 mana over 30 sec." .. SIT_DRINK },
    { id = 8076, name = "Conjured Sweet Roll", count = 4, tip = "Use: Restores 1392 health over 30 sec. Must remain seated while eating." },
    { id = 4601, name = "Soft Banana Bread", count = 20, tip = "Use: Restores 874 health over 27 sec. Must remain seated while eating." } }
refresh()
assertEq(TO.char.auto.water and TO.char.auto.water.name, "Moonberry Juice", "the bought water is still the one tracked")
local wr = ids()["auto:water"]
assertEq(wr and wr.action.use, "item:8079", "the click drinks the best conjured water first")
assertEq(wr.label, "Conjured Crystal Water", "the icon is named after what the click uses")
assertEq(wr.icon, "item:Conjured Crystal Water", "and shows its picture")
assertEq(wr.text, "42/20", "the count is everything you can drink: 25 conjured and 17 bought")
assertEq(wr.low, false, "plenty to drink: not low")
assert(wr.detail:find("25 conjured, 17 Moonberry Juice", 1, true), "the tooltip splits it")
assertEq(ids()["auto:food"].action.use, "item:8076", "conjured food is eaten first too")
STATE.level = 20; refresh()
wr = ids()["auto:water"]
assertEq(wr.action.use, "item:1645", "conjured water too high a level for you: the bought one")
assertEq(wr.label, "Moonberry Juice", "named after it")
assertEq(wr.text, "17/20", "and counting only it")
STATE.level = nil
STATE.bags[1].count = 0; table.remove(STATE.bags, 1); refresh()
wr = ids()["auto:water"]
assertEq(wr.text, "25/20", "out of bought water: the conjured still counts")
assertEq(wr.action.use, "item:8079", "but the click still drinks conjured water")
assertEq(wr.noItem, nil, "and it isn't greyed out")
assertEq(wr.forget, "water", "Shift + right-click can still forget it")
STATE.bags = { { id = 1645, name = "Moonberry Juice", count = 17, tip = "Use: Restores 1992 mana over 30 sec." .. SIT_DRINK } }
refresh()
wr = ids()["auto:water"]
assertEq(wr.action.use, "item:1645", "no conjured water: the bought one")
assertEq(wr.text, "17/20", "17 of 20")
STATE.bags = {}; TO.char.auto = {}; TO.char.customAlways = false

step("weapon: a Rogue's poison and stone tracked apart (issue #14)")
-- Just Instant Poison set (the default) or nothing set: a stone in your bags gets its own
-- icon, and a stone on the weapon never stands in for the missing poison.
STATE.class = "ROGUE"; STATE.level = 60; STATE.mh, STATE.oh = 900, 901
STATE.weaponTypes = { [900] = 15, [901] = 4 }   -- a dagger and a mace
STATE.bags = { { id = 12, name = "Instant Poison III", count = 5 },
    { id = 12404, name = "Dense Sharpening Stone", count = 4 }, { id = 12643, name = "Dense Weightstone", count = 4 } }
TO.char.checks = {}; TO.char.mins = {}; TO.char.weapon = {}
STATE.enchants = { mh = {}, oh = {} }; refresh()
r = ids()
assertEq(r["weapon:mh"] and r["weapon:mh"].action.item, "Instant Poison III", "nothing on: the poison")
assertEq(r["weapon:mh:2"] and r["weapon:mh:2"].action.item, "Dense Sharpening Stone", "and the stone, apart")
assertEq(r["weapon:mh:2"].action.slot, 16, "on the main hand")
assertEq(r["weapon:oh:2"] and r["weapon:oh:2"].action.item, "Dense Weightstone", "a weightstone for the mace")
-- Stone on, poison not: the poison is still asked for (it used to count as done)
STATE.enchants = { mh = { { 1800000, 0 } }, oh = {} }; refresh()
r = ids()
assert(r["weapon:mh"], "a stone on the weapon isn't the poison")
assert(r["weapon:mh"].detail:find("No poison on it", 1, true), "the tooltip says the poison is missing")
assertEq(r["weapon:mh:2"], nil, "the stone is on")
-- Poison on, stone not
STATE.enchants = { mh = { { 1800000, 80 } }, oh = {} }; refresh()
r = ids()
assertEq(r["weapon:mh"], nil, "the poison is on")
assert(r["weapon:mh:2"], "the stone isn't")
-- Each runs out on its own clock
STATE.enchants = { mh = { { 1800000, 80 }, { 60 * 1000, 0 } }, oh = {} }; refresh()
r = ids()
assertEq(r["weapon:mh"], nil, "the poison has time")
assertEq(r["weapon:mh:2"] and r["weapon:mh:2"].text, "1m", "the stone's own time")
STATE.enchants = { mh = { { 60 * 1000, 80 }, { 1800000, 0 } }, oh = {} }; refresh()
r = ids()
assertEq(r["weapon:mh"] and r["weapon:mh"].text, "1m", "the poison's own time, not the stone's")
assertEq(r["weapon:mh:2"], nil, "the stone has time")
-- Blank and Instant Poison set work the same
TO.char.weapon = { mh = "Instant Poison" }
STATE.enchants = { mh = {}, oh = {} }; refresh()
assert(ids()["weapon:mh:2"], "Instant Poison set: the stone too")
TO.char.weapon = { mh = "" }; refresh()
assertEq(ids()["weapon:mh"] and ids()["weapon:mh"].action.item, "Instant Poison III", "blank: the poison from your bags")
assertEq(ids()["weapon:mh:2"] and ids()["weapon:mh:2"].action.item, "Dense Sharpening Stone", "and the stone")
-- No stone in your bags: just the poison, as before
TO.char.weapon = {}
STATE.bags = { { id = 12, name = "Instant Poison III", count = 5 } }; refresh()
assert(ids()["weapon:mh"], "no stone carried: the poison")
assertEq(ids()["weapon:mh:2"], nil, "and no stone icon")
STATE.bags = { { id = 12404, name = "Dense Sharpening Stone", count = 4 } }; refresh()
assertEq(ids()["weapon:mh"] and ids()["weapon:mh"].action, nil, "no poison carried: the poison icon has nothing to click")
assertEq(ids()["weapon:mh:2"] and ids()["weapon:mh:2"].action.item, "Dense Sharpening Stone", "the stone is still asked for")
-- The switch turns the stone off; the poison stays matched on its own
STATE.bags = { { id = 12, name = "Instant Poison III", count = 5 },
    { id = 12404, name = "Dense Sharpening Stone", count = 4 } }
TO.char.checks["weapon:stone"] = false
STATE.enchants = { mh = {}, oh = {} }; refresh()
assertEq(ids()["weapon:mh:2"], nil, "stone switched off: no stone icon")
assert(ids()["weapon:mh"], "just the poison")
STATE.enchants = { mh = { { 1800000, 0 } }, oh = {} }; refresh()
assert(ids()["weapon:mh"], "a stone on the weapon still isn't the poison")
assert(ids()["weapon:mh"].detail:find("No poison on it", 1, true), "and its tooltip says so")
TO.char.checks["weapon:stone"] = nil
-- Below level 20: no poisons, one icon for the stone, as before
STATE.level = 15; STATE.enchants = { mh = {}, oh = {} }; refresh()
assertEq(ids()["weapon:mh"] and ids()["weapon:mh"].action.item, "Dense Sharpening Stone", "below 20: the stone")
assertEq(ids()["weapon:mh:2"], nil, "one icon")
STATE.level = 60
-- Other classes: one item, any enhancement counts, as before
STATE.class = "WARRIOR"; refresh()
assertEq(ids()["weapon:mh"] and ids()["weapon:mh"].action.item, "Dense Sharpening Stone", "a Warrior: the stone")
assertEq(ids()["weapon:mh:2"], nil, "one icon")
STATE.enchants = { mh = { { 1800000, 0 } }, oh = {} }; refresh()
assertEq(ids()["weapon:mh"], nil, "whatever's on counts")
STATE.class = "ROGUE"
-- /topoff check names both
SlashCmdList.TOPPEDOFFFOREVER("check")
assert(lastLog("Main hand: automatic — found Dense Sharpening Stone"), "/topoff check names the stone")
-- The switch is on the Buffs tab for Rogues
if not (TO.config and TO.config:IsShown()) then TO:OpenConfig() end
TO:ShowOptionsTab("buffs")
assert(switch("Stone or oil too"), "Buffs tab: the stone switch")
assertEq(switch("Stone or oil too"):IsOn(), true, "on to start")
click(switch("Stone or oil too"))
assertEq(TO:IsEnabled("weapon:stone", true), false, "a click turns it off")
click(switch("Stone or oil too"))
TO.char.checks = {}; TO.char.weapon = {}; STATE.enchants = nil; STATE.enchant = {}
STATE.weaponTypes, STATE.bags, STATE.oh = nil, {}, nil; refresh()

step("weapon: a Warlock's Firestone or Spellstone tracked apart from the oil (issue #15)")
-- Forever's Firestone and Spellstone are weapon imbues (Enum.ItemEnchantType.Imbue, 3) that go
-- on beside an oil (a temporary enchant, 2). A stone on the weapon mustn't hide a missing oil.
STATE.class = "WARLOCK"; STATE.level = 60; STATE.mh, STATE.oh = 900, nil
STATE.weaponTypes = { [900] = 10 }   -- a staff
STATE.bags = { { id = 13603, name = "Major Spellstone", count = 1 },
    { id = 20749, name = "Brilliant Wizard Oil", count = 3 } }
TO.char.checks = {}; TO.char.mins = {}; TO.char.weapon = {}
STATE.enchants = { mh = {}, oh = {} }; refresh()
r = ids()
assertEq(r["weapon:mh"] and r["weapon:mh"].action.item, "Brilliant Wizard Oil", "nothing on: the oil")
assertEq(r["weapon:mh:2"] and r["weapon:mh:2"].action.item, "Major Spellstone", "and the stone, apart")
assertEq(r["weapon:mh:2"].action.slot, 16, "on the main hand")
assert(r["weapon:mh:2"].detail:find("No Firestone or Spellstone on it", 1, true), "the stone's tooltip")
-- Stone on, oil not: the oil is still asked for (the stone used to count as done)
STATE.enchants = { mh = { { 3600000, 0, 3 } }, oh = {} }; refresh()
r = ids()
assert(r["weapon:mh"], "a Spellstone on the weapon isn't the oil")
assert(r["weapon:mh"].detail:find("No oil or stone on it", 1, true), "the tooltip says the oil is missing")
assertEq(r["weapon:mh:2"], nil, "the stone is on")
-- Oil on, stone not
STATE.enchants = { mh = { { 1800000, 0, 2 } }, oh = {} }; refresh()
r = ids()
assertEq(r["weapon:mh"], nil, "the oil is on")
assert(r["weapon:mh:2"], "the stone isn't")
-- Both on, each on its own clock
STATE.enchants = { mh = { { 1800000, 0, 2 }, { 60 * 1000, 0, 3 } }, oh = {} }; refresh()
r = ids()
assertEq(r["weapon:mh"], nil, "the oil has time")
assertEq(r["weapon:mh:2"] and r["weapon:mh:2"].text, "1m", "the stone's own time")
STATE.enchants = { mh = { { 3600000, 0, 3 }, { 60 * 1000, 0, 2 } }, oh = {} }; refresh()
r = ids()
assertEq(r["weapon:mh"] and r["weapon:mh"].text, "1m", "the oil's own time, not the stone's")
assertEq(r["weapon:mh:2"], nil, "the stone has time")
-- Two on but the game doesn't say which is the imbue: both count as there
STATE.enchants = { mh = { { 1800000, 0, 2 }, { 3600000, 0, 2 } }, oh = {} }; refresh()
r = ids()
assertEq(r["weapon:mh"], nil, "two on: the oil counts")
assertEq(r["weapon:mh:2"], nil, "two on: the stone counts")
-- A Firestone works the same; the best rank in your bags is used
STATE.bags = { { id = 1254, name = "Lesser Firestone", count = 1 }, { id = 13701, name = "Major Firestone", count = 1 },
    { id = 20749, name = "Brilliant Wizard Oil", count = 3 } }
STATE.enchants = { mh = {}, oh = {} }; refresh()
assertEq(ids()["weapon:mh:2"] and ids()["weapon:mh:2"].action.item, "Major Firestone", "the best Firestone")
-- Typed: a stone and an oil, either order
TO.char.weapon = { mh = "Major Firestone, Brilliant Wizard Oil" }; refresh()
assertEq(ids()["weapon:mh"] and ids()["weapon:mh"].action.item, "Major Firestone", "typed: the stone first")
assertEq(ids()["weapon:mh:2"] and ids()["weapon:mh:2"].action.item, "Brilliant Wizard Oil", "and the oil")
STATE.enchants = { mh = { { 3600000, 0, 3 } }, oh = {} }; refresh()
assertEq(ids()["weapon:mh"], nil, "typed stone on")
assert(ids()["weapon:mh:2"], "typed oil still missing")
-- Just an oil typed: the stone in your bags is added
TO.char.weapon = { mh = "Wizard Oil" }; STATE.enchants = { mh = {}, oh = {} }; refresh()
assertEq(ids()["weapon:mh:2"] and ids()["weapon:mh:2"].action.item, "Major Firestone", "oil typed: the stone too")
TO.char.weapon = {}
-- No stone in your bags: just the oil, and a stone that's on still isn't the oil
STATE.bags = { { id = 20749, name = "Brilliant Wizard Oil", count = 3 } }
STATE.enchants = { mh = {}, oh = {} }; refresh()
assert(ids()["weapon:mh"], "no stone carried: the oil")
assertEq(ids()["weapon:mh:2"], nil, "and no stone icon")
STATE.enchants = { mh = { { 3600000, 0, 3 } }, oh = {} }; refresh()
assert(ids()["weapon:mh"], "the stone on the weapon still isn't the oil")
-- The switch turns the stone off
STATE.bags = { { id = 13603, name = "Major Spellstone", count = 1 },
    { id = 20749, name = "Brilliant Wizard Oil", count = 3 } }
TO.char.checks["weapon:lockstone"] = false
STATE.enchants = { mh = {}, oh = {} }; refresh()
assertEq(ids()["weapon:mh:2"], nil, "stone switched off: no stone icon")
assert(ids()["weapon:mh"], "just the oil")
TO.char.checks["weapon:lockstone"] = nil; refresh()
-- /topoff check names both
SlashCmdList.TOPPEDOFFFOREVER("check")
assert(lastLog("Main hand: automatic — found Major Spellstone"), "/topoff check names the stone")
assert(lastLog("Main hand: automatic — found Brilliant Wizard Oil"), "and the oil")
-- Other classes: still one item, any enhancement counts
STATE.class = "MAGE"; STATE.enchants = { mh = { { 3600000, 0, 3 } }, oh = {} }; refresh()
assertEq(ids()["weapon:mh"], nil, "a Mage: whatever's on counts")
assertEq(ids()["weapon:mh:2"], nil, "one icon")
STATE.class = "WARLOCK"
-- None in your bags: the reminder makes one (the stone is used up when it goes on)
SPELLBOOK, FUTURE = {}, {}
LEARN("Create Firestone", "Create Spellstone"); fire("SPELLS_CHANGED")
do
local oil, shard = { id = 20749, name = "Brilliant Wizard Oil", count = 3 }, { id = 6265, name = "Soul Shard", count = 8 }
STATE.bags = { oil, shard }; TO.char.lockStone = nil
STATE.enchants = { mh = { { 1800000, 0, 2 } }, oh = {} }; refresh()
r = ids()["weapon:mh:2"]
assertEq(r and r.action.spell, "Create Spellstone", "no stone carried: the click makes one")
assertEq(r.noItem, nil, "a shard to make it with")
assert(r.detail:find("None in your bags", 1, true), "the tooltip says so")
STATE.bags = { oil }; refresh()
assertEq(ids()["weapon:mh:2"].noItem, "Soul Shard", "no shard: greyed out")
-- The kind you carried last
STATE.bags = { oil, shard, { id = 13701, name = "Major Firestone", count = 1 } }; refresh()
assertEq(ids()["weapon:mh:2"].action.item, "Major Firestone", "made: the click puts it on")
STATE.bags = { oil, shard }; refresh()
assertEq(ids()["weapon:mh:2"].action.spell, "Create Firestone", "used up: another of the same kind")
-- Typed: that kind, whatever you carried last
TO.char.weapon = { mh = "Spellstone, Wizard Oil" }; refresh()
assertEq(ids()["weapon:mh"].action.spell, "Create Spellstone", "typed: a Spellstone")
TO.char.weapon = {}
-- Running out, with none in your bags: still reminded, at its own warning time
STATE.enchants = { mh = { { 3600000, 0, 2 }, { 4 * 60 * 1000, 0, 3 } }, oh = {} }; refresh()
assertEq(ids()["weapon:mh:2"], nil, "4 minutes left, warned at 3")
TO.char.warn["weapon:lockstone"] = 5; refresh()
assertEq(ids()["weapon:mh:2"] and ids()["weapon:mh:2"].text, "4m", "its own Warn time")
assertEq(ids()["weapon:mh"], nil, "the oil keeps the main hand's")
TO.char.warn["weapon:lockstone"] = nil
-- Ranks with their own names; a stone in another language is known by its ID
SPELLBOOK = {}; LEARN("Create Firestone (Lesser)", "Create Firestone (Major)"); fire("SPELLS_CHANGED")
STATE.enchants = { mh = {}, oh = {} }; TO.char.lockStone = nil; refresh()
assertEq(ids()["weapon:mh:2"].action.spell, "Create Firestone (Major)", "the best rank")
STATE.bags = { oil, { id = 13701, name = "Erheblicher Feuerstein", count = 1 } }; refresh()
assertEq(ids()["weapon:mh:2"].action.item, "Erheblicher Feuerstein", "known by item ID")
TO.char.checks["weapon:lockstone"] = false; refresh()
assertEq(ids()["weapon:mh:2"], nil, "switched off: no icon")
TO.char.checks["weapon:lockstone"] = nil; TO.char.lockStone = nil
SPELLBOOK = {}; fire("SPELLS_CHANGED")
end
-- The switch is on the Buffs tab for Warlocks
if not (TO.config and TO.config:IsShown()) then TO:OpenConfig() end
TO:ShowOptionsTab("buffs")
assert(switch("Firestone or Spellstone too"), "Buffs tab: the stone switch")
assertEq(switch("Firestone or Spellstone too"):IsOn(), true, "on to start")
click(switch("Firestone or Spellstone too"))
assertEq(TO:IsEnabled("weapon:lockstone", true), false, "a click turns it off")
click(switch("Firestone or Spellstone too"))
TO.char.checks = {}; TO.char.weapon = {}; STATE.enchants = nil; STATE.enchant = {}
STATE.weaponTypes, STATE.bags = nil, {}; refresh()

step("hide when nothing is missing (issue #15)")
-- Food, water and your items shown only because they're stocked don't keep the frame up
do
local stocked = { id = "custom:x", label = "X", icon = 1, text = "5/3", stocked = true, action = { use = "item:1" } }
local low = { id = "custom:y", label = "Y", icon = 1, text = "1/3", action = { use = "item:2" } }
SlashCmdList.TOPPEDOFFFOREVER("lock")
assertEq(TO.db.hideWhenTopped, false, "off to start")
TO:Layout({ stocked }); TO:UpdateHeader()
assertEq(TO.shownCount, 1, "off: the stocked item shows")
TO.db.hideWhenTopped = true
TO:Layout({ stocked }); TO:UpdateHeader()
assertEq(TO.shownCount, 0, "on: nothing missing, nothing shown")
assertEq(TO.box.__shown, false, "and the frame is hidden")
TO:Layout({ stocked, low }); TO:UpdateHeader()
assertEq(TO.shownCount, 2, "something missing: everything comes back, stocked items too")
assertEq(TO.box.__shown, true, "and the frame")
local expiring = { id = "buff:x", label = "B", icon = 1, text = "1m", expires = 60, action = { spell = "B" } }
TO:Layout({ stocked, expiring }); TO:UpdateHeader()
assertEq(TO.shownCount, 2, "a buff running out brings it back")
-- Position unlocked (as it starts): the empty frame goes away too, except while the
-- options are open, so it can be placed
if TO.config and TO.config:IsShown() then TO.config:Hide() end
SlashCmdList.TOPPEDOFFFOREVER("unlock")
TO:Layout({ stocked })
assertEq(TO.box.__shown, false, "unlocked: no empty frame left behind")
TO:Layout({ low })
assertEq(TO.box.__shown, true, "unlocked with something missing: the frame")
TO:Layout({ stocked })
TO:OpenConfig()
assertEq(TO.box.__shown, true, "options open: the frame shows, to drag it")
TO.config:Hide(); TO.config.__scripts.OnHide(TO.config)
assertEq(TO.box.__shown, false, "options closed: hidden again")
TO.db.hideWhenTopped = false; TO:Layout({})
assertEq(TO.box.__shown, true, "option off: an unlocked frame always shows, as before")
SlashCmdList.TOPPEDOFFFOREVER("lock")
-- The switch is on the Display tab
TO.db.hideWhenTopped = false
if not (TO.config and TO.config:IsShown()) then TO:OpenConfig() end
TO:ShowOptionsTab("display")
assert(switch("Hide when nothing is missing"), "Display tab: the switch")
click(switch("Hide when nothing is missing"))
assertEq(TO.db.hideWhenTopped, true, "a click turns it on")
click(switch("Hide when nothing is missing"))
assertEq(TO.db.hideWhenTopped, false, "and off")
refresh()
end

-- In a function of its own: the main chunk is near Lua's 200-local limit
(function()
step("reagents follow the ranks you know, not your level")
STATE.class = "DRUID"; SPELLBOOK, FUTURE = {}, {}
LEARN("Mark of the Wild", "Gift of the Wild", "Rebirth"); fire("SPELLS_CHANGED")
TO.char.checks, TO.char.checksOutside, TO.char.auto, TO.char.mins = {}, {}, {}, {}
STATE.level = 60
-- Level 60 but only Gift of the Wild Rank 1 (Wild Berries) and Rebirth Rank 4 (Hornbeam)
STATE.rankIDs = { [21849] = true, [20484] = true, [20739] = true, [20742] = true, [20747] = true }
STATE.bags = { { id = 17021, name = "Wild Berries", count = 8 }, { id = 17026, name = "Wild Thornroot", count = 20 } }
TO:ScanBags()
local rg = {}
for _, r in ipairs(TO.CLASS_REAGENTS.DRUID) do rg[r.id] = r end
local items, buy = TO:ReagentItems(rg.gotw)
assertEq(buy, "Wild Berries", "Rank 1 only: buy Wild Berries, not Thornroot")
assertEq(#items, 1, "Rank 1 only: Thornroot doesn't count")
local _, seed = TO:ReagentItems(rg.seed)
assertEq(seed, "Hornbeam Seed", "Rebirth Rank 4: Hornbeam Seed at level 60")
local needs = {}
for _, n in ipairs(TO:RestockNeeds()) do needs[n.label] = n end
local g = needs["Gift of the Wild herbs"]
assert(g, "8 Wild Berries, want 10: short")
assertEq(g.names[1], "Wild Berries", "restock buys Wild Berries")
assertEq(g.need, 2, "2 short: the 20 Thornroot aren't counted")
assertEq(needs["Rebirth seed"].names[1], "Hornbeam Seed", "restock buys Hornbeam Seed")
local list = {}
TO:CheckReagents(list)
local rem
for _, r in ipairs(list) do if r.id == "reagent:gotw" then rem = r end end
assert(rem and rem.text == "8/10", "reminder counts only Wild Berries: 8/10")
-- The group buff: a click casts Rank 1, so it needs Wild Berries
local motw
for _, b in ipairs(TO.CLASS_BUFFS.DRUID) do if b.id == "motw" then motw = b end end
TO.char.groupBuffs = true
assertEq(TO:GroupSpell(motw), "Gift of the Wild", "berries in bags: Gift of the Wild offered")
STATE.bags = { { id = 17026, name = "Wild Thornroot", count = 20 } }; TO:ScanBags()
assertEq(TO:GroupSpell(motw), nil, "Rank 1 with only Thornroot: no Gift of the Wild")
-- Rank 2 learned: Thornroot is bought, and both herbs count (Rank 1 still casts)
STATE.rankIDs[21850] = true
STATE.bags = { { id = 17021, name = "Wild Berries", count = 4 }, { id = 17026, name = "Wild Thornroot", count = 4 } }
TO:ScanBags()
items, buy = TO:ReagentItems(rg.gotw)
assertEq(buy, "Wild Thornroot", "Rank 2: buy Thornroot")
assertEq(TO:BagCount(items), 8, "Rank 2: both herbs count")
STATE.bags = { { id = 17021, name = "Wild Berries", count = 4 } }; TO:ScanBags()
assertEq(TO:GroupSpell(motw), nil, "Rank 2 with only berries: a click would fail, not offered")
-- Priests: Prayer of Shadow Protection (level 56) takes Sacred Candles
STATE.class = "PRIEST"; SPELLBOOK = {}
LEARN("Prayer of Fortitude", "Prayer of Shadow Protection"); fire("SPELLS_CHANGED")
STATE.level = 57; STATE.rankIDs = { [21562] = true, [27683] = true }
local candle = TO.CLASS_REAGENTS.PRIEST[1]
items, buy = TO:ReagentItems(candle)
assertEq(buy, "Sacred Candle", "level 57 with Prayer of Shadow Protection: Sacred Candles")
assertEq(#items, 2, "and both candles count")
-- The game won't say which rank: every rank counts, and you buy by level, as before
STATE.rankIDs = nil; STATE.level = 50
items, buy = TO:ReagentItems(candle)
assertEq(buy, "Holy Candle", "unknown ranks: by level")
assertEq(#items, 2, "unknown ranks: both count")
TO.char.groupBuffs = false; STATE.bags = {}; refresh()
end)()

print("ALL TESTS PASSED")
