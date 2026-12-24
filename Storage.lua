---------------------------------------------------------------------------------------------------
-- Wardrobe - moving a set's marked pieces into a chest of the shared storage
---------------------------------------------------------------------------------------------------
-- Each piece of a set can be marked (entry.store = true), and each set names a chest of the shared
-- storage (set.chest = chest index, set.chestName = its name when it was picked). The Store button
-- moves every marked piece that is worn or in the bags into that chest - straight off the character
-- too, as dragging a piece from the character panel into the vault does.
--
-- The server refuses moves sent too fast ("Too many requests, slow down." after 3-4 at 0.4 s, seen
-- in game), and says so only in chat. So one piece goes every STEP seconds, and before the next one
-- the bags and equipment are read again: a piece still there was refused. It is sent again after
-- RETRY_WAIT, up to MAX_TRIES times, and the rest of the run goes at SLOW_STEP.
--
-- The game only lets Lua move an item into a bank through Bank:PerformShortcutDrop, which wants a
-- shortcut holding the item's data - and that data only comes from a drag (Match.lua). So a marked
-- piece needs a link: its own data, or one link of its name the game resolves to the very item
-- (worn or in the bags) the set counts as that piece. Only marked pieces are asked for one (WARDROBE.StoreNeedsLink).
--
-- The shared storage is only
-- available while its window is open at a vault-keeper; IsAvailable says so, and IsAvailableChanged
-- redraws the window. Chest names can only be read then too, so they are kept in the savefile
-- (settings.chests) and the picker still works away from a vault-keeper.
--
-- Chest numbering: Bank:GetChestName and PerformShortcutDrop take a chest index, and the API does
-- not say where it starts. WARDROBE.ReadChests asks for 0 to count: if 0 has a name the chests are
-- 0 .. count-1, else 1 .. count. /wardrobe debug prints the raw answers.
---------------------------------------------------------------------------------------------------

local STEP = 1.0          -- seconds between two moves
local SLOW_STEP = 2.0     -- between two moves once the server has refused one
local RETRY_WAIT = 4.0    -- before a refused piece is sent again
local MAX_TRIES = 3       -- sends per piece before it is given up (and reported)
local CHECK_DELAY = 1.0   -- after the last move: which pieces actually went

WARDROBE.Storing = nil    -- { setIndex, done, total } while a store run is going

function WARDROBE.SharedStorage()

	if WARDROBE.sharedStorage == nil then
		local ok, storage = pcall( function() return WARDROBE.LocalPlayer:GetSharedStorage() end )
		if ok then WARDROBE.sharedStorage = storage end
	end

	return WARDROBE.sharedStorage

end

function WARDROBE.StorageOpen()

	local storage = WARDROBE.SharedStorage()
	if storage == nil then return false end

	local ok, open = pcall( function() return storage:IsAvailable() end )

	return ok and open == true

end

---------------------------------------------------------------------------------------------------
-- chests
---------------------------------------------------------------------------------------------------

-- the raw answers for every index 0 .. count, for /wardrobe debug: count, { [index] = name or error }
function WARDROBE.ProbeChests()

	local storage = WARDROBE.SharedStorage()
	if storage == nil then return 0, {} end

	local okCount, count = pcall( function() return storage:GetChestCount() end )
	count = okCount and tonumber( count ) or 0

	local answers = {}

	for index = 0, count do
		local ok, name = pcall( function() return storage:GetChestName( index ) end )
		if not ok then
			answers[ index ] = "error: " .. tostring( name )
		else
			answers[ index ] = tostring( name )
		end
	end

	return count, answers

end

