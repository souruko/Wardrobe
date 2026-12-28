# Changelog

## 0.3.3

**Storing part of a set no longer fills the chat.** When you stored a set whose other pieces were
already in the chest, Wardrobe printed a line for each of them saying it "stays: not worn and not
in your bags". Those pieces are simply put away already, so the lines are gone. You are still told
when a piece stays behind for a reason you can fix, such as an item that was never linked.

## 0.3.2

**No more red "1" after equipping one of a matching pair.** When a set holds two identical items,
such as a pair of earrings or rings, putting one on sometimes swapped it with the other copy you
were already wearing. The on-screen button then turned red, showed "1" as if a piece were missing,
and you had to wait a few seconds before you could carry on. The copy that came off now counts
straight away, and you can keep equipping without a pause.

## 0.3.1

**Storing two pieces with the same name is fast again.** When a set held two items of one name, such
as a pair of identical rings, storing stalled for about ten seconds after the first of them while
Wardrobe waited for a piece that had already gone. The second now follows at the normal pace. A
piece you carry a spare copy of is also no longer reported as "not stored" after it went into the
chest.

## 0.3.0

**A new Wardrobe window.** The window is redesigned and has a fixed size. Your sets are listed down
the left, each with a small bar showing how much of it is worn (green), in your bags (yellow) and
missing (red), and a count such as `17/20` or `3 missing`. Drag a set up or down to reorder it; the
Move up and Move down buttons are gone. With many sets the list scrolls. The set you are wearing is
named at the top of the list, and the window's title is always just "Wardrobe".

The selected set sits on the right with its equip button, its name and a short line saying what to
do next, such as "Right-click to put on Vanguard Gauntlets." Below that are three tabs:

- **Gear** lays the slots out as the character panel does, with each item's name beside its slot,
  and "in bags" or "missing" in colour when it is not on. The middle panel describes the slot under
  the mouse, or else what to fetch first or what goes on next.
- **Storage** has the tick boxes, and clicking a slot ticks it too. The set's chest is picked from a
  dropdown.
- **Manage** holds renaming, Update from worn gear, resetting the complete button and deleting.

The on-screen button's menu matches the window, with the same set rows and the set's status in its
title bar. When a piece has to come off first, the equip button keeps showing the item with a small
blue **OFF** tag, so the count stays readable. The Bridle slot is gone; a Bridle piece in a saved set
is dropped.

**Legendaries are your call.** The equip button no longer takes a legendary off by itself before
putting the new one on; it swaps it like any other piece. If the game refuses a legendary while the
old one is still on, tick **Unequip first** under it on the Gear tab. Tick both your weapon and your
class item, and both old ones come off before either new one goes on.

**Faster, steadier storing.** Store is now one button on the left, on every tab, and says how many
pieces a click will move; while your shared storage is open it is in the on-screen button's menu as
well. Each piece has to arrive in your shared storage before the next one is sent, so one slow move
no longer makes the next fail too. Wardrobe learns how fast the server lets it store: it speeds up
while pieces go through, and when the server answers "Too many requests" it slows down just enough
and tries that piece again. What it learns is kept for next time.

While a set is being stored, a small spinner turns beside its name in the set list, and its count
shows how far along it is, such as `2 / 5`. The equip button is left alone, so you can keep putting
on another set meanwhile. Click **Stop storing** to stop; the piece already on its way still lands
and the rest stay put. The confusing "could not store ... Failed to get the item to deposit" message
is gone: Wardrobe simply tries that piece again and only names pieces that in the end did not go.

## 0.2.0

Wardrobe can put a set away into your shared storage. Tick the small box beside each slot you want
stored, and pick the set's chest with the arrows in the left column. At a vault-keeper with your
shared storage open, **Store ticked pieces** moves every ticked piece into that chest, whether you
are wearing it or carrying it. Each piece has to be dragged onto its slot once first; a ticked piece
that has not been gets the orange corner, and unticked pieces are never asked for it.

Storing goes one piece a second, because the game refuses faster moves with "Too many requests,
slow down." If it still refuses one, Wardrobe waits a moment, tries again and goes slower for the
rest. Chat tells you how many pieces went in and names any that did not.

Taking pieces back out has to be done by hand, because the game does not let plugins take items out
of storage. To help, the list of missing pieces now says which chest of your shared storage each one
is in, also away from the vault-keeper, as last seen. If the set's own chest holds an item of that
name, that chest is named; otherwise a piece that looks like the set's is preferred, and if Wardrobe
still cannot tell, it names every chest it could be in.

## 0.1.1

Right after you equip a piece by right-clicking the equip button, the first set in its hover panel
can be clicked again. Before, the button sat over the top of the panel and swallowed clicks on the
title and the first set until you moved away.

## 0.1.0

