---------------------------------------------------------------------------------------------------
-- Wardrobe - constants, the equipment slot table and default settings
---------------------------------------------------------------------------------------------------
-- Wardrobe/ is a single package directory, so everything declared here without `local` is visible
-- to every other Wardrobe file. WARDROBE is the shared namespace.
---------------------------------------------------------------------------------------------------

WARDROBE = {}

WARDROBE.Version = "0.3.1"

WARDROBE.LocalPlayer = Turbine.Gameplay.LocalPlayer:GetInstance()

WARDROBE.ScreenWidth, WARDROBE.ScreenHeight = Turbine.UI.Display:GetSize()

---------------------------------------------------------------------------------------------------
-- equipment slots
---------------------------------------------------------------------------------------------------
-- index is the Turbine.Gameplay.Equipment value, which is also the index Equipment:GetItem takes.
-- Shield shares 17 with SecondaryWeapon and Instrument shares 18 with RangedWeapon. The Bridle (21)
-- is not offered: a saved Bridle piece is dropped on load, as any unknown slot is (Main.lua Normalise).
--
-- area/pos lay the set window out like the game's character window: jewellery down the left,
-- armour down the right, weapons and tools along the bottom. This is also the order a set is put on
-- in, so a left earring always goes on before the right one.
---------------------------------------------------------------------------------------------------

WARDROBE.Slots = {
	{ index = 13, label = "Earring 1",   area = "left",   pos = 1 },
	{ index = 14, label = "Earring 2",   area = "left",   pos = 2 },
	{ index = 10, label = "Necklace",    area = "left",   pos = 3 },
	{ index = 8,  label = "Bracelet 1",  area = "left",   pos = 4 },
	{ index = 9,  label = "Bracelet 2",  area = "left",   pos = 5 },
	{ index = 11, label = "Ring 1",      area = "left",   pos = 6 },
	{ index = 12, label = "Ring 2",      area = "left",   pos = 7 },
	{ index = 15, label = "Pocket",      area = "left",   pos = 8 },

	{ index = 1,  label = "Head",        area = "right",  pos = 1 },
	{ index = 6,  label = "Shoulders",   area = "right",  pos = 2 },
	{ index = 7,  label = "Back",        area = "right",  pos = 3 },
	{ index = 2,  label = "Chest",       area = "right",  pos = 4 },
	{ index = 4,  label = "Gloves",      area = "right",  pos = 5 },
	{ index = 3,  label = "Legs",        area = "right",  pos = 6 },
	{ index = 5,  label = "Boots",       area = "right",  pos = 7 },

	{ index = 16, label = "Main hand",   area = "bottom", pos = 1 },
	{ index = 17, label = "Off hand",    area = "bottom", pos = 2 },
	{ index = 18, label = "Ranged / class item", area = "bottom", pos = 3 },
	{ index = 19, label = "Craft tool",  area = "bottom", pos = 4 },
	{ index = 20, label = "Class slot",  area = "bottom", pos = 5 },
}

WARDROBE.SlotByIndex = {}
WARDROBE.SlotOrder = {}   -- [equipment index] = position in WARDROBE.Slots, the order sets are worked through

for i = 1, #WARDROBE.Slots do
	WARDROBE.SlotByIndex[ WARDROBE.Slots[i].index ] = WARDROBE.Slots[i]
	WARDROBE.SlotOrder[ WARDROBE.Slots[i].index ] = i
end

-- Slots whose current item has to come off before the set's piece goes on. With both of a pair
-- full, a clicked earring, bracelet or ring goes into the left slot, so the right one is emptied first
-- and the new piece lands there. The legendary slots (WARDROBE.LegendarySlots) are not listed: their
-- piece comes off first only when the player ticks "Unequip first" on it (entry.takeOffFirst).
-- Taking off is done by Lua (Backpack:PerformItemDrop), but only on a click of the button, never
-- by itself.
WARDROBE.TakeOffFirst = {
	[14] = true,   -- Earring 2
	[9]  = true,   -- Bracelet 2
	[12] = true,   -- Ring 2
}

-- Where each class wears its legendary class item. Most use the class slot; a Hunter's second
-- legendary is the bow in the ranged slot. A class not listed gets the default.
WARDROBE.MAIN_HAND = 16
WARDROBE.CLASS_ITEM_SLOT_DEFAULT = 20
WARDROBE.ClassItemSlot = {
	[162] = 18,   -- Hunter (Turbine.Gameplay.Class.Hunter): bow or crossbow
}

-- The game chooses which of a pair a clicked ring, earring or bracelet goes into, so a set counts a
-- pair as worn when both its items are on in either order.
WARDROBE.Partner = { [8] = 9, [9] = 8, [11] = 12, [12] = 11, [13] = 14, [14] = 13 }

