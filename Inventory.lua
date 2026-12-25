---------------------------------------------------------------------------------------------------
-- Wardrobe - what you wear and carry, and what that means for each set
---------------------------------------------------------------------------------------------------
-- A snapshot is every item that is worn or in the bags, identified once. A set's status sorts each
-- of its items into one of three states:
--
--   worn     on the character (in its own slot, its pair partner, or anywhere else)
--   inBags   in the backpack, so the equip button can put it on
--   missing  anywhere else - vault, shared storage, mail, sold. A set with a missing item is
--            blocked: the button equips nothing and the window lists what is missing instead.
--
-- An inBags piece whose name another piece of the set shares (two equal earrings) "needs a link"
-- until it has been dragged onto its own slot. Read from the bags, the two are told apart by
-- nothing but their name, and equipping the second by right-click on the live item stuck in-game
-- (the button kept acting on the first until the mouse had been away a few seconds). A drop gives
-- each slot its own copy's data, which goes on a Quickslot and picks exactly that copy. Such a
-- piece is still offered as normal - it only carries a warning (next.warn); see WARDROBE.NeedsLink.
--
-- Matching runs in two passes over the whole set, so a name match can never take an item that an
-- exact instance match wanted:
--
--   1. instance: the entry's instance equals the item's
--   2. name:     only when one side has no instance - an entry captured on a client that will not
--                describe undragged items, or an item the client will not describe now. When both
--                sides have one and they differ, it is a different copy (often a different tier of
--                the same-named item) and does not count.
--
-- Each item is claimed by at most one entry, which is what keeps two identical rings apart.
---------------------------------------------------------------------------------------------------

WARDROBE.STATE_WORN    = "worn"
WARDROBE.STATE_BAGS    = "inBags"
WARDROBE.STATE_MISSING = "missing"

local function SafeSize( container )
	local ok, size = pcall( function() return container:GetSize() end )
	if ok and type( size ) == "number" then return size end
	return 0
end

local function SafeItem( container, index )
	local ok, item = pcall( function() return container:GetItem( index ) end )
	if ok then return item end
	return nil
end

---------------------------------------------------------------------------------------------------
-- snapshot
---------------------------------------------------------------------------------------------------
-- { pool = { { where = "worn"|"bags", index, name, instance, item } }, worn = { [slot] = item } }
-- Worn items come first in the pool, so of two equal candidates the one already on wins.
---------------------------------------------------------------------------------------------------

---------------------------------------------------------------------------------------------------
-- consumed bag slots
---------------------------------------------------------------------------------------------------
-- Equipping fires ItemEquipped before the bags have caught up: for a moment the backpack still
-- lists the piece at its old index. Read then, a pair of same-named items (two equal earrings) shows
-- as one worn plus two in the bags, and the button is handed the piece that was just put on again.
-- Live items are told apart only by name, so the bag index is what pins the copy down: when the
-- button's piece goes on, its bag index is "consumed" - a same-named item still read there is
-- ignored for a few seconds, after which everything is read afresh.
-- But equipping into an occupied slot swaps: the item taken off lands in that very bag slot. If it
-- has the same name (the other ring of an equal pair) hiding it would count a piece missing until
-- the hold ran out. So the hold remembers how many of the name were carried before the equip, and
-- only hides the bag copy while it would make one more than that - a stale read, not a swap.
---------------------------------------------------------------------------------------------------

WARDROBE.Consumed = {}      -- [bag index] = { name, untilTime }
WARDROBE.ConsumeHold = 3

function WARDROBE.Consume( bagIndex, name )

	if bagIndex == nil or name == nil then return end

	-- the last read was made before the equip: the number of this name carried then
	local snapshot = WARDROBE.State and WARDROBE.State.snapshot or nil
	local total = snapshot and snapshot.nameCount and snapshot.nameCount[ name ] or nil

	WARDROBE.Consumed[ bagIndex ] = {
		name = name, total = total, untilTime = Turbine.Engine.GetGameTime() + WARDROBE.ConsumeHold,
	}

	-- once the hold is over the bags are trusted again: read them once more
	WARDROBE.After( "consumed", WARDROBE.ConsumeHold + 0.1, function()
		WARDROBE.Consumed = {}
		if WARDROBE.Refresh ~= nil then WARDROBE.Refresh( true ) end
	end )

end

