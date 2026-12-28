## 0.8.3

- EK Health now uses your healthstone. It was meant to all along, but Emberkeep didn't recognize the stone in your bags. In combat the first press uses the healthstone and the next one your best healing potion. If the stone is still on cooldown when a fight starts, the potion goes first and the stone second
- Warlocks: a healthstone you conjure in the middle of a fight now works from EK Health too, on the press after the potion. Emberkeep needs to have seen a healthstone in your bags once
- `/emberkeep debug` lists your healthstones and healing potions, and what EK Health will use
- Roster tab: the Legacy list is now a full view. See where each alt's Legacy points went by tree, click an alt for all their perks and what they can take next (switch alts from the list on the left), or switch to By perk to see who has what. A track along the bottom shows how far your account is from its next Legacy reward
- Log in once on each alt so Emberkeep can read their perks
- Recipes now open inside the Emberkeep window instead of a separate one, as a new section on the Professions tab. Click a recipe for its reagents, how many the alt can make from their bags and bank, and which other alts know it. Switch alts from the list on the left. Open each profession once more on each alt to save them
- Professions tab: a new Cooldowns list shows every alt's transmute, Mooncloth and Salt Shaker timers: who is ready now, who is next and when, and how many they can make. They count down while you're on another character
- A clock marks a skill with a cooldown on the Professions tab and the alt card: green when ready, purple while it counts down. Hover it for the time. The Recipes section shows the timers too
- A chat line at login names the alts with a cooldown ready, and another says when one comes ready while you play. Turn both off with "Say when a profession cooldown is ready" in the options

## 0.8.2

- Party tab: the partner chooser no longer offers someone already picked. Once a character is in one of your duos it's hidden from every duo list, and the same for trios (they can still be in one duo and one trio)

## 0.8.1

- New Pheubar Dusk look, shared by all Pheubar addons: near-black windows with a soft purple accent. If you were on the old default you move to Dusk once; the other schemes are still in the options
- New icons: a tall keep for the minimap button, and Emberkeep's own icons on the tabs and the options gear
- The XP bar fills with your color scheme's accent (Classic colors still win when that option is on)
- Emberkeep Farm is gone. There are farm addons that do gold per hour better, so Emberkeep sticks to your alts. If you installed by hand, delete the Emberkeep_Farm folder from your AddOns folder
- Party tab: your own alts show up properly in the partner chooser

## 0.8.0

- Party tab: pick a duo and a trio partner for each alt from your friends, guild or party, offline ones too. See everyone's level side by side, set a goal level, and get a warning when you drift too many levels apart. Partners don't need Emberkeep
- Emberkeep Farm: a small gold-per-hour monitor while you farm, with Vendor/hr and AH/hr, a graph and what you looted. Destroyed loot comes back off the total. A Farm tab in Emberkeep's window shows the full session and your saved sessions. `/ekfarm` shows or hides it
- XP bar: finished quests are now split into "Ready to turn in" and "Travel to turn in" (quests that only ask you to go and talk to someone). `/emberkeep quests` lists how each quest is counted
- Windows are now solid, so the game no longer shows through. A new Window opacity option lets you make them see-through again if you like
- EK Drink and EK Health now use a mage's conjured food and water before anything bought

## 0.7.1

- Who can make it: item tooltips now name the alts who can make the item, under "Made by". Turn it off on the options page
- The Search tab now lists the recipes your alts know that match, with who knows each one. Click an alt to open their recipes. Search `#craft` for every recipe, or a profession like `#alchemy`
- Open each profession once more on each alt so Emberkeep saves which item each recipe makes

## 0.7.0

- Recipes: see what any alt can make. Click a profession skill on the Professions tab, or a profession on the alt card, to open that alt's recipes by category, with a search box and each recipe's skill-up colour
- Open each profession once on each alt so Emberkeep can save its recipes. New recipes are added as you learn them. A small book marks the skills whose recipes are saved
- Fixed: an alt's level went back to the level it logged in at when you logged out after levelling up

## 0.6.2

- Weapon buffs: the buff bar now reminds you when a weapon has no stone, oil, poison or shaman imbue on it, or under 2 minutes left, and you have one that fits. Click to put it on that weapon. Dual wielders get a button for each hand
- Pick your weapon buff for each hand by Shift-right-clicking its button or on the Buff bar options page. When your pick runs out, the next best is used
- Blessing priority: set the order you want Might, Wisdom and Kings in on the Buff bar options page (it starts as your class's order). Each paladin is asked for the next blessing down the list that you don't have. Shift-right-click a paladin's ask button to see the order and change it
- Raids: the buff bar now covers the whole raid, not just your party: class buffs to cast and buffs to ask for
- Asking for a buff now waits until the player who can give it is close enough to cast it on you

## 0.6.1

- Fixed: Ctrl + mouse wheel on the buff row or XP bar zoomed the camera once the cursor slipped off the bar, and the bar jumped as it resized. It now grows and shrinks from its middle and keeps resizing until you let go of Ctrl
- Fixed: XP food such as Spiced Wolf Meat and Slitherskin Mackerel wasn't offered when its tooltip loaded slowly. The EK food macros now save XP food for XP too
- Paladin blessings: a paladin's buff row now blesses the whole party, with the blessing that fits each class. Asking a paladin names the blessing you need, one from each paladin in your party, skipping any you already have
- Pick your XP food: choose which XP food each character eats, on the options page or by Shift-right-clicking the XP food button. When it runs out, the next XP food in your bags is used
- Shift-right-click any buff button for a menu that opens Emberkeep's options
- The color scheme and window scale options are now dropdowns
- The buff bar's options have their own page: Options > AddOns > Emberkeep > Buff bar
- Fixed: the Characters options page sometimes said "No characters saved yet"

## 0.6.0

- New window layout: icon tabs along the top (Roster, Character, Professions, Search), the Roster's focuses down the left (Rested, Overview, Legacy) and a status line along the bottom
- Character tab: replaces the side panel. The character you're on is pinned at the top as Playing now. Gear on a paper doll with item levels, your character's 3D model, and a card for your other alts with their face and the map of the zone they logged out in, all with their professions (hover for rank) and level and rested bars. Bags, Bank and Mail sit beside it
- Legacy points: a column and a Legacy focus show each alt's points to spend, and a popup at login tells you when you have some (tick "Don't show again" to stop it, or use /emberkeep legacy)
- Mail at a glance: a mail icon beside each alt, green, orange within a week of expiring, red within 3 days
- Buff buttons: a row of click-to-use buttons for buffs you're missing: XP food, the Cozy Sleeping Bag, your class buffs for you and your party, and a polite whisper to a party member who can give you one. Right-click to unlock it, drag to move, Ctrl + mouse wheel to resize
- XP bar: Emberkeep's own XP bar with your rested XP, XP from quests, XP per hour and time to level. Right-click to unlock it, drag to move, Ctrl + mouse wheel to resize. Turn any part off, switch to the game's classic colors, or go back to the game's bar with /emberkeep xpbar
- Sell junk: grey items sell when you open a vendor, 12 at a time so you can always buy one back. Hold Shift to keep them, or turn it off on the Helpers options page
- Food, drink and healing macros: EK Drink, EK Health and EK Bandage, kept up to date with the best items in your bags. Turn them off on the Helpers options page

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
