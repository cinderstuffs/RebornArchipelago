# Complete Pokémon Reborn Archipelago Guide

## What items and locations get shuffled?

Any item that are obtainable in the game can be given through checks.

This includes any held items, any Poké Balls, berries, TM and TMX, battle items, berries, Z-crystals, mega stones, rare items and story items.

Some rules to consider:
- Crystal Key: is replaced by an item called 'Progressive Crystal Key'. Works the same way as vanilla.
- Lots of checks can be missed if they haven't been checked when the story excepts it. These checks all send filler items to avoid getting blocked due to having missed important items 
- As of now, some tedious checks have been included in the logic, and others will send filler items only. It is planned to have an option to choose whether they are in logic or not.

## What options do I have?

### Logic options

| Options      | Description | Value |
| ------------ | ----------- | ----- |
| Goal | Which battle you have to win to beat the game | `Luna`, `Lin` |
| Badges      | Badges are provided by their corresponding Gym Leader, or randomly found anywhere in the multiworld       | `vanilla`, `shuffled`
| Story Gates   | What unlocks the story: beating a Gym Leader without needing its badge, the opposite, or both. See [the story gate guide](story_gate.md) for more information | `leader`, `badge`, `both`
| Victory Road Stars | Choose whether the stars in Victory Road, to open the way to the Pokémon League, should be shuffled and added to the pool |`vanilla`, `shuffled`

### Quality of life options

| Options      | Description | Value |
| ------------ | ----------- | ----- |
| Experience Multiplier | Password `exppercent`, percentage of XP gained: 100 = vanilla, 150 = 50% more XP, 0 = no XP, and negative means losing XP | A multiplier between `-1000` and `1000`|
| Hard Level Cap | Password `hardcap`, which make it so that Pokémons don't gain XP above the current level cap | `true`, `false` |
| Pinata | Password `pinata`, grind trainers skip battle to immediately give exp candies | `true`, `false` |
| Easy HMs | Password `easyhms`, you don't need to teach a Pokémon a TMX to use it in the overworld as long you have the item and enough badges | `true`, `false` |
| Starter | A mix of several passwords to customize your starter choice | `vanilla`, `eevee`, `vulpix`, `freestarter` |

## If I randomize badges, won't there be an issue with level caps?

No, the vanilla game already handles it fine by computing based on the number of badges you own, no matter which one it is. If you have 1 badge, your level cap is set to 25, no matter if is Julia or Saphira's badge. And yes, this means you can theorically challenge Julia at level 100.

In the future, it is planned to add an option to compute your level cap based on this rule, or based on the number of gym leaders you've defeated for an experience closer to vanilla.

## What about TMX (HM)?

Same logic applies. Unlike main games where a specific badge unlocks usage for a particular HM, Reborn unlocks TMX usage based on the number of badges you own, and, again, no matter which badge you have. 

Even though I could add an option to change that based on the number of defeated gym leaders, I don't see the point in doing so, unlike level caps because gym leaders were meant to be fought at a certain level, so don't expect one for now.

## How are story splits handled?

Nothing changes. All of the items stay the same, no matter which choice you've made.

## Do I need to use PopTracker?

I strongly advise you to use it, considering how many (hidden) items are in this game.

In addition, I've added a few features to make tracking easier:

- If a hint is located in your game, the location will be highlighted in yellow
- By hovering over a check, the tracker tells you if it's missable
- If a check can no longer be obtained, it shows as a red diamond

## Any ETA for full release?

No, and even if I did, I wouldn't want to share it until I am sure the project is completed and works fine.