-- carried = how many of name are worn or in the bags as read now, the consumed slot included
local function IsConsumed( index, name, carried )
	local hold = WARDROBE.Consumed[ index ]
	if hold == nil or hold.name ~= name or Turbine.Engine.GetGameTime() >= hold.untilTime then return false end
	return hold.total == nil or carried == nil or carried > hold.total
end

function WARDROBE.Snapshot( equipment, backpack )

	local snapshot = { pool = {}, worn = {}, nameCount = {} }

	local function Add( where, index, item )

		local identity = WARDROBE.Identify( item )

		if identity.name == nil and identity.instance == nil then return end

		if identity.name ~= nil then
			snapshot.nameCount[ identity.name ] = ( snapshot.nameCount[ identity.name ] or 0 ) + 1
		end

		snapshot.pool[ #snapshot.pool + 1 ] = {
			where    = where,
			index    = index,
			name     = identity.name,
			instance = identity.instance,
			item     = item,
		}

	end

	if equipment ~= nil then
		for index = 1, SafeSize( equipment ) do
			local item = SafeItem( equipment, index )
			if item ~= nil then
				snapshot.worn[ index ] = item
				Add( "worn", index, item )
			end
		end
	end

	if backpack ~= nil then

		local items, carried = {}, {}

		for name, n in pairs( snapshot.nameCount ) do carried[ name ] = n end

		for index = 1, SafeSize( backpack ) do
			local item = SafeItem( backpack, index )
			if item ~= nil then
				local name = WARDROBE.ItemName( item )
				items[ #items + 1 ] = { index = index, item = item, name = name }
				if name ~= nil then carried[ name ] = ( carried[ name ] or 0 ) + 1 end
			end
		end

		for _, bag in ipairs( items ) do
			if not IsConsumed( bag.index, bag.name, bag.name and carried[ bag.name ] ) then
				Add( "bags", bag.index, bag.item )
			end
		end

	end

	return snapshot

end

---------------------------------------------------------------------------------------------------
-- same-named pieces
---------------------------------------------------------------------------------------------------
-- true when another piece of the set has entry's name and entry has no data of its own that tells
-- it apart (none at all, or the same as the other's)
---------------------------------------------------------------------------------------------------

-- the pieces of a set that share a name and have not been told apart by a drag, in set order
function WARDROBE.UnlinkedDuplicates( set )
	local list = {}
	if set == nil then return list end
	for i = 1, #set.items do
		if WARDROBE.NeedsLink( set, set.items[i] ) then list[ #list + 1 ] = set.items[i] end
	end
	return list
end

function WARDROBE.NeedsLink( set, entry, snapshot )

	local shared, sameData, sameName = false, false, 1

	for i = 1, #set.items do
		local other = set.items[i]
		if other ~= entry and other.name == entry.name then
			shared = true
			sameName = sameName + 1
			if other.data ~= "" and other.data == entry.data then sameData = true end
		end
	end

	if shared and ( entry.data == "" or sameData ) then return true end

	return WARDROBE.CarriesOtherCopy( set, entry, snapshot, sameName )

end

-- true when the player carries more items of entry's name than the set has pieces of it (an old
-- legendary with the same name as its replacement), and entry has no data of its own: by name alone
-- the set may take the other copy for its own piece. Dragging this copy onto its slot fixes that.
function WARDROBE.CarriesOtherCopy( set, entry, snapshot, sameName )

	if snapshot == nil or snapshot.nameCount == nil then return false end
	if WARDROBE.Instance( entry.data ) ~= nil then return false end

	if sameName == nil then
		sameName = 0
		for i = 1, #set.items do
			if set.items[i].name == entry.name then sameName = sameName + 1 end
		end
	end

	return ( snapshot.nameCount[ entry.name ] or 0 ) > sameName

end

-- the item that a piece's link data stands for, as the game resolves it, or nil. The name is old:
-- a quickslot loaded with link data draws a worn item as a black square, so this was taken to find
-- bag items only - but GetItem resolves a worn item too (seen in game with a class item dragged from
-- the character panel). WARDROBE.LocateLinked works out where the item actually is.
function WARDROBE.LinkedBagItem( data )

	if WARDROBE.Instance( data ) == nil then return nil end

	local item = nil

	pcall( function()
		item = Turbine.UI.Lotro.Shortcut( Turbine.UI.Lotro.ShortcutType.Item, data ):GetItem()
	end )

	return item

end

-- What tells two same-named items apart when the game gives no id: everything an Item reports.
-- An old and a new legendary differ in quality, durability or art; two equal copies do not.
local FINGERPRINT_GETTERS = { "GetQuality", "GetDurability", "GetWearState", "GetQuantity", "GetCategory",
	"GetIconImageID", "GetBackgroundImageID", "GetQualityImageID", "GetUnderlayImageID", "GetShadowImageID" }

function WARDROBE.Fingerprint( item )

	if item == nil then return nil end

	local parts = {}

	for _, getter in ipairs( FINGERPRINT_GETTERS ) do
		local ok, value = pcall( function() return item[ getter ]( item ) end )
		parts[ #parts + 1 ] = ok and tostring( value ) or "-"
	end

	local ok, info = pcall( function() return item:GetItemInfo() end )
	if ok and info ~= nil then
		for _, getter in ipairs{ "GetQuality", "GetDurability", "GetIconImageID", "GetBackgroundImageID", "GetDescription" } do
			local okValue, value = pcall( function() return info[ getter ]( info ) end )
			parts[ #parts + 1 ] = okValue and tostring( value ) or "-"
		end
	end

	return table.concat( parts, "|" )

end

---------------------------------------------------------------------------------------------------
-- which copy is worn: remembered, since the game cannot say
---------------------------------------------------------------------------------------------------
-- Two copies of one item (two identical class items, each in its own set) report the same details,
-- and link data resolves to a fresh object, so nothing read from the game tells which is worn.
-- WARDROBE.Settings.worn = { [equipment slot] = link data } remembers it, learnt when
--   - Wardrobe's own button equips a linked copy: exactly that copy went on;
--   - one copy is swapped for another of the same name: the one that went on is the only other
--     linked copy of that name, if there is just one;
--   - a worn item is dropped onto its own slot in the window: the copy dropped is taken as the worn
--     one when that slot wears an item of that name.
-- A slot that is emptied forgets its copy.
---------------------------------------------------------------------------------------------------

-- every link data known for name: the sets' pieces and the links
local function LinkedDatas( name )

	local out, seen = {}, {}

	local function Add( data )
		if WARDROBE.Instance( data ) ~= nil and not seen[ data ] then
			seen[ data ] = true
			out[ #out + 1 ] = data
		end
	end

	for _, set in ipairs( WARDROBE.Settings.sets ) do
		for _, entry in ipairs( set.items ) do
			if entry.name == name then Add( entry.data ) end
		end
	end

	for _, data in ipairs( WARDROBE.Settings.links[ name ] or {} ) do Add( data ) end

	return out

end

-- data is worn in slot (nil: unknown); a copy is worn in one slot only
function WARDROBE.RememberWorn( slot, data )

	local worn = WARDROBE.Settings.worn

	if data ~= nil then
		for s, other in pairs( worn ) do
			if other == data then worn[s] = nil end
		end
	end

	worn[ slot ] = data

end

local function Now()
	local ok, now = pcall( Turbine.Engine.GetGameTime )
	return ok and tonumber( now ) or 0
end

function WARDROBE.NoteUnequipped( slot )
	if slot == nil then return end
	-- a swap may report the new item before the old one came off: keep what that equip learnt
	local equippedAt = WARDROBE.equippedAt and WARDROBE.equippedAt[ slot ]
	if equippedAt ~= nil and Now() - equippedAt < 0.5 then return end
	WARDROBE.cameOff = WARDROBE.cameOff or {}
	WARDROBE.cameOff[ slot ] = WARDROBE.Settings.worn[ slot ]
	WARDROBE.Settings.worn[ slot ] = nil
end

-- item went on in slot; data is the link a Wardrobe button had loaded for it, if any
function WARDROBE.NoteEquipped( slot, item, data )

	if slot == nil then return end

	WARDROBE.equippedAt = WARDROBE.equippedAt or {}
	WARDROBE.equippedAt[ slot ] = Now()

	local name = WARDROBE.ItemName( item )
	local before = WARDROBE.Settings.worn[ slot ] or ( WARDROBE.cameOff and WARDROBE.cameOff[ slot ] )
	if WARDROBE.cameOff then WARDROBE.cameOff[ slot ] = nil end

	if data ~= nil then
		WARDROBE.RememberWorn( slot, data )
		return
	end

	-- the other linked copy of that name, if only one is left once the copy that came off and the
	-- copies known to be worn elsewhere are counted out
	local left = nil

	if name ~= nil then
		for _, candidate in ipairs( LinkedDatas( name ) ) do
			local wornElsewhere = false
			for s, other in pairs( WARDROBE.Settings.worn ) do
				if s ~= slot and other == candidate then wornElsewhere = true end
			end
			if candidate ~= before and not wornElsewhere then
				if left ~= nil then left = false; break end
				left = candidate
			end
		end
	end

	-- a different copy than before, but which one is not known
	WARDROBE.RememberWorn( slot, left or nil )

end

-- A copy was dropped onto its slot in the window while that slot wears an item of the same name:
-- is the dropped copy the worn one, or a twin from the bags? The drop does not say where it came
-- from. Asked in order: the dragged Item is the very object worn or in a bag slot (if the game hands
-- out the source's own object); the remembered worn copy is another one, so this came from the bags;
-- else it is taken as the worn one, as a set is usually put together from the character panel.
-- Returns a few words on what was decided, or nil when the slot does not wear that name.
function WARDROBE.NoteDropped( slot, entry, dropped )

	local data = entry.data
	if WARDROBE.Instance( data ) == nil or WARDROBE.Equipment == nil then return nil end

	local wornHere = nil
	pcall( function() wornHere = WARDROBE.Equipment:GetItem( slot ) end )
	if wornHere == nil or WARDROBE.ItemName( wornHere ) ~= entry.name then return nil end

	local worn = WARDROBE.Settings.worn

	-- from the bags: not the worn one, and if just one other copy is linked, that one is
	local function FromBags()
		if worn[ slot ] == data then worn[ slot ] = nil end
		if worn[ slot ] == nil then
			local other = nil
			for _, candidate in ipairs( LinkedDatas( entry.name ) ) do
				if candidate ~= data then
					if other ~= nil then other = false; break end
					other = candidate
				end
			end
			if other then WARDROBE.RememberWorn( slot, other ) end
		end
		return "from the bags"
	end

	if dropped ~= nil then
		if dropped == wornHere then
			WARDROBE.RememberWorn( slot, data )
			return "the worn one"
		end
		local backpack = WARDROBE.Backpack
		local size = 0
		pcall( function() size = backpack:GetSize() end )
		for index = 1, size do
			local item = nil
			pcall( function() item = backpack:GetItem( index ) end )
			if item ~= nil and item == dropped then return FromBags() end
		end
	end

	local known = worn[ slot ]
	if known == data then return "the worn one (remembered)" end
	if known ~= nil then return "from the bags (another copy is worn)" end

	WARDROBE.RememberWorn( slot, data )
	return "taken as the worn one"

end

-- forget the copies of slots that wear nothing now
function WARDROBE.CheckWorn( snapshot )
	if snapshot == nil then return end
	for slot in pairs( WARDROBE.Settings.worn ) do
		if snapshot.worn[ slot ] == nil then WARDROBE.Settings.worn[ slot ] = nil end
	end
end

--[[
	Where the copy a piece's link data stands for is now: returns candidate, where, how.
	  candidate  the snapshot candidate that is that copy, or nil when it cannot be told
	  where      "worn" or "bags" when known (also without a candidate), else nil
	  how        a few words for /wardrobe debug
	The game resolves the data to an Item, which is matched against the same-named items worn and
	carried: the very same object first, then the only one with the same details. Nothing resolved
	means the copy is not worn or carried as far as the game is concerned; as before, that is taken
	as worn (a quickslot cannot draw a worn one). skip: candidates already claimed.
]]
function WARDROBE.LocateLinked( data, name, snapshot, skip )

	if WARDROBE.Instance( data ) == nil or snapshot == nil then return nil, nil, "not linked" end

	local item = WARDROBE.LinkedBagItem( data )

	if item == nil then return nil, "worn", "the game does not resolve it" end

	local same = {}
	local worn = WARDROBE.Settings and WARDROBE.Settings.worn or {}

	for _, candidate in ipairs( snapshot.pool ) do
		if candidate.name == name and not ( skip and skip[ candidate ] ) then
			local known = candidate.where == "worn" and worn[ candidate.index ] or nil
			if known == data then
				return candidate, "worn", "remembered as worn in slot " .. candidate.index
			end
			if candidate.item == item then
				return candidate, candidate.where, "same object, " .. candidate.where
			end
			-- a worn item remembered as another copy is not this one
			if known == nil then same[ #same + 1 ] = candidate end
		end
	end

	local print_ = WARDROBE.Fingerprint( item )
	local hits = {}

	for _, candidate in ipairs( same ) do
		if WARDROBE.Fingerprint( candidate.item ) == print_ then hits[ #hits + 1 ] = candidate end
	end

	if #hits == 1 then return hits[1], hits[1].where, "same details, " .. hits[1].where end

	if #hits > 1 then
		local where = hits[1].where
		for h = 2, #hits do
			if hits[h].where ~= where then return nil, nil, #hits .. " copies look alike, worn and in bags" end
		end
		return nil, where, #hits .. " copies look alike, all " .. where
	end

	return nil, nil, "resolved, but no " .. tostring( name ) .. " worn or carried looks like it"

end

---------------------------------------------------------------------------------------------------
-- the complete button: what the equip button holds once the whole set is on
---------------------------------------------------------------------------------------------------
-- The player's own choice (set.finish = { type, data }: anything dropped on the button then - an
-- item, a skill, an emote), else nil: the button shows the set's picture. There is no default
-- quickslot - one loaded with the main hand's link data drew a black square in game.
---------------------------------------------------------------------------------------------------

function WARDROBE.Finish( set )

	if type( set.finish ) == "table" and set.finish.type ~= nil and set.finish.data ~= nil then
		return set.finish
	end

	return nil

end

-- The images to draw over an item shortcut on the complete button ({ background, quality, icon },
-- WARDROBE.ItemImages), or nil. Item data from a drag has
-- no type ID ("0x<instance>,0x00000000"), so a quickslot finds the item only in the bags and draws a
-- worn one as a black square - and on a complete set every piece is worn (confirmed in game). The
-- images come from the drop, else from the item with that instance's linked name that is worn or
-- carried now.
function WARDROBE.FinishImages( finish )

	if finish == nil or finish.type ~= Turbine.UI.Lotro.ShortcutType.Item then return nil end
	if type( finish.images ) == "table" and finish.images.icon ~= nil then return finish.images end

	local instance = WARDROBE.Instance( finish.data )
	if instance == nil then return nil end

	local name = nil
	for linkedName, datas in pairs( WARDROBE.Settings.links or {} ) do
		for i = 1, #datas do
			if WARDROBE.Instance( datas[i] ) == instance then name = linkedName end
		end
	end

	local snapshot = WARDROBE.State and WARDROBE.State.snapshot
	if name == nil or snapshot == nil then return nil end

	for _, candidate in ipairs( snapshot.pool ) do
		if candidate.name == name then return WARDROBE.ItemImages( candidate.item ) end
	end

	return nil

end

function WARDROBE.SetFinish( shortcut )

	local set = WARDROBE.Settings.sets[ WARDROBE.Settings.selected ]

	if set == nil or shortcut == nil then return end

	local okType, kind = pcall( function() return shortcut:GetType() end )
	local okData, data = pcall( function() return shortcut:GetData() end )

	if not okType or not okData or kind == nil or data == nil or kind == Turbine.UI.Lotro.ShortcutType.Undefined then
		return
	end

	set.finish = { type = kind, data = tostring( data ) }

	-- an item's images, kept while it is at hand: its quickslot cannot draw it (WARDROBE.FinishImages)
	if kind == Turbine.UI.Lotro.ShortcutType.Item then
		local item = nil
		pcall( function() item = shortcut:GetItem() end )
		set.finish.images = WARDROBE.ItemImages( item )
	end

	WARDROBE.Save()

	-- not from inside the drop: a quickslot loaded while the game is still finishing the drag drew
	-- a black square in game. Shortly after, once the drag is over.
	WARDROBE.After( "finish", 0.1, function() WARDROBE.Refresh( false ) end )

end

---------------------------------------------------------------------------------------------------
-- status of one set
---------------------------------------------------------------------------------------------------

-- lower is better: the entry's own slot, then its pair partner, then worn elsewhere, then the bags
local function Preference( entry, candidate )

	if candidate.where == "worn" then
		if candidate.index == entry.slot then return 1 end
		if WARDROBE.Partner[ entry.slot ] == candidate.index then return 2 end
		return 3
	end

	return 4

end

-- the set's item indices in paperdoll order, which is the order the equip button works through
function WARDROBE.OrderedIndices( set )

	local order = {}

	for i = 1, #set.items do order[i] = i end

	table.sort( order, function( a, b )
		local sa = WARDROBE.SlotOrder[ set.items[a].slot ] or 1000
		local sb = WARDROBE.SlotOrder[ set.items[b].slot ] or 1000
		if sa ~= sb then return sa < sb end
		return a < b
	end )

	return order

end

--[[
	returns {
		total, worn, inBags, missing, needsLink,  -- counts; needsLink overlaps worn and inBags
		states  = { [set item index] = { entry, state, candidate } },
		bySlot  = { [equipment index] = the same record },
		missingList, needsLinkList = { entry, ... },  -- paperdoll order
		next    = { entry, item, datas } or nil,      -- what the equip button should hold: the live
		                                              -- bag item, and any linked data for it
		takeOff = { slot, item, name } or nil,        -- what has to come off before next can go on
		pairHint = true when the next item goes into a pair whose both slots are taken
	}
]]
function WARDROBE.Status( set, snapshot )

	local status = {
		total = 0, worn = 0, inBags = 0, missing = 0, needsLink = 0,
		states = {}, bySlot = {}, missingList = {}, needsLinkList = {},
	}

	if set == nil or snapshot == nil then return status end

	local order = WARDROBE.OrderedIndices( set )
	local claimed = {}
	local found = {}

	local function Pick( entry, accepts, prefer )

		local best, bestScore = nil, 1000

		for p = 1, #snapshot.pool do
			local candidate = snapshot.pool[p]
			if not claimed[ candidate ] and accepts( candidate ) then
				local score = ( prefer or Preference )( entry, candidate )
				if score < bestScore then
					best, bestScore = candidate, score
				end
			end
		end

		if best ~= nil then claimed[ best ] = true end

		return best

	end

	-- pass 1: instance
	for o = 1, #order do
		local i = order[o]
		local entry = set.items[i]
		local instance = WARDROBE.Instance( entry.data )
		if instance ~= nil then
			found[i] = Pick( entry, function( candidate )
				return candidate.instance == instance
			end )
		end
	end

	-- pass 1b: a linked piece whose name the player carries more than once (an old and a new
	-- legendary with the same name). Live items carry no data, so ask the game whether this exact
	-- copy is in the bags, and take a same-named item from where it is.
	for o = 1, #order do
		local i = order[o]
		local entry = set.items[i]
		if found[i] == nil and WARDROBE.Instance( entry.data ) ~= nil
			and ( snapshot.nameCount[ entry.name ] or 0 ) > 1 then

			local hit, where = WARDROBE.LocateLinked( entry.data, entry.name, snapshot, claimed )

			if hit ~= nil then
				found[i] = hit
				claimed[ hit ] = true
			elseif where ~= nil then
				found[i] = Pick( entry, function( candidate )
					return candidate.where == where and candidate.name == entry.name
				end )
			end
			-- else it cannot be told: pass 2 matches by name, the piece's own slot first

		end
	end

	-- pass 2: name, where one side cannot be told apart by instance
	for o = 1, #order do
		local i = order[o]
		if found[i] == nil then
			local entry = set.items[i]
			local instance = WARDROBE.Instance( entry.data )
			found[i] = Pick( entry, function( candidate )
				return candidate.name ~= nil and candidate.name == entry.name
					and ( instance == nil or candidate.instance == nil )
			end )
		end
	end

	for o = 1, #order do

		local i = order[o]
		local entry = set.items[i]
		local candidate = found[i]
		local state

		if candidate == nil then
			state = WARDROBE.STATE_MISSING
			status.missing = status.missing + 1
			status.missingList[ #status.missingList + 1 ] = entry
		elseif candidate.where == "worn" then
			state = WARDROBE.STATE_WORN
			status.worn = status.worn + 1
			-- by name alone a worn copy may be the wrong one: still worth the warning
			if WARDROBE.CarriesOtherCopy( set, entry, snapshot ) then
				status.needsLink = status.needsLink + 1
				status.needsLinkList[ #status.needsLinkList + 1 ] = entry
			end
		else
			state = WARDROBE.STATE_BAGS
			status.inBags = status.inBags + 1
			local warn = WARDROBE.NeedsLink( set, entry, snapshot )
			if warn then
				status.needsLink = status.needsLink + 1
				status.needsLinkList[ #status.needsLinkList + 1 ] = entry
			end
			if status.next == nil then
				status.next = { entry = entry, item = candidate.item, bagIndex = candidate.index,
					datas = WARDROBE.DataFor( entry ), warn = warn }
			end
		end

		local record = { entry = entry, state = state, candidate = candidate }
		status.states[i] = record
		status.bySlot[ entry.slot ] = record
		status.total = status.total + 1

	end

	status.finish = WARDROBE.Finish( set )

	if status.next ~= nil then

		local slot = status.next.entry.slot

		-- the slot's current item, if it is not one of this set's, comes off first (Constants.lua)
		local wornClaimed = {}

		for _, candidate in pairs( found ) do
			if candidate.where == "worn" then wornClaimed[ candidate.index ] = true end
		end

		-- the legendaries (the main hand and this class's class item slot) come off first only when
		-- the player ticked "Unequip first" on the set's piece (entry.takeOffFirst, Gear tab). A
		-- tracery on one can refuse the other, so every other ticked legendary of the set that is
		-- still waiting in the bags is emptied too before either goes on.
		local legendary = WARDROBE.LegendarySlots()
		local isLegendary = {}
		for g = 1, #legendary do isLegendary[ legendary[g] ] = true end

		local function Ticked( s )
			local record = status.bySlot[ s ]
			return isLegendary[ s ] and record ~= nil and record.entry.takeOffFirst == true
		end

		local function Foreign( s )
			local current = snapshot.worn[ s ]
			if current ~= nil and not wornClaimed[ s ] then
				return { slot = s, item = current, name = WARDROBE.ItemName( current ) or "?" }
			end
		end

		if WARDROBE.TakeOffFirst[ slot ] then
			status.takeOff = Foreign( slot )
		elseif Ticked( slot ) then
			status.takeOff = Foreign( slot )
			for g = 1, #legendary do
				local s = legendary[g]
				if status.takeOff ~= nil then break end
				if s ~= slot and Ticked( s ) and status.bySlot[ s ].state == WARDROBE.STATE_BAGS then
					status.takeOff = Foreign( s )
				end
			end
		end

		local partner = WARDROBE.Partner[ slot ]
		if status.takeOff == nil and partner ~= nil and snapshot.worn[ slot ] ~= nil and snapshot.worn[ partner ] ~= nil then
			status.pairHint = true
		end

	end

	return status

end

-- { main hand, legendary class item slot } for the player's class
function WARDROBE.LegendarySlots()

	local class = nil
	pcall( function() class = WARDROBE.LocalPlayer:GetClass() end )

	return { WARDROBE.MAIN_HAND, WARDROBE.ClassItemSlot[ tonumber( class ) or -1 ] or WARDROBE.CLASS_ITEM_SLOT_DEFAULT }

end

-- blocked: something is missing, so nothing is offered
function WARDROBE.IsBlocked( status )
	return status ~= nil and status.missing > 0
end

function WARDROBE.IsComplete( status )
	return status ~= nil and status.total > 0 and status.worn == status.total
end

---------------------------------------------------------------------------------------------------
-- the active set: the one that most of what you wear belongs to
---------------------------------------------------------------------------------------------------
-- Scored by the share of the set that is worn; a tie goes to the larger set, since matching 20 of
-- 20 says more than matching 2 of 2. A set with nothing worn is never active.
---------------------------------------------------------------------------------------------------

function WARDROBE.ActiveSet( statuses )

	local best, bestRatio, bestTotal = nil, 0, 0

	for i = 1, #statuses do

		local status = statuses[i]

		if status ~= nil and status.total > 0 and status.worn > 0 then

			local ratio = status.worn / status.total

			if ratio > bestRatio or ( ratio == bestRatio and status.total > bestTotal ) then
				best, bestRatio, bestTotal = i, ratio, status.total
			end

		end

	end

	return best

end

---------------------------------------------------------------------------------------------------
-- capture: what is worn right now, as a set's item list
---------------------------------------------------------------------------------------------------

function WARDROBE.CaptureWorn( equipment )

	local items = {}

	if equipment == nil then return items end

	for s = 1, #WARDROBE.Slots do

		local index = WARDROBE.Slots[s].index
		local item = SafeItem( equipment, index )

		if item ~= nil then
			local entry = WARDROBE.EntryFromItem( index, item )
			if entry ~= nil then
				items[ #items + 1 ] = entry
			end
		end

	end

	return items

end

-- Gives captured pieces (which come without data: a live item has none) the link data of the copy
-- that is worn, so an old same-named item in the bags cannot pass for it (WARDROBE.LocateLinked
-- tells where a linked copy is). First the data the slot's piece had before (Update from worn
-- gear), else the only link for the name whose copy is worn in that slot. Returns items.
function WARDROBE.KeepLinks( items, previous )

	local snapshot = WARDROBE.State and WARDROBE.State.snapshot

	-- the linked copy is the one worn in this slot now
	local function WornHere( data, entry )
		if WARDROBE.Instance( data ) == nil then return false end
		local hit, where = WARDROBE.LocateLinked( data, entry.name, snapshot )
		if hit ~= nil then return hit.where == "worn" and hit.index == entry.slot end
		return where == "worn"
	end

	local used = {}

	for i = 1, #items do

		local entry = items[i]

		if WARDROBE.Instance( entry.data ) == nil then

			local data = nil

			local old = previous and select( 2, WARDROBE.FindEntry( previous, entry.slot ) ) or nil
			if old ~= nil and old.name == entry.name and WornHere( old.data, entry ) and not used[ old.data ] then
				data = old.data
			end

			if data == nil then
				local list = WARDROBE.Settings and WARDROBE.Settings.links[ entry.name ] or {}
				local only = nil
				for l = 1, #list do
					if not used[ list[l] ] and WornHere( list[l], entry ) then
						if only ~= nil then only = false; break end
						only = list[l]
					end
				end
				if only then data = only end
			end

			if data ~= nil then
				entry.data = data
				used[ data ] = true
			end

		end

	end

	return items

end

-- Puts dropped link data on the set's piece of that name, for a drop that names no slot (the equip
-- button): the piece of that name, if exactly one piece of the set has it and no piece already holds
-- this copy. A newer drop replaces older data. Returns the entry it went on, or nil.
function WARDROBE.AttachLink( set, name, data )

	local instance = WARDROBE.Instance( data )
	if set == nil or instance == nil then return nil end

	local match = nil

	for i = 1, #set.items do
		local entry = set.items[i]
		if WARDROBE.Instance( entry.data ) == instance then return nil end
		if entry.name == name then
			if match ~= nil then return nil end
			match = entry
		end
	end

	if match == nil then return nil end

	match.data = data

	return match

end

---------------------------------------------------------------------------------------------------
-- set item helpers
---------------------------------------------------------------------------------------------------

function WARDROBE.FindEntry( set, slot )
	for i = 1, #set.items do
		if set.items[i].slot == slot then return i, set.items[i] end
	end
	return nil
end

-- puts entry into its slot, replacing whatever the set had there; the slot keeps its storage mark
-- and its "Unequip first" tick
function WARDROBE.SetEntry( set, entry )

	local i = WARDROBE.FindEntry( set, entry.slot )

	if i ~= nil then
		if set.items[i].store and entry.store == nil then entry.store = true end
		if set.items[i].takeOffFirst and entry.takeOffFirst == nil then entry.takeOffFirst = true end
		set.items[i] = entry
	else
		set.items[ #set.items + 1 ] = entry
	end

end

function WARDROBE.ClearEntry( set, slot )

	local i = WARDROBE.FindEntry( set, slot )

	if i ~= nil then
		table.remove( set.items, i )
		return true
	end

	return false

end

---------------------------------------------------------------------------------------------------
-- taking an item off: drop it into the first free bag slot
---------------------------------------------------------------------------------------------------
-- Lua may do this without a link (SequenceBars' Unequip works the same way). Returns true when the
-- drop was sent; the equipment and bag events then drive the refresh.
---------------------------------------------------------------------------------------------------

function WARDROBE.TakeOff( item )

	local backpack = WARDROBE.Backpack

	if item == nil or backpack == nil then return false end

	for index = 1, SafeSize( backpack ) do
		if SafeItem( backpack, index ) == nil then
			local ok, err = pcall( function() backpack:PerformItemDrop( item, index, false ) end )
			if not ok then
				Turbine.Shell.WriteLine( "Wardrobe: could not take that off (" .. tostring( err ) .. ")." )
			end
			return ok
		end
	end

	Turbine.Shell.WriteLine( "Wardrobe: your bags are full, so " .. tostring( WARDROBE.ItemName( item ) ) .. " cannot come off." )

	return false

end
