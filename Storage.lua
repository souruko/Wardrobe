---------------------------------------------------------------------------------------------------
-- Wardrobe - moving a set's marked pieces into a chest of the shared storage
---------------------------------------------------------------------------------------------------
-- Each piece of a set can be marked (entry.store = true), and each set names a chest of the shared
-- storage (set.chest = chest index, set.chestName = its name when it was picked). The Store button
-- moves every marked piece that is worn or in the bags into that chest - straight off the character
-- too, as dragging a piece from the character panel into the vault does.
--
-- The server refuses moves sent too fast ("Too many requests, slow down." after 3-4 at 0.4 s, seen
-- in game), and says so only in chat. A refused move leaves the piece where it was, and a move sent
-- while the one before is still on its way fails as well. So a run sends one piece, waits until it
-- has arrived (gone from the character and the storage's count up by one), and only then sends the
-- next - never two on the way at once. Between two sends it also keeps the learned pace
-- (settings.storePace = { gap, floor }):
--   * every piece that goes through tries the next PROBE seconds sooner, but never at or below the
--     floor, the fastest spacing the server has refused;
--   * "Too many requests" in chat (WARDROBE.OnStoreChat) raises the floor to the spacing just
--     refused (at most limits.floorMax: a refusal after a long pause says nothing about spacing),
--     slows the gap down, and the piece goes again after REFUSED_WAIT;
--   * a run without a refusal lowers the floor by FLOOR_DECAY, so an odd refusal wears off.
-- Only the chat line slows the pace. A piece that neither arrives nor is refused within
-- CONFIRM_TIMEOUT is sent again, but that is lag, not a refusal, and the pace is left alone.
-- "Arrived" is: gone from the character, and the storage's count up or ItemAdded seen - or gone for
-- LEFT_GRACE, since the game may report the count late and a piece only leaves once the server took
-- it. After MAX_TRIES sends a piece is given up and reported.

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

local PROBE = 0.1            -- each piece that goes through tries the next this much sooner
local POLL = 0.2             -- how often a piece on its way is checked
local CONFIRM_TIMEOUT = 6.0  -- a piece neither arrived nor refused by then counts as refused
local REFUSED_WAIT = 3.0     -- after a refusal, before the piece goes again
local SLOW_FACTOR = 1.5      -- a refusal stretches the gap by this much
local MAX_TRIES = 3          -- sends per piece before it is given up (and reported)
local LEFT_GRACE = 0.5       -- gone from the character this long counts as arrived
local FLOOR_DECAY = 0.85     -- a run without a refusal lowers the floor by this factor
local CHECK_DELAY = 1.0      -- after the last move: which pieces actually went

WARDROBE.Storing = nil    -- { set, done, total, entry, waiting, cancelled } while a store run is going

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

-- gives the set the i-th known chest (the chest dropdown's pick)
function WARDROBE.PickChest( set, i )

	local chests = WARDROBE.Settings.chests or {}
	if set == nil or chests[ i ] == nil then return end

	set.chest = chests[ i ].index
	set.chestName = chests[ i ].name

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
-- the Store button: one answer for the window's sidebar and the on-screen panel
---------------------------------------------------------------------------------------------------

local function PieceCount( n ) return n .. ( n == 1 and " piece" or " pieces" ) end

-- { text, enabled, note, noteColor } for the Store button of set setIndex. The number is what a
-- click would move: ticked pieces that are worn or in the bags and that Wardrobe can name exactly.
function WARDROBE.StoreButtonState( setIndex )

	local set = WARDROBE.Settings.sets[ setIndex ]
	local state = WARDROBE.State
	local status = set and state and state.statuses[ setIndex ] or nil
	local moves = #WARDROBE.StorePlan( set, status, state and state.snapshot ).moves
	local marked, noLink = WARDROBE.StoreCounts( set )
	local open = WARDROBE.StorageOpen()
	local chest = WARDROBE.SetChest( set )
	local storing = WARDROBE.Storing

	local out = { noteColor = WARDROBE.Colors.dim }

	if storing ~= nil and storing.cancelled then
		out.text = "Stopping..."
	elseif storing ~= nil then
		out.text = "Stop storing (" .. storing.done .. " / " .. storing.total .. ")"
	elseif moves > 0 then
		out.text = "Store " .. PieceCount( moves )
	else
		out.text = "Store pieces"
	end

	-- while a run goes the button stops it
	if storing ~= nil then
		out.enabled = not storing.cancelled
	else
		out.enabled = open and chest ~= nil and moves > 0
	end

	if storing ~= nil and storing.waiting then
		out.note = "The server asked to slow down. Waiting a moment, then going slower."
	elseif storing ~= nil and storing.set ~= nil then
		out.note = ( storing.cancelled and "Stopping " or "Storing " ) .. tostring( storing.set.name ) .. "."
	elseif noLink > 0 then
		out.note = PieceCount( noLink ) .. " not linked: drag each onto its slot once."
		out.noteColor = WARDROBE.Colors.linkText
	elseif marked == 0 then
		out.note = "Tick pieces in the Storage tab."
	elseif moves == 0 then
		out.note = "No ticked piece is on you."
	elseif not open then
		out.note = "Open shared storage at a vault-keeper."
	elseif chest == nil then
		out.note = "The shared storage reports no chests."
	else
		out.note = "Into chest " .. chest.name .. "."
	end

	return out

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
	link      = "not linked - drag it onto its slot once",
	copy      = "you carry another item with this name - drag this copy onto its slot once",
}

local function Say( text ) Turbine.Shell.WriteLine( "Wardrobe: " .. text ) end

local function Pieces( n ) return n .. ( n == 1 and " piece" or " pieces" ) end

-- where set is in the list now: the player may reorder or delete sets while a run goes
local function IndexOf( set )
	for i, other in ipairs( WARDROBE.Settings.sets ) do
		if other == set then return i end
	end
	return nil
end

-- the record of entry in set after a fresh read
local function Reread( set, entry )
	WARDROBE.Refresh( true )
	local setIndex = IndexOf( set )
	local status = setIndex and WARDROBE.State and WARDROBE.State.statuses[ setIndex ] or nil
	local record = status and status.bySlot[ entry.slot ] or nil
	if record ~= nil and record.entry ~= entry then return nil end
	return record
end

-- the learned pace between two sends (settings.storePace)
function WARDROBE.StorePace()
	local limits = WARDROBE.StorePaceLimits
	local pace = WARDROBE.Settings.storePace
	if type( pace ) ~= "table" then
		pace = {}
		WARDROBE.Settings.storePace = pace
	end
	pace.gap = tonumber( pace.gap ) or limits.start
	return pace
end

-- the run going now, for the chat and storage events (Main.lua hooks)
local current = nil

-- "Too many requests, slow down." while a piece is on its way: it was refused
function WARDROBE.OnStoreChat( args )
	if current == nil or args == nil then return end
	local message = tostring( args.Message or "" ):lower()
	if message:find( "too many requests", 1, true ) or message:find( "slow down", 1, true ) then
		current.Refused()
	end
end

-- stops the store run going now, if any (the Store buttons and the equip button while storing)
function WARDROBE.CancelStore()
	if current ~= nil then current.Cancel() end
end

-- an item arrived in the shared storage: check the piece on its way at once
function WARDROBE.OnStoreArrived()
	if current ~= nil then current.Arrived() end
end

-- the pace in hundredths of a second: it is saved, and the euro client saves numbers as text
local function Round( seconds ) return math.floor( seconds * 100 + 0.5 ) / 100 end

-- how many items named name are worn or in the bags, after the last Reread
local function Carried( name )
	local snapshot = WARDROBE.State and WARDROBE.State.snapshot or nil
	if snapshot == nil or name == nil then return nil end
	return snapshot.nameCount[ name ] or 0
end

local function StorageCount()
	local storage = WARDROBE.SharedStorage()
	local ok, count = pcall( function() return storage:GetCount() end )
	return ok and tonumber( count ) or nil
end

--[[ Runs moves for set setIndex (followed by identity once started). job = {
	  kind    "store", for the window
	  send    function( move ) - sends one move; false when it cannot be sent at all (stops the run),
	          "failed" when the client would not take it this time (tried again, quietly)
	  went    function( record ) - true when the piece has left the character
	  done    text after the count, e.g. "stored in Raid"
	  stuck   text before the names of pieces that did not move
	} ]]
local function Run( setIndex, moves, job )

	-- followed by identity from here on: the set's index can change while the run goes
	local set = WARDROBE.Settings.sets[ setIndex ]

	local limits = WARDROBE.StorePaceLimits
	local pace = WARDROBE.StorePace()
	local Now = Turbine.Engine.GetGameTime

	WARDROBE.Storing = { set = set, kind = job.kind, done = 0, total = #moves }
	if WARDROBE.StartSpinner ~= nil then WARDROBE.StartSpinner() end

	local index, tries = 1, 0
	local lastSend = nil         -- game time of the last send
	local sentGap = nil          -- the spacing the piece on its way was sent at
	local sentAt, countBefore = nil, nil
	local awaiting = false       -- a piece is on its way
	local refused = false
	local arrivedSeen = false    -- ItemAdded since the last send
	local leftAt = nil           -- when the piece on its way was first seen gone from the character
	local carriedBefore = nil    -- same-named items on the character before the piece's first send
	local anyRefusal = false     -- this run was refused at least once
	local SendCurrent, Check

	local function Finish()

		current = nil
		WARDROBE.Storing = nil

		-- no refusal this run: the floor wears off a little
		local floor = tonumber( pace.floor )
		if floor ~= nil and not anyRefusal then
			floor = Round( floor * FLOOR_DECAY )
			pace.floor = floor >= limits.min and floor or nil
		end
		WARDROBE.Save()          -- the pace

		local stuck = {}

		for _, move in ipairs( moves ) do
			local record = Reread( set, move.entry )
			if not move.stored and record ~= nil and not job.went( record ) then
				stuck[ #stuck + 1 ] = move.entry.name
			end
		end

		WARDROBE.Redraw()

		if #moves - #stuck > 0 then Say( Pieces( #moves - #stuck ) .. " " .. job.done .. "." ) end
		if #stuck > 0 then Say( job.stuck .. ": " .. table.concat( stuck, ", " ) .. "." ) end

	end

	local function Stop( text )
		if text ~= nil then Say( text ) end
		awaiting = false
		while #moves >= index do table.remove( moves ) end
		WARDROBE.After( "store", CHECK_DELAY, Finish )
	end

	-- the player stopped the run: nothing more is sent; a piece on its way still counts
	local function Cancel()
		if WARDROBE.Storing.cancelled then return end
		WARDROBE.Storing.cancelled = true
		WARDROBE.Storing.waiting = nil
		local keep = awaiting and index or index - 1
		while #moves > keep do table.remove( moves ) end
		awaiting = false
		Say( "storing stopped." )
		WARDROBE.Redraw()
		WARDROBE.After( "store", CHECK_DELAY, Finish )
	end

	-- true when the piece of move has left the character. By name alone a second copy (two rings
	-- of one name) still matches the slot after the first went, so the number carried counts too.
	local function Left( move, record )
		if record == nil or job.went( record ) then return true end
		local carried = Carried( move.entry.name )
		return carriedBefore ~= nil and carried ~= nil and carried < carriedBefore
	end

	local function Advance()
		index, tries, carriedBefore = index + 1, 0, nil
		WARDROBE.Storing.done = index - 1
		WARDROBE.Storing.waiting = nil
	end

	SendCurrent = function()

		local move = moves[ index ]
		if move == nil then return WARDROBE.After( "store", CHECK_DELAY, Finish ) end
		if IndexOf( set ) == nil then return Stop( "the set was deleted - stopped." ) end
		if not WARDROBE.StorageOpen() then return Stop( "the shared storage was closed - stopped." ) end

		-- keep the pace since the last send
		local now = Now()
		local wait = lastSend and ( lastSend + pace.gap - now ) or 0
		if wait > 0 then
			WARDROBE.Redraw()
			return WARDROBE.After( "store", wait, SendCurrent )
		end

		if tries == 0 then
			Reread( set, move.entry )
			carriedBefore = Carried( move.entry.name )
		end
		tries = tries + 1
		sentGap = lastSend and ( now - lastSend ) or nil
		lastSend, sentAt = now, now
		countBefore = StorageCount()
		refused, awaiting, arrivedSeen, leftAt = false, true, false, nil

		WARDROBE.Storing.entry = move.entry
		local sent = job.send( move )
		if sent == false then return Stop() end

		if sent == "failed" then
			-- nothing went out: try again shortly, without counting it against the pace
			awaiting = false
			local record = Reread( set, move.entry )
			if Left( move, record ) then
				move.stored = true
				Advance()
				return SendCurrent()
			end
			if tries >= MAX_TRIES then Advance() end
			WARDROBE.Redraw()
			return WARDROBE.After( "store", REFUSED_WAIT, SendCurrent )
		end

		WARDROBE.Redraw()
		-- a refusal can come back during the send itself
		WARDROBE.After( "store", refused and 0 or POLL, Check )

	end

	-- the server said "Too many requests": the spacing just refused is too fast. A send after a
	-- long pause (a retry, a slow answer) was not refused for its spacing, so the floor takes no
	-- more than floorMax from it.
	local function SlowDown()
		anyRefusal = true
		local spacing = math.min( limits.floorMax, sentGap or pace.gap )
		pace.floor = Round( math.max( tonumber( pace.floor ) or 0, spacing ) )
		pace.gap = Round( math.min( limits.max, math.max( pace.gap, spacing ) * SLOW_FACTOR ) )
		WARDROBE.Save()
	end

	-- refusedByServer: the note says the server asked to slow down; a slow answer does not
	local function Retry( refusedByServer )
		WARDROBE.Storing.waiting = refusedByServer and true or nil
		if tries >= MAX_TRIES then Advance() end      -- given up; Finish reports it
		WARDROBE.Redraw()
		WARDROBE.After( "store", REFUSED_WAIT, SendCurrent )
	end

	Check = function()

		if not awaiting then return end
		local move = moves[ index ]
		local record = Reread( set, move.entry )
		local left = Left( move, record )
		if left and leftAt == nil then leftAt = Now() end
		local count = StorageCount()
		local landed = countBefore == nil or count == nil or count > countBefore or arrivedSeen
			or ( leftAt ~= nil and Now() - leftAt >= LEFT_GRACE )

		if left and landed then
			-- in the storage: the next may go, a little sooner
			awaiting = false
			local floor = tonumber( pace.floor )
			pace.gap = Round( math.max( limits.min, floor and ( floor + PROBE ) or 0, pace.gap - PROBE ) )
			move.stored = true
			Advance()
			return SendCurrent()
		end

		if refused and not left then
			awaiting = false
			SlowDown()
			return Retry( true )
		end

		if Now() - sentAt >= CONFIRM_TIMEOUT then
			awaiting = false
			if left then
				-- gone from the character, though the count never showed it: take it as stored
				move.stored = true
				Advance()
				return SendCurrent()
			end
			-- no word from the server: send it again, but this is lag, not a refusal - the pace stays
			return Retry()
		end

		WARDROBE.After( "store", POLL, Check )

	end

	current = {
		Refused = function()
			if not awaiting then return end
			refused = true
			WARDROBE.After( "store", 0, Check )
		end,
		Arrived = function()
			if not awaiting then return end
			arrivedSeen = true
			WARDROBE.After( "store", 0, Check )
		end,
		Cancel = Cancel,
	}

	SendCurrent()

end

-- the plan's skipped pieces, told in chat. A piece neither worn nor carried goes untold: it is
-- most likely stored already, and a partial store would list every such piece each time
local function TellSkipped( plan, verb )
	for _, skip in ipairs( plan.skipped ) do
		if skip.reason ~= "missing" then Say( skip.entry.name .. " " .. verb .. ": " .. ( REASON[ skip.reason ] or skip.reason ) .. "." ) end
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
			-- the client throws ("Failed to get the item to deposit.") when it cannot pick the item up
			-- right then, e.g. while the last move is settling. Not told in chat: the run tries the piece
			-- again, and the final report names it if it never went.
			local ok = pcall( function()
				local shortcut = Turbine.UI.Lotro.Shortcut( Turbine.UI.Lotro.ShortcutType.Item, move.data )
				storage:PerformShortcutDrop( shortcut, chest.index, false )
			end )
			if not ok then return "failed" end
		end,
		went  = function( record ) return record.state == WARDROBE.STATE_MISSING end,
		done  = "stored in " .. chest.name,
		stuck = "not stored (is the chest full?)",
	} )

	return true

end

-- a slot keeps its storage mark and its "Unequip first" tick when its piece is replaced (Update
-- from worn gear)
function WARDROBE.KeepStoreMarks( items, previous )

	if previous == nil then return items end

	for _, entry in ipairs( items ) do
		local old = select( 2, WARDROBE.FindEntry( previous, entry.slot ) )
		if old ~= nil and old.store then entry.store = true end
		if old ~= nil and old.takeOffFirst then entry.takeOffFirst = true end
	end

	return items

end
