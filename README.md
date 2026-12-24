# Wardrobe

Named equipment sets, put back on with one button.

- **Sets.** A set is the item for some or all of your equipment slots. Make one from what you wear,
  update it from what you wear, rename it, delete it.
- **Editing.** Drag an item onto a slot of the paperdoll to set that slot. Right-click a slot to
  take it out of the set, and the set then ignores that slot.
- **Layout.** Like the character window: jewellery on the left, armour on the right, weapons and
  tools along the bottom. Hover a slot to see its details in the middle.
- **Taking off first.** Before a new piece goes into Earring 2, Bracelet 2, Ring 2 or a legendary
  slot, a foreign item in that slot comes off. The button shows it in blue with **OFF**, and a click
  puts it in the bags. This keeps rings out of the wrong slot and stops a legendary from being
  refused. The legendary slots are the main hand and the class's legendary class item slot: the
  class slot for most classes, the ranged slot for a Hunter. When the set swaps both legendaries,
  both old ones come off before either new one goes on, since a tracery on one can refuse the other.
- **Equipping.** The equip button always holds the next piece of the selected set that is in your
  bags. **Right-click it**, as you would in the bags, and the piece goes on and the button moves to
  the following one. A red count in its corner says how many are left.
- **Complete.** Once the set is fully on, the button gets a green frame and
  shows the main weapon's picture. Drop anything on it to turn it into a quickslot holding that.
  Each set keeps its own, and **Reset complete button** goes back to the picture.
- **Missing pieces.** If any piece is neither worn nor in the bags, the set is blocked. The button
  equips nothing and shows the number of missing pieces in red, and the window lists them.
- **Active set.** The window title and the hover panel show which set you are wearing the most of,
  e.g. `Wearing: Raid DPS (18/20)`.
- **On-screen button.** The equip slot with the selected set's name above it: green once the set
  is fully on, grey otherwise. Hovering either opens a panel with the set's status and one row per
  set: click a row to switch sets. Drag the panel's title to move the button, and click the title to
  open the window.

- **Shared storage.** Tick the box beside a slot to mark that piece for storing, and pick the set's
  chest in the left column. At a vault-keeper with the shared storage open, **Store ticked pieces**
  moves every ticked piece, worn or in your bags, into that chest. A ticked piece has
  to be dragged onto its slot once (it gets the orange corner until then); unticked pieces are never
  asked for that. Taking pieces back out is up to you - a plugin cannot do it - but the list of
  missing pieces names the chest each one is in, as last seen with the storage open.

Slot colours: green worn, yellow in bags, red missing, grey not part of the set.

## Commands

| Command | Does |
|---|---|
| `/wardrobe` | open / close the set window |
| `/wardrobe button` | show / hide the floating equip button |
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
  shortcut rebuilt from link data, one piece a second. The server refuses faster moves ("Too many
  requests, slow down." after 3-4 at 0.4 s, seen in game) and says so only in chat, so each piece is
  checked gone before the next; a refused one is sent again after 4 s (3 sends at most) and the rest
  of the run goes every 2 s. A last re-read reports pieces still worn or carried. That is why a ticked piece needs a link (`WARDROBE.StoreNeedsLink`): its own data, or a link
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
- Offline tests: `cd Wardrobe && sh tests/run_all.sh` (English and German/French client).
