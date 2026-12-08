# Pokemon Reborn AP mod changes

This file lists all additionnal features made to the game to improve the AP experience and aren't related to the [the story gate change](story_gate.md). Please read it first if you haven't already.

## Passwords

As you (probably) know, the game has built-in passwords you can input, either at the start of the game during Ame's dialogue or using Data Chips. There even are randomization passwords, but they're handled on the game's side, which isn't compatible with AP's item randomization, or even Pokémon randomization in the case of a run using dexsanity.

For the consistency of this APworld, and because I still have yet to test with potentially game-breaking passwords, I chose to ban passwords to make sure nothing would break the APworld's logic.

To make sure this rule is enforced, Ame will wait for you to connect to the APworld at the start of the game, and you can't input a password in the PC. Data Chips are still part of the game's pool because they have other use than just passwords.

Thankfully, not all passwords are game-breaking, so I still allowed a few of them to be injected in the game through your .yaml. Those are mainly QoL passwords, so they shouldn't affect the logic as much as others.

As I will test with more passwords to make sure nothing is game-breaking, I might, instead of having a whitelist of non-game-breaking passwords, implement a blacklist of some passwords I'm 100% aren't compatible with AP. But passwords aren't a priority for now, so don't expect this change for now. 

If you REALLY want a password to be added in the APworld, send me a message and I'll try to figure out a way to implement it. Or just force your way through your save file to turn it on, but I'm not responsible for any game or logic-breaking sequences that might occur.

## Fly out of Agate Circus

In Agate Circus, a NPC was implemented to teleport you out of the area and let you come back to past areas. You'll easily notice him with his Alakazam.

Even though this goes against plot events, AP's generation assumes that every area you unlock always stay unlocked no matter what. Getting blocked from most of the game means you could easily get softlocked because you missed a check in a now-blocked area that gives a progression item you need. 

![alt text](assets/fly_agate.png)

## Circus arc's open world implementation

Yes, I know this sounds weird, especially with the whole "story gate because open world is too difficult for now" thing.

Basically, having Dive + 11 badges gives you access to Ametrine City, and Waterfall + 12 badges opens Water Treatment Center. This behavior makes them (as far as I know) the only areas in the game unlocked by items, instead of story. This means vanilla Reborn _could_ have had an open world for this section, the only reason it didn't is because you have to defeat Charlotte and Terra respectively to get enough badges.

But in a randomizer, if you choose to shuffle badges, you don't have to. If the seed gives you enough badges by then, you could get access to those areas earlier than expected. But then, your game would get in a weird state, assume you did things you haven't, and block you out of some events, including (but not restricted to) several checks, Samson Big Top's battle, Calcenon City's storyline with Charlotte's battle, Ametrine City's events with Blake's dilemma to give him or not the Ruby Ring, and Terra's Glitch World. This could cause unfinishable seeds, or make you start a new game.

(if you're interested in nerd things, read this, otherwise go straight to the next paragraph) To figure out what needs to be displayed on the map, what dialogue has to be shown, what event has to be triggered, etc, the game always checks your "episode" (or story segment) value and story flags. No matter the current episode value, the game always assumes you did everything prior to where you currently are. Defeating the PULSE Avalugg blocking Ametrine City's entrance, and Titania's first dialogue in Water Treatment Center, are both story events that trigger the start of a new episode. From there, the games thinks you already defeated Samson and Charlotte (for PULSE Avalugg), plus Blake and Terra (for Water Treatment Center), even if you didn't. Those are also why Charlotte and Terra have no story gate; you can already access the next areas as soon as you get the required items.

To avoid such issues, it was basically mandatory to make all circus arc events independant from one another. Therefore, all areas from Route 2 unlock to Ciel's battle can now be accessed in any order, effectively making 20% of the game an open world.

However, this doesn't mean all events can be completed in any order. For instance, to battle Ciel, you still need to complete Team Meteor's Fiore Mansion attack, which requires Water Treatment Center's completion and Titania giving you Surf in Fiore Mansion, the latter requiring Samson's defeat, badge, or both. But if your story gate's value is badge, this means Ciel can be your first circus arc gym battle.

Some adjustments have been made to Terra's logic to avoid conflicts in Big Top. Glitch World can be accessed until you defeat her. When talking to Samson about sending you there, refusing will make him ask if you want to battle him if you haven't defeated him yet. And if you complete the Fiore Mansion attack before completing Glitch World, Ciel will give her Battle Pass and can be battled.

This is likely to be improved as there can still be bugs here and there.

## Miscellaneous

- Ability Capsules seller in 7th Street gives 3 random checks. They then sells regular Ability Capsule.

- A trainer in 7th Street blocks a hidden item in the corner of the room he's in, if he doesn't walk to battle you or if you leave the room after battling him. To avoid missing a trivial check, he will move away from the corner after his battle to give free access to the item.