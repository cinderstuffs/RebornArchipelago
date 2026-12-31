# Pokemon Reborn Archipelago

An [Archipelago](https://github.com/ArchipelagoMW/Archipelago) randomizer for Pokémon Reborn, a Pokémon fangame.

This is still a work in progress. All checks have been mapped, but most of the game is still linear.

A PopTracker is also available to help. It tracks all maps and items available, while considering logic and roadblocks.

## What does randomization do to this game?

Everything that provides an item becomes a check. This includes:
- Item balls
- Hidden items
- Items given by NPCs

Considering how big this game is, I highly advise you to play with the PopTracker package and the official Pokémon Reborn wiki open.

As of now, neither wild nor trainers' Pokémons are randomized.

## What's the goal?

The main goal is to go all the way to the New World and defeat Lin.

A secondary goal is available, in defeating Luna, the 9th gym leader, to offer a shorter goal.

It is planned to have an option to beat X champions or collect X badges to adapt your run's length.

## I want to play, how do I set it up?

Check [the setup guide](docs/setup_en.md).

## Are there more things I need to know about the game?

Check [the complete Pokémon Reborn AP guide](docs/en_Pokemon%20Reborn.md).

## Roadmap

### Very important priority

- Detect automatically when the goal is achieved
- Test in a multiworld with other games than just Reborn
- Open world (or at least something that lets you visit late game areas when you have appropriate items)

### Important priority

- Wild Pokémon randomization
- Trainers' Pokémon randomization
- All Pokémon seen in dex
- Dexsanity
- Shopsanity
- More password implementation
- Add an option to include Flash locations in-logic without the need of owning Flash

### Low priority

- Traps
- Berry trees sanity
- PULSE dex sanity
- Add an option to adapt level cap based on collected badges or defeated gym leaders, if you choose to defeat/collect less than 18 gym leaders/badges
- Have less missable items

### QoL

- Skip the trainer's name input at the start of the game by using the one from the .yaml
- Display a visual clue on hidden items

## AI disclosure

The project's code was mostly done using AI assistance. This includes the Ruby mod, Python client, data it needs to work with, and Poptracker package. It also made some scripts to automate laborious work, such as going through the wiki to list all available items from every area in the game.

I used AI in order to make development faster. Nothing it wrote was out of my skill range, it only made things I can do that would have been much slower than AI doing it. All code made by AI was tested, as well as reviewed and challenged by me.

All design decisions, such as changes made to the game, options, and more, were made by me. AI answered some questions I had regarding the game's logic (especially about story flags activation) to help me make better decisions, but I made sure it never took any decision on its own, not even coding decision.
