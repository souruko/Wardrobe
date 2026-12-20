---------------------------------------------------------------------------------------------------
-- Wardrobe - item identity (after ItemAssist/Match.lua)
---------------------------------------------------------------------------------------------------
-- An Item has no id getter. The only unique handle is the shortcut data string the game hands
-- out, "0x<16 hex instance>,0x<8 hex item DID>". The instance half names exactly one physical item,
-- so two copies of the same ring are told apart by it.
--
-- The game hands that string out ONLY when an item is dragged onto a plugin control (Bovven's
-- StatsToolbox: "the game only gives it when the item is dragged"; confirmed in-game in the first build: an
-- equip button loaded from Shortcut( liveItem ) stayed empty). A live Item read from the equipment
-- or the bags therefore has a name but no data, and cannot be put on a quickslot.
--
-- Equipping does not need it: the equip button shows the live bag Item in an ItemControl, which the
-- player right-clicks (EquipButton.lua). The data is only kept as an extra: an item that was dropped
-- on Wardrobe is "linked" - its data stored per character under its name (WARDROBE.Link), shared by
-- every set - and then goes on a Quickslot, which also takes a left-click. Matching worn and carried
-- items is by name; the instance pass in Inventory.lua only matters should the client ever start
-- answering Shortcut( item ):GetData().
---------------------------------------------------------------------------------------------------

-- the instance half of a data string, lower-cased, or nil
function WARDROBE.Instance( data )

	if type( data ) ~= "string" then return nil end

	local instance = string.match( data, "^%s*0[xX](%x+)" )

	if instance == nil then return nil end

	instance = string.lower( instance )

	-- a zero instance is a "describe this item" shortcut nobody owns; it identifies nothing
	if string.match( instance, "^0+$" ) then return nil end

	return instance

end

function WARDROBE.ItemName( item )

	if item == nil then return nil end

	local ok, name = pcall( function() return item:GetName() end )

	if ok and type( name ) == "string" and name ~= "" then
		return name
	end

	ok, name = pcall( function() return item:GetItemInfo():GetName() end )

	if ok and type( name ) == "string" and name ~= "" then
		return name
	end

	return nil

end

-- The layers a game item icon is drawn from, as LootLogs/UI/Window/LootRow.lua builds them:
-- { background, quality, icon }, bottom to top. nil without an icon - the backings alone would
-- draw an empty frame. Plain numbers, so it can go in the savefile.
function WARDROBE.ItemImages( item )

	local icon = WARDROBE.ItemIcon( item )
	if icon == nil then return nil end

	local function Try( getter )
		local ok, value = pcall( function() local info = item:GetItemInfo(); return info[ getter ]( info ) end )
		if ok and type( value ) == "number" and value > 0 then return value end
		return nil
	end

	return { background = Try( "GetBackgroundImageID" ), quality = Try( "GetQualityImageID" ), icon = icon }

end

-- the layers a stored entry is drawn from when its item is not around: its saved background,
-- quality frame and icon, as WARDROBE.ItemImages gives them. nil without an icon.
function WARDROBE.EntryImages( entry )

	if entry == nil or tonumber( entry.icon ) == nil then return nil end

	return { background = tonumber( entry.background ), quality = tonumber( entry.quality ),
		icon = tonumber( entry.icon ) }

end

-- copies an item's layers onto a stored entry; true when that changed it
function WARDROBE.StoreEntryImages( entry, item )

	local images = WARDROBE.ItemImages( item )
	if images == nil then return false end

	local changed = false
	for _, name in ipairs( { "background", "quality", "icon" } ) do
		if images[ name ] ~= nil and images[ name ] ~= entry[ name ] then
			entry[ name ] = images[ name ]
			changed = true
		end
	end

	return changed

end

