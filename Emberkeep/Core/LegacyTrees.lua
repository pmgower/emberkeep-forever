-- LegacyTrees: the three Legacy trees and their 21 perks, as facts. Pure Lua.
--
-- Node and spell ids, ranks, gates and the value of each rank are from
-- Forever's client data (build 1.60.1), as published by the authors of
-- MidnightHelper and Everloot. The words are ours. Each tree also has two
-- "Unknown" nodes for a later update, which can't be bought and aren't here.
local _, ns = ...
ns = ns or {}
local LegacyTrees = {}
ns.LegacyTrees = LegacyTrees

-- The most a character can spend, until the game tells us otherwise.
LegacyTrees.CAP = 16

-- Points spent in a tree before each of its columns opens.
LegacyTrees.GATES = { 0, 5, 10 }

-- What the account gets for points earned, spent or not.
LegacyTrees.REWARDS = {
  { at = 15, name = "Replica Ironforge Air Rifle" },
  { at = 25, name = "Spectral Bear Cub" },
  { at = 40, name = "Spectral Bear Tabard" },
  { at = 55, name = "Reins of the Spectral Bear" },
}

-- A perk: node, spell, name, the column it's in, the perk that must be full
-- first (needs, a node), and values, one per rank, which fill the # in text.
LegacyTrees.TREES = {
  {
    id = 1187,
    name = "Professions",
    short = "Prof.",
    rgb = { 0.85, 0.58, 0.42 },
    perks = {
      {
        node = 110290,
        spell = 1225451,
        name = "Working Overtime",
        column = 1,
        values = { 4, 8, 12, 16, 20 },
        text = "+#% chance of a skill-up from any tradeskill",
      },
      {
        node = 110291,
        spell = 1225435,
        name = "Bountiful Harvest",
        column = 1,
        values = { 20, 40, 60, 80, 100 },
        text = "#% more likely to find Scarce materials when gathering",
      },
      {
        node = 110289,
        spell = 1225457,
        name = "Master Chef",
        column = 2,
        values = { 10, 20, 30, 40, 50 },
        text = "#% chance to cook an extra result",
      },
      {
        node = 110286,
        spell = 1225459,
        name = "Bartering",
        column = 2,
        values = { 5, 10 },
        text = "vendor prices are #% lower",
      },
      {
        node = 110292,
        spell = 1225456,
        name = "Performance Bonus",
        column = 2,
        needs = 110291,
        values = { 5, 10, 15 },
        text = "#% chance of double Merchant's Favor for a crate",
      },
      {
        node = 110293,
        spell = 1225455,
        name = "Luremaster",
        column = 2,
        values = { 25, 50 },
        text = "#% chance to catch an extra fish with a lure on",
      },
      {
        node = 110284,
        spell = 1225469,
        name = "Dedicated Study",
        column = 3,
        needs = 110286,
        values = { 1 },
        text = "+1 in your lowest tradeskill, on a 23 hour cooldown",
      },
    },
  },
  {
    id = 1188,
    name = "Adventure",
    short = "Adv.",
    rgb = { 0.67, 0.59, 0.85 },
    perks = {
      {
        node = 110301,
        spell = 1225478,
        name = "Well Rested",
        column = 1,
        values = { 4, 8, 12, 16, 20 },
        text = "rested XP builds #% faster and its cap is #% higher",
      },
      {
        node = 110296,
        spell = 1225472,
        name = "Thrill of Adventure",
        column = 1,
        values = { 1, 2, 3, 4, 5 },
        text = "killing blows restore #% health and mana, outdoors only",
      },
      {
        node = 110305,
        spell = 1225477,
        name = "High Alert",
        column = 2,
        values = { 1, 2 },
        text = "spot stealthed enemies as if you were # higher in level",
      },
      {
        node = 110298,
        spell = 1225474,
        name = "Talented",
        column = 2,
        needs = 110301,
        values = { 9, 8, 7, 6, 5 },
        text = "talent points start at level # instead of 10",
      },
      {
        node = 110304,
        spell = 1225479,
        name = "Field Guide",
        column = 2,
        values = { 8, 17, 25 },
        text = "the cooldown on adding camp features is #% shorter",
      },
      {
        node = 110303,
        spell = 1225475,
        name = "Field Medicine",
        column = 2,
        values = { 5, 10 },
        text = "Recently Bandaged is # sec shorter, outdoors only",
      },
      {
        node = 110300,
        spell = 1225490,
        name = "Frequent Flier",
        column = 3,
        needs = 110304,
        values = { 1 },
        text = "flight paths cost half and fly 20% faster",
      },
    },
  },
  {
    id = 1189,
    name = "Resourcefulness",
    short = "Res.",
    rgb = { 0.49, 0.77, 0.79 },
    perks = {
      {
        node = 110313,
        spell = 1225499,
        name = "Gourmand",
        column = 1,
        values = { 33, 67, 100 },
        text = "food buffs last #% longer",
      },
      {
        node = 110315,
        spell = 1225500,
        name = "The Quick and the Dead",
        column = 1,
        values = { 5, 10 },
        text = "run #% faster while dead, and helpful spells are free for a bit after you're resurrected",
      },
      {
        node = 110318,
        spell = 1225497,
        name = "Reinforce",
        column = 1,
        values = { 8, 16, 24, 32, 40 },
        text = "lose #% less durability when you die",
      },
      {
        node = 110319,
        spell = 1225501,
        name = "For Great Honor",
        column = 2,
        values = { 2, 4, 6, 8, 10 },
        text = "+#% Honor Points",
      },
      {
        node = 110316,
        spell = 1225502,
        name = "Permanence",
        column = 2,
        needs = 110313,
        values = { 50, 100 },
        text = "your long party and raid buffs, and the benefits of a camp, last #% longer",
      },
      {
        node = 110314,
        spell = 1225485,
        name = "Diplomat",
        column = 2,
        values = { 2, 4, 6, 8, 10 },
        text = "+#% reputation",
      },
      {
        node = 110309,
        spell = 1225503,
        name = "Reagent Economy",
        column = 3,
        needs = 110315,
        values = { 1 },
        text = "class abilities don't need vendor reagents",
      },
    },
  },
}

return LegacyTrees
