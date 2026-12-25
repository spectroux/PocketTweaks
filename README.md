# Pocket Tweaks

Small tweaks for World of Warcraft Forever, in one window. Every tweak is off until you tick it, and a tweak that is off does nothing.

by spectroux

![The Character window: gear with item levels and enchants, stats, sets and titles](pictures/character-window.png)

![The Pocket Tweaks window with its list of tweaks](pictures/window.png)

![The pop-up as the trinket pair changes](pictures/trinket-toast.png)

![Chat lines as the pair is swapped on leaving and entering a city](pictures/trinket-chat.png)

## Install

1. Download the zip from the [latest release](https://github.com/spectroux/PocketTweaks/releases/latest).
2. Unzip it into `World of Warcraft\_forever_\Interface\AddOns`, so that you have a `PocketTweaks` folder there.
3. `/reload`, or start the game.

`/pt` opens the window. So does the minimap button (right-click it to hide it). `/pt <tweak>` gives a tweak's own commands, for example `/pt trinkets`.

It needs no other add-on. A few tweaks add something when another add-on is there, and say so below.

## What is in it

### Combat

| Tweak | What it does |
| --- | --- |
| Trinkets | The right two trinkets for each boss, place and kind of enemy, swapped out of a fight or shown as a reminder to click. Any class. |
| Enemy cast list | In dungeons, bars for what the enemies in the fight are casting. The target's name is in class colour, and a cast at you says YOU in red. |
| Threat warning | One line as you get close to pulling, and AGGRO once you have. |
| Focus the tank | A reminder in five-man dungeons until you have the tank as your focus. |
| Focus the enemy player | A line, a key and a macro line that focus the enemy player you target. |
| Interrupted message | The spell you stopped, with its icon and whose cast it was. |
| Dispel list | A short list of the people in your group who have something you can remove. Click a name to dispel them, or point at it with a mouseover macro. |
| Dispel and purge messages | One line as your dispel, purge or Spellsteal goes off. |
| +Combat and -Combat | A word as a fight starts and ends. |
| Group death alert | A group member's name, in class colour, the moment they die. |
| Low health warning | LOW HEALTH under 35%, with the icon of a Healthstone, potion or defensive spell you can use now. |
| Damage number size | Holds the size of floating damage numbers. |
| Battleground release | Releases your spirit for you in a battleground. |
| Spirit healer countdown | In a battleground, the seconds to the next resurrection while you wait as a ghost. |
| Ask for a cooldown | Needs [ForeverCDs](https://github.com/42ndDesign/ForeverCDs). A click on one of its rows whispers that player for the spell. You choose the words. |
| Mage: Clearcasting | Names the dearest spell to give the free cast to. |
| Mage: Missile Barrage sound, Heating Up sound, Cone of Cold sound | A sound at the moment each one matters. |

### Consumables

| Tweak | What it does |
| --- | --- |
| Restock at merchants | Keeps the items you list topped up, with a list for each character. |
| Ammo reminder | A line when ammo runs low, for bows, crossbows and guns. |

### World and chat

| Tweak | What it does |
| --- | --- |
| Character window | A character window of its own in place of the game's: your gear down both sides of your model with item levels and enchants, a red line where an enchant is missing, your stats, sets and titles. |
| Trade chat filter | Hides repeats, guild adverts, boosts and gold sellers in Trade. |
| Quick buyout | Buys the cheapest listing of an item in the auction house with one press. |
| Bags to the bank and back | Empties your bags into the bank, and brings the same things back to the same slots. |
| Stack size on tooltips | Hold Shift or Alt over an item to see how far it stacks. |
| Crafting cooldowns | Mooncloth, transmutes and the Salt Shaker, for every character on the account. Click the line to make the craft. |
| Waylaid crates | A button that fills the next crate your bags can fill. |
| Runecloth hand-in (Stormwind) | Hands runecloth in for you, twenty at a time. Alliance only. |
| Undermine Real reminder | A line when a boss that gives a Real dies, until it is in your purse. |
| Leyline reminder | Tells you when Attuned is running low. With Skyborne Leyline & Convergence Marker it also says when a leyline is close. |
| Portal timer | Counts down the minute your portal stands, then says the group can be left. |
| Guild names in the open | Guild names under players in the world, hidden in dungeons, raids and battlegrounds. |
| Camera distance | Lets the camera pull back as far as the game allows. |
| Durability figure | The armoured figure and a line of words once your gear is under 40%. |
| Hide the dead minimap button | Hides the expansion button that opens nothing on Forever. |
| Minimap button dock | Gathers other add-ons' minimap buttons into one flat row under the minimap, shown while the mouse is over it. |

### System

| Tweak | What it does |
| --- | --- |
| Follow the sound device | Restarts the game's sound when Windows switches device. |
| Stutter log | Notes each long frame and what every add-on spent in it. |

## Good to know

- This is a beta. The [changelog](CHANGELOG.md) says which tweaks have had the least time in game, and which have had none.
- The lines that tweaks put on the screen make room for each other when two would touch. A line you have placed yourself stays where you put it.
- Several tweaks match names in English and do nothing on another language's client: Waylaid crates, Undermine Real reminder, Dispel and purge messages, Trade chat filter, Clearcasting, and the Trinkets tweak's places.
- A secure button cannot be changed in a fight. Where that limits a tweak (Focus the enemy player, Ask for a cooldown), its description says how.
- `/pt perf` shows what each tweak costs. `/pt list` shows the state of every tweak.

## Feedback

Bugs and ideas: [discord.gg/4pSBaJEktU](https://discord.gg/4pSBaJEktU), in the add-ons forum. Say which tweak, what you were doing, and copy the tweak's line from `/pt list`.

## Credits and licence

Ask for a cooldown works beside [ForeverCDs](https://github.com/42ndDesign/ForeverCDs) by 42nd Design (MIT) and holds none of its code. The idea for Restock comes from the Restocker add-on. The code here is this add-on's own.

MIT. See [LICENSE](LICENSE).

## More from spectroux

[Blast Cue](https://github.com/spectroux/BlastCue): a cast cue bar for mages. Also on [Wago](https://addons.wago.io/addons/blast-cue).
