--=================================================================================================
--= Wardrobe offline suite. Runs the real source against tests/turbine_stub.lua under lua5.1.
--=
--=   cd Wardrobe && lua5.1 tests/run.lua [euro]
--=================================================================================================

local euro = arg[1] == "euro"
local stub = dofile( "tests/turbine_stub.lua" )

local passed, failed = 0, 0

local function check( name, got, want )
	if got == want then
		passed = passed + 1
	else
		failed = failed + 1
		print( "FAIL  " .. name .. ": got " .. tostring( got ) .. ", want " .. tostring( want ) )
	end
end

local function section( name ) print( "-- " .. name ) end

-- equipment indices
local HEAD, CHEST, RING1, RING2, MAIN, RANGED, CLASS = 1, 2, 11, 12, 16, 18, 20
local HUNTER, CHAMPION = 162, 172

-- item data strings, the shape a drag hands out
local HELM   = "0x0345000259000001,0x70000001"
local ARMOUR = "0x0345000259000002,0x70000002"
local RINGA  = "0x0345000259000003,0x70000003"
local RINGB  = "0x0345000259000004,0x70000004"
local RINGA2 = "0x0345000259000005,0x70000003"   -- a second copy of ring A
local SWORD  = "0x0345000259000006,0x70000006"
local AXE    = "0x0345000259000007,0x70000007"

local items = {
	helm   = stub.NewItem( "Helm", HELM, 201 ),
	armour = stub.NewItem( "Armour", ARMOUR, 202 ),
	ringA  = stub.NewItem( "Ring A", RINGA, 203 ),
	ringB  = stub.NewItem( "Ring B", RINGB, 204 ),
	ringA2 = stub.NewItem( "Ring A", RINGA2, 203 ),
	sword  = stub.NewItem( "Sword", SWORD, 205 ),
	axe    = stub.NewItem( "Axe", AXE, 206 ),
	ear    = stub.NewItem( "Earring", "0x0345000259000008,0x70000008", 207 ),
	ear2   = stub.NewItem( "Earring", "0x0345000259000009,0x70000008", 207 ),
	staff  = stub.NewItem( "Staff", "0x034500025900000A,0x7000000A", 208 ),
	rod    = stub.NewItem( "Rod", "0x034500025900000B,0x7000000B", 209 ),
	-- legendaries renamed alike: a new pair and the old pair they replace, all called "Bonk"
	bonkM    = stub.NewItem( "Bonk", "0x0345000259000020,0x00000000", 301 ),
	bonkC    = stub.NewItem( "Bonk", "0x0345000259000021,0x00000000", 302 ),
	oldBonkM = stub.NewItem( "Bonk", "0x0345000259000022,0x00000000", 301 ),
	oldBonkC = stub.NewItem( "Bonk", "0x0345000259000023,0x00000000", 302 ),
	-- a class item and the older one it replaced: same name and art, another quality
	belt     = stub.NewItem( "Guardian's Belt", "0x0345000259000030,0x00000000", 303, 5 ),
	oldBelt  = stub.NewItem( "Guardian's Belt", "0x0345000259000031,0x00000000", 303, 4 ),
	-- two identical copies of one class item, each for its own set: nothing read tells them apart
	twinA    = stub.NewItem( "Twin Belt", "0x0345000259000040,0x00000000", 304, 5 ),
	twinB    = stub.NewItem( "Twin Belt", "0x0345000259000041,0x00000000", 304, 5 ),
}

local equipment, backpack

local function Boot( saved, options )

	options = options or {}

	stub.store = {}
	stub.lines = {}
	stub.menu = nil
	stub.shortcutFromItem = options.fromItem ~= false
	stub.itemsByData = {}

	for _, item in pairs( items ) do stub.itemsByData[ item._data ] = item end

	-- as in the client: link data finds its item through the bags only
	stub.resolveInBags = options.bagsOnly and function( item ) return backpack:IndexOf( item ) ~= nil end or nil
	stub.resolveClone = options.clone

	local player = stub.NewActor{ kind = "player", name = "Tester", class = options.class }
	equipment = stub.NewEquipment()
	backpack = stub.NewBackpack( 30 )
	backpack.equipment = equipment
	function player:GetEquipment() return equipment end
	function player:GetBackpack() return backpack end
	if options.storage ~= nil then
		options.storage.backpack = backpack
		function player:GetSharedStorage() return options.storage end
	end

	for index, item in pairs( options.worn or {} ) do equipment.items[ index ] = item end
	for index, item in pairs( options.bags or {} ) do backpack.items[ index ] = item end

	stub.Install( player, { euro = euro } )

	if saved ~= nil then
		stub.store.character = { wardrobeSettings = saved }
	end

	WARDROBE = nil
	local ok, err = pcall( import, "Wardrobe.Main" )
	if not ok then error( "Main failed to load: " .. tostring( err ), 0 ) end

end

local function Entry( slot, item, noData )
	return { slot = slot, name = item._name, data = noData and "" or item._data, icon = item._icon }
end

-- a legendary piece with "Unequip first" ticked (Gear tab)
local function Ticked( entry )
	entry.takeOffFirst = true
	return entry
end

local function Save( sets, extra )
	local data = { version = 1, selected = 1, sets = sets }
	for k, v in pairs( extra or {} ) do data[k] = v end
	if euro then data = WARDROBE.ConvertToEuro( data ) end
	return data
end

-- the timers run on game time; this lets the debounced rescan fire
local function Settle()
	stub.Tick( 0.5 )
end

local function StatusOf( i )
	return WARDROBE.State.statuses[ i or 1 ]
end

-- what the button holds: the quickslot's item when it is a linked piece, else the ItemControl's
local function ButtonItem( view )
	if view.slot.quickslot:IsVisible() then
		local shortcut = view.slot.quickslot:GetShortcut()
		local item = shortcut and shortcut:GetItem() or nil
		-- a fresh object (stub.resolveClone) stands for the real one
		local meta = item and getmetatable( item )
		if meta and type( meta.__index ) == "table" and meta.__index._data then item = meta.__index end
		return item
	end
	if view.slot.itemControl:IsVisible() then
		return view.slot.itemControl:GetItem()
	end
	return nil
end

-- what a real click on the equip button does: the item leaves the bags and goes on
local function Click( view, slot )
	local item = ButtonItem( view )
	if item == nil then return nil end
	local from = backpack:IndexOf( item )
	local old = equipment.items[ slot ]
	backpack:Take( from )
	equipment:Equip( slot, item )
	if old ~= nil then backpack:Put( from, old ) end
	Settle()
	return item
end

---------------------------------------------------------------------------------------------------
section( "load with no savefile" )
---------------------------------------------------------------------------------------------------

