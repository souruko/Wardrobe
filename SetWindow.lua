---------------------------------------------------------------------------------------------------
-- Wardrobe - the set window
---------------------------------------------------------------------------------------------------
-- 820 x 640, fixed. Left, the sidebar: what is being worn, the sets (drag a row to reorder), New
-- from worn gear, the selected set's Store button and the on-screen button checkbox. Right, the
-- selected set: a header with its equip button and headline, and three tabs.
--
--   Gear     the slots where the character panel has them, item names beside them. Each cell is
--            framed by where its item is now: green worn, yellow in the bags, red missing, grey
--            not part of the set. Dropping an item from the bags or the character panel onto a
--            cell puts it in that slot (and links it, see Match.lua); right-clicking a cell takes
--            the slot out of the set. The centre panel shows the hovered slot, else what to fetch
--            or what goes on next.
--   Storage  the same grid with a checkbox per piece: ticked pieces go into the shared storage
--            when Store is clicked, into the chest picked in the centre panel's dropdown (Storage.lua).
--   Manage   rename, update from worn gear, reset the complete button, delete.
--
-- Every change is saved and applied at once; there is no Apply button.
--
-- An item that is on the character or in the bags is drawn with the game's own ItemControl, which is
-- always the right art; the stored icon id is only the fallback for a missing item.
--
-- The character panel's empty-slot pictures and tab art are not used: their image ids are not
-- known (the dat maps their names only to internal enum values). An empty slot is the dark backing,
-- and the tabs are drawn with back colours.
---------------------------------------------------------------------------------------------------

WARDROBE.SetWindow = {}

local Font = Turbine.UI.Lotro.Font
local Align = Turbine.UI.ContentAlignment
local C = WARDROBE.Colors

local WIDTH, HEIGHT = 820, 640

-- sidebar
local SIDE_X, SIDE_W = 14, 180
local LIST_TOP       = 70
local ROW_H          = WARDROBE.SetRow.HEIGHT
local LIST_ROWS      = 10          -- rows shown; more scroll
local DRAG_PX        = 4
local DRAG_OPACITY   = 0.45

-- the selected set
local MAIN_X, MAIN_R = 216, 804
local TAB_Y, TAB_H   = 108, 25
local RULE_Y         = 138
local ICON           = 40          -- a slot cell: its frame, the item art inside
local GRID_TOP       = 151
local STEP           = 46          -- cell pitch down the side columns
local LEFT_CELL_X    = 216
local RIGHT_CELL_X   = 764
local BOTTOM_Y       = 527
local BOTTOM_COL_W   = 111
local BOTTOM_STEP    = 119
local INFO_X, INFO_Y = 422, 151
local INFO_W, INFO_H = 176, 364
local INFO_PAD       = 13
local INFO_TEXT_W    = INFO_W - 2 * INFO_PAD
local FOOT_RULE      = 264         -- the centre panel's footer, relative to the panel
local BLOCKS_TOP     = 36
local BLOCKS_BOTTOM  = FOOT_RULE - 8

local CONFIRM_SECONDS = 3
local MIDDLE_DOT = "\194\183"      -- U+00B7, as UTF-8

---------------------------------------------------------------------------------------------------
-- helpers
---------------------------------------------------------------------------------------------------

local function Text( parent, text, left, top, width, height, font, color, align )

	local label = Turbine.UI.Label()
	label:SetParent( parent )
	label:SetPosition( left, top )
	label:SetSize( width, height or 16 )
	label:SetFont( font or Font.Verdana12 )
	label:SetTextAlignment( align or Align.MiddleLeft )
	label:SetForeColor( color or C.text )
	label:SetText( text )
	label:SetMouseVisible( false )

	return label

end

local function Block( parent, left, top, width, height, color )
	local control = Turbine.UI.Control()
	control:SetParent( parent )
	control:SetPosition( left, top )
	control:SetSize( width, height )
	control:SetBackColor( color )
	control:SetMouseVisible( false )
	return control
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

