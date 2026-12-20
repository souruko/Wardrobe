---------------------------------------------------------------------------------------------------
-- Wardrobe - the rotating equip button
---------------------------------------------------------------------------------------------------
-- A plugin cannot equip an item; only a real click on a Quickslot holding the item does (SequenceBars,
-- ItemAssist and Bovven's StatsToolbox all rely on this). So "put the set back on" is one Quickslot
-- that always holds the next piece in the bags: click it, the piece goes on, the bags and equipment
-- fire their events, the set is re-read and the button loads the following piece. A full set is one
-- click per missing piece.
--
-- Two ways to hold the piece, both used with a right-click:
--
--   ItemControl  the default. It is the game's own item button, given the live Item read from the
--                bags - the same control Prime Bags draws every bag item with, and right-clicking
--                it uses (equips) the item just as in the bags. No shortcut data is needed, so
--                nothing has to be linked.
--   Quickslot    when the piece happens to be linked (it was dropped on Wardrobe, Match.lua): a
--                Quickslot loaded from that data, set to use on right-click too, so it also takes a
--                left-click. With several linked copies of one name (two equal rings) the copies are
--                tried in turn: if the same piece is still due after an equipment change, or a
--                click changed nothing, the next copy is loaded. If the game refuses every copy the
--                ItemControl takes over.
--
-- Dropping an item onto the quickslot links it; the drop itself is undone.
--
-- WARDROBE.EquipSlot is the 40x40 button itself and is used twice: in the set window and on screen.
---------------------------------------------------------------------------------------------------

WARDROBE.EquipSlot = {}

local FRAME = WARDROBE.SlotSize + 4
local CLICK_CHECK = 1.5   -- seconds after a click with no equip before the next copy is tried

local slotCount = 0

function WARDROBE.EquipSlot.New( parent, left, top )

	slotCount = slotCount + 1

	local self = { item = nil, key = nil, attempt = 0, data = nil, status = nil }
	local timerKey = "click:" .. slotCount

	local frame = Turbine.UI.Control()
	frame:SetParent( parent )
	frame:SetPosition( left, top )
	frame:SetSize( FRAME, FRAME )
	frame:SetBackColor( WARDROBE.Colors.none )
	self.frame = frame

	local inner = Turbine.UI.Control()
	inner:SetParent( frame )
	inner:SetPosition( 2, 2 )
	inner:SetSize( WARDROBE.SlotSize, WARDROBE.SlotSize )
	inner:SetBackColor( WARDROBE.Colors.iconBg )
	inner:SetMouseVisible( false )

	-- the set's art, shown once everything is on: a picture of the set rather than a word
	-- Drawn like the game draws an item: its background, quality frame and icon stacked, each in
	-- AlphaBlend. On the default blend mode the icon's transparent parts do not blend with what is
	-- behind (seen in game; LootLogs/UI/Window/LootRow.lua explains the rule).
	local art = Turbine.UI.Control()
	art:SetParent( frame )
	art:SetPosition( 4, 4 )
	art:SetSize( WARDROBE.IconSize, WARDROBE.IconSize )
	art:SetMouseVisible( false )
	art:SetVisible( false )
	self.art = art

	local artLayers = {}
	for _, name in ipairs( { "background", "quality", "icon" } ) do
		local layer = Turbine.UI.Control()
		layer:SetParent( art )
		layer:SetSize( WARDROBE.IconSize, WARDROBE.IconSize )
		layer:SetMouseVisible( false )
		layer:SetBlendMode( Turbine.UI.BlendMode.AlphaBlend )
		layer:SetVisible( false )
		artLayers[ name ] = layer
	end
	self.artLayers = artLayers

	-- shows images ({ background, quality, icon } or a bare icon id); false if there is no icon
	local function ShowArt( images )

		if type( images ) == "number" then images = { icon = images } end
		if images == nil or images.icon == nil then return false end

		for name, layer in pairs( artLayers ) do
			local id = tonumber( images[ name ] )
			local ok = id ~= nil and pcall( function() layer:SetBackground( id ) end )
			layer:SetVisible( ok and true or false )
		end

		if not artLayers.icon:IsVisible() then return false end

		art:SetVisible( true )
		return true

	end

	local quickslot = Turbine.UI.Lotro.Quickslot()
	quickslot:SetParent( frame )
	quickslot:SetPosition( 2, 2 )
	quickslot:SetSize( WARDROBE.SlotSize, WARDROBE.SlotSize )
	quickslot:SetUseOnRightClick( true )
	quickslot:SetVisible( false )
	self.quickslot = quickslot

	-- the game's item button. Native size, centred: forcing an ItemControl smaller clips its art
	-- (ItemAssist/SlotWindow.lua). Mouse-visible, unlike the window's cells: it is right-clicked.
	local itemControl = Turbine.UI.Lotro.ItemControl()
	local itemWidth, itemHeight = itemControl:GetSize()
	if ( tonumber( itemWidth ) or 0 ) <= 0 or ( tonumber( itemHeight ) or 0 ) <= 0 then
		itemWidth, itemHeight = WARDROBE.SlotSize, WARDROBE.SlotSize
		itemControl:SetSize( itemWidth, itemHeight )
	end
	itemControl:SetParent( frame )
	itemControl:SetPosition( math.floor( ( FRAME - itemWidth ) / 2 ), math.floor( ( FRAME - itemHeight ) / 2 ) )
	itemControl:SetVisible( false )
	self.itemControl = itemControl

	local mark = Turbine.UI.Label()
	mark:SetParent( frame )
	mark:SetPosition( 2, 2 )
	mark:SetSize( WARDROBE.SlotSize, WARDROBE.SlotSize )
	mark:SetMouseVisible( false )
	mark:SetFont( Turbine.UI.Lotro.Font.TrajanProBold16 )
	mark:SetFontStyle( Turbine.UI.FontStyle.Outline )
	mark:SetOutlineColor( Turbine.UI.Color.Black )
	mark:SetForeColor( Turbine.UI.Color.White )
	mark:SetTextAlignment( Turbine.UI.ContentAlignment.MiddleCenter )
	self.mark = mark

	-- how many pieces are still not on, in the corner over the item like a stack count.
	-- Mouse-invisible, so the click still reaches the quickslot underneath.
	local badge = Turbine.UI.Label()
	badge:SetParent( frame )
	badge:SetPosition( 2, 2 )
	badge:SetSize( WARDROBE.SlotSize - 1, WARDROBE.SlotSize )
	badge:SetMouseVisible( false )
	badge:SetFont( Turbine.UI.Lotro.Font.TrajanProBold16 )
	badge:SetFontStyle( Turbine.UI.FontStyle.Outline )
	badge:SetOutlineColor( Turbine.UI.Color.Black )
	badge:SetForeColor( WARDROBE.Colors.count )
	badge:SetTextAlignment( Turbine.UI.ContentAlignment.BottomRight )
	self.badge = badge

	---------------------------------------------------------------------------------------------------
	-- the complete button. Once the whole set is on, the button shows the set's picture, and the
	-- frame takes a drop: whatever the player drops (an item, a skill, an emote) becomes the set's
	-- finish shortcut (WARDROBE.Finish), shown on a quickslot of its own in place of the picture.
	--
	-- In game, a quickslot here drew a plain black square both when empty and when loaded with the
	-- main hand's link data, covering the picture. So none is shown unless the player dropped one.
	-- A quickslot cannot be emptied (SetShortcut( nil ) misbehaves): going back to "nothing" means a
	-- new, never-loaded one.
	---------------------------------------------------------------------------------------------------

	local finishSlot, finishKey = nil, nil
	local restoringFinish = false

	local function NewFinishSlot()

		if finishSlot ~= nil then
			finishSlot.ShortcutChanged = nil
			finishSlot.MouseEnter = nil
			finishSlot:SetVisible( false )
			finishSlot:SetParent( nil )
		end

		finishSlot = Turbine.UI.Lotro.Quickslot()
		finishSlot:SetParent( frame )
		finishSlot:SetPosition( 2, 2 )
		finishSlot:SetSize( WARDROBE.SlotSize, WARDROBE.SlotSize )
		finishSlot:SetVisible( false )
		finishKey = nil
		self.finishSlot = finishSlot

		finishSlot.MouseEnter = function() if self.onHover ~= nil then self.onHover() end end

		finishSlot.ShortcutChanged = function()
			if restoringFinish then return end
			local dropped = nil
			pcall( function() dropped = finishSlot:GetShortcut() end )
			finishKey = nil
			WARDROBE.SetFinish( dropped )
		end

	end

	NewFinishSlot()

	-- loads kind/data unless it is already there; false when the game refuses it
	local function LoadFinish( finish )

		local key = tostring( finish.type ) .. ":" .. tostring( finish.data )

		if key == finishKey then return true end

		restoringFinish = true
		local ok = pcall( function()
			finishSlot:SetShortcut( Turbine.UI.Lotro.Shortcut( finish.type, finish.data ) )
		end )
		finishSlot:SetSize( WARDROBE.SlotSize, WARDROBE.SlotSize )
		restoringFinish = false

		finishKey = ok and key or nil

		return ok

	end

	-- layers: quickslots and the item button at the bottom, the art over an empty finish slot, the
	-- labels over everything. All of it but the quickslots is mouse-invisible.
	WARDROBE.ForceZOrder( art, 5 )
	WARDROBE.ForceZOrder( mark, 10 )
	WARDROBE.ForceZOrder( badge, 10 )


	local restoring = false

	-- never SetShortcut( nil ): the shared Turbine library's wrapper calls SetVisible( value ) with it
	-- (TbdBars/Elements/QuickslotWindow.lua), so an empty button is hidden instead
	local function Load( data )

		restoring = true

		local ok = pcall( function()
			quickslot:SetShortcut( Turbine.UI.Lotro.Shortcut( Turbine.UI.Lotro.ShortcutType.Item, data ) )
		end )

		-- a drop leaves the quickslot at some other size; restate it
		quickslot:SetSize( WARDROBE.SlotSize, WARDROBE.SlotSize )

		restoring = false

		return ok

	end

	-- whatever lands on the button is linked, then the button's own item is put back. SetAllowDrop
	-- ( false ) does not stop a drop onto a Quickslot. ShortcutChanged carries no args.
	quickslot.ShortcutChanged = function()

		if restoring then return end

		local dropped = nil
		pcall( function() dropped = quickslot:GetShortcut() end )

		local entry = WARDROBE.EntryFromShortcut( 0, dropped )

		if entry ~= nil and entry.name ~= "?" then
			local set = WARDROBE.Settings.sets[ WARDROBE.Settings.selected ]
			local fresh = WARDROBE.Link( entry.name, entry.data )
			-- the set's piece of that name gets this exact copy, as a drop on its slot would give it
			local piece = WARDROBE.AttachLink( set, entry.name, entry.data )
			if piece ~= nil then
				Turbine.Shell.WriteLine( "Wardrobe: " .. entry.name .. " linked to " .. WARDROBE.SlotLabel( piece.slot ) .. " of " .. set.name .. "." )
			elseif fresh then
				Turbine.Shell.WriteLine( "Wardrobe: linked " .. entry.name .. ". To tie it to a set's slot, drop it on that slot in the window." )
			end
			if fresh or piece ~= nil then WARDROBE.Save() end
		end

		self.data = nil

		if self.status ~= nil then
			self:Update( self.status )
		end

		if WARDROBE.Refresh ~= nil then
			WARDROBE.Refresh( false )
		end

	end

	-- with the quickslot hidden the frame takes the click: that is the take-off step
	-- a drop on the complete picture becomes the set's own shortcut; the item itself stays put
	frame:SetAllowDrop( true )
	frame.DragDrop = function( sender, args )
		if not self.complete or args == nil or args.DragDropInfo == nil then return end
		local dropped = nil
		pcall( function() dropped = args.DragDropInfo:GetShortcut() end )
		pcall( function() args.DragDropInfo:SetSuccessful( false ) end )
		WARDROBE.SetFinish( dropped )
	end

	frame.MouseClick = function( sender, args )
		if args ~= nil and args.Button ~= nil and args.Button ~= Turbine.UI.MouseButton.Left then return end
		local step = self.takeOff
		if step == nil then return end
		if WARDROBE.TakeOff( step.item ) then
			self:Pending( WARDROBE.Colors.takeOff )
		end
	end

	-- a click that put nothing on means this copy's data is stale: try the next one
	quickslot.MouseClick = function()

		local key, attempt = self.key, self.attempt

		WARDROBE.After( timerKey, CLICK_CHECK, function()
			if self.key == key and self.attempt == attempt and quickslot:IsVisible() then
				self.attempt = self.attempt + 1
				self.data = nil
				self:Update( self.status )
			end
		end )

	end

	local function Show( color, text, textColor )
		self.item, self.data, self.takeOff = nil, nil, nil
		quickslot:SetVisible( false )
		itemControl:SetVisible( false )
		self.complete = false
		finishSlot:SetVisible( false )
		art:SetVisible( false )
		badge:SetText( "" )
		frame:SetBackColor( color )
		mark:SetForeColor( textColor or Turbine.UI.Color.White )
		mark:SetText( text )
	end

	-- waiting for the game to report a change the button caused
	function self:Pending( color )
		Show( color, "..." )
	end

	-- the set's main-hand piece, else its chest, else its first: live art when the item is about
	local function SetArt( status )

		local record = status.bySlot[16] or status.bySlot[2]

		if record == nil then
			for _, any in pairs( status.bySlot ) do record = any; break end
		end

		if record == nil then return false end

		return ShowArt( WARDROBE.ItemImages( record.candidate and record.candidate.item ) or WARDROBE.EntryImages( record.entry ) )

	end

	-- status is the selected set's WARDROBE.Status, or nil when there is no set
	function self:Update( status )

		self.status = status

		if status == nil or status.total == 0 then
			self.key = nil
			Show( WARDROBE.Colors.none, "-" )
			return
		end

		if status.missing > 0 then
			-- the count of missing pieces, in red, on the button face
			Show( WARDROBE.Colors.missing, tostring( status.missing ), WARDROBE.Colors.count )
			return
		end

		-- the slot's current item has to come off first: show it with OFF; a click takes it off
		if status.takeOff ~= nil then
			Show( WARDROBE.Colors.takeOff, "OFF" )
			ShowArt( WARDROBE.ItemImages( status.takeOff.item ) )
			badge:SetText( tostring( status.inBags ) )
			self.takeOff = status.takeOff
			return
		end

		local next_ = status.next

		if next_ == nil then

			-- all on: a green frame round the player's own shortcut if they dropped one, else round
			-- the set's picture, which takes a drop through the frame
			self.key = nil
			Show( WARDROBE.Colors.worn, "" )
			self.complete = true

			local finish = status.finish

			if finish ~= nil and LoadFinish( finish ) then
				finishSlot:SetVisible( true )
				-- an item: its icon over the quickslot, which cannot draw a worn one. Mouse-invisible,
				-- so clicks and drops still reach the quickslot.
				ShowArt( WARDROBE.FinishImages( finish ) )
				return
			end

			if finishKey ~= nil then NewFinishSlot() end

			if not SetArt( status ) then mark:SetText( "OK" ) end
			return

		end

		local key = tostring( next_.entry.slot ) .. ":" .. tostring( next_.entry.name )

		if key ~= self.key then
			self.key, self.attempt, self.data = key, 0, nil
		elseif self.equipChanged then
			-- the same piece is still due after an equip: that click used another copy
			self.attempt = self.attempt + 1
		end

		self.equipChanged = false

		local datas = next_.datas or {}
		local useQuickslot = false

		-- a linked piece: load the chosen copy, falling through to the others if the game refuses one
		for tries = 0, #datas - 1 do

			local data = datas[ ( ( self.attempt + tries ) % #datas ) + 1 ]

			if data == self.data and quickslot:IsVisible() then
				useQuickslot = true
				break   -- already on the button; reloading would reset a click in progress
			end

			if Load( data ) then
				self.data = data
				self.attempt = self.attempt + tries
				useQuickslot = true
				break
			end

		end

		if not useQuickslot then
			self.data = nil
			-- the live bag item, straight into the game's item button; set only when it changes
			if next_.item ~= self.item or next_.bagIndex ~= self.bagIndex or not itemControl:IsVisible() then
				itemControl:SetItem( next_.item )
			end
		end

		self.item, self.entry, self.bagIndex = next_.item, next_.entry, next_.bagIndex
		-- orange: this piece shares its name with another one in the set (Inventory.lua)
		frame:SetBackColor( next_.warn and WARDROBE.Colors.link or WARDROBE.Colors.inBags )
		art:SetVisible( false )
		mark:SetText( "" )
		badge:SetText( tostring( status.inBags ) )
		quickslot:SetVisible( useQuickslot )
		itemControl:SetVisible( not useQuickslot )

	end

	-- an item went on. If it is the one on the button, take it off the button until the re-read, so a
	-- quick second click cannot land on it. Live Items are compared by name: the event's Item need not
	-- be the same Lua object as the one read from the bags.
	-- the link data loaded on the quickslot, if item is the piece it was offering
	function self:LoadedData( item )
		if item == nil or self.entry == nil or self.data == nil or not quickslot:IsVisible() then return nil end
		if WARDROBE.ItemName( item ) ~= self.entry.name then return nil end
		return self.data
	end

	function self:Equipped( item )

		self.equipChanged = true
		WARDROBE.Cancel( timerKey )

		if item ~= nil and self.entry ~= nil and ( quickslot:IsVisible() or itemControl:IsVisible() )
			and WARDROBE.ItemName( item ) == self.entry.name then
			-- the bag slot it came from may still list it for a moment (Inventory.lua)
			WARDROBE.Consume( self.bagIndex, self.entry.name )
			Show( WARDROBE.Colors.inBags, "..." )
		end

	end

	function self:Dispose()
		WARDROBE.Cancel( timerKey )
		quickslot.ShortcutChanged = nil
		quickslot.MouseClick = nil
		frame.MouseClick = nil
		quickslot:SetVisible( false )
		itemControl:SetVisible( false )
		finishSlot.ShortcutChanged = nil
		finishSlot.MouseEnter = nil
		finishSlot:SetVisible( false )
		frame.DragDrop = nil
		frame:SetVisible( false )
		frame:SetParent( nil )
	end

	return self

end

---------------------------------------------------------------------------------------------------
-- a one-line summary of a status, shared by the window and the floating button
---------------------------------------------------------------------------------------------------

function WARDROBE.Summary( status )

	if status == nil then return "No set selected" end
	if status.total == 0 then return "Empty set" end
	if status.missing > 0 then return "Blocked: " .. status.missing .. " missing" end
	if status.inBags == 0 then return "Complete" end

	return status.inBags .. ( status.inBags == 1 and " piece" or " pieces" ) .. " to equip"

end

function WARDROBE.SummaryColor( status )
	if status ~= nil and status.missing > 0 then return WARDROBE.Colors.missing end
	if WARDROBE.IsComplete( status ) then return WARDROBE.Colors.worn end
	return WARDROBE.Colors.text
end

-- "Wearing: Raid DPS (18/20)", or "" when no set is being worn
function WARDROBE.ActiveText()

	local state = WARDROBE.State

	if state == nil or state.active == nil then return "" end

	local set = WARDROBE.Settings.sets[ state.active ]
	local status = state.statuses[ state.active ]

	if set == nil or status == nil then return "" end

	return "Wearing: " .. set.name .. " (" .. status.worn .. "/" .. status.total .. ")"

end

-- "Raid DPS (18/20)": a set's name and how much of it is on, for the hover panel's title bar
function WARDROBE.WornCount( set, status )

	if set == nil or status == nil then return "" end

	return tostring( set.name ) .. " (" .. status.worn .. "/" .. status.total .. ")"

end

---------------------------------------------------------------------------------------------------
-- the on-screen button
---------------------------------------------------------------------------------------------------
-- The equip slot with the selected set's name above it, outlined text with no backing so it reads
-- over the world: green once the whole set is on, grey while anything is left. When pieces are
-- missing the button face shows how many, in red (orange: how many still need linking). Hovering
-- the button or the name opens a panel beside the button:
--
--   title     the selected set's name and how much of it is on -
--             drag it to move the button, click it to open the window
--   one row per set, with how much of it is on - click a row to make it the selected set
--   summary   what the button is doing, and the set being worn
--
-- The panel is its own top-level window (a window clips its children) and closes a moment after the
-- mouse has left both it and the button. That is polled rather than taken from MouseLeave, because
-- moving from the button onto the panel leaves the one before it enters the other.
---------------------------------------------------------------------------------------------------

WARDROBE.EquipButton = {}

local PANEL_W  = 210
local NAME_W   = 160   -- the name above the button; wider than the button so a long name fits
local LINE_H   = 16
local ROW_H    = 20
local GAP      = 4
local BUTTON_X = math.floor( ( NAME_W - FRAME ) / 2 )   -- the button, centred under the name
local BUTTON_Y = LINE_H + 2
local WINDOW_H = BUTTON_Y + FRAME
local POLL     = 0.1
local LINGER   = 0.35
local DRAG_PX  = 4

local FONT = Turbine.UI.Lotro.Font.Verdana12

local function Line( parent, left, top, width, color )
	local label = Turbine.UI.Label()
	label:SetParent( parent )
	label:SetPosition( left, top )
	label:SetSize( width, LINE_H )
	label:SetFont( FONT )
	label:SetTextAlignment( Turbine.UI.ContentAlignment.MiddleLeft )
	label:SetForeColor( color )
	label:SetMouseVisible( false )
	return label
end

local function Inside( window, x, y )
	if not window:IsVisible() then return false end
	local left, top = window:GetPosition()
	local width, height = window:GetSize()
	return x >= left and x < left + width and y >= top and y < top + height
end

function WARDROBE.EquipButton.New()

	local self = { rows = {} }

	local window = WARDROBE.TopWindow( NAME_W, WINDOW_H )
	self.window = window

	self.slot = WARDROBE.EquipSlot.New( window, BUTTON_X, BUTTON_Y )

	-- the set name above the button. The label is mouse-invisible; a transparent control under it
	-- catches the hover. No SetMultiline( false ): a single-line label does not draw the outline
	-- (Gristle).
	local nameArea = Turbine.UI.Control()
	nameArea:SetParent( window )
	nameArea:SetPosition( 0, 0 )
	nameArea:SetSize( NAME_W, LINE_H )
	self.nameArea = nameArea

	local nameLabel = Turbine.UI.Label()
	nameLabel:SetParent( nameArea )
	nameLabel:SetSize( NAME_W, LINE_H )
	nameLabel:SetFont( FONT )
	nameLabel:SetFontStyle( Turbine.UI.FontStyle.Outline )
	nameLabel:SetOutlineColor( Turbine.UI.Color.Black )
	nameLabel:SetTextAlignment( Turbine.UI.ContentAlignment.MiddleCenter )
	nameLabel:SetMouseVisible( false )
	self.nameLabel = nameLabel

	---------------------------------------------------------------------------------------------------
	-- the hover panel
	---------------------------------------------------------------------------------------------------

	local panel = WARDROBE.TopWindow( PANEL_W, 100 )
	panel:SetBackColor( Turbine.UI.Color( 0.85, 0.03, 0.03, 0.03 ) )
	self.panel = panel

	-- always above the button's window. That window is NAME_W wide, so its empty right side covers
	-- the panel's top FRAME pixels (title and first set row). Right-clicking the button to equip
	-- raises it, and without this its transparent area then swallowed clicks on the first row.
	WARDROBE.ForceZOrder( window, 0 )
	WARDROBE.ForceZOrder( panel, 1 )

	-- the title is the drag handle and the way into the set window
	local handle = Turbine.UI.Control()
	handle:SetParent( panel )
	handle:SetPosition( 0, 0 )
	handle:SetSize( PANEL_W, LINE_H + 6 )
	handle:SetBackColor( Turbine.UI.Color( 0.9, 0.18, 0.15, 0.08 ) )
	self.handle = handle

	-- a button at the right of the title that opens the set window
	local OPEN_W = 50
	local openButton = Turbine.UI.Lotro.Button()
	openButton:SetParent( handle )
	openButton:SetSize( OPEN_W, 20 )
	openButton:SetPosition( PANEL_W - OPEN_W - 2, 1 )
	openButton:SetText( "Open" )
	openButton.Click = function()
		self:ClosePanel()
		if WARDROBE.Window ~= nil then WARDROBE.Window:Show() end
	end
	self.openButton = openButton

	local summary = Line( panel, 6, 0, PANEL_W - 12, WARDROBE.Colors.text )
	local active  = Line( handle, 6, 3, PANEL_W - OPEN_W - 12, WARDROBE.Colors.text )
	local hint    = Line( panel, 6, 0, PANEL_W - 12, WARDROBE.Colors.dim )

	-- orange, only while the selected set has same-named pieces nobody has dragged on yet
	local warning = Line( panel, 6, 0, PANEL_W - 12, WARDROBE.Colors.link )
	warning:SetVisible( false )
	self.warning = warning

	local ROWS_TOP = LINE_H + 8   -- the set rows sit directly under the title

	local function Place()
		local settings = WARDROBE.Settings.button
		local left, top = WARDROBE.RatioToPixel( settings.left, settings.top )
		left, top = WARDROBE.ClampToScreen( left, top, NAME_W, WINDOW_H )
		window:SetPosition( left, top )
	end

	-- beside the button, on whichever side has the room
	local function PlacePanel()

		local left, top = window:GetPosition()
		local _, height = panel:GetSize()

		local x = left + BUTTON_X + FRAME + GAP

		if x + PANEL_W > WARDROBE.ScreenWidth then
			x = left + BUTTON_X - GAP - PANEL_W
		end

		if x < 0 then x = 0 end

		local y = top + BUTTON_Y
		if y + height > WARDROBE.ScreenHeight then y = WARDROBE.ScreenHeight - height end
		if y < 0 then y = 0 end

		panel:SetPosition( x, y )

	end

	Place()

	local function ClearRows()
		for i = 1, #self.rows do
			self.rows[i].row.MouseClick = nil
			self.rows[i].row:SetVisible( false )
			self.rows[i].row:SetParent( nil )
		end
		self.rows = {}
	end

	local function RenderPanel()

		ClearRows()

		local sets = WARDROBE.Settings.sets
		local selected = WARDROBE.Settings.selected
		local state = WARDROBE.State
		local set = sets[ selected ]
		local status = set and state and state.statuses[ selected ] or nil

		summary:SetText( set and WARDROBE.Summary( status ) or "No sets yet" )
		summary:SetForeColor( WARDROBE.SummaryColor( status ) )
		active:SetText( WARDROBE.WornCount( set, status ) )

		local y = ROWS_TOP

		for i = 1, #sets do

			local index = i
			local rowStatus = state and state.statuses[i] or nil

			local row = Turbine.UI.Control()
			row:SetParent( panel )
			row:SetPosition( 4, y )
			row:SetSize( PANEL_W - 8, ROW_H - 2 )
			row:SetBackColor( i == selected and WARDROBE.Colors.selected or WARDROBE.Colors.rowBg )
			row.MouseClick = function( sender, args )
				if args ~= nil and args.Button ~= nil and args.Button ~= Turbine.UI.MouseButton.Left then return end
				WARDROBE.Select( index )
			end

			local name = Line( row, 4, 1, PANEL_W - 60, WARDROBE.IsComplete( rowStatus ) and WARDROBE.Colors.worn or WARDROBE.Colors.text )
			name:SetText( sets[i].name )

			-- "!" in orange: this set has same-named pieces that are not linked
			local rowUnlinked = #WARDROBE.UnlinkedDuplicates( sets[i] ) > 0
			local countColor = WARDROBE.IsBlocked( rowStatus ) and WARDROBE.SummaryColor( rowStatus )
				or ( rowUnlinked and WARDROBE.Colors.link or WARDROBE.Colors.dim )
			local count = Line( row, PANEL_W - 60, 1, 48, countColor )
			count:SetTextAlignment( Turbine.UI.ContentAlignment.MiddleRight )
			count:SetText( rowStatus and ( ( rowUnlinked and "! " or "" ) .. rowStatus.worn .. "/" .. rowStatus.total ) or "" )

			self.rows[i] = { row = row, index = index, count = count }
			y = y + ROW_H

		end

		-- under the set rows: what the button is doing
		summary:SetTop( y + 2 )
		y = y + LINE_H + 2

		-- below that: same-named pieces of the selected set nobody has dragged on yet
		local unlinked = #WARDROBE.UnlinkedDuplicates( set )
		if unlinked > 0 then
			warning:SetTop( y + 2 )
			warning:SetText( "! " .. unlinked .. " duplicates not linked" )
			warning:SetVisible( true )
			y = y + LINE_H + 2
		else
			warning:SetVisible( false )
		end

		-- only with no sets: how to make one
		if #sets == 0 then
			hint:SetTop( y + 2 )
			hint:SetText( "Click Open to make a set." )
			hint:SetVisible( true )
			y = y + LINE_H + 2
		else
			hint:SetVisible( false )
		end

		panel:SetHeight( y + 6 )
		PlacePanel()

	end

	---------------------------------------------------------------------------------------------------
	-- open on hover, close a moment after the mouse has left both windows
	---------------------------------------------------------------------------------------------------

	local outsideSince = nil
	local dragging = false

	local function Poll()

		if not panel:IsVisible() then return end

		local x, y = Turbine.UI.Display.GetMousePosition()

		if dragging or Inside( window, x, y ) or Inside( panel, x, y ) then
			outsideSince = nil
		else
			local now = Turbine.Engine.GetGameTime()
			outsideSince = outsideSince or now
			if now - outsideSince >= LINGER then
				self:ClosePanel()
				return
			end
		end

		WARDROBE.After( "hover", POLL, Poll )

	end

	function self:OpenPanel()
		if not window:IsVisible() then return end
		outsideSince = nil
		RenderPanel()
		panel:SetVisible( true )
		WARDROBE.After( "hover", POLL, Poll )
	end

	function self:ClosePanel()
		WARDROBE.Cancel( "hover" )
		panel:SetVisible( false )
	end

	local function Hover()
		if not panel:IsVisible() then self:OpenPanel() end
	end

	self.slot.frame.MouseEnter = Hover
	self.slot.quickslot.MouseEnter = Hover
	self.slot.itemControl.MouseEnter = Hover
	self.slot.onHover = Hover
	nameArea.MouseEnter = Hover

	---------------------------------------------------------------------------------------------------
	-- the title: drag to move, click to open the window
	---------------------------------------------------------------------------------------------------

	local press = nil

	handle.MouseDown = function( sender, args )
		if args.Button ~= Turbine.UI.MouseButton.Left then return end
		local x, y = Turbine.UI.Display.GetMousePosition()
		local left, top = window:GetPosition()
		press = { x = x, y = y, left = left, top = top, moved = false }
	end

	handle.MouseMove = function()
		if press == nil then return end
		local x, y = Turbine.UI.Display.GetMousePosition()
		if not press.moved and math.abs( x - press.x ) + math.abs( y - press.y ) < DRAG_PX then return end
		press.moved = true
		dragging = true
		local left, top = WARDROBE.ClampToScreen( press.left + x - press.x, press.top + y - press.y, NAME_W, WINDOW_H )
		window:SetPosition( left, top )
		PlacePanel()
	end

	handle.MouseUp = function()

		if press == nil then return end

		local moved = press.moved
		press = nil
		dragging = false

		if moved then
			local left, top = window:GetPosition()
			WARDROBE.Settings.button.left, WARDROBE.Settings.button.top = WARDROBE.PixelToRatio( left, top )
			WARDROBE.Save()
		elseif WARDROBE.Window ~= nil then
			self:ClosePanel()
			WARDROBE.Window:Toggle()
		end

	end

	---------------------------------------------------------------------------------------------------

	function self:Update()

		local state = WARDROBE.State
		local selected = WARDROBE.Settings.selected
		local set = WARDROBE.Settings.sets[ selected ]
		local status = set and state and state.statuses[ selected ] or nil

		self.slot:Update( status )

		-- green once the whole set is on, grey while anything is left to do
		nameLabel:SetText( set and set.name or "Wardrobe" )
		nameLabel:SetForeColor( WARDROBE.IsComplete( status ) and WARDROBE.Colors.worn or WARDROBE.Colors.dim )

		window:SetVisible( WARDROBE.Settings.button.visible )

		if not WARDROBE.Settings.button.visible then
			self:ClosePanel()
		elseif panel:IsVisible() then
			RenderPanel()
		end

	end

	function self:Place() Place() end

	function self:Dispose()
		ClearRows()
		self:ClosePanel()
		handle.MouseDown, handle.MouseMove, handle.MouseUp = nil, nil, nil
		openButton.Click = nil
		self.slot.frame.MouseEnter = nil
		self.slot.quickslot.MouseEnter = nil
		self.slot.itemControl.MouseEnter = nil
		self.slot.onHover = nil
		nameArea.MouseEnter = nil
		self.slot:Dispose()
		panel:SetParent( nil )
		window:SetVisible( false )
		window:SetParent( nil )
	end

	return self

end