Swapping legendaries works properly now. When a set changes both your main-hand weapon and your
legendary class item, the equip button takes **both** old ones off first and only then puts the new
ones on, so a tracery on one can no longer refuse the other. The class item slot is the right one for
your class: the class slot for most, the ranged slot (the bow) for a Hunter.

An old legendary with the same name as its replacement no longer counts as the set's own piece.
Drag the right copy onto its slot in the window once, and Wardrobe tells the two apart from then on,
including two identical copies kept in different sets. The chat line after the drop says which copy
it took. If you carry more items of a name than the set uses and none has been dragged on yet, the
slot shows the orange warning. Dropping an item on the equip button now links it to the selected
set's piece of that name too.

Pictures of pieces that are not on you are drawn with their proper background and quality frame,
just like the ones in your bags.

The panel that opens over the equip button shows the selected set's name and how much of it is on
(for example *Raid DPS (18/20)*) in its title bar, with the set list straight underneath and less
clutter around it.

Escape closes the Wardrobe window, as it does the game's own windows.

## 0.0.1

When a set is fully on, the equip button now shows a picture of the set's main weapon instead of a
black square. Drop an item, skill or emote onto it to put that there instead, and each set keeps its
own. An item you are wearing is drawn with its own icon, because the game cannot show a worn item on
a quickslot by itself. **Reset complete button** in the window goes back to the picture.

Item pictures on the button and in the window now look the way they do in your bags, instead of
having their edges drawn wrong.

The panel that opens when you hover the equip button has an **Open** button in its title bar, which
opens the Wardrobe window.

**Move up** and **Move down** under the set list change the order of your sets.

The highlight on the selected set is solid again rather than see-through, and the name box lines up
with the buttons above it.

## 0.0.0

First release. Save the gear you are wearing as a named set, and put a set back on later without
hunting through your bags for each piece.

Open the window with `/wardrobe` or from the plugin manager. **New from worn gear** saves
everything you have on as a set; **Update from worn gear** overwrites the selected set with what you
wear now, and **Delete set** removes it. Both of those ask for a second click, so a stray click cannot
throw a set away. Click a set's name in the list to select it, and type in the name box to rename it.

Each set is laid out like your character window, with jewellery down the left, armour down the
right, and weapons and tools along the bottom. Each slot is coloured by where that piece is right now:
green if you are wearing it, yellow if it is in your bags, red if it is not on you at all, and grey
for slots that are not part of the set. To change a set by hand, drag an item from your bags or
character panel onto a slot. Right-click a slot to take it out of the set, so the set leaves that
slot alone. Hover a slot to see its piece, where it is and what to do about it in the middle of the
window, where your character's portrait would be.

To put a set back on, right-click the equip button, just as you would right-click an item in your
bags. It always holds the next piece that is in your bags, with a red number in its corner counting
how many pieces are still to go on. Right-click it, the piece goes on, and the button moves to the
next one. The game only lets a plugin equip something through a real click, so a full change costs
one click per piece. Rings, earrings and bracelets count as worn in either slot of their pair.

Once the whole set is on, the button gets a green frame and becomes an ordinary quickslot for you to
use. By default it holds the set's main weapon, if you have dragged that onto Wardrobe; otherwise it
shows the weapon's picture. Drop anything onto it (an item, a skill or an emote) and that set keeps
it. **Reset complete button** in the window puts the main weapon back.

The right earring, right bracelet and right ring, the main hand and the ranged or class item slot are
emptied before a new piece goes in. Otherwise a ring could land in the wrong slot, or a legendary
item could be refused. When that is needed, the button first shows the piece that has to come off,
in blue with **OFF**. Click it and the piece goes into your bags, then the button offers the new one.
Nothing comes off unless you click.

Two pieces with the same name, like a pair of equal earrings, still go on the same way, but
Wardrobe cannot tell them apart in your bags, and the button can stick after the first one. If it
does, move the mouse off the button for a moment. Such slots have an orange corner, and the button
has an orange frame while it holds one. The panel that opens when you hover the button warns about
them too, under the list of sets, and marks that set's row with an orange **!**. Dragging each copy onto
its own slot once makes them go on cleanly, and the warnings go away.

If any piece is not in your bags (left in the vault, in the mail, or sold), the set is blocked.
Nothing is equipped, the button shows in red how many pieces are missing, and the window lists
exactly which ones. Fetch them and the button picks up straight away.

The equip button also sits on screen on its own, with the selected set's name above it. The name is
green once the whole set is on and grey while anything is left to do. Hover the button or its name
and a small panel opens beside it with the selected set's name, how much of it is left to put on,
and which of your sets you are wearing most of. Below that is a row for each of your sets, and
clicking one makes it the selected set. Drag the panel's title to move the button, and click the
title to open the window. `/wardrobe button` hides the button.
