# Changelog

## 0.12.1

Consumables, and a tidier window. 0.11.0 and 0.12.0 were not released; what they brought is here.

Consumables (new, off until you tick it) is the newest part and has had the least time in game. If something is off, say so on [Discord](https://discord.gg/4pSBaJEktU).

- `/pt consumables` opens its window: a list each for raid night, dungeons and levelling, and more of your own. How many to bring is worked out from the hours, with spares for wipes. It shows what is on you with the time left, what is missing and what is short.
- Start from what is on you now, from items you drop in, or from the list for your spec. The damage specs' lists come from the WoWSims simulator; the healing and tanking ones are picked by hand and say so.
- What is missing stands on the screen as buttons to click, out of a fight. A ready check brings them up too. `/pt consumables show always | ready | off`.
- A shopping list beside the auction house: click a line to search for it, and it ticks itself off as you buy. It can go to Auctionator, or be copied as text.
- In a city, one line says when you are short.

The window:

- Seven groups that open and fold, each with how many of it are switched on. The groups you leave open stay open.
- All and On beside the search box: every tweak, or only those that are switched on.
- Trinkets and Consumables have a tile at the top that opens their own window.
- Point at the minimap button for a small menu with the same two and all the tweaks.

And the rest:

- Character window: "Take it off", last in a slot's list, puts what you wear there into your bags.
- Restock at merchants: water and plain food on the list step up as you level. `/pt restock exact <item>` keeps buying that very one.
- Trinkets: Shift-drag moves the buttons on screen by their words as well.

## 0.10.1

Small fixes, most of them so the add-on does less work in a fight.

- Trinkets: your bags are read once in a fight, and again only when something in them changes.
- Trinkets: the buttons on screen start 30 further left, clear of a boss frame there. Buttons you have moved stay where you put them.
- Low health warning: only the potions, stones and spells it can suggest make it look at your bags again. Every cast used to.
- Dispel list: with range fading off, nothing runs in the background, and every name goes back to solid as you switch it off.
- Element shields: a burst of buff changes is read once, and wards your class can't cast are skipped.
- Minimap button dock: a button whose border or background was hidden by its own add-on keeps it hidden after it leaves the dock.

## 0.10.0

Trinkets, with a window of its own.

- `/pt trinkets` opens it: every raid with its bosses in order, dungeons and places, kinds of enemy and land, and PvP, each with the two trinkets worn there. Click a picture, then a trinket. Bright pictures are pairs of your own, faint ones are what would be worn anyway.
- One pair can be copied to other bosses, one trinket swapped for another in every pair, and the last change taken back. In a raid the window opens on that raid, with the next boss marked. The old list in chat is `/pt trinkets list`.
- Buttons on screen (off until you switch them on, in the window): your two trinkets, to click and use, with what is on, why, and who is next. Hover one to pick another. One picked in a fight goes on as the fight ends. Shift-drag moves them. `/pt trinkets buttons everywhere | instances | off`.
- The pop-up is bigger, starts with the boss's name and has an Undo button. It waits while the pointer is on it.

And fixes to the rest:

- Character window: opened in a fight, Escape now closes it. A stat the game hides shows a dash, where it showed 0.
- Spells you know are read the game's newer way first, so the dispel list, enemy cast list, low health warning, element shields, Leyline reminder and Restock keep working if the game drops its older calls.
- Trinkets: a swap waits while an enchant, an oil or a sharpening stone is waiting for an item.
- The readme in the zip lists the Minimap button dock.
- Restock and Ammo reminder share one gold limit for a merchant visit. Ammo bought on the same visit could go past the limit, and was bought even with Shift held.
- Trinkets: no double swap as you log in. After a loading screen it waits until the game has named the place, and looks twice before the first change.
- Trinkets: a pair you put on by hand stays on through a /reload. The pair tick boxes follow a change of talent set while the page is open.
- Leyline reminder says when Attuned has run out. Element shields switched off in a fight are put away as it ends. The Minimap button dock gives back, shown, a button that was shown after it was docked.
- Bigger text: the Group death alert, the dispel and purge messages and +Combat / -Combat go from 14 to 18, and the Crafting cooldowns line from 16 to 20. A size you set yourself is kept.
- Dispel list: "Show it for 5 seconds" works before the list has ever been switched on. A UI pack can now give the list a place and a look of its own; nothing changes without one.

## 0.9.0

First public release, a beta: 30 tweaks, each off until ticked.

- Element shields (new, in Combat): the shield on your player frame takes the colour of what it stops. Power Word: Shield and Ice Barrier colour all of it; Fire Ward, Frost Ward and the protection potions colour their own share. Works on the game's own player frame and on EllesmereUI's. `/pt shieldcolour test` shows the six colours. Not seen in game on the game's own frame yet.
- Trinkets: in a raid, walking into a room whose boss is alive puts that boss's pair on, whatever order your raid goes in. Each pull teaches the room it began in, in any language; fifteen rooms of Hyjal Summit and the Barrow Deeps ship in English. Open ground that carries only the raid's name goes by the boss order as before. `/pt trinkets rooms on | off`, and a box in the window.
- Graphics presets (new, in System): Best performance, Balanced, and a smaller Lowest for weaker PCs. A preset only lowers settings, lists what it will change before you apply it, and "Put my settings back" restores your own. It can read your frame rate before and after. Not seen in game yet.
- Character window: each enchanted piece shows the enchant it has, in the game's own words, and a piece that can take one and has none reads "Missing enchant" in red.
- A smaller set for the first public release, 30 tweaks. Taken out: Focus the tank, Clearcasting, Missile Barrage sound, Heating Up sound, Cone of Cold sound, Quick buyout, Bags to the bank and back, Runecloth hand-in, Portal timer, Hide the dead minimap button and Stutter log. If you used one of these in a test build, its files can be deleted from the folder; nothing else is needed.

## 0.7.1 (test build)

39 tweaks, each off until ticked.

- Character window: your gear, enchants, stats, sets and titles in a window of its own, in place of the game's. It has had weeks of use beside EllesmereUI and very little without it.
- Trinkets goes by a usual boss order in a raid until you set your own with `/pt trinkets order`, and learns the order you pull in.
- In the window, a row under the mouse says whether a click on its name opens settings.
- The ForeverCDs look has left: it belongs with a UI pack.

## 0.6.1

Not released.

Fixed from a second code review:

- The sound boxes of Focus the enemy player and Group death alert, and both boxes of +Combat and -Combat, could be unticked but never ticked again
- Quick buyout gives its key back as a fight starts
- Trinkets switched off and on again during a fight no longer waits for another fight to end before it swaps
- Threat warning and the Undermine Real reminder join the lines that make room for each other
- Less work while off: the Leyline reminder

## 0.6.0

Not released.

New since the test builds, and not yet tried in a real game by anybody:

- Spirit healer countdown
- Minimap button dock. Beside another add-on that also collects minimap buttons, use one of the two.
- Low health warning: Forever's Discolored Healing Potions and the Combat Healing Potion are suggested, the Discolored ones last
- Lines on the screen make room for each other when two would touch

Fixed:

- Focus the enemy player: its line sits higher, clear of the Restock reminder

## 0.5.0

- Minimap button dock

## 0.4.1

Tester build. New, with the least time in game so far:

- Enemy cast list, with the target's name in class colour and YOU in red for a cast at you
- Group death alert, Dispel and purge messages, +Combat and -Combat
- Trinkets for every class: your own pairs by boss, place and kind of enemy, a boss order for Hyjal Summit and the Barrow Deeps, swap or remind
- Dispel list (the 40-player half and range fading are untried)
- Crafting cooldowns: click the line to make the craft (twice with the profession window closed)

Changed before release:

- Focus the enemy player takes no clicks in a fight or for a target that is not an enemy player, and its key and macro line do nothing while the tweak is off
- Carrot on a Stick is only swapped in when there is a pair to come back to
- Tweaks that are off no longer read buffs or auras
