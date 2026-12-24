# Wardrobe

Named equipment sets, put back on with one button.

The window (`/wardrobe`) is 820 x 640 and fixed:

- **Sidebar.** Which set you are wearing the most of (`Wearing: Raid DPS (18/20)`), then one row
  per set: name, `17/20` (or `3 missing` in red, green when complete) and a thin bar split green /
  yellow / red by worn / in bags / missing. Click a row to select it, **drag a row** to reorder
  (a gold line shows where it lands). More than ten sets scroll. Under the list: **New from worn
  gear**, the selected set's **Store** button with a note, and **Show on-screen button**.
- **Header.** The selected set's equip button, its name, a headline (`3 to equip`, `3 missing`,
  `Everything is on`, `Empty set`), one line on what to do next, and the worn / in bags / missing
  counts.
- **Gear tab.** The slots where the character panel has them: jewellery on the left, armour on the
  right, weapons and tools along the bottom, with the slot label and item name beside each. A piece
  not worn reads `Ring 2 · in bags` or `Chest · missing` in that colour. Drag an item onto a slot to
  set it; right-click a slot to take it out of the set. The centre panel shows the hovered slot, or
  else what to fetch first, what goes on next, or that the set is complete.
- **Storage tab.** The same grid with a tick box per piece (clicking the slot ticks it too), and the
  set's shared storage chest, picked from a dropdown in the centre panel.
- **Manage tab.** Name, Update from worn gear, Reset to weapon (the complete button), Delete set.
  Update and Delete ask for a second click.

Slot frames: green worn, yellow in bags, red missing (faded art), orange `!` needs linking, grey
not part of the set.

How sets work:

- **Equipping.** The equip button always holds the next piece of the selected set that is in your
  bags. **Right-click it**, as you would in the bags, and the piece goes on and the button moves to
  the following one. A count in its corner says how many are left.
- **Taking off first.** Before a new piece goes into Earring 2, Bracelet 2 or Ring 2, a foreign
  item in that slot comes off. The button shows that item with a blue **OFF** tag, and a click puts
  it in the bags. This keeps rings out of the wrong slot. A legendary is simply swapped, unless you
  tick **Unequip first** under it on the Gear tab: then the old one comes off first, for when the
  game refuses the new one while it is on. The legendary slots are the main hand and the class's
  legendary class item slot: the class slot for most classes, the ranged slot for a Hunter. With
  both legendaries ticked, both old ones come off before either new one goes on, since a tracery on
  one can refuse the other. The tick is kept per piece and survives Update and a new drop.
- **Complete.** Once the set is fully on, the button gets a green frame and shows the main weapon's
  picture. Drop anything on it to turn it into a quickslot holding that. Each set keeps its own, and
  **Reset to weapon** goes back to the picture.
- **Missing pieces.** If any piece is neither worn nor in the bags, the set is blocked. The button
  equips nothing and shows the number of missing pieces in red, and the centre panel lists them.
- **On-screen button.** The equip slot with the selected set's name above it: green once the set
  is fully on, grey otherwise. Hovering either opens a menu with the headline and one row per set:
  click a row to switch sets. While the shared storage is open it also has the Store button. Drag
  the menu's title bar to move the button, and click it to open the window.
- **Shared storage.** Tick pieces on the Storage tab and pick the set's chest there. At a
  vault-keeper with the shared storage open, **Store** (in the sidebar or the on-screen menu) moves
  every ticked piece, worn or in your bags, into that chest, and says how many a click will move.
  While it runs, the set's row (in the window and the on-screen menu) shows a spinner beside the name
  and `2 / 5` for the count, and the Store button turns into **Stop storing**. The equip button stays
  the selected set's own, so another set can be put on meanwhile. A
  ticked piece has to be dragged onto its slot once (it gets the orange `!` until then); unticked
  pieces are never asked for that. Taking pieces back out is up to you - a plugin cannot do it - but
  the centre panel names the chest each missing piece is in, as last seen with the storage open.

