-- ToppedOff Forever
-- Reminds you when a buff, weapon enhancement, reagent, ammo or durability runs low
-- in World of Warcraft: Forever (interface 16001). Each reminder is an icon; clicking a
-- buff or weapon icon casts or uses the fix. Nothing ever happens without your click.

local ADDON, ns = ...
local TO = {}
ns.TO = TO
_G.ToppedOffForever = TO

-- The look is the shared one (Theme.lua, loaded first). These are the colours
-- the icons use; the last two are ToppedOff's own.
local T = ns.Theme
TO.COLORS = {
    gold      = { T.C.gold[1], T.C.gold[2], T.C.gold[3] },            -- names and titles
    border    = { T.C.btnEdge[1], T.C.btnEdge[2], T.C.btnEdge[3] },   -- around an icon
    expiring  = { 1.00, 0.55, 0.00 },   -- #ff8c00 buff running out
    urgent    = { 1.00, 0.13, 0.13 },   -- #ff2121 buff almost gone
}
local function Print(msg) print(T.CHAT_PREFIX .. ": " .. msg) end
TO.Print = Print

-- Forever hands some values to addons as "secret". Comparing, doing math on or
-- truth-testing them errors, so every API result is checked before use.
local function IsSecret(v)
    return issecretvalue ~= nil and issecretvalue(v)
end

-- A plain number, or nil if the value is missing, secret or not a number.
local function Num(v)
    if IsSecret(v) or type(v) ~= "number" then return nil end
    return v
end

-- A plain string, or nil if the value is missing, secret or not a string.
local function Str(v)
    if IsSecret(v) or type(v) ~= "string" then return nil end
    return v
end

-- A value the game let us read, or nil when it's hidden (secret)
local function Plain(v)
    if IsSecret(v) then return nil end
    return v
end
TO.IsSecretValue, TO.Num, TO.Str = IsSecret, Num, Str   -- for Vendor.lua and Bank.lua

---------------------------------------------------------------------------
-- What gets checked
---------------------------------------------------------------------------
-- Buffs you can put on yourself. `cast` is in order of preference (the first one you
-- know is cast, unless you pick another in the options). Any aura in `auras` counts
-- as having the buff, so a raid version or another player's buff is fine too.
-- `off = true` means the check starts turned off.
-- Spell names are Classic-era; verify in-game with /topoff check.
TO.CLASS_BUFFS = {
    MAGE = {
        { id = "intellect", label = "Arcane Intellect", cast = { "Arcane Intellect" },
          auras = { "Arcane Intellect", "Arcane Brilliance" }, party = true, skip = { WARRIOR = true, ROGUE = true },
          group = { spell = "Arcane Brilliance", items = { "Arcane Powder" } } },
        { id = "armor", label = "Armor", cast = { "Ice Armor", "Frost Armor", "Mage Armor" } },
    },
    PRIEST = {
        { id = "fortitude", label = "Power Word: Fortitude", cast = { "Power Word: Fortitude" },
          auras = { "Power Word: Fortitude", "Prayer of Fortitude" }, party = true,
          group = { spell = "Prayer of Fortitude", items = { "Sacred Candle", "Holy Candle" } } },
        { id = "innerfire", label = "Inner Fire", cast = { "Inner Fire" } },
        { id = "spirit", label = "Divine Spirit", cast = { "Divine Spirit" },
          auras = { "Divine Spirit", "Prayer of Spirit" }, party = true, skip = { WARRIOR = true, ROGUE = true },
          group = { spell = "Prayer of Spirit", items = { "Sacred Candle", "Holy Candle" } } },
        { id = "shadowprot", label = "Shadow Protection", cast = { "Shadow Protection" },
          auras = { "Shadow Protection", "Prayer of Shadow Protection" }, off = true, party = true,
          group = { spell = "Prayer of Shadow Protection", items = { "Sacred Candle", "Holy Candle" } } },
        -- Racial Priest buffs: only listed for Priests who have them
        { id = "shadowguard", label = "Shadowguard", cast = { "Shadowguard" }, racial = true },
        { id = "touchweak", label = "Touch of Weakness", cast = { "Touch of Weakness" }, racial = true },
        { id = "fearward", label = "Fear Ward", cast = { "Fear Ward" }, racial = true, off = true },
    },
    DRUID = {
        { id = "motw", label = "Mark of the Wild", cast = { "Mark of the Wild" },
          auras = { "Mark of the Wild", "Gift of the Wild" }, party = true,
          group = { spell = "Gift of the Wild", items = { "Wild Thornroot", "Wild Berries" } } },
        -- tankOnly: the setting that limits it to tanks (you, and party members with the Tank role)
        { id = "thorns", label = "Thorns", cast = { "Thorns" }, party = true, tankOnly = "thornsTankOnly" },
        { id = "omen", label = "Omen of Clarity", cast = { "Omen of Clarity" } },
    },
    WARLOCK = {
        { id = "armor", label = "Demon Armor", cast = { "Demon Armor", "Demon Skin" } },
    },
    PALADIN = {
        { id = "blessing", label = "Blessing", cast = { "Blessing of Might", "Blessing of Wisdom",
          "Blessing of Kings", "Blessing of Sanctuary", "Blessing of Light", "Blessing of Salvation" },
          auras = { "Blessing of Might", "Blessing of Wisdom", "Blessing of Kings", "Blessing of Sanctuary",
          "Blessing of Light", "Blessing of Salvation", "Greater Blessing of Might", "Greater Blessing of Wisdom",
          "Greater Blessing of Kings", "Greater Blessing of Sanctuary", "Greater Blessing of Light",
          "Greater Blessing of Salvation" } },
        { id = "aura", label = "Aura", cast = { "Devotion Aura", "Retribution Aura", "Concentration Aura",
          "Sanctity Aura", "Shadow Resistance Aura", "Frost Resistance Aura", "Fire Resistance Aura" },
          -- Until you pick one, the aura for your role (see PlayerSpecRole)
          byRole = { tank = "Devotion Aura", healer = "Concentration Aura", melee = "Retribution Aura" } },
        { id = "rfury", label = "Righteous Fury", cast = { "Righteous Fury" }, off = true },
    },
    HUNTER = {
        { id = "aspect", label = "Aspect", cast = { "Aspect of the Hawk", "Aspect of the Monkey",
          "Aspect of the Cheetah", "Aspect of the Pack", "Aspect of the Wild", "Aspect of the Beast" } },
        { id = "trueshot", label = "Trueshot Aura", cast = { "Trueshot Aura" } },
    },
    WARRIOR = {
        { id = "shout", label = "Battle Shout", cast = { "Battle Shout" }, off = true },
    },
    SHAMAN = {
        { id = "shield", label = "Lightning Shield", cast = { "Lightning Shield" } },
    },
    ROGUE = {},
}

-- Weapon enhancements. "spell" = cast a weapon buff (Shaman); "item" = use an item from
-- your bags on the weapon (poisons, oils, sharpening stones). An item name matches any
-- bag item containing it, so "Instant Poison" finds "Instant Poison IV".
TO.WEAPON_DEFAULTS = {
    SHAMAN = { kind = "spell", cast = { "Windfury Weapon", "Flametongue Weapon", "Frostbrand Weapon", "Rockbiter Weapon" } },
    ROGUE = { kind = "item", mh = "Instant Poison", oh = "Instant Poison" },
}

-- With no item set for a hand, any of these in your bags is used (the best rank: highest
-- item ID). Sharpening stones only go on sharp weapons and weightstones on blunt ones
-- (by the weapon's subclass); oils on any; poisons for Rogues only.
TO.WEAPON_ITEMS = {
    { text = "sharpening stone", fits = "sharp" },
    { text = "weightstone", fits = "blunt" },
    { text = "wizard oil", oil = true }, { text = "mana oil", oil = true },
    { text = "shadow oil", oil = true }, { text = "frost oil", oil = true },
    { text = "poison", rogue = true },
}
-- Warlock Firestone and Spellstone: on Forever they're weapon imbues that go on the main
-- hand alongside an oil (or a stone), so a Warlock tracks the two apart.
TO.WARLOCK_STONES = { "firestone", "spellstone" }
-- The same by item ID, for other game languages
TO.WARLOCK_STONE_IDS = { [1254] = "firestone", [13699] = "firestone", [13700] = "firestone", [13701] = "firestone",
    [5522] = "spellstone", [13602] = "spellstone", [13603] = "spellstone" }
-- The spells that make them, best first (each rank is named apart in some clients, and
-- shares one name in others)
TO.WARLOCK_STONE_SPELLS = {
    firestone = { "Create Firestone (Major)", "Create Firestone (Greater)", "Create Firestone",
        "Create Firestone (Lesser)" },
    spellstone = { "Create Spellstone (Major)", "Create Spellstone (Greater)", "Create Spellstone" },
}
-- Weapon subclasses: axes, polearms, swords, daggers are sharp; maces and staves blunt;
-- fist weapons take either
local SHARP = { [0] = true, [1] = true, [6] = true, [7] = true, [8] = true, [15] = true, [13] = true }
local BLUNT = { [4] = true, [5] = true, [10] = true, [13] = true }
-- Casters and healers reach for an oil first, melee and tanks for a stone (or poison).
-- By your role (PlayerSpecRole) where it's known, else by class.
TO.OIL_FIRST = { MAGE = true, PRIEST = true, WARLOCK = true, DRUID = true, PALADIN = true }
TO.OIL_FIRST_ROLES = { caster = true, healer = true, melee = false, tank = false }

-- Reagents and class items. Checked only if you know one of the `requires` spells.
-- Any item in `items` counts toward the total (e.g. both candle ranks). `max`: also
-- warn when you carry more than this (your own Max, 0 for none, is saved as "<id>:max").
TO.CLASS_REAGENTS = {
    WARLOCK = {
        { id = "shard", label = "Soul Shard", items = { "Soul Shard" }, min = 5, max = 30, requires = { "Drain Soul" } },
    },
    MAGE = {
        { id = "teleport", label = "Rune of Teleportation", items = { "Rune of Teleportation" }, min = 2,
          requires = { "Teleport: Stormwind", "Teleport: Ironforge", "Teleport: Darnassus",
          "Teleport: Orgrimmar", "Teleport: Undercity", "Teleport: Thunder Bluff" } },
        { id = "portal", label = "Rune of Portals", items = { "Rune of Portals" }, min = 2,
          requires = { "Portal: Stormwind", "Portal: Ironforge", "Portal: Darnassus",
          "Portal: Orgrimmar", "Portal: Undercity", "Portal: Thunder Bluff" } },
        { id = "powder", label = "Arcane Powder", items = { "Arcane Powder" }, min = 10, requires = { "Arcane Brilliance" } },
        { id = "feather", label = "Light Feather", items = { "Light Feather" }, min = 5, requires = { "Slow Fall" } },
    },
    PRIEST = {
        { id = "candle", label = "Candles", items = { "Sacred Candle", "Holy Candle" }, min = 10,
          buy = { { "Holy Candle", 48 }, { "Sacred Candle", 60 } },
          requires = { "Prayer of Fortitude", "Prayer of Spirit", "Prayer of Shadow Protection" } },
        { id = "feather", label = "Light Feather", items = { "Light Feather" }, min = 5, requires = { "Levitate" } },
    },
    DRUID = {
        { id = "gotw", label = "Gift of the Wild herbs", items = { "Wild Thornroot", "Wild Berries" }, min = 10,
          buy = { { "Wild Berries", 50 }, { "Wild Thornroot", 60 } },
          requires = { "Gift of the Wild" } },
        { id = "seed", label = "Rebirth seed", items = { "Ironwood Seed", "Hornbeam Seed", "Ashwood Seed",
          "Stranglethorn Seed", "Maple Seed" }, min = 2, requires = { "Rebirth" },
          buy = { { "Maple Seed", 20 }, { "Stranglethorn Seed", 30 }, { "Ashwood Seed", 40 },
          { "Hornbeam Seed", 50 }, { "Ironwood Seed", 60 } } },
    },
    PALADIN = {
        { id = "kings", label = "Symbol of Kings", items = { "Symbol of Kings" }, min = 20,
          requires = { "Greater Blessing of Might", "Greater Blessing of Wisdom", "Greater Blessing of Kings",
          "Greater Blessing of Sanctuary", "Greater Blessing of Light", "Greater Blessing of Salvation" } },
        { id = "divinity", label = "Symbol of Divinity", items = { "Symbol of Divinity" }, min = 1,
          requires = { "Divine Intervention" } },
    },
    SHAMAN = {
        { id = "ankh", label = "Ankh", items = { "Ankh" }, min = 1, requires = { "Reincarnation" } },
        { id = "earth", label = "Earth Totem", items = { "Earth Totem" }, min = 1,
          requires = { "Stoneskin Totem", "Earthbind Totem", "Strength of Earth Totem" } },
        { id = "fire", label = "Fire Totem", items = { "Fire Totem" }, min = 1,
          requires = { "Searing Totem", "Fire Nova Totem", "Magma Totem" } },
        { id = "water", label = "Water Totem", items = { "Water Totem" }, min = 1,
          requires = { "Healing Stream Totem", "Mana Spring Totem", "Poison Cleansing Totem" } },
        { id = "air", label = "Air Totem", items = { "Air Totem" }, min = 1,
          requires = { "Grace of Air Totem", "Windfury Totem", "Grounding Totem" } },
    },
    ROGUE = {
        { id = "flash", label = "Flash Powder", items = { "Flash Powder" }, min = 5, requires = { "Vanish" } },
        { id = "blinding", label = "Blinding Powder", items = { "Blinding Powder" }, min = 5, requires = { "Blind" } },
    },
}

-- Spells whose ranks take different reagents: { spell ID, reagent, level } per rank,
-- lowest first. A rank you haven't learned (say Gift of the Wild Rank 2 at level 60,
-- before the trainer) needs nothing from your bags, so only the ranks you know count.
TO.RANK_REAGENTS = {
    { spell = "Gift of the Wild", ranks = { { 21849, "Wild Berries", 50 }, { 21850, "Wild Thornroot", 60 } } },
    { spell = "Rebirth", ranks = { { 20484, "Maple Seed", 20 }, { 20739, "Stranglethorn Seed", 30 },
        { 20742, "Ashwood Seed", 40 }, { 20747, "Hornbeam Seed", 50 }, { 20748, "Ironwood Seed", 60 } } },
    { spell = "Prayer of Fortitude", ranks = { { 21562, "Holy Candle", 48 }, { 21564, "Sacred Candle", 60 } } },
    { spell = "Prayer of Spirit", ranks = { { 27681, "Sacred Candle", 60 } } },
    { spell = "Prayer of Shadow Protection", ranks = { { 27683, "Sacred Candle", 56 } } },
}

-- Ammo is checked for these classes by default (only when ammo is equipped).
TO.AMMO_CLASSES = { HUNTER = true }
TO.AMMO_DEFAULT_MIN = 200

TO.ICONS = {
    durability = "Interface\\Icons\\Trade_BlackSmithing",
    ammo = "Interface\\Icons\\INV_Ammo_Arrow_02",
    unknown = "Interface\\Icons\\INV_Misc_QuestionMark",
    wellFed = "Interface\\Icons\\Spell_Misc_Food",
    bags = "Interface\\Icons\\INV_Misc_Bag_08",
    pet = "Interface\\Icons\\Ability_Hunter_BeastCall",
    happy = "Interface\\Icons\\Ability_Hunter_BeastTraining",
    soulstone = "Interface\\Icons\\Spell_Shadow_SoulGem",
    addon = "Interface\\AddOns\\ToppedOffForever\\Media\\Icon",   -- the ToppedOff logo
}
-- Logo as inline chat/tooltip text
TO.LOGO_TEXT = "|T" .. TO.ICONS.addon .. ":0|t"

---------------------------------------------------------------------------
-- Saved variables
---------------------------------------------------------------------------
local DEFAULTS = {            -- account-wide: display
    shown = true,
    iconSize = 40,
    showHeader = true,
    hideInCombat = true,
    hideWhenTopped = false,   -- hide everything (stocked food, water and items too) when nothing is missing
    combatBar = true,         -- while hidden in combat, keep potions, Healthstone and bandage on screen
    onlyInInstance = false,
    warnMinutes = 3,
    durabilityPct = 25,
    iconsPerRow = 8,
    iconAlign = "left",       -- "left", "center" or "right": where each row of icons sits in the frame
    readyCheck = true,
    instanceReminder = true,
    sound = false,
    minimap = true,
    minimapAngle = 200,
}