-- Labels cannot measure their text, so widths are estimated from an average glyph width
local function TextWidth( text, perChar )
	return math.ceil( #tostring( text ) * perChar )
end

-- how many lines text wraps to at about perLine characters a line (greedy, by words)
local function WrappedLines( text, perLine )

	local lines = 0

	for paragraph in ( tostring( text ) .. "\n" ):gmatch( "([^\n]*)\n" ) do
		local used = 0
		lines = lines + 1
		for word in paragraph:gmatch( "%S+" ) do
			local need = ( used > 0 and 1 or 0 ) + #word
			if used > 0 and used + need > perLine then
				lines = lines + 1
				used = #word
			else
				used = used + need
			end
		end
	end

	return math.max( 1, lines )

end

local function Pieces( n ) return n .. ( n == 1 and " piece" or " pieces" ) end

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

---------------------------------------------------------------------------------------------------

function WARDROBE.SetWindow.New()

	local self = { tab = "gear", first = 1, rows = {} }

	local window = Turbine.UI.Lotro.Window()
	window:SetText( "Wardrobe" )
	window:SetSize( WIDTH, HEIGHT )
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
		left, top = WARDROBE.ClampToScreen( left, top, WIDTH, HEIGHT )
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

	local Render   -- defined at the end

	local function NewFromWorn()

		local items = WARDROBE.KeepLinks( WARDROBE.CaptureWorn( WARDROBE.Equipment ), nil )
		local sets = Sets()

		sets[ #sets + 1 ] = { name = NewSetName(), items = items }
		WARDROBE.Settings.selected = #sets

		if #items == 0 then
			Turbine.Shell.WriteLine( "Wardrobe: nothing is worn, so the new set is empty. Drop items onto its slots." )
		end

		Changed()

	end

	---------------------------------------------------------------------------------------------------
	-- sidebar
	---------------------------------------------------------------------------------------------------

	local wearing = Text( window, "", SIDE_X + 8, 40, SIDE_W - 8, 16, Font.Verdana12, C.dim )
	self.wearing = wearing

	local noSets = Text( window, "No sets yet", SIDE_X + 8, 54, SIDE_W - 8, 16, Font.Verdana12, C.dim )

	-- the rows: a fixed pool, reused by every render. A bag or equipment event mid-drag redraws
	-- them, and a rebuilt row would drop the mouse it is holding.
	local rowViews = {}
	local press = nil          -- a press on a row: { index, x, y, moved }
	self.drag = nil            -- { from, to } while a row is dragged

	local dropLine = Block( window, SIDE_X, 0, SIDE_W, 2, C.dropLine )
	dropLine:SetVisible( false )

	local scrollBar = Turbine.UI.Lotro.ScrollBar()
	scrollBar:SetParent( window )
	scrollBar:SetOrientation( Turbine.UI.Orientation.Vertical )
	scrollBar:SetPosition( SIDE_X + SIDE_W + 2, LIST_TOP )
	scrollBar:SetSize( 10, LIST_ROWS * ROW_H )
	scrollBar:SetMinimum( 0 )
	scrollBar:SetMaximum( 0 )
	scrollBar:SetValue( 0 )
	scrollBar:SetVisible( false )
	self.scrollBar = scrollBar

	local scrollGuard = false

	local function MaxFirst() return math.max( 1, #Sets() - LIST_ROWS + 1 ) end

	local function ScrollTo( first )
		first = math.max( 1, math.min( MaxFirst(), first ) )
		if first == self.first then return end
		self.first = first
		Render()
	end

	scrollBar.ValueChanged = function()
		if scrollGuard then return end
		ScrollTo( ( tonumber( scrollBar:GetValue() ) or 0 ) + 1 )
	end

	local function MouseY()
		local _, y = Turbine.UI.Display.GetMousePosition()
		return y
	end

	for k = 1, LIST_ROWS do

		local view = WARDROBE.SetRow.New( window, SIDE_X, LIST_TOP + ( k - 1 ) * ROW_H, SIDE_W,
			{ grip = true, gripX = 8, nameX = 23, countRight = SIDE_W - 8, barX = 8, barW = SIDE_W - 16 } )
		rowViews[k] = view

		local control = view.control

		-- under DRAG_PX of movement a press is a click and selects the set; past it, a drag
		control.MouseDown = function( sender, args )
			if args ~= nil and args.Button ~= nil and args.Button ~= Turbine.UI.MouseButton.Left then return end
			local index = view.index
			if index == nil then return end
			local x, y = Turbine.UI.Display.GetMousePosition()
			press = { index = index, x = x, y = y, moved = false }
		end

		control.MouseMove = function()

			if press == nil then return end

			local x, y = Turbine.UI.Display.GetMousePosition()

			if not press.moved and math.abs( x - press.x ) + math.abs( y - press.y ) < DRAG_PX then return end

			press.moved = true

			local offset = math.floor( ( y - press.y ) / ROW_H + 0.5 )
			local to = math.max( 1, math.min( #Sets(), press.index + offset ) )

			if self.drag == nil or self.drag.to ~= to then
				self.drag = { from = press.index, to = to }
				Render()
			end

		end

		control.MouseUp = function()

			if press == nil then return end

			local done = press
			press = nil
			local drag = self.drag
			self.drag = nil

			if not done.moved then
				WARDROBE.Select( done.index )
			elseif drag ~= nil and drag.to ~= drag.from then
				WARDROBE.MoveSetTo( drag.from, drag.to )
			else
				Render()
			end

		end

		control.MouseWheel = function( sender, args )
			local direction = args and tonumber( args.Direction ) or 0
			ScrollTo( self.first - direction )
		end

	end

	local function RenderList( sets, state, selected )

		self.first = math.max( 1, math.min( MaxFirst(), self.first ) )

		-- a newly selected set (a new one, or picked on the on-screen panel) is scrolled into view;
		-- a scroll by hand away from the selected set stays
		if selected ~= self.followed and self.drag == nil then
			self.followed = selected
			if selected < self.first then self.first = selected end
			if selected > self.first + LIST_ROWS - 1 then self.first = selected - LIST_ROWS + 1 end
		end

		self.rows = {}

		for k = 1, LIST_ROWS do

			local view = rowViews[k]
			local index = self.first + k - 1
			local set = sets[ index ]

			view.index = set and index or nil
			view.control:SetVisible( set ~= nil )

			if set ~= nil then
				view:Show( set, state and state.statuses[ index ] or nil, index == selected, nil, nil, WARDROBE.StoringSet( index ) )
				view:SetOpacity( ( self.drag ~= nil and self.drag.from == index ) and DRAG_OPACITY or 1 )
				self.rows[ index ] = view
			end

		end

		noSets:SetVisible( #sets == 0 )

		-- above the target row when moving up, below it when moving down
		local drag = self.drag
		if drag ~= nil and drag.to ~= drag.from then
			local at = drag.to - self.first + ( drag.to > drag.from and 1 or 0 )
			at = math.max( 0, math.min( LIST_ROWS, at ) )
			dropLine:SetTop( LIST_TOP + at * ROW_H - 1 )
			dropLine:SetVisible( true )
		else
			dropLine:SetVisible( false )
		end

		local scrolls = #sets > LIST_ROWS
		scrollBar:SetVisible( scrolls )
		if scrolls then
			scrollGuard = true
			scrollBar:SetMaximum( #sets - LIST_ROWS )
			scrollBar:SetValue( self.first - 1 )
			scrollGuard = false
		end

	end

	self.newButton = Button( window, "New from worn gear", SIDE_X, 481, SIDE_W, NewFromWorn )

	-- Store: the selected set's ticked pieces into its chest (Storage.lua); while a run goes, it stops it
	self.storeButton = Button( window, "", SIDE_X, 517, SIDE_W, function()
		if WARDROBE.Storing ~= nil then
			WARDROBE.CancelStore()
		else
			WARDROBE.StoreSet( WARDROBE.Settings.selected )
		end
		WARDROBE.Redraw()
	end )

	local storeNote = Text( window, "", SIDE_X + 8, 543, SIDE_W - 8, 32, Font.Verdana12, C.dim, Align.TopLeft )
	storeNote:SetMultiline( true )
	self.storeNote = storeNote

	local buttonCheck = Turbine.UI.Lotro.CheckBox()
	buttonCheck:SetParent( window )
	buttonCheck:SetPosition( SIDE_X, 587 )
	buttonCheck:SetSize( SIDE_W, 20 )
	buttonCheck:SetFont( Font.Verdana12 )
	buttonCheck:SetText( " Show on-screen button" )
	self.buttonCheck = buttonCheck

	local checkGuard = false

	buttonCheck.CheckedChanged = function()
		if checkGuard then return end
		WARDROBE.SetButtonVisible( buttonCheck:IsChecked() )
	end

	---------------------------------------------------------------------------------------------------
	-- no sets yet: the right side only asks for the first one
	---------------------------------------------------------------------------------------------------

	local emptyGroup = {}

	emptyGroup[1] = Text( window, "Save your first set", MAIN_X, 286, MAIN_R - MAIN_X, 26, Font.TrajanPro18, C.text, Align.MiddleCenter )
	emptyGroup[2] = Text( window, "Put on the gear you want to keep together, then save it. You can swap single pieces later.",
		355, 318, 310, 36, Font.Verdana12, C.text, Align.TopCenter )
	emptyGroup[2]:SetMultiline( true )
	emptyGroup[3] = Button( window, "New set from worn gear", 410, 373, 200, NewFromWorn )
	self.firstSetButton = emptyGroup[3]

	---------------------------------------------------------------------------------------------------
	-- header: the equip button, the set's name and headline, the counts
	---------------------------------------------------------------------------------------------------

	local setGroup = {}   -- everything shown only while a set is selected
	local function InSet( control ) setGroup[ #setGroup + 1 ] = control; return control end

	self.slot = WARDROBE.EquipSlot.New( window, MAIN_X, 52 )
	InSet( self.slot.frame )

	local setName = InSet( Text( window, "", 268, 50, 340, 24, Font.TrajanPro18, C.text ) )
	local headline = InSet( Text( window, "", 268, 52, 200, 20, Font.Verdana14, C.text ) )
	local headHint = InSet( Text( window, "", 268, 76, 400, 16, Font.Verdana12, C.dim ) )
	self.header = { name = setName, headline = headline, hint = headHint }

	-- three small colour squares with their counts, right-aligned
	local legend = {}
	for k, color in ipairs{ C.worn, C.inBags, C.missing } do
		legend[k] = {
			square = InSet( Block( window, 0, 69, 8, 8, color ) ),
			label  = InSet( Text( window, "", 0, 65, 80, 16, Font.Verdana12, C.text ) ),
		}
	end
	self.legend = legend

	---------------------------------------------------------------------------------------------------
	-- tabs
	---------------------------------------------------------------------------------------------------

	local tabs = {}
	local SelectTab

	do
		local x = MAIN_X
		for _, spec in ipairs{ { "gear", "Gear", 72 }, { "storage", "Storage", 94 }, { "manage", "Manage", 92 } } do
			local border = InSet( Block( window, x, TAB_Y, spec[3], TAB_H, C.panelBorder ) )
			local label = Text( border, spec[2], 1, 1, spec[3] - 2, TAB_H - 2, Font.TrajanPro14, C.tabTextOff, Align.MiddleCenter )
			label:SetMouseVisible( true )
			local key = spec[1]
			label.MouseClick = function() SelectTab( key ) end
			tabs[ key ] = label
			x = x + spec[3] + 4
		end
	end
	self.tabs = tabs

	InSet( Block( window, MAIN_X, RULE_Y, MAIN_R - MAIN_X, 1, C.rule ) )

	---------------------------------------------------------------------------------------------------
	-- the slot grid (Gear and Storage)
	---------------------------------------------------------------------------------------------------

	local gridGroup = {}
	local function InGrid( control ) gridGroup[ #gridGroup + 1 ] = control; return control end

	self.cells = {}

	-- two-click buttons (Manage): the first click arms them, the second within a few seconds acts
	local armed = nil

	for s = 1, #WARDROBE.Slots do

		local slotInfo = WARDROBE.Slots[s]
		local index = slotInfo.index

		local cell = { slot = index, area = slotInfo.area }

		local left, top

		if slotInfo.area == "left" then
			left, top = LEFT_CELL_X, GRID_TOP + ( slotInfo.pos - 1 ) * STEP
		elseif slotInfo.area == "right" then
			left, top = RIGHT_CELL_X, GRID_TOP + ( slotInfo.pos - 1 ) * STEP
		else
			cell.column = MAIN_X + ( slotInfo.pos - 1 ) * BOTTOM_STEP
			left, top = cell.column + math.floor( ( BOTTOM_COL_W - ICON ) / 2 ), BOTTOM_Y
		end

		cell.left, cell.top = left, top

		local box = InGrid( Turbine.UI.Control() )
		box:SetParent( window )
		box:SetPosition( left, top )
		box:SetSize( ICON, ICON )
		box:SetAllowDrop( true )
		cell.box = box

		-- the frame is the coloured border; the backing and art sit inside it
		local frame = Turbine.UI.Control()
		frame:SetParent( box )
		frame:SetSize( ICON, ICON )
		frame:SetBackColor( C.none )
		frame:SetMouseVisible( false )
		cell.frame = frame

		-- the dark backing and the stored art of a missing item are separate controls, as on the
		-- equip button: an AlphaBlend picture on a control that also has a back colour drew nothing
		-- in game. The art is the item's background, quality frame and icon, stacked in that order.
		local backing = Turbine.UI.Control()
		backing:SetParent( frame )
		backing:SetPosition( 2, 2 )
		backing:SetSize( ICON - 4, ICON - 4 )
		backing:SetBackColor( C.iconBg )
		backing:SetMouseVisible( false )

		cell.art = {}
		for _, name in ipairs( { "background", "quality", "icon" } ) do
			local layer = Turbine.UI.Control()
			layer:SetParent( backing )
			layer:SetPosition( 2, 2 )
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
		itemControl:SetPosition( math.floor( ( ICON - itemWidth ) / 2 ), math.floor( ( ICON - itemHeight ) / 2 ) )
		itemControl:SetMouseVisible( false )
		itemControl:SetVisible( false )
		cell.itemControl = itemControl

		-- an orange "!" in the corner: this piece shares its name with another and has not been
		-- dragged onto its own slot yet (Inventory.lua, WARDROBE.NeedsLink), or it is ticked for
		-- storing without a link
		local marker = Turbine.UI.Label()
		marker:SetParent( box )
		marker:SetPosition( ICON - 11, 0 )
		marker:SetSize( 11, 11 )
		marker:SetBackColor( C.link )
		marker:SetFont( Font.Verdana10 )
		marker:SetForeColor( Turbine.UI.Color.Black )
		marker:SetTextAlignment( Align.MiddleCenter )
		marker:SetText( "!" )
		marker:SetMouseVisible( false )
		marker:SetVisible( false )
		cell.marker = marker

		-- the slot label and the item name beside the cell, or under it in the bottom row
		local labelLine, nameLine
		if slotInfo.area == "bottom" then
			labelLine = Text( window, slotInfo.label, cell.column, BOTTOM_Y + ICON + 4, BOTTOM_COL_W, 12, Font.Verdana10, C.dim, Align.MiddleCenter )
			nameLine = Text( window, "", cell.column, BOTTOM_Y + ICON + 16, BOTTOM_COL_W, 28, Font.Verdana12, C.text, Align.TopCenter )
		elseif slotInfo.area == "left" then
			labelLine = Text( window, slotInfo.label, left + ICON + 8, top, 146, 12, Font.Verdana10, C.dim )
			nameLine = Text( window, "", left + ICON + 8, top + 12, 146, 28, Font.Verdana12, C.text, Align.TopLeft )
		else
			labelLine = Text( window, slotInfo.label, left - 154, top, 146, 12, Font.Verdana10, C.dim, Align.MiddleRight )
			nameLine = Text( window, "", left - 154, top + 12, 146, 28, Font.Verdana12, C.text, Align.TopRight )
		end
		nameLine:SetMultiline( true )
		cell.label, cell.name = InGrid( labelLine ), InGrid( nameLine )

		-- ticked: this piece goes into the shared storage with Store (Storage tab only)
		local storeBox = Turbine.UI.Lotro.CheckBox()
		storeBox:SetParent( window )
		storeBox:SetSize( 16, 16 )
		if slotInfo.area == "left" then
			storeBox:SetPosition( 391, top + 14 )
		elseif slotInfo.area == "right" then
			storeBox:SetPosition( 612, top + 14 )
		else
			storeBox:SetPosition( left + ICON + 8, top + 12 )
		end
		storeBox:SetVisible( false )
		cell.storeBox = storeBox

		-- "Unequip first" under a legendary's name (Gear tab only): the worn item comes off before
		-- this piece goes on (Inventory.lua, WARDROBE.Status). All legendary slots are in the bottom row.
		local takeOffBox = Turbine.UI.Lotro.CheckBox()
		takeOffBox:SetParent( window )
		takeOffBox:SetPosition( ( cell.column or left ) + 5, BOTTOM_Y + ICON + 45 )
		takeOffBox:SetSize( 104, 16 )
		takeOffBox:SetFont( Font.Verdana10 )
		takeOffBox:SetText( " Unequip first" )
		takeOffBox:SetVisible( false )
		cell.takeOffBox = takeOffBox

		takeOffBox.CheckedChanged = function()
			if cell.guard then return end
			local set = Selected()
			local entry = set and select( 2, WARDROBE.FindEntry( set, index ) ) or nil
			if entry == nil then return end
			entry.takeOffFirst = takeOffBox:IsChecked() and true or nil
			Changed()
		end

		local function SetTick( checked )
			local set = Selected()
			local entry = set and select( 2, WARDROBE.FindEntry( set, index ) ) or nil
			if entry == nil then return end
			entry.store = checked and true or nil
			Changed()
		end

		storeBox.CheckedChanged = function()
			if cell.guard then return end
			SetTick( storeBox:IsChecked() )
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

		-- right-click takes the slot out of the set; on the Storage tab a left-click ticks it
		box.MouseClick = function( sender, args )
			local set = Selected()
			if set == nil then return end
			if args ~= nil and args.Button == Turbine.UI.MouseButton.Right then
				if WARDROBE.ClearEntry( set, index ) then Changed() end
			elseif self.tab == "storage" then
				local entry = select( 2, WARDROBE.FindEntry( set, index ) )
				if entry ~= nil then SetTick( not entry.store ) end
			end
		end

		self.cells[ #self.cells + 1 ] = cell

	end

	---------------------------------------------------------------------------------------------------
	-- the centre panel
	---------------------------------------------------------------------------------------------------

	local infoBorder = InGrid( Block( window, INFO_X, INFO_Y, INFO_W, INFO_H, C.panelBorder ) )
	local info = Block( infoBorder, 1, 1, INFO_W - 2, INFO_H - 2, C.panelBg )

	local infoTitle = Text( info, "", INFO_PAD - 1, 10, INFO_TEXT_W, 18, Font.Verdana14, C.text )

	-- a pool of blocks: an optional small heading, then the text
	local blocks = {}
	for b = 1, 10 do
		local head = Text( info, "", INFO_PAD - 1, 0, INFO_TEXT_W, 12, Font.Verdana10, C.dim )
		local body = Text( info, "", INFO_PAD - 1, 0, INFO_TEXT_W, 14, Font.Verdana12, C.text, Align.TopLeft )
		body:SetMultiline( true )
		blocks[b] = { head = head, body = body }
	end

	Block( info, INFO_PAD - 1, FOOT_RULE, INFO_TEXT_W, 1, C.panelBorder )
	local footOne = Text( info, "", INFO_PAD - 1, FOOT_RULE + 22, INFO_TEXT_W, 30, Font.Verdana12, C.dim, Align.TopLeft )
	local footTwo = Text( info, "", INFO_PAD - 1, FOOT_RULE + 56, INFO_TEXT_W, 30, Font.Verdana12, C.dim, Align.TopLeft )
	footOne:SetMultiline( true )
	footTwo:SetMultiline( true )

	-- the Storage tab's chest picker, in the same panel
	local storageGroup = {}
	storageGroup[1] = Text( info, "Shared storage chest", INFO_PAD - 1, 10, INFO_TEXT_W, 18, Font.Verdana12, C.text )

	-- the chest dropdown: a box with the chest's name and an arrow; a click opens the known chests
	-- in a list below it. The list hangs on the window, so the panel cannot clip it, above a
	-- see-through catcher that closes it on a click anywhere else.
	local BOX_X, BOX_Y = INFO_PAD - 1, 34
	local BOX_H = 22
	local DROP_ROW_H, DROP_ROWS = 20, 12

	local chestBorder = Block( info, BOX_X, BOX_Y, INFO_TEXT_W, BOX_H, C.panelBorder )
	local chestBox = Block( chestBorder, 1, 1, INFO_TEXT_W - 2, BOX_H - 2, C.titleBar )
	chestBox:SetMouseVisible( true )
	self.chestBox = chestBox
	local chestLabel = Text( chestBox, "", 6, 0, INFO_TEXT_W - 24, BOX_H - 2, Font.Verdana12, C.text )
	self.chestLabel = chestLabel

	-- a small down-pointing triangle, drawn as four shrinking rows
	local arrow = {}
	for r = 0, 3 do
		arrow[ #arrow + 1 ] = Block( chestBox, INFO_TEXT_W - 16 + r, 8 + r, 7 - 2 * r, 1, C.text )
	end

	local tickedLine = Text( info, "", INFO_PAD - 1, 66, INFO_TEXT_W, 16, Font.Verdana12, C.dim )
	self.tickedLine = tickedLine
	for _, control in ipairs{ chestBorder, tickedLine } do storageGroup[ #storageGroup + 1 ] = control end

	local catcher = Turbine.UI.Control()
	catcher:SetParent( window )
	catcher:SetPosition( 0, 0 )
	catcher:SetSize( WIDTH, HEIGHT )
	catcher:SetZOrder( 200 )
	catcher:SetMouseVisible( true )
	catcher:SetVisible( false )
	self.chestCatcher = catcher

	local listX = INFO_X + 1 + BOX_X
	local listY = INFO_Y + 1 + BOX_Y + BOX_H - 1
	local chestList = Block( window, listX, listY, INFO_TEXT_W, 2, C.rule )
	chestList:SetZOrder( 201 )
	chestList:SetVisible( false )
	self.chestList = chestList

	local dropBar = Turbine.UI.Lotro.ScrollBar()
	dropBar:SetParent( chestList )
	dropBar:SetOrientation( Turbine.UI.Orientation.Vertical )
	dropBar:SetPosition( INFO_TEXT_W - 11, 1 )
	dropBar:SetSize( 10, DROP_ROWS * DROP_ROW_H )
	dropBar:SetMinimum( 0 )
	dropBar:SetMaximum( 0 )
	dropBar:SetValue( 0 )
	dropBar:SetVisible( false )

	local dropFirst = 1        -- the chest in the list's top row
	local dropGuard = false
	local chestRows = {}
	self.chestRows = chestRows
	local RenderChestList

	local function CloseChests()
		chestList:SetVisible( false )
		catcher:SetVisible( false )
	end
	self.CloseChests = CloseChests

	local function ScrollChests( first )
		local chests = WARDROBE.Settings.chests or {}
		first = math.max( 1, math.min( math.max( 1, #chests - DROP_ROWS + 1 ), first ) )
		if first == dropFirst then return end
		dropFirst = first
		RenderChestList()
	end

	dropBar.ValueChanged = function()
		if dropGuard then return end
		ScrollChests( ( tonumber( dropBar:GetValue() ) or 0 ) + 1 )
	end

	for r = 1, DROP_ROWS do
		local row = Block( chestList, 1, 1 + ( r - 1 ) * DROP_ROW_H, INFO_TEXT_W - 2, DROP_ROW_H, C.titleBar )
		row:SetMouseVisible( true )
		local label = Text( row, "", 6, 0, INFO_TEXT_W - 22, DROP_ROW_H, Font.Verdana12, C.text )
		local view = { control = row, label = label, chest = nil, hover = false }
		chestRows[r] = view
		row.MouseEnter = function() view.hover = true; RenderChestList() end
		row.MouseLeave = function() view.hover = false; RenderChestList() end
		row.MouseClick = function()
			local set = Selected()
			CloseChests()
			if set == nil or view.chest == nil then return end
			WARDROBE.PickChest( set, view.chest )
			WARDROBE.Save()
			WARDROBE.Redraw()
		end
		row.MouseWheel = function( _, args )
			local direction = args and tonumber( args.Direction ) or 0
			ScrollChests( dropFirst - direction )
		end
	end

	RenderChestList = function()
		local chests = WARDROBE.Settings.chests or {}
		local _, current = WARDROBE.SetChest( Selected() )
		local shown = math.min( DROP_ROWS, #chests )
		local scrolls = #chests > DROP_ROWS
		local rowW = INFO_TEXT_W - 2 - ( scrolls and 11 or 0 )
		dropFirst = math.max( 1, math.min( math.max( 1, #chests - DROP_ROWS + 1 ), dropFirst ) )
		for r = 1, DROP_ROWS do
			local view = chestRows[r]
			local i = dropFirst + r - 1
			if r <= shown then
				local picked = i == current
				view.chest = i
				view.control:SetWidth( rowW )
				view.label:SetText( chests[i].name or ( "Chest " .. tostring( chests[i].index ) ) )
				view.label:SetForeColor( picked and C.tabTextOn or C.text )
				view.control:SetBackColor( ( view.hover or picked ) and C.selected or C.titleBar )
				view.control:SetVisible( true )
			else
				view.chest = nil
				view.control:SetVisible( false )
			end
		end
		chestList:SetHeight( shown * DROP_ROW_H + 2 )
		dropGuard = true
		dropBar:SetMaximum( math.max( 0, #chests - DROP_ROWS ) )
		dropBar:SetValue( dropFirst - 1 )
		dropGuard = false
		dropBar:SetVisible( scrolls )
	end

	local function OpenChests()
		local chests = WARDROBE.Settings.chests or {}
		if Selected() == nil or #chests < 2 then return end
		for r = 1, DROP_ROWS do chestRows[r].hover = false end
		-- open with the set's chest in view
		local _, current = WARDROBE.SetChest( Selected() )
		if current < dropFirst or current >= dropFirst + DROP_ROWS then dropFirst = current end
		RenderChestList()
		catcher:SetVisible( true )
		chestList:SetVisible( true )
	end

	chestBox.MouseClick = function()
		if chestList:IsVisible() then CloseChests() else OpenChests() end
	end
	chestBox.MouseEnter = function()
		if chestBox.enabled then chestBorder:SetBackColor( C.rule ) end
	end
	chestBox.MouseLeave = function() chestBorder:SetBackColor( C.panelBorder ) end
	catcher.MouseClick = function() CloseChests() end
	-- a right-click or a press elsewhere closes it as well
	catcher.MouseDown = function() CloseChests() end

	local function SetChestBoxEnabled( enabled )
		chestBox.enabled = enabled
		for _, piece in ipairs( arrow ) do piece:SetVisible( enabled ) end
		if not enabled then
			chestBorder:SetBackColor( C.panelBorder )
			CloseChests()
		end
	end

	self.info = { title = infoTitle, blocks = blocks, footOne = footOne, footTwo = footTwo }

	-- lays out { { head, headColor, body, bodyColor }, ... } from the top; a list too long for the
	-- panel ends with "and N more" (only items with list = true are counted)
	local CHARS_PER_LINE = 22

	local function ShowBlocks( list )

		local y = BLOCKS_TOP
		local shown = 0

		local function Put( item )
			shown = shown + 1
			local block = blocks[ shown ]
			if item.head ~= nil then
				block.head:SetTop( y )
				block.head:SetText( item.head )
				block.head:SetForeColor( item.headColor or C.dim )
				block.head:SetVisible( true )
				y = y + 14
			else
				block.head:SetVisible( false )
			end
			local lines = WrappedLines( item.body or "", CHARS_PER_LINE )
			block.body:SetTop( y )
			block.body:SetHeight( lines * 14 + 2 )
			block.body:SetText( item.body or "" )
			block.body:SetForeColor( item.bodyColor or C.text )
			block.body:SetVisible( true )
			y = y + lines * 14 + 8
		end

		local function Height( item )
			return ( item.head and 14 or 0 ) + WrappedLines( item.body or "", CHARS_PER_LINE ) * 14 + 8
		end

		for i = 1, #list do
			local item = list[i]
			local last = i == #list
			local room = BLOCKS_BOTTOM - y - ( last and 0 or 22 )
			if Height( item ) > room or shown == #blocks - 1 then
				local rest = 0
				for j = i, #list do if list[j].list then rest = rest + 1 end end
				if rest > 0 then Put{ body = "and " .. rest .. " more", bodyColor = C.dim } end
				break
			end
			Put( item )
		end

		for b = shown + 1, #blocks do
			blocks[b].head:SetVisible( false )
			blocks[b].body:SetVisible( false )
		end

	end

	local STATE_TEXT = {
		worn     = "Worn",
		inBags   = "In your bags",
		missing  = "Not worn and not in your bags",
	}

	-- the hovered slot: everything there is to say about it
	local function HoverBlocks( set, status, cell )

		local list = {}
		local entry = set and select( 2, WARDROBE.FindEntry( set, cell.slot ) ) or nil

		if entry == nil then
			list[1] = { body = "Not part of this set.", bodyColor = C.dim }
			list[2] = { body = "Drop an item here to add this slot to the set.", bodyColor = C.dim }
			return list
		end

		local record = status and status.bySlot[ cell.slot ] or nil
		local state = record and record.state or nil

		list[ #list + 1 ] = { body = tostring( entry.name ) }
		list[ #list + 1 ] = { body = STATE_TEXT[ state ] or "", bodyColor = WARDROBE.StateTextColor( state ) }

		if state == WARDROBE.STATE_MISSING then
			local chest = WARDROBE.StoredChest( entry, set )
			if chest ~= nil then
				list[ #list + 1 ] = { body = "In your shared storage: " .. chest .. ". Take it out into your bags; the set is blocked until then.", bodyColor = C.dim }
			else
				list[ #list + 1 ] = { body = "Fetch it into your bags; the set is blocked until then.", bodyColor = C.dim }
			end
		end

		local snapshot = WARDROBE.State and WARDROBE.State.snapshot

		if WARDROBE.CarriesOtherCopy( set, entry, snapshot ) then
			list[ #list + 1 ] = { body = "You carry another item of this name, maybe an old legendary. Drag this exact copy onto this slot once.", bodyColor = C.linkText }
		elseif WARDROBE.NeedsLink( set, entry ) then
			list[ #list + 1 ] = { body = "Another piece of this set has the same name. Drag this copy onto this slot once, or the button may stick after the first.", bodyColor = C.linkText }
		end

		if status ~= nil and status.takeOff ~= nil and status.takeOff.slot == cell.slot then
			list[ #list + 1 ] = { body = "Next: " .. status.takeOff.name .. " comes off first, so this piece goes into the right slot.", bodyColor = C.dim }
		elseif cell.takeOffBox:IsVisible() and not entry.takeOffFirst then
			list[ #list + 1 ] = { body = "Tick Unequip first below if the game refuses this piece while another legendary is on.", bodyColor = C.dim }
		end

		if WARDROBE.StoreNeedsLink( entry ) then
			list[ #list + 1 ] = { body = "Ticked for storing, but not linked: drag it onto this slot once.", bodyColor = C.linkText }
		elseif entry.store then
			list[ #list + 1 ] = { body = "Ticked: Store moves it into your shared storage.", bodyColor = C.dim }
		end

		return list

	end

	-- the set as a whole: what to fetch, what goes on next, or that it is complete
	local function SetBlocks( set, status )

		local list = {}

		if status == nil or status.total == 0 then
			return "Empty set", C.dim, { { body = "Drag items onto the slots.", bodyColor = C.dim } }
		end

		if status.missing > 0 then
			for _, entry in ipairs( status.missingList ) do
				local chest = WARDROBE.StoredChest( entry, set )
				local body = "Not found"
				if chest == "shared storage" then body = "In your shared storage"
				elseif chest ~= nil then body = "In chest " .. chest end
				list[ #list + 1 ] = { head = WARDROBE.SlotLabel( entry.slot ), body = body, list = true }
			end
			return "Fetch first", C.missingText, list
		end

		local title, color

		if status.inBags > 0 then
			title, color = "Up next", C.inBagsText
			for _, i in ipairs( WARDROBE.OrderedIndices( set ) ) do
				local record = status.states[i]
				if record ~= nil and record.state == WARDROBE.STATE_BAGS then
					list[ #list + 1 ] = { head = WARDROBE.SlotLabel( record.entry.slot ), body = tostring( record.entry.name ), list = true }
				end
			end
		else
			title, color = "Set complete", C.wornText
			list[1] = { body = "Every piece is worn." }
		end

		-- pieces that share a name with another carried item: only a warning, the button still offers them
		if status.needsLink > 0 then
			local names = {}
			for _, entry in ipairs( status.needsLinkList ) do names[ #names + 1 ] = WARDROBE.SlotLabel( entry.slot ) end
			table.insert( list, 1, { head = "Drag on once", headColor = C.linkText,
				body = table.concat( names, ", " ) .. ": these share a name with another item you carry.", bodyColor = C.linkText } )
		elseif status.pairHint then
			table.insert( list, 1, { body = "Both slots of that pair are full and the game picks which piece is replaced. If two keep swapping, take one off by hand.", bodyColor = C.dim } )
		end

		return title, color, list

	end

	function self:RenderInfo()

		local set, status = self.shownSet, self.shownStatus

		if self.tab == "storage" then
			infoTitle:SetVisible( false )
			ShowBlocks( {} )
			for _, control in ipairs( storageGroup ) do control:SetVisible( true ) end
			footOne:SetText( "Click a slot to tick or untick it." )
			footTwo:SetText( "Then use Store on the left, or in the on-screen button menu." )
			return
		end

		for _, control in ipairs( storageGroup ) do control:SetVisible( false ) end
		CloseChests()
		infoTitle:SetVisible( true )
		footOne:SetText( "Drag an item onto a slot to put it in the set." )
		footTwo:SetText( "Right-click a slot to take it out." )

		local cell = self.hovered

		if cell ~= nil then
			infoTitle:SetText( WARDROBE.SlotLabel( cell.slot ) )
			infoTitle:SetForeColor( C.text )
			ShowBlocks( HoverBlocks( set, status, cell ) )
			return
		end

		local title, color, list = SetBlocks( set, status )
		infoTitle:SetText( title )
		infoTitle:SetForeColor( color )
		ShowBlocks( list )

	end

	---------------------------------------------------------------------------------------------------
	-- Manage
	---------------------------------------------------------------------------------------------------

	local manageGroup = {}
	local function InManage( control ) manageGroup[ #manageGroup + 1 ] = control; return control end

	local function ManageRow( k, title, explanation, rule )
		local y = 166 + ( k - 1 ) * 66
		InManage( Text( window, title, MAIN_X, y - 9, 360, 18, Font.Verdana14, C.text ) )
		InManage( Text( window, explanation, MAIN_X, y + 10, 380, 16, Font.Verdana12, C.dim ) )
		if rule then InManage( Block( window, MAIN_X, y + 42, MAIN_R - MAIN_X, 1, C.panelBorder ) ) end
		return y
	end

	local function Disarm()
		armed = nil
		WARDROBE.Cancel( "confirm" )
		if self.deleteButton ~= nil then self.deleteButton:SetText( "Delete set" ) end
		if self.updateButton ~= nil then self.updateButton:SetText( "Update set" ) end
	end

	local function Arm( which, button, text )
		Disarm()
		armed = which
		button:SetText( text )
		WARDROBE.After( "confirm", CONFIRM_SECONDS, Disarm )
	end

	local MANAGE_BUTTON_W = 144

	local y = ManageRow( 1, "Name", "Shown in the list and above the on-screen button.", true )

	local nameBox = Turbine.UI.Lotro.TextBox()
	nameBox:SetParent( window )
	nameBox:SetPosition( MAIN_R - 200, y - 12 )
	nameBox:SetSize( 200, 24 )
	nameBox:SetFont( Font.Verdana14 )
	nameBox:SetMultiline( false )
	self.nameBox = InManage( nameBox )

	local nameGuard = false

	nameBox.TextChanged = function()

		if nameGuard then return end

		local set = Selected()
		if set == nil then return end

		set.name = nameBox:GetText()
		WARDROBE.Save()

		local row = self.rows[ WARDROBE.Settings.selected ]
		if row ~= nil then row.name:SetText( set.name ) end
		self.RenderHeader( set, self.shownStatus )   -- the headline moves with the name's length

		-- only the floating button: a full render would rewrite the box mid-typing
		WARDROBE.Redraw( "button" )

	end

	y = ManageRow( 2, "Update from worn gear", "Replaces every slot with what you are wearing now.", true )
	self.updateButton = InManage( Button( window, "Update set", MAIN_R - MANAGE_BUTTON_W, y - 2, MANAGE_BUTTON_W, function()

		local set = Selected()
		if set == nil then return end

		if armed ~= "update" then
			Arm( "update", self.updateButton, "Overwrite?" )
			return
		end

		Disarm()
		-- dragged-on pieces keep their link while the same copy is still worn
		set.items = WARDROBE.KeepStoreMarks( WARDROBE.KeepLinks( WARDROBE.CaptureWorn( WARDROBE.Equipment ), set ), set )
		Changed()

	end ) )

	y = ManageRow( 3, "Button when complete", "Shows the main weapon until you drop something on it.", true )
	-- back to the default complete button (the set's main-hand piece)
	self.finishButton = InManage( Button( window, "Reset to weapon", MAIN_R - MANAGE_BUTTON_W, y - 2, MANAGE_BUTTON_W, function()
		local set = Selected()
		if set == nil or set.finish == nil then return end
		set.finish = nil
		Changed()
	end ) )

	y = ManageRow( 4, "Delete set", "Your items stay where they are.", false )
	self.deleteButton = InManage( Button( window, "Delete set", MAIN_R - MANAGE_BUTTON_W, y - 2, MANAGE_BUTTON_W, function()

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

	end ) )

	---------------------------------------------------------------------------------------------------
	-- render
	---------------------------------------------------------------------------------------------------

	local function RenderCell( cell, set, status, storageTab )

		local record = status and status.bySlot[ cell.slot ] or nil
		local entry = set and select( 2, WARDROBE.FindEntry( set, cell.slot ) ) or nil
		local slotLabel = WARDROBE.SlotLabel( cell.slot )

		if entry == nil then
			cell.frame:SetBackColor( C.none )
			cell.itemControl:SetVisible( false )
			ShowStoredArt( cell.art, nil )
			cell.marker:SetVisible( false )
			cell.storeBox:SetVisible( false )
			cell.takeOffBox:SetVisible( false )
			cell.label:SetText( slotLabel )
			cell.label:SetForeColor( C.dim )
			cell.name:SetText( "" )
			return false
		end

		-- only when different: SetChecked may fire CheckedChanged
		cell.storeBox:SetVisible( storageTab )
		if ( cell.storeBox:IsChecked() and true or false ) ~= ( entry.store == true ) then
			cell.guard = true
			cell.storeBox:SetChecked( entry.store == true )
			cell.guard = false
		end

		local legendary = false
		for _, s in ipairs( WARDROBE.LegendarySlots() ) do
			if s == cell.slot then legendary = true end
		end
		cell.takeOffBox:SetVisible( legendary and not storageTab )
		if ( cell.takeOffBox:IsChecked() and true or false ) ~= ( entry.takeOffFirst == true ) then
			cell.guard = true
			cell.takeOffBox:SetChecked( entry.takeOffFirst == true )
			cell.guard = false
		end

		local state = record and record.state or nil

		cell.frame:SetBackColor( C[ state ] or C.none )

		if state == WARDROBE.STATE_BAGS then
			cell.label:SetText( slotLabel .. " " .. MIDDLE_DOT .. " in bags" )
		elseif state == WARDROBE.STATE_MISSING then
			cell.label:SetText( slotLabel .. " " .. MIDDLE_DOT .. " missing" )
		else
			cell.label:SetText( slotLabel )
		end
		cell.label:SetForeColor( ( state == WARDROBE.STATE_WORN or state == nil ) and C.dim or WARDROBE.StateTextColor( state ) )
		cell.name:SetText( tostring( entry.name ) )

		local repaired = false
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

		-- a missing piece is drawn faded
		for _, layer in pairs( cell.art ) do
			layer:SetOpacity( state == WARDROBE.STATE_MISSING and 0.45 or 1 )
		end

		cell.marker:SetVisible( WARDROBE.NeedsLink( set, entry, WARDROBE.State and WARDROBE.State.snapshot )
			or WARDROBE.StoreNeedsLink( entry ) )

		return repaired

	end

	-- the beside-cell text narrows on the Storage tab, to make room for the checkboxes
	local function PlaceCellText( cell, storageTab )
		if cell.area == "left" then
			local width = storageTab and ( 391 - cell.label:GetLeft() - 4 ) or 146
			cell.label:SetWidth( width )
			cell.name:SetWidth( width )
		elseif cell.area == "right" then
			local left = storageTab and 632 or 610
			for _, line in ipairs{ cell.label, cell.name } do
				line:SetLeft( left )
				line:SetWidth( 756 - left )
			end
		end
	end

	local function RenderHeader( set, status )

		local name = tostring( set.name )
		setName:SetText( name )

		-- the headline follows the name on the same line. A label cannot measure its text, so the
		-- name's width is estimated on the wide side (Trajan Pro 18 measured about 10.6 px a glyph in
		-- the mockup): too narrow a label would wrap the name out of sight, too wide only adds a gap.
		local nameWidth = math.min( 300, TextWidth( name, 12 ) )

		local text, color = WARDROBE.Headline( status )
		headline:SetText( text )
		headline:SetForeColor( color )
		headline:SetLeft( 268 + nameWidth + 10 )

		headHint:SetText( WARDROBE.HeadlineHint( status ) )

		-- right to left: missing, in bags, worn
		local counts = {
			( status and status.worn or 0 ) .. " worn",
			( status and status.inBags or 0 ) .. " in bags",
			( status and status.missing or 0 ) .. " missing",
		}
		local x = MAIN_R
		for k = 3, 1, -1 do
			local width = TextWidth( counts[k], 6.5 )
			legend[k].label:SetText( counts[k] )
			legend[k].label:SetLeft( x - width )
			legend[k].label:SetWidth( width + 12 )   -- room for a low estimate; it only runs into the gap
			legend[k].square:SetLeft( x - width - 13 )
			x = x - width - 13 - 14
		end

	end

	self.RenderHeader = RenderHeader

	local function RenderSidebarStore( set )

		local shown = set ~= nil
		self.storeButton:SetVisible( shown )
		storeNote:SetVisible( shown )
		if not shown then return end

		local store = WARDROBE.StoreButtonState( WARDROBE.Settings.selected )
		self.storeButton:SetText( store.text )
		self.storeButton:SetEnabled( store.enabled )
		storeNote:SetText( store.note )
		storeNote:SetForeColor( store.noteColor )

	end

	local function RenderStorageInfo( set )
		local chests = WARDROBE.Settings.chests or {}
		local chest = WARDROBE.SetChest( set )
		chestLabel:SetText( chest and chest.name or "(not read yet)" )
		chestLabel:SetForeColor( chest and C.text or C.dim )
		SetChestBoxEnabled( set ~= nil and #chests > 1 )
		if chestList:IsVisible() then RenderChestList() end
		local marked = WARDROBE.StoreCounts( set )
		tickedLine:SetText( Pieces( marked ) .. " ticked" )
	end

	Render = function()

		local sets = Sets()
		local state = WARDROBE.State
		local selected = WARDROBE.Settings.selected
		local set = sets[ selected ]
		local status = set and state and state.statuses[ selected ] or nil

		RenderList( sets, state, selected )

		wearing:SetText( WARDROBE.ActiveText() )
		wearing:SetVisible( #sets > 0 )

		self.newButton:SetTop( set and 481 or 551 )
		RenderSidebarStore( set )

		if ( buttonCheck:IsChecked() and true or false ) ~= ( WARDROBE.Settings.button.visible and true or false ) then
			checkGuard = true
			buttonCheck:SetChecked( WARDROBE.Settings.button.visible )
			checkGuard = false
		end

		-- set only when different: rewriting the box moves the caret while someone is typing
		local name = set and tostring( set.name ) or ""
		if nameBox:GetText() ~= name then
			nameGuard = true
			nameBox:SetText( name )
			nameGuard = false
		end

		self.finishButton:SetEnabled( set ~= nil and set.finish ~= nil )

		for _, control in ipairs( emptyGroup ) do control:SetVisible( set == nil ) end

		local tab = self.tab
		local grid = set ~= nil and tab ~= "manage"

		for _, control in ipairs( setGroup ) do control:SetVisible( set ~= nil ) end
		for _, control in ipairs( gridGroup ) do control:SetVisible( grid ) end
		for _, control in ipairs( manageGroup ) do control:SetVisible( set ~= nil and tab == "manage" ) end

		for key, label in pairs( tabs ) do
			label:SetBackColor( key == tab and C.tabOn or C.tabOff )
			label:SetForeColor( key == tab and C.tabTextOn or C.tabTextOff )
		end

		self.shownSet, self.shownStatus = set, status
		self.slot:Update( set and status or nil )

		if set == nil then
			for c = 1, #self.cells do self.cells[c].storeBox:SetVisible( false ) end
			return
		end

		RenderHeader( set, status )

		local repaired = false
		local storageTab = tab == "storage"

		for c = 1, #self.cells do
			local cell = self.cells[c]
			PlaceCellText( cell, storageTab )
			repaired = RenderCell( cell, set, status, storageTab ) or repaired
			if not grid then
				cell.storeBox:SetVisible( false )
				cell.takeOffBox:SetVisible( false )
			end
		end

		if repaired then WARDROBE.Save() end

		if storageTab then RenderStorageInfo( set ) end
		if grid then self:RenderInfo() end

	end

	SelectTab = function( key )
		if self.tab == key then return end
		Disarm()
		CloseChests()
		self.tab = key
		self.hovered = nil
		Render()
	end

	function self:SelectTab( key ) SelectTab( key ) end

	function self:Update()
		if window:IsVisible() then Render() end
	end

	-- the window opens on Gear; the tab is not saved
	function self:Show()
		if not window:IsVisible() then self.tab = "gear" end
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
		Disarm()
		for k = 1, #rowViews do rowViews[k]:Dispose() end
		for c = 1, #self.cells do
			self.cells[c].box.DragDrop = nil
			self.cells[c].box.MouseClick = nil
			self.cells[c].box.MouseEnter = nil
			self.cells[c].box.MouseLeave = nil
			self.cells[c].storeBox.CheckedChanged = nil
			self.cells[c].takeOffBox.CheckedChanged = nil
		end
		for _, label in pairs( tabs ) do label.MouseClick = nil end
		scrollBar.ValueChanged = nil
		dropBar.ValueChanged = nil
		chestBox.MouseClick, chestBox.MouseEnter, chestBox.MouseLeave = nil, nil, nil
		catcher.MouseClick, catcher.MouseDown = nil, nil
		for r = 1, #chestRows do
			local row = chestRows[r].control
			row.MouseEnter, row.MouseLeave, row.MouseClick, row.MouseWheel = nil, nil, nil, nil
		end
		buttonCheck.CheckedChanged = nil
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