## Commands

| Command | Does |
|---|---|
| `/wardrobe` | open / close the set window |
| `/wardrobe button` | show / hide the on-screen equip button |
| `/wardrobe debug` | print what the client reports for your gear and bags |
| `/wardrobe storage` | print the shared storage chests, what Store would move, and where missing pieces are |
| `/wardrobe unlink` | forget the items dropped on Wardrobe (see "links" below) |

## Notes for development

- Plain tables and factories, no `class()`, same style as Gristle and ItemAssist. Load order is in
  `Main.lua`. `Utils.lua` and `Match.lua` are adapted from ItemAssist.
- **Equipping is the player's own click, nothing else.** The button shows the live bag `Item` in a
  mouse-visible `Turbine.UI.Lotro.ItemControl`, and right-clicking it uses the item, as in the bags.
  Prime Bags draws every bag item this way. The Lua side only chooses which item the button holds.
- **Links are optional.** `Shortcut( liveItem )` gives an empty shortcut, and real shortcut data only
  comes from a drag. Items dropped on Wardrobe are kept as `links[itemName] = { data, ... }` (up to
  4 copies, newest first). A linked piece goes on a `Quickslot` instead (`SetUseOnRightClick( true )`,
  so it also takes a left-click). A piece dragged onto its own slot uses only that copy; a piece
  without data of its own tries the copies linked under its name in turn. The button moves to the next copy
  when the same piece is still due after an equip, or when a click changed nothing for 1.5 s.
- Item art comes from `GetItemInfo():GetIconImageID()`. `Item:GetIconImageID()` drew blank. Cells
  draw a present item with a mouse-invisible `ItemControl`, and use the stored icon id only for a
  missing item.
- Sets are stored per character as
  `sets = { { name, items = { { slot, name, data, icon } } } }`. `slot` is the
  `Turbine.Gameplay.Equipment` index, and `data` is the shortcut data string
  (`0x<instance>,0x<item id>`). It can be `""` when the client does not describe an undragged item.
- **Matching** (`Inventory.lua`) runs in two passes, though in practice live items only have names. The first matches on the exact instance. The
  second matches on name, but only when one side has no instance, so a second copy of a same-named
  item (often a different tier) never stands in for the real one. Each item is claimed once, which
  keeps two identical rings apart.
- Every inventory event re-arms one 0.2 s timer, and the rescan happens there. `ItemEquipped` also
  takes the just-equipped piece off the button at once, so a fast double click cannot hit it.
- **Old and new items with the same name** (legendaries are often renamed alike) cannot be told
  apart by name, so the set may take the old worn one for its own piece and swap nothing. When the
  player carries more items of a name than the set has pieces of it, an unlinked piece gets the
  orange warning. Once the piece is dragged onto its slot, its data is asked of the game
  (`WARDROBE.LocateLinked`). `Shortcut( Item, data ):GetItem()` resolves a worn copy as well as a
  bag one (seen in game with a class item dragged from the character panel), so the resolved item
  is matched against the same-named items worn and carried: the same object first, else the only
  one with the same details (`WARDROBE.Fingerprint`: quality, durability, wear state, art). If the
  game resolves nothing, the copy is taken as worn. `/wardrobe debug` prints the details of the
  legendary slots. A drop on the equip button links the copy to the selected set's piece of that
  name, if only one piece has it. **Update from worn gear** keeps a piece's link while that copy is
  the one worn in its slot, and **New from worn gear** gives a worn piece the only link of its name
  that is worn there (`WARDROBE.KeepLinks`).
