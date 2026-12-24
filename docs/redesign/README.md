# Wardrobe redesign: build notes

What to build, for whoever writes the Lua. The pictures in this folder are the approved mockup, at
1:1 pixels; the green behind them is only a backdrop. This is a UI change: matching, linking,
storing, the equip button's click handling and the savefile keep working as they do now.

Goal: a better overview and a clean window, with the game's own UI parts wherever one exists.

| Picture | Shows |
| --- | --- |
| `gear.png` | Gear tab, pieces still to equip |
| `missing.png` | Gear tab, set blocked |
| `complete.png` | Gear tab, everything on |
| `dragging-a-set.png` | "Crafting" being dragged up below "Raid DPS" |
| `storage.png` | Storage tab, shared storage open |
| `manage.png` | Manage tab |
| `no-sets.png` | First start |
| `on-screen.png` | On-screen button with its hover panel |
| `on-screen-storage-open.png` | The same while shared storage is open |
| `states.png` | Every slot and equip button state |

## Decisions already made

1. Slots sit where the character panel has them, and the item names show beside them.
2. The Bridle slot (21) goes.
3. Slot icons are the game's own character panel icons.
4. Store is one click: in the window's sidebar on every tab, and in the on-screen hover panel while
   shared storage is open. Only ticking pieces and picking the chest live in the Storage tab.
5. Sets are reordered by dragging them in the window's list. Move up / Move down go.
6. `Lotro.Window`, `Lotro.Button`, `Lotro.CheckBox`, `Lotro.TextBox` and `ItemControl` stay. Tabs,
   progress bars, slot frames and the hover panel are custom.

## Not known, find out or decide

- Image ids of the empty-slot icons and of the character panel's tab images. The mockup's icons
  were cut from a screenshot. Look them up in the game files; do not ship the crops, and do not
  guess an id. Without ids, leave an empty slot as the dark backing, draw tabs with back colours, and
  report what is missing.
- `Lotro.Button` may not render at 22 px height. If so use its native height.
- Whether `Lotro.Window` draws its frame well at 820 x 640. Nothing here has been run in game.

## Window: 820 x 640, fixed

Coordinates are window coordinates, including the title plaque. Title text is always "Wardrobe".
Clamp the saved position with the new size.

### Sidebar, x 14, width 180

| What | y | Notes |
| --- | --- | --- |
| "Wearing: Raid DPS (17/20)" | 48 | dim, x 22; `WARDROBE.ActiveText()`, moved here from the title |
| Set rows | from 70 | 40 each |
| "New from worn gear" button | 481 | |
| Store button | 517 | hidden with no set |
| Store note | 545 | dim, two lines, x 22 |
| "Show on-screen button" checkbox | 587 | replaces the Hide/Show equip button toggle |

A row has a dotted grip (x 22), the name (x 37), the count right-aligned to x 186, and a 3 px bar
29 px below the row's top (x 22, width 164) split green/yellow/red by worn / in bags / missing.
Selected row: back colour `#46381A`; other rows have none. The count reads `17/20`, or
`3 missing` in red when blocked, and is green when complete.

About 9 rows fit. More must scroll, not run into the buttons.

With no sets: "No sets yet" in the list, no Store block, and the right side shows only `no-sets.png`'s
message and button.

### Header, x 216 to 804

- Equip button (`EquipSlot`, 40 x 40) at 216, 52.
- Set name in Trajan Pro, about 18 px, at x 268; the headline follows on the same line.
- One dim line under it.
- Right-aligned: three small colour squares with "17 worn", "3 in bags", "0 missing".

| State | Headline | Line below |
| --- | --- | --- |
| No pieces | Empty set | Drag items onto the slots below. |
| Blocked | 3 missing (red) | Fetch them into your bags first. |
| Take-off is next | 3 to equip (yellow) | Click to take off *item*. |
| Pieces to put on | 3 to equip (yellow) | Right-click to put on *item*. |
| Complete | Everything is on (green) | Drop any shortcut on the button to keep it here. |

### Tabs, y 108, height 25

Gear, Storage, Manage, from x 216, 4 px apart, widths 72 / 94 / 92, with a 1 px `#8C8F96` line at
y 138 from x 216 to 804. Selected: blue with gold text. Others: near black with dim gold text.
The tab is not saved; the window opens on Gear.

### Gear tab

| | Position |
| --- | --- |
| Left column (8 slots) | 40 x 40 cells at x 216, first y 151, then every 46 px; text x 264, width 146 |
| Right column (7 slots) | cells at x 764; text right-aligned, x 610 to 756 |
| Centre panel | x 422, y 151, 176 x 364, back `#0E1014`, 1 px border `#33363C` |
| Bottom row (5 slots) | cells at y 527, centred in five columns 111 wide and 119 apart from x 216; text centred below |

Beside each cell: the slot label (Verdana 10, dim), then the item name (Verdana 12 or smaller, two
lines at most). When a piece is not worn the label becomes "Ring 2 · in bags" or
"Chest · missing" in that colour.

A piece of the set shows its item art as today (`ItemControl`, stored art when missing, faded if
possible). Only a slot that is not in the set shows the game's empty-slot icon, faded.

The centre panel shows, in this order of preference:

1. The hovered slot, with everything `RenderInfo` says now: state, chest it is stored in, the
   same-name and link hints, the take-off hint. Shorten the wording if needed but drop none.
