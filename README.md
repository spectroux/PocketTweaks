# Pocket Tweaks

Small tweaks for World of Warcraft Forever, in one window. Every tweak is off until you tick it, and a tweak that is off does nothing.

by spectroux

![The Character window: gear with item levels and enchants, stats, sets and titles](pictures/character-window.png)

![The trinket window: every boss of a raid in order, with the two trinkets worn for each](pictures/trinket-window.png)

![The trinket pop-up, and the two trinket buttons on screen](pictures/trinket-on-screen.png)

![The Pocket Tweaks window with its list of tweaks](pictures/window.png)

![Element shields: the shield on the health bar in six colours, one for each kind of damage it stops](pictures/element-shields.png)

![Graphics presets: Best performance, Balanced and Lowest, with a frame rate reading](pictures/graphics-presets.png)

![Chat lines as the pair is swapped on leaving and entering a city](pictures/trinket-chat.png)

## Install

It is on [CurseForge](https://www.curseforge.com/wow/addons/pocket-tweaks). By hand:

1. Download the zip from the [latest release](https://github.com/spectroux/PocketTweaks/releases/latest).
2. Unzip it into `World of Warcraft\_forever_\Interface\AddOns`, so that you have a `PocketTweaks` folder there.
3. `/reload`, or start the game.

`/pt` opens the window. So does the minimap button (right-click it to hide it). `/pt <tweak>` gives a tweak's own commands, for example `/pt trinkets`.

It needs no other add-on. A few tweaks add something when another add-on is there, and say so below.

## What is in it

The window sorts them into seven groups that open and fold. "On", beside the search box, shows only what is switched on.

### Fight alerts

| Tweak | What it does |
| --- | --- |
| Threat warning | One line as you get close to pulling, and AGGRO once you have. |
| Low health warning | LOW HEALTH under 35%, with the icon of a Healthstone, potion or defensive spell you can use now. |
| Group death alert | A group member's name, in class colour, the moment they die. |
| Interrupted message | The spell you stopped, with its icon and whose cast it was. |
| Dispel and purge messages | One line as your dispel, purge or Spellsteal goes off. |
| +Combat and -Combat | A word as a fight starts and ends. |

### Fight tools

| Tweak | What it does |
| --- | --- |
| Trinkets | The right two trinkets for each boss, place and kind of enemy, swapped out of a fight or shown as a reminder to click. Any class. `/pt trinkets` opens its window, with every raid boss in order. Two buttons for the screen can be switched on there. |
| Enemy cast list | In dungeons, bars for what the enemies in the fight are casting. The target's name is in class colour, and a cast at you says YOU in red. |
| Dispel list | A short list of the people in your group who have something you can remove. Click a name to dispel them, or point at it with a mouseover macro. |
| Ask for a cooldown | Needs [ForeverCDs](https://github.com/42ndDesign/ForeverCDs). A click on one of its rows whispers that player for the spell. You choose the words. |
| Element shields | The shield on your player frame in the colour of what it stops: the whole shield for Power Word: Shield and Ice Barrier, their own share for Fire Ward, Frost Ward and the protection potions. |
| Damage number size | Holds the size of floating damage numbers. |

### PvP

| Tweak | What it does |
| --- | --- |
| Focus the enemy player | A line, a key and a macro line that focus the enemy player you target. |
| Battleground release | Releases your spirit for you in a battleground. |
| Spirit healer countdown | In a battleground, the seconds to the next resurrection while you wait as a ghost. |

### Gear and supplies

| Tweak | What it does |
| --- | --- |
| Consumables | A list for raid night, dungeons, levelling and others of your own, with how many to bring worked out from the hours. It shows what is on you, what is missing and what to buy. |
| Restock at merchants | Keeps the items you list topped up, with a list for each character. |
| Ammo reminder | A line when ammo runs low, for bows, crossbows and guns. |
| Durability figure | The armoured figure and a line of words once your gear is under 40%. |
| Character window | A character window of its own in place of the game's: your gear down both sides of your model with item levels and enchants, a red line where an enchant is missing, your stats, sets and titles. Right-click a slot to change what is in it or take it off. |

`/pt consumables` opens the Consumables window.

- Add what is on you now, drop items in, or start from the list for your spec. The damage specs' lists come from the WoWSims simulator; the healing and tanking ones are picked by hand and say so.
- Out of a fight, what is missing stands on the screen as buttons to click. A ready check brings them up too.
- The shopping list stands beside the auction house and ticks itself off. It can go to Auctionator, or be copied as text.
- In a city, one line says when you are short.

Restock at merchants keeps a list for each character of what to carry and how many. Open a merchant who sells it and you are topped back up.

- Alt-click an item at a merchant to add it, or drop it on the Pocket Tweaks window.
- In a city or inn, a line names anything you hold less than half of.
- You set the most gold to spend in one visit. Hold Shift as the merchant opens to skip that one.
- Water and plain food step up as you level: milk on the list becomes the better drink a merchant sells once you can use it. `/pt restock exact <item>` keeps buying that very one.
- A mage's teleport and portal runes and Arcane Powder go on the list by themselves.
- With a bow, crossbow or gun, a line warns you as ammo runs low and says how long it should last. The ammo you use goes on the list too.

### Loot and crafting

| Tweak | What it does |
| --- | --- |
| Waylaid crates | A button that fills the next crate your bags can fill. |
| Crafting cooldowns | Mooncloth, transmutes and the Salt Shaker, for every character on the account. Click the line to make the craft. |
| Undermine Real reminder | A line when a boss that gives a Real dies, until it is in your purse. |
| Stack size on tooltips | Hold Shift or Alt over an item to see how far it stacks. |

### World and chat

| Tweak | What it does |
| --- | --- |
| Leyline reminder | Tells you when Attuned is running low. With Skyborne Leyline & Convergence Marker it also says when a leyline is close. |
| Trade chat filter | Hides repeats, guild adverts, boosts and gold sellers in Trade. |
| Guild names in the open | Guild names under players in the world, hidden in dungeons, raids and battlegrounds. |

### Screen and sound

| Tweak | What it does |
| --- | --- |
| Camera distance | Lets the camera pull back as far as the game allows. |
| Minimap button dock | Gathers other add-ons' minimap buttons into one flat row under the minimap, shown while the mouse is over it. |
| Graphics presets | Best performance, Balanced, and Lowest for weaker PCs. A preset only lowers settings, shows what it will change first, and one button puts your own settings back. |
| Follow the sound device | Restarts the game's sound when Windows switches device. |

## Good to know

- This is a beta. The [changelog](CHANGELOG.md) says which tweaks have had the least time in game, and which have had none.
- The lines that tweaks put on the screen make room for each other when two would touch. A line you have placed yourself stays where you put it.
- Several tweaks match names in English and do nothing on another language's client: Waylaid crates, Undermine Real reminder, Dispel and purge messages, Trade chat filter, and the Trinkets tweak's places.
- A secure button cannot be changed in a fight. Where that limits a tweak (Focus the enemy player, Ask for a cooldown), its description says how.
- `/pt perf` shows what each tweak costs. `/pt list` shows the state of every tweak.

## Feedback

Bugs and ideas: [discord.gg/4pSBaJEktU](https://discord.gg/4pSBaJEktU), in the support forum. Say which tweak, what you were doing, and copy the tweak's line from `/pt list`.

## Credits and licence

Ask for a cooldown works beside [ForeverCDs](https://github.com/42ndDesign/ForeverCDs) by 42nd Design (MIT) and holds none of its code. The idea for Restock comes from the Restocker add-on. The code here is this add-on's own.

MIT. See [LICENSE](LICENSE).

## More from spectroux

[Blast Cue](https://github.com/spectroux/BlastCue): a cast cue bar for mages. Also on [Wago](https://addons.wago.io/addons/blast-cue).
