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

## Celebi's time travel

After defeating Ciel, you find out that, during your absence, Reborn City has been completely rebuilt and looks better than ever.

That's great if you're a citizen of Reborn.

But you're not. You're an AP player. And you needed that item in the ruined Reborn City you were planning to do later. But now, it's been lost.

But thankfully, the time travel Pokémon has decided to make a stop by Reborn! And yes, that's the real one, not a clone made by Lin.

<img src="assets/celebi.png" alt="Celebi" width="838">

After restoring Reborn City, Celebi is now available in Opal Ward, on the left side of the Grand Hall's building, playing among the flowers. When talking to it, it will offer to take you back in time, either when Reborn and Apophyll were a wreck, or prior to restoration projects if you've already donated enough money.

You're probably the only person in the Reborn region willing to accept such an offer, but in that case, that's exactly what you need.

If you grow tired of ruins and want to go back to restored Reborn, Celebi stays where you met it for another time travel back to present. Leaving Reborn City also puts an end to Celebi's powers, and next time you go there, you will be back to the present time.

## Zekrom/Reshiram route startup

In vanilla, the game switches the route you're on based on the choices you've made regarding Taka in the Water Treatment Center and in Tourmaline Desert. The switch is made when you first enter Titania's castle.

When playing with the `badge` option for your story gate, if you decide to skip Tourmaline Desert, the switch would never occur, even if you did everything to get the route you wanted. The game would thus force you to the default route, which is the Zekrom route.

The mod changes this behavior to make the switch right after accepting or refusing to let Taka accompany you. If you want to skip Titania but still have the Reshiram route (or the Determination route), this allows you to go to Tourmaline Desert only to accept Taka's offer and immediately leave.

If you start Amaria's underwater puzzle while on a Zekrom route, and go to Tourmaline Desert to start a Reshiram route, the switch will take place.

## Recovered missed items

The more I've been mapping this game, the more I find out about items no longer accessible as the story progresses. This actually happens a lot, and it'd be a shame if the apworld ends up having too many items that are basically useless.

Some changes needed to be made to limit the amount of items that can be missed; hence why Celebi is a thing. (Almost) all of them are minor changes, so you probably won't notice them.

While I can't guarantee all missable items will be successfully recovered, expect this list to be updated from time to time, especially early-game items.

- A trainer in 7th Street blocks a hidden item in the corner of the room he's in, if he doesn't walk to battle you or if you leave the room after battling him. To avoid missing a trivial check, he will move away from the corner after his battle to give free access to the item.

- In North Peridot Ward, a woman gets attacked in her house, trusts you to keep her Igglybuff safe, and provides 2 items upon giving it back after Reborn's restoration. The initial attack only happens before the 4th badge; it now always occurs as long as Reborn City hasn't been restored or you've travelled back in time with Celebi.

- DJ Arclight will always give his autograph before giving the Mega-Z Ring.

- Spinel Museum's gentlemen would no longer provide a fossil if Noel's battle was available or done; it will now always give it.

- As part of the Magikarp chase sidequest, the Magma/Aqua grunt part of it doesn't give his check in a post-restoration Reborn state. While Celebi can help you get it in the past, this wouldn't prevent the item from getting lost if you follow the quest after Reborn's restoration. Therefore, the grunt now gives it no matter if you're before or after Reborn's restoration.

- If you refuse Popplio in your team upon rescuing it in Coral Lighthouse, the game would 'reward' you with a Never-Melt Ice. Now, you always get it.

- In the Water Treatment Center, not getting the Beryl Grid Key check and still completing the area would make the original check lost. The mod recovers it.

- In Tanzan Depths (accessed from the Gargantuan Steelix's tunnels), the small rooms with green crystals had checks that could be lost if you collapsed the room before getting them. Upon leaving and going back, the mod sends you back to the rooms' original state if there are still available checks inside.

- In Tanzan Depths (accessed from Tanzan Cove), collapsing the second room could cause to lose several items. If not claimed, these items are now put back on the floor below.

- Still in Tanzan Depths (still accessed from Tanzan Cove), in the Larvitar's puzzle, completing a section in the most straightforward way (without getting the items on the way) would cause items to be permanently lost. The rocks blocking them will now disappear upon completion.

- In Tourmaline Desert, Scrapyard's trains that lead directly to some items go back to their initial positions if said items haven't been claimed.

- In Agata Circus, the free Cotton Candy given by a clown's shop would be lost if you talk with Samson before Ringmaster. It is now always gifted.

- In Obsidia Ward's mall, the Membership Card's check would be if you already have the card by other means; you now always get it.

## Miscellaneous

- Ability Capsules sellers in 7th Street and Agate Circus give 3 random items. They then sell regular Ability Capsule.

- Reaching Titania's castle on the Zekrom route, turning back, switching to the Reshiram route, and going back to Titania's would cause Taka to always follow you in the desert. Although this causes some funny situations (like having 2 Takas in a certain scene, or challenging Titania in a 2v1 with Taka) I was willing to keep, this also makes Fly and Surf impossible to use. Therefore, Taka is now forced to leave the party upon reaching Titania's castle, if he hasn't yet.

- Job applications can only get claimed once, instead of unlimited times.

- All 3 Grand Hall's donation projects are available as soon as Adrienn has been defeated, their badge claimed, or both.

- Calcenon City's destroyed stairs can be fixed as soon as you reach the city. In vanilla, it waits for Charlotte's defeat first.

- To avoid softlocks when `story_gate` is set to `badge`, the front door of Labradorra Gym stays open before and after Saphira's battle, allowing you to go back to Labradorra City if the way to Victory Road is closed (i.e if you don't have Saphira's badge yet).