- **Identical copies** (two equal class items, each in its own set) report the same details, and
  link data resolves to a fresh object, so nothing read from the game says which is worn. Wardrobe
  remembers it per slot (`settings.worn`): when its own button equips a linked copy; when a copy is
  swapped for another of the same name (the one that went on is the only other linked copy); and
  when a copy is dropped onto its own slot in the window while that slot wears the same name
  (`WARDROBE.NoteDropped`). The drop does not say where it came from, so: the dragged Item being the
  very object worn or in a bag slot decides, if the game hands out the source's own object; else a
  different copy already remembered as worn means this one came from the bags; else the dropped
  copy is taken as the worn one. The chat line after a drop says which. A worn item remembered as
  another copy is never taken for a piece. Emptying the slot forgets it.
- **Same-named pieces get a warning.** If two pieces of a set share a name (two equal earrings), the
  right-click route equips the first, and then the button can stay stuck until the mouse has been off
  it for a few seconds. That was seen in game, and neither a fresh ItemControl, holding the stale
  bag index, nor a 2 s wait after each equip fixed it. Such pieces are still offered as normal, but `WARDROBE.NeedsLink` flags them:
  the cell gets an orange corner, the button an orange frame, and the window shows a hint. Dropping
  each copy onto its own slot gives it data, which goes on the Quickslot and picks exactly that copy.
  The 3 s bag-index hold (`WARDROBE.Consume`) is kept as a guard against stale bag reads.
- **The complete button.** Once a set is fully on, the button shows the set's art, and its frame
  accepts a drop. A dropped shortcut is stored as `set.finish` (`{ type, data }`) and shown on a
  separate Quickslot (`finishSlot`). There is no default quickslot. Drag data for an item has a zero type ID
  (`0x<instance>,0x00000000`, as in every savefile here), so a quickslot finds the item only in the
  bags and draws a worn item as a black square. On a complete set everything is worn, so a dropped
  item gets its icon drawn over the quickslot (`WARDROBE.FinishIcon`): from the drop, or else looked
  up through the links by instance. The icon is mouse-invisible, so clicks reach the quickslot. All drawn item art is
  stacked from the item's background, quality and icon images in `AlphaBlend`
  (`WARDROBE.ItemImages`, as LootLogs does); a bare icon on the default blend mode drew wrong in game. "Emptying" the quickslot means
  making a new one, because `SetShortcut( nil )` misbehaves.
- Take-offs: `WARDROBE.TakeOffFirst` in `Constants.lua` lists the slots. `Status` sets `takeOff`
  when the next piece's slot holds an item no set entry claimed. The button then shows an OFF step,
  and its frame click runs `WARDROBE.TakeOff`, which is `Backpack:PerformItemDrop` into the first
  free bag slot. That needs no link. It never runs without a click.
- **Storing** (`Storage.lua`) is `SharedStorage:PerformShortcutDrop( shortcut, chest, false )` with a
  shortcut rebuilt from link data. The server refuses fast moves ("Too many requests, slow down."
  after 3-4 at 0.4 s, seen in game) and says so only in chat, and a move sent while the last is still
  on its way fails too. So a run sends one piece and waits until it has arrived before the next:
  gone from the character, and `Bank:GetCount()` up, `ItemAdded` seen, or gone for 0.5 s (the count
  can come late, and a piece only leaves once the server took it). Checked every 0.2 s and on
  `ItemAdded`. Sends also keep a learned gap, `settings.storePace = { gap, floor }`: each clean move
  tries the next 0.1 s sooner, never at or below `floor`, the fastest spacing refused. Only the chat
  line (`Turbine.Chat.Received`, `WARDROBE.OnStoreChat`) slows it: the floor rises to the refused
  spacing, but at most 1.5 s (a refusal after a long pause says nothing about spacing), the gap
  stretches by 1.5 and the piece goes again after 3 s. A run without a refusal lowers the floor by
  15 %. No arrival within 6 s resends the piece but leaves the pace alone: that is lag. (Counting it
  as a refusal ratcheted the pace up to its 6 s cap in game; a saved floor above 1.5 s is dropped
  on load.) 3 sends at most per piece. When the client throws instead
  ("Failed to get the item to deposit."), nothing went out: the piece is tried again after 3 s without
  touching the pace, and nothing is said unless the final report names it. `WARDROBE.CancelStore`
  sends nothing more, keeps a piece already on its way in the report, and finishes after 1 s. The
  run follows its set by identity, not index, so reordering sets meanwhile is safe; deleting the set
  stops the run. The row spinner (`EquipButton.lua`) is eight 2 px dots stepped by one `spin` timer
  while `WARDROBE.Storing` is set. A last re-read reports pieces still
  worn or carried. That is why a ticked piece needs a link (`WARDROBE.StoreNeedsLink`): its own data, or a link
  of its name that `LocateLinked` resolves to the bag item the set counts. Chest names are read only
  while the storage is open (`IsAvailableChanged`, `ChestNameChanged`, `ItemsRefreshed`) and kept in
  `settings.chests`. The API does not say whether chest indices start at 0 or 1: `ReadChests` takes
  0-based when `GetChestName( 0 )` answers, and `/wardrobe storage` prints the raw answers. A set
  keeps `chest` (index) and `chestName`, so a renumbered list still finds the chest by name. Entries
  carry `store = true` when ticked; a slot keeps its tick when its item is replaced.
