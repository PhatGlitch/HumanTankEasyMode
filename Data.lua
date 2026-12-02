local _, ns = ...

ns.Data = {}

--------------------------------------------------------------------------------
-- 1. Human Racial & WoW: Forever Quick Reference
--------------------------------------------------------------------------------
ns.Data.HumanRacials = {
    {
        name = "Ruthless (Passive)",
        summary = "+1% Critical Strike chance with ALL attacks & spells (works with Swords, Axes, Maces, Daggers — weapon skill racials are gone in Forever!).",
    },
    {
        name = "Will to Survive (Active - 3m CD)",
        summary = "Instantly removes all Stun effects. Bound to Shift-Click on your Panic button — great for dungeon boss stuns & world PvP!",
    },
    {
        name = "Perception (Active - 3m CD)",
        summary = "Greatly increases stealth detection for 20 sec. Useful against stealthed dungeon mobs or ambushes.",
    },
    {
        name = "The Human Spirit (Passive)",
        summary = "+10% Spirit (boosts out-of-combat health regeneration while questing between pulls).",
    },
}

ns.Data.TankCaps = {
    hitCap = "8% Melee Hit vs Lv 63 Bosses (1H + Shield)",
    expertiseDodge = "6.5% Expertise (eliminates Boss Dodges)",
    expertiseParry = "14% Expertise (eliminates Boss Parries from front)",
    defenseCap = "440 Defense (passive crit immunity vs Lv 63 Bosses; Shield Block covers crits while active)",
}

--------------------------------------------------------------------------------
-- 2. Tank Loot Compare: Stat Weight Presets (WoW: Forever 1.60.1)
--------------------------------------------------------------------------------
ns.Data.StatOrder = {
    "STAMINA", "ARMOR", "STRENGTH", "AGILITY",
    "EXPERTISE", "HIT", "BLOCK_VALUE", "DEFENSE",
    "PARRY", "DODGE", "BLOCK_CHANCE", "CRIT",
    "ATTACK_POWER", "HASTE", "WEAPON_DPS",
}

ns.Data.StatLabels = {
    STAMINA = "Stamina",
    ARMOR = "Armor",
    STRENGTH = "Strength",
    AGILITY = "Agility",
    DEFENSE = "Defense",
    BLOCK_VALUE = "Block Value",
    BLOCK_CHANCE = "Block Chance (%)",
    DODGE = "Dodge (%)",
    PARRY = "Parry (%)",
    HIT = "Hit Chance (%)",
    EXPERTISE = "Expertise",
    CRIT = "Crit Chance (%)",
    ATTACK_POWER = "Attack Power",
    HASTE = "Haste (%)",
    WEAPON_DPS = "1H Weapon DPS",
}

ns.Data.LootPresets = {
    BALANCED = {
        label = "Easy Mode Balanced (All-Round)",
        desc = "Best all-purpose mix of Stamina, Armor, Threat (Hit/Expertise/Block Value), and Avoidance for dungeons & questing.",
        weights = {
            STAMINA = 2.6,
            ARMOR = 0.14,
            STRENGTH = 1.8,
            AGILITY = 2.0,
            DEFENSE = 1.5,
            BLOCK_VALUE = 1.9,
            BLOCK_CHANCE = 1.2,
            DODGE = 1.6,
            PARRY = 1.7,
            HIT = 2.8,
            EXPERTISE = 3.0,
            CRIT = 1.3,
            ATTACK_POWER = 0.85,
            HASTE = 0.4,
            WEAPON_DPS = 2.2,
        },
    },
    LEVELING = {
        label = "Leveling 1-59 (Fast & Safe)",
        desc = "Prioritizes Stamina, Strength, Agility, Armor, and fast/strong 1H Weapon DPS so questing & leveling dungeons feel effortless.",
        weights = {
            STAMINA = 2.5,
            ARMOR = 0.12,
            STRENGTH = 2.4,
            AGILITY = 2.1,
            DEFENSE = 1.0,
            BLOCK_VALUE = 1.5,
            BLOCK_CHANCE = 1.0,
            DODGE = 1.2,
            PARRY = 1.3,
            HIT = 2.2,
            EXPERTISE = 2.2,
            CRIT = 1.6,
            ATTACK_POWER = 1.0,
            HASTE = 0.4,
            WEAPON_DPS = 3.2,
        },
    },
    SURVIVAL = {
        label = "Max Survival / Mitigation (Raids)",
        desc = "Heavy Stamina, Armor, Defense (toward 440 crit cap), Dodge, Parry, and Block Value for hard-hitting raid bosses.",
        weights = {
            STAMINA = 3.5,
            ARMOR = 0.22,
            STRENGTH = 1.2,
            AGILITY = 2.2,
            DEFENSE = 2.8,
            BLOCK_VALUE = 2.0,
            BLOCK_CHANCE = 1.8,
            DODGE = 2.4,
            PARRY = 2.5,
            HIT = 1.8,
            EXPERTISE = 2.2,
            CRIT = 0.7,
            ATTACK_POWER = 0.5,
            HASTE = 0.2,
            WEAPON_DPS = 1.2,
        },
    },
    THREAT = {
        label = "Max Threat / Snap Aggro",
        desc = "Prioritizes Expertise (6.5% cap), Hit (8% cap), Agility, Strength, Block Value (Shield Slam scaling), and Crit to glue mobs to you.",
        weights = {
            STAMINA = 1.8,
            ARMOR = 0.08,
            STRENGTH = 2.4,
            AGILITY = 2.5,
            DEFENSE = 0.8,
            BLOCK_VALUE = 2.6,
            BLOCK_CHANCE = 0.9,
            DODGE = 1.0,
            PARRY = 1.2,
            HIT = 3.8,
            EXPERTISE = 4.2,
            CRIT = 2.2,
            ATTACK_POWER = 1.1,
            HASTE = 0.5,
            WEAPON_DPS = 3.0,
        },
    },
    CUSTOM = {
        label = "Custom Weights",
        desc = "Use your own custom stat weights configured below.",
        weights = nil, -- reads ns.db.loot.customWeights
    },
}

