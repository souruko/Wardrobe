---------------------------------------------------------------------------------------------------
-- Wardrobe - helpers (ItemAssist/Utils.lua, itself a subset of Gristle/Utils.lua, renamed onto WARDROBE)
---------------------------------------------------------------------------------------------------

---------------------------------------------------------------------------------------------------
-- euro client number conversion
---------------------------------------------------------------------------------------------------
-- German and French clients cannot round-trip numbers or numeric table keys through the savefile
-- serialiser: every number is written as a string and turned back on load.
---------------------------------------------------------------------------------------------------

function WARDROBE.IsEuroClient()
	return Turbine.Shell.IsCommand( "hilfe" ) or Turbine.Shell.IsCommand( "aide" )
end

function WARDROBE.ConvertToEuro( dataRaw )

	if type( dataRaw ) ~= "table" then
		return type( dataRaw ) == "number" and tostring( dataRaw ) or dataRaw
	end

	-- class instances are handed back untouched: walking them with pairs() breaks them
	if getmetatable( dataRaw ) ~= nil then
		return dataRaw
	end

	local newData = {}

	for key, value in pairs( dataRaw ) do
		local newKey = type( key ) == "number" and tostring( key ) or key
		newData[ newKey ] = WARDROBE.ConvertToEuro( value )
	end

	return newData

end

-- Keys only. Values are converted field by field in Normalise, because a blanket tonumber would also
-- hit strings that merely look numeric - an item or set named "300".
function WARDROBE.NumberKeys( dataRaw )

	if type( dataRaw ) ~= "table" or getmetatable( dataRaw ) ~= nil then
		return dataRaw
	end

	local newData = {}

	for key, value in pairs( dataRaw ) do
		local newKey = tonumber( key )
		if newKey == nil then newKey = key end
		newData[ newKey ] = WARDROBE.NumberKeys( value )
	end

	return newData

end

function WARDROBE.DeepCopy( value )

	if type( value ) ~= "table" or getmetatable( value ) ~= nil then
		return value
	end

	local copy = {}

	for key, inner in pairs( value ) do
		copy[ key ] = WARDROBE.DeepCopy( inner )
	end

	return copy

end

---------------------------------------------------------------------------------------------------
-- positions
---------------------------------------------------------------------------------------------------

function WARDROBE.Round( value )
	return math.floor( ( tonumber( value ) or 0 ) + 0.5 )
end

function WARDROBE.RatioToPixel( left, top )
	return WARDROBE.Round( left * WARDROBE.ScreenWidth ), WARDROBE.Round( top * WARDROBE.ScreenHeight )
end

function WARDROBE.PixelToRatio( left, top )
	return left / WARDROBE.ScreenWidth, top / WARDROBE.ScreenHeight
end

function WARDROBE.ClampToScreen( left, top, width, height )

	if left > WARDROBE.ScreenWidth - width then left = WARDROBE.ScreenWidth - width end
	if top > WARDROBE.ScreenHeight - height then top = WARDROBE.ScreenHeight - height end
	if left < 0 then left = 0 end
	if top < 0 then top = 0 end

	return left, top

end

---------------------------------------------------------------------------------------------------
-- forced setters: LOTRO drops a setter that does not change the value
---------------------------------------------------------------------------------------------------

function WARDROBE.ForceZOrder( control, zOrder )

	if control == nil then return end

	control:SetZOrder( zOrder + 100 )
	control:SetZOrder( zOrder )

end

---------------------------------------------------------------------------------------------------
-- control factories
---------------------------------------------------------------------------------------------------

-- A top-level Window. The engine creates every Window hidden, so visibility is always stated.
function WARDROBE.TopWindow( width, height )

	local window = Turbine.UI.Window()
	window:SetSize( width, height )
	window:SetBackColor( nil )
	window:SetVisible( false )

	return window

end

---------------------------------------------------------------------------------------------------
-- event callbacks
---------------------------------------------------------------------------------------------------
-- Turbine events are a single field on the object. LocalPlayer and its Equipment are shared with
-- every other loaded plugin, and so is the Backpack, so handlers are appended to a table instead of assigned.
---------------------------------------------------------------------------------------------------

function WARDROBE.AddCallback( object, event, callback )

	if object == nil then return callback end

	if object[ event ] == nil then
		object[ event ] = callback
	elseif type( object[ event ] ) == "table" then
		table.insert( object[ event ], callback )
	else
		object[ event ] = { object[ event ], callback }
	end

	return callback

end

function WARDROBE.RemoveCallback( object, event, callback )

	if object == nil then return end

	if object[ event ] == callback then

		object[ event ] = nil

	elseif type( object[ event ] ) == "table" then

		local handlers = object[ event ]

		for i = 1, #handlers do
			if handlers[i] == callback then
				table.remove( handlers, i )
				break
			end
		end

		if #handlers == 0 then
			object[ event ] = nil
		end

	end

end

---------------------------------------------------------------------------------------------------
-- a one-shot timer, driven by a single hidden control that only asks for updates while a timer runs
---------------------------------------------------------------------------------------------------

WARDROBE.Timers = {}

local driver = nil

local function Driver()

	if driver ~= nil then return driver end

	-- a visible 1x1 top-level Window, as Gristle's and MouseFinder's drivers are: a hidden or
	-- unparented control is never asked to Update
	driver = Turbine.UI.Window()
	driver:SetSize( 1, 1 )
	driver:SetPosition( 0, 0 )
	driver:SetMouseVisible( false )
	driver:SetVisible( true )

	driver.Update = function()

		local now = Turbine.Engine.GetGameTime()
		local due = {}

		for key, timer in pairs( WARDROBE.Timers ) do
			if now >= timer.at then
				due[ #due + 1 ] = key
			end
		end

		for i = 1, #due do
			local timer = WARDROBE.Timers[ due[i] ]
			WARDROBE.Timers[ due[i] ] = nil
			if timer ~= nil then
				pcall( timer.fn )
			end
		end

		if next( WARDROBE.Timers ) == nil then
			driver:SetWantsUpdates( false )
		end

	end

	return driver

end

-- (re)arms the timer named key; a running one with the same key is replaced
function WARDROBE.After( key, seconds, fn )
	WARDROBE.Timers[ key ] = { at = Turbine.Engine.GetGameTime() + seconds, fn = fn }
	Driver():SetWantsUpdates( true )
end

function WARDROBE.Cancel( key )
	WARDROBE.Timers[ key ] = nil
end

function WARDROBE.DisposeTimers()

	WARDROBE.Timers = {}

	if driver ~= nil then
		driver:SetWantsUpdates( false )
		driver.Update = nil
		driver:SetVisible( false )
		driver:SetParent( nil )
		driver = nil
	end

end