2. Blocked: "Fetch first" in red, then per piece its slot and "In chest *name*" or "Not found".
3. Pieces to equip: "Up next", then per piece its slot and name.
4. Complete: "Set complete", "Every piece is worn."

Long lists end with "and N more". The link list and the `pairHint` text that `RenderBottom` shows
today move here too. At the panel's foot, under a line: "Drag an item onto a slot to put it in the
set." and "Right-click a slot to take it out."

### Storage tab

The same grid with a checkbox per piece of the set: left column x 391, right column x 612, 14 px
below the cell's top; bottom row to the right of the cell. Clicking the slot ticks it as well.
Dropping an item on a slot must still work here, since linking needs it.

Centre panel: "Shared storage chest", `<` and `>` buttons round the chest name, "4 pieces ticked",
and at the foot "Click a slot to tick or untick it." and "Then use Store on the left, or in the
on-screen button menu." No Store button here.

### Manage tab

Rows of title, dim explanation and a control on the right, first title at y 166, 66 px apart:

| Title | Explanation | Control |
| --- | --- | --- |
| Name | Shown in the list and above the on-screen button. | text box, 200 x 24 |
| Update from worn gear | Replaces every slot with what you are wearing now. | Update set |
| Button when complete | Shows the main weapon until you drop something on it. | Reset to weapon |
| Delete set | Your items stay where they are. | Delete set |

Update and Delete keep the two-click confirm. Reset is enabled only when `set.finish` is set.

## Store button

One shared function should give both buttons their text, enabled state and note.

- Text: "Store 3 pieces", "Store 1 piece", or "Store pieces" at zero. The number is what a click
  would move (`#WARDROBE.StorePlan( set, status, snapshot ).moves`), so it leaves out missing and
  unlinked pieces. While storing: "Storing 2 / 5".
- Enabled only when storage is open, a chest is known, the number is above zero and nothing is
  being stored.
- Note, first that applies: the server's slow-down wait; pieces not linked (orange); "Tick pieces
  in the Storage tab."; "No ticked piece is on you."; "Open shared storage at a vault-keeper.";
  no chests reported; "Into chest *name*."
- `OnStorageChanged` in `Main.lua` and the store run in `Storage.lua` call
  `WARDROBE.Redraw( "window" )` only. The on-screen panel now needs redrawing as well.

## Dragging sets

- Press anywhere on a row. Under 4 px of movement it is a click and selects the set.
- Past that it is a drag: the row is drawn at about 45 % and a 2 px gold line (`#F0E25A`) shows where
  it lands, above the target row when moving up and below it when moving down.
- The target is the start row plus the distance divided by the row height, rounded, clamped to the list.
- On release move the set there. The selected set stays selected, whichever set was moved.
- Replace `WARDROBE.MoveSet( index, delta )` with a move from one position to another.
- `Render` rebuilds the rows, and bag or equipment events can trigger it mid-drag, which would destroy
  the row holding the mouse. Reuse the rows or hold the rebuild until release.
- `EquipButton.lua`'s `handle.MouseDown/Move/Up` is a working example of a drag in this plugin.
- The on-screen panel's rows follow the order but cannot be dragged.

## On-screen button

The button, the name above it, hover, and dragging by the title keep working as now. The panel is
230 wide, back `#060605`, 1 px border `#8C8F96`:

- Title bar, 32 high, back `#15171C`: grip, headline from the table above, Open button.
- Set rows as in the window, without grips.
- While shared storage is open: a full-width Store button under the rows. Otherwise no space for it.
- Keep the orange "duplicates not linked" line, the row's "!" mark and the no-sets hint; the
  mockup leaves them out only because its example sets have no such pieces.

Take-off state of the equip button: the item stays visible, with "OFF" on a small `#5B9BF5` tag in
the top left corner and the count bottom right, so the two no longer overlap.

## Colours

| Use | Frame, bar | Text |
| --- | --- | --- |
| Worn | `#4C8F50` | `#86CF86` |
| In bags | `#E6B81A` | `#F0C83C` |
| Missing | `#E5484D` | `#FF8A84` |
| Take off | `#5B9BF5` | |
| Needs linking | `#F2801A` | `#FFA45C` |
| Not in the set | `#393939` | |
| Text / dim text | | `#F2EBCC` / `#A9AEB8` |

`Turbine.UI.Color` takes alpha first, then 0 to 1 values. The comment in `Constants.lua` about
part-transparent back colours still holds: use solid ones inside the window.

## Where

- `Constants.lua`: remove slot 21, colours. `Normalise` already drops saved items of unknown slots.
- `SetWindow.lua`: most of the work.
- `EquipButton.lua`: hover panel, OFF tag, `Summary` texts.
- `Main.lua`, `Storage.lua`: set moving, redraws.
- `tests/run.lua`, `tests/turbine_stub.lua`: tests of the changed UI. Cover dragging (click, up, down,
  past the ends, selection kept, a refresh mid-drag), both Store buttons and a save that has a Bridle.
- `README.md`, `CHANGELOG.md`: describe the new window.

Run `sh tests/run_all.sh` before and after. Then check in game: the frame, the button heights, fonts
and two-line names, item drops on both tabs, dragging a set, and storing from both buttons.