--------------------------------------------------------------------------------
-- 3. Protection Warrior Talent Build Presets (WoW: Forever 1.60.1)
--    Each entry: { lvStart, lvEnd, tree, talent, ranks, note }
--------------------------------------------------------------------------------
ns.Data.TalentPresets = {
    LEVELING = {
        label = "Easy Mode Leveling & Dungeons (1-60)",
        split = "0 / 17 / 34",
        summary = "Rush Shield Specialization, Improved Revenge, Last Stand, Master of Defense, Vanguard (Charge in Def Stance!), and Shield Slam, then grab Fury Cruelty & Lingering Rage.",
        steps = {
            { lvStart = 10, lvEnd = 14, tree = "Protection", talent = "Shield Specialization", ranks = "5/5", note = "+5% Block & 5 Rage every time you Block!" },
            { lvStart = 15, lvEnd = 17, tree = "Protection", talent = "Improved Revenge", ranks = "3/3", note = "+60% Revenge damage — your #1 leveling & tanking nuke." },
            { lvStart = 18, lvEnd = 19, tree = "Protection", talent = "Improved Thunder Clap", ranks = "2/3", note = "Cheaper AoE threat & -20% enemy attack-speed slow." },
            { lvStart = 20, lvEnd = 20, tree = "Protection", talent = "Last Stand", ranks = "1/1", note = "Huge 3-min panic button (+30% max HP for 20s)." },
            { lvStart = 21, lvEnd = 22, tree = "Protection", talent = "Master of Defense", ranks = "2/2", note = "5 Rage every Dodge or Parry with a shield equipped!" },
            { lvStart = 23, lvEnd = 23, tree = "Protection", talent = "Improved Thunder Clap", ranks = "3/3", note = "Finishes cheaper Thunder Clap for Defensive Stance AoE." },
            { lvStart = 24, lvEnd = 24, tree = "Protection", talent = "Defiance", ranks = "1/3", note = "+7% threat in Defensive Stance while wearing a shield." },
            { lvStart = 25, lvEnd = 25, tree = "Protection", talent = "Vanguard", ranks = "1/1", note = "GAME CHANGER: Lets you Charge while in Defensive Stance!" },
            { lvStart = 26, lvEnd = 27, tree = "Protection", talent = "Defiance", ranks = "3/3", note = "+20% additional threat in Defensive Stance while a shield is equipped (7/13/20%)." },
            { lvStart = 28, lvEnd = 29, tree = "Protection", talent = "Improved Shield Bash", ranks = "2/2", note = "100% chance to Silence casters for 3s — pulls casters right to you." },
            { lvStart = 30, lvEnd = 30, tree = "Protection", talent = "Concussion Blow", ranks = "1/1", note = "5-second stun on a 45s CD (prerequisite for Shield Slam)." },
            { lvStart = 31, lvEnd = 33, tree = "Protection", talent = "Focused Rage", ranks = "3/3", note = "-3 Rage cost on ALL offensive abilities." },
            { lvStart = 34, lvEnd = 34, tree = "Protection", talent = "Improved Shield Wall", ranks = "1/2", note = "Cuts Shield Wall cooldown dramatically." },
            { lvStart = 35, lvEnd = 39, tree = "Protection", talent = "Bastion", ranks = "5/5", note = "+10% all damage dealt while wearing a shield." },
            { lvStart = 40, lvEnd = 40, tree = "Protection", talent = "Shield Slam", ranks = "1/1", note = "Signature tank nuke! Huge threat, scales with Block Value, dispels magic." },
            { lvStart = 41, lvEnd = 41, tree = "Protection", talent = "Improved Shield Wall", ranks = "2/2", note = "Reduces Shield Wall CD by 11 min (down to just 4 minutes!)." },
            { lvStart = 42, lvEnd = 43, tree = "Protection", talent = "Improved Bloodrage", ranks = "2/2", note = "+50% more Rage generated by Bloodrage on every pull!" },
            { lvStart = 44, lvEnd = 48, tree = "Fury", talent = "Cruelty", ranks = "5/5", note = "+5% melee Crit (stacks with Human Ruthless for +6%!)." },
            { lvStart = 49, lvEnd = 53, tree = "Fury", talent = "Lingering Rage", ranks = "5/5", note = "+10s before Rage decays out of combat — chain-pull easily." },
            { lvStart = 54, lvEnd = 54, tree = "Fury", talent = "Piercing Howl", ranks = "1/1", note = "AoE 50% slow if you ever need to kite a crazy pack." },
            { lvStart = 55, lvEnd = 59, tree = "Fury", talent = "Enrage", ranks = "5/5", note = "+10% Physical damage when hit — constant uptime while tanking." },
            { lvStart = 60, lvEnd = 60, tree = "Fury", talent = "Reckless Swings", ranks = "1/1", note = "Extra Rage generator vs casters/elementals." },
        },
    },
    DUNGEON = {
        label = "Dungeon Farming Tank (2/17/32)",
        split = "2 / 17 / 32",
        summary = "Forever Lv60 dungeon farming spec: maximizes Rage flow, cheap AoE threat, Piercing Howl kiting, and Reckless Swings.",
        steps = {
            { lvStart = 10, lvEnd = 14, tree = "Protection", talent = "Shield Specialization", ranks = "5/5", note = "Core Block chance & 5 Rage on Block engine." },
            { lvStart = 15, lvEnd = 17, tree = "Protection", talent = "Improved Revenge", ranks = "3/3", note = "+60% Revenge damage." },
            { lvStart = 18, lvEnd = 20, tree = "Protection", talent = "Improved Thunder Clap", ranks = "3/3", note = "Cheaper AoE threat & -20% enemy attack speed." },
            { lvStart = 21, lvEnd = 21, tree = "Protection", talent = "Last Stand", ranks = "1/1", note = "Emergency +30% HP buffer." },
            { lvStart = 22, lvEnd = 23, tree = "Protection", talent = "Master of Defense", ranks = "2/2", note = "5 Rage on Dodge/Parry." },
            { lvStart = 24, lvEnd = 26, tree = "Protection", talent = "Defiance", ranks = "3/3", note = "+20% extra Defensive Stance threat with a shield (7/13/20%)." },
            { lvStart = 27, lvEnd = 27, tree = "Protection", talent = "Vanguard", ranks = "1/1", note = "Charge in Defensive Stance." },
            { lvStart = 28, lvEnd = 29, tree = "Protection", talent = "Improved Shield Bash", ranks = "2/2", note = "100% 3s Silence on interrupt." },
            { lvStart = 30, lvEnd = 31, tree = "Protection", talent = "Improved Shield Wall", ranks = "2/2", note = "4-minute Shield Wall CD (-11 min)." },
            { lvStart = 32, lvEnd = 32, tree = "Protection", talent = "Concussion Blow", ranks = "1/1", note = "5-second single-target stun." },
            { lvStart = 33, lvEnd = 35, tree = "Protection", talent = "Focused Rage", ranks = "3/3", note = "-3 Rage cost on all offensive attacks." },
            { lvStart = 36, lvEnd = 40, tree = "Protection", talent = "Bastion", ranks = "5/5", note = "+10% damage with shield." },
            { lvStart = 41, lvEnd = 41, tree = "Protection", talent = "Shield Slam", ranks = "1/1", note = "Primary high-threat slam." },
            { lvStart = 42, lvEnd = 46, tree = "Fury", talent = "Cruelty", ranks = "5/5", note = "+5% melee Crit." },
            { lvStart = 47, lvEnd = 51, tree = "Fury", talent = "Lingering Rage", ranks = "5/5", note = "Keep Rage between dungeon packs." },
            { lvStart = 52, lvEnd = 52, tree = "Fury", talent = "Piercing Howl", ranks = "1/1", note = "AoE snare for emergency kiting." },
            { lvStart = 53, lvEnd = 57, tree = "Fury", talent = "Enrage", ranks = "5/5", note = "+10% Physical damage after taking hits." },
            { lvStart = 58, lvEnd = 58, tree = "Fury", talent = "Reckless Swings", ranks = "1/1", note = "+20 Rage over next 4 swings." },
            { lvStart = 59, lvEnd = 60, tree = "Arms", talent = "Deflection", ranks = "2/5", note = "+2% Parry chance." },
        },
    },
    RAID = {
        label = "Endgame Raid Main Tank (5/15/31)",
        split = "5 / 15 / 31",
        summary = "Maximum boss survivability for Barrow Deeps, Hyjal Summit & Onyxia's Lair: Deflection + Anticipation + 4-min Shield Wall.",
        steps = {
            { lvStart = 10, lvEnd = 14, tree = "Protection", talent = "Shield Specialization", ranks = "5/5", note = "+5% Block & 5 Rage on Block." },
            { lvStart = 15, lvEnd = 19, tree = "Protection", talent = "Anticipation", ranks = "5/5", note = "+20 Defense skill toward the 440 crit-immune cap." },
            { lvStart = 20, lvEnd = 22, tree = "Protection", talent = "Improved Revenge", ranks = "3/3", note = "+60% Revenge damage." },
            { lvStart = 23, lvEnd = 23, tree = "Protection", talent = "Last Stand", ranks = "1/1", note = "Mandatory raid survival cooldown." },
            { lvStart = 24, lvEnd = 25, tree = "Protection", talent = "Master of Defense", ranks = "2/2", note = "5 Rage on Dodge/Parry." },
            { lvStart = 26, lvEnd = 28, tree = "Protection", talent = "Defiance", ranks = "3/3", note = "+20% extra threat in Defensive Stance with a shield (7/13/20%)." },
            { lvStart = 29, lvEnd = 29, tree = "Protection", talent = "Vanguard", ranks = "1/1", note = "Charge in Defensive Stance." },
            { lvStart = 30, lvEnd = 31, tree = "Protection", talent = "Improved Shield Wall", ranks = "2/2", note = "4-minute Shield Wall for every boss attempt." },
            { lvStart = 32, lvEnd = 32, tree = "Protection", talent = "Concussion Blow", ranks = "1/1", note = "Unlocks Shield Slam + add stun." },
            { lvStart = 33, lvEnd = 34, tree = "Protection", talent = "Focused Rage", ranks = "2/3", note = "Cheaper offensive threat abilities." },
            { lvStart = 35, lvEnd = 39, tree = "Protection", talent = "Bastion", ranks = "5/5", note = "+10% damage & threat with shield." },
            { lvStart = 40, lvEnd = 40, tree = "Protection", talent = "Shield Slam", ranks = "1/1", note = "Highest single-target boss threat." },
            { lvStart = 41, lvEnd = 45, tree = "Arms", talent = "Deflection", ranks = "5/5", note = "+5% Parry (avoidance + Parry Haste threat!)." },
            { lvStart = 46, lvEnd = 50, tree = "Fury", talent = "Cruelty", ranks = "5/5", note = "+5% melee Crit for snap boss threat." },
            { lvStart = 51, lvEnd = 55, tree = "Fury", talent = "Lingering Rage", ranks = "5/5", note = "Hold Rage between trash & boss pulls (or Unbridled Wrath)." },
            { lvStart = 56, lvEnd = 60, tree = "Fury", talent = "Enrage", ranks = "5/5", note = "+10% Physical damage from taking boss hits." },
        },
    },
}

