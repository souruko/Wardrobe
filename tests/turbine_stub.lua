--=================================================================================================
--= Just enough Turbine to load and drive the real Wardrobe source under a desktop Lua 5.1.
--= Copied from ItemAssist/tests/turbine_stub.lua (itself from Gristle's) and extended with the
--= Backpack and the context menu.
--=
--= This is NOT loaded by the game. Nothing imports it from Main.lua, so tests/ is inert in the
--= client. It cannot test drawing - it tests the arithmetic, the event plumbing, the dirty flags
--= and the savefile round trip, which is where the bugs actually are.
--=================================================================================================

local stub = {}

stub.clock = 0
stub.lines = {}
stub.store = {}       -- [scope][key] = data, the fake PluginData disk
stub.setCounts = {}   -- [control][setter] = times called, for dirty-flag assertions

---------------------------------------------------------------------------------------------------
-- a control
---------------------------------------------------------------------------------------------------

local function count( control, setter )
	stub.setCounts[ control ] = stub.setCounts[ control ] or {}
	stub.setCounts[ control ][ setter ] = ( stub.setCounts[ control ][ setter ] or 0 ) + 1
end

local function NewControl( kind )

	local c = {
		_kind    = kind,
		_items   = {},
		_left    = 0,
		_top     = 0,
		_width   = 0,
		_height  = 0,
		_visible = true,
		_mouse   = true,
		_opacity = 1,
		_zorder  = 0,
		_text    = "",
	}

	-- children are tracked so layout can be checked off-screen: "does any control stick out of the
	-- row that owns it" is a real bug class, and the options panel is hand-placed co-ordinates all
	-- the way down
	function c:SetParent( p )

		if self._parent ~= nil and self._parent._children ~= nil then
			for i = 1, #self._parent._children do
				if self._parent._children[i] == self then
					table.remove( self._parent._children, i )
					break
				end
			end
		end

		self._parent = p

		if p ~= nil then
			p._children = p._children or {}
			table.insert( p._children, self )
		end

	end

	function c:GetParent()             return self._parent end
	function c:GetChildren()           return self._children or {} end

	function c:SetPosition( l, t )     count( self, "SetPosition" ); self._left, self._top = l, t end
	function c:GetPosition()           return self._left, self._top end
	function c:SetLeft( l )            self._left = l end
	function c:GetLeft()               return self._left end
	function c:SetTop( t )             self._top = t end
	function c:GetTop()                return self._top end

	function c:SetSize( w, h )         count( self, "SetSize" ); self._width, self._height = w, h end
	function c:GetSize()               return self._width, self._height end
	function c:SetWidth( w )           count( self, "SetWidth" ); self._width = w end
	function c:GetWidth()              return self._width end
	function c:SetHeight( h )          self._height = h end
	function c:GetHeight()             return self._height end

	function c:SetVisible( v )         self._visible = v and true or false end
	function c:IsVisible()             return self._visible end
	function c:SetMouseVisible( v )    self._mouse = v and true or false end
	function c:IsMouseVisible()        return self._mouse end

	function c:SetBackColor( x )       count( self, "SetBackColor" ); self._backColor = x end
	function c:GetBackColor()          return self._backColor end
	function c:SetForeColor( x )       self._foreColor = x end
	function c:GetForeColor()          return self._foreColor end

	function c:SetOpacity( o )         self._opacity = o end
	function c:GetOpacity()            return self._opacity end
	function c:SetZOrder( z )          self._zorder = z end
	function c:GetZOrder()             return self._zorder end

	function c:SetText( t )            count( self, "SetText" ); self._text = tostring( t ) end
	function c:GetText()               return self._text end

	-- recorded rather than ignored: which end of its box a label draws at is a real, testable
	-- layout decision even though the stub cannot draw it
	function c:SetTextAlignment( a ) self._alignment = a end
	function c:GetTextAlignment()    return self._alignment end

	-- accepted and ignored: they have no observable effect off-screen
	-- recorded: the outline is what keeps a readout legible over a bar, and "it has an outline but
	-- the engine chose its colour" looks identical to "it has none"
	function c:SetOutlineColor( x ) self._outlineColor = x end
	function c:GetOutlineColor()    return self._outlineColor end

	function c:SetFont( f ) self._font = f end
	function c:GetFont()    return self._font end
	function c:SetFontStyle( s ) self._fontStyle = s end
	function c:GetFontStyle()    return self._fontStyle end
	function c:SetMultiline() end
	function c:SetMarkupEnabled() end
	-- recorded: the class icon is a background, and which one is set - and whether the stretch
	-- sequence ran in the order that makes the engine scale it - is the whole of what can be checked
	function c:SetBackground( b )      count( self, "SetBackground" ); self._background = b end
	function c:GetBackground()         return self._background end
	function c:SetStretchMode( m )
		self._stretchLog = self._stretchLog or {}
		table.insert( self._stretchLog, m )
		self._stretch = m
	end
	function c:GetStretchMode()        return self._stretch end
	function c:AttachEdges( l, t, r, b ) self._edges = { l, t, r, b } end
	function c:GetEdges()              return self._edges end
	function c:SetBackColorBlendMode() end
	function c:SetBlendMode( v ) self._blend = v end
	function c:SetEnabled( v ) self._enabled = v and true or false end
	function c:IsEnabled() return self._enabled ~= false end
	function c:SetWantsKeyEvents() end
	function c:Focus() end
	function c:Activate() end
	function c:SetAllowDrop( v ) self._allowDrop = v and true or false end
	function c:GetAllowDrop() return self._allowDrop end

	-- Quickslot
	function c:SetShortcut( s ) count( self, "SetShortcut" ); self._shortcut = s end
	function c:GetShortcut() return self._shortcut end
	function c:SetUseOnRightClick( v ) self._rightClick = v end

	-- Quickslot / ItemControl
	function c:SetItem( i ) self._item = i end
	function c:GetItem() return self._item end

	function c:SetWantsUpdates( w )    self._wantsUpdates = w and true or false end
	function c:WantsUpdates()          return self._wantsUpdates and true or false end

	function c:SetChecked( v )         self._checked = v and true or false end
	function c:IsChecked()             return self._checked end

	-- EntityControl. Undocumented in the published API but real -- Potato and Gibberish3 both bind
	-- one this way -- so the stub carries it to keep the test honest about what is bound to what.
	function c:SetEntity( e )          self._entity = e end
	function c:GetEntity()             return self._entity end

	function c:AddItem( item )         table.insert( self._items, item ) end
	function c:GetItemCount()          return #self._items end
	function c:RemoveItem() end
	function c:Sort() end
	function c:SetMaxItemsPerLine() end

	-- scrolling. The stub cannot clip, so these only have to be recordable: the assertion worth
	-- making is that the options panel attached a scrollbar at all, since without one the rows past
	-- the viewport are simply unreachable in the client.
	function c:SetOrientation( o )          self._orientation = o end
	function c:GetOrientation()             return self._orientation end
	function c:SetVerticalScrollBar( bar )  self._vScroll = bar end
	function c:GetVerticalScrollBar()       return self._vScroll end
	function c:SetHorizontalScrollBar( bar ) self._hScroll = bar end

	-- ScrollBar
	function c:SetMinimum( v ) self._minimum = v end
	function c:GetMinimum() return self._minimum or 0 end
	function c:SetMaximum( v ) self._maximum = v end
	function c:GetMaximum() return self._maximum or 0 end
	function c:SetValue( v ) self._value = v end
	function c:GetValue() return self._value or 0 end

	return c

end

---------------------------------------------------------------------------------------------------
-- an actor: anything with vitals, used for the local player and for targets
---------------------------------------------------------------------------------------------------

function stub.NewActor( options )

	options = options or {}

	local a = {
		morale     = options.morale     or 1000,
		maxMorale  = options.maxMorale  or 1000,
		temp       = options.temp       or 0,
		maxTemp    = options.maxTemp    or 0,
		power      = options.power      or 500,
		maxPower   = options.maxPower   or 500,
		inCombat   = false,
		name       = options.name       or "Dummy",
		target     = nil,
	}

	function a:GetMorale()               return self.morale end
	function a:GetMaxMorale()            return self.maxMorale end
	function a:GetBaseMaxMorale()        return self.maxMorale end
	function a:GetTemporaryMorale()      return self.temp end
	function a:GetMaxTemporaryMorale()   return self.maxTemp end

	function a:GetPower()                return self.power end
	function a:GetMaxPower()             return self.maxPower end
	function a:GetBaseMaxPower()         return self.maxPower end
	function a:GetTemporaryPower()       return 0 end
	function a:GetMaxTemporaryPower()    return 0 end

	function a:GetName()                 return self.name end
	function a:IsInCombat()              return self.inCombat end
	function a:GetTarget()               return self.target end
	function a:GetParty()                return nil end

	-- present on players and monsters, absent on objects; Gristle duck-types on these
	if options.kind ~= "object" then
		function a:GetLevel() return options.level or 100 end
	end

	if options.kind == "player" then
		function a:GetAlignment() return 1 end
		-- on Player, not Actor: monsters and objects have no GetClass at all
		function a:GetClass() return options.class end
	end

	---------------------------------------------------------------------------------------------------
	-- fire an event the way the engine does, handling both a single handler and the table of
	-- handlers that GRISTLE.AddCallback builds. If this ever stops matching the real dispatcher the
	-- additive-callback scheme is broken, so it is deliberately exercised by every test.
	---------------------------------------------------------------------------------------------------
	function a:Fire( name )

		local handler = self[ name ]

		if type( handler ) == "function" then
			handler( self, {} )
		elseif type( handler ) == "table" then
			-- copied first: a handler is allowed to detach itself
			local copy = {}
			for i = 1, #handler do copy[i] = handler[i] end
			for i = 1, #copy do copy[i]( self, {} ) end
		end

	end

	function a:SetMorale( value )
		self.morale = value
		self:Fire( "MoraleChanged" )
	end

	function a:SetMaxMorale( value )
		self.maxMorale = value
		self:Fire( "MaxMoraleChanged" )
	end

	function a:SetBubble( temp, maxTemp )
		self.temp, self.maxTemp = temp, maxTemp
		self:Fire( "TemporaryMoraleChanged" )
	end

	function a:SetPowerValue( value )
		self.power = value
		self:Fire( "PowerChanged" )
	end

	function a:SetCombat( value )
		self.inCombat = value and true or false
		self:Fire( "InCombatChanged" )
	end

	function a:SetTarget( entity )
		self.target = entity
		self:Fire( "TargetChanged" )
	end

	return a

end

---------------------------------------------------------------------------------------------------
-- items and equipment
---------------------------------------------------------------------------------------------------

-- an item; data is the shortcut data string a drag would hand out
function stub.NewItem( name, data, icon, quality )
	local item = { _name = name, _data = data, _icon = icon, _quality = quality }
	function item:GetName() return self._name end
	function item:GetQuality() return self._quality end
	function item:GetIconImageID() return self._icon end
	function item:GetItemInfo()
		local outer = self
		return {
			GetName = function() return outer._name end,
			GetIconImageID = function() return outer._icon end,
			-- backing images: the icon id plus 9000, so a test can tell the layers apart
			GetBackgroundImageID = function() return outer._icon and outer._icon + 9000 end,
		}
	end
	return item
end

-- stub.shortcutFromItem decides whether Shortcut( item ) answers GetData for an item that was not
-- dragged - unconfirmed in the live client, so both answers are tested
stub.shortcutFromItem = true

function stub.NewShortcut( a, b )

	local s = {}

	if type( a ) == "table" then
		s._type, s._item, s._fromItem = 2, a, true
		if stub.shortcutFromItem then s._data = a._data else s._data = "" end
	else
		s._type, s._data = a, b
		s._item = stub.itemsByData and stub.itemsByData[ b ] or nil
		-- the client resolves link data through the bags only
		if stub.resolveInBags ~= nil and s._item ~= nil and not stub.resolveInBags( s._item ) then s._item = nil end
		-- a fresh object for the same item, as the client may hand out
		if stub.resolveClone and s._item ~= nil then
			local original = s._item
			s._item = setmetatable( {}, { __index = original } )
		end
	end

	function s:GetType() return self._type end
	function s:GetData() return self._data end
	function s:GetItem() return self._item end

	return s

end

function stub.NewEquipment( size )

	local e = { size = size or 21, items = {} }

	function e:GetSize() return self.size end
	function e:GetItem( i ) return self.items[i] end

	function e:Fire( name, args )
		local handler = self[ name ]
		if type( handler ) == "function" then
			handler( self, args or {} )
		elseif type( handler ) == "table" then
			local copy = {}
			for i = 1, #handler do copy[i] = handler[i] end
			for i = 1, #copy do copy[i]( self, args or {} ) end
		end
	end

	function e:Equip( index, item )
		local old = self.items[ index ]
		self.items[ index ] = item
		if old ~= nil then self:Fire( "ItemUnequipped", { Index = index, Item = old } ) end
		if item ~= nil then self:Fire( "ItemEquipped", { Index = index, Item = item } ) end
	end

	return e

end

function stub.NewBackpack( size )

	local b = { size = size or 30, items = {} }

	function b:GetSize() return self.size end
	function b:GetItem( i ) return self.items[i] end

	b.Fire = stub.NewEquipment().Fire

	function b:Put( index, item )
		self.items[ index ] = item
		self:Fire( "ItemAdded", { Index = index } )
	end

	function b:Take( index )
		local item = self.items[ index ]
		self.items[ index ] = nil
		self:Fire( "ItemRemoved", { Index = index } )
		return item
	end

	-- taking an item off: the game moves it from the equipment (b.equipment, set by the test) into
	-- the given bag slot and fires both sides' events
	function b:PerformItemDrop( item, index )
		self.drops = ( self.drops or 0 ) + 1
		local equipment = self.equipment
		if equipment ~= nil then
			for slot, worn in pairs( equipment.items ) do
				if worn == item then
					equipment.items[ slot ] = nil
					equipment:Fire( "ItemUnequipped", { Index = slot, Item = item } )
				end
			end
		end
		self:Put( index, item )
	end

	-- the first item in the bags that is this one
	function b:IndexOf( item )
		for i = 1, self.size do
			if self.items[i] == item then return i end
		end
		return nil
	end

	return b

end

---------------------------------------------------------------------------------------------------
-- install the global Turbine table
---------------------------------------------------------------------------------------------------

-- options.euro makes Turbine.Shell.IsCommand("hilfe") answer true, which is how every plugin here
-- detects a German or French client. The whole suite is then run a second time through the
-- stringify-every-number savefile path.
function stub.Install( localPlayer, options )

	options = options or {}

	stub.euro = options.euro and true or false
	stub.localPlayer = localPlayer
	stub.updaters = {}

	local Color = {}

	local colorMeta = { __index = Color }

	local function NewColor( ... )
		-- the engine's Color takes (r,g,b) or (a,r,g,b) - alpha comes FIRST in the four argument
		-- form, which the sheen and the threshold ticks use. The metatable is what makes the euro
		-- converter leave it alone.
		local n = select( "#", ... )
		local a, r, g, b
		if n >= 4 then
			a, r, g, b = ...
		else
			r, g, b = ...
		end
		local c = { R = r or 0, G = g or 0, B = b or 0, A = a or 1 }
		return setmetatable( c, colorMeta )
	end

	Turbine = {

		Engine = {
			GetGameTime = function() return stub.clock end,
		},

		-- Received is assigned (or made a handler list) by the plugin; stub.Chat( text ) fires it
		Chat = {},

		Shell = {
			WriteLine   = function( text ) table.insert( stub.lines, tostring( text ) ) end,
			IsCommand   = function( name )
				-- "hilfe" is the German help command, "aide" the French one
				return stub.euro and ( name == "hilfe" or name == "aide" ) or false
			end,
			AddCommand  = function( name, command ) stub.command = command end,

			RemoveCommand = function() stub.command = nil end,
		},

		ShellCommand = function() return {} end,

		DataScope = { Character = "character", Account = "account" },

		PluginData = {
			Save = function( scope, key, data )
				stub.store[ scope ] = stub.store[ scope ] or {}
				stub.store[ scope ][ key ] = data
			end,
			Load = function( scope, key )
				return stub.store[ scope ] and stub.store[ scope ][ key ] or nil
			end,
		},

		Gameplay = {
			LocalPlayer = {
				GetInstance = function() return stub.localPlayer end,
			},
			-- the real enum's values, for the handful the tests name
			Class = { Burglar = 40, Captain = 24, Guardian = 23, Minstrel = 31, Reaver = 71 },
		},

		UI = {

			Control = function() return NewControl( "Control" ) end,

			-- A Window is created HIDDEN by the engine, where a Control is created visible. The stub
			-- used to build both visible, which quietly hid a real bug for a long time: the morale
			-- bar's clipping window and its label window were never told to be visible, so in the
			-- client they were not, and nothing inside them was drawn -- a full-width green fill and
			-- a rendered readout, both invisible, inside a hidden parent. Modelling the engine's
			-- default is what makes that testable off-screen.
			Window  = function()
				local w = NewControl( "Window" )
				w._visible = false
				table.insert( stub.updaters, w )
				return w
			end,
			Label   = function() return NewControl( "Label" ) end,
			ListBox = function() return NewControl( "ListBox" ) end,

			-- the plain one, not Turbine.UI.Lotro.TextBox. It paints no background of its own, which
			-- is why the options panel puts a Control behind each one; that is the shape every
			-- working text field in this plugins folder uses.
			TextBox = function() return NewControl( "TextBox" ) end,

			Graphic = function() return {} end,

			-- the menu records what it was built with; ShowMenu marks it shown
			ContextMenu = function()
				local list = { _items = {} }
				function list:Add( item ) table.insert( self._items, item ) end
				function list:GetCount() return #self._items end
				function list:Get( i ) return self._items[i] end
				local menu = { _list = list }
				function menu:GetItems() return self._list end
				function menu:ShowMenu() self._shown = true; stub.menu = self end
				function menu:Close() self._shown = false end
				return menu
			end,
			MenuItem = function( text, enabled, checked )
				return { _text = text, _enabled = enabled, _checked = checked, GetText = function( self ) return self._text end }
			end,

			Color = setmetatable( {
				White = NewColor( 1, 1, 1 ),
				Black = NewColor( 0, 0, 0 ),
				Orange = NewColor( 1, 0.5, 0 ),
			}, { __call = function( _, ... ) return NewColor( ... ) end } ),

			Display = {
				GetSize = function() return 1920, 1080 end,
				GetMousePosition = function() return stub.mouseX or 0, stub.mouseY or 0 end,
			},

			ContentAlignment = {
				MiddleLeft = 1, MiddleCenter = 2, MiddleRight = 3,
				TopLeft = 4, TopCenter = 5, TopRight = 6,
				BottomLeft = 7, BottomCenter = 8, BottomRight = 9,
			},

			MouseButton = { Left = 1, Right = 2, Middle = 3 },

			Orientation = { Horizontal = 0, Vertical = 1 },

			FontStyle = { None = 0, Outline = 1, Shadow = 2 },

			BlendMode = { AlphaBlend = 1, Overlay = 2 },
			EdgeAttachmentType = { None = 0, Same = 1, Opposite = 2, Proportional = 3 },

			Lotro = {
				Font = setmetatable( {}, { __index = function( t, k ) return "font:" .. tostring( k ) end } ),
				CheckBox = function() return NewControl( "CheckBox" ) end,
				TextBox  = function() return NewControl( "TextBox" ) end,
				Button   = function() return NewControl( "Button" ) end,
				ScrollBar = function() return NewControl( "ScrollBar" ) end,
				EntityControl = function() return NewControl( "EntityControl" ) end,
				LotroUI = { SetEnabled = function() end },
				Window = function()
					local w = NewControl( "Window" )
					w._visible = false
					return w
				end,
				Quickslot = function() return NewControl( "Quickslot" ) end,
				ItemControl = function() return NewControl( "ItemControl" ) end,
				Shortcut = function( a, b ) return stub.NewShortcut( a, b ) end,
				ShortcutType = { Undefined = 0, Item = 2, Alias = 4, Emote = 5, Skill = 6 },
				LotroUIElement = { Vitals = 268435465, Target = 268435467 },
				Action = { Escape = 145 },
			},
		},
	}

	-- Turbine.UI.Display:GetSize() is called with a colon in Constants.lua
	Turbine.UI.Display.GetSize = function( self ) return 1920, 1080 end

	plugin = {}

	---------------------------------------------------------------------------------------------------
	-- import: in the client each package directory gets its own environment and files inside one
	-- directory share it. Wardrobe is a single flat directory, so the global environment is equivalent.
	---------------------------------------------------------------------------------------------------
	import = function( path )

		if string.sub( path, 1, 7 ) == "Turbine" then
			return
		end

		local file = string.gsub( path, "^Wardrobe%.", "" )
		file = string.gsub( file, "%.", "/" ) .. ".lua"

		local chunk, err = loadfile( file )

		if chunk == nil then
			error( "import failed for " .. path .. ": " .. tostring( err ), 0 )
		end

		chunk()

	end

end

---------------------------------------------------------------------------------------------------
-- drive the fade driver's Update, the way the client would
---------------------------------------------------------------------------------------------------
-- a chat line, as the game sends it to every Turbine.Chat.Received handler
function stub.Chat( text, chatType )
	local handlers = Turbine.Chat.Received
	if handlers == nil then return end
	if type( handlers ) == "function" then handlers = { handlers } end
	for _, handler in ipairs( handlers ) do
		handler( Turbine.Chat, { Message = text, ChatType = chatType or 1 } )
	end
end

function stub.Tick( seconds )

	stub.clock = stub.clock + ( seconds or 0.034 )

	for i = 1, #stub.updaters do
		local w = stub.updaters[i]
		if w:WantsUpdates() and w.Update ~= nil then
			w:Update()
		end
	end

end

function stub.Counted( control, setter )
	return ( stub.setCounts[ control ] and stub.setCounts[ control ][ setter ] ) or 0
end

return stub