local CHAR_DEFAULTS = {       -- per character: what to check, and where the reminders sit
    locked = false,
    point = { "CENTER", "CENTER", 0, -150 },
    checks = {},              -- check id -> true/false (missing = class default)
    prefs = {},               -- buff id -> preferred spell name
    mins = {},                -- reagent/ammo id -> minimum count
    weapon = {},              -- mh / oh -> item name, spell -> preferred weapon spell
    custom = {},              -- { name = "Conjured Crystal Water", min = 20 }
    customAlways = true,      -- show food, water and your items even when stocked (a quick-use bar)
    autoMins = {},            -- auto slot -> your Min (kept when the tracked item changes)
    auto = {},                -- auto-tracked best items: slot -> { name, id, score, min }
    statFocus = nil,          -- stat food override ("str", "agi", ...); nil = class default
    wellFedWhere = "instance", -- where the Well Fed reminder shows (TO.WHERE_CHOICES)
    elixirs = {},             -- tracked elixirs/flasks: { name = , auras = { ... } }
    elixirWhere = "instance",
    soulstoneWhere = "instance",
    petFood = "",             -- Hunter pet food item name ("" = not set)
    blessings = {},           -- Paladin: class -> "Kings" / "Might" / "Wisdom" / ... / "none"
    splitProfiles = false,    -- separate on/off checks outside dungeons and raids
    checksOutside = {},       -- check id -> on/off outside instances (missing = same as inside)
    wholeRaid = false,        -- party buffs, blessings and Soulstone look at the whole raid
    partyExpiring = true,     -- party buffs and blessings also show when running out on someone
    groupBuffs = true,        -- cast the group version (Prayer of Fortitude...) when enough need it
    thornsTankOnly = false,   -- Druid: Thorns only on tanks (you when you're the tank, Tank-role party members)
    restockAtVendor = true,   -- restock list at vendors
    bankRestock = true,       -- list of what to take from the bank, beside the bank window
    repairAtVendor = true,    -- repair button at vendors
    warn = {},                -- check id -> minutes before it runs out to warn (missing = Display tab's)
    glowLow = true,           -- light up food and water when your health or mana is low
    bankItems = {},           -- what was in your bank when you last had it open: lowercase name -> count
    whisperOffer = false,     -- Ctrl + click a party buff or blessing: whisper the ones who need it
    offerMessage = "",        -- that whisper ("" = TO.OFFER_MESSAGE); {buff} is the buff's name
    askBuffs = false,         -- an icon for buffs you're missing that someone in your group can cast
    askMessage = "",          -- its whisper ("" = TO.ASK_MESSAGE)
}

-- Fills in missing settings. A saved value of the wrong type (a damaged or
-- hand-edited settings file) is replaced by its default.
local function FillDefaults(dst, src)
    for k, v in pairs(src) do
        if type(dst[k]) ~= type(v) then
            dst[k] = type(v) == "table" and {} or v
        end
        if type(v) == "table" then FillDefaults(dst[k], v) end
    end
end

-- Removes list entries that aren't what the code expects (same reason)
local function KeepValid(list, valid)
    for i = #list, 1, -1 do
        if type(list[i]) ~= "table" or not valid(list[i]) then table.remove(list, i) end
    end
end

function TO:PlayerClass()
    local _, class = UnitClass("player")
    return Str(class) or "UNKNOWN"
end

-- Checks are on/off per character. With "separate checks outside dungeons" on,
-- a second set applies outside instances; anything not set there follows the
-- dungeon set. `outside` = true/false picks a set; nil = the one in use right now.
function TO:UsingOutsideChecks()
    return self.char.splitProfiles and not self:InInstance()
end

function TO:IsEnabled(id, default, outside)
    if outside == nil then outside = self:UsingOutsideChecks() end
    local v
    if outside then v = self.char.checksOutside[id] end
    if v == nil then v = self.char.checks[id] end
    if v == nil then return default ~= false end
    return v
end

-- A setting that's back to what it would be anyway is cleared, not saved: the class
-- default for the dungeon set, the dungeon setting for the outside set.
-- Seconds before a buff runs out that its reminder shows (and the border turns orange):
-- the time set for that check on the Buffs tab, else the Display tab's for every buff
function TO:WarnSecs(id)
    local m = id and Num(self.char.warn[id])
    return (m or self.db.warnMinutes) * 60
end

function TO:SetEnabled(id, on, outside, default)
    on = on and true or false
    local t, usual = self.char.checks, default ~= false
    if outside then t, usual = self.char.checksOutside, self:IsEnabled(id, default, false) end
    if on == usual then t[id] = nil else t[id] = on end
    self:RequestUpdate()
end

---------------------------------------------------------------------------
-- Combat-safe queue: secure buttons can't be changed in combat. Work queued
-- under the same key replaces the earlier request, so it runs once when the
-- fight ends.
---------------------------------------------------------------------------
function TO:RunOutOfCombat(key, fn)
    if not InCombatLockdown() then
        fn()
        return true
    end
    self.pending = self.pending or { keys = {}, fns = {} }
    local p = self.pending
    if not p.fns[key] then p.keys[#p.keys + 1] = key end
    p.fns[key] = fn
    return false
end

function TO:FlushPending()
    local p = self.pending
    if not p then return end
    self.pending = nil
    for _, key in ipairs(p.keys) do p.fns[key]() end
end

---------------------------------------------------------------------------
-- Reading the game
---------------------------------------------------------------------------
-- Names of every spell you've learned (lowercase). Ranks share a name, so this
-- works no matter which rank you have.
function TO:ScanSpellbook()
    local known = {}
    local passive, castable = {}, {}
    local sb = C_SpellBook
    if sb and sb.GetNumSpellBookSkillLines and sb.GetSpellBookSkillLineInfo and sb.GetSpellBookItemInfo then
        local bank = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player
        local future = Enum and Enum.SpellBookItemType and Enum.SpellBookItemType.FutureSpell
        local lines = Num(sb.GetNumSpellBookSkillLines()) or 0
        for i = 1, lines do
            local line = sb.GetSpellBookSkillLineInfo(i)
            if type(line) == "table" then
                local offset = Num(line.itemIndexOffset) or 0
                local count = Num(line.numSpellBookItems) or 0
                for j = offset + 1, offset + count do
                    local info = sb.GetSpellBookItemInfo(j, bank)
                    if type(info) == "table" then
                        local name = Str(info.name)
                        local isFuture = future ~= nil and info.itemType == future
                        if name and not isFuture then
                            local key = name:lower()
                            known[key] = true
                            -- A passive spell is always on: there's nothing to cast or keep up
                            local isPassive = info.isPassive
                            if not IsSecret(isPassive) and isPassive == true then
                                passive[key] = true
                            else
                                castable[key] = true
                            end
                        end
                    end
                end
            end
        end
    end
    for key in pairs(castable) do passive[key] = nil end   -- ranks share a name
    self.known = known
    self.passive = passive
end

-- True for a spell you have that's passive (always on, nothing to cast). On
-- Forever some classic buffs are: Omen of Clarity, for one.
function TO:IsPassive(name)
    if not name or name == "" then return false end
    return self.passive ~= nil and self.passive[name:lower()] == true
end

-- True if every spell in the list that you have is passive (and you have one)
function TO:AllPassive(list)
    local any = false
    for _, name in ipairs(list or {}) do
        if self:Knows(name) then
            if not self:IsPassive(name) then return false end
            any = true
        end
    end
    return any
end

function TO:Knows(name)
    if not name or name == "" then return false end
    if self.known and self.known[name:lower()] then return true end
    -- Fallback for spells the spellbook scan missed
    if C_Spell and C_Spell.GetSpellInfo and C_SpellBook and C_SpellBook.IsSpellKnown then
        local info = C_Spell.GetSpellInfo(name)
        local id = type(info) == "table" and Num(info.spellID)
        if id then
            local bank = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player
            local ok, known = pcall(C_SpellBook.IsSpellKnown, id, bank)
            if ok and not IsSecret(known) and known then return true end
        end
    end
    return false
end

-- True when you've learned this exact spell ID (one rank), nil if the game won't say
local function KnowsID(id)
    if not (C_SpellBook and C_SpellBook.IsSpellKnown) then return nil end
    local bank = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player
    local ok, known = pcall(C_SpellBook.IsSpellKnown, id, bank)
    if not ok or IsSecret(known) then return nil end
    return known == true
end

-- The reagents the ranks you know of these spells use: (list, the best rank's reagent,
-- the best rank's level). nil when none of them has ranks we know of (or the game won't say).
function TO:KnownRankReagents(spells)
    local list, seen, best, bestLevel = {}, {}, nil, -1
    for _, spell in ipairs(spells or {}) do
        local ranks
        for _, e in ipairs(self.RANK_REAGENTS) do if e.spell == spell then ranks = e.ranks end end
        if ranks and self:Knows(spell) then
            for _, r in ipairs(ranks) do
                if KnowsID(r[1]) then
                    if not seen[r[2]] then seen[r[2]] = true; list[#list + 1] = r[2] end
                    if r[3] > bestLevel then best, bestLevel = r[2], r[3] end
                end
            end
        end
    end
    if not best then return nil end
    return list, best, bestLevel
end

-- A class reagent's items that you can use (by the ranks you know), and the one to buy.
-- If the game won't say which ranks you know: every rank counts, and you buy by level.
function TO:ReagentItems(rg)
    local list, best = self:KnownRankReagents(rg.requires)
    if list then
        local use = {}
        for _, n in ipairs(rg.items) do
            for _, k in ipairs(list) do if k == n then use[#use + 1] = n end end
        end
        return use, best
    end
    local pick = rg.items[1]
    if rg.buy then
        local level = Num(UnitLevel("player")) or 60
        pick = nil
        for _, b in ipairs(rg.buy) do if level >= b[2] then pick = b[1] end end
        pick = pick or rg.buy[1][1]
    end
    return rg.items, pick
end

function TO:FirstKnown(list)
    for _, name in ipairs(list or {}) do
        if self:Knows(name) then return name end
    end
    return nil
end

-- The spells in the list that you can cast (learned, and not passive)
function TO:KnownOptions(list)
    local out = {}
    for _, name in ipairs(list or {}) do
        if self:Knows(name) and not self:IsPassive(name) then out[#out + 1] = name end
    end
    return out
end

-- One aura, or false when the game hides auras right now. Forever throws an error
-- (instead of returning a hidden value) when an addon asks while they're hidden.
local function AuraAt(unit, i)
    local ok, a = pcall(C_UnitAuras.GetAuraDataByIndex, unit, i, "HELPFUL")
    if not ok then return false end
    return a
end

-- Seconds left on an aura (0 = doesn't expire)
local function TimeLeft(expires, now)
    expires = Num(expires)
    if expires and expires > 0 then return math.max(0, expires - now) end
    return 0
end

-- Buffs on a party or raid member: lowercase name -> seconds left. nil if any of
-- it is hidden (then there's no telling what they're missing). Looked up once
-- per round of checks, however many checks ask.
function TO:UnitBuffs(unit)
    local cache = self.unitBuffs
    if cache and cache[unit] ~= nil then return cache[unit] or nil end
    local buffs = {}
    local now = GetTime()
    for i = 1, 40 do
        local a = AuraAt(unit, i)
        if not IsSecret(a) and a == nil then break end
        if IsSecret(a) or a == false or type(a) ~= "table" or IsSecret(a.name) then
            buffs = false   -- hidden: can't tell
            break
        end
        local name = Str(a.name)
        if name then buffs[name:lower()] = TimeLeft(a.expirationTime, now) end
    end
    if cache then cache[unit] = buffs end
    return buffs or nil
end

-- Your own buffs (self.buffs), and how many times each is stacked where the game says
-- (self.buffStacks). While the game hides them, the last lists are kept.
function TO:ScanBuffs()
    local buffs, stacks = {}, {}
    local now = GetTime()
    for i = 1, 40 do
        local a = AuraAt("player", i)
        if IsSecret(a) then break end   -- checked first: a hidden value can't be compared
        if a == false then return end
        if type(a) ~= "table" then break end
        local name = Str(a.name)
        if name then
            buffs[name:lower()] = TimeLeft(a.expirationTime, now)
            stacks[name:lower()] = Num(a.applications)
        end
    end
    self.buffs, self.buffStacks = buffs, stacks
end

local function ContainerSlots(bag)
    return Num(C_Container.GetContainerNumSlots(bag)) or 0
end

local function ContainerItem(bag, slot)
    local info = C_Container.GetContainerItemInfo(bag, slot)
    if type(info) ~= "table" then return nil end
    return Num(info.itemID), Num(info.stackCount) or 1, info.iconFileID
end

local function ItemName(id)
    return Str(C_Item.GetItemNameByID(id))
end

-- Mage- and Warlock-made items (can't be bought): conjured food and water,
-- mana gems and Healthstones. They have their own checks.
local function IsManaGem(n)   -- n: lowercase item name
    for _, g in ipairs(TO.MANA_GEMS) do
        if g.item:lower() == n then return true end
    end
    return false
end
local function IsConjured(name)
    local n = name:lower()
    return n:find("^conjured ") ~= nil or IsManaGem(n) or n:find("healthstone", 1, true) ~= nil
end

local function ItemIcon(id)
    return C_Item.GetItemIconByID(id)
end

-- Everything in your bags: bag[lowercase name] = { name, id, count, icon }
function TO:ScanBags()
    local bag = {}
    -- Your backpack, your four bags and the extra bag slot after them (Forever's client
    -- has one, Enum.BagIndex.ReagentBag; a Soul Bag can sit there)
    local last = NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4
    for b = 0, last do
        for s = 1, ContainerSlots(b) do
            local id, count, icon = ContainerItem(b, s)
            if id then
                local name = ItemName(id)
                if not name then
                    -- Not loaded yet (right after login): ask for it, and look again when it arrives
                    TO.pendingItems[id] = true
                    if C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
                else
                    local key = name:lower()
                    local e = bag[key]
                    if not e then
                        e = { name = name, id = id, count = 0, icon = icon or ItemIcon(id) }
                        bag[key] = e
                    end
                    e.count = e.count + count
                end
            end
        end
    end
    self.bag = bag
end

function TO:BagCount(names)
    local total, icon = 0, nil
    for _, n in ipairs(names) do
        local e = self.bag[n:lower()]
        if e then
            total = total + e.count
            icon = icon or e.icon
        end
    end
    return total, icon
end

-- The bag item whose name contains `text`. Higher item IDs are usually higher ranks,
-- so "Instant Poison" picks your best Instant Poison.
function TO:FindBagItem(text)
    if not text or text == "" then return nil end
    local needle = text:lower()
    local best
    for key, e in pairs(self.bag) do
        if key:find(needle, 1, true) and (not best or e.id > best.id) then best = e end
    end
    return best
end

local function SpellIcon(name)
    local info = C_Spell.GetSpellInfo(name)
    if type(info) == "table" and info.iconID then return info.iconID end
    return TO.ICONS.unknown
end

-- True when you haven't the mana for a spell right now. Asked of the spell by name, so
-- it's the rank a click casts (your best), and the game's own cost for it. Your mana
-- itself is hidden from addons on Forever; whether a spell can be afforded isn't.
local function NoMana(spell)
    if not (spell and C_Spell and C_Spell.IsSpellUsable) then return false end
    local ok, _, short = pcall(C_Spell.IsSpellUsable, spell)
    return ok and Plain(short) == true
end
TO.NoMana = NoMana

-- A spell's mana cost (nil if the game won't say, or it costs none)
local function ManaCost(spell)
    if not (C_Spell and C_Spell.GetSpellPowerCost) then return nil end
    local ok, costs = pcall(C_Spell.GetSpellPowerCost, spell)
    if not ok or type(costs) ~= "table" then return nil end
    for _, c in ipairs(costs) do
        if type(c) == "table" and (Num(c.type) == 0 or Str(c.name) == "MANA") then
            local n = Num(c.cost) or Num(c.minCost)
            if n and n > 0 then return n end
        end
    end
    return nil
end

-- Greys a reminder out, and says so, when you can't afford its spell yet
function TO:MarkMana(r, spell)
    if not NoMana(spell) then return false end
    r.noMana = true
    local cost = ManaCost(spell)
    r.detail = (r.detail and (r.detail .. "\n") or "") .. "Not enough mana for " .. spell
        .. (cost and (" (it costs " .. cost .. ")") or "")
    return true
end

local WEAPON_LOCS = { INVTYPE_WEAPON = true, INVTYPE_2HWEAPON = true, INVTYPE_WEAPONMAINHAND = true,
    INVTYPE_WEAPONOFFHAND = true }

local function HasWeapon(slot)
    local id = Num(GetInventoryItemID("player", slot))
    if not id then return false end
    if slot == 16 then return true end
    local _, _, _, equipLoc = C_Item.GetItemInfoInstant(id)
    return Str(equipLoc) ~= nil and WEAPON_LOCS[equipLoc] == true
end

-- The weapon enhancement in your bags for the weapon in a slot (16 main hand, 17 off
-- hand), when you haven't set one yourself. nil when there's none. only = "poison": just
-- poisons; "other": just stones and oils (a Rogue tracks the two apart).
function TO:AutoWeaponItem(slot, only)
    local weapon = Num(GetInventoryItemID("player", slot))
    if not weapon then return nil end
    local sub = Num(select(7, C_Item.GetItemInfoInstant(weapon)))
    local rogue = self:CanUsePoisons()
    local best, bestOil
    for key, e in pairs(self.bag or {}) do
        for _, w in ipairs(self.WEAPON_ITEMS) do
            if key:find(w.text, 1, true) then
                local ok = (w.fits == "sharp" and (sub == nil or SHARP[sub]))
                    or (w.fits == "blunt" and (sub == nil or BLUNT[sub]))
                    or w.oil or (w.rogue and rogue)
                if only == "poison" then ok = ok and w.rogue
                elseif only == "other" then ok = ok and not w.rogue end
                if ok then
                    if w.oil then
                        if not bestOil or e.id > bestOil.id then bestOil = e end
                    elseif not best or e.id > best.id then
                        best = e
                    end
                end
                break
            end
        end
    end
    local class = self:PlayerClass()
    local oilFirst = self.OIL_FIRST[class]
    if self.ROLE_STATS[class] then   -- hybrids: by spec or group role
        local role = self:PlayerSpecRole()
        if role and self.OIL_FIRST_ROLES[role] ~= nil then oilFirst = self.OIL_FIRST_ROLES[role] end
    end
    if oilFirst then return bestOil or best end
    return best or bestOil
end

-- "firestone" or "spellstone" for a Warlock's weapon stone (any rank), by name or item ID
function TO:WarlockStoneKind(name, id)
    local n = (name or ""):lower()
    for _, t in ipairs(self.WARLOCK_STONES) do
        if n:find(t, 1, true) then return t end
    end
    return id and self.WARLOCK_STONE_IDS[id] or nil
end
function TO:IsWarlockStone(name, id)
    return self:WarlockStoneKind(name, id) ~= nil
end

-- A Warlock tracks the Firestone or Spellstone apart from the oil
function TO:TracksWarlockStone()
    return self:PlayerClass() == "WARLOCK"
end

-- The Firestone or Spellstone in your bags (the highest item ID), or nil
function TO:WarlockStoneItem()
    local best
    for key, e in pairs(self.bag or {}) do
        if self:IsWarlockStone(key, e.id) and (not best or e.id > best.id) then best = e end
    end
    return best
end

-- The spell that makes a Firestone or Spellstone, for when you carry none: the kind you
-- typed for the weapon, else the kind you carried last, else a Spellstone, else a
-- Firestone. nil when you haven't learned it.
function TO:WarlockStoneSpell(typed)
    local kind = self:WarlockStoneKind(typed)
    if kind then return self:FirstKnown(self.WARLOCK_STONE_SPELLS[kind]) end
    local last = self.WARLOCK_STONE_SPELLS[self.char.lockStone or ""]
    return self:FirstKnown(last) or self:FirstKnown(self.WARLOCK_STONE_SPELLS.spellstone)
        or self:FirstKnown(self.WARLOCK_STONE_SPELLS.firestone)
end

-- Rogues learn Poisons at level 20, and poisons can't be used before then. Below that,
-- a poison set for a weapon (the default, Instant Poison) is ignored, and the weapon
-- gets a stone or oil from your bags like any other class.
TO.POISON_LEVEL = 20
function TO:CanUsePoisons()
    if self:PlayerClass() ~= "ROGUE" then return false end
    return (Num(UnitLevel("player")) or 60) >= self.POISON_LEVEL
end

local function FormatTime(sec)
    if sec >= 60 then return math.ceil(sec / 60) .. "m" end
    return math.floor(sec) .. "s"
end

---------------------------------------------------------------------------
-- Building the list of reminders
---------------------------------------------------------------------------
-- Each reminder: { id, label, icon, text, detail, action = { spell = } or { item = , slot = }, noItem }

-- The longest time left among the auras in `names` that you have (0 = one that
-- doesn't expire), or nil if you have none of them
local function LongestLeft(buffs, names)
    local left
    for _, aura in ipairs(names) do
        local l = buffs[aura:lower()]
        if l and (not left or l == 0 or l > left) then left = l end
        if left == 0 then break end
    end
    return left
end

-- The spell a buff's reminder casts: your pick, else the one for your role (where the
-- buff has one), else the first you know. ignorePick: what Automatic would choose.
function TO:BuffPreference(buff, ignorePick)
    local known = self:KnownOptions(buff.cast)
    local pref = not ignorePick and self.char.prefs[buff.id]
    for _, n in ipairs(known) do
        if n == pref then return n end
    end
    -- Nothing picked: the spell for your role, where the buff has one (Paladin auras)
    if buff.byRole then
        local role = self:PlayerSpecRole()
        local want = role and buff.byRole[role]
        for _, n in ipairs(known) do
            if n == want then return n end
        end
    end
    return known[1]
end

function TO:WeaponConfig()
    local class = self:PlayerClass()
    local def = self.WEAPON_DEFAULTS[class] or { kind = "item", mh = "", oh = "" }
    local w = self.char.weapon
    if def.kind == "spell" then
        local known = self:KnownOptions(def.cast)
        local spell = known[1]
        for _, n in ipairs(known) do if n == w.spell then spell = n end end
        return { kind = "spell", cast = def.cast, spell = spell }
    end
    return { kind = "item", mh = w.mh or def.mh or "", oh = w.oh or def.oh or "" }
end

-- A buff limited to tanks (Thorns with "Only on tanks"): is this unit one? You count when
-- you're the tank (TO:IsTank); party members by the role they picked. A hidden role isn't
-- a tank, so nothing is guessed.
function TO:TankOnly(buff)
    return buff.tankOnly ~= nil and self.char[buff.tankOnly] == true
end
function TO:BuffWantedOn(buff, unit)
    if not self:TankOnly(buff) then return true end
    if unit == "player" then return self:IsTank() end
    return Str(UnitGroupRolesAssigned and UnitGroupRolesAssigned(unit)) == "TANK"
end

function TO:CheckBuffs(list)
    for _, buff in ipairs(self.CLASS_BUFFS[self:PlayerClass()] or {}) do
        local id = "buff:" .. buff.id
        local spell = self:BuffPreference(buff)
        if spell and self:IsEnabled(id, not buff.off) and self:BuffWantedOn(buff, "player") then
            local warn = self:WarnSecs(id)
            local left = LongestLeft(self.buffs, buff.auras or buff.cast)
            local r
            if not left then
                r = { id = id, label = buff.label, icon = SpellIcon(spell),
                    detail = "Missing", action = { spell = spell } }
            elseif left > 0 and left < warn then
                r = { id = id, label = buff.label, icon = SpellIcon(spell), text = FormatTime(left),
                    detail = "Runs out in " .. FormatTime(left), action = { spell = spell }, expires = left }
            end
            if r then
                r.warn = warn
                self:MarkMana(r, spell)
                list[#list + 1] = r
            end
        end
    end
end

-- Buffs that do you harm where you are: the click puts it right. `when` says where it's
-- wrong; `fix` = "cancel" takes it off, "aspect" casts your own Aspect over it.
TO.WRONG_BUFFS = {
    { id = "cheetah", label = "Aspect of the Cheetah", classes = { HUNTER = true }, when = "instance", fix = "aspect",
      auras = { "Aspect of the Cheetah" }, why = "You're dazed when something hits you. Not for dungeons and raids." },
    { id = "pack", label = "Aspect of the Pack", classes = { HUNTER = true }, when = "instance", fix = "aspect",
      auras = { "Aspect of the Pack" }, why = "Your party is dazed when something hits them. Not for dungeons and raids." },
    { id = "rfury", label = "Righteous Fury", classes = { PALADIN = true }, when = "notTank", fix = "cancel",
      auras = { "Righteous Fury" }, why = "It makes you draw more threat, and you aren't the tank." },
    { id = "salvation", label = "Blessing of Salvation", classes = { WARRIOR = true, PALADIN = true, DRUID = true },
      when = "tank", fix = "cancel", auras = { "Blessing of Salvation", "Greater Blessing of Salvation" },
      why = "It lowers the threat you make, and you're the tank." },
}

-- You're the tank: Protection Warriors and Paladins by their talents (or group role);
-- Druids only by the group role you picked, since Feral is cats as well as bears
function TO:IsTank()
    local class = self:PlayerClass()
    if class == "DRUID" then return Str(UnitGroupRolesAssigned and UnitGroupRolesAssigned("player")) == "TANK" end
    if class ~= "WARRIOR" and class ~= "PALADIN" then return false end
    return self:PlayerSpecRole() == "tank"
end

function TO:CheckWrongBuffs(list)
    local class = self:PlayerClass()
    for _, w in ipairs(self.WRONG_BUFFS) do
        local id = "wrong:" .. w.id
        if w.classes[class] and self:IsEnabled(id, true) then
            local wrong = false
            if w.when == "instance" then
                wrong = self:InInstance()
            elseif w.when == "tank" then
                wrong = (IsInGroup() or self:InInstance()) and self:IsTank()
            elseif w.when == "notTank" then
                local role = self:PlayerSpecRole()
                wrong = (IsInGroup() or self:InInstance()) and role ~= nil and role ~= "tank"
            end
            local aura
            if wrong then
                for _, a in ipairs(w.auras) do
                    if self.buffs[a:lower()] then aura = a break end
                end
            end
            if aura then
                local r = { id = id, label = aura, icon = SpellIcon(w.auras[1]), urgentNow = true, text = "!",
                    detail = "Wrong buff here. " .. w.why }
                if w.fix == "aspect" then
                    -- Your own Aspect, unless that's the wrong one too: then Hawk, or Monkey
                    local aspect = self.CLASS_BUFFS.HUNTER[1]   -- cast: Hawk, Monkey, Cheetah, ...
                    local pick = self:BuffPreference(aspect)
                    for _, other in ipairs(self.WRONG_BUFFS) do
                        if pick and other.auras[1] == pick then pick = nil end
                    end
                    pick = pick or self:FirstKnown({ aspect.cast[1], aspect.cast[2] })
                    if pick then
                        r.action = { spell = pick }
                        r.clickText = "Click to cast " .. pick .. " instead"
                    end
                else
                    r.action = { macro = "/cancelaura " .. aura }
                    r.clickText = "Click to take it off"
                end
                list[#list + 1] = r
            end
        end
    end
end

-- The weapon enhancements on a hand ("mh" / "oh"): { { left = seconds (0: no end),
-- charges = n (0: none) }, ... }, or nil when the game hides it. Forever lets a poison and a
-- stone sit on one weapon together; C_Item.GetWeaponEnchantInfo lists every one (Blizzard's
-- buff frame reads it). The old GetWeaponEnchantInfo (Blizzard_Deprecated) sees one per
-- weapon, and is only the fallback. Permanent enchants (Crusader...) aren't counted.
function TO:WeaponEnchants(key)
    local api = C_Item and C_Item.GetWeaponEnchantInfo
    local slots = Enum and Enum.WeaponSlot
    if api and slots then
        local ok, list = pcall(api, key == "mh" and slots.MainHand or slots.OffHand)
        if ok and type(list) == "table" then
            local permanent = Enum.ItemEnchantType and Enum.ItemEnchantType.Permanent
            local imbue = Enum.ItemEnchantType and Enum.ItemEnchantType.Imbue
            local out = {}
            for _, e in pairs(list) do
                if type(e) == "table" then
                    if IsSecret(e.hasEnchant) then return nil end
                    if e.hasEnchant and not (permanent and Num(e.enchantType) == permanent) then
                        out[#out + 1] = { left = (Num(e.timeLeft) or 0) / 1000, charges = Num(e.charges) or 0,
                            imbue = imbue ~= nil and Num(e.enchantType) == imbue }
                    end
                end
            end
            return out
        end
    end
    if not GetWeaponEnchantInfo then return nil end
    local hasMH, mhExp, mhCharges, _, hasOH, ohExp, ohCharges = GetWeaponEnchantInfo()
    local has, exp, charges = hasMH, mhExp, mhCharges
    if key == "oh" then has, exp, charges = hasOH, ohExp, ohCharges end
    if IsSecret(has) then return nil end
    if not has then return {} end
    return { { left = (Num(exp) or 0) / 1000, charges = Num(charges) or 0 } }
end

-- What you set for a hand, as a list: "Instant Poison, Dense Sharpening Stone" is two.
-- Two only go together when one is a poison and the other isn't (a poison and a stone
-- or oil stack on Forever; two poisons or two stones don't): otherwise only the first
-- is used. A Rogue below level 20 has no poisons yet, so they're left out. { "" } =
-- nothing set (whatever's in your bags, AutoWeaponItem).
-- A Rogue of 20 or more tracks a poison and a stone apart without typing both: with just a
-- poison set (the default) or nothing set, a stone or oil in your bags for this weapon is
-- added as a second item (name "", poison false), unless "weapon:stone" is off. With
-- nothing set, the first is any poison you carry (name "", poison true).
-- A Warlock's Firestone or Spellstone works the same way (`stone` instead of `poison`):
-- every want is typed, so a stone on the weapon never stands in for the oil, and with
-- the oil (or nothing) set, the stone in your bags (or the spell that makes one) is added
-- for the main hand, unless "weapon:lockstone" is off.
function TO:WeaponWants(text, slot)
    local wants = {}
    local lock = self:TracksWarlockStone()
    for part in (text or ""):gmatch("[^,]+") do
        part = part:gsub("^%s+", ""):gsub("%s+$", "")
        if part ~= "" then
            local poison = part:lower():find("poison", 1, true) ~= nil
            if lock then
                wants[#wants + 1] = { name = part, stone = self:IsWarlockStone(part) }
            elseif not poison or self:CanUsePoisons() then
                wants[#wants + 1] = { name = part, poison = poison }
            end
        end
    end
    local kind = lock and "stone" or "poison"
    if #wants > 2 or (#wants == 2 and wants[1][kind] == wants[2][kind]) then
        wants = { wants[1] }
    end
    if lock then
        if #wants == 0 then wants = { { name = "", stone = false } } end
        if #wants == 1 and not wants[1].stone and slot == 16 and self:IsEnabled("weapon:lockstone", true)
            and (self:WarlockStoneItem() or self:WarlockStoneSpell()) then
            wants[2] = { name = "", stone = true }
        elseif #wants == 1 and wants[1].stone then
            wants[2] = { name = "", stone = false }
        end
        return wants
    end
    if self:CanUsePoisons() then
        if #wants == 0 then wants = { { name = "", poison = true } } end
        if #wants == 1 and wants[1].poison and self:IsEnabled("weapon:stone", true)
            and slot and self:AutoWeaponItem(slot, "other") then
            wants[2] = { name = "", poison = false }
        end
    end
    if #wants == 0 then return { { name = "" } } end
    return wants
end

-- A Warlock's Firestone or Spellstone on the weapon (stone = true), or the oil or stone
-- beside it (false). The stones are imbues (Enum.ItemEnchantType.Imbue), oils temporary
-- enchants. If the game reports no imbue but two enhancements are on, both are there:
-- the stone is taken to be the second.
function TO:MatchStone(enchants, stone)
    local imbueAt
    for i, x in ipairs(enchants) do
        if x.imbue then imbueAt = i break end
    end
    if not imbueAt and #enchants >= 2 then imbueAt = 2 end
    for i, x in ipairs(enchants) do
        if (i == imbueAt) == stone then return x end
    end
    return nil
end

function TO:CheckWeapons(list)
    local cfg = self:WeaponConfig()
    local minCharges = self:ReagentMin("charges", self.CHARGES_DEFAULT_MIN)
    local hands = {
        { key = "mh", slot = 16, label = "Main hand" },
        { key = "oh", slot = 17, label = "Off hand" },
    }
    for _, h in ipairs(hands) do
        local id = "weapon:" .. h.key
        local handWarn = self:WarnSecs(id)
        local enchants = self:IsEnabled(id, true) and HasWeapon(h.slot) and self:WeaponEnchants(h.key)
        if enchants then
            local wants = cfg.kind == "item" and self:WeaponWants(cfg[h.key], h.slot) or { { name = "" } }
            for i, want in ipairs(wants) do
                -- A Warlock's stone has a warning time of its own
                local warn = want.stone and self:WarnSecs("weapon:lockstone") or handWarn
                -- One item: any enhancement on the weapon counts. A poison and a stone: the
                -- poison is the one with charges, the stone or oil the one without. A Rogue's
                -- poison is always matched that way, so a stone on the weapon never hides a
                -- missing poison (GitHub issue #14).
                local e = enchants[1]
                local typed = #wants > 1 or (want.poison ~= nil and self:CanUsePoisons()) or want.stone ~= nil
                if typed and want.stone ~= nil then
                    e = self:MatchStone(enchants, want.stone)
                elseif typed then
                    e = nil
                    for _, x in ipairs(enchants) do
                        if (x.charges > 0) == want.poison then e = x break end
                    end
                end
                local left = e and e.left
                -- Poisons also run out of charges
                local lowCharges = e and cfg.kind == "item" and e.charges > 0
                    and e.charges < minCharges and self:IsEnabled("charges", true)
                local needs = (not e) or (left > 0 and left < warn) or lowCharges
                if needs then
                    local r = { id = i == 1 and id or (id .. ":" .. i), slot = h.slot, warn = warn }
                    if cfg.kind == "spell" then
                        -- Shaman weapon buffs only go on the main hand
                        if h.key == "mh" and cfg.spell then
                            r.label = h.label .. ": " .. cfg.spell
                            r.icon = SpellIcon(cfg.spell)
                            r.action = { spell = cfg.spell }
                            r.manaSpell = cfg.spell
                        end
                    elseif want.stone then
                        -- A Warlock's Firestone or Spellstone: the one in your bags, else
                        -- the click makes one (and the next click puts it on)
                        local item
                        if want.name == "" then item = self:WarlockStoneItem() else item = self:FindBagItem(want.name) end
                        local create = not item and self:WarlockStoneSpell(want.name)
                        if item then
                            self.char.lockStone = self:WarlockStoneKind(item.name, item.id) or self.char.lockStone
                            r.label = h.label .. ": " .. item.name
                            r.icon = item.icon
                            r.action = { item = item.name, slot = h.slot }
                        elseif create then
                            r.label = h.label .. ": " .. create
                            r.icon = SpellIcon(create)
                            r.action = { spell = create }
                            r.manaSpell = create
                            r.makes = true
                        elseif want.name ~= "" then
                            r.label = h.label .. ": " .. want.name
                            r.icon = self.ICONS.unknown
                            r.noItem = want.name
                        end
                    elseif want.name == "" then
                        -- Nothing set: whatever stone, oil or poison you carry for this weapon
                        local only = want.poison == true and "poison" or want.poison == false and "other" or nil
                        local item = self:AutoWeaponItem(h.slot, only)
                        if item then
                            r.label = h.label .. ": " .. item.name
                            r.icon = item.icon
                            r.action = { item = item.name, slot = h.slot }
                        end
                    else
                        local item = self:FindBagItem(want.name)
                        r.label = h.label .. ": " .. (item and item.name or want.name)
                        if item then
                            r.icon = item.icon
                            r.action = { item = item.name, slot = h.slot }
                        else
                            r.icon = self.ICONS.unknown
                            r.noItem = want.name
                        end
                    end
                    if r.label then
                        if lowCharges then
                            r.text = e.charges .. "c"
                            r.detail = e.charges .. " charges left (want " .. minCharges .. ")"
                            r.urgentNow = true
                        elseif e then
                            r.text = FormatTime(left)
                            r.detail = "Runs out in " .. FormatTime(left)
                            r.expires = left
                        else
                            local what = want.stone == true and "Firestone or Spellstone"
                                or want.stone == false and "oil or stone"
                                or want.poison and "poison" or "stone or oil"
                            r.detail = typed and ("No " .. what .. " on it") or "No weapon enhancement"
                        end
                        if r.makes then
                            r.detail = r.detail .. "\nNone in your bags: make one, then click again to put it on"
                            local shard = self.CLASS_REAGENTS.WARLOCK[1].items
                            if self:BagCount(shard) == 0 then r.noItem = shard[1] end
                        end
                        if r.noItem then r.detail = r.detail .. "\nNo " .. r.noItem .. " in your bags" end
                        if r.manaSpell then self:MarkMana(r, r.manaSpell) end
                        list[#list + 1] = r
                    end
                end
            end
        end
    end
end

function TO:ReagentMin(id, default)
    return Num(self.char.mins[id]) or default
end

-- What was in your bank the last time you had it open (Bank.lua remembers it), for
-- any of `names`: "12 more in your bank", or nil
function TO:BankCount(names)
    local total = 0
    for _, n in ipairs(names) do total = total + (Num(self.char.bankItems[n:lower()]) or 0) end
    return total
end

function TO:BankLine(names)
    local n = self:BankCount(names)
    if n > 0 then return "\n" .. n .. " more in your bank" end
    return ""
end

function TO:CheckReagents(list)
    for _, rg in ipairs(self.CLASS_REAGENTS[self:PlayerClass()] or {}) do
        local id = "reagent:" .. rg.id
        if self:IsEnabled(id, true) and self:FirstKnown(rg.requires) then
            local min = self:ReagentMin(id, rg.min)
            local items, buy = self:ReagentItems(rg)
            local have, icon = self:BagCount(items)
            icon = icon or self:ItemIconByName(buy)
            if have < min then
                list[#list + 1] = { id = id, label = rg.label, icon = icon,
                    text = have .. "/" .. min,
                    detail = ("%d in your bags (want %d)"):format(have, min) .. self:BankLine(items) }
            end
            -- Too many (Soul Shards fill your bags): a Max of 0 is no limit
            local max = rg.max and self:ReagentMin(id .. ":max", rg.max)
            if max and max > 0 and have > max then
                list[#list + 1] = { id = id .. ":max", label = "Too many: " .. rg.label, icon = icon,
                    text = have .. "/" .. max, low = true,
                    detail = ("%d in your bags, more than your Max of %d. They take up bag space: "
                        .. "destroy %d to get back to it."):format(have, max, have - max) }
            end
        end
    end
    for _, c in ipairs(self.char.custom) do
        local id = "custom:" .. c.name:lower()
        if self:IsEnabled(id, true) then
            local have, icon = self:BagCount({ c.name })
            local low = have < c.min
            if low or self.char.customAlways then
                local r = { id = id, label = c.name, icon = icon or self:ItemIconByName(c.name),
                    text = have .. "/" .. c.min, low = low, stocked = not low, ownItem = true,
                    detail = low and (("%d in your bags (want %d)"):format(have, c.min) .. self:BankLine({ c.name }))
                        or ("%d in your bags. Topped off."):format(have) }
                -- Click to use it (food, drink, potions, bandages on yourself)
                local e = self.bag[c.name:lower()]
                if e then r.action = { use = "item:" .. e.id, useName = e.name } end
                list[#list + 1] = r
            end
        end
    end
end

---------------------------------------------------------------------------
-- Auto-tracked items: the best food, water, stat food, bandage, healing potion,
-- mana potion and Demonic Rune in your bags. Items are recognized from their tooltip text
-- ("Restores 294 health over 21 sec... while eating"), and the biggest one you're
-- high enough level for wins. Once picked, an item stays tracked even when you
-- run out (that's when you need the reminder), until something better shows up.
---------------------------------------------------------------------------
TO.AUTO_SLOTS = {
    { key = "food",     label = "Food",           min = 20 },
    { key = "water",    label = "Water",          min = 20, mana = true },
    { key = "statfood", label = "Stat food",      min = 10 },
    { key = "bandage",  label = "Bandage",        min = 20 },
    { key = "healing",  label = "Healing potion", min = 5 },
    { key = "mana",     label = "Mana potion",    min = 5, mana = true },
    -- Demonic and Dark Runes: mana for life, on their own cooldown (not the potions'),
    -- so they're stocked and used alongside mana potions. "kind" is how the text names it.
    { key = "rune",     label = "Demonic Rune",   min = 5, mana = true, kind = "Demonic or Dark Rune",
      notSold = true },   -- drops only: no vendor sells them
}
-- Known by item ID, so they're found in every game language: Demonic Rune, Dark Rune
-- ("Restores 900 to 1500 mana at the cost of 600 to 1000 life.")
TO.RUNE_IDS = { [12662] = true, [20520] = true }
-- Slots whose click uses conjured food or water first, when you carry any (free, and it fades)
TO.CONJURED_FIRST = { food = true, water = true }
TO.MANA_CLASSES = { DRUID = true, HUNTER = true, MAGE = true, PALADIN = true, PRIEST = true,
    SHAMAN = true, WARLOCK = true }

-- Stat food: which Well Fed stats matter, best first
-- (Forever's Grilled Squid and Hot Smoked Bass give 1% critical strike chance: "crit";
-- Plated Armorfish gives armor.)
TO.STAT_KEYS = { "str", "agi", "crit", "ap", "sta", "int", "spi", "mp5", "sp", "heal", "armor" }
TO.STAT_LABELS = { str = "Strength", agi = "Agility", crit = "Critical strike", ap = "Attack power", sta = "Stamina",
    int = "Intellect", spi = "Spirit", mp5 = "Mana regen", sp = "Spell power", heal = "Healing", armor = "Armor" }
TO.CLASS_STATS = {
    WARRIOR = { "str", "crit", "ap", "sta", "agi", "armor" },
    ROGUE   = { "agi", "crit", "ap", "str", "sta" },
    HUNTER  = { "agi", "crit", "int", "mp5", "sta" },
    MAGE    = { "sp", "int", "mp5", "spi", "sta" },
    WARLOCK = { "sp", "int", "sta", "spi", "mp5" },
    PRIEST  = { "heal", "mp5", "int", "spi", "sp", "sta" },
    SHAMAN  = { "heal", "mp5", "int", "sta", "str", "crit", "ap" },
    PALADIN = { "sta", "str", "crit", "ap", "heal", "mp5", "int", "armor" },
    DRUID   = { "sta", "agi", "str", "crit", "ap", "heal", "int", "armor" },
}
local STAT_WORDS = { strength = "str", agility = "agi", stamina = "sta", intellect = "int", spirit = "spi" }

-- Hybrid classes: stat food by what you do. Talent tree or spec name -> role.
TO.SPEC_ROLES = {
    shadow = "caster", discipline = "healer", holy = "healer",
    elemental = "caster", enhancement = "melee", restoration = "healer",
    balance = "caster", feral = "tank", ["feral combat"] = "tank", guardian = "tank",
    protection = "tank", retribution = "melee",
}
TO.ROLE_STATS = {
    PRIEST  = { healer = { "heal", "mp5", "int", "spi", "sta" }, caster = { "sp", "int", "sta", "spi", "mp5" } },
    SHAMAN  = { healer = { "heal", "mp5", "int", "sta" }, caster = { "sp", "int", "mp5", "sta" },
                melee = { "str", "crit", "ap", "agi", "sta", "int" } },
    DRUID   = { healer = { "heal", "mp5", "int", "spi" }, caster = { "sp", "int", "mp5", "sta" },
                tank = { "sta", "agi", "str", "armor", "ap" }, melee = { "agi", "str", "crit", "ap", "sta" } },
    PALADIN = { healer = { "heal", "mp5", "int", "sta" }, tank = { "sta", "str", "armor", "ap", "agi" },
                melee = { "str", "crit", "ap", "sta", "agi" } },
}
TO.ROLE_LABELS = { healer = "Healer", caster = "Caster", tank = "Tank", melee = "Melee" }

-- The talent tree you've spent the most points in, by name ("Restoration"), or nil with
-- no points spent (or a tie). On Forever talents are a trait config: each tree is a group
-- of it (C_Traits.GetGroupDisplayInfoByTreeID), and its points are that group's spent
-- currency (C_Traits.GetGroupCurrencyInfo), as Blizzard's talent window reads them.
-- Every class has a single specialization there, so GetSpecialization doesn't tell trees apart.
function TO:TopTalentTree()
    local tr, si = C_Traits, C_SpecializationInfo
    if not (tr and tr.GetConfigInfo and tr.GetGroupDisplayInfoByTreeID and tr.GetGroupCurrencyInfo) then
        return nil
    end
    local configID = C_ClassTalents and C_ClassTalents.GetActiveConfigID
        and Num(select(2, pcall(C_ClassTalents.GetActiveConfigID)))
    if not configID and si and si.GetActiveSpecGroup and si.GetCombatConfigIDForSpecGroup then
        local ok, group = pcall(si.GetActiveSpecGroup)
        group = ok and Num(group)
        if group then configID = Num(select(2, pcall(si.GetCombatConfigIDForSpecGroup, group))) end
    end
    if not configID then return nil end
    local ok, info = pcall(tr.GetConfigInfo, configID)
    local treeID = ok and type(info) == "table" and type(info.treeIDs) == "table" and Num(info.treeIDs[1])
    if not treeID then return nil end
    local ok2, displays = pcall(tr.GetGroupDisplayInfoByTreeID, treeID)
    if not ok2 or type(displays) ~= "table" then return nil end
    local ids, names = {}, {}
    for _, d in ipairs(displays) do
        local id = type(d) == "table" and Num(d.groupID)
        if id then ids[#ids + 1] = id; names[id] = Str(d.displayName) end
    end
    if #ids == 0 then return nil end
    local ok3, groups = pcall(tr.GetGroupCurrencyInfo, configID, ids)
    if not ok3 or type(groups) ~= "table" then return nil end
    local best, bestPts, tie = nil, 0, false
    for _, g in ipairs(groups) do
        local c = type(g) == "table" and type(g.currencyInfos) == "table" and g.currencyInfos[1]
        local pts = type(c) == "table" and Num(c.spent) or 0
        local name = names[Num(g.traitNodeGroupID) or 0]
        if name and pts > bestPts then best, bestPts, tie = name, pts, false
        elseif name and pts > 0 and pts == bestPts then tie = true end
    end
    if tie then return nil end
    return best
end

-- Your role, from (1) the talent tree with the most points (TopTalentTree), (2) your
-- specialization, or (3) the role you picked for the group. Returns role, and the spec name.
-- The old GetSpecialization and GetTalentTabInfo globals don't exist on Forever.
function TO:PlayerSpecRole()
    local class = self:PlayerClass()
    local tree = self:TopTalentTree()
    local treeRole = tree and self.SPEC_ROLES[tree:lower()]
    if treeRole then return treeRole, tree end
    local si = C_SpecializationInfo
    if si and si.GetSpecialization and si.GetSpecializationInfo then
        local ok, spec = pcall(si.GetSpecialization)
        spec = ok and Num(spec)
        if spec and spec > 0 then
            local _, _, name, _, _, specRole = pcall(si.GetSpecializationInfo, spec)
            name = Str(name)
            local role = name and self.SPEC_ROLES[name:lower()]
            if role then return role, name end
            specRole = Str(specRole)
            if specRole == "HEALER" then return "healer", name end
            if specRole == "TANK" then return "tank", name end
        end
    end
    local groupRole = Str(UnitGroupRolesAssigned and UnitGroupRolesAssigned("player"))
    if groupRole == "HEALER" then return "healer" end
    if groupRole == "TANK" then return "tank" end
    if groupRole == "DAMAGER" then return class == "PALADIN" and "melee" or "caster" end
    return nil
end

-- Stat priority without your override: by role for hybrids, else by class
function TO:AutoStatPriority()
    local class = self:PlayerClass()
    local roles = self.ROLE_STATS[class]
    if roles then
        local role, name = self:PlayerSpecRole()
        if role and roles[role] then return roles[role], role, name end
    end
    return self.CLASS_STATS[class] or { "sta", "spi" }
end

-- Automatic: your role's stats, best first. A stat you picked yourself: only that one.
function TO:StatPriority()
    local focus = self.char.statFocus
    if focus then return { focus } end
    return self:AutoStatPriority()
end

-- The whole tooltip of an item as lowercase text (nil if the game hasn't loaded it yet)
local scanTip
TO.pendingItems = {}
local function TooltipText(id)
    -- Until the game has loaded an item, its tooltip is incomplete (often just the
    -- name). Ask for it and try again when it arrives, so it isn't misread.
    if C_Item and C_Item.IsItemDataCachedByID then
        local ok, cached = pcall(C_Item.IsItemDataCachedByID, id)
        if ok and cached == false then
            TO.pendingItems[id] = true
            if C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
            return nil
        end
    end
    local lines = {}
    if C_TooltipInfo and C_TooltipInfo.GetItemByID then
        local ok, data = pcall(C_TooltipInfo.GetItemByID, id)
        if ok and type(data) == "table" and type(data.lines) == "table" then
            for _, l in ipairs(data.lines) do
                local t = Str(l.leftText)
                if t then lines[#lines + 1] = t end
            end
        end
    end
    if #lines == 0 and CreateFrame and GameTooltip then
        scanTip = scanTip or CreateFrame("GameTooltip", "ToppedOffForeverScanTip", nil, "GameTooltipTemplate")
        pcall(function()
            scanTip:SetOwner(UIParent, "ANCHOR_NONE")
            scanTip:ClearLines()
            scanTip:SetHyperlink("item:" .. id)
            for i = 1, (Num(scanTip:NumLines()) or 0) do
                local fs = _G["ToppedOffForeverScanTipTextLeft" .. i]
                local t = fs and Str(fs:GetText())
                if t then lines[#lines + 1] = t end
            end
        end)
    end
    if #lines == 0 then return nil end
    return table.concat(lines, "\n"):lower()
end

-- An item's "Use:" line comes from a spell, which the game can load a moment
-- after the item itself (right after logging in). False while it's still loading.
local function UseTextLoaded(id)
    if not (C_Item and C_Item.GetItemSpell and C_Spell and C_Spell.IsSpellDataCached) then return true end
    local ok, _, spellID = pcall(C_Item.GetItemSpell, id)
    spellID = ok and Num(spellID) or nil
    if not spellID then return true end
    local ok2, cached = pcall(C_Spell.IsSpellDataCached, spellID)
    if ok2 and not IsSecret(cached) and cached == false then
        if C_Spell.RequestLoadSpellData then pcall(C_Spell.RequestLoadSpellData, spellID) end
        return false
    end
    return true
end

-- What an item is good for: { food = amount, water = ..., bandage = ..., healing = ...,
-- mana = ..., stats = { sta = 6, spi = 6 } (stat food), level = required level }
local itemKinds = {}
-- Items whose tooltip showed nothing to track. That can be the tooltip still
-- filling in after login, so they're read again for a while (the bags are looked
-- at every few seconds anyway) before it's final:
-- unsure[id] = { first = when first read, at = when last read, k = what it said }
local unsure = {}
local UNSURE_FOR, UNSURE_EVERY = 120, 2
-- Recipes, patterns and the like show the tooltip of what they make, so they'd
-- look like food or potions. They're never tracked.
local RECIPE_PREFIXES = { "recipe:", "pattern:", "plans:", "schematic:", "formula:", "manual:", "design:" }
local function IsRecipeName(name)
    name = (name or ""):lower()
    for _, p in ipairs(RECIPE_PREFIXES) do
        if name:sub(1, #p) == p then return true end
    end
    return false
end

local function IsRecipe(id, text)
    if IsRecipeName(ItemName(id)) then return true end
    if C_Item and C_Item.GetItemInfoInstant then
        local classID = Num(select(6, C_Item.GetItemInfoInstant(id)))
        if classID == 9 then return true end   -- Recipe item class
    end
    return text:find("teaches you", 1, true) ~= nil
end

-- Gear you wear (like an off-hand with a "drink" effect on use) isn't something to
-- stock up on, however its tooltip reads. It's never tracked.
local NOT_WORN = { [""] = true, INVTYPE_NON_EQUIP = true, INVTYPE_NON_EQUIP_IGNORE = true }
local function IsGear(id)
    if not (C_Item and C_Item.GetItemInfoInstant) then return false end
    local ok, _, _, _, equipLoc, _, classID = pcall(C_Item.GetItemInfoInstant, id)
    if not ok then return false end
    equipLoc, classID = Str(equipLoc), Num(classID)
    if equipLoc and not NOT_WORN[equipLoc] then return true end
    return classID == 2 or classID == 4   -- Weapon, Armor
end

-- A number as a tooltip writes it: "835", "1,344" (the game puts a comma in from a
-- thousand up) or "1344.6"
local AMOUNT = "([%d,%.]+)"
local function Amount(s)
    if not s then return nil end
    return tonumber((s:gsub(",", ""):gsub("%.+$", "")))
end

function TO:ItemKind(id)
    if itemKinds[id] then return itemKinds[id] end
    if self.RUNE_IDS[id] then
        itemKinds[id] = { level = 0, rune = 1200 }   -- both restore 900 to 1500 mana
        return itemKinds[id]
    end
    if IsGear(id) then
        itemKinds[id] = { level = 0 }   -- nothing it's good for
        return itemKinds[id]
    end
    local now = GetTime()
    local u = unsure[id]
    if u and now - u.at < UNSURE_EVERY then return u.k end   -- read a moment ago
    if not UseTextLoaded(id) then return nil end   -- its "Use:" line isn't there yet; try again next scan
    local text = TooltipText(id)
    if not text then return nil end   -- not loaded yet; try again next scan
    local english = self:IsEnglish()
    local k = { level = tonumber(text:match(english and "requires level (%d+)" or self:LevelPattern())) or 0 }
    if IsRecipe(id, text) then
        itemKinds[id] = k   -- nothing it's good for
        return k
    end
    if not english then
        self:LocalizedKind(id, text, k)
    else
        self:EnglishKind(text, k)
    end
    if not (k.food or k.water or k.bandage or k.healing or k.mana or k.rune or k.stats) then
        -- Nothing to track, as far as this tooltip says. Look again for a while.
        u = u or { first = now }
        u.at, u.k = now, k
        if now - u.first < UNSURE_FOR then
            unsure[id] = u
            return k
        end
    end
    unsure[id] = nil
    itemKinds[id] = k
    return k
end

-- The tooltip read in English: "Restores 294 health over 21 sec... while eating"
function TO:EnglishKind(text, k)
    local wellFed = text:match("well fed(.*)")
    if wellFed then
        local stats, any = {}, false
        for n, a, b in wellFed:gmatch("(%d+) (%a+) and (%a+)") do
            if STAT_WORDS[a] and STAT_WORDS[b] then
                stats[STAT_WORDS[a]], stats[STAT_WORDS[b]] = tonumber(n), tonumber(n); any = true
            end
        end
        for n, w in wellFed:gmatch("(%d+) (%a+)") do
            if STAT_WORDS[w] and not stats[STAT_WORDS[w]] then stats[STAT_WORDS[w]] = tonumber(n); any = true end
        end
        local mp5 = wellFed:match("(%d+) mana every 5") or wellFed:match("(%d+) mana per 5")
        if mp5 then stats.mp5 = tonumber(mp5); any = true end
        -- Spell power and healing foods (Burning Crusade style wording)
        local sp = wellFed:match("(%d+) spell damage") or wellFed:match("(%d+) spell power")
            or wellFed:match("spell damage[^%d]*(%d+)") or wellFed:match("spell power[^%d]*(%d+)")
        if sp then stats.sp = tonumber(sp); any = true end
        -- Attack power ("gain 40 attack power", "attack power by 40"). Ranged attack power
        -- only helps Hunters' shots, so food that gives just that isn't counted.
        if not wellFed:find("ranged attack power", 1, true) then
            local ap = wellFed:match("(%d+) attack power") or wellFed:match("attack power by (%d+)")
            if ap then stats.ap = tonumber(ap); any = true end
        end
        local heal = wellFed:match("(%d+) bonus healing") or wellFed:match("(%d+) healing")
            or wellFed:match("healing done[^%d]*(%d+)")
        if heal then stats.heal = tonumber(heal); any = true end
        -- Forever: "gain 1% critical strike chance" (Grilled Squid), "gain 150 armor" (Plated Armorfish)
        local crit = wellFed:match("(%d+)%% critical strike") or wellFed:match("(%d+)%% chance to critically")
        if crit then stats.crit = tonumber(crit); any = true end
        local armor = wellFed:match("(%d+) armor")
        if armor then stats.armor = tonumber(armor); any = true end
        if any then k.stats = stats end
        -- Forever: food whose Well Fed gives only a profession skill or speed, plus "experience
        -- gained from kills is increased by 5%" (Bristle Whisker Catfish: 8 Fishing). Stat
        -- food for a leveling character only (AutoScore), and still plain food or water too.
        if not any and wellFed:find("experience", 1, true) then
            k.stats = { xp = tonumber(wellFed:match("experience[^%d]*(%d+)%%")) or 0 }
            k.xpOnly = true
        end
    end
    local hp = Amount(text:match("restores " .. AMOUNT .. " health over"))
    local mp = Amount(text:match("restores " .. AMOUNT .. " mana over"))
    if hp and text:find("eating", 1, true) and (not k.stats or k.xpOnly) then k.food = hp end
    -- Forever's stat teas and smoothies restore mana too; like stat food, they're stat food only
    if mp and text:find("drinking", 1, true) and (not k.stats or k.xpOnly) then k.water = mp end
    local bandage = Amount(text:match("heals " .. AMOUNT .. " damage over"))
    if bandage then k.bandage = bandage end
    -- Potions: "Restores 140 to 180 health." Rejuvenation-style potions (both) are skipped.
    local hLo, hHi = text:match("restores " .. AMOUNT .. " to " .. AMOUNT .. " health")
    local mLo, mHi = text:match("restores " .. AMOUNT .. " to " .. AMOUNT .. " mana")
    hLo, hHi, mLo, mHi = Amount(hLo), Amount(hHi), Amount(mLo), Amount(mHi)
    if hLo and hHi and not mLo then k.healing = (hLo + hHi) / 2 end
    -- Mana "at the cost of" life is a rune, not a mana potion (runes are known by ID: RUNE_IDS)
    if mLo and mHi and not hLo and not text:find("at the cost of", 1, true) then k.mana = (mLo + mHi) / 2 end
end

-- Other game languages: the kind comes from the item's "Use:" spell, whose name the game
-- gives in its own language ("Food", "Drink", "First Aid", ...: TO.KIND_SPELLS), and the
-- amount from the numbers on its "Use:" line. Food, water and bandages: the biggest number
-- (what's restored; the other is the seconds it takes). Potions: the middle of the two
-- biggest ("70 to 90"). Food whose line goes on (more than two numbers: "...become well
-- fed and gain 12 Stamina for 15 min") is stat food. Which stats it gives can't be read
-- yet, so it isn't tracked, and isn't taken for plain food either.
TO.KIND_SPELLS = { food = 433, water = 430, bandage = 746, healing = 439, mana = 437 }

function TO:IsEnglish()
    local loc = GetLocale and Str(GetLocale())
    return loc == nil or loc == "enUS" or loc == "enGB"
end

-- "Requires Level %d" in this game's language, as a pattern
function TO:LevelPattern()
    local s = (Str(ITEM_MIN_LEVEL) or "Requires Level %d"):lower()
    s = s:gsub("([%(%)%.%+%-%*%?%[%]%^%$])", "%%%1"):gsub("%%d", "(%%d+)")
    return s
end

-- The localized spell names behind each kind, lowercase: name -> kind
local kindNames
function TO:KindNames()
    if kindNames then return kindNames end
    local out, any = {}, false
    for kind, sid in pairs(self.KIND_SPELLS) do
        local n = C_Spell and C_Spell.GetSpellName and Str(C_Spell.GetSpellName(sid))
        if n then out[n:lower()] = kind any = true end
    end
    if any then kindNames = out end   -- not loaded yet: asked again next time
    return out
end

function TO:LocalizedKind(id, text, k)
    if not (C_Item and C_Item.GetItemSpell) then return end
    local ok, spellName = pcall(C_Item.GetItemSpell, id)
    spellName = ok and Str(spellName)
    local kind = spellName and self:KindNames()[spellName:lower()]
    if not kind then return end
    local prefix = (Str(ITEM_SPELL_TRIGGER_ONUSE) or "Use:"):lower()
    local nums = {}
    for line in text:gmatch("[^\n]+") do
        if line:find(prefix, 1, true) == 1 then
            for n in line:gmatch("%d[%d%.,]*") do
                local v = tonumber((n:gsub("[%.,]", "")))
                if v then nums[#nums + 1] = v end
            end
            break
        end
    end
    if #nums == 0 then return end
    table.sort(nums, function(a, b) return a > b end)
    if kind == "healing" or kind == "mana" then
        k[kind] = nums[2] and (nums[1] + nums[2]) / 2 or nums[1]
    elseif kind == "food" and #nums > 2 then
        return   -- stat food
    else
        k[kind] = nums[1]
    end
end

-- At the level cap there's no experience to gain (Well-Rested, experience food)
function TO:AtLevelCap()
    local level, cap = Num(UnitLevel("player")), GetMaxPlayerLevel and Num(GetMaxPlayerLevel())
    return level and cap and level >= cap or false
end

-- How good an item is for a slot (nil = not that kind of item)
function TO:AutoScore(slot, k)
    if slot == "statfood" then
        if not k.stats then return nil end
        -- Experience-only Well Fed: only while leveling, only on Automatic, and below any
        -- food with a real stat (all of Forever's stat food gives the experience bonus too)
        if k.xpOnly then
            if self.char.statFocus or self:AtLevelCap() then return nil end
            return -1
        end
        local prio = self:StatPriority()
        for i, stat in ipairs(prio) do
            if k.stats[stat] then return (#prio - i + 1) * 1000 + k.stats[stat] end
        end
        -- Automatic falls back to any stat food; a stat you picked yourself doesn't
        if self.char.statFocus then return nil end
        return 0
    end
    return k[slot]
end

-- Each slot follows your bags: it's the best item of its kind you can use that you're
-- carrying right now. With none of that kind in your bags, the last one is kept (it's
-- what the reminder names and what a vendor is asked for).
function TO:UpdateAutoItems()
    local level = Num(UnitLevel("player")) or 60
    -- Spec or stat choice changed: pick the stat food again
    -- (the tracked stat food is re-scored below, so a better match takes over)
    local basis = table.concat(self:StatPriority(), ",")
    local rescore = self.char.statBasis ~= basis
    self.char.statBasis = basis
    local hasMana = self.MANA_CLASSES[self:PlayerClass()]
    local slots = {}
    for _, slot in ipairs(self.AUTO_SLOTS) do
        if not slot.mana or hasMana then slots[#slots + 1] = slot end
    end
    -- One pass over the bags: the best of each kind that's there right now, and how many
    -- you have of it. Foods of one tier restore the same under different names (a shank,
    -- a loaf, a melon), so everything just as good as the best is counted with it.
    local inBags, scores, have = {}, {}, {}
    local conjured, conjuredScore, conjuredHave = {}, {}, {}
    for _, e in pairs(self.bag or {}) do
        -- Conjured food and water can't be bought, so they're not tracked here (Mages: see
        -- conjures), but they're free and fade, so the click eats or drinks them first
        if IsConjured(e.name) then
            local k = e.count > 0 and self.CONJURED_FIRST and self:ItemKind(e.id)
            if k and k.level <= level then
                for key in pairs(self.CONJURED_FIRST) do
                    local score = k[key]
                    if score then conjuredHave[key] = (conjuredHave[key] or 0) + e.count end
                    if score and (not conjuredScore[key] or score > conjuredScore[key]
                        or (score == conjuredScore[key] and e.id > conjured[key].id)) then
                        conjured[key], conjuredScore[key] = e, score
                    end
                end
            end
        end
        local k = not IsConjured(e.name) and self:ItemKind(e.id)
        if k and k.level <= level then
            for _, slot in ipairs(slots) do
                local key = slot.key
                local score = self:AutoScore(key, k)
                if score and (not scores[key] or score > scores[key]) then
                    inBags[key], scores[key], have[key] = e, score, e.count
                elseif score and score == scores[key] then
                    have[key] = have[key] + e.count
                    -- Just as good: the one the slot is already on stays; otherwise the higher item ID
                    local cur = self.char.auto[key]
                    local curId = cur and cur.id
                    if inBags[key].id ~= curId and (e.id == curId or e.id > inBags[key].id) then inBags[key] = e end
                end
            end
        end
    end
    self.autoInBags, self.autoHave, self.conjuredInBags = inBags, have, conjured
    self.conjuredHave = conjuredHave
    for _, slot in ipairs(slots) do
        local best, bestScore = inBags[slot.key], scores[slot.key]
        local cur = self.char.auto[slot.key]
        -- A tracked item that doesn't qualify any more (like a recipe or a piece of
        -- gear picked by an older version) is dropped; your Min is kept for the next pick
        local curKind = cur and itemKinds[cur.id]
        if cur and (IsRecipeName(cur.name) or IsGear(cur.id)
            or (curKind and self:AutoScore(slot.key, curKind) == nil)) then
            if cur.min then self.char.autoMins[slot.key] = cur.min end
            self.char.auto[slot.key] = nil
            cur = nil
        end
        -- You destroyed the last of it: you don't want it, so stop reminding you to restock it
        -- (eaten, drunk or sold, it stays: that's when you need the reminder)
        if cur and self:WasDestroyed(cur.name) and not (self.bag and self.bag[cur.name:lower()]) then
            if cur.min then self.char.autoMins[slot.key] = cur.min end
            self.char.auto[slot.key] = nil
            cur = nil
        end
        if cur and rescore and slot.key == "statfood" then
            local k = itemKinds[cur.id]
            cur.score = k and self:AutoScore("statfood", k) or 0
        end
        if best and (not cur or cur.id ~= best.id) then
            self.char.auto[slot.key] = { name = best.name, id = best.id, score = bestScore,
                min = cur and cur.min or self.char.autoMins[slot.key] or slot.min }
        elseif cur and best then
            cur.score = bestScore
        end
    end
    -- The options window names each slot's item and says whether you have any: when
    -- either changes, it's drawn again (TO:Update)
    local parts = {}
    for _, slot in ipairs(slots) do
        local a = self.char.auto[slot.key]
        parts[#parts + 1] = slot.key .. ":" .. (a and a.id or 0) .. ":" .. (inBags[slot.key] and 1 or 0)
    end
    -- The Buffs tab lists the elixirs in your bags, and Well-Rested while you carry the bag
    for _, e in ipairs(self:BagElixirs()) do parts[#parts + 1] = e.name end
    parts[#parts + 1] = (self.bag and self.bag[self.RESTED.item]) and "rested" or ""
    local sig = table.concat(parts, " ")
    if sig ~= self.autoSig then self.autoSig, self.autoChanged = sig, true end
end

-- Destroying an item: the game asks to confirm (DELETE_ITEM_CONFIRM names it), then
-- DeleteCursorItem destroys it. Names destroyed in the last DESTROY_WINDOW seconds are
-- kept in self.destroyed (lowercase name -> time), for UpdateAutoItems.
TO.DESTROY_WINDOW = 10
function TO:OnDeleteConfirm(name)
    name = Str(name)
    self.deleting = name and { name = name:lower(), at = GetTime() } or nil
end

function TO:OnItemDestroyed()
    local d = self.deleting
    self.deleting = nil
    if not d or GetTime() - d.at > 120 then return end   -- a confirm left open that long isn't this one
    self.destroyed = self.destroyed or {}
    self.destroyed[d.name] = GetTime()
    if self.built then self:RequestSoonUpdate() end
end

function TO:WasDestroyed(name)
    local at = self.destroyed and name and self.destroyed[name:lower()]
    return at and GetTime() - at <= self.DESTROY_WINDOW or false
end

-- You picked a stat: choose the stat food again (your Min is kept)
function TO:SetStatFocus(focus)
    self.char.statFocus = focus
    local old = self.char.auto.statfood
    if old and old.min then self.char.autoMins.statfood = old.min end
    self.char.auto.statfood = nil
    self:RequestUpdate()
end

---------------------------------------------------------------------------
-- Group, pet, elixir, soulstone and bag checks
---------------------------------------------------------------------------
TO.CHARGES_DEFAULT_MIN = 10   -- poison charges
TO.BAGS_DEFAULT_MIN = 3       -- free bag slots
TO.PET_FOOD_DEFAULT_MIN = 20
TO.PET_CLASSES = { HUNTER = true, WARLOCK = true }
TO.WARLOCK_PETS = { "Summon Imp", "Summon Voidwalker", "Summon Succubus", "Summon Felhunter" }
TO.PET_SPELLS = { call = "Call Pet", revive = "Revive Pet", feed = "Feed Pet" }
TO.AURAS = { soulstone = "Soulstone Resurrection" }
TO.HAPPINESS = { "unhappy", "content", "happy" }
TO.SOULSTONE_SPELLS = { "Create Soulstone (Major)", "Create Soulstone (Greater)", "Create Soulstone",
    "Create Soulstone (Lesser)", "Create Soulstone (Minor)" }

-- Your party (your own subgroup in a raid): party1 to party4
local function PartyUnits()
    local out = {}
    if not IsInGroup() then return out end
    for i = 1, 4 do
        local u = "party" .. i
        if Plain(UnitExists(u)) then out[#out + 1] = u end
    end
    return out
end

-- Party, or the whole raid (minus you) when "Check the whole raid" is on
function TO:GroupUnits()
    if IsInRaid and IsInRaid() and self.char.wholeRaid then
        local out = {}
        for i = 1, (Num(GetNumGroupMembers()) or 0) do
            local u = "raid" .. i
            local me = UnitIsUnit(u, "player")
            if Plain(UnitExists(u)) and not (not IsSecret(me) and me) then out[#out + 1] = u end
        end
        return out, true
    end
    return PartyUnits(), false
end

-- Online, alive and near enough to see
local function CanBeBuffed(u)
    return Plain(UnitIsConnected(u)) ~= false and Plain(UnitIsDeadOrGhost(u)) ~= true
        and Plain(UnitIsVisible(u)) ~= false
end

-- Near enough for the spell to reach them (true when the game can't say). UnitInRange
-- is always hidden from addons on Forever, so the spell's own range is asked.
local function InSpellRange(spell, u)
    if not (C_Spell and C_Spell.IsSpellInRange) then return true end
    local ok, inRange = pcall(C_Spell.IsSpellInRange, spell, u)
    if not ok then return true end
    return Plain(inRange) ~= false
end

-- Party members missing one of your group buffs, or whose buff is running out. Click
-- buffs the next one in range (missing first). With enough of your own party needing
-- it, and the reagent in your bags, the click casts the group version instead.
TO.GROUP_MIN = 3   -- party members (you included) who need it before the group version is used

-- Your own party: how many need the buff (you included), for the group version
function TO:PartyNeeding(buff, warn)
    local count = 0
    local function needs(buffs)
        local left = LongestLeft(buffs, buff.auras or buff.cast)
        return not left or (left > 0 and left < warn)
    end
    if self:BuffWantedOn(buff, "player") and needs(self.buffs) then count = count + 1 end
    for _, u in ipairs(PartyUnits()) do
        local usable = CanBeBuffed(u) and self:BuffWantedOn(buff, u)
        if usable and buff.skip then
            local _, cls = UnitClass(u)
            cls = Str(cls)
            if cls and buff.skip[cls] then usable = false end   -- no use to them
        end
        local b = usable and self:UnitBuffs(u)
        if b and needs(b) then count = count + 1 end
    end
    return count
end

-- The group version of a buff, when it's learned and you carry its reagent
function TO:GroupSpell(buff)
    local g = buff.group
    if not (g and self.char.groupBuffs and self:Knows(g.spell)) then return nil end
    -- A click casts your best rank, so it's that rank's reagent you need
    local _, best = self:KnownRankReagents({ g.spell })
    if self:BagCount(best and { best } or g.items) == 0 then return nil end
    return g.spell
end

function TO:CheckPartyBuffs(list)
    local units, raid = self:GroupUnits()
    if #units == 0 then return end
    local watchExpiring = self.char.partyExpiring
    for _, buff in ipairs(self.CLASS_BUFFS[self:PlayerClass()] or {}) do
        local id = "party:" .. buff.id
        local spell = buff.party and self:BuffPreference(buff)
        if spell and self:IsEnabled(id, not buff.off) then
            local warn = self:WarnSecs(id)
            local missing, expiring, target, soonest, soonTarget = {}, {}, nil, nil, nil
            local needWho = {}   -- whispered on Ctrl + click
            for _, u in ipairs(units) do
                local usable = CanBeBuffed(u) and self:BuffWantedOn(buff, u)
                if usable and buff.skip then
                    local _, cls = UnitClass(u)
                    cls = Str(cls)
                    if cls and buff.skip[cls] then usable = false end   -- no use to them
                end
                local b = usable and self:UnitBuffs(u)
                if b then
                    local left = LongestLeft(b, buff.auras or buff.cast)
                    local name = Str(UnitName(u)) or u
                    if not left then
                        missing[#missing + 1] = name
                        needWho[#needWho + 1] = { unit = u, buff = spell }
                        if not target and InSpellRange(spell, u) then target = u end
                    elseif watchExpiring and left > 0 and left < warn then
                        expiring[#expiring + 1] = name .. " (" .. FormatTime(left) .. ")"
                        needWho[#needWho + 1] = { unit = u, buff = spell }
                        if not soonest or left < soonest then soonest = left end
                        if not soonTarget and InSpellRange(spell, u) then soonTarget = u end
                    end
                end
            end
            if #missing + #expiring > 0 then
                local lines = {}
                if #missing > 0 then lines[#lines + 1] = "Missing on: " .. table.concat(missing, ", ") end
                if #expiring > 0 then lines[#lines + 1] = "Running out on: " .. table.concat(expiring, ", ") end
                local r = { id = id, label = buff.label .. (raid and " (raid)" or " (party)"), icon = SpellIcon(spell),
                    text = tostring(#missing + #expiring), detail = table.concat(lines, "\n"), warn = warn }
                if #missing == 0 then r.expires = soonest end   -- orange, then red, like your own buffs
                target = target or soonTarget
                local group = self:GroupSpell(buff)
                local partyCount = group and self:PartyNeeding(buff, watchExpiring and warn or 0) or 0
                -- The group version costs much more: short of mana for it, buff one at a time
                local groupShort = group and partyCount >= self.GROUP_MIN and NoMana(group) and target ~= nil
                    and not NoMana(spell)
                if group and partyCount >= self.GROUP_MIN and not groupShort then
                    -- One cast on yourself covers your whole party
                    r.icon = SpellIcon(group)
                    r.action = { spell = group, unit = "player" }
                    r.clickText = "Click to cast " .. group .. " on your party (" .. partyCount .. " need it)"
                    self:MarkMana(r, group)
                elseif target then
                    r.action = { spell = spell, unit = target }
                    r.clickText = "Click to cast " .. spell .. " on " .. (Str(UnitName(target)) or "them")
                    if groupShort then
                        r.detail = r.detail .. "\nNot enough mana for " .. group .. ", so one at a time"
                    end
                    self:MarkMana(r, spell)
                else
                    -- Nobody who needs it is in range: hidden until someone is, or greyed
                    -- out with whispers on (Ctrl + click asks them to come closer)
                    self.waitingForRange = true
                    if self.char.whisperOffer then
                        r.outOfRange = true
                        r.detail = r.detail .. "\nNobody who needs it is in range"
                    else
                        r = nil
                    end
                end
                if r and self.char.whisperOffer then r.whisper = needWho end
                if r then list[#list + 1] = r end
            end
        end
    end
end

-- Paladin: the blessing each class in your party should have
TO.BLESSING_CLASSES = { "WARRIOR", "ROGUE", "HUNTER", "DRUID", "SHAMAN", "PALADIN", "PRIEST", "MAGE", "WARLOCK" }
TO.CLASS_PLURALS = { WARRIOR = "Warriors", ROGUE = "Rogues", HUNTER = "Hunters", DRUID = "Druids",
    SHAMAN = "Shamans", PALADIN = "Paladins", PRIEST = "Priests", MAGE = "Mages", WARLOCK = "Warlocks" }
TO.BLESSING_NAMES = { "Kings", "Might", "Wisdom", "Salvation", "Light", "Sanctuary" }
-- Spell names (the language step changes these on other game languages)
TO.BLESSING_SPELLS, TO.GREATER_BLESSINGS = {}, {}
for _, b in ipairs(TO.BLESSING_NAMES) do
    TO.BLESSING_SPELLS[b] = "Blessing of " .. b
    TO.GREATER_BLESSINGS[b] = "Greater Blessing of " .. b
end

-- "Kings" for Blessing of Kings
function TO:BlessingShort(spell)
    for key, name in pairs(self.BLESSING_SPELLS) do
        if name == spell then return key end
    end
    return spell
end

function TO:GreaterBlessing(spell)
    return self.GREATER_BLESSINGS[self:BlessingShort(spell)] or ("Greater " .. spell)
end
-- Might for melee, Wisdom for mana users (Might doesn't help a Hunter's ranged attacks)
TO.BLESSING_DEFAULTS = { WARRIOR = "Might", ROGUE = "Might" }

-- The blessing spell for a class, or nil for none. Falls back if yours isn't learned.
function TO:BlessingFor(class)
    local pick = self.char.blessings[class]
    if pick == "none" then return nil end
    local want = pick or self.BLESSING_DEFAULTS[class] or "Wisdom"
    for _, b in ipairs({ want, self.BLESSING_DEFAULTS[class] or "Wisdom", "Might", "Wisdom" }) do
        local spell = self.BLESSING_SPELLS[b]
        if spell and self:Knows(spell) then return spell end
    end
    return nil
end

function TO:CheckPartyBlessings(list)
    if self:PlayerClass() ~= "PALADIN" or not self:IsEnabled("party:blessing", true) then return end
    local units, raid = self:GroupUnits()
    if #units == 0 then return end
    local warn = self:WarnSecs("party:blessing")
    local names, soon, target, targetSpell, anySpell = {}, {}, nil, nil, nil
    local soonest, soonTarget, soonSpell
    local needWho = {}   -- whispered on Ctrl + click
    for _, u in ipairs(units) do
        local _, cls = UnitClass(u)
        cls = CanBeBuffed(u) and Str(cls)   -- hidden class: can't tell which blessing, skip
        local spell = cls and self:BlessingFor(cls)
        local b = spell and self:UnitBuffs(u)
        if b then
            local left = LongestLeft(b, { spell, self:GreaterBlessing(spell) })
            local who = (Str(UnitName(u)) or u) .. " (" .. self:BlessingShort(spell)
            if not left then
                anySpell = anySpell or spell
                names[#names + 1] = who .. ")"
                needWho[#needWho + 1] = { unit = u, buff = spell }
                if not target and InSpellRange(spell, u) then target, targetSpell = u, spell end
            elseif self.char.partyExpiring and left > 0 and left < warn then
                anySpell = anySpell or spell
                soon[#soon + 1] = who .. ", " .. FormatTime(left) .. ")"
                needWho[#needWho + 1] = { unit = u, buff = spell }
                if not soonest or left < soonest then soonest = left end
                if not soonTarget and InSpellRange(spell, u) then soonTarget, soonSpell = u, spell end
            end
        end
    end
    if #names + #soon == 0 then return end
    if not target then target, targetSpell = soonTarget, soonSpell end
    local lines = {}
    if #names > 0 then lines[#lines + 1] = "Missing: " .. table.concat(names, ", ") end
    if #soon > 0 then lines[#lines + 1] = "Running out: " .. table.concat(soon, ", ") end
    local r = { id = "party:blessing", label = raid and "Blessings (raid)" or "Blessings (party)",
        icon = SpellIcon(targetSpell or anySpell),
        text = tostring(#names + #soon), detail = table.concat(lines, "\n"), warn = warn }
    if #names == 0 then r.expires = soonest end
    if self.char.whisperOffer then r.whisper = needWho end
    if not target then
        -- Nobody who needs one is in range: hidden until someone is, or greyed out
        -- with whispers on (Ctrl + click asks them to come closer)
        self.waitingForRange = true
        if not self.char.whisperOffer then return end
        r.outOfRange = true
        r.detail = r.detail .. "\nNobody who needs one is in range"
        list[#list + 1] = r
        return
    end
    r.action = { spell = targetSpell, unit = target }
    r.clickText = "Click to cast " .. targetSpell .. " on " .. (Str(UnitName(target)) or "them")
    self:MarkMana(r, targetSpell)
    list[#list + 1] = r
end

---------------------------------------------------------------------------
-- Whispers. Only ever sent by your click: Ctrl + click a party buff or blessing to tell
-- the ones who need it (most useful when they're out of range), or click an "Ask for"
-- icon to ask someone in your group for a buff you're missing. Each person is
-- whispered about a buff at most once a minute.
---------------------------------------------------------------------------
TO.OFFER_MESSAGE = "I have {buff} for you. Come in range and I'll cast it."
TO.ASK_MESSAGE = "Could I get {buff}, please?"
TO.WHISPER_GAP = 60   -- seconds before the same person is whispered about the same buff again
TO.ASK_WAIT = 120     -- after asking, the icon hides this long to give them time
TO.whispered = {}

-- Buffs you can ask for: the class that casts it, its buff (CLASS_BUFFS), and its spell ID
-- (its name and icon, in the game's language, since it isn't in your own spellbook)
TO.ASK_BUFFS = {
    { class = "PRIEST", buff = "fortitude", spellID = 1243 },
    { class = "MAGE", buff = "intellect", spellID = 1459 },
    { class = "DRUID", buff = "motw", spellID = 1126 },
    { class = "PALADIN", buff = "blessing", spellID = 19740, name = "a Blessing" },
}

function TO:WhisperText(key, default, buff, name)
    local text = Str(self.char[key])
    if not text or not text:find("%S") then text = default end
    text = text:gsub("{buff}", function() return buff end)
    return (text:gsub("{name}", function() return name end))
end

-- Whispers `unit`. Returns their name, or nil and why not ("recent": already whispered
-- about this buff in the last minute).
function TO:Whisper(unit, buff, key, default)
    local name, realm = UnitName(unit)
    name, realm = Str(name), Str(realm)
    if not name then return nil end
    local target = (realm and realm ~= "") and (name .. "-" .. realm) or name
    local sent = target .. ":" .. buff
    if self.whispered[sent] and GetTime() - self.whispered[sent] < self.WHISPER_GAP then return nil, "recent" end
    local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
    if not send or not pcall(send, self:WhisperText(key, default, buff, name), "WHISPER", nil, target) then
        return nil
    end
    self.whispered[sent] = GetTime()
    return name
end

-- Ctrl + click on a party buff or blessing
function TO:WhisperNeeded(r)
    local sent, recent = {}, false
    for _, w in ipairs(r.whisper or {}) do
        local name, why = self:Whisper(w.unit, w.buff, "offerMessage", self.OFFER_MESSAGE)
        if name then sent[#sent + 1] = name elseif why == "recent" then recent = true end
    end
    if #sent > 0 then
        Print("whispered " .. table.concat(sent, ", ") .. ".")
    elseif recent then
        Print("you whispered them less than a minute ago.")
    end
end

-- A click on an "Ask for" icon
function TO:AskFor(r)
    local a = r.ask
    local name, why = self:Whisper(a.unit, a.buff, "askMessage", self.ASK_MESSAGE)
    if name then
        Print("asked " .. name .. " for " .. a.buff .. ".")
        self.snoozed[r.id] = GetTime() + self.ASK_WAIT
        self:RequestSoonUpdate()
    elseif why == "recent" then
        Print("you asked less than a minute ago.")
    end
end

-- Buffs you're missing that someone in your group can cast: an icon to ask them
function TO:CheckAskBuffs(list)
    if not self.char.askBuffs or Plain(UnitIsDeadOrGhost("player")) == true then return end
    local units = self:GroupUnits()
    if #units == 0 then return end
    local me = self:PlayerClass()
    for _, a in ipairs(self.ASK_BUFFS) do
        local buff
        for _, b in ipairs(a.class ~= me and self.CLASS_BUFFS[a.class] or {}) do
            if b.id == a.buff then buff = b end
        end
        if buff and not (buff.skip and buff.skip[me]) and not LongestLeft(self.buffs, buff.auras or buff.cast) then
            local caster
            for _, u in ipairs(units) do
                local _, cls = UnitClass(u)
                if not caster and Str(cls) == a.class and Plain(UnitIsConnected(u)) ~= false
                    and Plain(UnitIsDeadOrGhost(u)) ~= true and Str(UnitName(u)) then
                    caster = u
                end
            end
            if caster then
                local spell = a.name or (C_Spell.GetSpellName and Str(C_Spell.GetSpellName(a.spellID))) or buff.label
                local who = Str(UnitName(caster))
                list[#list + 1] = { id = "ask:" .. a.buff, label = "Ask for " .. spell, icon = SpellIcon(a.spellID),
                    detail = "You're missing " .. spell .. ". " .. who .. " can cast it.",
                    clickText = "Click to whisper " .. who .. ": " .. self:WhisperText("askMessage", self.ASK_MESSAGE, spell, who),
                    ask = { unit = caster, buff = spell } }
            end
        end
    end
end

-- Elixirs and flasks: the ones you picked in the options, tracked like buffs.
-- Forever's elixirs and flasks by item ID (Wowhead's WoW Forever Elixirs and Flasks
-- lists), so the ones without "Elixir" or "Flask" in their name are listed too
-- (R.O.I.D.S., Gizzard Gum, Spirit of Zanza, Distilled Firewater, the Draughts, ...).
TO.ELIXIR_IDS = {
    [2454] = true, [2457] = true, [2458] = true, [3382] = true, [3383] = true, [3388] = true,
    [3389] = true, [3390] = true, [3391] = true, [3825] = true, [3826] = true, [3828] = true,
    [5996] = true, [5997] = true, [6373] = true, [6662] = true, [8410] = true, [8411] = true,
    [8412] = true, [8423] = true, [8424] = true, [8529] = true, [8827] = true, [8949] = true,
    [8951] = true, [9088] = true, [9154] = true, [9155] = true, [9179] = true, [9187] = true,
    [9206] = true, [9224] = true, [9233] = true, [9264] = true, [10592] = true, [12820] = true,
    [13445] = true, [13447] = true, [13452] = true, [13453] = true, [13454] = true, [13510] = true,
    [13511] = true, [13512] = true, [13513] = true, [17708] = true, [18294] = true, [20004] = true,
    [20007] = true, [20079] = true, [20080] = true, [20081] = true, [21546] = true, [246948] = true,
    [247754] = true, [247755] = true, [250327] = true, [250328] = true, [250329] = true, [250330] = true,
    [250331] = true, [250332] = true, [250333] = true, [250334] = true, [250335] = true, [250336] = true,
    [250337] = true, [250338] = true, [250339] = true, [250340] = true, [250341] = true, [250342] = true,
    [250343] = true, [250344] = true, [250345] = true, [250346] = true, [250347] = true, [250348] = true,
    [250349] = true, [250350] = true, [250351] = true, [250353] = true, [250354] = true, [274273] = true,
    [274274] = true, [274275] = true, [274276] = true,
}
-- Named like a flask but just a drink
TO.NOT_ELIXIR_IDS = { [2593] = true }   -- Flask of Stormwind Tawny

function TO:IsElixirItem(id, name)
    if id and self.NOT_ELIXIR_IDS[id] then return false end
    if id and self.ELIXIR_IDS[id] then return true end
    local n = (name or ""):lower()
    return n:find("elixir", 1, true) ~= nil or n:find("flask", 1, true) ~= nil
end

function TO:BagElixirs()
    local out = {}
    for _, e in pairs(self.bag or {}) do
        if self:IsElixirItem(e.id, e.name) then out[#out + 1] = e end
    end
    table.sort(out, function(a, b) return a.name < b.name end)
    return out
end

-- Buff names an elixir can give: its own name, its spell's name, and "Flask of X" -> "X"
function TO:ElixirAuras(name, id)
    local auras = { name }
    if id and C_Item and C_Item.GetItemSpell then
        local spell = Str((C_Item.GetItemSpell(id)))
        if spell and spell:lower() ~= name:lower() then auras[#auras + 1] = spell end
    end
    local short = name:match("^Flask of (.+)$") or name:match("^Elixir of (.+)$")
    if short then auras[#auras + 1] = short end
    return auras
end

function TO:IsElixirTracked(name)
    for i, el in ipairs(self.char.elixirs) do
        if el.name:lower() == name:lower() then return true, i end
    end
    return false
end

function TO:TrackElixir(name, on)
    local tracked, i = self:IsElixirTracked(name)
    if on and not tracked then
        local e = self.bag and self.bag[name:lower()]
        table.insert(self.char.elixirs, { name = name, id = e and e.id, auras = self:ElixirAuras(name, e and e.id) })
    elseif not on and tracked then
        table.remove(self.char.elixirs, i)
    end
    self:RequestUpdate()
end

function TO:CheckElixirs(list)
    if #self.char.elixirs == 0 then return end
    if not self:WhereOK("elixirWhere") then return end
    for _, el in ipairs(self.char.elixirs) do
        local id = "elixir:" .. el.name:lower()
        local warn = self:WarnSecs(id)
        local left = LongestLeft(self.buffs, el.auras or { el.name })
        if not left or (left > 0 and left < warn) then
            local r = { id = id, label = el.name, warn = warn,
                detail = left and ("Runs out in " .. FormatTime(left)) or "Missing" }
            if left then r.text, r.expires = FormatTime(left), left end
            local e = self.bag and self.bag[el.name:lower()]
            if e then
                r.icon = e.icon or ItemIcon(e.id)
                r.action = { use = "item:" .. e.id, useName = e.name }
                r.detail = r.detail .. "\n" .. e.count .. " in your bags"
            else
                r.icon = (el.id and ItemIcon(el.id)) or self.ICONS.unknown
                r.noItem = el.name
                r.detail = r.detail .. "\nNo " .. el.name .. " in your bags" .. self:BankLine({ el.name })
            end
            list[#list + 1] = r
        end
    end
end

-- Pets: Hunter and Warlock pet out (and alive); Hunter pet happiness and food
function TO:PetSummonSpell()
    local call = self.PET_SPELLS.call
    if self:PlayerClass() == "HUNTER" then return self:Knows(call) and call or nil end
    local known = self:KnownOptions(self.WARLOCK_PETS)
    for _, n in ipairs(known) do
        if n == self.char.prefs.pet then return n end
    end
    return known[1]
end

function TO:CheckPet(list)
    local class = self:PlayerClass()
    if not self.PET_CLASSES[class] then return end
    if (IsMounted and Plain(IsMounted())) or (UnitOnTaxi and Plain(UnitOnTaxi("player")))
        or Plain(UnitIsDeadOrGhost("player")) then return end
    local exists = Plain(UnitExists("pet")) and true or false
    local dead = exists and Plain(UnitIsDead("pet")) and true or false

    local resting = IsResting and Plain(IsResting())
    if (not exists or dead) and not resting and self:IsEnabled("pet:summon", true) then
        local spell = self:PetSummonSpell()
        if spell then
            local r = { id = "pet:summon", label = dead and "Pet is dead" or "No pet", detail = "Missing" }
            if class == "HUNTER" then
                local ps = self.PET_SPELLS
                r.icon = SpellIcon(dead and ps.revive or ps.call)
                r.action = { macro = "/cast [@pet,dead] " .. ps.revive .. "; [nopet] " .. ps.call }
                r.clickText = "Click to cast " .. (dead and ps.revive or ps.call)
                r.detail = dead and "Your pet is dead" or "Your pet isn't out"
            else
                r.label = dead and "Demon is dead" or "No demon"
                r.icon = SpellIcon(spell)
                r.action = { spell = spell }
                r.detail = "Your demon isn't out"
            end
            list[#list + 1] = r
        end
    end

    if class ~= "HUNTER" then return end
    local foodName = self.char.petFood or ""
    local food = foodName ~= "" and self:FindBagItem(foodName) or nil
    local happiness = C_PetInfo and C_PetInfo.GetPetHappiness
    if exists and not dead and happiness and self:IsEnabled("pet:happy", true) then
        local ok, h = pcall(happiness)
        h = ok and Num(h) or nil
        if h and h < 3 then
            local r = { id = "pet:happy", label = "Pet is " .. (self.HAPPINESS[h] or "hungry"), icon = self.ICONS.happy,
                text = h == 1 and "!" or nil, urgentNow = h == 1,
                detail = "Feed your pet to make it happy again" }
            if food then
                r.icon = food.icon or r.icon
                r.action = { macro = "/cast " .. self.PET_SPELLS.feed .. "\n/use " .. food.name }
                r.clickText = "Click to feed it " .. food.name
            else
                r.action = { macro = "/cast " .. self.PET_SPELLS.feed }
                r.clickText = "Click to cast " .. self.PET_SPELLS.feed .. ", then click the food. Set a pet food in the options to feed in one click."
            end
            list[#list + 1] = r
        end
    end
    if foodName ~= "" and self:IsEnabled("pet:food", true) then
        local have = food and food.count or 0
        local min = self:ReagentMin("pet:food", self.PET_FOOD_DEFAULT_MIN)
        if have < min then
            list[#list + 1] = { id = "pet:food", label = "Pet food: " .. (food and food.name or foodName),
                icon = food and food.icon or self:ItemIconByName(foodName), text = have .. "/" .. min, low = true,
                detail = ("%d in your bags (want %d)"):format(have, min)
                    .. self:BankLine({ food and food.name or foodName }) }
        end
    end
end

-- Warlock: nobody in the group has a Soulstone
function TO:CheckSoulstone(list)
    if self:PlayerClass() ~= "WARLOCK" or not IsInGroup() then return end
    if not self:IsEnabled("soulstone", true) then return end
    if not self:WhereOK("soulstoneWhere") then return end
    local create = self:FirstKnown(self.SOULSTONE_SPELLS)
    if not create then return end
    local aura = self.AURAS.soulstone:lower()
    if self.buffs[aura] then return end
    local healer
    for _, u in ipairs((self:GroupUnits())) do
        local b = self:UnitBuffs(u)
        if not b then return end   -- hidden: can't tell, so don't nag
        if b[aura] then return end
        if not healer and Plain(UnitGroupRolesAssigned and UnitGroupRolesAssigned(u)) == "HEALER" then healer = u end
    end
    local r = { id = "soulstone", label = "Soulstone", icon = self.ICONS.soulstone,
        detail = "Nobody in your group has a Soulstone" }
    local stone = self:FindBagItem("Soulstone")
    if stone then
        local who = healer or "target"
        r.icon = stone.icon or r.icon
        r.action = { macro = "/use [@" .. who .. ",help,nodead] " .. stone.name }
        r.clickText = healer and ("Click to put " .. stone.name .. " on " .. (Str(UnitName(healer)) or "your healer"))
            or ("Click to use " .. stone.name .. " on your friendly target")
    else
        r.action = { spell = create }
        r.clickText = "Click to cast " .. create
        r.detail = r.detail .. "\nNo Soulstone in your bags"
    end
    list[#list + 1] = r
end

-- Resurrect: group members who are dead, out of combat. Click to bring back the next one
-- in range. (Rebirth isn't here: it's for fights, with a long cooldown and a reagent.)
TO.REZ_SPELLS = { PRIEST = "Resurrection", PALADIN = "Redemption", SHAMAN = "Ancestral Spirit" }

function TO:CheckResurrect(list)
    local spell = self.REZ_SPELLS[self:PlayerClass()]
    if not (spell and self:Knows(spell) and self:IsEnabled("rez", true)) then return end
    if Plain(UnitIsDeadOrGhost("player")) then return end
    local dead, target = {}, nil
    for _, u in ipairs((self:GroupUnits())) do
        local isDead = Plain(UnitIsDeadOrGhost(u)) == true and Plain(UnitIsConnected(u)) ~= false
            and not (UnitIsFeignDeath and Plain(UnitIsFeignDeath(u)))
        if isDead then
            dead[#dead + 1] = Str(UnitName(u)) or u
            if not target and InSpellRange(spell, u) then target = u end
        end
    end
    if #dead == 0 then return end
    local r = { id = "rez", label = "Resurrect", icon = SpellIcon(spell), text = tostring(#dead),
        detail = "Dead: " .. table.concat(dead, ", ") }
    if target then
        r.action = { spell = spell, unit = target }
        r.clickText = "Click to cast " .. spell .. " on " .. (Str(UnitName(target)) or "them")
        self:MarkMana(r, spell)
    else
        r.detail = r.detail .. "\nNobody dead is in range"
    end
    list[#list + 1] = r
end

-- Free bag slots (ordinary bags only, not quivers or soul bags)
function TO:FreeBagSlots()
    local free = 0
    for b = 0, NUM_BAG_SLOTS or 4 do
        local n, family = C_Container.GetContainerNumFreeSlots(b)
        n, family = Num(n), Num(family)
        if n and (not family or family == 0) then free = free + n end
    end
    return free
end

function TO:CheckBags(list)
    if not self:IsEnabled("bags", true) then return end
    local free = self:FreeBagSlots()
    local min = self:ReagentMin("bags", self.BAGS_DEFAULT_MIN)
    if free < min then
        list[#list + 1] = { id = "bags", label = "Bag space", icon = self.ICONS.bags, text = tostring(free),
            detail = ("%d free bag slots (want %d)"):format(free, min),
            urgentNow = free == 0, low = true }
    end
end

-- Mage: conjured water, food and mana gem. Click to conjure.
TO.CONJURES = {
    { key = "water", label = "Conjured water", spell = "Conjure Water", min = 20 },
    { key = "food",  label = "Conjured food",  spell = "Conjure Food",  min = 20 },
}
TO.MANA_GEMS = {   -- best first
    { spell = "Conjure Mana Ruby", item = "Mana Ruby" },
    { spell = "Conjure Mana Citrine", item = "Mana Citrine" },
    { spell = "Conjure Mana Jade", item = "Mana Jade" },
    { spell = "Conjure Mana Agate", item = "Mana Agate" },
}

-- How many conjured water (or food) you have, and one of them for the icon
function TO:ConjuredCount(key)
    local total, icon = 0, nil
    for key2, e in pairs(self.bag or {}) do
        if IsConjured(key2) then
            local water = key2:find("water", 1, true) ~= nil
            local gem = IsManaGem(key2)
            if (key == "water" and water) or (key == "food" and not water and not gem) then
                total = total + e.count
                icon = icon or e.icon
            end
        end
    end
    return total, icon
end

function TO:CheckConjures(list)
    if self:PlayerClass() ~= "MAGE" then return end
    for _, cj in ipairs(self.CONJURES) do
        local id = "conjure:" .. cj.key
        if self:Knows(cj.spell) and self:IsEnabled(id, true) then
            local have, icon = self:ConjuredCount(cj.key)
            local min = self:ReagentMin(id, cj.min)
            if have < min then
                list[#list + 1] = { id = id, label = cj.label, icon = icon or SpellIcon(cj.spell),
                    text = have .. "/" .. min, low = true, action = { spell = cj.spell },
                    detail = ("%d in your bags (want %d)"):format(have, min) }
            end
        end
    end
    if self:IsEnabled("conjure:gem", true) then
        for _, g in ipairs(self.MANA_GEMS) do
            if self:Knows(g.spell) then
                if not (self.bag and self.bag[g.item:lower()]) then
                    list[#list + 1] = { id = "conjure:gem", label = g.item, icon = SpellIcon(g.spell),
                        action = { spell = g.spell }, detail = "No " .. g.item .. " in your bags" }
                end
                break
            end
        end
    end
end

-- Healthstones: Warlocks make their own; everyone else is reminded in dungeons
-- when a Warlock is in the group
TO.HEALTHSTONE_SPELLS = { "Create Healthstone (Major)", "Create Healthstone (Greater)", "Create Healthstone",
    "Create Healthstone (Lesser)", "Create Healthstone (Minor)" }
TO.ICONS.healthstone = "Interface\\Icons\\INV_Stone_04"

function TO:CheckHealthstone(list)
    if self:FindBagItem("Healthstone") then return end
    if self:PlayerClass() == "WARLOCK" then
        local create = self:FirstKnown(self.HEALTHSTONE_SPELLS)
        if create and self:IsEnabled("healthstone", true) then
            list[#list + 1] = { id = "healthstone", label = "Healthstone", icon = SpellIcon(create),
                action = { spell = create }, detail = "No Healthstone in your bags" }
        end
        return
    end
    if not self:IsEnabled("healthstone", true) or not self:InInstance() then return end
    for _, u in ipairs((self:GroupUnits())) do
        local _, cls = UnitClass(u)
        if Str(cls) == "WARLOCK" then
            list[#list + 1] = { id = "healthstone", label = "Healthstone", icon = self.ICONS.healthstone,
                detail = "No Healthstone in your bags. Ask " .. (Str(UnitName(u)) or "your Warlock") .. " for one." }
            return
        end
    end
end

-- Well Fed: the stat buff from food. Click the icon to eat your stat food.
TO.WELL_FED_AURAS = { "well fed", "increased agility", "increased intellect", "increased stamina",
    "increased strength", "increased spirit", "mana regeneration" }
TO.EATING_AURAS = { "food", "food & drink", "refreshment" }

function TO:CheckWellFed(list)
    local id = "wellfed"
    if not self:IsEnabled(id, true) then return end
    if not self:WhereOK("wellFedWhere") then return end
    local buffs = self.buffs
    for _, a in ipairs(self.EATING_AURAS) do
        if buffs[a] then return end   -- eating right now
    end
    local left = LongestLeft(buffs, self.WELL_FED_AURAS)
    local warn = self:WarnSecs(id)
    if left and (left == 0 or left >= warn) then return end

    local food = self.char.auto.statfood
    local r = { id = id, label = "Well Fed", icon = self.ICONS.wellFed, warn = warn }
    if left then
        r.text = FormatTime(left)
        r.detail = "Runs out in " .. FormatTime(left)
        r.expires = left
    else
        r.detail = "Missing"
    end
    local e = food and self.bag and self.bag[food.name:lower()]
    if e then
        r.icon = e.icon or ItemIcon(e.id) or r.icon
        r.action = { use = "item:" .. e.id, useName = e.name }
        r.detail = r.detail .. "\nEat " .. e.name .. " (" .. e.count .. " in your bags)"
    else
        r.noItem = food and food.name or "stat food"
        if food then r.icon = ItemIcon(food.id) or r.icon end
        r.detail = r.detail .. "\nNo " .. r.noItem .. " in your bags" .. (food and self:BankLine({ food.name }) or "")
    end
    list[#list + 1] = r
end

-- Well-Rested: the experience bonus from resting in a Cozy Sleeping Bag. It stacks three
-- times (a minute of rest each) and lasts two hours whatever the stack. Only for those
-- carrying the bag, and not at the level cap, where there's no experience to gain.
TO.RESTED = { aura = "well-rested", item = "cozy sleeping bag", stacks = 3 }
function TO:CheckRested(list)
    local id = "rested"
    if not self:IsEnabled(id, true) then return end
    local e = self.bag and self.bag[self.RESTED.item]
    if not e then return end
    if self:AtLevelCap() then return end

    local max = self.RESTED.stacks
    local left = self.buffs[self.RESTED.aura]
    local stacks = left and self.buffStacks and self.buffStacks[self.RESTED.aura]
    if stacks and stacks < 1 then stacks = 1 end   -- having it at all is one stack
    local short = stacks and stacks < max
    local warn = self:WarnSecs(id)
    local running = left and left > 0 and left < warn
    if left and not short and not running then return end

    local r = { id = id, label = "Well-Rested", icon = e.icon or ItemIcon(e.id) or self.ICONS.unknown,
        action = { use = "item:" .. e.id, useName = e.name }, warn = warn }
    local lines = {}
    if not left then
        lines[#lines + 1] = "Missing"
    else
        if short then
            r.text = stacks .. "/" .. max
            lines[#lines + 1] = stacks .. " of " .. max .. " stacks"
        end
        if running then
            r.expires = left
            r.text = r.text or FormatTime(left)
            lines[#lines + 1] = "Runs out in " .. FormatTime(left)
        end
    end
    lines[#lines + 1] = "Rest in your " .. e.name .. ": a minute for each stack, up to " .. max
    r.detail = table.concat(lines, "\n")
    list[#list + 1] = r
end

-- Gathering tracking: Find Minerals (Mining) and Find Herbs (Herbalism). Forever shows
-- tracking on the minimap (C_Minimap), not as a buff. Reminded when you know one and
-- none of them is on, dungeons and raids included (they have nodes and herbs too).
TO.TRACKING = { id = "track", label = "Tracking", cast = { "Find Minerals", "Find Herbs" } }

-- Lowercase names of the minimap tracking types that are on (and your auras, in case a
-- client shows tracking as a buff). nil when the game can't tell us.
function TO:ActiveTracking()
    local on = {}
    for name in pairs(self.buffs or {}) do on[name] = true end
    if not (C_Minimap and C_Minimap.GetNumTrackingTypes and C_Minimap.GetTrackingInfo) then return on end
    local ok, n = pcall(C_Minimap.GetNumTrackingTypes)
    n = ok and Num(n) or 0
    for i = 1, n do
        local okInfo, info = pcall(C_Minimap.GetTrackingInfo, i)
        if okInfo and type(info) == "table" and not IsSecret(info.active) and info.active then
            local name = Str(info.name)
            if name then on[name:lower()] = true end
            local id = Num(info.spellID)
            local spellName = id and C_Spell and C_Spell.GetSpellName and Str(C_Spell.GetSpellName(id))
            if spellName then on[spellName:lower()] = true end
        end
    end
    return on
end

function TO:CheckTracking(list)
    local t = self.TRACKING
    if not self:IsEnabled(t.id, true) then return end
    local spell = self:BuffPreference(t)
    if not spell then return end
    local on = self:ActiveTracking()
    for _, name in ipairs(t.cast) do
        if on[name:lower()] then return end
    end
    list[#list + 1] = { id = t.id, label = spell, icon = SpellIcon(spell),
        detail = "Not tracking anything to gather", action = { spell = spell } }
end

-- The item to show and use for an auto-tracked slot: the tracked one while you
-- have any, otherwise the next best of that kind in your bags. (The tracked one
-- is still what gets restocked at a vendor.) Returns the bag entry, or nil.
function TO:AutoItemInBags(key, own)
    local a = self.char.auto[key]
    if not a then return nil end
    local e = self.bag[a.name:lower()]
    if e and e.count > 0 then return e end
    local alt = self.autoInBags and self.autoInBags[key]
    if alt and alt.count > 0 and not (own and own[alt.name:lower()]) then return alt, true end
    return nil
end

-- The conjured food or water a slot's click uses first, if you carry any (bag entry or nil)
function TO:ConjuredFirst(key)
    local e = self.CONJURED_FIRST[key] and self.conjuredInBags and self.conjuredInBags[key]
    if e and e.count > 0 and self.bag and self.bag[e.name:lower()] then return e end
    return nil
end

function TO:CheckAutoItems(list)
    local hasMana = self.MANA_CLASSES[self:PlayerClass()]
    local own = {}
    for _, c in ipairs(self.char.custom) do own[c.name:lower()] = true end
    for _, slot in ipairs(self.AUTO_SLOTS) do
        local a = self.char.auto[slot.key]
        local id = "auto:" .. slot.key
        -- Skip items you've also added yourself, so they don't show twice
        if a and (not slot.mana or hasMana) and self:IsEnabled(id, true) and not own[a.name:lower()] then
            local e, nextBest = self:AutoItemInBags(slot.key, own)
            local name = e and e.name or a.name
            local have = e and e.count or 0
            -- Others in your bags that are just as good count too
            local others = 0
            if e and e.id == a.id then
                others = math.max(0, ((self.autoHave and self.autoHave[slot.key]) or have) - have)
                have = have + others
            end
            local min = a.min or slot.min
            -- Conjured food or water goes first: it's free and it fades. The icon is
            -- then the conjured one, and its count is everything you can eat or drink.
            local cj = self:ConjuredFirst(slot.key)
            local bought = have
            local conj = cj and math.max(cj.count, (self.conjuredHave and self.conjuredHave[slot.key]) or 0) or 0
            have = have + conj
            local low = have < min
            if low or self.char.customAlways then
                local detail = low and (("%d in your bags (want %d)"):format(have, min) .. self:BankLine({ a.name }))
                    or ("%d in your bags. Topped off."):format(have)
                if cj then
                    detail = detail .. ("\n%d conjured, %d %s"):format(conj, bought, a.name)
                elseif others > 0 then
                    detail = detail .. "\n" .. others .. " of them are others just as good"
                end
                if nextBest and not cj then detail = detail .. "\nOut of " .. a.name .. ": this is the next best in your bags" end
                local r = { id = id, label = cj and cj.name or name,
                    icon = (cj and (cj.icon or ItemIcon(cj.id))) or (e and e.icon) or ItemIcon(e and e.id or a.id) or self:ItemIconByName(name),
                    text = have .. "/" .. min, low = low, stocked = not low, ownItem = true,
                    detail = detail .. "\nAuto-tracked: best " .. (slot.kind or slot.label:lower()) }
                if cj then r.detail = r.detail .. "\nConjured first: it's free and it fades" end
                if not e then
                    -- None of the kind left: greyed out, so it doesn't look like you carry it,
                    -- and Shift + right-click stops tracking it for good (TO:ForgetAuto)
                    r.forget = slot.key
                    if not cj then r.noItem = a.name end
                    r.detail = r.detail .. "\nOut of " .. a.name .. (slot.notSold and ". Get more" or ". Buy more")
                        .. ", or Shift + right-click to stop tracking it"
                end
                local use = cj or e
                if use then
                    r.action = { use = "item:" .. use.id, useName = use.name }
                    -- Lights up when your health (food) or mana (water) is low: see UpdateGlows
                    if self.char.glowLow then r.glow = self.GLOW_SLOTS[slot.key] end
                end
                list[#list + 1] = r
            end
        end
    end
end

---------------------------------------------------------------------------
-- Your characters: each one's settings are kept in the account-wide save too,
-- so another character can copy them.
---------------------------------------------------------------------------
TO.COPY_FIELDS = { "checks", "checksOutside", "splitProfiles", "prefs", "mins", "weapon", "custom",
    "customAlways", "statFocus", "wellFedWhere", "elixirs", "elixirWhere",
    "soulstoneWhere", "petFood", "blessings", "wholeRaid", "restockAtVendor", "repairAtVendor",
    "partyExpiring", "groupBuffs", "thornsTankOnly", "bankRestock", "warn", "glowLow",
    "whisperOffer", "offerMessage", "askBuffs", "askMessage" }

local function DeepCopy(v)
    if type(v) ~= "table" then return v end
    local t = {}
    for k, x in pairs(v) do t[k] = DeepCopy(x) end
    return t
end

function TO:CharacterKey()
    local name = Str(UnitName("player")) or "?"
    local realm = GetRealmName and Str(GetRealmName()) or nil
    return realm and (name .. " - " .. realm) or name
end

function TO:RegisterCharacter()
    self.db.chars = self.db.chars or {}
    -- The same table as this character's own save, so it's always current
    self.db.chars[self:CharacterKey()] = { class = self:PlayerClass(), settings = self.char }
end

-- Other characters you've logged in with, sorted by name
function TO:OtherCharacters()
    local out, me = {}, self:CharacterKey()
    for key, info in pairs(self.db.chars or {}) do
        if key ~= me and type(info) == "table" and type(info.settings) == "table" then
            out[#out + 1] = { key = key, class = info.class }
        end
    end
    table.sort(out, function(a, b) return a.key < b.key end)
    return out
end

function TO:CopySettingsFrom(key)
    local info = self.db.chars and self.db.chars[key]
    if not info or type(info.settings) ~= "table" or key == self:CharacterKey() then return false end
    for _, field in ipairs(self.COPY_FIELDS) do
        local v = info.settings[field]
        if self.WHERE_OLD[field] then v = self.WhereSetting(info.settings, field) end   -- saved before 1.20.0
        if v ~= nil then self.char[field] = DeepCopy(v) end
    end
    self.char.statFocus = DeepCopy(info.settings.statFocus)   -- Automatic (nil) copies too
    -- Their Min counts for food, water and potions; the items are re-picked from your bags
    local mins = DeepCopy(info.settings.autoMins) or {}
    for slot, a in pairs(info.settings.auto or {}) do
        if type(a) == "table" and a.min and mins[slot] == nil then mins[slot] = a.min end
    end
    self.char.autoMins = mins
    self.char.auto, self.char.statBasis = {}, nil
    self:RequestUpdate()
    return true
end

---------------------------------------------------------------------------
-- Restocking at vendors: what you're short on, matched against what the vendor sells
---------------------------------------------------------------------------
-- { names = { ... }, need = n, label = } for every enabled item below its Min
function TO:RestockNeeds()
    local out = {}
    local function add(names, have, min, label, partial)
        if min and have < min then out[#out + 1] = { names = names, need = min - have, label = label, partial = partial } end
    end
    -- Restocking is getting ready for dungeons, so the dungeon set of checks is used
    local function on(id, default) return self:IsEnabled(id, default, false) end
    local class = self:PlayerClass()
    for _, rg in ipairs(self.CLASS_REAGENTS[class] or {}) do
        local id = "reagent:" .. rg.id
        if on(id, true) and self:FirstKnown(rg.requires) then
            -- Multi-rank reagents: buy the one your best known rank uses
            local items, buy = self:ReagentItems(rg)
            local names = rg.buy and { buy } or rg.items
            add(names, (self:BagCount(items)), self:ReagentMin(id, rg.min), rg.label)
            if out[#out] and out[#out].label == rg.label then out[#out].any = items end   -- any usable rank, from the bank
        end
    end
    local own = {}
    for _, c in ipairs(self.char.custom) do own[c.name:lower()] = true end
    local hasMana = self.MANA_CLASSES[class]
    for _, slot in ipairs(self.AUTO_SLOTS) do
        local a = self.char.auto[slot.key]
        if a and (not slot.mana or hasMana) and on("auto:" .. slot.key, true) and not IsConjured(a.name)
            and not own[a.name:lower()] then
            local before = #out
            local have = (self:BagCount({ a.name }))
            if have > 0 then have = math.max(have, (self.autoHave and self.autoHave[slot.key]) or 0) end
            add({ a.name }, have, a.min or slot.min, a.name)
            -- The vendor may sell a better one of the kind: see RestockPlan
            if out[before + 1] then
                out[before + 1].slot, out[before + 1].score, out[before + 1].min = slot.key, a.score, a.min or slot.min
            end
        end
    end
    for _, c in ipairs(self.char.custom) do
        if on("custom:" .. c.name:lower(), true) then
            add({ c.name }, (self:BagCount({ c.name })), c.min, c.name)
        end
    end
    local ammo = Num(GetInventoryItemID("player", 0))
    if ammo and on("ammo", self.AMMO_CLASSES[class] == true) then
        local name = ItemName(ammo)
        if name then
            add({ name }, Num(GetInventoryItemCount("player", 0)) or 0, self:ReagentMin("ammo", self.AMMO_DEFAULT_MIN), name)
        end
    end
    local food = self.char.petFood or ""
    if class == "HUNTER" and food ~= "" and on("pet:food", true) then
        local e = self:FindBagItem(food)
        add({ e and e.name or food }, e and e.count or 0, self:ReagentMin("pet:food", self.PET_FOOD_DEFAULT_MIN),
            e and e.name or food, not e)
    end
    return out
end

-- The item ID of what a vendor sells in a slot (nil if the game won't say)
local function MerchantItemID(index)
    if GetMerchantItemID then
        local ok, id = pcall(GetMerchantItemID, index)
        id = ok and Num(id) or nil
        if id then return id end
    end
    if GetMerchantItemLink then
        local ok, link = pcall(GetMerchantItemLink, index)
        link = ok and Str(link) or nil
        return link and tonumber(link:match("item:(%d+)")) or nil
    end
    return nil
end

-- What this vendor sells: list of { index, name, price, stack, available, icon, id }
function TO:MerchantItems()
    local items = {}
    local n = Num(GetMerchantNumItems and GetMerchantNumItems()) or 0
    for i = 1, n do
        local info = C_MerchantFrame.GetItemInfo(i)
        if type(info) == "table" then
            local name, price = Str(info.name), Num(info.price)
            if name and price and not Plain(info.hasExtendedCost) and Plain(info.isPurchasable) ~= false then
                items[#items + 1] = { index = i, name = name, price = price,
                    stack = math.max(1, Num(info.stackCount) or 1),
                    available = Num(info.numAvailable) or -1, icon = info.texture, id = MerchantItemID(i) }
            end
        end
    end
    return items
end

-- The best item this vendor sells for a slot (food, water, ...) that you can use: the
-- one that restores the most, and of several just as good, the one you carry (`mine`).
-- Nothing if it's worse than what you last carried. Returns the item and its score.
function TO:BestSold(merchant, slot, atLeast, own, mine)
    local level = Num(UnitLevel("player")) or 60
    mine = mine and mine:lower()
    local best, bestScore
    for _, m in ipairs(merchant) do
        local k = m.id and not IsConjured(m.name) and not (own and own[m.name:lower()]) and self:ItemKind(m.id)
        local score = k and k.level <= level and self:AutoScore(slot, k) or nil
        if score and (not atLeast or score >= atLeast) then
            local wins = not bestScore or score > bestScore
            if not wins and score == bestScore and best.name:lower() ~= mine then
                wins = m.name:lower() == mine or m.id > best.id
            end
            if wins then best, bestScore = m, score end
        end
    end
    return best, bestScore
end

-- Rows to buy: { index, name, lots, count, cost, stack, icon }
function TO:RestockPlan()
    local merchant = self:MerchantItems()
    local byName = {}
    for _, m in ipairs(merchant) do byName[m.name:lower()] = byName[m.name:lower()] or m end
    local plan, used = {}, {}
    local own = {}
    for _, c in ipairs(self.char.custom) do own[c.name:lower()] = true end
    for _, need in ipairs(self:RestockNeeds()) do
        local m
        -- Food, water, bandages and potions: the best of the kind this vendor sells. One
        -- under another name that's just as good as yours makes up what you're short (the
        -- two are counted together). A better one is bought up to your Min, since it takes
        -- the slot over.
        if need.slot then
            local score
            m, score = self:BestSold(merchant, need.slot, need.score, own, need.names[1])
            if m and m.name:lower() ~= need.names[1]:lower() then
                if need.score and score == need.score then
                    need = { names = { m.name }, need = need.need, label = m.name }
                else
                    need = { names = { m.name }, need = need.min - (self:BagCount({ m.name })), label = m.name }
                end
                if need.need <= 0 then m = nil end
            end
        end
        for _, n in ipairs(need.names) do
            if m then break end
            m = byName[n:lower()]
        end
        if not m and need.partial then   -- pet food typed as part of a name
            local text = need.names[1]:lower()
            for _, x in ipairs(merchant) do
                if x.name:lower():find(text, 1, true) then m = x break end
            end
        end
        if m and not used[m.index] then
            used[m.index] = true
            local lots = math.ceil(need.need / m.stack)
            if m.available >= 0 then lots = math.min(lots, m.available) end
            if lots > 0 then
                plan[#plan + 1] = { index = m.index, name = m.name, lots = lots, count = lots * m.stack,
                    cost = lots * m.price, stack = m.stack, icon = m.icon }
            end
        end
    end
    return plan
end

-- Buys the rows (a click on the Restock button). Stacked goods (like arrows sold
-- 200 at a time) are bought one stack per call; single items in batches.
function TO:BuyRestock(plan)
    local money = Num(GetMoney and GetMoney()) or 0
    local bought, skipped = {}, {}
    for _, row in ipairs(plan) do
        if row.skip then   -- luacheck: ignore 542 (unticked: nothing to buy)
        elseif row.cost > money then
            skipped[#skipped + 1] = row.name
        else
            if row.stack == 1 then
                local left = row.lots
                local max = Num(GetMerchantItemMaxStack and GetMerchantItemMaxStack(row.index)) or 20
                max = math.max(1, max)
                while left > 0 do
                    local q = math.min(left, max)
                    BuyMerchantItem(row.index, q)
                    left = left - q
                end
            else
                for _ = 1, row.lots do BuyMerchantItem(row.index) end
            end
            money = money - row.cost
            bought[#bought + 1] = row.count .. " " .. row.name
        end
    end
    if #bought > 0 then Print("bought " .. table.concat(bought, ", ") .. ".") end
    if #skipped > 0 then Print("not enough money for " .. table.concat(skipped, ", ") .. ".") end
    return bought, skipped
end

function TO:ItemIconByName(name)
    local icon = C_Item.GetItemIconByID(name)
    if not IsSecret(icon) and icon then return icon end
    return self.ICONS.unknown
end

function TO:CheckAmmo(list)
    local id = "ammo"
    if not self:IsEnabled(id, self.AMMO_CLASSES[self:PlayerClass()] == true) then return end
    local ammo = Num(GetInventoryItemID("player", 0))
    if not ammo then return end
    local have = Num(GetInventoryItemCount("player", 0)) or 0
    local min = self:ReagentMin(id, self.AMMO_DEFAULT_MIN)
    if have < min then
        local name = ItemName(ammo)
        list[#list + 1] = { id = id, label = "Ammo", icon = ItemIcon(ammo) or self.ICONS.ammo,
            text = tostring(have), detail = ("%d left (want %d)"):format(have, min) .. (name and self:BankLine({ name }) or "") }
    end
end

function TO:LowestDurability()
    local lowest
    for slot = 1, 18 do
        local cur, max = GetInventoryItemDurability(slot)
        cur, max = Num(cur), Num(max)
        if cur and max and max > 0 then
            local pct = cur / max * 100
            if not lowest or pct < lowest then lowest = pct end
        end
    end
    return lowest
end

function TO:CheckDurability(list)
    if not self:IsEnabled("durability", true) then return end
    local pct = self:LowestDurability()
    if pct and pct < self.db.durabilityPct then
        list[#list + 1] = { id = "durability", label = "Repair", icon = self.ICONS.durability,
            text = math.floor(pct) .. "%", detail = ("Your most worn item is at %d%%"):format(math.floor(pct)) }
    end
end

-- Reads the game and returns every reminder. Only called out of combat, when your
-- own buffs and bags are readable.
function TO:BuildReminders()
    self:ScanBuffs()
    -- Your buffs haven't been readable yet this session: nothing to go on
    if not self.buffs then return self.reminders or {} end
    self:ScanBags()
    local list = {}
    self.unitBuffs = {}   -- each group member's buffs are read once for all the checks below
    self:UpdateAutoItems()
    -- Row 1: buffs
    self:CheckBuffs(list)
    self:CheckWrongBuffs(list)
    self:CheckPartyBuffs(list)
    self:CheckPartyBlessings(list)
    self:CheckAskBuffs(list)
    self:CheckWeapons(list)
    self:CheckWellFed(list)
    self:CheckRested(list)
    self:CheckTracking(list)
    self:CheckElixirs(list)
    self:CheckPet(list)
    self:CheckSoulstone(list)
    self:CheckResurrect(list)
    -- Row 2: things to top off
    self:CheckReagents(list)
    self:CheckConjures(list)
    self:CheckHealthstone(list)
    self:CheckAutoItems(list)
    self:CheckAmmo(list)
    self:CheckBags(list)
    self:CheckDurability(list)
    self.unitBuffs = nil
    return self:WithoutSnoozed(list)
end

---------------------------------------------------------------------------
-- Snooze: Shift + right-click a reminder to hide it for a while (10 minutes, or until a
-- loading screen or a new zone, whichever comes first). Not saved.
---------------------------------------------------------------------------
TO.SNOOZE_SECS = 600
TO.snoozed = {}

function TO:Snooze(r)
    if not (r and r.id) then return end
    self.snoozed[r.id] = GetTime() + self.SNOOZE_SECS
    Print(r.label .. " hidden for 10 minutes, or until you change zone. /topoff unhide brings it back.")
    self:RequestSoonUpdate()
end

-- An auto slot you've run out of: stop tracking its item (your Min is kept for the next
-- one). The next food, water or potion of that kind you carry is picked as usual.
function TO:ForgetAuto(key)
    local a = self.char.auto[key]
    if not a then return end
    if a.min then self.char.autoMins[key] = a.min end
    self.char.auto[key] = nil
    Print(a.name .. " is no longer tracked. The next one of its kind you carry is.")
    self:RequestSoonUpdate()
end

function TO:ClearSnoozes()
    if next(self.snoozed) == nil then return false end
    self.snoozed = {}
    self:RequestSoonUpdate()
    return true
end

function TO:WithoutSnoozed(list)
    if next(self.snoozed) == nil then return list end
    local now, out = GetTime(), {}
    for id, untilTime in pairs(self.snoozed) do
        if now >= untilTime then self.snoozed[id] = nil end
    end
    for _, r in ipairs(list) do
        if not self.snoozed[r.id] then out[#out + 1] = r end
    end
    return out
end

---------------------------------------------------------------------------
-- Skin helpers (plain textures, so they work without Backdrop templates)
---------------------------------------------------------------------------
function TO:AddBorder(f, color, size)
    size = size or 1
    local edges = {
        { "TOPLEFT", "TOPRIGHT", nil, size },
        { "BOTTOMLEFT", "BOTTOMRIGHT", nil, size },
        { "TOPLEFT", "BOTTOMLEFT", size, nil },
        { "TOPRIGHT", "BOTTOMRIGHT", size, nil },
    }
    f.borders = {}
    for _, e in ipairs(edges) do
        local t = f:CreateTexture(nil, "BORDER")
        t:SetColorTexture(color[1], color[2], color[3], 1)
        t:SetPoint(e[1])
        t:SetPoint(e[2])
        if e[3] then t:SetWidth(e[3]) else t:SetHeight(e[4]) end
        table.insert(f.borders, t)
    end
end

---------------------------------------------------------------------------
-- Reminder icons
---------------------------------------------------------------------------
local function Button_OnEnter(self)
    local r = self.reminder
    if not r then return end
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:AddLine(r.label, unpack(TO.COLORS.gold))
    if r.detail then GameTooltip:AddLine(r.detail, 1, 1, 1, true) end
    if r.clickText then
        GameTooltip:AddLine(r.clickText, 0.4, 1, 0.4)
    elseif r.action and r.action.spell then
        GameTooltip:AddLine("Click to cast " .. r.action.spell, 0.4, 1, 0.4)
    elseif r.action and r.action.use then
        GameTooltip:AddLine("Click to use " .. r.action.useName, 0.4, 1, 0.4)
    elseif r.action and r.action.item then
        GameTooltip:AddLine("Click to use " .. r.action.item .. " on your " ..
            (r.action.slot == 17 and "off hand" or "main hand"), 0.4, 1, 0.4)
    end
    if r.whisper and #r.whisper > 0 then
        local n = #r.whisper
        GameTooltip:AddLine("Ctrl + click to whisper " .. (n == 1 and (Str(UnitName(r.whisper[1].unit)) or "them")
            or ("the " .. n .. " who need it")) .. ": "
            .. TO:WhisperText("offerMessage", TO.OFFER_MESSAGE, r.whisper[1].buff, "Name"), 0.4, 1, 0.4, true)
    end
    if r.forget and self.snoozable then
        GameTooltip:AddLine("Shift + right-click to stop tracking it", 0.6, 0.6, 0.6)
    elseif r.id and self.snoozable then
        GameTooltip:AddLine("Shift + right-click to hide it for 10 minutes", 0.6, 0.6, 0.6)
    end
    GameTooltip:Show()
end

function TO:CreateButton(i)
    local b = self:NewIconButton("ToppedOffForeverButton" .. i, self.bar)
    -- Food and water light up when your health or mana is low (UpdateGlows)
    b.glow = b:CreateTexture(nil, "OVERLAY")
    b.glow:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
    b.glow:SetBlendMode("ADD")
    b.glow:SetVertexColor(0.45, 1, 0.45)
    b.glow:SetAlpha(0)
    -- Shift + right-click hides the reminder for a while instead of casting (an empty
    -- attribute is Blizzard's "do nothing", so the secure click skips it). A plain
    -- right-click casts or uses, like a left-click.
    b:SetAttribute("shift-type2", "")
    b.snoozable = true
    -- Ctrl + click whispers (party buffs and blessings with whispers on: their "ctrl-type"
    -- is empty too, so it doesn't cast), and a click on an "Ask for" icon asks
    b:SetScript("PostClick", function(btn, button, down)
        if down then return end
        local r = btn.reminder
        if button == "RightButton" and IsShiftKeyDown() then
            if r and r.forget then TO:ForgetAuto(r.forget) else TO:Snooze(r) end
        elseif r and r.whisper and IsControlKeyDown() then
            TO:WhisperNeeded(r)
        elseif r and r.ask then
            TO:AskFor(r)
        end
    end)
    self.buttons[i] = b
    return b
end

-- A clickable icon (secure, so it can cast or use items): icon, border, count text
function TO:NewIconButton(name, parent)
    local b = CreateFrame("Button", name, parent, "SecureActionButtonTemplate")
    -- Register for both up and down: the secure template acts on only one of them,
    -- chosen by the "Cast action keybinds on key down" setting. With only "AnyUp",
    -- nothing happens when that setting is on.
    b:RegisterForClicks("AnyUp", "AnyDown")
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    b.border = b:CreateTexture(nil, "BACKGROUND")
    b.border:SetPoint("TOPLEFT", -1, 1)
    b.border:SetPoint("BOTTOMRIGHT", 1, -1)
    local gd = self.COLORS.border
    b.border:SetColorTexture(gd[1], gd[2], gd[3], 1)
    b.text = b:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    b.text:SetPoint("BOTTOMLEFT", 1, 2)
    b.text:SetPoint("BOTTOMRIGHT", -1, 2)
    b.text:SetJustifyH("CENTER")
    b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    b:SetScript("OnEnter", Button_OnEnter)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:Hide()
    return b
end

-- Secure attributes for a reminder. Casts on yourself, or uses the item on the weapon.
function TO:ActionAttributes(r)
    local a = r.action
    if a and a.macro then
        return { type = "macro", macrotext = a.macro }
    elseif a and a.spell then
        return { type = "spell", spell = a.spell, unit = a.unit or "player" }
    elseif a and a.item then
        return { type = "macro", macrotext = "/use " .. a.item .. "\n/use " .. a.slot }
    elseif a and a.use then
        return { type = "item", item = a.use, unit = "player" }
    end
    return { type = nil }
end

function TO:ApplyButton(b, r)
    b.reminder = r
    local attrs = self:ActionAttributes(r)
    b:SetAttribute("type", attrs.type)
    b:SetAttribute("spell", attrs.spell)
    b:SetAttribute("unit", attrs.unit)
    b:SetAttribute("macrotext", attrs.macrotext)
    b:SetAttribute("item", attrs.item)
    b:SetAttribute("ctrl-type1", r.whisper and "" or nil)
    b:SetAttribute("ctrl-type2", r.whisper and "" or nil)
    b.icon:SetTexture(r.icon or self.ICONS.unknown)
    if b.icon.SetDesaturated then
        b.icon:SetDesaturated(r.noItem ~= nil or r.noMana == true or r.outOfRange == true)
    end
    b.text:SetText(r.text or "")
    -- Running out: orange border at the warning time, red in its last 20%
    local warn = r.warn or self:WarnSecs(nil)
    local color, thick = self.COLORS.border, 1
    if r.urgentNow then
        color, thick = self.COLORS.urgent, 3
    elseif r.expires and r.expires > 0 then
        if r.expires <= warn * self.URGENT_SHARE then
            color, thick = self.COLORS.urgent, 3
        else
            color, thick = self.COLORS.expiring, 3
        end
    end
    b.border:SetColorTexture(color[1], color[2], color[3], 1)
    b.border:ClearAllPoints()
    b.border:SetPoint("TOPLEFT", -thick, thick)
    b.border:SetPoint("BOTTOMRIGHT", thick, -thick)
    b.urgency = (color == self.COLORS.urgent and "urgent") or (color == self.COLORS.expiring and "expiring") or nil
    -- Your own items: red count when you're low; dimmed with a white count when
    -- they're only shown for quick use (topped off)
    if r.low then b.text:SetTextColor(1, 0.35, 0.3) else b.text:SetTextColor(1, 1, 1) end
    b.icon:SetAlpha(r.stocked and self.STOCKED_ALPHA or 1)
end

-- Where a row of n icons starts in a frame this wide, by "Icon alignment": 0 for Left
-- (the default, and anything unknown), half the spare room for Center, all of it for
-- Right. Whole pixels, so icons stay sharp.
function TO:RowOffset(width, n, size, gap)
    local align = self.db.iconAlign
    if (align ~= "center" and align ~= "right") or n < 1 then return 0 end
    local spare = math.max(0, width - (n * (size + gap) - gap))
    if align == "right" then return spare end
    return math.floor(spare / 2)
end

-- Places the icons in a row. Must run out of combat (the icons are secure buttons).
-- True when a reminder in the list is something missing or running out, not just an
-- item shown because "always show" is on
function TO:AnyMissing(list)
    for _, r in ipairs(list) do
        if not r.stocked then return true end
    end
    return false
end

function TO:Layout(list)
    if InCombatLockdown() then self.dirty = true return end
    local size, gap = self.db.iconSize, 4
    local shownList = list
    if self.db.onlyInInstance and not self:InInstance() then shownList = {} end
    if self.db.hideWhenTopped and not self:AnyMissing(shownList) then shownList = {} end

    -- Row 1: buffs (class buffs, weapon enhancements, Well Fed).
    -- Row 2: things to top off (reagents, ammo, food, water, potions, repair).
    -- A thin gold divider sits between the rows when both have icons.
    local top, bottom = {}, {}
    for _, r in ipairs(shownList) do
        if self:IsBuffReminder(r) then top[#top + 1] = r else bottom[#bottom + 1] = r end
    end
    shownList = {}
    for _, r in ipairs(top) do shownList[#shownList + 1] = r end
    for _, r in ipairs(bottom) do shownList[#shownList + 1] = r end
    -- Each group wraps after "Icons per row"
    local perRow = math.max(1, self.db.iconsPerRow or 8)
    local lines = {}
    local function addGroup(group)
        for i = 1, #group, perRow do
            local line = {}
            for j = i, math.min(i + perRow - 1, #group) do line[#line + 1] = group[j] end
            lines[#lines + 1] = line
        end
    end
    addGroup(top)
    local split = (#top > 0 and #bottom > 0) and #lines or nil   -- divider after this line
    addGroup(bottom)

    -- The divider: a bold gold bar with a dark edge above and below, running
    -- the full width of the frame like the header's bottom line
    if not self.divider then
        local d = self.bar:CreateTexture(nil, "ARTWORK")
        local g = self.COLORS.border
        d:SetColorTexture(g[1], g[2], g[3], 1)
        d:SetHeight(self.DIVIDER_THICKNESS)
        d.edges = {}
        for i = 1, 2 do
            local e = self.bar:CreateTexture(nil, "BORDER")
            e:SetColorTexture(0, 0, 0, 0.8)
            e:SetHeight(1)
            d.edges[i] = e
        end
        self.divider = d
    end
    -- The frame is as wide as its longest row (at least two icons and the header).
    -- Shorter rows start at the left, or sit in the middle or at the right (RowOffset).
    local cols = 0
    for _, line in ipairs(lines) do cols = math.max(cols, #line) end
    local slots = math.max(cols, self.MIN_SLOTS)
    local width = math.max(slots * (size + gap) - gap, self.HEADER_MIN_WIDTH)
    local idx, y = 0, 0
    for n, line in ipairs(lines) do
        local x0 = self:RowOffset(width, #line, size, gap)
        for col, r in ipairs(line) do
            idx = idx + 1
            local b = self.buttons[idx] or self:CreateButton(idx)
            self:ApplyButton(b, r)
            b:SetSize(size, size)
            local g = math.floor(size * 0.36)   -- the border texture's glow sits outside its middle
            b.glow:ClearAllPoints()
            b.glow:SetPoint("TOPLEFT", -g, g)
            b.glow:SetPoint("BOTTOMRIGHT", g, -g)
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", self.bar, "TOPLEFT", x0 + (col - 1) * (size + gap), y)
            b:Show()
        end
        if n < #lines then
            if n == split then
                self.divider.y = y - size - math.floor((self.DIVIDER_SPACE - self.DIVIDER_THICKNESS) / 2)
                y = y - size - self.DIVIDER_SPACE
            else
                y = y - size - gap
            end
        end
    end
    local height = #lines > 0 and (-y + size) or size
    local d = self.divider
    d:ClearAllPoints()
    for _, e in ipairs(d.edges) do e:ClearAllPoints() end
    if split then
        local inset = self.FRAME_PAD - 1   -- reach the frame's border on both sides
        d:SetPoint("TOPLEFT", self.bar, "TOPLEFT", -inset, d.y)
        d:SetPoint("TOPRIGHT", self.bar, "TOPRIGHT", inset, d.y)
        d.edges[1]:SetPoint("BOTTOMLEFT", d, "TOPLEFT")
        d.edges[1]:SetPoint("BOTTOMRIGHT", d, "TOPRIGHT")
        d.edges[2]:SetPoint("TOPLEFT", d, "BOTTOMLEFT")
        d.edges[2]:SetPoint("TOPRIGHT", d, "BOTTOMRIGHT")
        d:Show()
        for _, e in ipairs(d.edges) do e:Show() end
    else
        d:Hide()
        for _, e in ipairs(d.edges) do e:Hide() end
    end
    for i = #shownList + 1, #self.buttons do
        local b = self.buttons[i]
        b.reminder = nil
        b:SetAttribute("type", nil)
        b:Hide()
    end
    -- Always room for at least two icons, so the frame keeps one tidy size and only
    -- grows once a third reminder shows up. A second row makes it taller.
    self.main:SetSize(width, height)
    self.mainSize = { width, height }   -- the combat bar keeps this size
    self.bar:SetAllPoints(self.main)
    self.bar:SetShown(#shownList > 0)
    self.shownCount = #shownList
    self:UpdateGlows()
    self:UpdateHeader()
    -- In case the position couldn't be read at login yet
    if self.char.point[1] ~= "TOPLEFT" then self:PinTopLeft() end
    self:LayoutCombatBar()
end

---------------------------------------------------------------------------
-- Low health or mana: your food and water icons light up, so after a fight the next
-- click is the one you need. Forever hides your health and mana from addons, so the
-- game works out the glow itself: a curve turns the hidden percentage into the glow's
-- strength (full below half, none from 70% up), and only the texture ever sees it.
---------------------------------------------------------------------------
TO.GLOW_SLOTS = { food = "health", water = "mana" }
TO.GLOW_POINTS = { { 0, 1 }, { 0.5, 1 }, { 0.7, 0 }, { 1, 0 } }
TO.DRINKING_AURAS = { "drink", "food & drink", "refreshment" }
local POWER_MANA = 0   -- Enum.PowerType.Mana

local function GlowCurve()
    if TO.glowCurve ~= nil then return TO.glowCurve or nil end
    TO.glowCurve = false
    if not (C_CurveUtil and C_CurveUtil.CreateCurve) then return nil end
    local ok, curve = pcall(C_CurveUtil.CreateCurve)
    if not ok or not curve then return nil end
    for _, p in ipairs(TO.GLOW_POINTS) do pcall(curve.AddPoint, curve, p[1], p[2]) end
    TO.glowCurve = curve
    return curve
end

-- How strongly an icon glows: the curve's result for your health or mana (a hidden
-- value the texture can take), or 0 when the game can't say or you're eating already
function TO:GlowAlpha(kind)
    local curve = GlowCurve()
    if not curve then return 0 end
    local busy = kind == "mana" and self.DRINKING_AURAS or self.EATING_AURAS
    for _, a in ipairs(busy) do
        if self.buffs and self.buffs[a] then return 0 end
    end
    local ok, v
    if kind == "health" and UnitHealthPercent then
        ok, v = pcall(UnitHealthPercent, "player", true, curve)
    elseif kind == "mana" and UnitPowerPercent then
        ok, v = pcall(UnitPowerPercent, "player", POWER_MANA, false, curve)
    end
    if ok then return v end   -- hidden: never compared or tested, only handed to the texture
    return 0
end

function TO:UpdateGlows()
    for _, b in ipairs(self.buttons or {}) do
        if b.glow then
            local kind = b.reminder and b.reminder.glow
            local alpha = 0
            if kind then alpha = self:GlowAlpha(kind) end
            if not pcall(b.glow.SetAlpha, b.glow, alpha) then b.glow:SetAlpha(0) end
        end
    end
end

---------------------------------------------------------------------------
-- Combat bar: while the reminders hide in combat, your healing and mana potions,
-- mana gem, Demonic Rune, Healthstone and bandage stay on screen in one row where the reminders were.
-- Its icons are set up before combat (WoW doesn't allow it during combat); the
-- counts and cooldowns keep updating in combat.
---------------------------------------------------------------------------
TO.COMBAT_SLOTS = {
    { key = "healing", label = "Healing potion" },
    { key = "mana", label = "Mana potion", mana = true },
    { key = "managem", label = "Mana gem", mana = true },
    { key = "rune", label = "Demonic Rune", mana = true },
    { key = "healthstone", label = "Healthstone" },
    { key = "bandage", label = "Bandage" },
}

function TO:BuildCombatBar()
    local pad, headerH = self.FRAME_PAD, self.HEADER_HEIGHT
    local f = CreateFrame("Frame", "ToppedOffForeverCombatBar", UIParent, "SecureHandlerStateTemplate")
    f:SetPoint("TOPLEFT", self.main, "TOPLEFT")
    f:SetSize(self.db.iconSize, self.db.iconSize)
    local box = CreateFrame("Frame", nil, f)
    box:SetPoint("TOPLEFT", f, "TOPLEFT", -pad, pad + headerH)
    box:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", pad, -pad)
    box:SetFrameLevel(f:GetFrameLevel())
    box:EnableMouse(false)
    T.Panel(box, 0.85)
    self:NewHeaderStrip(box)
    f.box = box
    f.buttons = {}
    f:Hide()
    self.combat = f
end

-- Your combat items in your bags right now, in a fixed order
function TO:CombatItems()
    local items = {}
    local hasMana = self.MANA_CLASSES[self:PlayerClass()]
    for _, slot in ipairs(self.COMBAT_SLOTS) do
        local e
        if slot.key == "healthstone" then
            e = self:FindBagItem("Healthstone")
        elseif slot.key == "managem" then
            for _, g in ipairs(self.MANA_GEMS) do   -- best first
                e = self.bag and self.bag[g.item:lower()]
                if e then break end
            end
        elseif not slot.mana or hasMana then
            e = self:AutoItemInBags(slot.key)
        end
        if e and e.count > 0 then
            items[#items + 1] = { slot = slot, id = e.id, name = e.name, icon = e.icon, count = e.count }
        end
    end
    -- Your equipped ammo, when the ammo check is on and you're below your minimum.
    -- The bar can only change out of combat, so ammo that runs low mid-fight
    -- joins it from the next fight (the reminder shows it as soon as combat ends).
    local ammo = self:IsEnabled("ammo", self.AMMO_CLASSES[self:PlayerClass()] == true)
        and Num(GetInventoryItemID("player", 0))
    local ammoCount = ammo and Num(GetInventoryItemCount("player", 0)) or 0
    if ammo and ammoCount < self:ReagentMin("ammo", self.AMMO_DEFAULT_MIN) then
        items[#items + 1] = { slot = { label = "Ammo", ammo = true }, id = ammo, name = ItemName(ammo) or "Ammo",
            icon = ItemIcon(ammo) or self.ICONS.ammo, count = ammoCount }
    end
    -- Your own items marked "In combat" (Supplies tab), in your list's order
    local seen = {}
    for _, it in ipairs(items) do seen[it.id] = true end
    for _, c in ipairs(self.char.custom) do
        local e = c.combat and self.bag and self.bag[c.name:lower()]
        if e and e.count > 0 and not seen[e.id] then
            seen[e.id] = true
            items[#items + 1] = { slot = { label = "Your item" }, id = e.id, name = e.name, icon = e.icon, count = e.count }
        end
    end
    return items
end

function TO:CombatButton(i)
    local f = self.combat
    if f.buttons[i] then return f.buttons[i] end
    local b = self:NewIconButton("ToppedOffForeverCombatButton" .. i, f)
    b.cooldown = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
    b.cooldown:SetAllPoints()
    -- The count sits on its own layer above the cooldown swirl. Not on the cooldown
    -- itself: WoW hides a cooldown frame whenever no cooldown is running, and the
    -- count went with it (no numbers in combat until you drank a potion).
    b.countLayer = CreateFrame("Frame", nil, b)
    b.countLayer:SetAllPoints()
    b.countLayer:SetFrameLevel(b.cooldown:GetFrameLevel() + 1)
    b.text:SetParent(b.countLayer)
    f.buttons[i] = b
    return b
end

-- Out of combat: set up the combat bar for the items you have now
function TO:LayoutCombatBar()
    local f = self.combat
    if not f or InCombatLockdown() then return end
    local items = {}
    local use = self.db.shown and self.db.hideInCombat and self.db.combatBar
        and not (self.db.onlyInInstance and not self:InInstance())
    if use then items = self:CombatItems() end
    local size, gap = self.db.iconSize, 4
    -- The same size as the reminders' frame, so it doesn't jump in and out of combat
    local main = self.mainSize or {}
    local width = math.max(#items * (size + gap) - gap, self.HEADER_MIN_WIDTH, main[1] or 0)
    local x0 = self:RowOffset(width, #items, size, gap)
    for i, it in ipairs(items) do
        local b = self:CombatButton(i)
        b.itemID, b.ammo = it.id, it.slot.ammo
        if b.ammo then
            -- Ammo is only counted: clicking it does nothing
            b.reminder = { label = it.name, detail = it.slot.label }
            b:SetAttribute("type", nil)
            b:SetAttribute("item", nil)
        else
            b.reminder = { label = it.name, detail = it.slot.label, action = { use = "item:" .. it.id, useName = it.name } }
            b:SetAttribute("type", "item")
            b:SetAttribute("item", "item:" .. it.id)
        end
        b:SetAttribute("unit", "player")
        b.icon:SetTexture(it.icon or ItemIcon(it.id) or self.ICONS.unknown)
        b:SetSize(size, size)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", f, "TOPLEFT", x0 + (i - 1) * (size + gap), 0)
        b:Show()
    end
    for i = #items + 1, #f.buttons do
        local b = f.buttons[i]
        b.itemID, b.reminder, b.ammo = nil, nil, nil
        b:SetAttribute("type", nil)
        b:Hide()
    end
    f.count = #items
    f:SetSize(width, math.max(size, main[2] or 0))
    f.box:SetShown(not self.char.locked or self.db.showHeader)
    self:UpdateCombatCounts()
    local driver = #items > 0 and "[combat] show; hide" or "hide"
    if driver ~= f.driver then
        UnregisterStateDriver(f, "visibility")
        RegisterStateDriver(f, "visibility", driver)
        f.driver = driver
    end
end

-- Counts and cooldowns; safe in combat
function TO:UpdateCombatCounts()
    local f = self.combat
    if not f then return end
    for i = 1, (f.count or 0) do
        local b = f.buttons[i]
        local id = b and b.itemID
        if id then
            local count = 0
            if b.ammo then
                count = Num(GetInventoryItemCount("player", 0)) or 0
            elseif C_Item and C_Item.GetItemCount then
                count = Num(C_Item.GetItemCount(id)) or 0
            end
            b.text:SetText(count)
            if b.ammo and count < self:ReagentMin("ammo", self.AMMO_DEFAULT_MIN) then
                b.text:SetTextColor(1, 0.35, 0.3)   -- low: red, like the reminder
            else
                b.text:SetTextColor(1, 1, 1)
            end
            if b.icon.SetDesaturated then b.icon:SetDesaturated(count == 0) end
            local getCD = (C_Container and C_Container.GetItemCooldown) or (C_Item and C_Item.GetItemCooldown)
            if getCD then
                local ok, start, duration = pcall(getCD, id)
                if ok and start and duration then
                    pcall(b.cooldown.SetCooldown, b.cooldown, start, duration)
                end
            end
        end
    end
end

function TO:InInstance()
    local inside = IsInInstance()
    if IsSecret(inside) then return false end
    return inside and true or false
end

-- Where a check shows (Well Fed, elixirs, Soulstone): everywhere, in any instance
-- (dungeons, raids and battlegrounds, as "Only in dungeons and raids" did before 1.20.0),
-- only in raids, or only in instances that aren't raids. Until 1.20.0 each was a
-- true/false "...InstanceOnly" setting (WHERE_OLD); WhereSetting reads either.
TO.WHERE_CHOICES = { "everywhere", "instance", "raid", "dungeon" }
TO.WHERE_LABELS = { everywhere = "Everywhere", instance = "In dungeons and raids", raid = "Only in raids",
    dungeon = "Only in dungeons" }
TO.WHERE_OLD = { wellFedWhere = "wellFedInstanceOnly", elixirWhere = "elixirInstanceOnly",
    soulstoneWhere = "soulstoneInstanceOnly" }

function TO.WhereSetting(settings, key)
    local v = settings[key]
    if type(v) == "string" and TO.WHERE_LABELS[v] then return v end
    local old = settings[TO.WHERE_OLD[key]]
    if type(old) == "boolean" then return old and "instance" or "everywhere" end
    return nil
end

-- Moves the old true/false settings over (a character's own save, at load)
function TO.MigrateWhere(settings)
    for key, old in pairs(TO.WHERE_OLD) do
        settings[key] = TO.WhereSetting(settings, key)
        settings[old] = nil
    end
end

function TO:InstanceType()
    local inside, kind = IsInInstance()
    if IsSecret(inside) or not inside then return nil end
    kind = Str(kind)
    return kind or "unknown"
end

-- true when a check set to `key` should show where you are now
function TO:WhereOK(key)
    local where = self.char[key] or "instance"
    if where == "everywhere" then return true end
    local kind = self:InstanceType()
    if not kind then return false end
    if where == "raid" then return kind == "raid" end
    if where == "dungeon" then return kind ~= "raid" end
    return true
end

function TO:Update()
    if not self.built then return end
    if InCombatLockdown() then self.dirty = true return end
    self.dirty = false
    self.lastUpdate = GetTime()
    -- If the game refuses a read (Forever errors on some hidden data), keep the last
    -- reminders and report the error once per session instead of every refresh
    self.waitingForRange = false
    local ok, list = pcall(self.BuildReminders, self)
    if not ok then
        self.errorsSeen = self.errorsSeen or {}
        if not self.errorsSeen[list] then
            self.errorsSeen[list] = true
            local handler = geterrorhandler and geterrorhandler()
            if handler then handler(list) end
        end
        return
    end
    self.reminders = list
    self:Layout(self.reminders)
    if self.merchantOpen and self.UpdateVendorPanel then self:UpdateVendorPanel() end
    if self.autoChanged and self.RefreshLists and self:RefreshLists() then self.autoChanged = nil end
end

function TO:RequestUpdate()
    self.dirty = true
end

-- A change (a buff that came or went, a weapon enhancement, your pet, your bags) shows
-- within a moment instead of at the next tick. Several changes close together are one update.
TO.SOON = 0.2
function TO:RequestSoonUpdate()
    self.dirty = true
    if self.soonPending or not self.built then return end
    self.soonPending = true
    C_Timer.After(self.SOON, function()
        TO.soonPending = false
        if TO.dirty and not InCombatLockdown() then TO:Update() end
    end)
end

-- The units whose buffs the checks read: you, your pet, your party (in a raid: your
-- own group, or everyone with "Check the whole raid" on)
function TO:WatchesUnit(unit)
    if type(unit) ~= "string" then return false end
    if unit == "player" or unit == "pet" or unit:find("^party%d$") then return true end
    if not unit:find("^raid%d+$") then return false end
    if self.char.wholeRaid then return true end
    for i = 1, 4 do
        local same = UnitIsUnit(unit, "party" .. i)
        if not IsSecret(same) and same then return true end
    end
    return false
end

---------------------------------------------------------------------------
-- Frames
---------------------------------------------------------------------------
-- The frame is pinned by its top-left corner, so when icons come and go the
-- header stays put and the frame grows or shrinks to the right.
function TO:PinTopLeft()
    local left, top = Num(self.main:GetLeft()), Num(self.main:GetTop())
    if not left or not top then return false end
    self.main:ClearAllPoints()
    self.main:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
    self.char.point = { "TOPLEFT", "BOTTOMLEFT", left, top }
    return true
end

-- Right-click menu on the "ToppedOff" header (same as TauntMaster Forever's)
function TO:ShowHeaderMenu(owner)
    if not (MenuUtil and MenuUtil.CreateContextMenu) then
        self:OpenConfig()
        return
    end
    MenuUtil.CreateContextMenu(owner, function(_, root)
        root:CreateTitle("ToppedOff Forever")
        root:CreateCheckbox("Lock",
            function() return TO.char.locked end,
            function() TO:SetLocked(not TO.char.locked) end)
        root:CreateButton("Settings", function()
            if not (TO.config and TO.config:IsShown()) then TO:OpenConfig() end
        end)
    end)
end

function TO:SavePosition()
    if self:PinTopLeft() then return end
    local p, _, rp, x, y = self.main:GetPoint()
    self.char.point = { p, rp, x, y }
end

-- Ends a drag of the window and saves where it is. WoW doesn't let the window be
-- moved in combat, so nothing happens unless a drag really started, and a drag
-- still going when combat starts is ended right then (see PLAYER_REGEN_DISABLED).
function TO:StopMoving()
    if not self.moving then return end
    self:RunOutOfCombat("drop", function()
        if not TO.moving then return end
        TO.moving = false
        TO.main:StopMovingOrSizing()
        TO:SavePosition()
    end)
end

function TO:RestorePosition()
    local pt = self.char.point
    self.main:ClearAllPoints()
    self.main:SetPoint(pt[1], UIParent, pt[2], pt[3], pt[4])
    -- Older saves (and the default) use the center: switch to the top-left corner
    if pt[1] ~= "TOPLEFT" then self:PinTopLeft() end
end

function TO:ApplyVisibility()
    local driver
    if not self.db.shown then
        driver = "hide"
    elseif self.db.hideInCombat then
        driver = "[combat] hide; show"
    else
        driver = "show"
    end
    self:RunOutOfCombat("visibility", function()
        UnregisterStateDriver(self.main, "visibility")
        RegisterStateDriver(self.main, "visibility", driver)
    end)
    self.driver = driver
end

TO.HEADER_HEIGHT = 22      -- header strip at the top of the frame
TO.HEADER_MIN_WIDTH = 84   -- room for the logo and "ToppedOff"
TO.FRAME_PAD = 4           -- space between the frame's edge and the icons
TO.MIN_SLOTS = 2           -- the frame is always at least two icons wide
TO.DIVIDER_SPACE = 14      -- room between the buff row and the top-off row
TO.DIVIDER_THICKNESS = 4   -- the gold divider line

-- Buffs (row 1) vs things to top off (row 2)
local BUFF_ROW = { "^buff:", "^wrong:", "^party:", "^ask:", "^weapon:", "^elixir:", "^wellfed$", "^rested$", "^track$", "^pet:summon$",
    "^pet:happy$", "^soulstone$", "^rez$" }
function TO:IsBuffReminder(r)
    local id = r.id or ""
    for _, pat in ipairs(BUFF_ROW) do
        if id:find(pat) then return true end
    end
    return false
end
TO.URGENT_SHARE = 0.2      -- red border in the last 20% of the warning time
TO.STOCKED_ALPHA = 0.6     -- topped-off items shown for quick use are dimmed

-- The frame (header + box around the icons) shows while unlocked, so it can be
-- dragged, or whenever there are reminders if "Show header and frame" is on. With "Hide
-- when nothing is missing" on, an empty frame goes away even while unlocked, except
-- while the options window is open, so it can still be placed (GitHub issue #15).
function TO:UpdateHeader()
    if not self.box then return end
    local unlocked = not self.char.locked
    local any = (self.shownCount or 0) > 0
    if unlocked and not any and self.db.hideWhenTopped then
        unlocked = self.config ~= nil and self.config:IsShown() == true
    end
    self.box:SetShown(unlocked or (self.db.showHeader and any))
end

function TO:SetLocked(locked)
    self.char.locked = locked
    self:UpdateHeader()
    if self.RefreshSettings then self:RefreshSettings() end   -- an open options window shows it
end

function TO:ApplySettings()
    if not self.built then return end
    self:ApplyVisibility()
    self:SetLocked(self.char.locked)
    self:UpdateMinimapButton()
    self:RequestUpdate()
    self:RunOutOfCombat("update", function() self:Update() end)
end

-- The header bar along the top of a frame: logo and name, the shared look.
-- It sits on the frame's top edge, so the two borders are one line.
function TO:NewHeaderStrip(box)
    local header = CreateFrame("Frame", nil, box)
    header:SetPoint("TOPLEFT", box, "TOPLEFT")
    header:SetPoint("TOPRIGHT", box, "TOPRIGHT")
    header:SetHeight(self.HEADER_HEIGHT)
    T.HeaderStrip(header)
    header:FitLogo(self.HEADER_HEIGHT)
    return header
end

function TO:BuildFrames()
    local main = CreateFrame("Frame", "ToppedOffForeverFrame", UIParent, "SecureHandlerStateTemplate")
    main:SetSize(self.db.iconSize, self.db.iconSize)
    main:SetMovable(true)
    main:SetClampedToScreen(true)
    self.main = main
    self:RestorePosition()

    local bar = CreateFrame("Frame", "ToppedOffForeverBar", main, "SecureFrameTemplate")
    bar:SetAllPoints(main)
    self.bar = bar
    self.buttons = {}
    -- The first three exist from the start so their keybindings always work
    for i = 1, 3 do self:CreateButton(i) end

    -- One uniform frame around the header and the icons, in the logo's colors.
    -- It sits behind the icons and ignores the mouse, so it never blocks clicks;
    -- only the header strip at the top takes the mouse (drag to move, right-click
    -- for options).
    local pad, headerH = self.FRAME_PAD, self.HEADER_HEIGHT
    local box = CreateFrame("Frame", nil, main)
    box:SetPoint("TOPLEFT", main, "TOPLEFT", -pad, pad + headerH)
    box:SetPoint("BOTTOMRIGHT", main, "BOTTOMRIGHT", pad, -pad)
    box:SetFrameLevel(main:GetFrameLevel())   -- behind the icons
    box:EnableMouse(false)
    T.Panel(box, 0.85)
    self.box = box
    if main.SetClampRectInsets then main:SetClampRectInsets(-pad, pad, pad + headerH, -pad) end

    local header = self:NewHeaderStrip(box)
    header:EnableMouse(true)
    header:RegisterForDrag("LeftButton")
    header:SetScript("OnDragStart", function()
        if TO.char.locked then return end
        if InCombatLockdown() then
            Print("The window can't be moved in combat.")
            return
        end
        TO.moving = true
        main:StartMoving()
    end)
    header:SetScript("OnDragStop", function() TO:StopMoving() end)
    header:SetScript("OnMouseUp", function(self, button)
        if button == "RightButton" then TO:ShowHeaderMenu(self) end
    end)
    header:SetScript("OnEnter", function(f)
        GameTooltip:SetOwner(f, "ANCHOR_TOP")
        GameTooltip:AddLine(TO.LOGO_TEXT .. " ToppedOff Forever", unpack(TO.COLORS.gold))
        if not TO.char.locked then
            GameTooltip:AddLine("Drag to move", 1, 1, 1)
            GameTooltip:AddLine("Lock it in the options or with /topoff lock", 1, 1, 1)
        end
        GameTooltip:AddLine("Right-click for options", 1, 1, 1)
        GameTooltip:Show()
    end)
    header:SetScript("OnLeave", function() GameTooltip:Hide() end)
    self.header = header

    self:BuildCombatBar()
    self:BuildMinimapButton()
    self.built = true
    self:ApplySettings()

    C_Timer.NewTicker(1, function() TO:OnTick() end)
end

-- Every second: refresh if something changed, and every 5 seconds anyway so
-- countdowns and "runs out soon" warnings stay current.
function TO:OnTick()
    if InCombatLockdown() then return end
    -- A party buff hidden because nobody who needs it is in range: checked every second,
    -- so it shows as soon as someone comes in range
    local every = self.waitingForRange and 1 or 5
    if self.dirty or not self.lastUpdate or GetTime() - self.lastUpdate >= every then
        self:Update()
    end
end

---------------------------------------------------------------------------
-- Minimap button
---------------------------------------------------------------------------
function TO:PositionMinimapButton()
    local angle = math.rad(self.db.minimapAngle or 200)
    local radius = (Minimap:GetWidth() / 2) + 10
    self.minimapButton:ClearAllPoints()
    self.minimapButton:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
end

function TO:BuildMinimapButton()
    local b = CreateFrame("Button", "ToppedOffForeverMinimapButton", Minimap)
    b:SetSize(31, 31)
    b:SetFrameStrata("MEDIUM")
    b:SetFrameLevel(8)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:RegisterForDrag("LeftButton")
    b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    local icon = b:CreateTexture(nil, "BACKGROUND")
    icon:SetSize(22, 22)
    icon:SetTexture(self.ICONS.addon)
    icon:SetPoint("TOPLEFT", 5, -4)

    local border = b:CreateTexture(nil, "OVERLAY")
    border:SetSize(53, 53)
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetPoint("TOPLEFT")

    b:SetScript("OnClick", function(_, button)
        if button == "RightButton" then TO:Toggle() else TO:OpenConfig() end
    end)
    b:SetScript("OnDragStart", function(self)
        self:SetScript("OnUpdate", function()
            local mx, my = Minimap:GetCenter()
            local px, py = GetCursorPosition()
            local scale = Minimap:GetEffectiveScale()
            px, py = px / scale, py / scale
            TO.db.minimapAngle = math.deg(math.atan2(py - my, px - mx))
            TO:PositionMinimapButton()
        end)
    end)
    b:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine(TO.LOGO_TEXT .. " ToppedOff Forever")
        GameTooltip:AddLine("Left-click: options", 1, 1, 1)
        GameTooltip:AddLine("Right-click: show/hide reminders", 1, 1, 1)
        GameTooltip:AddLine("Drag: move this button", 1, 1, 1)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)

    self.minimapButton = b
    self:PositionMinimapButton()
end

function TO:UpdateMinimapButton()
    if self.minimapButton then self.minimapButton:SetShown(self.db.minimap) end
end

---------------------------------------------------------------------------
-- Chat reminders (ready checks, entering a dungeon)
---------------------------------------------------------------------------
function TO:ReminderSummary(list)
    local parts = {}
    for _, r in ipairs(list) do
        local s = r.label
        if r.text then s = s .. " (" .. r.text .. ")" end
        parts[#parts + 1] = s
    end
    return table.concat(parts, ", ")
end

function TO:Remind(reason)
    -- In combat your buffs may be hidden from addons, so use the last check
    local list = self.reminders or {}
    if not InCombatLockdown() then
        -- The game can refuse a read (see Update): then the last check is used too
        local ok, fresh = pcall(self.BuildReminders, self)
        if ok then list = fresh end
    end
    -- Items shown only because "always show" is on aren't missing
    local missing = {}
    for _, r in ipairs(list) do if not r.stocked then missing[#missing + 1] = r end end
    list = missing
    if #list == 0 then return end
    Print((reason and (reason .. " — ") or "") .. "missing: " .. self:ReminderSummary(list))
    if self.db.sound and PlaySound and SOUNDKIT then PlaySound(SOUNDKIT.RAID_WARNING) end
end

---------------------------------------------------------------------------
-- Commands
---------------------------------------------------------------------------
function TO:SetShown(show)
    self.db.shown = show
    self:ApplyVisibility()
    if self.RefreshSettings then self:RefreshSettings() end
    if InCombatLockdown() then
        Print("Will " .. (show and "show" or "hide") .. " when you leave combat.")
    else
        Print(show and "reminders shown." or "reminders hidden.")
    end
end

function TO:Toggle() self:SetShown(not self.db.shown) end

function TO:AddCustom(name, min)
    name = name and name:match("^%s*(.-)%s*$") or ""
    min = tonumber(min)
    if name == "" or not min or min < 1 then return false end
    min = math.floor(min)
    for _, c in ipairs(self.char.custom) do
        if c.name:lower() == name:lower() then c.min = min self:RequestUpdate() return true end
    end
    table.insert(self.char.custom, { name = name, min = min })
    self:RequestUpdate()
    return true
end

function TO:RemoveCustom(name)
    name = (name or ""):lower():match("^%s*(.-)%s*$")
    for i, c in ipairs(self.char.custom) do
        if c.name:lower() == name then
            table.remove(self.char.custom, i)
            self.char.checks["custom:" .. name] = nil
            self.char.checksOutside["custom:" .. name] = nil
            self:RequestUpdate()
            return true
        end
    end
    return false
end

local function Colored(ok, text)
    return (ok and "|cff40ff40" or "|cffffcc00") .. text .. "|r"
end

-- Lists every check for your class and whether its spell/item was found.
function TO:Check()
    self:ScanSpellbook()
    self:ScanBags()
    local class = self:PlayerClass()
    Print("checks for " .. (Str((UnitClass("player"))) or class) .. ":")
    for _, buff in ipairs(self.CLASS_BUFFS[class] or {}) do
        local spell = self:BuffPreference(buff)
        local on = self:IsEnabled("buff:" .. buff.id, not buff.off)
        if spell then
            print("  " .. Colored(true, buff.label .. ": " .. spell) .. (on and "" or " (off)"))
        elseif self:AllPassive(buff.cast) then
            print("  " .. Colored(true, buff.label .. ": passive, always on (nothing to cast)"))
        else
            print("  " .. Colored(false, buff.label .. ": not learned yet (" .. table.concat(buff.cast, ", ") .. ")"))
        end
    end
    local w = self:WeaponConfig()
    if w.kind == "spell" then
        print("  " .. Colored(w.spell ~= nil, "Weapon buff: " .. (w.spell or "not learned yet")))
    else
        for _, key in ipairs({ "mh", "oh" }) do
            local label = key == "mh" and "Main hand" or "Off hand"
            local slot = key == "mh" and 16 or 17
            for _, want in ipairs(self:WeaponWants(w[key], slot)) do
                if want.name == "" and want.stone then
                    local item = self:WarlockStoneItem()
                    print("  " .. label .. ": automatic — " .. (item and ("found " .. item.name)
                        or "none in your bags, " .. (self:WarlockStoneSpell() or "no Firestone or Spellstone")))
                elseif want.name == "" then
                    local only = (want.poison == true and "poison") or ((want.poison == false or want.stone == false) and "other") or nil
                    local item = self:AutoWeaponItem(slot, only)
                    print("  " .. label .. ": automatic — " .. (item and ("found " .. item.name)
                        or (only == "poison" and "no poison in your bags")
                        or "no sharpening stone, weightstone or oil in your bags"))
                else
                    local item = self:FindBagItem(want.name)
                    print("  " .. Colored(item ~= nil, label .. ": " .. want.name ..
                        (item and (" — found " .. item.name) or " — none in your bags")))
                end
            end
        end
    end
    for _, rg in ipairs(self.CLASS_REAGENTS[class] or {}) do
        if self:FirstKnown(rg.requires) then
            local have = self:BagCount((self:ReagentItems(rg)))
            local min = self:ReagentMin("reagent:" .. rg.id, rg.min)
            print("  " .. Colored(have >= min, ("%s: %d/%d"):format(rg.label, have, min)))
        end
    end
    for _, c in ipairs(self.char.custom) do
        local have = self:BagCount({ c.name })
        print("  " .. Colored(have >= c.min, ("%s: %d/%d"):format(c.name, have, c.min)))
    end
    local pct = self:LowestDurability()
    if pct then print("  " .. Colored(pct >= self.db.durabilityPct, ("Durability: %d%%"):format(math.floor(pct)))) end
    self:ShoppingList()
end

-- Everything you're short on, all together, and how much of it is in your bank
function TO:ShoppingList()
    self:ScanBags()
    self:UpdateAutoItems()
    local needs = self:RestockNeeds()
    if #needs == 0 then
        Print("shopping list: nothing, you're topped off.")
        return
    end
    Print("shopping list:")
    for _, need in ipairs(needs) do
        local bank = self:BankCount(need.any or need.names)
        local where = ""
        if bank >= need.need then
            where = " |cff40ff40(all in your bank)|r"
        elseif bank > 0 then
            where = " (" .. bank .. " in your bank)"
        end
        local name = #need.names == 1 and need.names[1] or need.label
        print("  " .. need.need .. " " .. name .. where)
    end
end

local function Help()
    Print("commands:")
    print("  /topoff — open options")
    print("  /topoff show | hide | toggle — show or hide the reminders")
    print("  /topoff lock | unlock — lock or unlock the reminders' position")
    print("  /topoff check — list what's checked for your class")
    print("  /topoff shop — list everything you're short on, and what's in your bank")
    print("  /topoff add <count> <item> — remind you when you have fewer than <count> of an item")
    print("  /topoff remove <item> — stop checking an item you added")
    print("  /topoff unhide — bring back reminders you hid (Shift + right-click)")
    print("  /topoff reset — move the reminders back to the default position")
end

SLASH_TOPPEDOFFFOREVER1 = "/topoff"
SLASH_TOPPEDOFFFOREVER2 = "/toppedoff"
SlashCmdList.TOPPEDOFFFOREVER = function(msg)
    msg = (msg or ""):match("^%s*(.-)%s*$")
    local cmd, rest = msg:match("^(%S+)%s*(.-)$")
    cmd = (cmd or ""):lower()
    if not TO.built then Print("not ready yet.") return end
    if cmd == "" or cmd == "config" or cmd == "options" then
        TO:OpenConfig()
    elseif cmd == "show" then
        TO:SetShown(true)
    elseif cmd == "hide" then
        TO:SetShown(false)
    elseif cmd == "toggle" then
        TO:Toggle()
    elseif cmd == "lock" or cmd == "unlock" then
        TO:SetLocked(cmd == "lock")
        Print(cmd == "lock" and "locked." or TO.box:IsShown() and "unlocked — drag the ToppedOff header to move."
            or "unlocked. Nothing is missing, so the frame is hidden: open the options (/topoff) to see it and move it.")
    elseif cmd == "check" then
        TO:Check()
    elseif cmd == "shop" or cmd == "shopping" then
        TO:ShoppingList()
    elseif cmd == "add" then
        local count, name = rest:match("^(%d+)%s+(.+)$")
        if TO:AddCustom(name, count) then
            Print(("will remind you below %d %s."):format(tonumber(count), name))
            if TO.RefreshConfig then TO:RefreshConfig() end
        else
            Print("usage: /topoff add 20 Conjured Crystal Water")
        end
    elseif cmd == "remove" then
        if TO:RemoveCustom(rest) then
            Print("stopped checking " .. rest .. ".")
            if TO.RefreshConfig then TO:RefreshConfig() end
        else
            Print("no added item called \"" .. rest .. "\".")
        end
    elseif cmd == "unhide" then
        Print(TO:ClearSnoozes() and "hidden reminders are back." or "nothing is hidden.")
    elseif cmd == "reset" then
        TO.char.point = { unpack(CHAR_DEFAULTS.point) }
        TO:RunOutOfCombat("position", function() TO:RestorePosition() end)
        Print(InCombatLockdown() and "position will reset when combat ends." or "position reset.")
    else
        Help()
    end
end

-- Keybinding names (Options > Keybindings > ToppedOff Forever)
BINDING_NAME_TOPPEDOFFFOREVER_OPTIONS = "Open options"
for i = 1, 3 do
    _G["BINDING_NAME_CLICK ToppedOffForeverButton" .. i .. ":LeftButton"] = "Fix reminder " .. i
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterEvent("SPELLS_CHANGED")
events:RegisterEvent("BAG_UPDATE_DELAYED")
events:RegisterEvent("BAG_UPDATE_COOLDOWN")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
events:RegisterEvent("UPDATE_INVENTORY_DURABILITY")
events:RegisterEvent("READY_CHECK")
events:RegisterEvent("UNIT_AURA")   -- every unit; WatchesUnit picks the ones that matter
events:RegisterUnitEvent("UNIT_INVENTORY_CHANGED", "player")
-- Your health and mana: only the food and water glow follows them
for _, e in ipairs({ "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_POWER_UPDATE", "UNIT_MAXPOWER" }) do
    pcall(events.RegisterUnitEvent, events, e, "player")
end
events:RegisterEvent("GROUP_ROSTER_UPDATE")
events:RegisterEvent("ZONE_CHANGED_NEW_AREA")
-- Destroying an item: its name comes with the confirm, and the hook runs once it's gone
pcall(events.RegisterEvent, events, "DELETE_ITEM_CONFIRM")
if hooksecurefunc and DeleteCursorItem then
    hooksecurefunc("DeleteCursorItem", function() TO:OnItemDestroyed() end)
end
-- If WoW ever blocks something and blames ToppedOff, say exactly what in chat
events:RegisterEvent("ADDON_ACTION_BLOCKED")
events:RegisterEvent("ADDON_ACTION_FORBIDDEN")
-- Pet events; guarded in case this client doesn't have them
pcall(events.RegisterUnitEvent, events, "UNIT_PET", "player")
pcall(events.RegisterEvent, events, "MINIMAP_UPDATE_TRACKING")
pcall(events.RegisterUnitEvent, events, "UNIT_HAPPINESS", "pet")
-- Talent / spec changes (stat food follows your role), and items the game finishes loading
for _, e in ipairs({ "CHARACTER_POINTS_CHANGED", "PLAYER_TALENT_UPDATE", "ACTIVE_TALENT_GROUP_CHANGED",
    "PLAYER_SPECIALIZATION_CHANGED", "TRAIT_CONFIG_UPDATED", "GET_ITEM_INFO_RECEIVED", "ITEM_DATA_LOAD_RESULT" }) do
    pcall(events.RegisterEvent, events, e)
end
events:SetScript("OnEvent", function(_, event, arg1, ...)
    if event == "ADDON_LOADED" and arg1 == ADDON then
        if type(ToppedOffForeverDB) ~= "table" then ToppedOffForeverDB = {} end
        FillDefaults(ToppedOffForeverDB, DEFAULTS)
        TO.db = ToppedOffForeverDB
        if (TO.db.schema or 0) < 2 then
            if TO.db.iconSize == 36 then TO.db.iconSize = 40 end   -- old default: use the new, larger one
            TO.db.schema = 2
        end
        if type(ToppedOffForeverCharDB) ~= "table" then ToppedOffForeverCharDB = {} end
        -- Position and lock used to be account-wide: a character that has none yet starts from those
        local char = ToppedOffForeverCharDB
        if char.point == nil and type(TO.db.point) == "table" then char.point = { unpack(TO.db.point) } end
        if char.locked == nil and type(TO.db.locked) == "boolean" then char.locked = TO.db.locked end
        TO.MigrateWhere(char)   -- "Only in dungeons and raids" switches became a choice in 1.20.0
        FillDefaults(ToppedOffForeverCharDB, CHAR_DEFAULTS)
        TO.char = ToppedOffForeverCharDB
        KeepValid(TO.char.custom, function(c)
            c.min = tonumber(c.min) or 20   -- the Add box's default
            return type(c.name) == "string"
        end)
        KeepValid(TO.char.elixirs, function(e) return type(e.name) == "string" end)
        for key, a in pairs(TO.char.auto) do
            if type(a) ~= "table" or type(a.name) ~= "string" then TO.char.auto[key] = nil end
        end
    elseif event == "PLAYER_LOGIN" then
        TO:RegisterCharacter()
        if TO.Localize then TO:Localize() end   -- other game languages (Locale.lua)
        TO:ScanSpellbook()
        TO:RunOutOfCombat("build", function() TO:BuildFrames() end)
        print(T.CHAT_PREFIX .. " loaded. Type /topoff for options.")
    elseif event == "ADDON_ACTION_BLOCKED" or event == "ADDON_ACTION_FORBIDDEN" then
        if arg1 == ADDON then
            local fn = ...   -- (addon name, function name)
            Print("WoW blocked " .. tostring(fn or "an action") .. (InCombatLockdown() and " (in combat)" or "")
                .. ". Please report this with what you just clicked.")
        end
        return
    elseif event == "GET_ITEM_INFO_RECEIVED" or event == "ITEM_DATA_LOAD_RESULT" then
        -- A reagent's name in this game's language has loaded (Locale.lua)
        if TO.itemsLocalizing and TO.pendingItems[arg1] then TO:LocalizeItems() end
        -- An item ToppedOff was waiting for has loaded: look at the bags again
        if TO.pendingItems[arg1] then
            TO.pendingItems[arg1] = nil
            if TO.built then TO:RequestUpdate() end
        end
        return
    elseif event == "DELETE_ITEM_CONFIRM" then
        TO:OnDeleteConfirm(arg1)
        return
    elseif event == "PLAYER_REGEN_ENABLED" then
        TO:FlushPending()
        TO:RequestUpdate()
    elseif not TO.built then
        return
    elseif event == "PLAYER_REGEN_DISABLED" or event == "BAG_UPDATE_COOLDOWN" then
        -- Combat is about to start: drop the window where it is while that's still allowed
        if event == "PLAYER_REGEN_DISABLED" then TO:StopMoving() end
        TO:UpdateCombatCounts()
    elseif (event == "BAG_UPDATE_DELAYED" or event == "UNIT_INVENTORY_CHANGED") and InCombatLockdown() then
        TO:UpdateCombatCounts()
        TO:RequestUpdate()
    elseif event == "SPELLS_CHANGED" then
        TO:ScanSpellbook()
        TO:RequestSoonUpdate()
    elseif event == "UNIT_HEALTH" or event == "UNIT_MAXHEALTH" or event == "UNIT_POWER_UPDATE"
        or event == "UNIT_MAXPOWER" then
        if arg1 == "player" then TO:UpdateGlows() end
    elseif event == "UNIT_AURA" then
        if TO:WatchesUnit(arg1) then TO:RequestSoonUpdate() end
    elseif event == "MINIMAP_UPDATE_TRACKING" then
        TO:RequestSoonUpdate()
    elseif event == "READY_CHECK" then
        if TO.db.readyCheck then TO:Remind("Ready check") end
    elseif event == "ZONE_CHANGED_NEW_AREA" then
        TO:ClearSnoozes()
    elseif event == "PLAYER_ENTERING_WORLD" then
        TO.snoozed = {}
        TO:RequestUpdate()
        local inside = TO:InInstance()
        if inside and not TO.wasInInstance and TO.db.instanceReminder then
            C_Timer.After(3, function() TO:Remind("Entering instance") end)
        end
        TO.wasInInstance = inside
    else
        -- Weapon enhancements, pet, bags, gear, group, talents: shown within a moment too
        TO:RequestSoonUpdate()
    end
end)