--------------------------------------------------------------------------------
-- 4. WoW: Forever Legacy Skill Tree Assistant (16-Point Launch Cap)
--    Real Trees: Adventure, Resourcefulness, Professions
--------------------------------------------------------------------------------
ns.Data.LegacyPresets = {
    TANK_LEVELING = {
        label = "Tank Leveling 1-59 (Fast & Zero Downtime)",
        summary = "16 Points — Adventure (16/16). Eliminates Warrior food downtime with Thrill of Adventure and unlocks Protection talents 5 levels early via Talented!",
        steps = {
            { pts = "1 - 5", tree = "Adventure", perk = "Thrill of Adventure", ranks = "5/5", note = "+5% HP regen over 10s after every non-trivial kill. Huge sustain for Warriors!" },
            { pts = "6 - 10", tree = "Adventure", perk = "Well Rested", ranks = "5/5", note = "+20% faster Rested XP gain & cap (also unlocks Talented)." },
            { pts = "11 - 15", tree = "Adventure", perk = "Talented", ranks = "5/5", note = "Get talent points up to 5 levels early (unlock Shield Slam at Lv 35 instead of 40!)." },
            { pts = "16", tree = "Adventure", perk = "Field Medicine", ranks = "1/2", note = "-5s bandage cooldown for clutch Warrior self-heals (or Frequent Flier for cheap fast flights)." },
        },
    },
    TANK_RAID = {
        label = "Level 60 Dungeon & Raid Tank (Endgame)",
        summary = "16 Points — Resourcefulness (13) + Adventure (3). Slashes tank repair bills by 40%, extends raid/camp/food buffs, and boosts faction rep.",
        steps = {
            { pts = "1 - 5", tree = "Resourcefulness", perk = "Reinforce", ranks = "5/5", note = "-40% durability loss on death! Massive gold saver for Plate tanks during progression." },
            { pts = "6 - 7", tree = "Resourcefulness", perk = "Permanence", ranks = "2/2", note = "Long-duration party buffs & Camp benefits last 50% longer." },
            { pts = "8 - 10", tree = "Resourcefulness", perk = "Gourmand", ranks = "3/3", note = "Tank Stamina/Stat food buffs last 100% longer!" },
            { pts = "11 - 13", tree = "Resourcefulness", perk = "Diplomat", ranks = "3/5", note = "+6% Reputation gain for Guardians of Hyjal / Argent Dawn tank gear." },
            { pts = "14 - 16", tree = "Adventure", perk = "Field Guide", ranks = "3/3", note = "-24% Camp cooldown so your raid/dungeon camp buffs are always ready." },
        },
    },
    TANK_PROFESSIONS = {
        label = "Tank + Blacksmithing / Mining Gold Maker",
        summary = "16 Points — Adventure (11) + Professions (5). Great if you are leveling Mining + Blacksmithing or Engineering alongside tanking.",
        steps = {
            { pts = "1 - 5", tree = "Adventure", perk = "Thrill of Adventure", ranks = "5/5", note = "Passive self-healing on kills while farming ore/mobs." },
            { pts = "6 - 10", tree = "Professions", perk = "Bountiful Harvest", ranks = "5/5", note = "+100% scarce materials (Pyrite, gems, etc.) from Mining! (Swap to Working Overtime for cheaper Blacksmithing skill-ups)." },
            { pts = "11 - 13", tree = "Adventure", perk = "Field Guide", ranks = "3/3", note = "Faster Camp cooldown while out farming." },
            { pts = "14 - 15", tree = "Adventure", perk = "Field Medicine", ranks = "2/2", note = "-10s bandage cooldown." },
            { pts = "16", tree = "Adventure", perk = "Frequent Flier", ranks = "1/1", note = "50% cheaper & 20% faster flight paths across Azeroth." },
        },
    },
}

ns.Data.LegacyEarningTips = {
    "Classes (27 pts): Reach Lv 25, 45, and 60 on each class (3 pts each).",
    "Tradeskills (18 pts): Reach skill 150, 225, and 300 in crafting professions (3 pts each).",
    "Adventure (8 pts): Dungeon completions, raid bosses, exploration, and key questlines.",
    "PvP (11 pts): Honor ranks, BG faction Exalted, and weekly Field of Honor journeys.",
    "Cap Tip: You can spend up to 16 Legacy Points per character independently (respec at class trainer).",
}

