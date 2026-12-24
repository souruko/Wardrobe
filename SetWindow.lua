---------------------------------------------------------------------------------------------------
-- Wardrobe - the set window: sets on the left, the selected set as a paperdoll on the right
---------------------------------------------------------------------------------------------------
-- Every change is saved and applied at once; there is no Apply button.
--
-- Each slot cell is coloured by where its item is now: green worn, yellow in the bags, red missing,
-- grey not part of the set. Dropping an item from the bags or the character panel onto a cell puts it
-- in that slot (and links it, see Match.lua); right-clicking a cell takes the slot out of the set.
--
-- An item that is on the character or in the bags is drawn with the game's own ItemControl, which is
-- always the right art; the stored icon id is only the fallback for a missing item.
--
-- The slots are laid out like the game's character window: jewellery down the left, armour down
-- the right, weapons and tools along the bottom. Where the portrait would be, the middle shows the
-- hovered slot's details - or the set's, when no slot is hovered.
--
-- Under the grid sit the equip button and, when the set is blocked, the list of missing items.
--
-- Beside each slot of the set is a checkbox: ticked pieces go into the shared storage when Store is
-- clicked, into the chest picked for the set in the left column (Storage.lua).
---------------------------------------------------------------------------------------------------

WARDROBE.SetWindow = {}

local FONT       = Turbine.UI.Lotro.Font.Verdana12
local PAD        = 14
local TOP        = 40
local LEFT_W     = 170
local RIGHT_X    = PAD + LEFT_W + 16
local RIGHT_W    = 396
local ICON       = 40    -- a slot cell: its frame, the item art inside
local STEP       = 44    -- cell pitch down the side columns
local BOTTOM_STEP = 48   -- cell pitch along the weapon row
local COLS_TOP   = TOP + 22
local SIDE_ROWS  = 8
local WEAPON_Y   = COLS_TOP + SIDE_ROWS * STEP + 6
local INFO_X     = RIGHT_X + ICON + 12
local INFO_W     = RIGHT_W - 2 * ( ICON + 12 )
local ROW_H      = 22
local LINE_H     = 16
local MAX_MISSING_LINES = 12
local WIDTH      = RIGHT_X + RIGHT_W + PAD

local CONFIRM_SECONDS = 3

-- the stored art of a missing item: { background, quality, icon } layers, or nothing for nil
local function ShowStoredArt( layers, images )
	for name, layer in pairs( layers ) do
		local id = images and tonumber( images[ name ] ) or nil
		if id ~= nil then
			pcall( function() layer:SetBackground( id ) end )
			layer:SetVisible( true )
		else
			pcall( function() layer:SetBackground( nil ) end )
			layer:SetVisible( false )
		end
	end
end

local function Text( parent, text, left, top, width, height, font )

	local label = Turbine.UI.Label()
	label:SetParent( parent )
	label:SetPosition( left, top )
	label:SetSize( width, height or 20 )
	label:SetFont( font or FONT )
	label:SetTextAlignment( Turbine.UI.ContentAlignment.MiddleLeft )
	label:SetText( text )
	label:SetMouseVisible( false )

	return label

end

local function Button( parent, text, left, top, width, onClick )

	local button = Turbine.UI.Lotro.Button()
	button:SetParent( parent )
	button:SetPosition( left, top )
	button:SetSize( width, 20 )
	button:SetText( text )
	button.Click = onClick

	return button

end

-- the next free "Set N" name
local function NewSetName()

	local taken = {}

	for i = 1, #WARDROBE.Settings.sets do
		taken[ WARDROBE.Settings.sets[i].name ] = true
	end

	local n = #WARDROBE.Settings.sets + 1

	while taken[ "Set " .. n ] do n = n + 1 end

	return "Set " .. n

end

