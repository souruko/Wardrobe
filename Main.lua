---------------------------------------------------------------------------------------------------
-- Wardrobe - named equipment sets, put back on one click per piece
---------------------------------------------------------------------------------------------------
-- A set is the list of items for some or all equipment slots. Wardrobe compares each set with what
-- you wear and carry: when every missing piece is in the bags, its equip button holds the next one
-- and a click puts it on; when any piece is not reachable at all, the button equips nothing and the
-- window lists what has to be fetched first.
---------------------------------------------------------------------------------------------------

import "Turbine"
import "Turbine.Gameplay"
import "Turbine.UI"
import "Turbine.UI.Lotro"

-- load order: Constants declares WARDROBE, Utils is used by everything below it, Match by
-- Inventory, EquipButton (which defines the shared EquipSlot) by SetWindow
import "Wardrobe.Constants"
import "Wardrobe.Utils"
import "Wardrobe.Match"
import "Wardrobe.Inventory"
import "Wardrobe.Storage"
import "Wardrobe.EquipButton"
import "Wardrobe.SetWindow"
import "Wardrobe.OptionsPanel"

---------------------------------------------------------------------------------------------------
-- persistence (character scope: the item instances belong to the character)
---------------------------------------------------------------------------------------------------

local SAVE_KEY = "wardrobeSettings"

local euroClient = WARDROBE.IsEuroClient()

function WARDROBE.Save()

	local data = WARDROBE.DeepCopy( WARDROBE.Settings )

	if euroClient then
		data = WARDROBE.ConvertToEuro( data )
	end

	pcall( Turbine.PluginData.Save, Turbine.DataScope.Character, SAVE_KEY, data )

end

local function Clamp( value, low, high, fallback )
	value = tonumber( value )
	if value == nil then return fallback end
	if value < low then return low end
	if value > high then return high end
	return value
end