--------------------------------------------------------------------------------
-- 5. Complete WoW: Forever 1.60.1 Warrior Trainer Database (Levels 1-60)
--    priority: "MUST" (green), "OPT" (yellow), "SKIP" (gray - save gold!)
--------------------------------------------------------------------------------
ns.Data.TrainerSpells = {
    -- Level 1-10
    { level = 1,  name = "Battle Stance",      rank = 1, priority = "MUST", note = "Starting stance." },
    { level = 1,  name = "Heroic Strike",      rank = 1, priority = "MUST", note = "Starting rage dump." },
    { level = 1,  name = "Battle Shout",       rank = 1, priority = "MUST", note = "Core party Attack Power buff." },
    { level = 4,  name = "Charge",             rank = 1, priority = "MUST", note = "Essential pull opener & Rage generator." },
    { level = 4,  name = "Rend",               rank = 1, priority = "OPT",  note = "Helpful early solo bleed; optional in dungeons." },
    { level = 6,  name = "Thunder Clap",       rank = 1, priority = "MUST", note = "Core AoE threat & -20% enemy attack speed (works in Def Stance in Forever!)." },
    { level = 8,  name = "Hamstring",          rank = 1, priority = "OPT",  note = "Stops dungeon runners from pulling extra packs." },
    { level = 8,  name = "Heroic Strike",      rank = 2, priority = "OPT",  note = "Nice early damage, can skip later ranks if saving for mount." },
    { level = 10, name = "Defensive Stance",   rank = 1, priority = "MUST", quest = true, note = "CLASS QUEST (Lv 10): 'Bartleby's Mug' from Stormwind / Goldshire trainer! Mandatory for tanking (+80% threat, -10% dmg taken)." },
    { level = 10, name = "Taunt",              rank = 1, priority = "MUST", note = "Core tank spell: forces loose mobs back onto you (8s CD in Forever)." },
    { level = 10, name = "Sunder Armor",       rank = 1, priority = "MUST", note = "Core single-target threat filler & armor shred." },
    { level = 10, name = "Bloodrage",          rank = 1, priority = "MUST", note = "Free Rage at the start of every pull." },
    { level = 10, name = "Rend",               rank = 2, priority = "SKIP", note = "Low priority for Prot — save silver." },

    -- Level 12-20
    { level = 12, name = "Shield Bash",        rank = 1, priority = "MUST", note = "Core Defensive Stance caster interrupt (silences with Imp Shield Bash!)." },
    { level = 12, name = "Battle Shout",       rank = 2, priority = "MUST", note = "Stronger AP buff for you & group." },
    { level = 12, name = "Overpower",          rank = 1, priority = "SKIP", note = "Requires Battle Stance; Prot stays in Defensive Stance." },
    { level = 14, name = "Revenge",            rank = 1, priority = "MUST", note = "YOUR #1 TANK ABILITY! Cheap, massive threat & damage after Block/Dodge/Parry." },
    { level = 14, name = "Demoralizing Shout", rank = 1, priority = "MUST", note = "Reduces melee damage of all nearby enemies for 45s." },
    { level = 14, name = "Tactical Mastery",   rank = 1, priority = "MUST", note = "NEW IN FOREVER: Trained passively! Keep 10 Rage on stance swaps." },
    { level = 16, name = "Shield Block",       rank = 1, priority = "MUST", note = "CORE TANK ABILITY! +75% Block (2 charges), procs Revenge & Shield Spec Rage, off-GCD!" },
    { level = 16, name = "Mocking Blow",       rank = 1, priority = "OPT",  note = "Backup taunt (requires Battle Stance)." },
    { level = 16, name = "Heroic Strike",      rank = 3, priority = "OPT",  note = "Buy if comfortable on silver; Rage usually goes to Revenge/Sunder." },
    { level = 18, name = "Thunder Clap",       rank = 2, priority = "MUST", note = "Higher AoE snap threat." },
    { level = 18, name = "Disarm",             rank = 1, priority = "OPT",  note = "Great mitigation vs hard-hitting weapon mobs in dungeons." },
    { level = 20, name = "Victory Rush",       rank = 1, priority = "MUST", note = "NEW IN FOREVER! Free attack after kills that heals 10% max HP — cuts downtime hugely!" },
    { level = 20, name = "Cleave",             rank = 1, priority = "MUST", note = "AoE Rage dump hitting 2 targets in dungeons." },
    { level = 20, name = "Retaliation",        rank = 1, priority = "OPT",  note = "15-min CD (down from 30m in Forever); fun for solo Battle Stance AoE." },
    { level = 20, name = "Slam",               rank = 1, priority = "SKIP", note = "2H DPS spell — skip while tanking." },
    { level = 20, name = "Rend",               rank = 3, priority = "SKIP", note = "Skip to save gold." },

    -- Level 22-30
    { level = 22, name = "Battle Shout",       rank = 3, priority = "MUST", note = "More AP = more Revenge & Sunder threat." },
    { level = 22, name = "Sunder Armor",       rank = 2, priority = "MUST", note = "Higher armor reduction & threat." },
    { level = 22, name = "Intimidating Shout", rank = 1, priority = "OPT",  note = "Emergency AoE fear (careful not to pull extra packs in dungeons!)." },
    { level = 24, name = "Revenge",            rank = 2, priority = "MUST", note = "Always train every Revenge rank immediately!" },
    { level = 24, name = "Demoralizing Shout", rank = 2, priority = "MUST", note = "Stronger enemy AP reduction." },
    { level = 24, name = "Execute",            rank = 1, priority = "OPT",  note = "Good solo finisher, rarely used in Defensive Stance." },
    { level = 24, name = "Heroic Strike",      rank = 4, priority = "OPT",  note = "Train if you have spare gold." },
    { level = 26, name = "Challenging Shout",  rank = 1, priority = "MUST", note = "AoE Taunt! Lifesaver when a pull goes wrong." },
    { level = 26, name = "Charge",             rank = 2, priority = "MUST", note = "More opening Rage on every Charge!" },
    { level = 26, name = "Mocking Blow",       rank = 2, priority = "SKIP", note = "Rank 1 still forces target to attack you; save gold." },
    { level = 28, name = "Shield Wall",        rank = 1, priority = "MUST", note = "ULTIMATE TANK COOLDOWN! -60% damage taken for 12s (4-min CD with Imp Shield Wall)." },
    { level = 28, name = "Thunder Clap",       rank = 3, priority = "MUST", note = "Stronger AoE pack threat." },
    { level = 28, name = "Overpower",          rank = 2, priority = "SKIP", note = "Skip as Prot." },
    { level = 30, name = "Berserker Stance",   rank = 1, priority = "OPT",  note = "Trained directly at Lv 30 in Forever; needed for Intercept & Berserker Rage." },
    { level = 30, name = "Berserker Rage",     rank = 1, priority = "MUST", note = "Fear immunity & break! Crucial for fear bosses (Onyxia, dungeons)." },
    { level = 30, name = "Intercept",          rank = 1, priority = "OPT",  note = "In-combat gap closer (requires Berserker Stance)." },
    { level = 30, name = "Cleave",             rank = 2, priority = "MUST", note = "Stronger 2-target dungeon cleave." },
    { level = 30, name = "Rend",               rank = 4, priority = "SKIP", note = "Skip to save for Lv 40 mount." },
    { level = 30, name = "Slam",               rank = 2, priority = "SKIP", note = "Skip as Prot." },

    -- Level 32-40
    { level = 32, name = "Battle Shout",       rank = 4, priority = "MUST", note = "Always keep Battle Shout updated." },
    { level = 32, name = "Shield Bash",        rank = 2, priority = "SKIP", note = "Rank 1 interrupts identically; only buy for minor extra damage." },
    { level = 32, name = "Heroic Strike",      rank = 5, priority = "OPT",  note = "Wait until after Lv 40 mount if tight on gold." },
    { level = 32, name = "Hamstring",          rank = 2, priority = "SKIP", note = "Rank 1 slows identically — skip!" },
    { level = 32, name = "Execute",            rank = 2, priority = "SKIP", note = "Skip until 60 if saving gold." },
    { level = 34, name = "Revenge",            rank = 3, priority = "MUST", note = "Always buy immediately!" },
    { level = 34, name = "Sunder Armor",       rank = 3, priority = "MUST", note = "Core threat & armor shred upgrade." },
    { level = 34, name = "Demoralizing Shout", rank = 3, priority = "MUST", note = "Stronger damage reduction on packs." },
    { level = 36, name = "Whirlwind",          rank = 1, priority = "SKIP", note = "Requires Berserker Stance; optional DPS spell." },
    { level = 36, name = "Mocking Blow",       rank = 3, priority = "SKIP", note = "Skip while leveling." },
    { level = 38, name = "Thunder Clap",       rank = 4, priority = "MUST", note = "Stronger AoE threat." },
    { level = 38, name = "Pummel",             rank = 1, priority = "SKIP", note = "Shield Bash is your Defensive Stance interrupt." },
    { level = 38, name = "Slam",               rank = 3, priority = "SKIP", note = "Skip as Prot." },
    { level = 40, name = "Plate Mail",         rank = 1, priority = "MUST", note = "MILESTONE! Train Plate Armor at Lv 40 — huge Armor boost!" },
    { level = 40, name = "Cleave",             rank = 3, priority = "MUST", note = "Stronger dungeon cleave." },
    { level = 40, name = "Heroic Strike",      rank = 6, priority = "OPT",  note = "Buy after mount & Shield Slam." },
    { level = 40, name = "Rend",               rank = 5, priority = "SKIP", note = "Skip while leveling." },
    { level = 40, name = "Execute",            rank = 3, priority = "SKIP", note = "Skip while leveling." },

    -- Level 42-50
    { level = 42, name = "Battle Shout",       rank = 5, priority = "MUST", note = "Stronger party AP buff." },
    { level = 42, name = "Intercept",          rank = 2, priority = "SKIP", note = "Rank 1 still charges & stuns identically." },
    { level = 44, name = "Revenge",            rank = 4, priority = "MUST", note = "Always buy immediately!" },
    { level = 44, name = "Demoralizing Shout", rank = 4, priority = "MUST", note = "Stronger melee debuff." },
    { level = 44, name = "Overpower",          rank = 3, priority = "SKIP", note = "Skip as Prot." },
    { level = 46, name = "Sunder Armor",       rank = 4, priority = "MUST", note = "Core threat & armor shred." },
    { level = 46, name = "Charge",             rank = 3, priority = "MUST", note = "Max opening Rage on Charge!" },
    { level = 46, name = "Mocking Blow",       rank = 4, priority = "SKIP", note = "Skip." },
    { level = 46, name = "Slam",               rank = 4, priority = "SKIP", note = "Skip." },
    { level = 48, name = "Shield Slam",        rank = 2, priority = "MUST", note = "TALENT SPELL UPGRADE! Huge threat boost — buy immediately!" },
    { level = 48, name = "Thunder Clap",       rank = 5, priority = "MUST", note = "Higher AoE snap threat." },
    { level = 48, name = "Heroic Strike",      rank = 7, priority = "OPT",  note = "Good threat dump when Rage is high." },
    { level = 48, name = "Execute",            rank = 4, priority = "SKIP", note = "Optional." },
    { level = 50, name = "Cleave",             rank = 4, priority = "MUST", note = "Stronger dungeon AoE dump." },
    { level = 50, name = "Recklessness",       rank = 1, priority = "OPT",  note = "Risky while tanking (+20% dmg taken); situational burst." },
    { level = 50, name = "Rend",               rank = 6, priority = "SKIP", note = "Optional." },

    -- Level 52-60
    { level = 52, name = "Battle Shout",       rank = 6, priority = "MUST", note = "Always upgrade." },
    { level = 52, name = "Shield Bash",        rank = 3, priority = "OPT",  note = "Buy at endgame." },
    { level = 52, name = "Intercept",          rank = 3, priority = "SKIP", note = "Optional." },
    { level = 54, name = "Shield Slam",        rank = 3, priority = "MUST", note = "Major threat upgrade — buy immediately!" },
    { level = 54, name = "Revenge",            rank = 5, priority = "MUST", note = "Major threat upgrade — buy immediately!" },
    { level = 54, name = "Demoralizing Shout", rank = 5, priority = "MUST", note = "Max rank melee damage reduction for 60 dungeons & raids." },
    { level = 54, name = "Hamstring",          rank = 3, priority = "SKIP", note = "Optional." },
    { level = 54, name = "Slam",               rank = 5, priority = "SKIP", note = "Skip as Prot." },
    { level = 56, name = "Heroic Strike",      rank = 8, priority = "MUST", note = "Important endgame Rage dump." },
    { level = 56, name = "Mocking Blow",       rank = 5, priority = "OPT",  note = "Useful at 60." },
    { level = 56, name = "Execute",            rank = 5, priority = "OPT",  note = "Optional." },
    { level = 58, name = "Sunder Armor",       rank = 5, priority = "MUST", note = "MAX RANK Sunder Armor — mandatory for raids!" },
    { level = 58, name = "Thunder Clap",       rank = 6, priority = "MUST", note = "MAX RANK Thunder Clap — mandatory for 60 dungeons/raids!" },
    { level = 58, name = "Pummel",             rank = 2, priority = "SKIP", note = "Optional." },
    { level = 60, name = "Shield Slam",        rank = 4, priority = "MUST", note = "MAX RANK Shield Slam — mandatory!" },
    { level = 60, name = "Revenge",            rank = 6, priority = "MUST", note = "MAX RANK Revenge — mandatory!" },
    { level = 60, name = "Battle Shout",       rank = 7, priority = "MUST", note = "MAX RANK Battle Shout — mandatory!" },
    { level = 60, name = "Heroic Strike",      rank = 9, priority = "MUST", note = "MAX RANK Heroic Strike — mandatory for raid excess Rage!" },
    { level = 60, name = "Cleave",             rank = 5, priority = "MUST", note = "MAX RANK Cleave — mandatory for multi-mob tanking!" },
    { level = 60, name = "Rend",               rank = 7, priority = "OPT",  note = "Good single-target boss filler at 60." },
    { level = 60, name = "Overpower",          rank = 4, priority = "SKIP", note = "Optional." },
}