-- reads the chest list while the storage is open; true when settings.chests changed
function WARDROBE.ReadChests()

	if not WARDROBE.StorageOpen() then return false end

	local storage = WARDROBE.SharedStorage()
	local okCount, count = pcall( function() return storage:GetChestCount() end )
	count = okCount and tonumber( count ) or 0

	if count <= 0 then return false end

	local function Name( index )
		local ok, name = pcall( function() return storage:GetChestName( index ) end )
		if ok and type( name ) == "string" then return name end
		return nil
	end

	local first = Name( 0 ) ~= nil and 0 or 1
	local chests = {}

	for index = first, first + count - 1 do
		local name = Name( index )
		if name == nil or name == "" then name = "Chest " .. ( index - first + 1 ) end
		chests[ #chests + 1 ] = { index = index, name = name }
	end

	local old = WARDROBE.Settings.chests or {}
	local changed = #old ~= #chests

	for i = 1, #chests do
		if old[i] == nil or old[i].index ~= chests[i].index or old[i].name ~= chests[i].name then changed = true end
	end

	if changed then WARDROBE.Settings.chests = chests end

	return changed

end

-- the set's chest: { index, name } from the known chests, or nil when none is known. A set that
-- picked none, or a chest that is gone, falls back to the first.
function WARDROBE.SetChest( set )

	local chests = WARDROBE.Settings.chests or {}

	if set == nil or #chests == 0 then return nil, 0 end

	for i = 1, #chests do
		if chests[i].index == set.chest then return chests[i], i end
	end

	-- the index moved (the list was read afresh): the same name still finds it
	if set.chestName ~= nil then
		for i = 1, #chests do
			if chests[i].name == set.chestName then return chests[i], i end
		end
	end

	return chests[1], 1

end

-- steps the set's chest through the known ones
function WARDROBE.CycleChest( set, delta )

	local chests = WARDROBE.Settings.chests or {}
	if set == nil or #chests == 0 then return end

	local _, at = WARDROBE.SetChest( set )
	local next_ = ( ( at - 1 + delta ) % #chests ) + 1

	set.chest = chests[ next_ ].index
	set.chestName = chests[ next_ ].name

end

---------------------------------------------------------------------------------------------------
-- which pieces can go
---------------------------------------------------------------------------------------------------

-- every link data that could stand for entry: its own, else the links of its name
local function Datas( entry )
	local out = {}
	for _, data in ipairs( WARDROBE.DataFor( entry ) ) do
		if WARDROBE.Instance( data ) ~= nil then out[ #out + 1 ] = data end
	end
	return out
end

-- a marked piece that Wardrobe has no data for at all: it has to be dragged onto its slot once
function WARDROBE.StoreNeedsLink( entry )
	return entry ~= nil and entry.store == true and #Datas( entry ) == 0
end

-- how many of the set's pieces are marked, and how many of those need a link
function WARDROBE.StoreCounts( set )

	local marked, noLink = 0, 0

	for _, entry in ipairs( set and set.items or {} ) do
		if entry.store then
			marked = marked + 1
			if WARDROBE.StoreNeedsLink( entry ) then noLink = noLink + 1 end
		end
	end

	return marked, noLink

end

--[[ The data to move entry with, or nil and why:
	  "missing"  neither worn nor in the bags (maybe stored already)
	  "link"     never dragged onto Wardrobe
	  "copy"     only links of its name, and none of them is the item the set counts
]]
function WARDROBE.StoreData( entry, record, snapshot )

	if record == nil or record.state == WARDROBE.STATE_MISSING then return nil, "missing" end

	local datas = Datas( entry )
	if #datas == 0 then return nil, "link" end

	local count = snapshot and snapshot.nameCount[ entry.name ] or 0

	-- its own data names exactly one item, wherever it is
	if WARDROBE.Instance( entry.data ) ~= nil then return entry.data end

	if #datas == 1 and count <= 1 then return datas[1] end

	for _, data in ipairs( datas ) do
		local hit = WARDROBE.LocateLinked( data, entry.name, snapshot )
		if hit ~= nil and hit == record.candidate then return data end
	end

	return nil, "copy"

end

-- { moves = { { entry, data } }, skipped = { { entry, reason } } } for the set's marked pieces
function WARDROBE.StorePlan( set, status, snapshot )

	local plan = { moves = {}, skipped = {} }

	if set == nil or status == nil then return plan end

	for _, entry in ipairs( set.items ) do
		if entry.store then
			local data, reason = WARDROBE.StoreData( entry, status.bySlot[ entry.slot ], snapshot )
			if data ~= nil then
				plan.moves[ #plan.moves + 1 ] = { entry = entry, data = data }
			else
				plan.skipped[ #plan.skipped + 1 ] = { entry = entry, reason = reason }
			end
		end
	end

	return plan

end

---------------------------------------------------------------------------------------------------
-- what is stored where: the take-out list
---------------------------------------------------------------------------------------------------
-- A plugin cannot take an item out of a bank. The client has no withdraw method on one; the only
-- way out is Backpack:PerformShortcutDrop with the shortcut of a real drag out of the storage
-- window, and such a drag cannot be dropped on a plugin control. Every shortcut Wardrobe can build
-- was tried in game (2026-12-24, /wardrobe fetchtest): a link, the stored item's own shortcut,
-- PerformItemDrop of it, the link's second half set to the chest number or 1-32, and the undocumented
-- shortcut types. All answered "Source item not found!" or did nothing.
--
-- So Wardrobe only says where the missing pieces are. While the storage is open its items are read
-- (name -> each copy's chest and art) and kept in settings.stored, so the set window can name the chest of each
-- missing piece away from the vault-keeper too, as last seen.
---------------------------------------------------------------------------------------------------

-- an item's art as one string, "background|quality|icon", to tell same-named items apart; nil
-- without an icon
local function ArtKey( images )
	if images == nil or images.icon == nil then return nil end
	return tostring( images.background ) .. "|" .. tostring( images.quality ) .. "|" .. tostring( images.icon )
end

-- reads the shared storage's items while it is open; true when settings.stored changed.
-- settings.stored[ name ] = { { chest = index, art = ArtKey or nil }, ... }, one per stored copy.
function WARDROBE.ReadStored()

	if not WARDROBE.StorageOpen() then return false end

	local storage = WARDROBE.SharedStorage()
	local stored = {}

	local okCount, count = pcall( function() return storage:GetCount() end )

	for index = 1, okCount and tonumber( count ) or 0 do
		local ok, item = pcall( function() return storage:GetItem( index ) end )
		local name = ok and WARDROBE.ItemName( item ) or nil
		if name ~= nil then
			local okChest, chest = pcall( function() return item:GetChest() end )
			stored[ name ] = stored[ name ] or {}
			table.insert( stored[ name ], { chest = okChest and tonumber( chest ) or -1, art = ArtKey( WARDROBE.ItemImages( item ) ) } )
		end
	end

	-- compared as text: the order of the copies is the storage's own and stays put
	local function Text( list )
		local parts = {}
		for name, copies in pairs( list or {} ) do
			for _, copy in ipairs( copies ) do parts[ #parts + 1 ] = name .. "@" .. copy.chest .. "@" .. tostring( copy.art ) end
		end
		table.sort( parts )
		return table.concat( parts, "\n" )
	end

	if Text( stored ) == Text( WARDROBE.Settings.stored ) then return false end

	WARDROBE.Settings.stored = stored

	return true

end

local function ChestName( index )
	for _, chest in ipairs( WARDROBE.Settings.chests or {} ) do
		if chest.index == index then return chest.name end
	end
	return "shared storage"
end

-- Where the set's piece entry is stored, as last seen: a chest name, "Gear or Raid" when copies of
-- its name lie in several chests and nothing singles one out, "shared storage" when the chest is
-- unknown, or nil when nothing of its name is stored. entry may be a bare name.
-- The set's own chest comes first - Store puts the set's pieces there: any copy of the name in it
-- names that chest alone. Otherwise the copies with the piece's art are kept (an old tier of the
-- same name looks different), and the chests of what is left are named.
function WARDROBE.StoredChest( entry, set )

	local name = type( entry ) == "table" and entry.name or entry
	local copies = WARDROBE.Settings.stored and WARDROBE.Settings.stored[ name ] or nil

	if copies == nil or #copies == 0 then return nil end

	local own = set ~= nil and WARDROBE.SetChest( set ) or nil

	if own ~= nil then
		for _, copy in ipairs( copies ) do
			if copy.chest == own.index then return own.name end
		end
	end

	-- the copies that look like the piece, if any do
	local art = type( entry ) == "table" and ArtKey( WARDROBE.EntryImages( entry ) ) or nil

	if art ~= nil then
		local alike = {}
		for _, copy in ipairs( copies ) do
			if copy.art == art then alike[ #alike + 1 ] = copy end
		end
		if #alike > 0 then copies = alike end
	end

	local names, seen = {}, {}

	for _, copy in ipairs( copies ) do
		local chest = ChestName( copy.chest )
		if not seen[ chest ] then
			seen[ chest ] = true
			names[ #names + 1 ] = chest
		end
	end

	return table.concat( names, " or " )

end

-- how many of the set's missing pieces are in the shared storage
function WARDROBE.StoredMissing( status, set )

	local count = 0

	for _, entry in ipairs( status and status.missingList or {} ) do
		if WARDROBE.StoredChest( entry, set ) ~= nil then count = count + 1 end
	end

	return count

end

---------------------------------------------------------------------------------------------------
-- a run: one piece at a time, checked gone before the next
---------------------------------------------------------------------------------------------------

local REASON = {
	missing   = "not worn and not in your bags",
	link      = "not linked - drag it onto its slot once",
	copy      = "you carry another item with this name - drag this copy onto its slot once",
}

local function Say( text ) Turbine.Shell.WriteLine( "Wardrobe: " .. text ) end

local function Pieces( n ) return n .. ( n == 1 and " piece" or " pieces" ) end

-- the record of entry in set setIndex after a fresh read
local function Reread( setIndex, entry )
	WARDROBE.Refresh( true )
	local status = WARDROBE.State and WARDROBE.State.statuses[ setIndex ] or nil
	local record = status and status.bySlot[ entry.slot ] or nil
	if record ~= nil and record.entry ~= entry then return nil end
	return record
end

--[[ Runs moves for set setIndex. job = {
	  kind    "store", for the window
	  send    function( move ) - sends one move; false when it cannot be sent at all (stops the run)
	  went    function( record ) - true when the move is done (record nil: the piece left the set)
	  done    text after the count, e.g. "stored in Raid"
	  stuck   text before the names of pieces that did not move
	} ]]
local function Run( setIndex, moves, job )

	WARDROBE.Storing = { setIndex = setIndex, kind = job.kind, done = 0, total = #moves }

	local index, tries, waited, step = 1, 0, false, STEP
	local Step

	local function Next( seconds )
		WARDROBE.Redraw( "window" )
		WARDROBE.After( "store", seconds, Step )
	end

	local function Finish()

		WARDROBE.Storing = nil

		local stuck = {}

		for _, move in ipairs( moves ) do
			local record = Reread( setIndex, move.entry )
			if record ~= nil and not job.went( record ) then stuck[ #stuck + 1 ] = move.entry.name end
		end

		WARDROBE.Redraw( "window" )

		if #moves - #stuck > 0 then Say( Pieces( #moves - #stuck ) .. " " .. job.done .. "." ) end
		if #stuck > 0 then Say( job.stuck .. ": " .. table.concat( stuck, ", " ) .. "." ) end

	end

	local function Stop( text )
		if text ~= nil then Say( text ) end
		while #moves >= index do table.remove( moves ) end
		WARDROBE.After( "storeCheck", CHECK_DELAY, Finish )
	end

	local function Send( move )
		tries = tries + 1
		return job.send( move ) ~= false
	end

	Step = function()

		local move = moves[ index ]

		-- the piece sent last: did it go?
		if move ~= nil and tries > 0 then

			local record = Reread( setIndex, move.entry )

			if record == nil or job.went( record ) or tries >= MAX_TRIES then
				-- gone, or given up (Finish reports it)
				index, tries, waited = index + 1, 0, false
				WARDROBE.Storing.done = index - 1
				WARDROBE.Storing.waiting = nil
				move = moves[ index ]
			elseif not waited then
				-- refused, most likely too fast: wait, and go slower from now on
				waited, step = true, SLOW_STEP
				WARDROBE.Storing.waiting = true
				Next( RETRY_WAIT )
				return
			else
				waited = false
				if not WARDROBE.StorageOpen() then return Stop( "the shared storage was closed - stopped." ) end
				if not Send( move ) then return Stop() end
				Next( step )
				return
			end

		end

		if move == nil then return WARDROBE.After( "storeCheck", CHECK_DELAY, Finish ) end
		if not WARDROBE.StorageOpen() then return Stop( "the shared storage was closed - stopped." ) end

		if not Send( move ) then return Stop() end
		Next( step )

	end

	Step()

end

-- the plan's skipped pieces, told in chat
local function TellSkipped( plan, verb )
	for _, skip in ipairs( plan.skipped ) do
		Say( skip.entry.name .. " " .. verb .. ": " .. ( REASON[ skip.reason ] or skip.reason ) .. "." )
	end
end

-- the set, if a run may start for it now
local function Ready( setIndex )

	local set = WARDROBE.Settings.sets[ setIndex ]
	if set == nil or WARDROBE.Storing ~= nil then return nil end

	if not WARDROBE.StorageOpen() then
		Say( "open your shared storage at a vault-keeper first." )
		return nil
	end

	WARDROBE.ReadChests()
	WARDROBE.Refresh( true )

	return set

end

local function StatusOf( setIndex )
	local state = WARDROBE.State
	return state and state.statuses[ setIndex ], state and state.snapshot
end

---------------------------------------------------------------------------------------------------
-- store
---------------------------------------------------------------------------------------------------

-- moves the marked pieces of set setIndex into its chest; true when a run was started
function WARDROBE.StoreSet( setIndex )

	local set = Ready( setIndex )
	if set == nil then return false end

	local chest = WARDROBE.SetChest( set )

	if chest == nil then
		Say( "the shared storage reports no chests." )
		return false
	end

	local plan = WARDROBE.StorePlan( set, StatusOf( setIndex ) )
	TellSkipped( plan, "stays" )

	local moves = plan.moves

	if #moves == 0 then
		Say( "nothing of " .. set.name .. " to store." )
		return false
	end

	-- the whole storage's free room; a single chest's is not reported
	local storage = WARDROBE.SharedStorage()
	local okRoom, free = pcall( function() return storage:GetCapacity() - storage:GetCount() end )

	if okRoom and type( free ) == "number" and free < #moves then
		if free <= 0 then
			Say( "your shared storage is full." )
			return false
		end
		Say( "room for only " .. free .. " of " .. #moves .. " pieces." )
		while #moves > free do table.remove( moves ) end
	end

	Run( setIndex, moves, {
		kind  = "store",
		send  = function( move )
			local ok, err = pcall( function()
				local shortcut = Turbine.UI.Lotro.Shortcut( Turbine.UI.Lotro.ShortcutType.Item, move.data )
				storage:PerformShortcutDrop( shortcut, chest.index, false )
			end )
			if not ok then Say( "could not store " .. move.entry.name .. " (" .. tostring( err ) .. ")." ) end
		end,
		went  = function( record ) return record.state == WARDROBE.STATE_MISSING end,
		done  = "stored in " .. chest.name,
		stuck = "not stored (is the chest full?)",
	} )

	return true

end

-- a slot keeps its mark when its piece is replaced (Update from worn gear)
function WARDROBE.KeepStoreMarks( items, previous )

	if previous == nil then return items end

	for _, entry in ipairs( items ) do
		local old = select( 2, WARDROBE.FindEntry( previous, entry.slot ) )
		if old ~= nil and old.store then entry.store = true end
	end

	return items

end