-- the table's values in key order, holes closed: a savefile can come back with "1", "2" keys
local function Ordered( list )

	local keys = {}

	if type( list ) ~= "table" then return {} end

	for key in pairs( list ) do
		if type( key ) == "number" then keys[ #keys + 1 ] = key end
	end

	table.sort( keys )

	local out = {}

	for i = 1, #keys do
		out[ #out + 1 ] = list[ keys[i] ]
	end

	return out

end

-- a euro savefile hands booleans back untouched; only a missing key falls to the default
local function Flag( value, fallback )
	if value == nil then return fallback end
	return value ~= false and value ~= "false"
end

-- Every field is converted on its own, so euro-client strings become numbers only where a number
-- belongs, and the item data string - "0x...,0x..." - is never put through tonumber.
function WARDROBE.Normalise( raw )

	raw = WARDROBE.NumberKeys( type( raw ) == "table" and raw or {} )

	local defaults = WARDROBE.Defaults
	local window = type( raw.window ) == "table" and raw.window or {}
	local button = type( raw.button ) == "table" and raw.button or {}

	local settings = {
		version  = defaults.version,
		window   = {
			left = Clamp( window.left, 0, 1, defaults.window.left ),
			top  = Clamp( window.top, 0, 1, defaults.window.top ),
		},
		button   = {
			left    = Clamp( button.left, 0, 1, defaults.button.left ),
			top     = Clamp( button.top, 0, 1, defaults.button.top ),
			visible = Flag( button.visible, defaults.button.visible ),
		},
		sets     = {},
	}

	local sets = Ordered( raw.sets )

	for s = 1, #sets do

		local set = sets[s]

		if type( set ) == "table" then

			local clean = { name = tostring( set.name or ( "Set " .. s ) ), items = {} }
			local seen = {}

			local items = Ordered( set.items )

			for i = 1, #items do

				local item = items[i]
				local slot = type( item ) == "table" and tonumber( item.slot ) or nil

				-- an unknown slot or a nameless item cannot be matched or shown; a slot named twice
				-- keeps its first item
				if slot ~= nil and WARDROBE.SlotByIndex[ slot ] ~= nil and not seen[ slot ]
					and item.name ~= nil and tostring( item.name ) ~= "" then

					seen[ slot ] = true

					clean.items[ #clean.items + 1 ] = {
						slot = slot,
						name = tostring( item.name ),
						data = type( item.data ) == "string" and item.data or "",
						icon = tonumber( item.icon ),
						background = tonumber( item.background ),
						quality = tonumber( item.quality ),
						-- marked to go into the shared storage (Storage.lua); only kept when true
						store = Flag( item.store, false ) or nil,
						-- legendary slots: take the worn item off before this one goes on; only kept when true
						takeOffFirst = Flag( item.takeOffFirst, false ) or nil,
					}

				end

			end

			-- what the button holds once the set is complete; the data stays text
			if type( set.finish ) == "table" and tonumber( set.finish.type ) ~= nil and set.finish.data ~= nil then
				clean.finish = { type = tonumber( set.finish.type ), data = tostring( set.finish.data ) }
				local images = set.finish.images
				if type( images ) == "table" and tonumber( images.icon ) ~= nil then
					clean.finish.images = { background = tonumber( images.background ),
						quality = tonumber( images.quality ), icon = tonumber( images.icon ) }
				end
			end

			-- the shared storage chest its marked pieces go into (Storage.lua)
			clean.chest = tonumber( set.chest )
			if set.chestName ~= nil and tostring( set.chestName ) ~= "" then clean.chestName = tostring( set.chestName ) end

			settings.sets[ #settings.sets + 1 ] = clean

		end

	end

	-- links: [item name] = { data, ... }. Names are keys here, so NumberKeys may have turned a
	-- numeric-looking one into a number; tostring puts it back.
	settings.links = {}

	if type( raw.links ) == "table" then
		for name, list in pairs( raw.links ) do
			local clean = {}
			local copies = Ordered( list )
			for i = 1, #copies do
				if type( copies[i] ) == "string" and copies[i] ~= "" and #clean < WARDROBE.MaxLinksPerName then
					clean[ #clean + 1 ] = copies[i]
				end
			end
			if #clean > 0 then settings.links[ tostring( name ) ] = clean end
		end
	end

	-- worn: [equipment slot] = the link data of the copy worn there (Inventory.lua)
	settings.worn = {}

	if type( raw.worn ) == "table" then
		for slot, data in pairs( raw.worn ) do
			slot = tonumber( slot )
			if slot ~= nil and WARDROBE.SlotByIndex[ slot ] ~= nil and WARDROBE.Instance( data ) ~= nil then
				settings.worn[ slot ] = data
			end
		end
	end

	-- storePace: the learned pace of a store run (Storage.lua)
	local pace = type( raw.storePace ) == "table" and raw.storePace or {}
	local limits = WARDROBE.StorePaceLimits
	settings.storePace = { gap = Clamp( pace.gap, limits.min, limits.max, limits.start ) }
	local floor = tonumber( pace.floor )
	if floor ~= nil and floor > limits.floorMax then
		-- learned wrongly (Wardrobe before the fix counted a slow answer as a refusal): start afresh
		settings.storePace.gap = limits.start
	elseif floor ~= nil and floor > 0 then
		settings.storePace.floor = floor
	end

	-- chests: the shared storage's chests as last read at a vault-keeper (Storage.lua)
	settings.chests = {}

	for _, chest in ipairs( Ordered( raw.chests ) ) do
		if type( chest ) == "table" and tonumber( chest.index ) ~= nil and chest.name ~= nil then
			settings.chests[ #settings.chests + 1 ] = { index = tonumber( chest.index ), name = tostring( chest.name ) }
		end
	end

	-- stored: [item name] = { { chest, art } } per copy the shared storage held when last open
	-- (Storage.lua). art is text and stays text.
	settings.stored = {}

	if type( raw.stored ) == "table" then
		for name, copies in pairs( raw.stored ) do
			local clean = {}
			for _, copy in ipairs( Ordered( copies ) ) do
				if type( copy ) == "table" and tonumber( copy.chest ) ~= nil then
					clean[ #clean + 1 ] = { chest = tonumber( copy.chest ), art = type( copy.art ) == "string" and copy.art or nil }
				end
			end
			if #clean > 0 then settings.stored[ tostring( name ) ] = clean end
		end
	end

	settings.selected = math.floor( Clamp( raw.selected, 1, math.max( 1, #settings.sets ), 1 ) )

	return settings

end

-- PluginData.Load is synchronous only while the plugin is loading
do
	local ok, raw = pcall( Turbine.PluginData.Load, Turbine.DataScope.Character, SAVE_KEY )
	WARDROBE.Settings = WARDROBE.Normalise( ok and raw or nil )
end

---------------------------------------------------------------------------------------------------
-- equipment and backpack
---------------------------------------------------------------------------------------------------

do
	local ok, equipment = pcall( function() return WARDROBE.LocalPlayer:GetEquipment() end )
	WARDROBE.Equipment = ok and equipment or nil

	local okBag, backpack = pcall( function() return WARDROBE.LocalPlayer:GetBackpack() end )
	WARDROBE.Backpack = okBag and backpack or nil
end

---------------------------------------------------------------------------------------------------
-- state: one snapshot of worn and carried items, scored against every set
---------------------------------------------------------------------------------------------------
-- WARDROBE.State = { snapshot, statuses = { [set index] = status }, active = set index or nil }
---------------------------------------------------------------------------------------------------

WARDROBE.State = nil

-- redraws without re-reading anything. which = "window", "button" or nil for both.
function WARDROBE.Redraw( which )

	if ( which == nil or which == "window" ) and WARDROBE.Window ~= nil then
		WARDROBE.Window:Update()
	end

	if ( which == nil or which == "button" ) and WARDROBE.Button ~= nil then
		WARDROBE.Button:Update()
	end

end

-- rescan: read the equipment and bags again. Without it the last snapshot is re-scored, which is
-- all an edit to a set needs.
function WARDROBE.Refresh( rescan )

	local snapshot = WARDROBE.State and WARDROBE.State.snapshot or nil

	if rescan or snapshot == nil then
		snapshot = WARDROBE.Snapshot( WARDROBE.Equipment, WARDROBE.Backpack )
		WARDROBE.CheckWorn( snapshot )
	end

	local statuses = {}

	for i = 1, #WARDROBE.Settings.sets do
		statuses[i] = WARDROBE.Status( WARDROBE.Settings.sets[i], snapshot )
	end

	WARDROBE.State = {
		snapshot = snapshot,
		statuses = statuses,
		active   = WARDROBE.ActiveSet( statuses ),
	}

	WARDROBE.Redraw()

end

function WARDROBE.Select( index )

	if WARDROBE.Settings.sets[ index ] == nil then return end

	WARDROBE.Settings.selected = index
	WARDROBE.Save()
	WARDROBE.Redraw()

end

-- moves the set at position from to position to (clamped to the list); the selected set stays
-- selected, wherever it ends up
function WARDROBE.MoveSetTo( from, to )

	local sets = WARDROBE.Settings.sets

	if sets[ from ] == nil then return end

	to = math.max( 1, math.min( #sets, math.floor( tonumber( to ) or from ) ) )

	if to == from then return end

	local selected = sets[ WARDROBE.Settings.selected ]
	local moved = table.remove( sets, from )
	table.insert( sets, to, moved )

	for i = 1, #sets do
		if sets[i] == selected then WARDROBE.Settings.selected = i end
	end

	WARDROBE.Save()
	WARDROBE.Refresh( false )

end

function WARDROBE.SetButtonVisible( visible )

	WARDROBE.Settings.button.visible = visible and true or false
	WARDROBE.Save()
	WARDROBE.Redraw()

	if WARDROBE.RenderOptions ~= nil then WARDROBE.RenderOptions() end

end

---------------------------------------------------------------------------------------------------
-- events
---------------------------------------------------------------------------------------------------
-- An equip fires on the equipment and on the bags, and sorting the bags fires a burst of moves, so
-- every event just re-arms one short timer. The equipment can also read back the old item for a
-- moment after ItemEquipped; the delay covers that too.
---------------------------------------------------------------------------------------------------

local SCAN_DELAY = 0.2

local function Rescan()
	WARDROBE.Refresh( true )
end

local function OnInventoryChanged()
	WARDROBE.After( "scan", SCAN_DELAY, Rescan )
end

-- the piece on the button just went on: take it off the buttons straight away, so a quick second
-- click cannot land on it before the re-read. Also tells the buttons an equip happened, which is
-- how they notice a click that used a different copy of a doubled item.
local function OnEquipped( sender, args )

	local item = args and args.Item or nil

	-- which copy went on: the one a Wardrobe button had loaded, if it was this piece
	local data = nil
	for _, holder in ipairs{ WARDROBE.Window, WARDROBE.Button } do
		local loaded = holder and holder.slot and holder.slot:LoadedData( item ) or nil
		if loaded ~= nil then data = loaded end
	end
	WARDROBE.NoteEquipped( args and tonumber( args.Index ), item, data )
	WARDROBE.Save()

	if WARDROBE.Window ~= nil then WARDROBE.Window.slot:Equipped( item ) end
	if WARDROBE.Button ~= nil then WARDROBE.Button.slot:Equipped( item ) end

	OnInventoryChanged()

end

-- the storage opening, closing or changing: chest names and what is stored where (Storage.lua).
-- Items come in bursts while a store run goes, so the read waits for them to settle.
local function OnStorageChanged()
	WARDROBE.After( "storageRead", 0.3, function()
		local chests = WARDROBE.ReadChests()
		local stored = WARDROBE.ReadStored()
		if chests or stored then WARDROBE.Save() end
		-- both: the on-screen panel shows a Store button only while the storage is open
		WARDROBE.Redraw()
	end )
end

local hooks = {
	{ WARDROBE.Equipment, "ItemEquipped",   OnEquipped },
	{ WARDROBE.Equipment, "ItemUnequipped", function( sender, args )
		WARDROBE.NoteUnequipped( args and tonumber( args.Index ) )
		OnInventoryChanged()
	end },
	{ WARDROBE.Backpack,  "ItemAdded",      OnInventoryChanged },
	{ WARDROBE.Backpack,  "ItemRemoved",    OnInventoryChanged },
	{ WARDROBE.Backpack,  "ItemMoved",      OnInventoryChanged },
	-- the shared storage opening or closing: the Store button and the chest names (Storage.lua)
	{ WARDROBE.SharedStorage(), "IsAvailableChanged", OnStorageChanged },
	{ WARDROBE.SharedStorage(), "ChestNameChanged",   OnStorageChanged },
	-- the names may come in only with the contents
	{ WARDROBE.SharedStorage(), "ItemsRefreshed",     OnStorageChanged },
	{ WARDROBE.SharedStorage(), "ItemAdded",          OnStorageChanged },
	-- a store run: an item arrived, or the server refused one (Storage.lua)
	{ WARDROBE.SharedStorage(), "ItemAdded",          function() WARDROBE.OnStoreArrived() end },
	{ Turbine.Chat,             "Received",           function( _, args ) WARDROBE.OnStoreChat( args ) end },
	{ WARDROBE.SharedStorage(), "ItemRemoved",        OnStorageChanged },
}

for i = 1, #hooks do
	WARDROBE.AddCallback( hooks[i][1], hooks[i][2], hooks[i][3] )
end

---------------------------------------------------------------------------------------------------
-- windows
---------------------------------------------------------------------------------------------------

WARDROBE.Window = WARDROBE.SetWindow.New()
WARDROBE.Button = WARDROBE.EquipButton.New()

WARDROBE.Refresh( true )

-- the equipment and bags can still be empty this early after a login
WARDROBE.After( "startup", 2, Rescan )

---------------------------------------------------------------------------------------------------
-- options panel
---------------------------------------------------------------------------------------------------

local optionsPanel = WARDROBE.CreateOptionsPanel()

if plugin ~= nil then
	plugin.GetOptionsPanel = function()
		return optionsPanel
	end
end

---------------------------------------------------------------------------------------------------
-- commands
---------------------------------------------------------------------------------------------------

local command = Turbine.ShellCommand()

local function Usage()
	Turbine.Shell.WriteLine( "Wardrobe v" .. WARDROBE.Version )
	Turbine.Shell.WriteLine( "  /wardrobe          - open or close the set window" )
	Turbine.Shell.WriteLine( "  /wardrobe button   - show or hide the floating equip button" )
	Turbine.Shell.WriteLine( "  /wardrobe debug    - print what the client reports for your gear" )
	Turbine.Shell.WriteLine( "  /wardrobe storage  - print the shared storage chests and what Store would move" )
	Turbine.Shell.WriteLine( "  /wardrobe unlink   - forget the items dropped on Wardrobe (they then equip by right-click)" )
	Turbine.Shell.WriteLine( "  /wardrobe help     - this list" )
end

local function Debug()

	local line = Turbine.Shell.WriteLine

	line( "Wardrobe debug v" .. WARDROBE.Version )

	local function Describe( where, index, item )
		local data = WARDROBE.ItemData( item )
		line( "  " .. where .. "[" .. index .. "] " .. tostring( WARDROBE.ItemName( item ) )
			.. " -> " .. ( data ~= "" and data or "no data" ) )
	end

	local equipment = WARDROBE.Equipment

	if equipment == nil then
		line( "  no equipment object" )
	else
		for index = 1, equipment:GetSize() do
			local ok, item = pcall( function() return equipment:GetItem( index ) end )
			if ok and item ~= nil then Describe( "worn", index, item ) end
		end
	end

	-- a few bag items are enough to see whether undragged items carry data
	local backpack = WARDROBE.Backpack
	local shown = 0

	if backpack == nil then
		line( "  no backpack object" )
	else
		for index = 1, backpack:GetSize() do
			local ok, item = pcall( function() return backpack:GetItem( index ) end )
			if ok and item ~= nil and shown < 5 then
				Describe( "bags", index, item )
				shown = shown + 1
			end
		end
	end

	local linked = 0
	for _ in pairs( WARDROBE.Settings.links ) do linked = linked + 1 end
	line( "  linked item names: " .. linked )

	local state = WARDROBE.State

	for i = 1, #WARDROBE.Settings.sets do
		local status = state and state.statuses[i]
		line( "  set " .. i .. " " .. WARDROBE.Settings.sets[i].name .. ": " .. WARDROBE.Summary( status ) )
	end

	-- the legendary take-off decision for the selected set
	local class = nil
	pcall( function() class = WARDROBE.LocalPlayer:GetClass() end )
	local legendary = WARDROBE.LegendarySlots()
	line( "  class " .. tostring( class ) .. ", legendary slots " .. table.concat( legendary, " + " ) )

	local selected = state and state.statuses[ WARDROBE.Settings.selected ]
	if selected ~= nil then
		for _, s in ipairs{ 16, 18, 20 } do
			local record = selected.bySlot[ s ]
			local worn = WARDROBE.Equipment and WARDROBE.Equipment:GetItem( s )
			local link = "-"
			if record ~= nil then
				local _, _, how = WARDROBE.LocateLinked( record.entry.data, record.entry.name, state.snapshot )
				link = how
				-- what tells the copies apart: the resolved item and every same-named one
				if WARDROBE.Instance( record.entry.data ) ~= nil then
					line( "    link resolves to: " .. tostring( WARDROBE.Fingerprint( WARDROBE.LinkedBagItem( record.entry.data ) ) ) )
					for _, candidate in ipairs( state.snapshot and state.snapshot.pool or {} ) do
						if candidate.name == record.entry.name then
							line( "    " .. candidate.where .. " " .. candidate.index .. ": " .. tostring( WARDROBE.Fingerprint( candidate.item ) ) )
						end
					end
				end
			end
			line( "  slot " .. s .. ": set " .. ( record and ( tostring( record.entry.name ) .. " (" .. tostring( record.state ) .. ")" ) or "-" )
				.. ", worn " .. tostring( worn and WARDROBE.ItemName( worn ) ) .. ", " .. link )
		end
		line( "  last drop onto a worn slot: " .. tostring( WARDROBE.lastDrop ) )
		line( "  next " .. tostring( selected.next and selected.next.entry.slot )
			.. ", take off " .. tostring( selected.takeOff and selected.takeOff.slot ) )
	end

	-- the complete button of the selected set: what is stored, and what its quickslot holds
	local set = WARDROBE.Settings.sets[ WARDROBE.Settings.selected ]
	if set ~= nil then
		local finish = set.finish
		line( "  complete button stored: " .. ( finish and ( "type " .. tostring( finish.type ) .. ", data " .. tostring( finish.data ) ) or "none (picture)" ) )
		local slot = WARDROBE.Button and WARDROBE.Button.slot
		local quickslot = slot and slot.finishSlot
		if quickslot ~= nil then
			local x, y = quickslot:GetPosition()
			local w, h = quickslot:GetSize()
			local held = "nothing"
			pcall( function()
				local shortcut = quickslot:GetShortcut()
				if shortcut ~= nil then held = "type " .. tostring( shortcut:GetType() ) .. ", data " .. tostring( shortcut:GetData() ) end
			end )
			line( "  complete quickslot: visible " .. tostring( quickslot:IsVisible() ) .. ", at " .. x .. "," .. y
				.. " size " .. w .. "x" .. h .. ", holds " .. held
				.. "; picture visible " .. tostring( slot.art:IsVisible() ) )
		end
	end

end

local subcommands = {
	[""]   = function() WARDROBE.Window:Toggle() end,
	show   = function() WARDROBE.Window:Show() end,
	button = function()
		WARDROBE.SetButtonVisible( not WARDROBE.Settings.button.visible )
		Turbine.Shell.WriteLine( "Wardrobe: equip button " .. ( WARDROBE.Settings.button.visible and "shown" or "hidden" ) .. "." )
	end,
	debug  = Debug,
	unlink = function()
		WARDROBE.Settings.links = {}
		WARDROBE.Save()
		WARDROBE.Refresh( false )
		Turbine.Shell.WriteLine( "Wardrobe: forgot every dropped item." )
	end,
	storage = function()
		local line = Turbine.Shell.WriteLine
		local count, answers = WARDROBE.ProbeChests()
		line( "Wardrobe storage: shared storage " .. ( WARDROBE.StorageOpen() and "open" or "closed" ) .. ", " .. count .. " chests" )
		for index = 0, count do
			line( "  GetChestName(" .. index .. ") = " .. tostring( answers[ index ] ) )
		end
		for i, chest in ipairs( WARDROBE.Settings.chests ) do
			line( "  known chest " .. i .. ": index " .. chest.index .. ", " .. chest.name )
		end

		local set = WARDROBE.Settings.sets[ WARDROBE.Settings.selected ]
		if set ~= nil then
			local chest = WARDROBE.SetChest( set )
			line( "  " .. set.name .. " stores into " .. ( chest and ( chest.name .. " (index " .. chest.index .. ")" ) or "no chest" ) )
			local state = WARDROBE.State
			local plan = WARDROBE.StorePlan( set, state and state.statuses[ WARDROBE.Settings.selected ], state and state.snapshot )
			for _, move in ipairs( plan.moves ) do line( "  would move " .. move.entry.name .. " (" .. move.data .. ")" ) end
			for _, skip in ipairs( plan.skipped ) do line( "  would skip " .. skip.entry.name .. ": " .. skip.reason ) end
			local status = state and state.statuses[ WARDROBE.Settings.selected ]
			for _, entry in ipairs( status and status.missingList or {} ) do
				line( "  missing " .. entry.name .. ": " .. tostring( WARDROBE.StoredChest( entry, set ) or "not in the shared storage" ) )
			end
		end
	end,
	help   = Usage,
}

function command:Execute( cmd, args )

	local name = string.lower( string.match( args or "", "^%s*(%S*)" ) or "" )
	local handler = subcommands[ name ]

	if handler == nil then
		Usage()
		return
	end

	local ok, err = pcall( handler )

	if not ok then
		Turbine.Shell.WriteLine( "Wardrobe: " .. tostring( err ) )
	end

end

function command:GetHelp()
	return "Wardrobe -- /wardrobe help for the command list"
end

-- a reload can leave the previous registration behind, so AddCommand is allowed to fail
do
	local ok, err = pcall( Turbine.Shell.AddCommand, "wardrobe", command )
	if not ok then
		Turbine.Shell.WriteLine( "Wardrobe: /wardrobe unavailable (" .. tostring( err ) .. ")" )
	end
end

---------------------------------------------------------------------------------------------------
-- shutdown: both windows are top level and survive a /plugins refresh unless torn down
---------------------------------------------------------------------------------------------------

if plugin ~= nil then
	plugin.Unload = function()

		for i = 1, #hooks do
			WARDROBE.RemoveCallback( hooks[i][1], hooks[i][2], hooks[i][3] )
		end

		WARDROBE.Window:Dispose()
		WARDROBE.Button:Dispose()
		WARDROBE.DisposeTimers()

		pcall( Turbine.Shell.RemoveCommand, command )

	end
end

Turbine.Shell.WriteLine( "Wardrobe v" .. WARDROBE.Version .. " loaded. /wardrobe to open." )