--------------------------------------------------------------------------------
-- 6. Human Warrior Class Quests & Stormwind Locations
--------------------------------------------------------------------------------
ns.Data.HumanQuests = {
    {
        level = 10,
        title = "Defensive Stance Quest: 'Bartleby's Mug'",
        where = "Goldshire (Lyria Du Lac) -> Stormwind Old Town (Harry Burlguard / Bartleby)",
        why = "MANDATORY! Unlocks Defensive Stance (+80% threat, -10% damage taken) and lets you tank dungeons.",
    },
    {
        level = 10,
        title = "Stormwind Weapon Master: Woo Ping",
        where = "Stormwind City - Trade District (Weapon Shop)",
        why = "Teaches Swords, Polearms, Staves & Crossbows. Visit Ironforge (Buliwyf) for Axes/Maces/Guns if needed — in WoW: Forever, Human Ruthless (+1% Crit) works with EVERY weapon type!",
    },
    {
        level = 20,
        title = "Victory Rush + Cleave Trainer Visit",
        where = "Stormwind Old Town Barracks (Wu Shen / Ander Germaine / Ilsa Corbin)",
        why = "HUGE Lv 20 power spike: Victory Rush gives a free 10% heal after every kill, and Cleave unlocks 2-target tanking!",
    },
    {
        level = 30,
        title = "Whirlwind / Warrior Weapon Quest & Berserker Stance",
        where = "Warrior Trainer (Berserker Stance + Berserker Rage trained directly at Lv 30 in Forever!)",
        why = "Berserker Rage breaks/prevents Fear — essential for dungeon & raid bosses.",
    },
    {
        level = 40,
        title = "Plate Armor + Shield Slam + Mount Milestone",
        where = "Stormwind Old Town Barracks & Eastvale Logging Camp (Horse Riding)",
        why = "Train Plate Mail immediately for massive Armor, pick Shield Slam in Protection tree, and buy your mount!",
    },
    {
        level = 50,
        title = "Sunken Temple Warrior Class Quest (A Troubled Spirit)",
        where = "Swamp of Sorrows / Sunken Temple",
        why = "Rewards strong pre-60 tanking gear (e.g. Diamond Flask / Tank shoulders/helm depending on Forever reward table).",
    },
}