function WARDROBE.SlotLabel( index )
	local slot = WARDROBE.SlotByIndex[ index ]
	return slot and slot.label or ( "Slot " .. tostring( index ) )
end

---------------------------------------------------------------------------------------------------
-- colours (the four-argument form is alpha first)
---------------------------------------------------------------------------------------------------
-- Solid only inside a window: a part-transparent back colour replaces what is behind it instead of
-- blending, so a highlight showed the world through the window. Frame colours are the slot borders
-- and the set rows' bars; the *Text twins are the brighter colours for words in the same state.
---------------------------------------------------------------------------------------------------

local function Hex( rgb, alpha )
	local r = tonumber( string.sub( rgb, 1, 2 ), 16 ) / 255
	local g = tonumber( string.sub( rgb, 3, 4 ), 16 ) / 255
	local b = tonumber( string.sub( rgb, 5, 6 ), 16 ) / 255
	return Turbine.UI.Color( alpha or 1, r, g, b )
end

WARDROBE.Hex = Hex

WARDROBE.Colors = {
	worn        = Hex( "4C8F50" ),
	inBags      = Hex( "E6B81A" ),
	missing     = Hex( "E5484D" ),
	takeOff     = Hex( "5B9BF5" ),
	storing     = Hex( "3FB8AF" ),   -- the storing spinner beside a set's name
	link        = Hex( "F2801A" ),   -- a same-named piece that needs dragging on
	none        = Hex( "393939" ),   -- a slot that is not part of the set

	wornText    = Hex( "86CF86" ),
	inBagsText  = Hex( "F0C83C" ),
	missingText = Hex( "FF8A84" ),
	linkText    = Hex( "FFA45C" ),
	storingText = Hex( "6FD6CE" ),
	count       = Hex( "FF8A84" ),   -- piece counts on the equip button: brighter than the red border

	text        = Hex( "F2EBCC" ),
	dim         = Hex( "A9AEB8" ),

	iconBg      = Hex( "0D0D0D" ),   -- behind item art
	selected    = Hex( "46381A" ),   -- the selected set's row
	rule        = Hex( "8C8F96" ),   -- the line under the tabs, the hover panel's border
	panelBg     = Hex( "0E1014" ),   -- the window's centre panel
	panelBorder = Hex( "33363C" ),
	dropLine    = Hex( "F0E25A" ),   -- where a dragged set lands
	titleBar    = Hex( "15171C" ),   -- the hover panel's title bar
	hoverBg     = Hex( "060605" ),   -- the hover panel
	tabOn       = Hex( "1E3C8C" ),
	tabOff      = Hex( "121317" ),
	tabTextOn   = Hex( "F2D26B" ),
	tabTextOff  = Hex( "9C8A5C" ),
	grip        = Hex( "6E727A" ),
}

-- the text colour of a slot state ("worn", "inBags", "missing")
function WARDROBE.StateTextColor( state )
	return WARDROBE.Colors[ tostring( state ) .. "Text" ] or WARDROBE.Colors.text
end

WARDROBE.SlotSize = 36   -- a stock quickslot
WARDROBE.IconSize = 32   -- item art

---------------------------------------------------------------------------------------------------
-- defaults
---------------------------------------------------------------------------------------------------
-- sets[i] = { name, chest, chestName, items = { { slot = <equipment index>, name, data, icon, store }, ... } }
-- A slot that has no entry is not part of the set: it is never checked and never equipped.
-- Positions are fractions of the screen, so a resolution change cannot strand a window off-screen.
---------------------------------------------------------------------------------------------------

-- the pace of a store run, in seconds between two sends (Storage.lua). It is learned and saved.
-- floorMax: no refusal is taken to mean anything slower than this is too fast (seen in game: refused
-- at 0.4 s, fine at 1 s), so one odd refusal cannot slow every later run right down.
WARDROBE.StorePaceLimits = { min = 0.3, start = 0.8, max = 3.0, floorMax = 1.5 }

WARDROBE.Defaults = {
	version  = 1,
	selected = 1,
	window   = { left = 0.3, top = 0.2 },
	button   = { left = 0.5, top = 0.7, visible = true },
	sets     = {},
	links    = {},   -- [item name] = { data, ... } - see Match.lua
	worn     = {},   -- [equipment slot] = data of the copy worn there - see Inventory.lua
	chests   = {},   -- { { index, name } } the shared storage's chests - see Storage.lua
	stored   = {},   -- [item name] = { { chest, art } } per copy, as last seen - see Storage.lua
}