function WARDROBE.ItemIcon( item )

	if item == nil then return nil end

	-- through ItemInfo, as Bovven's StatsToolbox does: Item's own GetIconImageID is not a usable
	-- image in the live client (every icon drew blank in the first build)
	local ok, icon = pcall( function() return item:GetItemInfo():GetIconImageID() end )

	if ok and type( icon ) == "number" and icon > 0 then
		return icon
	end

	return nil

end

-- the data string the client gives for a live item, or ""
function WARDROBE.ItemData( item )

	local ok, data = pcall( function()
		return Turbine.UI.Lotro.Shortcut( item ):GetData()
	end )

	if ok and type( data ) == "string" then
		return data
	end

	return ""

end

-- { name, instance } for a live item
function WARDROBE.Identify( item )
	return {
		name     = WARDROBE.ItemName( item ),
		instance = WARDROBE.Instance( WARDROBE.ItemData( item ) ),
	}
end

---------------------------------------------------------------------------------------------------
-- set entries
---------------------------------------------------------------------------------------------------

-- an entry from an item being worn right now. Its data may be "" if the client will not describe an
-- undragged item; the entry is then matched by name alone.
function WARDROBE.EntryFromItem( slot, item )

	local name = WARDROBE.ItemName( item )

	if name == nil then return nil end

	local entry = {
		slot = slot,
		name = name,
		data = WARDROBE.ItemData( item ),
		icon = WARDROBE.ItemIcon( item ),
	}
	WARDROBE.StoreEntryImages( entry, item )

	return entry

end

-- an entry from a shortcut dropped on a slot cell; nil, reason when it is not an item
function WARDROBE.EntryFromShortcut( slot, shortcut )

	if shortcut == nil then return nil, "nothing was dropped" end

	local okType, kind = pcall( function() return shortcut:GetType() end )

	if not okType or kind ~= Turbine.UI.Lotro.ShortcutType.Item then
		return nil, "only items can go in a set"
	end

	local okData, data = pcall( function() return shortcut:GetData() end )

	if not okData or type( data ) ~= "string" or data == "" then
		return nil, "the game gave no data for that item"
	end

	local okItem, item = pcall( function() return shortcut:GetItem() end )

	if not okItem then item = nil end

	local entry = {
		slot = slot,
		name = WARDROBE.ItemName( item ) or "?",
		data = data,
		icon = WARDROBE.ItemIcon( item ),
	}
	WARDROBE.StoreEntryImages( entry, item )

	return entry

end

---------------------------------------------------------------------------------------------------
-- links: item name -> the data strings of every copy that was dragged onto Wardrobe
---------------------------------------------------------------------------------------------------
-- Several copies (two equal rings) each need their own link; the equip button tries them in turn.
---------------------------------------------------------------------------------------------------

WARDROBE.MaxLinksPerName = 4

-- remembers data under name, newest first; true when it was new
function WARDROBE.Link( name, data )

	if type( name ) ~= "string" or name == "" or type( data ) ~= "string" or data == "" then
		return false
	end

	local links = WARDROBE.Settings.links
	local list = links[ name ] or {}

	for i = 1, #list do
		if list[i] == data then return false end
	end

	table.insert( list, 1, data )

	while #list > WARDROBE.MaxLinksPerName do
		table.remove( list )
	end

	links[ name ] = list

	return true

end

-- every data string that can put entry on: its own, if it has one - any other link of its name is
-- another copy, such as the old legendary it replaced - else the links for its name
function WARDROBE.DataFor( entry )

	if WARDROBE.Instance( entry.data ) ~= nil then return { entry.data } end

	local out, seen = {}, {}

	local function Add( data )
		if type( data ) == "string" and data ~= "" and not seen[ data ] then
			seen[ data ] = true
			out[ #out + 1 ] = data
		end
	end

	Add( entry.data )

	local list = WARDROBE.Settings and WARDROBE.Settings.links[ entry.name ] or nil

	if list ~= nil then
		for i = 1, #list do Add( list[i] ) end
	end

	return out

end