--------------------------------------------------------------------------------
-- 7. Mining & Blacksmithing Easy Mode Database (WoW: Forever 1.60.1)
--------------------------------------------------------------------------------
ns.Data.AllianceProfTrainers = {
    mining = {
        { tier = "Apprentice (1-75)",    minSkill = 0,   who = "Gelman Stonehand",  where = "Stormwind City (Dwarven District) / Goldshire Mine" },
        { tier = "Journeyman (75-150)",  minSkill = 50,  who = "Gelman Stonehand",  where = "Stormwind City (Dwarven District)" },
        { tier = "Expert (150-225)",     minSkill = 125, who = "Geofram Bouldertoe", where = "Ironforge (The Great Forge)" },
        { tier = "Artisan (225-300)",    minSkill = 200, who = "Geofram Bouldertoe", where = "Ironforge (The Great Forge)" },
    },
    blacksmithing = {
        { tier = "Apprentice (1-75)",    minSkill = 0,   who = "Smith Argus / Dane Lindgren", where = "Goldshire / Stormwind (Dwarven District)" },
        { tier = "Journeyman (75-150)",  minSkill = 50,  who = "Dane Lindgren / Therum Deepforge", where = "Stormwind (Dwarven District) / Ironforge" },
        { tier = "Expert (150-225)",     minSkill = 125, who = "Bengus Deepforge", where = "Ironforge (The Great Forge)" },
        { tier = "Artisan (225-300)",    minSkill = 200, who = "Brikk Keencraft / Ironforge", where = "Booty Bay (Stranglethorn) & Ironforge" },
        { tier = "Armorsmith Spec (200+ / Lv 40)", minSkill = 200, who = "Grumnus Steelshaper", where = "Ironforge (Great Forge) — BEST spec for Prot Tanks!" },
    },
}

-- WoW: Forever 1.60.1 Mining & Smelting Progression:
-- Standard Smelting caps at 185 (with a 140-155 field-mining gap); 185-275 is field mining;
-- 275 unlocks Smelt Azerothium (Pitchblende + Coal) and 300 unlocks Heavy Thorium (Camp Foundry)!
ns.Data.MiningBrackets = {
    { minSkill = 0,   maxSkill = 64,  ore = "Copper + Pyrite",          vein = "Copper Vein (bonus Pyrite!)",         smelt = "Smelt Copper (1-65)",                         zones = "Elwynn Forest, Westfall, Dun Morogh" },
    { minSkill = 65,  maxSkill = 124, ore = "Tin / Silver + Pyrite",    vein = "Tin & Silver Veins (bonus Pyrite!)",  smelt = "Smelt Tin / Bronze / Silver (65-125)",        zones = "Redridge, Duskwood, Wetlands, Hillsbrad" },
    { minSkill = 125, maxSkill = 174, ore = "Iron / Gold + Pyrite/Bauxite", vein = "Iron & Gold Veins (Rockslicer OK!)", smelt = "Smelt Iron (125-140) -> Mine -> Gold (155-185)", zones = "Arathi, Stranglethorn, Desolace, Zephras Isle" },
    { minSkill = 175, maxSkill = 244, ore = "Mithril / Truesilver + Bauxite", vein = "Mithril & Truesilver (bonus Bauxite)", smelt = "Smelt caps at 185 — field mine 185-245!",     zones = "Badlands, Tanaris, Hinterlands, Searing Gorge, Felwood" },
    { minSkill = 245, maxSkill = 274, ore = "Small Thorium + Pitchblende", vein = "Small Thorium (bonus Pitchblende!)",  smelt = "Field mine Thorium -> save Pitchblende!",     zones = "Un'Goro Crater, Blasted Lands, Western Plaguelands" },
    { minSkill = 275, maxSkill = 300, ore = "Rich Thorium / Azerothium / Heavy Thorium", vein = "Rich Thorium & Dark Iron", smelt = "Smelt Azerothium (275) & Heavy Thorium (300)", zones = "Winterspring, EPL, Silithus, Mount Hyjal, Burning Steppes" },
}

-- Tank-Friendly Blacksmithing 1-300 Leveling Path (WoW: Forever 1.60.1 — Belt Buckles, Camp Objects & Metals!)
ns.Data.BlacksmithingRoadmap = {
    { minSkill = 0,   maxSkill = 64,  craft = "Sharpening Wheel (BS 20 Camp!) -> Rough Stones -> Copper Bracers", why = "Sharpening Wheel gives a Camp Strength buff; Sharpening/Weightstones stack with Windfury & Poisons in Forever!" },
    { minSkill = 65,  maxSkill = 124, craft = "Coarse Stones -> Silver Belt Buckle -> Rough/Silvered Bronze", why = "Craft a Silver Belt Buckle for permanent waist stats & cheap early tank Mail upgrades." },
    { minSkill = 125, maxSkill = 174, craft = "Anvil Blueprint (BS 140) -> Iron Belt Buckle -> Iron Shield Spike", why = "Farm Blueprint: Anvil (Gilnid, Deadmines) & Rock Garden (Excavation Site: Wetlands) + Iron Shield Spike!" },
    { minSkill = 175, maxSkill = 224, craft = "Solid Stones -> Mithril Belt Buckle -> Steel Plate -> Mithril Spike", why = "At Lv 40 (BS 200), choose ARMORSMITH in Ironforge & upgrade to Mithril Belt Buckle + Shield Spike." },
    { minSkill = 225, maxSkill = 264, craft = "Mithril Spurs / Heavy Mithril Gauntlets -> Dense Sharpening Stones", why = "Mithril Spurs (+4% mount speed) + Dense Sharpening/Weightstones (+8 dmg, stackable!)." },
    { minSkill = 265, maxSkill = 300, craft = "Arcanite Belt Buckle -> Master Forge (300) -> Azerothium & Heavy Thorium Plate", why = "Unlock Master Forge, Repair All perk, Azerothium Legplates, Heavy Thorium Gauntlets & 440 Def Plate!" },
}