- **Taking items out of storage is impossible from Lua** (tried 2026-12-24). Banks have no withdraw
  method; the only way out is `Backpack:PerformShortcutDrop` with the shortcut of a real drag out of
  the storage window, which cannot be dropped on a plugin control. A rebuilt link ("Source item not
  found!"), the stored item's own shortcut, `PerformItemDrop` of it, the link's second half set to
  the chest or 1-32, and undocumented shortcut types all failed. Instead `WARDROBE.ReadStored` keeps
  `settings.stored = { [name] = { { chest, art } } }`, one per stored copy, whenever the storage is
  open, and the missing list names each piece's chest, also away from the vault-keeper (as last
  seen). The set's own chest is checked first: any copy of the name there names that chest alone.
  Otherwise copies in other chests are narrowed down by the piece's stored art (background, quality
  frame, icon); if that does not single one out, every candidate chest is named ("Gear or Raid")
  rather than guessing.
- **The window** (`SetWindow.lua`) is drawn from plain controls with solid back colours, plus
  `Lotro.Window`, `Lotro.Button`, `Lotro.CheckBox`, `Lotro.TextBox`, `Lotro.ScrollBar` and
  `ItemControl`. The character panel's empty-slot pictures and tab art are not used: their image ids
  are not known. The dat maps those art names only to internal `0x10xxxxxx` enum values, not to the
  `0x41xxxxxx` ids `SetBackground` takes. An empty slot is the dark backing, and the tabs are back
  colours. Labels cannot measure text, so the headline beside the set name and the header counts
  are placed by estimated glyph widths.
- **Set rows** (`WARDROBE.SetRow` in `EquipButton.lua`) are shared by the window and the on-screen
  menu. The window keeps a fixed pool of ten and reuses it on every render, because a bag event
  during a drag would otherwise destroy the row holding the mouse. A press moving under 4 px is a
  click; past that the target is the start row plus the distance over the row height, rounded and
  clamped, and `WARDROBE.MoveSetTo( from, to )` moves it on release, keeping the selected set
  selected.
- **The chest dropdown** is built by hand; the API has no dropdown control. Its list hangs on the
  window rather than the centre panel, so the panel cannot clip it, at z-order 201 above a
  see-through, window-sized catcher (200) that closes it on a click elsewhere. Twelve rows show; a
  longer list scrolls by wheel or scroll bar, and opens with the set's chest in view. A pick is
  `WARDROBE.PickChest( set, i )`. It stays shut with fewer than two known chests.
- **The Store button's** text, state and note come from one function, `WARDROBE.StoreButtonState`
  (`Storage.lua`), for both buttons. Its number is `#StorePlan(...).moves`: what a click would move.
- Offline tests: `cd Wardrobe && sh tests/run_all.sh` (English and German/French client).