function WARDROBE.SetWindow.New()

	local self = {}

	local window = Turbine.UI.Lotro.Window()
	window:SetText( "Wardrobe" )
	window:SetSize( WIDTH, 460 )
	window:SetVisible( false )
	self.window = window

	-- Escape closes it, as it does the game's own windows
	window:SetWantsKeyEvents( true )
	window.KeyDown = function( _, args )
		if args ~= nil and args.Action == Turbine.UI.Lotro.Action.Escape then
			window:SetVisible( false )
		end
	end

	do
		local position = WARDROBE.Settings.window
		local left, top = WARDROBE.RatioToPixel( position.left, position.top )
		left, top = WARDROBE.ClampToScreen( left, top, WIDTH, 460 )
		window:SetPosition( left, top )
	end

	-- dragging fires this continuously; the save waits until the window has settled
	window.PositionChanged = function()
		WARDROBE.After( "windowPosition", 0.5, function()
			local left, top = window:GetPosition()
			WARDROBE.Settings.window.left, WARDROBE.Settings.window.top = WARDROBE.PixelToRatio( left, top )
			WARDROBE.Save()
		end )
	end

	local function Sets() return WARDROBE.Settings.sets end
	local function Selected() return Sets()[ WARDROBE.Settings.selected ] end

	-- the set's items changed: save, re-score against the snapshot already taken, redraw
	local function Changed()
		WARDROBE.Save()
		WARDROBE.Refresh( false )
	end

	local dynamic = {}   -- list rows, rebuilt on every render

	local function Track( control )
		dynamic[ #dynamic + 1 ] = control
		return control
	end

	local function ClearDynamic()
		for i = 1, #dynamic do
			dynamic[i].MouseClick = nil
			dynamic[i]:SetVisible( false )
			dynamic[i]:SetParent( nil )
		end
		dynamic = {}
		self.rows = {}
	end

	---------------------------------------------------------------------------------------------------
	-- left: the set list and its buttons
	---------------------------------------------------------------------------------------------------

	Text( window, "Sets", PAD, TOP, LEFT_W )

	-- two-click buttons: the first click arms them, the second within a few seconds acts
	local armed = nil

	local function Disarm()
		armed = nil
		WARDROBE.Cancel( "confirm" )
		if self.deleteButton ~= nil then self.deleteButton:SetText( "Delete set" ) end
		if self.updateButton ~= nil then self.updateButton:SetText( "Update from worn gear" ) end
	end

	local function Arm( which, button, text )
		Disarm()
		armed = which
		button:SetText( text )
		WARDROBE.After( "confirm", CONFIRM_SECONDS, Disarm )
	end

	self.newButton = Button( window, "New from worn gear", PAD, 0, LEFT_W, function()

		Disarm()

		local items = WARDROBE.KeepLinks( WARDROBE.CaptureWorn( WARDROBE.Equipment ), nil )
		local sets = Sets()

		sets[ #sets + 1 ] = { name = NewSetName(), items = items }
		WARDROBE.Settings.selected = #sets

		if #items == 0 then
			Turbine.Shell.WriteLine( "Wardrobe: nothing is worn, so the new set is empty. Drop items onto its slots." )
		end

		Changed()

	end )

	self.updateButton = Button( window, "Update from worn gear", PAD, 0, LEFT_W, function()

		local set = Selected()
		if set == nil then return end

		if armed ~= "update" then
			Arm( "update", self.updateButton, "Overwrite " .. set.name .. "?" )
			return
		end

		Disarm()
		-- dragged-on pieces keep their link while the same copy is still worn
		set.items = WARDROBE.KeepStoreMarks( WARDROBE.KeepLinks( WARDROBE.CaptureWorn( WARDROBE.Equipment ), set ), set )
		Changed()

	end )

	self.deleteButton = Button( window, "Delete set", PAD, 0, LEFT_W, function()

		local set = Selected()
		if set == nil then return end

		if armed ~= "delete" then
			Arm( "delete", self.deleteButton, "Really delete?" )
			return
		end

		Disarm()

		table.remove( Sets(), WARDROBE.Settings.selected )

		if WARDROBE.Settings.selected > #Sets() then
			WARDROBE.Settings.selected = math.max( 1, #Sets() )
		end

		Changed()

	end )

	-- back to the default complete button (the set's main-hand piece)
	self.finishButton = Button( window, "Reset complete button", PAD, 0, LEFT_W, function()
		local set = Selected()
		if set == nil then return end
		set.finish = nil
		Changed()
	end )

	local HALF_W = math.floor( ( LEFT_W - 4 ) / 2 )
	self.upButton = Button( window, "Move up", PAD, 0, HALF_W, function()
		WARDROBE.MoveSet( WARDROBE.Settings.selected, -1 )
	end )
	self.downButton = Button( window, "Move down", PAD + LEFT_W - HALF_W, 0, HALF_W, function()
		WARDROBE.MoveSet( WARDROBE.Settings.selected, 1 )
	end )

	local nameLabel = Text( window, "Name", PAD, 0, LEFT_W )

	local nameBox = Turbine.UI.Lotro.TextBox()
	nameBox:SetParent( window )
	nameBox:SetPosition( PAD, 0 )
	nameBox:SetSize( LEFT_W, 20 )
	nameBox:SetFont( FONT )
	nameBox:SetMultiline( false )
	self.nameBox = nameBox

	local nameGuard = false

	nameBox.TextChanged = function()

		if nameGuard then return end

		local set = Selected()
		if set == nil then return end

		set.name = nameBox:GetText()
		WARDROBE.Save()

		if self.rows ~= nil and self.rows[ WARDROBE.Settings.selected ] ~= nil then
			self.rows[ WARDROBE.Settings.selected ]:SetText( " " .. set.name )
		end

		-- only the floating button: a full render would rewrite the box mid-typing
		WARDROBE.Redraw( "button" )

	end

	self.buttonToggle = Button( window, "", PAD, 0, LEFT_W, function()
		WARDROBE.SetButtonVisible( not WARDROBE.Settings.button.visible )
	end )

	-- shared storage: the set's chest, and the button that moves the ticked pieces there
	local storageLabel = Text( window, "Shared storage chest", PAD, 0, LEFT_W )

	local function Cycle( delta )
		local set = Selected()
		if set == nil then return end
		WARDROBE.CycleChest( set, delta )
		WARDROBE.Save()
		WARDROBE.Redraw( "window" )
	end

	self.chestPrev = Button( window, "<", PAD, 0, 24, function() Cycle( -1 ) end )
	self.chestNext = Button( window, ">", PAD + LEFT_W - 24, 0, 24, function() Cycle( 1 ) end )

	local chestLabel = Text( window, "", PAD + 28, 0, LEFT_W - 56 )
	chestLabel:SetTextAlignment( Turbine.UI.ContentAlignment.MiddleCenter )
	self.chestLabel = chestLabel

	self.storeButton = Button( window, "", PAD, 0, LEFT_W, function()
		WARDROBE.StoreSet( WARDROBE.Settings.selected )
		WARDROBE.Redraw( "window" )
	end )

	local storeNote = Text( window, "", PAD, 0, LEFT_W, 64 )
	storeNote:SetTextAlignment( Turbine.UI.ContentAlignment.TopLeft )
	storeNote:SetMultiline( true )
	self.storeNote = storeNote

	---------------------------------------------------------------------------------------------------
	-- right: the paperdoll
	---------------------------------------------------------------------------------------------------

	local header = Text( window, "", RIGHT_X, TOP, RIGHT_W )
	self.header = header

	self.cells = {}

	for s = 1, #WARDROBE.Slots do

		local slotInfo = WARDROBE.Slots[s]
		local index = slotInfo.index

		local cell = { slot = index }

		local left, top

		if slotInfo.area == "left" then
			left, top = RIGHT_X, COLS_TOP + ( slotInfo.pos - 1 ) * STEP
		elseif slotInfo.area == "right" then
			left, top = RIGHT_X + RIGHT_W - ICON, COLS_TOP + ( slotInfo.pos - 1 ) * STEP
		else
			local rowWidth = 5 * BOTTOM_STEP - ( BOTTOM_STEP - ICON )
			left = RIGHT_X + math.floor( ( RIGHT_W - rowWidth ) / 2 ) + ( slotInfo.pos - 1 ) * BOTTOM_STEP
			top = WEAPON_Y
		end

		local box = Turbine.UI.Control()
		box:SetParent( window )
		box:SetPosition( left, top )
		box:SetSize( ICON, ICON )
		box:SetAllowDrop( true )
		cell.box = box

		local frame = Turbine.UI.Control()
		frame:SetParent( box )
		frame:SetSize( 40, 40 )
		frame:SetBackColor( WARDROBE.Colors.none )
		frame:SetMouseVisible( false )
		cell.frame = frame

		-- the dark backing and the stored art of a missing item are separate controls, as on the
		-- equip button: an AlphaBlend picture on a control that also has a back colour drew nothing
		-- in game. The art is the item's background, quality frame and icon, stacked in that order.
		local backing = Turbine.UI.Control()
		backing:SetParent( frame )
		backing:SetPosition( 4, 4 )
		backing:SetSize( WARDROBE.IconSize, WARDROBE.IconSize )
		backing:SetBackColor( WARDROBE.Colors.iconBg )
		backing:SetMouseVisible( false )

		cell.art = {}
		for _, name in ipairs( { "background", "quality", "icon" } ) do
			local layer = Turbine.UI.Control()
			layer:SetParent( backing )
			layer:SetSize( WARDROBE.IconSize, WARDROBE.IconSize )
			layer:SetMouseVisible( false )
			-- a game icon has to blend with the dark backing, not punch through it (LootLogs/LootRow.lua)
			layer:SetBlendMode( Turbine.UI.BlendMode.AlphaBlend )
			layer:SetVisible( false )
			cell.art[ name ] = layer
		end
		cell.icon = cell.art.icon

		-- native size, centred: forcing an ItemControl smaller clips its art (ItemAssist/SlotWindow.lua).
		-- Mouse-invisible, so the item can be neither dragged out of the cell nor used from it.
		local itemControl = Turbine.UI.Lotro.ItemControl()
		local itemWidth, itemHeight = itemControl:GetSize()
		if ( tonumber( itemWidth ) or 0 ) <= 0 or ( tonumber( itemHeight ) or 0 ) <= 0 then
			itemWidth, itemHeight = WARDROBE.SlotSize, WARDROBE.SlotSize
			itemControl:SetSize( itemWidth, itemHeight )
		end
		itemControl:SetParent( frame )
		itemControl:SetPosition( math.floor( ( 40 - itemWidth ) / 2 ), math.floor( ( 40 - itemHeight ) / 2 ) )
		itemControl:SetMouseVisible( false )
		itemControl:SetVisible( false )
		cell.itemControl = itemControl

		-- an orange corner: this piece shares its name with another in the set and has not been
		-- dragged onto its own slot yet (Inventory.lua, WARDROBE.NeedsLink)
		local marker = Turbine.UI.Control()
		marker:SetParent( box )
		marker:SetPosition( ICON - 10, 0 )
		marker:SetSize( 10, 10 )
		marker:SetBackColor( WARDROBE.Colors.link )
		marker:SetMouseVisible( false )
		marker:SetVisible( false )
		cell.marker = marker

		-- ticked: this piece goes into the shared storage with Store. Beside the cell, on the side
		-- facing the middle, or under it in the weapon row.
		local storeBox = Turbine.UI.Lotro.CheckBox()
		storeBox:SetParent( window )
		storeBox:SetSize( 16, 16 )
		if slotInfo.area == "left" then
			storeBox:SetPosition( left + ICON + 2, top + 12 )
		elseif slotInfo.area == "right" then
			storeBox:SetPosition( left - 18, top + 12 )
		else
			storeBox:SetPosition( left + 12, top + ICON + 2 )
		end
		storeBox:SetVisible( false )
		cell.storeBox = storeBox

		storeBox.CheckedChanged = function()
			if cell.guard then return end
			local set = Selected()
			local entry = set and select( 2, WARDROBE.FindEntry( set, index ) ) or nil
			if entry == nil then return end
			entry.store = storeBox:IsChecked() and true or nil
			Changed()
		end

		box.MouseEnter = function()
			self.hovered = cell
			self:RenderInfo()
		end

		box.MouseLeave = function()
			if self.hovered == cell then
				self.hovered = nil
				self:RenderInfo()
			end
		end

		box.DragDrop = function( sender, args )

			-- the item stays where it was dragged from
			pcall( function() args.DragDropInfo:SetSuccessful( false ) end )

			local set = Selected()

			if set == nil then
				Turbine.Shell.WriteLine( "Wardrobe: make a set first." )
				return
			end

			local shortcut = nil
			pcall( function() shortcut = args.DragDropInfo:GetShortcut() end )

			local entry, reason = WARDROBE.EntryFromShortcut( index, shortcut )

			if entry == nil then
				Turbine.Shell.WriteLine( "Wardrobe: " .. reason .. "." )
				return
			end

			-- the same item in another slot of this set is moved here, not doubled
			local instance = WARDROBE.Instance( entry.data )

			if instance ~= nil then
				for i = #set.items, 1, -1 do
					local other = set.items[i]
					if other.slot ~= index and WARDROBE.Instance( other.data ) == instance then
						table.remove( set.items, i )
					end
				end
			end

			WARDROBE.Link( entry.name, entry.data )
			WARDROBE.SetEntry( set, entry )

			-- if this slot wears an item of that name: is the dropped copy that one? (Inventory.lua)
			local dropped = nil
			pcall( function() dropped = shortcut:GetItem() end )
			local which = WARDROBE.NoteDropped( index, entry, dropped )
			WARDROBE.lastDrop = which

			Turbine.Shell.WriteLine( "Wardrobe: " .. entry.name .. " linked to " .. WARDROBE.SlotLabel( index ) .. " of " .. set.name
				.. ( which and ( " (" .. which .. ")" ) or "" ) .. "." )
			Changed()

		end

		box.MouseClick = function( sender, args )
			if args.Button ~= Turbine.UI.MouseButton.Right then return end
			local set = Selected()
			if set ~= nil and WARDROBE.ClearEntry( set, index ) then
				Changed()
			end
		end

		self.cells[ #self.cells + 1 ] = cell

	end

	local gridBottom = WEAPON_Y + ICON + 18   -- the weapon row's checkboxes sit under it

	---------------------------------------------------------------------------------------------------
	-- middle: details of the hovered slot, or of the set
	---------------------------------------------------------------------------------------------------

	local info = Turbine.UI.Control()
	info:SetParent( window )
	info:SetPosition( INFO_X, COLS_TOP )
	info:SetSize( INFO_W, SIDE_ROWS * STEP - 4 )
	info:SetMouseVisible( false )

	local infoTitle = Text( info, "", 10, 10, INFO_W - 20, 20 )
	infoTitle:SetForeColor( WARDROBE.Colors.dim )

	local infoName = Text( info, "", 10, 32, INFO_W - 20, 40, Turbine.UI.Lotro.Font.Verdana16 )
	infoName:SetTextAlignment( Turbine.UI.ContentAlignment.TopLeft )
	infoName:SetMultiline( true )

	local infoState = Text( info, "", 10, 78, INFO_W - 20, 20 )

	local infoHint = Text( info, "", 10, 104, INFO_W - 20, 200 )
	infoHint:SetTextAlignment( Turbine.UI.ContentAlignment.TopLeft )
	infoHint:SetMultiline( true )
	infoHint:SetForeColor( WARDROBE.Colors.dim )

	self.info = { title = infoTitle, name = infoName, state = infoState, hint = infoHint }

	local STATE_TEXT = {
		worn     = { "Worn", WARDROBE.Colors.worn },
		inBags   = { "In your bags", WARDROBE.Colors.inBags },
		missing  = { "Not worn and not in your bags", WARDROBE.Colors.missing },
	}

	function self:RenderInfo()

		local set, status = self.shownSet, self.shownStatus
		local cell = self.hovered

		if cell == nil then

			infoTitle:SetText( set and "Set" or "" )
			infoName:SetText( set and tostring( set.name ) or "No set selected" )

			if status ~= nil and status.total > 0 then
				infoState:SetText( status.worn .. " worn, " .. status.inBags .. " in bags, " .. status.missing .. " missing" )
				infoState:SetForeColor( WARDROBE.SummaryColor( status ) )
			else
				infoState:SetText( "" )
			end

			infoHint:SetText( "Hover a slot for its details.\n\nDrop an item from your bags or the character window on a slot to put it in this set.\n\nRight-click a slot to take it out of the set.\n\nTick the box beside a slot to have Store move that piece into your shared storage." )
			return

		end

		infoTitle:SetText( WARDROBE.SlotLabel( cell.slot ) )

		local entry = set and select( 2, WARDROBE.FindEntry( set, cell.slot ) ) or nil

		if entry == nil then
			infoName:SetText( "Not part of this set" )
			infoState:SetText( "" )
			infoHint:SetText( set and "Drop an item here to add this slot to the set." or "" )
			return
		end

		infoName:SetText( tostring( entry.name ) )

		local record = status and status.bySlot[ cell.slot ] or nil
		local stateText = record and STATE_TEXT[ record.state ] or nil

		infoState:SetText( stateText and stateText[1] or "" )
		infoState:SetForeColor( stateText and stateText[2] or WARDROBE.Colors.dim )

		local hints = {}

		if record ~= nil and record.state == WARDROBE.STATE_MISSING then
			local chest = WARDROBE.StoredChest( entry, set )
			if chest ~= nil then
				hints[ #hints + 1 ] = "In your shared storage: " .. chest .. ". Take it out into your bags - the set stays blocked until then."
			else
				hints[ #hints + 1 ] = "Fetch it into your bags - the set stays blocked until then."
			end
		end

		local snapshot = WARDROBE.State and WARDROBE.State.snapshot

		if WARDROBE.CarriesOtherCopy( set, entry, snapshot ) then
			hints[ #hints + 1 ] = "You carry another item with this name, such as an old legendary. By name Wardrobe cannot tell which one belongs to the set, so it may take the other for this piece. Drag this exact copy onto this slot once."
		elseif WARDROBE.NeedsLink( set, entry ) then
			hints[ #hints + 1 ] = "Another piece in this set has the same name, so Wardrobe cannot tell the two apart in your bags. It still works, but the button can stick after the first - then move the mouse off it for a moment. Dragging this copy onto this slot once avoids that."
		end

		if status ~= nil and status.takeOff ~= nil and status.takeOff.slot == cell.slot then
			hints[ #hints + 1 ] = "Next: " .. status.takeOff.name .. " comes off first, so this piece goes into the right slot."
		end

		if WARDROBE.StoreNeedsLink( entry ) then
			hints[ #hints + 1 ] = "Ticked for storing, but Wardrobe cannot move it yet: drag this item onto this slot once."
		elseif entry.store then
			hints[ #hints + 1 ] = "Ticked: Store moves it into your shared storage, worn or from your bags."
		end

		hints[ #hints + 1 ] = "Right-click to take this slot out of the set."

		infoHint:SetText( table.concat( hints, "\n\n" ) )

	end

	---------------------------------------------------------------------------------------------------
	-- bottom: the equip button, what it holds, and what is missing
	---------------------------------------------------------------------------------------------------

	self.slot = WARDROBE.EquipSlot.New( window, RIGHT_X, 0 )

	local statusLine = Text( window, "", RIGHT_X + 48, 0, RIGHT_W - 48 )
	local nextLine   = Text( window, "", RIGHT_X + 48, 0, RIGHT_W - 48 )
	nextLine:SetForeColor( WARDROBE.Colors.dim )

	local missingText = Text( window, "", RIGHT_X, 0, RIGHT_W, LINE_H )
	missingText:SetTextAlignment( Turbine.UI.ContentAlignment.TopLeft )
	missingText:SetMultiline( true )

	---------------------------------------------------------------------------------------------------
	-- render
	---------------------------------------------------------------------------------------------------

	local function RenderCell( cell, set, status )

		local record = status and status.bySlot[ cell.slot ] or nil
		local entry = set and select( 2, WARDROBE.FindEntry( set, cell.slot ) ) or nil
		if entry == nil then
			cell.frame:SetBackColor( WARDROBE.Colors.none )
			cell.itemControl:SetVisible( false )
			ShowStoredArt( cell.art, nil )
			cell.marker:SetVisible( false )
			cell.storeBox:SetVisible( false )
			return false
		end

		-- only when different: SetChecked may fire CheckedChanged
		cell.storeBox:SetVisible( true )
		if ( cell.storeBox:IsChecked() and true or false ) ~= ( entry.store == true ) then
			cell.guard = true
			cell.storeBox:SetChecked( entry.store == true )
			cell.guard = false
		end

		local repaired = false
		local color = WARDROBE.Colors.none

		if record ~= nil then
			color = WARDROBE.Colors[ record.state ] or color
		end

		cell.frame:SetBackColor( color )

		local live = record and record.candidate and record.candidate.item or nil

		if live ~= nil then

			ShowStoredArt( cell.art, nil )
			cell.itemControl:SetItem( live )
			cell.itemControl:SetVisible( true )

			-- keep the stored art right for when the item is not around
			repaired = WARDROBE.StoreEntryImages( entry, live )

		else

			cell.itemControl:SetVisible( false )

			ShowStoredArt( cell.art, WARDROBE.EntryImages( entry ) )

		end


		cell.marker:SetVisible( WARDROBE.NeedsLink( set, entry, WARDROBE.State and WARDROBE.State.snapshot )
			or WARDROBE.StoreNeedsLink( entry ) )

		return repaired

	end

	local function RenderBottom( set, status, top )

		self.slot.frame:SetTop( top )
		statusLine:SetTop( top + 2 )
		nextLine:SetTop( top + 20 )

		self.slot:Update( set and status or nil )

		statusLine:SetText( set and WARDROBE.Summary( status ) or "Make a set from what you wear, or drop items on it." )
		statusLine:SetForeColor( WARDROBE.SummaryColor( status ) )

		local next_ = status and status.next or nil

		if set == nil then
			nextLine:SetText( "" )
		elseif status.missing > 0 then
			nextLine:SetText( "Not worn and not in your bags - fetch these first:" )
		elseif status.takeOff ~= nil then
			nextLine:SetText( "Next: take off " .. tostring( status.takeOff.name ) .. " (" .. WARDROBE.SlotLabel( status.takeOff.slot ) .. ")" )
		elseif next_ ~= nil then
			local text = "Next: " .. tostring( next_.entry.name ) .. " (" .. WARDROBE.SlotLabel( next_.entry.slot ) .. ")"
			nextLine:SetText( text )
		elseif status ~= nil and status.total > 0 then
			nextLine:SetText( "Everything in this set is on." )
		else
			nextLine:SetText( "Drop items onto the slots above." )
		end

		local lines = {}

		-- where: also name the shared storage chest a piece is in
		local function List( entries, room, where )
			for i = 1, #entries do
				if i == room and #entries > room then
					lines[ #lines + 1 ] = "... and " .. ( #entries - i + 1 ) .. " more"
					break
				end
				local chest = where and WARDROBE.StoredChest( entries[i], set ) or nil
				lines[ #lines + 1 ] = WARDROBE.SlotLabel( entries[i].slot ) .. ": " .. tostring( entries[i].name )
					.. ( chest and ( "  (in " .. chest .. ")" ) or "" )
			end
		end

		if status ~= nil and status.missing > 0 then

			List( status.missingList, MAX_MISSING_LINES, true )

		elseif status ~= nil and status.needsLink > 0 then

			-- only a warning: the button still offers them
			lines[1] = "These share a name with another item you carry. Drag each one onto its own"
			lines[2] = "slot once, so Wardrobe knows which copy belongs to the set:"
			List( status.needsLinkList, MAX_MISSING_LINES - 2 )

		elseif status ~= nil and status.pairHint then

			lines[1] = "Both slots of that pair are full, and the game picks which piece is replaced."
			lines[2] = "If two pieces keep swapping, take the unwanted one off by hand."

		end

		local missingTop = top + 48
		missingText:SetTop( missingTop )
		missingText:SetHeight( math.max( 1, #lines ) * LINE_H )
		missingText:SetText( table.concat( lines, "\n" ) )
		local warning = not WARDROBE.IsBlocked( status ) and status ~= nil and status.needsLink > 0
		missingText:SetForeColor( WARDROBE.IsBlocked( status ) and WARDROBE.SummaryColor( status )
			or ( warning and WARDROBE.Colors.link or WARDROBE.Colors.dim ) )

		return missingTop + #lines * LINE_H

	end

	-- the left column's storage part, from y down; returns where it ends
	local function RenderStorage( set, status, y )

		local shown = set ~= nil
		for _, control in ipairs{ storageLabel, self.chestPrev, self.chestNext, chestLabel, self.storeButton, storeNote } do
			control:SetVisible( shown )
		end
		if not shown then return y end

		storageLabel:SetTop( y );        y = y + 20
		self.chestPrev:SetTop( y )
		self.chestNext:SetTop( y )
		chestLabel:SetTop( y );          y = y + 24
		self.storeButton:SetTop( y );    y = y + 24
		storeNote:SetTop( y )

		local chests = WARDROBE.Settings.chests or {}
		local chest = WARDROBE.SetChest( set )
		chestLabel:SetText( chest and chest.name or "(not read yet)" )
		self.chestPrev:SetEnabled( #chests > 1 )
		self.chestNext:SetEnabled( #chests > 1 )

		local marked, noLink = WARDROBE.StoreCounts( set )
		local open = WARDROBE.StorageOpen()
		local storing = WARDROBE.Storing

		local stored = WARDROBE.StoredMissing( status, set )

		if storing ~= nil and storing.kind == "store" then
			self.storeButton:SetText( "Storing " .. storing.done .. " / " .. storing.total )
		else
			self.storeButton:SetText( "Store ticked pieces (" .. marked .. ")" )
		end
		self.storeButton:SetEnabled( open and marked > 0 and storing == nil and chest ~= nil )

		local note, color = nil, WARDROBE.Colors.dim

		if storing ~= nil and storing.waiting then
			note = "The server asked to slow down - waiting a moment, then trying again."
		elseif noLink > 0 then
			note = noLink .. ( noLink == 1 and " ticked piece is" or " ticked pieces are" )
				.. " not linked: drag each onto its slot once (orange corner)."
			color = WARDROBE.Colors.link
		elseif stored > 0 then
			note = stored .. ( stored == 1 and " missing piece is" or " missing pieces are" )
				.. " in your shared storage - the list under the slots names the chest."
		elseif marked == 0 then
			note = "Tick the box beside a slot to store that piece."
		elseif not open then
			note = "Open your shared storage at a vault-keeper to store."
		elseif chest == nil then
			note = "The shared storage reports no chests."
		else
			note = "Moves the ticked pieces, worn or in your bags, into this chest."
		end

		storeNote:SetText( note )
		storeNote:SetForeColor( color )

		return y + 52

	end

	local function Render()

		ClearDynamic()

		local sets = Sets()
		local state = WARDROBE.State
		local selected = WARDROBE.Settings.selected
		local set = sets[ selected ]

		-- left: one row per set, with how much of it is on
		local y = TOP + 22

		for i = 1, #sets do

			local index = i
			local status = state and state.statuses[i] or nil

			local row = Track( Turbine.UI.Label() )
			row:SetParent( window )
			row:SetPosition( PAD, y )
			row:SetSize( LEFT_W - 44, ROW_H - 2 )
			row:SetFont( FONT )
			row:SetTextAlignment( Turbine.UI.ContentAlignment.MiddleLeft )
			row:SetText( " " .. tostring( sets[i].name ) )
			row:SetBackColor( i == selected and WARDROBE.Colors.selected or nil )
			row:SetForeColor( WARDROBE.IsComplete( status ) and WARDROBE.Colors.worn or WARDROBE.Colors.text )
			row.MouseClick = function()
				WARDROBE.Select( index )
			end
			self.rows[i] = row

			local count = Track( Text( window, "", PAD + LEFT_W - 44, y, 44, ROW_H - 2 ) )
			count:SetTextAlignment( Turbine.UI.ContentAlignment.MiddleRight )
			count:SetBackColor( i == selected and WARDROBE.Colors.selected or nil )
			count.MouseClick = row.MouseClick
			count:SetForeColor( WARDROBE.IsBlocked( status ) and WARDROBE.SummaryColor( status ) or WARDROBE.Colors.dim )
			count:SetText( status and ( status.worn .. "/" .. status.total .. " " ) or "" )

			y = y + ROW_H

		end

		if #sets == 0 then
			Track( Text( window, "(no sets yet)", PAD, y, LEFT_W ) )
			y = y + ROW_H
		end

		-- reorder: the selected set moves one place
		y = y + 4
		self.upButton:SetTop( y )
		self.downButton:SetTop( y )
		self.upButton:SetVisible( #sets > 1 )
		self.downButton:SetVisible( #sets > 1 )
		self.upButton:SetEnabled( selected > 1 )
		self.downButton:SetEnabled( selected < #sets )
		if #sets > 1 then y = y + 24 end

		y = y + 4
		self.newButton:SetTop( y );    y = y + 24
		self.updateButton:SetTop( y ); y = y + 24
		self.deleteButton:SetTop( y ); y = y + 24
		self.finishButton:SetTop( y ); y = y + 30
		nameLabel:SetTop( y );         y = y + 20
		nameBox:SetTop( y );           y = y + 30
		self.buttonToggle:SetTop( y ); y = y + 30
		y = RenderStorage( set, set and state and state.statuses[ selected ] or nil, y )

		self.buttonToggle:SetText( WARDROBE.Settings.button.visible and "Hide equip button" or "Show equip button" )

		-- set only when different: rewriting the box moves the caret while someone is typing
		local name = set and tostring( set.name ) or ""
		if nameBox:GetText() ~= name then
			nameGuard = true
			nameBox:SetText( name )
			nameGuard = false
		end

		self.updateButton:SetVisible( set ~= nil )
		self.deleteButton:SetVisible( set ~= nil )
		self.finishButton:SetVisible( set ~= nil and set.finish ~= nil )
		nameLabel:SetVisible( set ~= nil )
		nameBox:SetVisible( set ~= nil )

		-- right
		local status = set and state and state.statuses[ selected ] or nil

		header:SetText( set and tostring( set.name ) or "No set selected" )

		self.shownSet, self.shownStatus = set, status
		self:RenderInfo()

		local repaired = false

		for c = 1, #self.cells do
			repaired = RenderCell( self.cells[c], set, status ) or repaired
		end

		if repaired then WARDROBE.Save() end

		local bottom = RenderBottom( set, status, gridBottom + 8 )

		local active = WARDROBE.ActiveText()
		window:SetText( active ~= "" and ( "Wardrobe - " .. string.lower( string.sub( active, 1, 1 ) ) .. string.sub( active, 2 ) ) or "Wardrobe" )

		window:SetHeight( math.max( y, bottom ) + PAD )

	end

	function self:Update()
		if window:IsVisible() then Render() end
	end

	function self:Show()
		window:SetVisible( true )
		window:Activate()
		WARDROBE.Refresh( true )
	end

	function self:Toggle()
		if window:IsVisible() then
			window:SetVisible( false )
		else
			self:Show()
		end
	end

	function self:IsVisible() return window:IsVisible() end

	function self:Dispose()
		ClearDynamic()
		Disarm()
		for c = 1, #self.cells do
			self.cells[c].box.DragDrop = nil
			self.cells[c].box.MouseClick = nil
			self.cells[c].box.MouseEnter = nil
			self.cells[c].box.MouseLeave = nil
			self.cells[c].storeBox.CheckedChanged = nil
		end
		nameBox.TextChanged = nil
		window.PositionChanged = nil
		window.KeyDown = nil
		window:SetWantsKeyEvents( false )
		self.slot:Dispose()
		window:SetVisible( false )
		window:SetParent( nil )
	end

	return self

end