-- Interactive Tank Craftables & WoW: Forever 1.60.1 Milestones Checklist
ns.Data.BlacksmithingTankChecklist = {
    { id = "pick_hammer",    minSkill = 1,   label = "Carry Mining Pick + Blacksmith Hammer (or Rockslicer)",     note = "Required to mine & forge (Deadmines axe Rockslicer also mines Copper-Iron without Mining!)." },
    { id = "first_aid_pots", minSkill = 1,   label = "Train First Aid (Crafts ALL Healing Potions in Forever!)",  note = "In Forever 1.60.1, Healing Potions moved from Alchemy to First Aid (Minor 1 -> Major 275)!" },
    { id = "sharp_wheel",    minSkill = 20,  label = "Unlock Camp Object: Sharpening Wheel (BS 20)",              note = "Deploy at campfires for a free Strength buff while questing & before dungeons." },
    { id = "rough_stone",    minSkill = 1,   label = "Apply Sharpening / Weightstone (Stacks w/ Windfury!)",      note = "Use our 1-tap BUFF macro (/tank stone) — stacks cleanly with Windfury & Poisons in Forever." },
    { id = "camp_anvil",     minSkill = 140, label = "Loot Blueprint: Anvil (BS 140) & Rock Garden (Mining 140)", note = "Anvil drops from Gilnid (Deadmines); Rock Garden drops in Excavation Site: Wetlands (spawns veins + Lodestone AP buff!)." },
    { id = "iron_spike",     minSkill = 150, label = "Craft Iron Shield Spike + Belt Buckles (Silver -> Arcanite)", note = "Shield Spikes add AoE block threat; Forever's 4-tier Belt Buckles add permanent waist stats!" },
    { id = "armorsmith",     minSkill = 200, label = "Choose Armorsmith Specialization (Lv 40 / BS 200)",         note = "Grumnus Steelshaper in Ironforge — unlocks top Forever Plate & Defense tank crafts." },
    { id = "mithril_spike",  minSkill = 215, label = "Upgrade to Mithril Shield Spike + Mithril Belt Buckle",     note = "Stronger block threat, waist stat upgrade & Mithril Spurs (+4% mount speed)." },
    { id = "ez_thro",        minSkill = 1,   label = "Stock Ez-Thro Dynamite (No Engineering needed!)",           note = "WoW: Forever removed Engineering requirement — great ranged AoE pull tool!" },
    { id = "thorium_spike",  minSkill = 250, label = "Craft Thorium Shield Spike + Imperial / Azerothium Plate",  note = "Save Pitchblende + Coal to smelt Azerothium Bars at Mining 275 (Azerothium Legplates!)." },
    { id = "master_forge",   minSkill = 300, label = "Unlock Master Forge (BS 300), Heavy Thorium & Repair All",  note = "Mobile camp crafting/repairs, free Blacksmith Repair All perk, and 440 Defense raid crafts!" },
}

-- WoW: Forever 1.60.1 Tank Consumables Quick Reference (First Aid Potions, Stacking Elixirs & Hyjal Flasks)
ns.Data.TankConsumables = {
    { cat = "First Aid Potions", name = "Minor -> Major Healing Potions (FA 1-275)", note = "Forever moved ALL Healing Potions from Alchemy to First Aid (vials + herbs + cooking spices)!" },
    { cat = "Stacking Elixirs",  name = "Elixir of the Phalanx (Lv 55)",             note = "+400 Health & +500 Armor for 30m — Elixirs STACK in WoW: Forever!" },
    { cat = "Stacking Elixirs",  name = "Elixir of the Grizzly (Lv 55)",             note = "+25 Strength & +2% Crit for 30m — stacks with Phalanx & other elixirs!" },
    { cat = "Hyjal/Barrow Flask",name = "Flask of Natural Precision (Lv 60)",        note = "+60 Stamina & +5% Expertise (reduced dodge/parry) in Mount Hyjal, Hyjal Summit & Barrow Deeps!" },
    { cat = "Hyjal/Barrow Flask",name = "Flask of Natural Accuracy (Lv 60)",         note = "+60 Stamina & +5% Hit Chance in Mount Hyjal, Hyjal Summit & Barrow Deeps!" },
}

-- Best-to-Worst Weapon Stones (Auto-detected in bags for 1-click HTEM_STONE macro!)
-- isBlunt = false -> Sharpening Stone (Swords/Axes/Daggers), isBlunt = true -> Weightstone (Maces)
ns.Data.WeaponStones = {
    { name = "Elemental Sharpening Stone", rank = 6, isBlunt = false, bonus = "+2% Crit (30m)" },
    { name = "Dense Sharpening Stone",     rank = 5, isBlunt = false, bonus = "+8 Weapon Dmg (30m)" },
    { name = "Dense Weightstone",          rank = 5, isBlunt = true,  bonus = "+8 Mace Dmg (30m)" },
    { name = "Solid Sharpening Stone",     rank = 4, isBlunt = false, bonus = "+6 Weapon Dmg (30m)" },
    { name = "Solid Weightstone",          rank = 4, isBlunt = true,  bonus = "+6 Mace Dmg (30m)" },
    { name = "Heavy Sharpening Stone",     rank = 3, isBlunt = false, bonus = "+4 Weapon Dmg (30m)" },
    { name = "Heavy Weightstone",          rank = 3, isBlunt = true,  bonus = "+4 Mace Dmg (30m)" },
    { name = "Coarse Sharpening Stone",    rank = 2, isBlunt = false, bonus = "+3 Weapon Dmg (30m)" },
    { name = "Coarse Weightstone",         rank = 2, isBlunt = true,  bonus = "+3 Mace Dmg (30m)" },
    { name = "Rough Sharpening Stone",     rank = 1, isBlunt = false, bonus = "+2 Weapon Dmg (30m)" },
    { name = "Rough Weightstone",          rank = 1, isBlunt = true,  bonus = "+2 Mace Dmg (30m)" },
}