Boot( nil )
check( "no sets", #WARDROBE.Settings.sets, 0 )
check( "button visible by default", WARDROBE.Button.window:IsVisible(), true )
check( "window hidden", WARDROBE.Window:IsVisible(), false )
check( "command registered", stub.command ~= nil, true )
check( "options panel", plugin.GetOptionsPanel() ~= nil, true )
check( "button says no sets", WARDROBE.Button.slot.mark:GetText(), "-" )

---------------------------------------------------------------------------------------------------
section( "identity" )
---------------------------------------------------------------------------------------------------

check( "instance parsed", WARDROBE.Instance( HELM ), "0345000259000001" )
check( "zero instance is nothing", WARDROBE.Instance( "0x0000000000000000,0x700713ED" ), nil )
check( "garbage is nothing", WARDROBE.Instance( "hello" ), nil )

local dropped = WARDROBE.EntryFromShortcut( HEAD, stub.NewShortcut( 2, HELM ) )
check( "drop entry slot", dropped.slot, HEAD )
check( "drop entry name", dropped.name, "Helm" )
check( "drop entry icon", dropped.icon, 201 )

local skill, reason = WARDROBE.EntryFromShortcut( HEAD, stub.NewShortcut( 6, "0x7006D100" ) )
check( "skill refused", skill, nil )
check( "skill reason", reason, "only items can go in a set" )

---------------------------------------------------------------------------------------------------
section( "capture from worn gear" )
---------------------------------------------------------------------------------------------------

Boot( nil, { worn = { [HEAD] = items.helm, [CHEST] = items.armour, [RING1] = items.ringA } } )
WARDROBE.Window:Show()
WARDROBE.Window.newButton.Click()

local set = WARDROBE.Settings.sets[1]
check( "set made", set ~= nil, true )
check( "set named", set.name, "Set 1" )
check( "three items", #set.items, 3 )
check( "head captured", select( 2, WARDROBE.FindEntry( set, HEAD ) ).data, HELM )
check( "selected", WARDROBE.Settings.selected, 1 )
check( "complete", WARDROBE.IsComplete( StatusOf() ), true )
check( "complete: no word on the button", WARDROBE.Button.slot.mark:GetText(), "" )
check( "complete: the set's picture (chest, no main hand)", WARDROBE.Button.slot.artLayers.icon:GetBackground(), 202 )
check( "picture shown", WARDROBE.Button.slot.art:IsVisible(), true )
check( "no empty quickslot over it", WARDROBE.Button.slot.finishSlot:IsVisible(), false )
check( "saved", stub.store.character.wardrobeSettings ~= nil, true )
check( "active set", WARDROBE.State.active, 1 )
check( "window title stays plain", WARDROBE.Window.window:GetText(), "Wardrobe" )
check( "sidebar names the worn set", WARDROBE.Window.wearing:GetText(), "Wearing: Set 1 (3/3)" )

WARDROBE.Window.newButton.Click()
check( "second set gets the next name", WARDROBE.Settings.sets[2].name, "Set 2" )

-- a client that will not describe undragged items still captures, by name
Boot( nil, { fromItem = false, worn = { [HEAD] = items.helm } } )
WARDROBE.Window.newButton.Click()
check( "captured without data", WARDROBE.Settings.sets[1].items[1].data, "" )
check( "and still counts as worn", WARDROBE.IsComplete( StatusOf() ), true )

---------------------------------------------------------------------------------------------------
section( "status: worn, in bags, missing" )
---------------------------------------------------------------------------------------------------

Boot( Save{ { name = "Raid", items = { Entry( HEAD, items.helm ), Entry( CHEST, items.armour ), Entry( MAIN, items.sword ) } } },
	{ worn = { [HEAD] = items.helm }, bags = { [3] = items.armour } } )

local status = StatusOf()
check( "worn count", status.worn, 1 )
check( "bags count", status.inBags, 1 )
check( "missing count", status.missing, 1 )
check( "head worn", status.bySlot[ HEAD ].state, "worn" )
check( "chest in bags", status.bySlot[ CHEST ].state, "inBags" )
check( "sword missing", status.bySlot[ MAIN ].state, "missing" )
check( "missing list", status.missingList[1].name, "Sword" )

---------------------------------------------------------------------------------------------------
section( "blocked while anything is missing" )
---------------------------------------------------------------------------------------------------

check( "blocked", WARDROBE.IsBlocked( status ), true )
check( "button hidden", WARDROBE.Button.slot.quickslot:IsVisible(), false )
check( "button face shows the missing count", WARDROBE.Button.slot.mark:GetText(), "1" )
check( "count in bright red", WARDROBE.Button.slot.mark:GetForeColor(), WARDROBE.Colors.count )
check( "no corner count while blocked", WARDROBE.Button.slot.badge:GetText(), "" )
check( "name above the button", WARDROBE.Button.nameLabel:GetText(), "Raid" )
check( "name grey while incomplete", WARDROBE.Button.nameLabel:GetForeColor(), WARDROBE.Colors.dim )
local _, buttonTop = WARDROBE.Button.slot.frame:GetPosition()
check( "button sits under the name", buttonTop > 0, true )

WARDROBE.Window:Show()
check( "window button hidden too", WARDROBE.Window.slot.quickslot:IsVisible(), false )

-- fetch the sword into the bags: the block lifts and the first piece is offered
backpack:Put( 7, items.sword )
Settle()
check( "unblocked", WARDROBE.IsBlocked( StatusOf() ), false )
check( "count gone once nothing is missing", WARDROBE.Button.slot.mark:GetText(), "" )
check( "name still grey", WARDROBE.Button.nameLabel:GetForeColor(), WARDROBE.Colors.dim )
check( "button offers the chest first (paperdoll order)", ButtonItem( WARDROBE.Button ), items.armour )
check( "corner counts the pieces still to put on", WARDROBE.Button.slot.badge:GetText(), "2" )
check( "corner count in red", WARDROBE.Button.slot.badge:GetForeColor(), WARDROBE.Colors.count )
check( "no picture while equipping", WARDROBE.Button.slot.art:IsVisible(), false )
check( "window offers the same", ButtonItem( WARDROBE.Window ), items.armour )

---------------------------------------------------------------------------------------------------
section( "rotation: each click equips the next piece" )
---------------------------------------------------------------------------------------------------

check( "click 1 equips the chest", Click( WARDROBE.Button, CHEST ), items.armour )
check( "then the sword", ButtonItem( WARDROBE.Button ), items.sword )
check( "corner counts down", WARDROBE.Button.slot.badge:GetText(), "1" )
check( "click 2 equips the sword", Click( WARDROBE.Button, MAIN ), items.sword )
check( "complete", WARDROBE.IsComplete( StatusOf() ), true )
check( "corner count gone", WARDROBE.Button.slot.badge:GetText(), "" )
-- the set's picture by default (the main hand), no quickslot: an unset one drew black in game
check( "picture: the main hand", WARDROBE.Button.slot.artLayers.icon:GetBackground(), 205 )
check( "picture shown", WARDROBE.Button.slot.art:IsVisible(), true )
check( "no quickslot by default", WARDROBE.Button.slot.finishSlot:IsVisible(), false )
check( "frame takes a drop", WARDROBE.Button.slot.frame._allowDrop, true )

-- the player drops something on it: that set keeps it, on a quickslot in place of the picture
local dropOk = nil
WARDROBE.Button.slot.frame.DragDrop( nil, { DragDropInfo = {
	GetShortcut = function() return stub.NewShortcut( 6, "0x7000ABCD" ) end,
	SetSuccessful = function( _, v ) dropOk = v end,
} } )
check( "the dropped thing is not moved", dropOk, false )
check( "not loaded inside the drop", WARDROBE.Button.slot.finishSlot:IsVisible(), false )
stub.Tick( 0.2 )
stub.command:Execute( "wardrobe", "debug" )
local reported = false
for _, l in ipairs( stub.lines ) do
	if string.find( l, "complete quickslot: visible true", 1, true ) and string.find( l, "data 0x7000ABCD", 1, true ) then reported = true end
end
check( "debug reports the complete quickslot", reported, true )
check( "shown on its quickslot", WARDROBE.Button.slot.finishSlot:IsVisible(), true )
check( "picture hidden", WARDROBE.Button.slot.art:IsVisible(), false )

-- a worn item dropped on it: a quickslot cannot draw a worn item, so its icon goes over the slot
WARDROBE.Button.slot.frame.DragDrop( nil, { DragDropInfo = {
	GetShortcut = function() return stub.NewShortcut( 2, items.helm._data ) end,
	SetSuccessful = function() end,
} } )
stub.Tick( 0.2 )
check( "item kept with its icon", WARDROBE.Settings.sets[1].finish.images.icon, 201 )
check( "icon drawn over the quickslot", WARDROBE.Button.slot.art:IsVisible(), true )
check( "the item's icon", WARDROBE.Button.slot.artLayers.icon:GetBackground(), 201 )
check( "quickslot still there to click", WARDROBE.Button.slot.finishSlot:IsVisible(), true )
check( "icon above it, clicks pass through", WARDROBE.Button.slot.art:GetZOrder() > WARDROBE.Button.slot.finishSlot:GetZOrder()
	and not WARDROBE.Button.slot.art:IsMouseVisible(), true )
check( "icon survives the savefile", WARDROBE.Normalise( stub.store.character.wardrobeSettings ).sets[1].finish.images.icon, 201 )
check( "hover panel draws above the button window", ( WARDROBE.Button.panel:GetZOrder() or 0 ) > ( WARDROBE.Button.window:GetZOrder() or 0 ), true )
check( "its background layer too", WARDROBE.Button.slot.artLayers.background:GetBackground(), 9201 )
check( "drawn in AlphaBlend", WARDROBE.Button.slot.artLayers.icon._blend, Turbine.UI.BlendMode.AlphaBlend )

-- an older save without the icon: found by the linked name of the item with that instance
WARDROBE.Settings.sets[1].finish.images = nil
WARDROBE.Link( "Helm", items.helm._data )
WARDROBE.Refresh( true )
check( "icon found from the link", WARDROBE.Button.slot.artLayers.icon:GetBackground(), 201 )
check( "and shown", WARDROBE.Button.slot.art:IsVisible(), true )

-- a skill again for the checks below
WARDROBE.SetFinish( stub.NewShortcut( 6, "0x7000ABCD" ) )
stub.Tick( 0.2 )
check( "dropped shortcut kept", WARDROBE.Settings.sets[1].finish.data, "0x7000ABCD" )
check( "of its type", WARDROBE.Settings.sets[1].finish.type, 6 )
check( "and shown", WARDROBE.Button.slot.finishSlot:GetShortcut():GetData(), "0x7000ABCD" )
check( "saved", WARDROBE.Normalise( stub.store.character.wardrobeSettings ).sets[1].finish.data, "0x7000ABCD" )

-- reset in the window goes back to the main hand
WARDROBE.Window:Show()
check( "reset offered", WARDROBE.Window.finishButton:IsEnabled(), true )
WARDROBE.Window.finishButton.Click()
check( "reset", WARDROBE.Settings.sets[1].finish, nil )
check( "back to the picture", WARDROBE.Button.slot.art:IsVisible(), true )
check( "quickslot gone", WARDROBE.Button.slot.finishSlot:IsVisible(), false )
check( "reset disabled again", WARDROBE.Window.finishButton:IsEnabled(), false )
check( "nothing left to click", ButtonItem( WARDROBE.Button ), nil )
check( "complete: name green", WARDROBE.Button.nameLabel:GetForeColor(), WARDROBE.Colors.wornText )
check( "name still shown", WARDROBE.Button.nameLabel:GetText(), "Raid" )

-- the piece on the button comes off it the moment it is equipped, before the re-read
Boot( Save{ { name = "Raid", items = { Entry( CHEST, items.armour ), Entry( MAIN, items.sword ) } } },
	{ bags = { [1] = items.armour, [2] = items.sword } } )
check( "armour offered", ButtonItem( WARDROBE.Button ), items.armour )
backpack.items[1] = nil
equipment:Equip( CHEST, items.armour )
check( "hidden at once", WARDROBE.Button.slot.quickslot:IsVisible(), false )
Settle()
check( "sword after the re-read", ButtonItem( WARDROBE.Button ), items.sword )

-- the same item is not reloaded on every refresh
local before = stub.Counted( WARDROBE.Button.slot.quickslot, "SetShortcut" )
WARDROBE.Refresh( true )
WARDROBE.Refresh( true )
check( "no reload while unchanged", stub.Counted( WARDROBE.Button.slot.quickslot, "SetShortcut" ), before )

-- a drop on the button is put back
WARDROBE.Button.slot.quickslot:SetShortcut( stub.NewShortcut( 2, HELM ) )
WARDROBE.Button.slot.quickslot.ShortcutChanged()
check( "drop reverted", ButtonItem( WARDROBE.Button ), items.sword )
check( "and the dropped item linked", WARDROBE.Settings.links[ "Helm" ][1], HELM )

---------------------------------------------------------------------------------------------------
section( "paired slots and identical copies" )
---------------------------------------------------------------------------------------------------

-- rings worn the other way round still count
Boot( Save{ { name = "Rings", items = { Entry( RING1, items.ringA ), Entry( RING2, items.ringB ) } } },
	{ worn = { [RING1] = items.ringB, [RING2] = items.ringA } } )
check( "swapped rings complete", WARDROBE.IsComplete( StatusOf() ), true )

-- a second copy of ring A is a different item: wearing it does not count, the real one is offered
Boot( Save{ { name = "Rings", items = { Entry( RING1, items.ringA ) } } },
	{ worn = { [RING1] = items.ringA2 }, bags = { [4] = items.ringA } } )
check( "other copy is not worn", StatusOf().worn, 0 )
check( "the real one is offered", ButtonItem( WARDROBE.Button ), items.ringA )

-- and with the real one gone it is missing, not stood in for by the copy
backpack:Take( 4 )
Settle()
check( "copy does not stand in", WARDROBE.IsBlocked( StatusOf() ), true )

-- no data for it at all: not blocked - the live bag item goes on the game's item button
Boot( Save{ { name = "Rings", items = { Entry( RING1, items.ringA, true ), Entry( RING2, items.ringB, true ) } } },
	{ worn = { [RING1] = items.ringA }, bags = { [2] = items.ringB } } )
check( "not blocked without data", WARDROBE.IsBlocked( StatusOf() ), false )
check( "offered as the live bag item", WARDROBE.Button.slot.itemControl:GetItem(), items.ringB )
check( "on the item button", WARDROBE.Button.slot.itemControl:IsVisible(), true )
check( "not on the quickslot", WARDROBE.Button.slot.quickslot:IsVisible(), false )
check( "corner count", WARDROBE.Button.slot.badge:GetText(), "1" )
check( "equipped from it", Click( WARDROBE.Button, RING2 ), items.ringB )
check( "complete", WARDROBE.IsComplete( StatusOf() ), true )
check( "item button cleared", WARDROBE.Button.slot.itemControl:IsVisible(), false )

-- once the piece is linked (dropped on Wardrobe) it goes on the quickslot instead
Boot( Save{ { name = "Rings", items = { Entry( RING1, items.ringA, true ), Entry( RING2, items.ringB, true ) } } },
	{ worn = { [RING1] = items.ringA }, bags = { [2] = items.ringB } } )
WARDROBE.Link( "Ring B", RINGB )
WARDROBE.Refresh( false )
check( "linked piece on the quickslot", WARDROBE.Button.slot.quickslot:IsVisible(), true )
check( "item button hidden", WARDROBE.Button.slot.itemControl:IsVisible(), false )
check( "the bag copy is offered", ButtonItem( WARDROBE.Button ), items.ringB )
check( "quickslot takes a right-click too", WARDROBE.Button.slot.quickslot._rightClick, true )

---------------------------------------------------------------------------------------------------
section( "right-hand pieces, and legendaries ticked Unequip first, come off first" )
---------------------------------------------------------------------------------------------------

-- ring 2 holds a ring that is not the set's: it has to come off before ring B goes on
Boot( Save{ { name = "Rings", items = { Entry( RING1, items.ringA ), Entry( RING2, items.ringB ) } } },
	{ worn = { [RING1] = items.ringA, [RING2] = items.ringA2 }, bags = { [1] = items.ringB } } )
local step = StatusOf().takeOff
check( "take-off step", step ~= nil and step.slot, RING2 )
check( "of the foreign ring", step and step.item, items.ringA2 )
check( "button shows the OFF tag", WARDROBE.Button.slot.offTag:IsVisible(), true )
check( "no word over the item", WARDROBE.Button.slot.mark:GetText(), "" )
check( "count bottom right, clear of the tag", WARDROBE.Button.slot.badge:GetText(), "1" )
check( "header says what a click does", WARDROBE.HeadlineHint( StatusOf() ), "Click to take off Ring A." )
check( "in blue", WARDROBE.Button.slot.frame:GetBackColor(), WARDROBE.Colors.takeOff )
check( "with the ring's picture", WARDROBE.Button.slot.artLayers.icon:GetBackground(), 203 )
check( "no quickslot during the step", WARDROBE.Button.slot.quickslot:IsVisible(), false )

-- nothing happens by itself: only a click takes it off
check( "nothing taken off unasked", backpack.drops, nil )
WARDROBE.Button.slot.frame.MouseClick( nil, { Button = Turbine.UI.MouseButton.Left } )
check( "one drop", backpack.drops, 1 )
check( "ring 2 emptied", equipment.items[ RING2 ], nil )
check( "into the first free bag slot", backpack.items[2], items.ringA2 )
check( "pending until the re-read", WARDROBE.Button.slot.mark:GetText(), "..." )
WARDROBE.Button.slot.frame.MouseClick( nil, { Button = Turbine.UI.MouseButton.Left } )
check( "a second click sends nothing more", backpack.drops, 1 )
Settle()
check( "then ring B is offered", ButtonItem( WARDROBE.Button ), items.ringB )
check( "and ring B goes into the freed slot", Click( WARDROBE.Button, RING2 ), items.ringB )
check( "complete", WARDROBE.IsComplete( StatusOf() ), true )

-- a set piece in the slot is not taken off (rings worn the other way round)
Boot( Save{ { name = "Rings", items = { Entry( RING1, items.ringA ), Entry( RING2, items.ringB ), Entry( MAIN, items.sword ) } } },
	{ worn = { [RING1] = items.ringB, [RING2] = items.ringA }, bags = { [1] = items.sword } } )
check( "own pieces stay on", StatusOf().takeOff, nil )

-- a legendary is just swapped unless the player ticked Unequip first
Boot( Save{ { name = "Raid", items = { Entry( MAIN, items.sword ) } } },
	{ worn = { [MAIN] = items.axe }, bags = { [1] = items.sword } } )
check( "unticked main hand: nothing comes off", StatusOf().takeOff, nil )
check( "unticked main hand: offered at once", ButtonItem( WARDROBE.Button ), items.sword )

-- ticked, the main hand (a legendary weapon) is emptied first
Boot( Save{ { name = "Raid", items = { Ticked( Entry( MAIN, items.sword ) ) } } },
	{ worn = { [MAIN] = items.axe }, bags = { [1] = items.sword } } )
check( "ticked main hand comes off first", StatusOf().takeOff and StatusOf().takeOff.slot, MAIN )

-- both swap, only the main hand ticked: the class item is left to the game
Boot( Save{ { name = "Raid", items = { Ticked( Entry( MAIN, items.sword ) ), Entry( CLASS, items.staff ) } } },
	{ class = CHAMPION, worn = { [MAIN] = items.axe, [CLASS] = items.rod }, bags = { [1] = items.sword, [2] = items.staff } } )
check( "one ticked: main hand off", StatusOf().takeOff and StatusOf().takeOff.slot, MAIN )
WARDROBE.Button.slot.frame.MouseClick( nil, { Button = Turbine.UI.MouseButton.Left } )
Settle()
check( "one ticked: the unticked class item stays on", StatusOf().takeOff, nil )
check( "one ticked: sword offered", ButtonItem( WARDROBE.Button ), items.sword )

-- both legendaries ticked: a tracery on either can refuse the other, so both come off first.
-- Most classes wear the legendary class item in the class slot.
Boot( Save{ { name = "Raid", items = { Ticked( Entry( MAIN, items.sword ) ), Ticked( Entry( CLASS, items.staff ) ) } } },
	{ class = CHAMPION, worn = { [MAIN] = items.axe, [CLASS] = items.rod }, bags = { [1] = items.sword, [2] = items.staff } } )
check( "main hand off first", StatusOf().takeOff and StatusOf().takeOff.slot, MAIN )
WARDROBE.Button.slot.frame.MouseClick( nil, { Button = Turbine.UI.MouseButton.Left } )
Settle()
check( "then the class item, before the sword goes on", StatusOf().takeOff and StatusOf().takeOff.slot, CLASS )
check( "of the old class item", StatusOf().takeOff and StatusOf().takeOff.item, items.rod )
WARDROBE.Button.slot.frame.MouseClick( nil, { Button = Turbine.UI.MouseButton.Left } )
Settle()
check( "both emptied", equipment.items[ MAIN ] == nil and equipment.items[ CLASS ] == nil, true )
check( "then the sword", Click( WARDROBE.Button, MAIN ), items.sword )
check( "then the class item", Click( WARDROBE.Button, CLASS ), items.staff )
check( "legendaries complete", WARDROBE.IsComplete( StatusOf() ), true )

-- the legendary class item on its own comes off first too, when ticked
Boot( Save{ { name = "Raid", items = { Ticked( Entry( CLASS, items.staff ) ) } } },
	{ class = CHAMPION, worn = { [CLASS] = items.rod }, bags = { [1] = items.staff } } )
check( "class item off first", StatusOf().takeOff and StatusOf().takeOff.slot, CLASS )

-- outside the hunter, the ranged slot holds no legendary: a bow there is just replaced, even with
-- a tick left on it
Boot( Save{ { name = "Raid", items = { Ticked( Entry( MAIN, items.sword ) ), Ticked( Entry( RANGED, items.staff ) ) } } },
	{ class = CHAMPION, worn = { [MAIN] = items.axe, [RANGED] = items.rod }, bags = { [1] = items.sword, [2] = items.staff } } )
check( "main hand off", StatusOf().takeOff and StatusOf().takeOff.slot, MAIN )
WARDROBE.Button.slot.frame.MouseClick( nil, { Button = Turbine.UI.MouseButton.Left } )
Settle()
check( "champion's bow stays on until replaced", StatusOf().takeOff, nil )
check( "sword offered", ButtonItem( WARDROBE.Button ), items.sword )

-- a hunter's second legendary is the bow in the ranged slot
Boot( Save{ { name = "Raid", items = { Ticked( Entry( MAIN, items.sword ) ), Ticked( Entry( RANGED, items.staff ) ), Ticked( Entry( CLASS, items.helm ) ) } } },
	{ class = HUNTER, worn = { [MAIN] = items.axe, [RANGED] = items.rod, [CLASS] = items.armour },
	  bags = { [1] = items.sword, [2] = items.staff, [3] = items.helm } } )
check( "hunter: main hand off", StatusOf().takeOff and StatusOf().takeOff.slot, MAIN )
WARDROBE.Button.slot.frame.MouseClick( nil, { Button = Turbine.UI.MouseButton.Left } )
Settle()
check( "hunter: then the bow", StatusOf().takeOff and StatusOf().takeOff.slot, RANGED )
WARDROBE.Button.slot.frame.MouseClick( nil, { Button = Turbine.UI.MouseButton.Left } )
Settle()
check( "hunter: class slot is not a legendary", StatusOf().takeOff, nil )
check( "hunter: sword offered", ButtonItem( WARDROBE.Button ), items.sword )

-- only one legendary in the set: the other slot is left alone
Boot( Save{ { name = "Raid", items = { Ticked( Entry( MAIN, items.sword ) ) } } },
	{ class = CHAMPION, worn = { [CLASS] = items.rod }, bags = { [1] = items.sword } } )
check( "class item outside the set stays on", StatusOf().takeOff, nil )

-- the set's class item already worn: nothing more comes off
Boot( Save{ { name = "Raid", items = { Ticked( Entry( MAIN, items.sword ) ), Ticked( Entry( CLASS, items.staff ) ) } } },
	{ class = CHAMPION, worn = { [CLASS] = items.staff }, bags = { [1] = items.sword } } )
check( "own class item stays on", StatusOf().takeOff, nil )


-- old and new legendaries with the same name. Live items carry no data, so by name alone the
-- old worn pair counts as the set's and nothing is swapped - the set's pieces are flagged instead
Boot( Save{ { name = "Tank", items = { Entry( MAIN, items.bonkM, true ), Entry( CLASS, items.bonkC, true ) } } },
	{ class = CHAMPION, fromItem = false, bagsOnly = true,
	  worn = { [MAIN] = items.oldBonkM, [CLASS] = items.oldBonkC }, bags = { [1] = items.bonkM, [2] = items.bonkC } } )
check( "unlinked: both flagged", StatusOf().needsLink, 2 )
WARDROBE.Window:Show()
local mainCell
for c = 1, #WARDROBE.Window.cells do
	if WARDROBE.Window.cells[c].slot == MAIN then mainCell = WARDROBE.Window.cells[c] end
end
check( "unlinked: flagged in the window", mainCell.marker:IsVisible(), true )

-- once each new piece is dragged onto its slot, its data tells the copies apart
Boot( Save{ { name = "Tank", items = { Ticked( Entry( MAIN, items.bonkM ) ), Ticked( Entry( CLASS, items.bonkC ) ) } } },
	{ class = CHAMPION, fromItem = false, bagsOnly = true,
	  worn = { [MAIN] = items.oldBonkM, [CLASS] = items.oldBonkC }, bags = { [1] = items.bonkM, [2] = items.bonkC } } )
check( "linked: new main hand is in the bags", StatusOf().bySlot[ MAIN ].state, "inBags" )
check( "linked: new class item is in the bags", StatusOf().bySlot[ CLASS ].state, "inBags" )
check( "linked: not flagged", StatusOf().needsLink, 0 )
check( "linked: old main hand off first", StatusOf().takeOff and StatusOf().takeOff.item, items.oldBonkM )
WARDROBE.Button.slot.frame.MouseClick( nil, { Button = Turbine.UI.MouseButton.Left } )
Settle()
check( "linked: then the old class item", StatusOf().takeOff and StatusOf().takeOff.item, items.oldBonkC )
WARDROBE.Button.slot.frame.MouseClick( nil, { Button = Turbine.UI.MouseButton.Left } )
Settle()
check( "linked: both old ones in the bags", equipment.items[ MAIN ] == nil and equipment.items[ CLASS ] == nil, true )
check( "linked: the new main hand goes on", Click( WARDROBE.Button, MAIN ), items.bonkM )
check( "linked: main hand worn", StatusOf().bySlot[ MAIN ].state, "worn" )
check( "linked: the new class item goes on", Click( WARDROBE.Button, CLASS ), items.bonkC )
check( "linked: complete", WARDROBE.IsComplete( StatusOf() ), true )

-- with the new pair on and the old pair in the bags, the set stays complete
Boot( Save{ { name = "Tank", items = { Entry( MAIN, items.bonkM ), Entry( CLASS, items.bonkC ) } } },
	{ class = CHAMPION, fromItem = false, bagsOnly = true,
	  worn = { [MAIN] = items.bonkM, [CLASS] = items.bonkC }, bags = { [1] = items.oldBonkM, [2] = items.oldBonkC } } )
check( "linked: worn pair is complete", WARDROBE.IsComplete( StatusOf() ), true )
check( "a linked piece only uses its own copy", #StatusOf().bySlot[ MAIN ].entry.data > 0
	and #WARDROBE.DataFor( StatusOf().bySlot[ MAIN ].entry ), 1 )

-- Update from worn gear keeps the link of a piece whose copy is still worn
WARDROBE.Window:Show()
WARDROBE.Window.updateButton.Click()
WARDROBE.Window.updateButton.Click()
check( "update keeps the worn copy's link", select( 2, WARDROBE.FindEntry( WARDROBE.Settings.sets[1], MAIN ) ).data, items.bonkM._data )
check( "and the set stays complete", WARDROBE.IsComplete( StatusOf() ), true )

-- ... but not when the linked copy is in the bags: then the worn one is another copy
Boot( Save{ { name = "Tank", items = { Entry( MAIN, items.bonkM ), Entry( CLASS, items.bonkC ) } } },
	{ class = CHAMPION, fromItem = false, bagsOnly = true,
	  worn = { [MAIN] = items.oldBonkM, [CLASS] = items.oldBonkC }, bags = { [1] = items.bonkM, [2] = items.bonkC } } )
WARDROBE.Window:Show()
WARDROBE.Window.updateButton.Click()
WARDROBE.Window.updateButton.Click()
check( "update drops a link whose copy is in the bags", select( 2, WARDROBE.FindEntry( WARDROBE.Settings.sets[1], MAIN ) ).data, "" )

-- New from worn gear takes the only link of the name whose copy is not in the bags
Boot( Save( {}, { links = { Bonk = { items.oldBonkM._data, items.bonkM._data } } } ),
	{ class = CHAMPION, fromItem = false, bagsOnly = true,
	  worn = { [MAIN] = items.bonkM }, bags = { [1] = items.oldBonkM } } )
WARDROBE.Window:Show()
WARDROBE.Window.newButton.Click()
check( "new set: worn legendary gets its link", select( 2, WARDROBE.FindEntry( WARDROBE.Settings.sets[1], MAIN ) ).data, items.bonkM._data )
check( "new set: main hand worn", StatusOf().bySlot[ MAIN ].state, "worn" )

-- a drop on the equip button ties the copy to the set's piece of that name
Boot( Save{ { name = "Tank", items = { Entry( MAIN, items.bonkM, true ) } } },
	{ class = CHAMPION, fromItem = false, bagsOnly = true,
	  worn = { [MAIN] = items.oldBonkM }, bags = { [1] = items.bonkM } } )
check( "unlinked: old worn copy passes for the piece", StatusOf().bySlot[ MAIN ].state, "worn" )
WARDROBE.Button.slot.quickslot:SetShortcut( stub.NewShortcut( 2, items.bonkM._data ) )
WARDROBE.Button.slot.quickslot.ShortcutChanged()
check( "button drop links the piece", WARDROBE.Settings.sets[1].items[1].data, items.bonkM._data )
Settle()
check( "now the new copy is found in the bags", StatusOf().bySlot[ MAIN ].state, "inBags" )

-- as seen in game: link data resolves a worn item too. The new belt was dragged from the character
-- panel, the old one is in the bags; the set must count the worn one, not take the old for its own.
Boot( Save{ { name = "Tank", items = { Entry( CLASS, items.belt ) } } },
	{ class = CHAMPION, fromItem = false, worn = { [CLASS] = items.belt }, bags = { [1] = items.oldBelt } } )
check( "worn linked belt: worn", StatusOf().bySlot[ CLASS ].state, "worn" )
check( "worn linked belt: complete", WARDROBE.IsComplete( StatusOf() ), true )

-- ... also when the game hands out a fresh object: the details tell the copies apart
Boot( Save{ { name = "Tank", items = { Entry( CLASS, items.belt ) } } },
	{ class = CHAMPION, fromItem = false, clone = true, worn = { [CLASS] = items.belt }, bags = { [1] = items.oldBelt } } )
check( "fresh object: worn", StatusOf().bySlot[ CLASS ].state, "worn" )
check( "fresh object: complete", WARDROBE.IsComplete( StatusOf() ), true )

-- and the other way round: the old belt worn, the new one in the bags, so the new one goes on
Boot( Save{ { name = "Tank", items = { Ticked( Entry( CLASS, items.belt ) ) } } },
	{ class = CHAMPION, fromItem = false, clone = true, worn = { [CLASS] = items.oldBelt }, bags = { [1] = items.belt } } )
check( "old belt worn: new one in the bags", StatusOf().bySlot[ CLASS ].state, "inBags" )
check( "old belt worn: it comes off first", StatusOf().takeOff and StatusOf().takeOff.item, items.oldBelt )


-- the left ring is not in the list: the game puts a new ring there anyway
Boot( Save{ { name = "Ring", items = { Entry( RING1, items.ringA ) } } },
	{ worn = { [RING1] = items.ringB }, bags = { [1] = items.ringA } } )
check( "ring 1 is just replaced", StatusOf().takeOff, nil )
check( "offered at once", ButtonItem( WARDROBE.Button ), items.ringA )

-- full bags: the take-off says so and does nothing
Boot( Save{ { name = "Raid", items = { Ticked( Entry( MAIN, items.sword ) ) } } },
	{ worn = { [MAIN] = items.axe }, bags = { [1] = items.sword } } )
for i = 2, 30 do backpack.items[i] = items.helm end
WARDROBE.Button.slot.frame.MouseClick( nil, { Button = Turbine.UI.MouseButton.Left } )
check( "nothing dropped into full bags", backpack.drops, nil )
check( "told why", string.find( stub.lines[ #stub.lines ], "bags are full", 1, true ) ~= nil, true )

---------------------------------------------------------------------------------------------------
section( "pieces that share a name need their own copy dragged on" )
---------------------------------------------------------------------------------------------------

-- captured without data, so only names tell them apart: each needs its own copy dragged on
Boot( Save{ { name = "Ears", items = { Entry( 13, items.ear, true ), Entry( 14, items.ear2, true ), Entry( HEAD, items.helm, true ) } } },
	{ bags = { [3] = items.ear, [4] = items.ear2, [5] = items.helm } } )
check( "both flagged", StatusOf().needsLink, 2 )
check( "not blocked", WARDROBE.IsBlocked( StatusOf() ), false )

-- still offered as before (left column first), only with an orange warning frame
check( "earring offered anyway", ButtonItem( WARDROBE.Button ), items.ear )
check( "warning frame", WARDROBE.Button.slot.frame:GetBackColor(), WARDROBE.Colors.link )
check( "corner counts all three", WARDROBE.Button.slot.badge:GetText(), "3" )
check( "summary as usual", WARDROBE.Summary( StatusOf() ), "3 to equip" )
Click( WARDROBE.Button, 13 )
check( "second earring offered", ButtonItem( WARDROBE.Button ), items.ear2 )
Click( WARDROBE.Button, 14 )
check( "then the helm, no warning", ButtonItem( WARDROBE.Button ), items.helm )
check( "yellow frame", WARDROBE.Button.slot.frame:GetBackColor(), WARDROBE.Colors.inBags )

-- back to the start for the window part
Boot( Save{ { name = "Ears", items = { Entry( 13, items.ear, true ), Entry( 14, items.ear2, true ), Entry( HEAD, items.helm, true ) } } },
	{ bags = { [3] = items.ear, [4] = items.ear2 }, worn = { [HEAD] = items.helm } } )

WARDROBE.Window:Show()
local function EarCell( slot )
	for c = 1, #WARDROBE.Window.cells do
		if WARDROBE.Window.cells[c].slot == slot then return WARDROBE.Window.cells[c] end
	end
end
local function DropOn( slot, item )
	EarCell( slot ).box.DragDrop( nil, { DragDropInfo = {
		GetShortcut = function() return stub.NewShortcut( 2, item._data ) end,
		SetSuccessful = function() end,
	} } )
end
check( "orange corner on earring 1", EarCell( 13 ).marker:IsVisible(), true )
check( "and earring 2", EarCell( 14 ).marker:IsVisible(), true )
check( "not on the helm", EarCell( HEAD ).marker:IsVisible(), false )

-- the hover panel warns too, naming the slots, and marks the set's row
WARDROBE.Button:OpenPanel()
check( "panel warning shown", WARDROBE.Button.warning:IsVisible(), true )
check( "short", WARDROBE.Button.warning:GetText(), "! 2 duplicates not linked" )
check( "below the set rows", select( 2, WARDROBE.Button.warning:GetPosition() ) > select( 2, WARDROBE.Button.rows[1].row:GetPosition() ), true )
check( "row marked", string.sub( WARDROBE.Button.rows[1].count:GetText(), 1, 2 ), "! " )
WARDROBE.Button:ClosePanel()

-- one dragged on is not enough while the other still has no copy of its own... but it is its own
DropOn( 13, items.ear )
check( "earring 1 told apart now", EarCell( 13 ).marker:IsVisible(), false )
check( "earring 2 still needs it", EarCell( 14 ).marker:IsVisible(), true )
check( "earring 1 offered on the quickslot", ButtonItem( WARDROBE.Button ), items.ear )

DropOn( 14, items.ear2 )
check( "no corners left", EarCell( 14 ).marker:IsVisible(), false )
WARDROBE.Button:OpenPanel()
check( "panel warning gone once both are linked", WARDROBE.Button.warning:IsVisible(), false )
WARDROBE.Button:ClosePanel()

-- each slot now picks its own copy, even with the bags lagging behind
equipment:Equip( 13, items.ear )
Settle()
check( "the second copy is offered", ButtonItem( WARDROBE.Button ), items.ear2 )
backpack.items[4] = nil
equipment:Equip( 14, items.ear2 )
Settle()
check( "complete", WARDROBE.IsComplete( StatusOf() ), true )
backpack.items[3] = nil
stub.Tick( 4 )
check( "hold released", next( WARDROBE.Consumed ), nil )
check( "still complete after the re-read", WARDROBE.IsComplete( StatusOf() ), true )

-- the same copy dropped on both slots does not tell them apart
Boot( Save{ { name = "Ears", items = { Entry( 13, items.ear ), { slot = 14, name = "Earring", data = items.ear._data } } } } )
check( "same data on both: still needs a drag", WARDROBE.NeedsLink( WARDROBE.Settings.sets[1], WARDROBE.Settings.sets[1].items[2] ), true )

-- a different item landing in the consumed slot (the earring that was taken off) is not hidden
Boot( Save{ { name = "Ears", items = { Entry( 13, items.ear, true ) } } },
	{ worn = { [13] = items.helm }, bags = { [3] = items.ear } } )
equipment:Equip( 13, items.ear )
backpack.items[3] = items.helm
Settle()
local helmSeen = false
for _, candidate in ipairs( WARDROBE.State.snapshot.pool ) do
	if candidate.item == items.helm and candidate.where == "bags" then helmSeen = true end
end
check( "other item in the slot still read", helmSeen, true )

-- equipping into a slot that holds the other copy of a pair swaps them: the copy taken off lands in
-- the consumed bag slot. It has the same name, but it is no stale read - it must not count missing
Boot( Save{ { name = "Ears", items = { Entry( 13, items.ear ), Entry( 14, items.ear2 ) } } },
	{ fromItem = false, worn = { [13] = items.ear2 }, bags = { [3] = items.ear } } )
check( "swap: nothing missing before", StatusOf().missing, 0 )
WARDROBE.Consume( 3, "Earring" )
equipment:Equip( 13, items.ear )
backpack.items[3] = items.ear2
Settle()
check( "swap: the copy taken off still counts", StatusOf().missing, 0 )
check( "swap: not shown as missing on the button", WARDROBE.Button.slot.status.missing, 0 )

-- a stale read of the same pair (the bags still list the copy just put on) is still hidden
Boot( Save{ { name = "Ears", items = { Entry( 13, items.ear ), Entry( 14, items.ear2 ) } } },
	{ fromItem = false, bags = { [3] = items.ear, [4] = items.ear2 } } )
WARDROBE.Consume( 3, "Earring" )
equipment:Equip( 13, items.ear )
Settle()
local earInBags = 0
for _, candidate in ipairs( WARDROBE.State.snapshot.pool ) do
	if candidate.name == "Earring" and candidate.where == "bags" then earInBags = earInBags + 1 end
end
check( "stale: the copy just put on is not read from the bags", earInBags, 1 )

---------------------------------------------------------------------------------------------------
section( "several linked copies are tried in turn" )
---------------------------------------------------------------------------------------------------

-- the entry was captured without data; both copies of Ring A were linked, the newest first
Boot( Save( { { name = "Ring", items = { Entry( RING1, items.ringA, true ) } } },
	{ links = { [ "Ring A" ] = { RINGA2, RINGA } } } ), { bags = { [5] = items.ringA } } )
check( "newest link loaded first", ButtonItem( WARDROBE.Button ), items.ringA2 )

-- clicking it put nothing on (that copy is gone): after a moment the other copy is loaded
WARDROBE.Button.slot.quickslot.MouseClick()
stub.Tick( 1 )
check( "still the first copy", ButtonItem( WARDROBE.Button ), items.ringA2 )
stub.Tick( 1 )
check( "then the other copy", ButtonItem( WARDROBE.Button ), items.ringA )

-- a click that did equip does not move on to the next copy
Boot( Save( { { name = "Raid", items = { Entry( CHEST, items.armour ), Entry( MAIN, items.sword ) } } } ),
	{ bags = { [1] = items.armour, [2] = items.sword } } )
WARDROBE.Button.slot.quickslot.MouseClick()
check( "click equips", Click( WARDROBE.Button, CHEST ), items.armour )
stub.Tick( 2 )
check( "sword's first copy, untouched", WARDROBE.Button.slot.attempt, 0 )

---------------------------------------------------------------------------------------------------
section( "reordering sets by dragging, and the list" )
---------------------------------------------------------------------------------------------------

Boot( Save{ { name = "A", items = { Entry( HEAD, items.helm ) } }, { name = "B", items = { Entry( HEAD, items.helm ) } },
	{ name = "C", items = { Entry( HEAD, items.helm ) } } } )
WARDROBE.Window:Show()
local win = WARDROBE.Window
check( "highlight is solid", WARDROBE.Colors.selected.A, 1 )
check( "window is fixed at 820 x 640", select( 1, win.window:GetSize() ) == 820 and select( 2, win.window:GetSize() ) == 640, true )

local function Names()
	local out = {}
	for i, set in ipairs( WARDROBE.Settings.sets ) do out[i] = set.name end
	return table.concat( out )
end

-- a press on the row showing set index, at screen y; then moves and a release
local pressed = nil
local function Press( index, y )
	pressed = win.rows[ index ].control
	stub.mouseX, stub.mouseY = 100, y
	pressed.MouseDown( nil, { Button = Turbine.UI.MouseButton.Left } )
end
local function MoveTo( y ) stub.mouseY = y; pressed.MouseMove() end
local function Release() pressed.MouseUp( nil, { Button = Turbine.UI.MouseButton.Left } ) end

-- a press that does not move is a click: it selects
Press( 2, 300 ); Release()
check( "click selects", WARDROBE.Settings.selected, 2 )
check( "click moves nothing", Names(), "ABC" )
Press( 3, 300 ); MoveTo( 302 ); Release()
check( "a twitch is still a click", WARDROBE.Settings.selected, 3 )
check( "selected row lit", win.rows[3].control:GetBackColor(), WARDROBE.Colors.selected )
check( "other rows have no back colour", win.rows[1].control:GetBackColor(), nil )

-- drag A down one row: drawn faded, a line below the target row
WARDROBE.Select( 1 )
Press( 1, 300 ); MoveTo( 345 )
check( "dragging", win.drag ~= nil and win.drag.to, 2 )
check( "dragged row faded", win.rows[1].control:GetOpacity(), 0.45 )
local line = nil
for _, child in ipairs( win.window:GetChildren() ) do
	if child:GetBackColor() == WARDROBE.Colors.dropLine then line = child end
end
check( "drop line shown", line ~= nil and line:IsVisible(), true )
check( "below the target row", line and line:GetTop(), 70 + 2 * 40 - 1 )
check( "nothing moved before the release", Names(), "ABC" )
Release()
check( "moved down", Names(), "BAC" )
check( "the moved set stays selected", WARDROBE.Settings.selected, 2 )
check( "line gone", line:IsVisible(), false )
check( "row drawn solid again", win.rows[2].control:GetOpacity(), 1 )
check( "list redrawn", win.rows[2].name:GetText(), "A" )

-- drag C up two rows: the line goes above the target row
Press( 3, 300 ); MoveTo( 222 )
check( "target rounds to the nearest row", win.drag.to, 1 )
check( "above the target row", line:GetTop(), 70 - 1 )
Release()
check( "moved up", Names(), "CBA" )
check( "selection follows its set, not the place", WARDROBE.Settings.sets[ WARDROBE.Settings.selected ].name, "A" )

-- past the ends: clamped to the list
Press( 1, 300 ); MoveTo( 900 )
check( "clamped to the last", win.drag.to, 3 )
Release()
check( "to the bottom", Names(), "BAC" )
Press( 3, 300 ); MoveTo( -500 ); Release()
check( "to the top", Names(), "CBA" )

-- dropped back where it started: nothing changes
Press( 2, 300 ); MoveTo( 330 ); MoveTo( 305 ); Release()
check( "back to the start: no move", Names(), "CBA" )

-- a bag event mid-drag redraws the list; the row holding the mouse stays and so does the drag
local holding = win.rows[1].control
Press( 1, 300 ); MoveTo( 345 )
WARDROBE.Refresh( true )
check( "same row control after a refresh", win.rows[1].control, holding )
check( "still faded", holding:GetOpacity(), 0.45 )
check( "still has its handlers", holding.MouseUp ~= nil, true )
Release()
check( "the drag still lands", Names(), "BCA" )
check( "order saved", WARDROBE.Normalise( stub.store.character.wardrobeSettings ).sets[1].name, "B" )
check( "MoveSet is gone", WARDROBE.MoveSet, nil )

-- more sets than fit: the list scrolls instead of running into the buttons
local many = {}
for i = 1, 12 do many[i] = { name = "S" .. i, items = { Entry( HEAD, items.helm ) } } end
Boot( Save( many ) )
WARDROBE.Window:Show()
win = WARDROBE.Window
check( "scroll bar shown", win.scrollBar:IsVisible(), true )
check( "ten rows drawn", win.rows[10] ~= nil and win.rows[11] == nil, true )
local lowest = 0
for _, view in pairs( win.rows ) do lowest = math.max( lowest, view.control:GetTop() + 40 ) end
check( "rows end above New from worn gear", lowest <= win.newButton:GetTop(), true )
win.scrollBar:SetValue( 2 )
win.scrollBar.ValueChanged()
check( "scrolled", win.rows[1] == nil and win.rows[12] ~= nil, true )
check( "row 3 at the top", win.rows[3].control:GetTop(), 70 )
WARDROBE.Refresh( true )
check( "a redraw keeps the scroll", win.rows[12] ~= nil, true )
WARDROBE.Select( 2 )
check( "a pick scrolls it into view", win.rows[2] ~= nil, true )
check( "only as far as needed", win.rows[1] == nil, true )
win.scrollBar:SetValue( 0 )
win.scrollBar.ValueChanged()
-- dragging the first row far down lands at the end, past the rows on screen
Press( 1, 300 ); MoveTo( 300 + 11 * 40 ); Release()
check( "dragged past the visible rows", WARDROBE.Settings.sets[12].name, "S1" )
WARDROBE.Window.window:SetVisible( false )

---------------------------------------------------------------------------------------------------
section( "editing a set by hand" )
---------------------------------------------------------------------------------------------------

Boot( Save{ { name = "Raid", items = { Entry( HEAD, items.helm ) } } }, { worn = { [HEAD] = items.helm } } )
WARDROBE.Window:Show()

local function Cell( slot )
	for c = 1, #WARDROBE.Window.cells do
		if WARDROBE.Window.cells[c].slot == slot then return WARDROBE.Window.cells[c] end
	end
end

local successful = nil
local function DropArgs( data )
	return { DragDropInfo = {
		GetShortcut = function() return stub.NewShortcut( 2, data ) end,
		SetSuccessful = function( _, value ) successful = value end,
	} }
end

Cell( MAIN ).box.DragDrop( nil, DropArgs( SWORD ) )
set = WARDROBE.Settings.sets[1]
check( "sword added", select( 2, WARDROBE.FindEntry( set, MAIN ) ).name, "Sword" )
check( "drop left the item where it was", successful, false )
check( "drop links it", WARDROBE.Settings.links[ "Sword" ][1], SWORD )
check( "now blocked (sword not carried)", WARDROBE.IsBlocked( StatusOf() ), true )
check( "cell red", Cell( MAIN ).frame:GetBackColor(), WARDROBE.Colors.missing )
check( "missing item drawn from its icon id", Cell( MAIN ).icon:GetBackground(), 205 )
check( "with its stored background", Cell( MAIN ).art.background:GetBackground(), 9205 )
check( "background kept on the entry", select( 2, WARDROBE.FindEntry( set, MAIN ) ).background, 9205 )
check( "background survives the savefile",
	WARDROBE.Normalise( WARDROBE.ConvertToEuro and WARDROBE.ConvertToEuro( WARDROBE.Settings ) or WARDROBE.Settings ).sets[1].items[ select( 1, WARDROBE.FindEntry( set, MAIN ) ) ].background, 9205 )
check( "worn item drawn by the game", Cell( HEAD ).itemControl:GetItem(), items.helm )
check( "and shown", Cell( HEAD ).itemControl:IsVisible(), true )
check( "head cell green", Cell( HEAD ).frame:GetBackColor(), WARDROBE.Colors.worn )
check( "empty cell grey", Cell( CHEST ).frame:GetBackColor(), WARDROBE.Colors.none )
check( "saved", #WARDROBE.Normalise( stub.store.character.wardrobeSettings ).sets[1].items, 2 )

-- laid out like the character window: earrings top left, head top right, main hand bottom row
local ex, ey = Cell( 13 ).box:GetPosition()
local hx, hy = Cell( HEAD ).box:GetPosition()
local mx, my = Cell( MAIN ).box:GetPosition()
local px_, py_ = Cell( 15 ).box:GetPosition()
check( "earring 1 and head share the top row", ey, hy )
check( "jewellery left of armour", ex < hx, true )
check( "pocket at the bottom of the left column", py_ > ey, true )
check( "weapons below both columns", my > py_, true )

-- the centre panel: the hovered slot, else what the set needs
local function InfoSays( text )
	local info = WARDROBE.Window.info
	if info.title:IsVisible() and string.find( info.title:GetText(), text, 1, true ) then return true end
	for _, block in ipairs( info.blocks ) do
		for _, label in ipairs{ block.head, block.body } do
			if label:IsVisible() and string.find( label:GetText(), text, 1, true ) then return true end
		end
	end
	return false
end

check( "blocked: fetch first", WARDROBE.Window.info.title:GetText(), "Fetch first" )
check( "in red", WARDROBE.Window.info.title:GetForeColor(), WARDROBE.Colors.missingText )
check( "names the slot", InfoSays( "Main hand" ), true )
check( "and where it is", InfoSays( "Not found" ), true )
check( "footer", WARDROBE.Window.info.footOne:GetText(), "Drag an item onto a slot to put it in the set." )
Cell( MAIN ).box.MouseEnter()
check( "hover: slot", WARDROBE.Window.info.title:GetText(), "Main hand" )
check( "hover: item", InfoSays( "Sword" ), true )
check( "hover: where it is", InfoSays( "Not worn and not in your bags" ), true )
check( "hover: what to do", InfoSays( "Fetch it into your bags" ), true )
Cell( MAIN ).box.MouseLeave()
check( "leave: the set again", WARDROBE.Window.info.title:GetText(), "Fetch first" )
Cell( CHEST ).box.MouseEnter()
check( "hover: empty slot", InfoSays( "Not part of this set." ), true )
Cell( CHEST ).box.MouseLeave()

-- beside each cell: the slot label, coloured by state, and the item name
check( "missing label", Cell( MAIN ).label:GetText(), "Main hand \194\183 missing" )
check( "in red", Cell( MAIN ).label:GetForeColor(), WARDROBE.Colors.missingText )
check( "item name beside it", Cell( MAIN ).name:GetText(), "Sword" )
check( "worn label plain", Cell( HEAD ).label:GetText(), "Head" )
check( "empty slot: no name", Cell( CHEST ).name:GetText(), "" )
check( "missing art faded", Cell( MAIN ).icon:GetOpacity() < 1, true )
check( "header: name", WARDROBE.Window.header.name:GetText(), "Raid" )
check( "header: headline", WARDROBE.Window.header.headline:GetText(), "1 missing" )
check( "header: what to do", WARDROBE.Window.header.hint:GetText(), "Fetch them into your bags first." )
check( "header: counts", WARDROBE.Window.legend[3].label:GetText(), "1 missing" )
check( "no bridle slot", Cell( 21 ), nil )
check( "twenty slots", #WARDROBE.Window.cells, 20 )

-- replacing the item in a slot
Cell( HEAD ).box.DragDrop( nil, DropArgs( ARMOUR ) )
check( "head replaced", select( 2, WARDROBE.FindEntry( set, HEAD ) ).name, "Armour" )
check( "still two items", #set.items, 2 )

-- the same item dropped on another slot moves there
Cell( CHEST ).box.DragDrop( nil, DropArgs( ARMOUR ) )
check( "moved off the head", WARDROBE.FindEntry( set, HEAD ), nil )
check( "onto the chest", select( 2, WARDROBE.FindEntry( set, CHEST ) ).name, "Armour" )

-- right-click clears a slot
Cell( MAIN ).box.MouseClick( nil, { Button = Turbine.UI.MouseButton.Right } )
check( "sword cleared", WARDROBE.FindEntry( set, MAIN ), nil )
Cell( CHEST ).box.MouseClick( nil, { Button = Turbine.UI.MouseButton.Left } )
check( "left-click clears nothing", WARDROBE.FindEntry( set, CHEST ) ~= nil, true )

-- a skill is refused
Cell( HEAD ).box.DragDrop( nil, { DragDropInfo = { GetShortcut = function() return stub.NewShortcut( 6, "0x1" ) end } } )
check( "skill refused", WARDROBE.FindEntry( set, HEAD ), nil )

-- rename
WARDROBE.Window.nameBox:SetText( "Healing" )
WARDROBE.Window.nameBox.TextChanged()
check( "renamed", set.name, "Healing" )


-- the Unequip first checkbox: under each legendary piece on the Gear tab
Boot( Save{ { name = "Raid", items = { Entry( MAIN, items.sword ), Entry( RANGED, items.rod ), Ticked( Entry( CLASS, items.staff ) ) } } },
	{ class = CHAMPION, worn = { [MAIN] = items.axe }, bags = { [1] = items.sword, [2] = items.rod, [3] = items.staff } } )
WARDROBE.Window:Show()
check( "box under the main hand", Cell( MAIN ).takeOffBox:IsVisible(), true )
check( "box under the class item", Cell( CLASS ).takeOffBox:IsVisible(), true )
check( "no box on a champion's ranged slot", Cell( RANGED ).takeOffBox:IsVisible(), false )
check( "no box on an empty legendary slot... (off hand is not one)", Cell( 17 ).takeOffBox:IsVisible(), false )
check( "unticked by default", Cell( MAIN ).takeOffBox:IsChecked() == true, false )
check( "a saved tick shows", Cell( CLASS ).takeOffBox:IsChecked(), true )
check( "the hover suggests it", ( function()
	Cell( MAIN ).box.MouseEnter()
	local said = InfoSays( "Tick Unequip first" )
	Cell( MAIN ).box.MouseLeave()
	return said end )(), true )
check( "unticked: the sword is offered", ButtonItem( WARDROBE.Button ), items.sword )
Cell( MAIN ).takeOffBox:SetChecked( true )
Cell( MAIN ).takeOffBox.CheckedChanged()
Settle()
check( "ticking sets the piece's flag", select( 2, WARDROBE.FindEntry( WARDROBE.Settings.sets[1], MAIN ) ).takeOffFirst, true )
check( "and the axe comes off first now", StatusOf().takeOff and StatusOf().takeOff.slot, MAIN )
check( "the tick is saved", WARDROBE.Normalise( stub.store.character.wardrobeSettings ).sets[1].items[1].takeOffFirst, true )
WARDROBE.Window:SelectTab( "storage" )
check( "not on the Storage tab", Cell( MAIN ).takeOffBox:IsVisible(), false )
WARDROBE.Window:SelectTab( "manage" )
check( "not on the Manage tab", Cell( MAIN ).takeOffBox:IsVisible(), false )
WARDROBE.Window:SelectTab( "gear" )
-- a dropped replacement keeps the slot's tick
Cell( MAIN ).box.DragDrop( nil, DropArgs( items.axe._data ) )
Settle()
check( "a new piece keeps the tick", select( 2, WARDROBE.FindEntry( WARDROBE.Settings.sets[1], MAIN ) ).takeOffFirst, true )
Cell( MAIN ).takeOffBox:SetChecked( false )
Cell( MAIN ).takeOffBox.CheckedChanged()
check( "unticking clears it", select( 2, WARDROBE.FindEntry( WARDROBE.Settings.sets[1], MAIN ) ).takeOffFirst, nil )

---------------------------------------------------------------------------------------------------
section( "update and delete need a second click" )
---------------------------------------------------------------------------------------------------

Boot( Save{ { name = "A", items = { Entry( HEAD, items.helm ) } }, { name = "B", items = {} } },
	{ worn = { [CHEST] = items.armour } } )
WARDROBE.Window:Show()

WARDROBE.Window.updateButton.Click()
check( "update armed, not done", WARDROBE.Settings.sets[1].items[1].name, "Helm" )
WARDROBE.Window.updateButton.Click()
check( "update overwrote", WARDROBE.Settings.sets[1].items[1].name, "Armour" )

WARDROBE.Window.deleteButton.Click()
check( "delete armed, not done", #WARDROBE.Settings.sets, 2 )
stub.Tick( 4 )
check( "disarmed after a while", WARDROBE.Window.deleteButton:GetText(), "Delete set" )
WARDROBE.Window.deleteButton.Click()
WARDROBE.Window.deleteButton.Click()
check( "deleted", #WARDROBE.Settings.sets, 1 )
check( "the other one is left", WARDROBE.Settings.sets[1].name, "B" )

---------------------------------------------------------------------------------------------------
section( "tabs, first start, the header and the checkbox" )
---------------------------------------------------------------------------------------------------

-- first start: no sets, only the first-set message and button
Boot( nil, { worn = { [HEAD] = items.helm } } )
WARDROBE.Window:Show()
win = WARDROBE.Window
check( "no tabs without a set", win.tabs.gear:GetParent():IsVisible(), false )
check( "no Store without a set", win.storeButton:IsVisible(), false )
check( "first-set button shown", win.firstSetButton:IsVisible(), true )
check( "no equip button", win.slot.frame:IsVisible(), false )
check( "no slots", win.cells[1].box:IsVisible(), false )
win.firstSetButton.Click()
check( "it makes a set", #WARDROBE.Settings.sets, 1 )
check( "then the tabs", win.tabs.gear:GetParent():IsVisible(), true )
check( "first-set button gone", win.firstSetButton:IsVisible(), false )
check( "Store shown", win.storeButton:IsVisible(), true )
check( "New from worn gear back in place", win.newButton:GetTop(), 481 )
check( "opens on Gear", win.tab, "gear" )
check( "Gear tab lit", win.tabs.gear:GetBackColor(), WARDROBE.Colors.tabOn )

-- Manage: the name box and the buttons; the grid goes
win.tabs.manage.MouseClick()
check( "Manage shown", win.tab, "manage" )
check( "name box shown", win.nameBox:IsVisible(), true )
check( "slots hidden", win.cells[1].box:IsVisible(), false )
check( "header stays", win.slot.frame:IsVisible(), true )
check( "Reset disabled without a dropped shortcut", win.finishButton:IsEnabled(), false )
win.nameBox:SetText( "Healing" )
win.nameBox.TextChanged()
check( "rename shows in the list", win.rows[1].name:GetText(), "Healing" )
check( "and in the header", win.header.name:GetText(), "Healing" )
win.updateButton.Click()
check( "update asks first", win.updateButton:GetText(), "Overwrite?" )
win.tabs.gear.MouseClick()
check( "a tab change disarms it", win.updateButton:GetText(), "Update set" )

-- the tab is not saved: the window opens on Gear again
win.tabs.storage.MouseClick()
win.window:SetVisible( false )
win:Show()
check( "reopens on Gear", win.tab, "gear" )
check( "no tab in the savefile", stub.store.character.wardrobeSettings.tab, nil )

-- the on-screen button checkbox
check( "checkbox ticked", win.buttonCheck:IsChecked(), true )
win.buttonCheck:SetChecked( false )
win.buttonCheck.CheckedChanged()
check( "unticking hides the button", WARDROBE.Button.window:IsVisible(), false )
WARDROBE.SetButtonVisible( true )
check( "showing it elsewhere ticks it", win.buttonCheck:IsChecked(), true )

-- the header's headline and the line under it, per state
local function Headline( status ) return ( WARDROBE.Headline( status ) ) end
check( "empty", Headline{ total = 0, worn = 0, inBags = 0, missing = 0 }, "Empty set" )
check( "empty hint", WARDROBE.HeadlineHint{ total = 0, worn = 0, inBags = 0, missing = 0 }, "Drag items onto the slots below." )
check( "blocked", Headline{ total = 5, worn = 2, inBags = 0, missing = 3 }, "3 missing" )
check( "blocked in red", select( 2, WARDROBE.Headline{ total = 5, worn = 2, inBags = 0, missing = 3 } ), WARDROBE.Colors.missingText )
check( "to equip", Headline{ total = 5, worn = 2, inBags = 3, missing = 0 }, "3 to equip" )
check( "put on hint", WARDROBE.HeadlineHint{ total = 5, worn = 2, inBags = 3, missing = 0, next = { entry = { name = "Ring" } } }, "Right-click to put on Ring." )
check( "take off hint", WARDROBE.HeadlineHint{ total = 5, worn = 2, inBags = 3, missing = 0, takeOff = { name = "Band" } }, "Click to take off Band." )
check( "complete", Headline{ total = 5, worn = 5, inBags = 0, missing = 0 }, "Everything is on" )
check( "complete hint", WARDROBE.HeadlineHint{ total = 5, worn = 5, inBags = 0, missing = 0 }, "Drop any shortcut on the button to keep it here." )
check( "row count", WARDROBE.RowCount{ total = 20, worn = 17, inBags = 3, missing = 0 }, "17/20" )
check( "row count blocked", WARDROBE.RowCount{ total = 20, worn = 9, inBags = 8, missing = 3 }, "3 missing" )
check( "row count complete is green", select( 2, WARDROBE.RowCount{ total = 2, worn = 2, inBags = 0, missing = 0 } ), WARDROBE.Colors.wornText )

-- the row's bar: green, yellow, red in proportion, filling the width
Boot( Save{ { name = "Bar", items = { Entry( HEAD, items.helm ), Entry( CHEST, items.armour ), Entry( MAIN, items.sword ), Entry( RING1, items.ringA ) } } },
	{ worn = { [HEAD] = items.helm, [CHEST] = items.armour }, bags = { [1] = items.sword } } )
WARDROBE.Window:Show()
local bars = WARDROBE.Window.rows[1].bars
check( "green half", bars[1]:GetWidth(), 82 )
check( "yellow quarter", bars[2]:GetWidth(), 41 )
check( "red the rest", bars[3]:GetWidth(), 41 )
check( "red last", bars[3]:GetLeft(), 8 + 82 + 41 )

---------------------------------------------------------------------------------------------------
section( "selecting and the active set" )
---------------------------------------------------------------------------------------------------

Boot( Save{
	{ name = "Small", items = { Entry( HEAD, items.helm ) } },
	{ name = "Full",  items = { Entry( HEAD, items.helm ), Entry( CHEST, items.armour ) } },
	{ name = "Other", items = { Entry( MAIN, items.sword ) } },
}, { worn = { [HEAD] = items.helm, [CHEST] = items.armour } } )

check( "tie goes to the larger set", WARDROBE.State.active, 2 )
check( "button names it", string.find( WARDROBE.ActiveText(), "Full (2/2)", 1, true ) ~= nil, true )

local button = WARDROBE.Button
check( "panel closed", button.panel:IsVisible(), false )
button.slot.quickslot.MouseEnter()
check( "hover opens the panel", button.panel:IsVisible(), true )
check( "one row per set", #button.rows, 3 )
check( "selected row lit", button.rows[1].row:GetBackColor(), WARDROBE.Colors.selected )
button.rows[3].row.MouseClick( nil, { Button = Turbine.UI.MouseButton.Left } )
check( "picked", WARDROBE.Settings.selected, 3 )
check( "button follows the pick", button.slot.mark:GetText(), "1" )
check( "panel redrawn", button.rows[3].row:GetBackColor(), WARDROBE.Colors.selected )

-- the panel stays while the mouse is over it, and closes a moment after it leaves
local px, py = button.panel:GetPosition()
stub.mouseX, stub.mouseY = px + 5, py + 5
stub.Tick( 1 )
check( "stays while hovered", button.panel:IsVisible(), true )
stub.mouseX, stub.mouseY = 0, 0
stub.Tick( 0.2 )
stub.Tick( 0.2 )
stub.Tick( 0.2 )
check( "closes once left", button.panel:IsVisible(), false )

-- nothing worn: no active set
Boot( Save{ { name = "Raid", items = { Entry( HEAD, items.helm ) } } } )
check( "nothing active", WARDROBE.State.active, nil )
check( "no active text", WARDROBE.ActiveText(), "" )

---------------------------------------------------------------------------------------------------
section( "the floating button" )
---------------------------------------------------------------------------------------------------

-- the Open button in the panel's header opens the set window and closes the panel
WARDROBE.Window.window:SetVisible( false )
WARDROBE.Button:OpenPanel()
check( "open button in the header", WARDROBE.Button.openButton:GetParent(), WARDROBE.Button.handle )
check( "title bar holds the headline", WARDROBE.Button.headline:GetText(), "1 missing" )
WARDROBE.Button.openButton.Click()
check( "window opened", WARDROBE.Window:IsVisible(), true )
check( "panel closed", WARDROBE.Button.panel:IsVisible(), false )
WARDROBE.Button.openButton.Click()
check( "a second click keeps it open", WARDROBE.Window:IsVisible(), true )
WARDROBE.Window.window:SetVisible( false )

Boot( Save( { { name = "Raid", items = {} } }, { button = { left = 0.25, top = 0.5, visible = true } } ) )
local x, y = WARDROBE.Button.window:GetPosition()
check( "placed from the savefile", x, 480 )
check( "empty set says so", WARDROBE.Button.slot.mark:GetText(), "-" )
check( "empty set: name grey", WARDROBE.Button.nameLabel:GetForeColor(), WARDROBE.Colors.dim )
WARDROBE.Button.nameArea.MouseEnter()
check( "hovering the name opens the panel", WARDROBE.Button.panel:IsVisible(), true )
WARDROBE.Button:ClosePanel()

-- a drag on the panel's title moves it and saves; a press that does not move opens the window
WARDROBE.Button:OpenPanel()
local area = WARDROBE.Button.handle
stub.mouseX, stub.mouseY = 500, 560
area.MouseDown( nil, { Button = Turbine.UI.MouseButton.Left } )
stub.mouseX, stub.mouseY = 600, 600
area.MouseMove()
local panelX = WARDROBE.Button.panel:GetPosition()
area.MouseUp( nil, { Button = Turbine.UI.MouseButton.Left } )
x, y = WARDROBE.Button.window:GetPosition()
check( "dragged", x, 580 )
check( "panel moved along, beside the button", panelX, 580 + 60 + 40 + 4 )
check( "position saved", WARDROBE.Settings.button.left, 580 / 1920 )
check( "drag did not open the window", WARDROBE.Window:IsVisible(), false )

area.MouseDown( nil, { Button = Turbine.UI.MouseButton.Left } )
area.MouseUp( nil, { Button = Turbine.UI.MouseButton.Left } )
check( "a click opens the window", WARDROBE.Window:IsVisible(), true )
WARDROBE.Window.window.KeyDown( nil, { Action = 1 } )
check( "another key leaves it open", WARDROBE.Window:IsVisible(), true )
WARDROBE.Window.window.KeyDown( nil, { Action = Turbine.UI.Lotro.Action.Escape } )
check( "escape closes it", WARDROBE.Window:IsVisible(), false )
WARDROBE.Window:Show()

WARDROBE.SetButtonVisible( false )
check( "hidden", WARDROBE.Button.window:IsVisible(), false )
check( "panel closed with it", WARDROBE.Button.panel:IsVisible(), false )
check( "remembered", WARDROBE.Settings.button.visible, false )

---------------------------------------------------------------------------------------------------
section( "identical copies in different sets" )
---------------------------------------------------------------------------------------------------

-- each copy dragged onto its own set; A was worn when dragged. The game hands out fresh objects.
Boot( Save( { { name = "One", items = { Entry( CLASS, items.twinA ) } }, { name = "Two", items = { Ticked( Entry( CLASS, items.twinB ) ) } } },
	{ links = { [ "Twin Belt" ] = { items.twinB._data, items.twinA._data } } } ),
	{ class = CHAMPION, fromItem = false, clone = true, worn = { [CLASS] = items.twinA }, bags = { [1] = items.twinB } } )
check( "unknown: both look worn", WARDROBE.State.statuses[2].bySlot[ CLASS ].state, "worn" )

WARDROBE.Window:Show()
Cell( CLASS ).box.DragDrop( nil, DropArgs( items.twinA._data ) )
Settle()
check( "drop from the worn slot remembers the copy", WARDROBE.Settings.worn[ CLASS ], items.twinA._data )
check( "set One: worn", WARDROBE.State.statuses[1].bySlot[ CLASS ].state, "worn" )
check( "set Two: its copy is in the bags", WARDROBE.State.statuses[2].bySlot[ CLASS ].state, "inBags" )

-- then Two's copy dragged from the bags: A stays the worn one, B is in the bags
WARDROBE.Select( 2 )
Cell( CLASS ).box.DragDrop( nil, DropArgs( items.twinB._data ) )
Settle()
check( "bag drop keeps the worn copy", WARDROBE.Settings.worn[ CLASS ], items.twinA._data )
check( "bag drop: said so", WARDROBE.lastDrop, "from the bags (another copy is worn)" )
check( "bag drop: set Two in the bags", WARDROBE.State.statuses[2].bySlot[ CLASS ].state, "inBags" )
check( "bag drop: set One worn", WARDROBE.State.statuses[1].bySlot[ CLASS ].state, "worn" )
WARDROBE.Select( 1 )

-- Wardrobe's button puts on Two's copy: now that one is known to be worn
WARDROBE.Select( 2 )
WARDROBE.Refresh( true )
check( "One's copy comes off first", WARDROBE.State.statuses[2].takeOff and WARDROBE.State.statuses[2].takeOff.item, items.twinA )
WARDROBE.Button.slot.frame.MouseClick( nil, { Button = Turbine.UI.MouseButton.Left } )
Settle()
check( "taken off: forgotten", WARDROBE.Settings.worn[ CLASS ], nil )
check( "Two's copy goes on", Click( WARDROBE.Button, CLASS ), items.twinB )
check( "remembered", WARDROBE.Settings.worn[ CLASS ], items.twinB._data )
check( "set Two: complete", WARDROBE.IsComplete( WARDROBE.State.statuses[2] ), true )
check( "set One: in the bags", WARDROBE.State.statuses[1].bySlot[ CLASS ].state, "inBags" )

-- a swap by hand: the copy that went on is the only other linked one
local from = backpack:IndexOf( items.twinA )
backpack:Take( from )
equipment:Equip( CLASS, items.twinA )
backpack:Put( from, items.twinB )
Settle()
check( "hand swap: set Two in the bags", WARDROBE.State.statuses[2].bySlot[ CLASS ].state, "inBags" )
check( "hand swap: the other copy", WARDROBE.Settings.worn[ CLASS ], items.twinA._data )
check( "hand swap: set One worn", WARDROBE.State.statuses[1].bySlot[ CLASS ].state, "worn" )

-- taking it off forgets it; and it survives the savefile
check( "worn copy saved", WARDROBE.Normalise( stub.store.character.wardrobeSettings ).worn[ CLASS ], items.twinA._data )
equipment:Equip( CLASS, nil )
Settle()
check( "emptied: forgotten", WARDROBE.Settings.worn[ CLASS ], nil )

-- nothing remembered, but the drop hands out the source's own object: a drag from the bags is seen
Boot( Save( { { name = "One", items = { Entry( CLASS, items.twinA ) } }, { name = "Two", items = {} } },
	{ links = { [ "Twin Belt" ] = { items.twinA._data } } } ),
	{ class = CHAMPION, fromItem = false, worn = { [CLASS] = items.twinA }, bags = { [1] = items.twinB } } )
WARDROBE.Window:Show()
WARDROBE.Select( 2 )
Cell( CLASS ).box.DragDrop( nil, DropArgs( items.twinB._data ) )
Settle()
check( "same object in the bags: seen", WARDROBE.lastDrop, "from the bags" )
check( "so the other linked copy is worn", WARDROBE.Settings.worn[ CLASS ], items.twinA._data )
check( "set Two in the bags", WARDROBE.State.statuses[2].bySlot[ CLASS ].state, "inBags" )
WARDROBE.Select( 1 )
Cell( CLASS ).box.DragDrop( nil, DropArgs( items.twinA._data ) )
check( "same object worn: seen", WARDROBE.lastDrop, "the worn one" )


---------------------------------------------------------------------------------------------------
section( "shared storage" )
---------------------------------------------------------------------------------------------------

-- a shared storage at a vault-keeper. names is keyed by the chest index the client uses.
local function NewStorage( open, names, count )
	local st = { open = open, names = names, count = count or 2, drops = {}, capacity = 50, used = 0, items = {} }
	st.Fire = stub.NewEquipment().Fire
	function st:IsAvailable() return self.open end
	function st:GetChestCount() return self.count end
	function st:GetChestName( i ) return self.names[ i ] end
	function st:GetCapacity() return self.capacity end
	function st:GetCount() return self.used end
	function st:GetItem( i ) return self.items[ i ] end
	-- the item leaves the bags or the character, as dragging it into the vault window does
	-- refuse = how many drops the server ignores; says = it tells so in chat ("Too many requests,
	-- slow down."), as the live server does. lag = the move is only done on st:Deliver().
	function st:PerformShortcutDrop( shortcut, chest )
		if ( self.throw or 0 ) > 0 then
			self.throw = self.throw - 1
			error( "Failed to get the item to deposit." )
		end
		self.drops[ #self.drops + 1 ] = { data = shortcut:GetData(), chest = chest }
		if self.inFlight then self.overlapped = true end
		if ( self.refuse or 0 ) > 0 then
			self.refuse = self.refuse - 1
			if self.says then stub.Chat( "Too many requests, slow down." ) end
			return
		end
		if self.lag then
			self.inFlight = function() self.inFlight = nil; self:Move( shortcut ) end
			return
		end
		self:Move( shortcut )
	end
	function st:Deliver() if self.inFlight then self.inFlight() end end
	function st:Move( shortcut )
		local item = shortcut:GetItem()
		local index = item and self.backpack:IndexOf( item )
		if index ~= nil then self.backpack:Take( index ); self.used = self.used + 1; table.insert( self.items, item ); return end
		local equipment = self.backpack.equipment
		for slot, worn in pairs( equipment and equipment.items or {} ) do
			if worn == item then equipment:Equip( slot, nil ); self.used = self.used + 1; table.insert( self.items, item ); return end
		end
	end
	return st
end

local function Said( text )
	for _, l in ipairs( stub.lines ) do
		if string.find( l, text, 1, true ) then return true end
	end
	return false
end

local storage = NewStorage( false, { [1] = "Gear", [2] = "Raid" } )
local marked = Entry( HEAD, items.helm );  marked.store = true          -- linked, in the bags
local noLink = Entry( CHEST, items.armour, true ); noLink.store = true  -- never dragged on
local worn   = Entry( MAIN, items.sword ); worn.store = true            -- linked, worn
Boot( Save{ { name = "Raid", items = { marked, noLink, worn, Entry( RING1, items.ringA, true ) } } },
	{ fromItem = false, storage = storage, worn = { [MAIN] = items.sword, [HEAD] = items.ringB },
	  bags = { [1] = items.helm, [2] = items.armour, [3] = items.ringA } } )
WARDROBE.Window:Show()
check( "boxes hidden on the Gear tab", Cell( HEAD ).storeBox:IsVisible(), false )
WARDROBE.Window:SelectTab( "storage" )

check( "ticked piece: box shown and ticked", Cell( HEAD ).storeBox:IsVisible() and Cell( HEAD ).storeBox:IsChecked(), true )
check( "unticked piece: box shown, not ticked", Cell( RING1 ).storeBox:IsVisible() and not Cell( RING1 ).storeBox:IsChecked(), true )
check( "slot not in the set: no box", Cell( 13 ).storeBox:IsVisible(), false )
check( "ticked but unlinked: orange corner", Cell( CHEST ).marker:IsVisible(), true )
check( "unticked and unlinked: no corner", Cell( RING1 ).marker:IsVisible(), false )
check( "note asks for the link", string.find( WARDROBE.Window.storeNote:GetText(), "not linked", 1, true ) ~= nil, true )
check( "storage closed: Store disabled", WARDROBE.Window.storeButton:IsEnabled(), false )
check( "chests not read yet", WARDROBE.Window.chestLabel:GetText(), "(not read yet)" )
WARDROBE.Window.chestBox.MouseClick()
check( "no chests: the dropdown does not open", WARDROBE.Window.chestList:IsVisible(), false )

-- the storage opens: chests are read (index 0 has no name, so they start at 1)
storage.open = true
storage:Fire( "IsAvailableChanged" )
Settle()
check( "two chests read", #WARDROBE.Settings.chests, 2 )
check( "numbered from 1", WARDROBE.Settings.chests[1].index, 1 )
check( "first chest by default", WARDROBE.Window.chestLabel:GetText(), "Gear" )
-- the dropdown: opens on a click, lists the chests with the set's own marked
local W = WARDROBE.Window
W.chestBox.MouseClick()
check( "dropdown opens", W.chestList:IsVisible(), true )
check( "with the catcher behind it", W.chestCatcher:IsVisible(), true )
check( "the list draws above the panel", W.chestList:GetZOrder() > W.chestCatcher:GetZOrder(), true )
check( "a row per chest", W.chestRows[1].control:IsVisible() and W.chestRows[2].control:IsVisible() and not W.chestRows[3].control:IsVisible(), true )
check( "rows named", W.chestRows[1].label:GetText() .. "/" .. W.chestRows[2].label:GetText(), "Gear/Raid" )
check( "the set's chest marked", W.chestRows[1].label:GetForeColor(), WARDROBE.Colors.tabTextOn )
check( "the other not", W.chestRows[2].label:GetForeColor(), WARDROBE.Colors.text )
check( "list as tall as its rows", W.chestList:GetHeight(), 2 * 20 + 2 )
W.chestRows[2].control.MouseEnter()
check( "hover lights a row", W.chestRows[2].control:GetBackColor(), WARDROBE.Colors.selected )
W.chestRows[2].control.MouseLeave()
check( "and unlights it", W.chestRows[2].control:GetBackColor(), WARDROBE.Colors.titleBar )
-- a click elsewhere closes it without a pick
W.chestCatcher.MouseClick()
check( "a click elsewhere closes it", W.chestList:IsVisible() or W.chestCatcher:IsVisible(), false )
check( "nothing picked", WARDROBE.Settings.sets[1].chest, nil )
-- so does leaving the tab
W.chestBox.MouseClick()
W:SelectTab( "gear" )
check( "leaving the tab closes it", W.chestList:IsVisible(), false )
W:SelectTab( "storage" )
W.chestBox.MouseClick()
W.chestRows[2].control.MouseClick()
set = WARDROBE.Settings.sets[1]
check( "picked from the list", set.chest, 2 )
check( "and shown", W.chestLabel:GetText(), "Raid" )
check( "a pick closes it", W.chestList:IsVisible() or W.chestCatcher:IsVisible(), false )
check( "a pick is saved", WARDROBE.Normalise( stub.store.character.wardrobeSettings ).sets[1].chest, 2 )
check( "Store enabled", WARDROBE.Window.storeButton:IsEnabled(), true )
check( "Store counts what a click moves", WARDROBE.Window.storeButton:GetText(), "Store 2 pieces" )
check( "note names the chest unless something is wrong", string.find( WARDROBE.Window.storeNote:GetText(), "not linked", 1, true ) ~= nil, true )
check( "storage tab counts the ticks", WARDROBE.Window.tickedLine:GetText(), "3 pieces ticked" )

-- the on-screen panel offers the same Store while the storage is open
WARDROBE.Button:OpenPanel()
check( "panel: Store shown", WARDROBE.Button.storeButton:IsVisible(), true )
check( "panel: same text", WARDROBE.Button.storeButton:GetText(), "Store 2 pieces" )
check( "panel: enabled", WARDROBE.Button.storeButton:IsEnabled(), true )
check( "panel: below the rows", WARDROBE.Button.storeButton:GetTop() >= WARDROBE.Button.rows[1].row:GetTop() + 40, true )
WARDROBE.Button:ClosePanel()

WARDROBE.Window.storeButton.Click()
check( "helm moved at once", #storage.drops, 1 )
check( "button counts the run and offers to stop", WARDROBE.Window.storeButton:GetText(), "Stop storing (0 / 2)" )
check( "and stays clickable meanwhile", WARDROBE.Window.storeButton:IsEnabled(), true )
check( "the note names the set", WARDROBE.Window.storeNote:GetText(), "Storing Raid." )
-- the set's row shows it: a spinner beside the name, the count as done / total
local storingRow = WARDROBE.Window.rows[1]
check( "row: spinner shown", storingRow.spinner.box:IsVisible(), true )
check( "row: spinner beside the name", storingRow.spinner.box:GetLeft() > storingRow.name:GetLeft(), true )
check( "row: name makes room", storingRow.name:GetLeft() + storingRow.name:GetWidth() <= storingRow.spinner.box:GetLeft(), true )
check( "row: count is the run", storingRow.count:GetText(), "0 / 2" )
check( "row: in the storing colour", storingRow.count:GetForeColor(), WARDROBE.Colors.storingText )
local litBefore = storingRow.spinner.painted[1]
stub.Tick( 0.13 )
check( "row: the spinner turns", storingRow.spinner.painted[1] ~= litBefore, true )
WARDROBE.Button:OpenPanel()
check( "panel row: spinner shown", WARDROBE.Button.rows[1].view.spinner.box:IsVisible(), true )
WARDROBE.Button:ClosePanel()
-- the equip button and the headline stay the set's own, so it can be used meanwhile
check( "equip button untouched", WARDROBE.Button.slot.frame:GetBackColor() ~= WARDROBE.Colors.storing, true )
check( "headline untouched", string.find( ( WARDROBE.Headline( StatusOf() ) ), "Storing", 1, true ), nil )
check( "with its data", storage.drops[1].data, HELM )
check( "into the picked chest", storage.drops[1].chest, 2 )
check( "unlinked piece stays, told why", Said( "Armour stays: not linked" ), true )
check( "helm left the bags", backpack:IndexOf( items.helm ), nil )
Settle()
check( "the next waits for the pace", #storage.drops, 1 )
Settle()
check( "then the worn sword", storage.drops[2] and storage.drops[2].data, SWORD )
check( "straight off the character", equipment.items[ MAIN ], nil )
stub.Tick( 1.1 )
stub.Tick( 1.1 )
check( "only two moves", #storage.drops, 2 )
check( "reported", Said( "2 pieces stored in Raid." ), true )
check( "sword now missing", StatusOf().bySlot[ MAIN ].state, "missing" )
check( "helm now missing", StatusOf().bySlot[ HEAD ].state, "missing" )
check( "run over", WARDROBE.Storing, nil )
check( "each clean move tries a little faster", WARDROBE.Settings.storePace.gap < 1.0, true )
check( "the pace is saved", WARDROBE.Normalise( stub.store.character.wardrobeSettings ).storePace.gap, WARDROBE.Settings.storePace.gap )
-- stored once, storing again: the pieces already away go untold
WARDROBE.StoreSet( 1 )
check( "already stored: not told as missing", Said( "not worn and not in your bags" ), false )
check( "already stored: the unlinked piece still told", Said( "Armour stays: not linked" ), true )

-- never a second piece while the last is still on its way
local slow = NewStorage( true, { [1] = "Gear" } )
slow.lag = true
local first, second = Entry( HEAD, items.helm ), Entry( CHEST, items.armour )
first.store, second.store = true, true
Boot( Save{ { name = "R", items = { first, second } } }, { storage = slow, bags = { [1] = items.helm, [2] = items.armour } } )
WARDROBE.Window:Show()
WARDROBE.StoreSet( 1 )
check( "on its way: one sent", #slow.drops, 1 )
for _ = 1, 8 do stub.Tick( 0.5 ) end
check( "on its way: nothing more for 4 seconds", #slow.drops, 1 )
slow:Deliver()
stub.Tick( 0.3 )
for _ = 1, 4 do stub.Tick( 0.5 ) end
check( "arrived: the next goes", #slow.drops, 2 )
slow:Deliver()
for _ = 1, 6 do stub.Tick( 0.5 ) end
check( "never two on the way at once", slow.overlapped, nil )
check( "both stored", Said( "2 pieces stored in Gear." ), true )

-- gone from the bags, but the storage reports its count late: a piece only leaves once the server
-- took it, so the next goes after a short grace instead of waiting out the timeout
local half = NewStorage( true, { [1] = "Gear" } )
first, second = Entry( HEAD, items.helm ), Entry( CHEST, items.armour )
first.store, second.store = true, true
Boot( Save{ { name = "R", items = { first, second } } }, { storage = half, bags = { [1] = items.helm, [2] = items.armour } } )
WARDROBE.Window:Show()
local realCount = half.GetCount
half.GetCount = function() return 0 end      -- the storage has not reported it yet
WARDROBE.StoreSet( 1 )
stub.Tick( 0.3 )
check( "count late: not sent at once", #half.drops, 1 )
for _ = 1, 4 do stub.Tick( 0.5 ) end
check( "count late: the next goes within two seconds", #half.drops, 2 )
half.GetCount = realCount
for _ = 1, 6 do stub.Tick( 0.5 ) end
check( "count late: a slow count is no refusal", WARDROBE.Settings.storePace.floor, nil )

-- the server refuses a move sent too fast: the piece goes again after a wait, slower, and the
-- refused spacing becomes the floor the pace never goes down to again
local refused = NewStorage( true, { [1] = "Gear" } )
refused.refuse, refused.says = 1, true
first, second = Entry( HEAD, items.helm ), Entry( CHEST, items.armour )
first.store, second.store = true, true
Boot( Save( { { name = "R", items = { first, second } } }, { storePace = { gap = 0.5 } } ),
	{ storage = refused, bags = { [1] = items.helm, [2] = items.armour } } )
WARDROBE.Window:Show()
WARDROBE.StoreSet( 1 )
check( "refused: first sent", #refused.drops, 1 )
check( "refused: still in the bags", backpack:IndexOf( items.helm ), 1 )
stub.Tick( 0.1 )
check( "refused: waits instead of moving on", #refused.drops, 1 )
check( "refused: says it waits", string.find( WARDROBE.Window.storeNote:GetText(), "slow down", 1, true ) ~= nil, true )
check( "refused: the floor is the refused spacing", WARDROBE.Settings.storePace.floor, 0.5 )
check( "refused: slower now", WARDROBE.Settings.storePace.gap, 0.75 )
stub.Tick( 3.1 )
check( "refused: sent again", #refused.drops, 2 )
check( "refused: same piece", refused.drops[2].data, HELM )
check( "refused: now gone", backpack:IndexOf( items.helm ), nil )
stub.Tick( 0.3 )
check( "faster again, but above the floor", WARDROBE.Settings.storePace.gap, 0.65 )
stub.Tick( 0.4 )
check( "next piece at the pace", refused.drops[3] and refused.drops[3].data, ARMOUR )
for _ = 1, 4 do stub.Tick( 0.5 ) end
check( "refused: both stored", Said( "2 pieces stored in Gear." ), true )
check( "the pace never reaches the floor", WARDROBE.Settings.storePace.gap > WARDROBE.Settings.storePace.floor, true )
check( "the floor is saved", WARDROBE.Normalise( stub.store.character.wardrobeSettings ).storePace.floor, 0.5 )

-- a refusal said in another language: no arrival within the timeout counts as refused
refused = NewStorage( true, { [1] = "Gear" } )
refused.refuse = 1
first = Entry( HEAD, items.helm ); first.store = true
Boot( Save{ { name = "R", items = { first } } }, { storage = refused, bags = { [1] = items.helm } } )
WARDROBE.Window:Show()
WARDROBE.StoreSet( 1 )
for _ = 1, 10 do stub.Tick( 0.5 ) end
check( "silent refusal: still waiting within the timeout", #refused.drops, 1 )
for _ = 1, 10 do stub.Tick( 0.5 ) end
check( "silent refusal: sent again after it", #refused.drops, 2 )
for _ = 1, 4 do stub.Tick( 0.5 ) end
check( "silent refusal: stored", Said( "1 piece stored in Gear." ), true )
check( "silent refusal: lag does not slow the pace", WARDROBE.Settings.storePace.floor, nil )
check( "silent refusal: nor stretch the gap", WARDROBE.Settings.storePace.gap <= WARDROBE.StorePaceLimits.start, true )

-- a pace learned wrongly before the fix (floor and gap at the old 6 s limit) starts afresh
Boot( Save( { { name = "R", items = {} } }, { storePace = { gap = 6, floor = 6 } } ) )
check( "bad saved floor dropped", WARDROBE.Settings.storePace.floor, nil )
check( "and the gap back to the start", WARDROBE.Settings.storePace.gap, WARDROBE.StorePaceLimits.start )
-- a sane one is kept
Boot( Save( { { name = "R", items = {} } }, { storePace = { gap = 0.9, floor = 0.6 } } ) )
check( "sane saved pace kept", WARDROBE.Settings.storePace.gap .. "/" .. WARDROBE.Settings.storePace.floor, "0.9/0.6" )

-- a run without a refusal wears the floor down
local clean = NewStorage( true, { [1] = "Gear" } )
first = Entry( HEAD, items.helm ); first.store = true
Boot( Save( { { name = "R", items = { first } } }, { storePace = { gap = 1.0, floor = 0.8 } } ),
	{ storage = clean, bags = { [1] = items.helm } } )
WARDROBE.Window:Show()
WARDROBE.StoreSet( 1 )
for _ = 1, 6 do stub.Tick( 0.5 ) end
check( "clean run: stored", Said( "1 piece stored in Gear." ), true )
check( "clean run: the floor wears off", WARDROBE.Settings.storePace.floor < 0.8, true )

-- the client cannot pick the item up right then: not told in chat, tried again
local throwing = NewStorage( true, { [1] = "Gear" } )
throwing.throw = 1
first = Entry( HEAD, items.helm ); first.store = true
Boot( Save{ { name = "R", items = { first } } }, { storage = throwing, bags = { [1] = items.helm } } )
WARDROBE.Window:Show()
WARDROBE.StoreSet( 1 )
check( "send failed: nothing said", Said( "could not store" ) or Said( "Failed to get" ), false )
check( "send failed: nothing sent yet", #throwing.drops, 0 )
for _ = 1, 8 do stub.Tick( 0.5 ) end
check( "send failed: tried again", #throwing.drops, 1 )
for _ = 1, 4 do stub.Tick( 0.5 ) end
check( "send failed: then stored", Said( "1 piece stored in Gear." ), true )

-- two pieces of one name (a pair of rings): once the first is stored the second still matches its
-- slot by name, so the number carried tells it went - no waiting out the timeout
local pair = NewStorage( true, { [1] = "Gear" } )
first, second = Entry( RING1, items.ringA ), Entry( RING2, items.ringA2 )
first.store, second.store = true, true
Boot( Save{ { name = "R", items = { first, second } } }, { storage = pair, fromItem = false, bags = { [1] = items.ringA, [2] = items.ringA2 } } )
WARDROBE.Window:Show()
WARDROBE.StoreSet( 1 )
check( "same name: first sent", #pair.drops, 1 )
for _ = 1, 4 do stub.Tick( 0.5 ) end
check( "same name: the second goes at the pace", #pair.drops, 2 )
check( "same name: the other copy", pair.drops[2] and pair.drops[2].data, RINGA2 )
for _ = 1, 4 do stub.Tick( 0.5 ) end
check( "same name: both stored", Said( "2 pieces stored in Gear." ), true )
check( "same name: none reported stuck", Said( "not stored" ), false )
check( "same name: sent once each", #pair.drops, 2 )

-- only one of the pair is in the set: the copy left behind does not make it look unstored
local single = NewStorage( true, { [1] = "Gear" } )
first = Entry( RING1, items.ringA ); first.store = true
Boot( Save{ { name = "R", items = { first } } }, { storage = single, fromItem = false, bags = { [1] = items.ringA, [2] = items.ringA2 } } )
WARDROBE.Window:Show()
WARDROBE.StoreSet( 1 )
for _ = 1, 6 do stub.Tick( 0.5 ) end
check( "copy left: stored", Said( "1 piece stored in Gear." ), true )
check( "copy left: sent once", #single.drops, 1 )
check( "copy left: the other copy stays", backpack:IndexOf( items.ringA2 ) ~= nil, true )

-- stopping a run: from either Store button
local stopping = NewStorage( true, { [1] = "Gear" } )
first, second = Entry( HEAD, items.helm ), Entry( CHEST, items.armour )
first.store, second.store = true, true
local third = Entry( 3, items.sword )   -- legs; third.store = true
Boot( Save{ { name = "R", items = { first, second, third } } },
	{ storage = stopping, bags = { [1] = items.helm, [2] = items.armour, [3] = items.sword } } )
WARDROBE.Window:Show()
WARDROBE.StoreSet( 1 )
check( "stop: first sent", #stopping.drops, 1 )
-- a click on the equip button is no stop: it stays the set's own
WARDROBE.Button.slot.frame.MouseClick( nil, { Button = Turbine.UI.MouseButton.Left } )
check( "equip button does not stop it", WARDROBE.Storing ~= nil and not WARDROBE.Storing.cancelled, true )
-- the on-screen menu's Store button stops it
WARDROBE.Button:OpenPanel()
check( "menu Store offers to stop", string.find( WARDROBE.Button.storeButton:GetText(), "Stop storing (0 / ", 1, true ) == 1, true )
WARDROBE.Button.storeButton.Click()
WARDROBE.Button:ClosePanel()
check( "stop: said", Said( "storing stopped." ), true )
check( "stop: button winds down", WARDROBE.Window.storeButton:GetText(), "Stopping..." )
check( "stop: and cannot be clicked twice", WARDROBE.Window.storeButton:IsEnabled(), false )
check( "stop: the note says so", WARDROBE.Window.storeNote:GetText(), "Stopping R." )
for _ = 1, 10 do stub.Tick( 0.5 ) end
check( "stop: nothing more sent", #stopping.drops, 1 )
check( "stop: the piece already sent counts", Said( "1 piece stored in Gear." ), true )
check( "stop: run over", WARDROBE.Storing, nil )
check( "stop: the spinner is gone", WARDROBE.Window.rows[1].spinner.box:IsVisible(), false )
check( "stop: the rest stays in the bags", backpack:IndexOf( items.armour ) ~= nil, true )
-- the Store button stops it too
WARDROBE.StoreSet( 1 )
check( "restart: the next piece", stopping.drops[2] and stopping.drops[2].data, ARMOUR )
WARDROBE.Window.storeButton.Click()
for _ = 1, 10 do stub.Tick( 0.5 ) end
check( "Store button stops it", #stopping.drops, 2 )
check( "Store button: run over", WARDROBE.Storing, nil )

-- the sets reordered while a run goes: the run and its spinner follow the set, not the index
local moving = NewStorage( true, { [1] = "Gear" } )
first, second = Entry( HEAD, items.helm ), Entry( CHEST, items.armour )
first.store, second.store = true, true
Boot( Save{ { name = "A", items = { first, second } }, { name = "B", items = { Entry( RING1, items.ringA ) } } },
	{ storage = moving, bags = { [1] = items.helm, [2] = items.armour, [3] = items.ringA } } )
WARDROBE.Window:Show()
WARDROBE.StoreSet( 1 )
WARDROBE.MoveSetTo( 1, 2 )
check( "moved: the spinner went with the set", WARDROBE.Window.rows[2].spinner.box:IsVisible()
	and not WARDROBE.Window.rows[1].spinner.box:IsVisible(), true )
for _ = 1, 10 do stub.Tick( 0.5 ) end
check( "moved: both pieces still went", #moving.drops, 2 )
check( "moved: reported", Said( "2 pieces stored in Gear." ), true )

-- the set deleted while a run goes: it stops
local deleting = NewStorage( true, { [1] = "Gear" } )
first, second = Entry( HEAD, items.helm ), Entry( CHEST, items.armour )
first.store, second.store = true, true
Boot( Save{ { name = "A", items = { first, second } } }, { storage = deleting, bags = { [1] = items.helm, [2] = items.armour } } )
WARDROBE.Window:Show()
WARDROBE.StoreSet( 1 )
table.remove( WARDROBE.Settings.sets, 1 )
WARDROBE.Refresh( false )
for _ = 1, 10 do stub.Tick( 0.5 ) end
check( "deleted: nothing more sent", #deleting.drops, 1 )
check( "deleted: said", Said( "the set was deleted - stopped." ), true )
check( "deleted: run over", WARDROBE.Storing, nil )

-- chat outside a run changes nothing
stub.Chat( "Too many requests, slow down." )
check( "chat outside a run ignored", WARDROBE.Storing, nil )

-- a piece the server keeps refusing is given up after three sends and reported
refused = NewStorage( true, { [1] = "Gear" } )
refused.refuse, refused.says = 99, true
first = Entry( HEAD, items.helm ); first.store = true
Boot( Save{ { name = "R", items = { first } } }, { storage = refused, bags = { [1] = items.helm } } )
WARDROBE.Window:Show()
WARDROBE.StoreSet( 1 )
for _ = 1, 40 do stub.Tick( 1.1 ) end
check( "given up after three sends", #refused.drops, 3 )
check( "reported", Said( "not stored (is the chest full?): Helm" ), true )
check( "run over", WARDROBE.Storing, nil )
check( "the pace stays within its limits", WARDROBE.Settings.storePace.gap <= WARDROBE.StorePaceLimits.max, true )
check( "refusals after long pauses cap the floor", WARDROBE.Settings.storePace.floor <= WARDROBE.StorePaceLimits.floorMax, true )

-- back to the Raid set as the store above left it
Boot( Save{ { name = "Raid", chest = 2, chestName = "Raid", items = { marked, noLink, worn, Entry( RING1, items.ringA, true ) } } },
	{ fromItem = false, storage = storage, worn = { [MAIN] = items.sword, [HEAD] = items.ringB },
	  bags = { [2] = items.armour, [3] = items.ringA } } )
storage:Fire( "IsAvailableChanged" )
Settle()
WARDROBE.Window:Show()
set = WARDROBE.Settings.sets[1]
WARDROBE.Window:SelectTab( "storage" )

-- on the Storage tab a left-click on a slot ticks it too
Cell( RING1 ).box.MouseClick( nil, { Button = Turbine.UI.MouseButton.Left } )
check( "slot click ticks", select( 2, WARDROBE.FindEntry( set, RING1 ) ).store, true )
check( "box follows", Cell( RING1 ).storeBox:IsChecked(), true )
Cell( RING1 ).box.MouseClick( nil, { Button = Turbine.UI.MouseButton.Left } )
check( "second click unticks", select( 2, WARDROBE.FindEntry( set, RING1 ) ).store, nil )
-- and an item dropped on a slot still links on this tab
Cell( 13 ).box.DragDrop( nil, DropArgs( items.ear._data ) )
check( "drop works on the Storage tab", select( 2, WARDROBE.FindEntry( set, 13 ) ) ~= nil, true )
Cell( 13 ).box.MouseClick( nil, { Button = Turbine.UI.MouseButton.Right } )
WARDROBE.Window:SelectTab( "gear" )
Cell( RING1 ).box.MouseClick( nil, { Button = Turbine.UI.MouseButton.Left } )
check( "on the Gear tab a click ticks nothing", select( 2, WARDROBE.FindEntry( set, RING1 ) ).store, nil )
WARDROBE.Window:SelectTab( "storage" )

-- ticking a slot by hand
Cell( RING1 ).storeBox:SetChecked( true )
Cell( RING1 ).storeBox.CheckedChanged()
check( "ticked", select( 2, WARDROBE.FindEntry( set, RING1 ) ).store, true )
check( "unlinked tick asks for the link", Cell( RING1 ).marker:IsVisible(), true )
Cell( RING1 ).storeBox:SetChecked( false )
Cell( RING1 ).storeBox.CheckedChanged()
check( "unticked", select( 2, WARDROBE.FindEntry( set, RING1 ) ).store, nil )
check( "no longer asks", Cell( RING1 ).marker:IsVisible(), false )

-- a link of the name is enough when only one such item is carried
WARDROBE.Link( "Armour", ARMOUR )
WARDROBE.Refresh( false )
check( "name link: corner gone", Cell( CHEST ).marker:IsVisible(), false )
local plan = WARDROBE.StorePlan( set, StatusOf(), WARDROBE.State.snapshot )
check( "name link: armour would move", plan.moves[1] and plan.moves[1].data, ARMOUR )

-- dropping another item on a ticked slot keeps the tick
Cell( CHEST ).box.DragDrop( nil, DropArgs( ARMOUR ) )
check( "tick kept on a new drop", select( 2, WARDROBE.FindEntry( set, CHEST ) ).store, true )

-- saved and read back
local back = WARDROBE.Normalise( stub.store.character.wardrobeSettings )
check( "tick saved", back.sets[1].items[ WARDROBE.FindEntry( back.sets[1], CHEST ) ].store, true )
check( "untick not saved", back.sets[1].items[ WARDROBE.FindEntry( back.sets[1], RING1 ) ].store, nil )
check( "chest saved", back.sets[1].chest, 2 )
check( "chest name saved", back.sets[1].chestName, "Raid" )
check( "chest list saved", back.chests[2].name, "Raid" )
check( "chest index a number", back.chests[2].index, 2 )

-- closing it stops Store
storage.open = false
storage:Fire( "IsAvailableChanged" )
Settle()
check( "closed: disabled again", WARDROBE.Window.storeButton:IsEnabled(), false )
check( "closed: chest still shown", WARDROBE.Window.chestLabel:GetText(), "Raid" )
-- the stored helm and sword are missing now: the note points at where they are
check( "closed: asks for the vault-keeper", WARDROBE.Window.storeNote:GetText(), "Open shared storage at a vault-keeper." )
WARDROBE.Button:OpenPanel()
check( "closed: no Store on the panel", WARDROBE.Button.storeButton:IsVisible(), false )
WARDROBE.Button:ClosePanel()
check( "closed: click does nothing", WARDROBE.StoreSet( 1 ), false )

-- a full storage moves nothing
storage.open, storage.used = true, 50
check( "full: nothing started", WARDROBE.StoreSet( 1 ), false )
check( "full: said so", Said( "shared storage is full" ), true )

-- Update from worn gear keeps a slot's tick (ring B is worn on the head here, which is only test data)
WARDROBE.Window.updateButton.Click()
WARDROBE.Window.updateButton.Click()
check( "update keeps the worn slot's tick", select( 2, WARDROBE.FindEntry( set, HEAD ) ).store, true )

-- chests that start at 0, and a picked chest found again by name when the indices move
local zero = NewStorage( true, { [0] = "A", [1] = "Raid" } )
local picked = Entry( HEAD, items.helm ); picked.store = true
Boot( Save( { { name = "Z", chest = 2, chestName = "Raid", items = { picked } } } ), { storage = zero, bags = { [1] = items.helm } } )
zero:Fire( "IsAvailableChanged" )
Settle()
check( "0-based: first index 0", WARDROBE.Settings.chests[1].index, 0 )
check( "picked chest found by name", WARDROBE.SetChest( WARDROBE.Settings.sets[1] ).index, 1 )
WARDROBE.StoreSet( 1 )
check( "dropped into it", zero.drops[1] and zero.drops[1].chest, 1 )

-- a long chest list scrolls, and opens with the set's chest in view
do
	local many = {}
	for i = 1, 15 do many[i] = { index = i, name = "Chest" .. i } end
	WARDROBE.Settings.chests = many
	WARDROBE.Settings.sets[1].chest, WARDROBE.Settings.sets[1].chestName = 15, "Chest15"
	WARDROBE.Window:Show()
	WARDROBE.Window:SelectTab( "storage" )
	WARDROBE.Window.chestBox.MouseClick()
	local rows = WARDROBE.Window.chestRows
	check( "12 rows at most", #rows, 12 )
	check( "the set's chest in view", rows[12].label:GetText(), "Chest15" )
	check( "the top row follows", rows[1].label:GetText(), "Chest4" )
	rows[1].control.MouseWheel( nil, { Direction = 1 } )
	check( "the wheel scrolls up", rows[1].label:GetText(), "Chest3" )
	rows[1].control.MouseClick()
	check( "a scrolled pick", WARDROBE.Settings.sets[1].chest, 3 )
end

plugin.Unload()
check( "storage hook gone", zero.IsAvailableChanged, nil )

---------------------------------------------------------------------------------------------------
section( "what is in the shared storage" )
---------------------------------------------------------------------------------------------------

-- stored items carry the chest they are in, as BankItem:GetChest gives it
local function Stored( st, list )
	for _, entry in ipairs( list ) do
		local item = setmetatable( { GetChest = function() return entry[2] end }, { __index = entry[1] } )
		table.insert( st.items, item )
	end
	st.used = #st.items
end

local vault = NewStorage( false, { [1] = "Gear", [2] = "Raid" } )
Stored( vault, { { items.helm, 2 }, { items.sword, 7 } } )
Boot( Save( { { name = "T", items = {
		Entry( HEAD, items.helm ),     -- stored in Raid
		Entry( MAIN, items.sword ),    -- stored in a chest Wardrobe does not know
		Entry( RING1, items.ringA ),   -- nowhere
	} } } ), { storage = vault } )
WARDROBE.Window:Show()

check( "closed: nothing known yet", WARDROBE.StoredChest( "Helm" ), nil )

vault.open = true
vault:Fire( "IsAvailableChanged" )
Settle()
check( "chest of a stored piece", WARDROBE.StoredChest( "Helm" ), "Raid" )
check( "unknown chest", WARDROBE.StoredChest( "Sword" ), "shared storage" )
check( "not stored", WARDROBE.StoredChest( "Ring A" ), nil )
check( "two of three missing pieces stored", WARDROBE.StoredMissing( StatusOf() ), 2 )

local function WindowSays( text )
	for _, child in ipairs( WARDROBE.Window.window:GetChildren() ) do
		if child:IsVisible() and child:GetText() and string.find( child:GetText(), text, 1, true ) then return true end
	end
	return false
end
check( "fetch list names the chest", InfoSays( "In chest Raid" ), true )
check( "an unknown chest", InfoSays( "In your shared storage" ), true )
check( "and what is nowhere", InfoSays( "Not found" ), true )
check( "nothing ticked: the note says where to tick", WARDROBE.Window.storeNote:GetText(), "Tick pieces in the Storage tab." )
check( "nothing to store: plain text", WARDROBE.Window.storeButton:GetText(), "Store pieces" )
Cell( HEAD ).box.MouseEnter()
check( "hover names the chest", InfoSays( "In your shared storage: Raid" ), true )
Cell( HEAD ).box.MouseLeave()

-- taken out: the next read forgets it
table.remove( vault.items, 1 ); vault.used = 1
vault:Fire( "ItemRemoved" )
Settle()
check( "taken out: forgotten", WARDROBE.StoredChest( "Helm" ), nil )

-- kept for when the storage is closed, through the savefile
vault.open = false
local again = WARDROBE.Normalise( stub.store.character.wardrobeSettings )
check( "saved: chest index a number", again.stored[ "Sword" ][1].chest, 7 )
check( "saved: art kept as text", again.stored[ "Sword" ][1].art, "9205|nil|205" )
check( "saved: taken-out piece gone", again.stored[ "Helm" ], nil )

-- the same name stored twice, in different chests: the piece's own art picks the copy
local newBracers = stub.NewItem( "Bracers", "0x0345000259000050,0x00000000", 401 )
local oldBracers = stub.NewItem( "Bracers", "0x0345000259000051,0x00000000", 402 )
vault = NewStorage( false, { [1] = "Gear", [2] = "Raid" } )
Stored( vault, { { oldBracers, 1 }, { newBracers, 2 } } )
local bracers = { slot = 8, name = "Bracers", data = "", icon = 401, background = 9401 }
Boot( Save( { { name = "T", items = { bracers } } } ), { storage = vault } )
WARDROBE.Window:Show()
vault.open = true
vault:Fire( "IsAvailableChanged" )
Settle()
bracers = WARDROBE.Settings.sets[1].items[1]
check( "two chests: the copy that looks like the piece", WARDROBE.StoredChest( bracers ), "Raid" )
check( "two chests: by name alone both", WARDROBE.StoredChest( "Bracers" ), "Gear or Raid" )
-- the set picked no chest, so its chest is the first, Gear - which holds a copy of the name
check( "the list: the set's chest first", InfoSays( "In chest Gear" ), true )
bracers.icon, bracers.background = 403, 9403
check( "two chests: no copy looks like it, both named", WARDROBE.StoredChest( bracers ), "Gear or Raid" )
local tSet = WARDROBE.Settings.sets[1]
tSet.chest, tSet.chestName = 1, "Gear"
check( "set's own chest picked when nothing else tells", WARDROBE.StoredChest( bracers, tSet ), "Gear" )
tSet.chest, tSet.chestName = 2, "Raid"
check( "... whichever chest the set has", WARDROBE.StoredChest( bracers, tSet ), "Raid" )
-- the art says Raid, but a copy of the name is in the set's chest Gear: the set's chest comes first
bracers.icon, bracers.background = 401, 9401
tSet.chest, tSet.chestName = 1, "Gear"
check( "the set's chest beats the art", WARDROBE.StoredChest( bracers, tSet ), "Gear" )
-- with nothing of the name in the set's chest, the art decides
WARDROBE.Settings.chests[3] = { index = 3, name = "Spare" }
tSet.chest, tSet.chestName = 3, "Spare"
check( "set's chest empty of it: the art decides", WARDROBE.StoredChest( bracers, tSet ), "Raid" )
tSet.chest, tSet.chestName = 1, "Gear"
-- a piece with no art saved: the copy in the set's chest wins
check( "no art: the set's chest", WARDROBE.StoredChest( { name = "Bracers" }, tSet ), "Gear" )

-- two equal copies in one chest: one chest
vault = NewStorage( false, { [1] = "Gear", [2] = "Raid" } )
Stored( vault, { { items.ear, 2 }, { items.ear2, 2 } } )
Boot( Save( { { name = "T", items = { Entry( 13, items.ear ) } } } ), { storage = vault } )
vault.open = true
vault:Fire( "IsAvailableChanged" )
Settle()
check( "both copies in one chest", WARDROBE.StoredChest( "Earring" ), "Raid" )

---------------------------------------------------------------------------------------------------
section( "savefile round trip" )
---------------------------------------------------------------------------------------------------

Boot( Save{ { name = "300", items = { Entry( HEAD, items.helm ), Entry( RING2, items.ringB, true ) } } } )
WARDROBE.Settings.selected = 1
WARDROBE.Save()
local raw = stub.store.character.wardrobeSettings

if euro then
	check( "euro: numbers stored as strings", type( raw.sets["1"].items["1"].slot ), "string" )
end

local again = WARDROBE.Normalise( raw )
check( "set name that looks numeric stays a string", again.sets[1].name, "300" )
check( "slot back to a number", again.sets[1].items[1].slot, HEAD )
check( "data untouched", again.sets[1].items[1].data, HELM )
check( "icon back to a number", again.sets[1].items[1].icon, 201 )
check( "empty data kept", again.sets[1].items[2].data, "" )
check( "button visibility kept", again.button.visible, true )

---------------------------------------------------------------------------------------------------
section( "normalise repairs bad input" )
---------------------------------------------------------------------------------------------------

local repaired = WARDROBE.Normalise{
	selected = 9,
	window = { left = 7, top = "x" },
	button = { visible = "false" },
	sets = {
		{ name = "Ok", items = {
			{ slot = 99, name = "Unknown slot" },
			{ slot = HEAD, name = "" },
			{ slot = HEAD, name = "Helm", data = 12 },
			{ slot = HEAD, name = "Second helm" },
			"junk",
		} },
		"junk",
	},
}
check( "one set kept", #repaired.sets, 1 )
check( "one item kept", #repaired.sets[1].items, 1 )
check( "bad data becomes empty", repaired.sets[1].items[1].data, "" )
check( "first item in a slot wins", repaired.sets[1].items[1].name, "Helm" )
check( "selected clamped", repaired.selected, 1 )
check( "left clamped", repaired.window.left, 1 )
check( "top defaulted", repaired.window.top, WARDROBE.Defaults.window.top )
check( "euro false honoured", repaired.button.visible, false )
check( "nothing at all is fine", #WARDROBE.Normalise( nil ).sets, 0 )

-- a save from before the Bridle went: its piece and its worn copy are dropped, the rest kept
local bridled = WARDROBE.Normalise( Save( { { name = "Rider", items = {
	{ slot = 21, name = "Bridle", data = "0x0345000259000099,0x00000000" },
	Entry( HEAD, items.helm ),
} } }, { worn = { [21] = "0x0345000259000099,0x00000000", [HEAD] = HELM } } ) )
check( "bridle piece dropped", #bridled.sets[1].items, 1 )
check( "the helm kept", bridled.sets[1].items[1].name, "Helm" )
check( "bridle worn copy dropped", bridled.worn[21], nil )
check( "other worn copies kept", bridled.worn[ HEAD ], HELM )
Boot( Save( { { name = "Rider", items = { { slot = 21, name = "Bridle", data = "" }, Entry( HEAD, items.helm ) } } } ), { worn = { [HEAD] = items.helm } } )
check( "loads with a saved bridle", WARDROBE.IsComplete( StatusOf() ), true )
WARDROBE.Window:Show()
check( "and the window draws", WARDROBE.Window.header.headline:GetText(), "Everything is on" )

---------------------------------------------------------------------------------------------------
section( "unload" )
---------------------------------------------------------------------------------------------------

Boot( Save{ { name = "Raid", items = { Entry( HEAD, items.helm ) } } } )
check( "equipment hooked", equipment.ItemEquipped ~= nil, true )
check( "bags hooked", backpack.ItemAdded ~= nil, true )

-- another plugin's handler on the same event must survive
local other = function() end
WARDROBE.AddCallback( backpack, "ItemMoved", other )

plugin.Unload()
check( "equip handler gone", equipment.ItemEquipped, nil )
check( "unequip handler gone", equipment.ItemUnequipped, nil )
check( "added handler gone", backpack.ItemAdded, nil )
check( "removed handler gone", backpack.ItemRemoved, nil )
local kept = backpack.ItemMoved
check( "other plugin's handler kept", kept == other or ( type( kept ) == "table" and #kept == 1 and kept[1] == other ), true )
check( "button hidden", WARDROBE.Button.window:IsVisible(), false )
check( "window hidden", WARDROBE.Window:IsVisible(), false )
check( "command removed", stub.command, nil )

---------------------------------------------------------------------------------------------------

print( string.format( "%d passed, %d failed (%s client)", passed, failed, euro and "euro" or "English" ) )

if failed > 0 then os.exit( 1 ) end
