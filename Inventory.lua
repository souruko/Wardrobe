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
---------------------------------------------------------------------------------------------------

WARDROBE.Consumed = {}      -- [bag index] = { name, untilTime }
WARDROBE.ConsumeHold = 3

function WARDROBE.Consume( bagIndex, name )

	if bagIndex == nil or name == nil then return end

	WARDROBE.Consumed[ bagIndex ] = { name = name, untilTime = Turbine.Engine.GetGameTime() + WARDROBE.ConsumeHold }

	-- once the hold is over the bags are trusted again: read them once more
	WARDROBE.After( "consumed", WARDROBE.ConsumeHold + 0.1, function()
		WARDROBE.Consumed = {}
		if WARDROBE.Refresh ~= nil then WARDROBE.Refresh( true ) end
	end )

end

local function IsConsumed( index, name )
	local hold = WARDROBE.Consumed[ index ]
	return hold ~= nil and hold.name == name and Turbine.Engine.GetGameTime() < hold.untilTime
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
		for index = 1, SafeSize( backpack ) do
			local item = SafeItem( backpack, index )
			if item ~= nil and not IsConsumed( index, WARDROBE.ItemName( item ) ) then
				Add( "bags", index, item )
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

-- the bag item that a piece's own link data stands for, or nil. A quickslot loaded with link data
-- finds its item through the bags only (it draws a worn one as a black square), so nil means this
-- exact copy is not in the bags: worn, or not carried.
function WARDROBE.LinkedBagItem( data )

	if WARDROBE.Instance( data ) == nil then return nil end

	local item = nil

	pcall( function()
		item = Turbine.UI.Lotro.Shortcut( Turbine.UI.Lotro.ShortcutType.Item, data ):GetItem()
	end )

	return item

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

			local bagItem = WARDROBE.LinkedBagItem( entry.data )
			local where = bagItem ~= nil and "bags" or "worn"

			found[i] = Pick( entry, function( candidate )
				return candidate.where == where and candidate.name == entry.name
			end, function( _, candidate )
				-- the very item the game resolved, if it hands out the same object
				if bagItem ~= nil and candidate.item == bagItem then return 0 end
				return Preference( entry, candidate )
			end )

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

		-- the legendaries: the main hand and this class's class item slot. A tracery on one can
		-- refuse the other, so when the set swaps both, both come off before either goes on.
		local legendary = WARDROBE.LegendarySlots()
		local isLegendary = {}
		for g = 1, #legendary do isLegendary[ legendary[g] ] = true end

		local function Foreign( s )
			local current = snapshot.worn[ s ]
			if ( WARDROBE.TakeOffFirst[ s ] or isLegendary[ s ] ) and current ~= nil and not wornClaimed[ s ] then
				return { slot = s, item = current, name = WARDROBE.ItemName( current ) or "?" }
			end
		end

		-- the slot itself, and with a legendary the other legendary slot too, if the set's piece
		-- for it is also still waiting in the bags
		local group = isLegendary[ slot ] and legendary or { slot }

		for g = 1, #group do
			local s = group[g]
			local record = status.bySlot[ s ]
			if s == slot or ( record ~= nil and record.state == WARDROBE.STATE_BAGS ) then
				status.takeOff = Foreign( s )
				if status.takeOff ~= nil then break end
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

---------------------------------------------------------------------------------------------------
-- set item helpers
---------------------------------------------------------------------------------------------------

function WARDROBE.FindEntry( set, slot )
	for i = 1, #set.items do
		if set.items[i].slot == slot then return i, set.items[i] end
	end
	return nil
end

-- puts entry into its slot, replacing whatever the set had there
function WARDROBE.SetEntry( set, entry )

	local i = WARDROBE.FindEntry( set, entry.slot )

	if i ~= nil then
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