-- Smart Tooltip Tags for Mining / Blacksmithing Materials
ns.Data.ProfessionMaterials = {
    ["Copper Ore"]           = { cat = "ORE",   tip = "Smelt at Mining 1-65 (save bonus Pyrite!) | Early BS Copper gear" },
    ["Copper Bar"]           = { cat = "BAR",   tip = "Used for BS 1-90 (Copper Bracers, Bronze Bars)" },
    ["Tin Ore"]              = { cat = "ORE",   tip = "Smelt at Mining 65+ & mix with Copper for Bronze Bars" },
    ["Tin Bar"]              = { cat = "BAR",   tip = "Combine with Copper Bar -> Bronze Bar (BS 65-125)" },
    ["Bronze Bar"]           = { cat = "BAR",   tip = "Core BS 65-125 tank Mail & Silvered Bronze crafts" },
    ["Silver Ore"]           = { cat = "ORE",   tip = "Rare vein! Smelt at Mining 75+ for easy skill-ups" },
    ["Silver Bar"]           = { cat = "BAR",   tip = "Used for Silvered Bronze & Blacksmithing Rods" },
    ["Iron Ore"]             = { cat = "ORE",   tip = "Smelt at Mining 125+ -> Iron & Steel Bars (Shield Spikes!)" },
    ["Iron Bar"]             = { cat = "BAR",   tip = "Keep for Iron Shield Spike (BS 150) & Steel Bars!" },
    ["Steel Bar"]            = { cat = "BAR",   tip = "Used for BS 165-210 Steel Plate tank armor!" },
    ["Gold Ore"]             = { cat = "ORE",   tip = "Rare vein! Smelt at Mining 155+ for free skill-ups" },
    ["Gold Bar"]             = { cat = "BAR",   tip = "Used for Golden Scale & Truesilver/BS rods" },
    ["Mithril Ore"]          = { cat = "ORE",   tip = "Smelt at Mining 175+ -> Mithril Shield Spike & Plate!" },
    ["Mithril Bar"]          = { cat = "BAR",   tip = "Keep for Armorsmith quest, Mithril Shield Spike & Spurs!" },
    ["Truesilver Ore"]       = { cat = "ORE",   tip = "Rare vein! Smelt at Mining 230+ for easy skill-ups" },
    ["Truesilver Bar"]       = { cat = "BAR",   tip = "Used for Armorsmith quest & Lv 50-60 tank crafts" },
    ["Thorium Ore"]          = { cat = "ORE",    tip = "Field mine at 245-300 -> Imperial Plate, Shield Spikes & 440 Def gear" },
    ["Thorium Bar"]          = { cat = "BAR",    tip = "Keep for Thorium Shield Spike, Imperial Plate & 440 Def gear!" },
    ["Heavy Thorium Ore"]    = { cat = "ORE",    tip = "NEW IN FOREVER! Smelt at Mining 300 (Camp Foundry) -> Heavy Thorium Bars!" },
    ["Heavy Thorium Bar"]    = { cat = "BAR",    tip = "NEW IN FOREVER! Endgame BS metal (Heavy Thorium Gauntlets & raid crafts)." },
    ["Dark Iron Ore"]        = { cat = "ORE",    tip = "High-end tank ore! Smelt in Blackrock Depths for Fire Res/Tank Plate" },
    ["Dark Iron Bar"]        = { cat = "BAR",    tip = "Endgame Raid Tank Plate & Fire Resistance gear" },
    ["Pyrite"]               = { cat = "SCARCE", tip = "RARE FOREVER SCARCE ORE! Bonus drop from Copper-Iron veins — DO NOT vendor!" },
    ["Bauxite"]              = { cat = "SCARCE", tip = "RARE FOREVER SCARCE ORE! Bonus drop from Gold & Mithril veins — KEEP!" },
    ["Pitchblende"]          = { cat = "SCARCE", tip = "RARE FOREVER SCARCE ORE! Smelt 2x + 1x Coal at Mining 275 -> Azerothium Bar!" },
    ["Coal"]                 = { cat = "STONE",  tip = "Keep for Steel & WoW: Forever Azerothium Bar smelting (Mining 275)!" },
    ["Azerothium Bar"]       = { cat = "BAR",    tip = "NEW IN FOREVER! Smelted at Mining 275 -> Azerothium Legplates & BiS crafts!" },
    ["Rough Stone"]          = { cat = "STONE",  tip = "Craft Rough Sharpening Stones (stacks w/ Windfury!) & Grinding Stones (BS 1-65)" },
    ["Coarse Stone"]         = { cat = "STONE",  tip = "Craft Coarse Sharpening/Grinding Stones (BS 65-125)" },
    ["Heavy Stone"]          = { cat = "STONE",  tip = "Craft Heavy Grinding Stones, Iron Shield Spikes & Rock Garden camp objects!" },
    ["Solid Stone"]          = { cat = "STONE",  tip = "Craft Solid Grinding Stones & Mithril Shield Spikes (BS 175-250)" },
    ["Dense Stone"]          = { cat = "STONE",  tip = "Craft Dense Sharpening/Weightstones (+8 dmg) & Thorium Spikes!" },
    ["Iron Shield Spike"]    = { cat = "TANK",   tip = "Apply to Shield: deals damage & AoE threat every time you Block!" },
    ["Mithril Shield Spike"] = { cat = "TANK",   tip = "Apply to Shield: strong passive AoE threat on Shield Block!" },
    ["Thorium Shield Spike"] = { cat = "TANK",   tip = "BiS Dungeon Shield Spike: massive threat on every Block!" },
    ["Silver Belt Buckle"]   = { cat = "BUCKLE", tip = "NEW IN FOREVER! Tier 1 BS Belt Buckle — adds permanent stats to your waist!" },
    ["Iron Belt Buckle"]     = { cat = "BUCKLE", tip = "NEW IN FOREVER! Tier 2 BS Belt Buckle — permanent waist stat upgrade!" },
    ["Mithril Belt Buckle"]  = { cat = "BUCKLE", tip = "NEW IN FOREVER! Tier 3 BS Belt Buckle — strong mid/late waist upgrade!" },
    ["Arcanite Belt Buckle"] = { cat = "BUCKLE", tip = "NEW IN FOREVER! Tier 4 BiS BS Belt Buckle — endgame waist stat upgrade!" },
    ["Sharpening Wheel"]     = { cat = "CAMP",   tip = "NEW IN FOREVER! BS 20 Camp Object — deploy at campfires for Strength buff!" },
    ["Blueprint: Anvil"]     = { cat = "CAMP",   tip = "NEW IN FOREVER! BS 140 Camp Blueprint (Gilnid, Deadmines) — field crafting!" },
    ["Blueprint: Rock Garden"] = { cat = "CAMP", tip = "NEW IN FOREVER! Mining 140 Blueprint (Excavation Site: Wetlands) — spawns veins + Lodestone AP buff!" },
    ["Rock Garden"]          = { cat = "CAMP",   tip = "NEW IN FOREVER! Mining 140 Camp Object — grows ore veins + Lodestone AP buff!" },
    ["Master Forge"]         = { cat = "CAMP",   tip = "NEW IN FOREVER! BS 300 Camp Station — mobile crafting & field repairs!" },
    ["Rockslicer"]           = { cat = "TANK",   tip = "FOREVER TIP: Deadmines axe with charges that mine Copper-Iron veins even without Mining!" },
    ["Elixir of the Phalanx"]= { cat = "TANK",   tip = "NEW IN FOREVER! +400 HP & +500 Armor (30m) — Elixirs STACK in Forever!" },
    ["Elixir of the Grizzly"]= { cat = "TANK",   tip = "NEW IN FOREVER! +25 Str & +2% Crit (30m) — stacks with Phalanx!" },
    ["Flask of Natural Precision"] = { cat = "TANK", tip = "NEW IN FOREVER! +60 Stam & +5% Expertise in Mount Hyjal / Hyjal Summit / Barrow Deeps!" },
    ["Flask of Natural Accuracy"]  = { cat = "TANK", tip = "NEW IN FOREVER! +60 Stam & +5% Hit in Mount Hyjal / Hyjal Summit / Barrow Deeps!" },
    ["Ez-Thro Dynamite"]     = { cat = "TANK",   tip = "No Engineering needed in WoW: Forever! Great ranged AoE pull tool." },
    ["Ez-Thro Dynamite II"]  = { cat = "TANK",   tip = "No Engineering needed in WoW: Forever! Strong ranged AoE pull tool." },
}

