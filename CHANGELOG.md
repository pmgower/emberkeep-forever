## Unreleased

- Overview tab: a Legacy column shows how many Legacy points each alt has left to spend, in gold while there are some. Log in on each alt once to read it
- The row tooltip shows Legacy points spent of the total
- A popup at login when the character you're on has Legacy points to spend, listing your other alts with points too. Click an alt in it to open their Character tab, or the button to open the Legacy focus. Tick "Don't show again" to stop it, and turn it back on in the options. /emberkeep legacy shows it any time
- Buff buttons: a small row of buttons for XP buffs you're missing. Click one to eat food that makes you Well Fed (+5% XP from kills), or to lie down in your Cozy Sleeping Bag until its XP buff has 3 stacks
- Class buffs on the same row: a button for each buff your class gives (Mark of the Wild, Arcane Intellect, Power Word: Fortitude, armors, shields, Battle Shout and more) that you or someone in your party is missing. Each click buffs the next one who needs it, and the number shows how many still do
- Ask for buffs: when someone in your party can give a buff you don't have (a mage, but no Arcane Intellect), a button shows it. Click it to whisper them a polite ask. It won't offer to ask the same person for the same buff again for 5 minutes
- Right-click a button to unlock the row, drag it where you like (Ctrl + mouse wheel resizes it), then right-click to lock it. It hides in combat, the XP buttons only show below max level, and each button can be turned off in the options (or all of them with /emberkeep buffs)
- A new window layout: icon tabs along the top (Roster, Professions, Search), the Roster's focuses listed down the left, a status line along the bottom and an options button beside the tabs. The window now opens at one size for every tab and can still be resized
- Roster: a Legacy focus lists each alt's points to spend and spent, marked with ! while any alt has points
- Character tab: replaces the panel that docked beside the window. Your alts are listed down the left with a mail icon when they have mail to collect (green, orange within a week of expiring, red within 3 days) and their Legacy points to spend in gold. Hover an alt for the details. Their gear sits on a paper doll like the game's character sheet, coloured by quality with item level on each slot and an amber corner on gear they've outgrown, around a crest in their class color. Under it: rested, item level, gold, Legacy points, played and where they are. Bags, Bank and Mail are a list beside it, and the status line says when each was last saved
- Clicking an alt anywhere (a Roster row, a search result, the button on the game's Character window) opens their Character tab
- Character tab: the character you're on stands between the gear slots as their 3D model. Left-drag it to turn it. A slim strip along its bottom shows their professions and, while levelling, how far into the level and how rested they are
- Other alts get a card there instead, over a dimmed map of the zone they logged out in: their face in a ring of their class color, level and class, when and where they were last seen, up to four professions with skill bars, and while levelling how far into the level and how rested they are
- XP bar: Emberkeep's own XP bar in place of the game's while levelling. It shows your rested XP, the XP waiting in quests (gold when ready to turn in, faint gold while in progress) and a mark every 10%, with chips for the sleeping bag bonus, XP per hour and time to level. Hover it for the breakdown. Right-click it to unlock, drag to move, right-click to lock
- Every part of the XP bar can be turned on or off on its own XP bar options page. /emberkeep xpbar turns it off and gives you the game's bar back
- Resize the XP bar with the Bar scale setting (50% to 200%), or unlock it with a right-click and use Ctrl + mouse wheel
- Classic colors for the XP bar, on its options page: blue while you have rested XP and purple when you don't, like the game's own bar. Quests stay gold
- Sell junk: your grey items sell when you open a vendor, 12 at a time so you can always buy one back. Hold Shift while opening the vendor to keep them
- Food, drink and healing macros: EK Drink (drink and eat; a mana potion in combat), EK Health (healthstone, then a healing potion in combat; food out of it) and EK Bandage, kept up to date with the best items in your bags. Find them in /macro under General macros. Both can be turned off on the new Helpers options page

## 0.5.1

- Fixed: an error in combat ("Auras cannot be accessed when secret") when Emberkeep checked the sleeping bag buff. It now waits until combat ends
- Fixed: an error blaming Emberkeep ("tried to call the protected function IsUserOAuthed") when scrolling the game's Settings window. Emberkeep's options page is now its own panel
- Emberkeep now checks buffs only while you're resting, which is the only time the sleeping bag and its XP buff can change

## 0.5.0

- Bank tab in the alt panel: what each alt has in their bank, bank tabs included, as a grid like the Bags tab
- Mail tab in the alt panel: each alt's mail with items or gold to collect, soonest to expire first, with how long is left and whether it then goes back or is deleted
- Mail you send, or send back, to one of your alts shows on their Mail tab straight away
- Overview tab: a Mail column shows how soon each alt's mail expires, red within 3 days and amber within a week
- A chat line at login names any alt whose mail expires within 3 days (turn it off in the options)
- Search tab: find an item on any alt, with how many each one has and where (bags, bank, mail or worn). Type a name, or search words like #epic, #bank or >30; the tab shows how
- Rested tab: an alt logged out in a Cozy Sleeping Bag shows "Sleeping bag" instead of "Inn"
- Rested tab: a Bag buff column shows each alt's sleeping bag XP buff (+1% to +3%) and how long it had left when they logged out
- Open the bank and a mailbox once on each alt to save them

## 0.4.0

- Professions tab: every alt's profession skills side by side, with a column for each profession, including Cooking, Fishing and First Aid
- See at a glance which professions none of your alts have (gray titles), and which alts share one
- Click a column title to sort by that skill; hover it for the full name
- Log in on each alt once to read its professions

## 0.3.1

- Rested tab: a Well Rested column shows each alt's Legacy rank, and the tooltip says what it does
- Fixed: rested XP and time until full now use each alt's own Well Rested rank, not the rank of the character you last played
- Rested percentages show one decimal on the Rested tab and in row tooltips
- Log in on each alt once to read its rank; until then it shows "Not read yet" and counts as 0

## 0.3.0

- Click an alt to open a panel beside the window with their gear: item names, item levels, tooltips, and shift-click to link
- Bags tab in the same panel: what each alt is carrying and how many slots are free
- Up and Down step through your alts, and the open tab stays open
- Empty slots and outleveled items are marked
- Gear shows in two columns like the Character window, or as a list
- Emberkeep button on the Character window
- Log in on each alt once to save their gear and bags

## 0.2.0

- Renamed from Kinfolk: Forever (if you installed by hand, delete the old Kinfolk folder, then log in on each alt once to fill your list again)
- Rested tab: Zone column next to Inn/Outside, and the tooltip names the inn or city district
- Overview tab: time played for each alt, plus a total
- Characters page in the options to remove alts you've deleted, or right-click an alt in the window
- Report a bug with /emberkeep feedback or ctrl-click on the minimap button, and Emberkeep offers a report if it hits an error
- Character and Rested columns widen as you resize the window
- Fixed the cut-off login reminder label in the options

## 0.1.0

- Rested tab: who to play next, with full alts first, a rested bar for each alt, and time until full
- Overview tab: every alt's level, gold, zone and last seen, plus your total gold
- Themed window: movable, resizable, with 4 color schemes and Esc to close
- Minimap button with a "Play next" tooltip, plus an optional login reminder
- Options page: color scheme, window scale, lock, first names only, and forget a character
