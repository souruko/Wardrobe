---------------------------------------------------------------------------------------------------
-- Wardrobe - constants, the equipment slot table and default settings
---------------------------------------------------------------------------------------------------
-- Wardrobe/ is a single package directory, so everything declared here without `local` is visible
-- to every other Wardrobe file. WARDROBE is the shared namespace.
---------------------------------------------------------------------------------------------------

WARDROBE = {}

WARDROBE.Version = "0.2.0"

WARDROBE.LocalPlayer = Turbine.Gameplay.LocalPlayer:GetInstance()

WARDROBE.ScreenWidth, WARDROBE.ScreenHeight = Turbine.UI.Display:GetSize()

---------------------------------------------------------------------------------------------------
-- equipment slots
---------------------------------------------------------------------------------------------------
-- index is the Turbine.Gameplay.Equipment value, which is also the index Equipment:GetItem takes.
-- Shield shares 17 with SecondaryWeapon and Instrument shares 18 with RangedWeapon. Bridle (21) is
-- missing from SSG's documentation but present in the client.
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
	{ index = 21, label = "Bridle",      area = "right",  pos = 8 },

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
-- and the new piece lands there. A legendary can be refused while another one is in the slot: the
-- main hand always holds one, and the class's legendary class item slot (WARDROBE.LegendarySlots)
-- is added at run time. Taking off is done by Lua (Backpack:PerformItemDrop), but only on a click
-- of the button, never by itself.
WARDROBE.TakeOffFirst = {
	[14] = true,   -- Earring 2
	[9]  = true,   -- Bracelet 2
	[12] = true,   -- Ring 2
	[16] = true,   -- Main hand (legendary weapon)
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

WARDROBE.Colors = {
	worn    = Turbine.UI.Color( 1, 0.25, 0.70, 0.25 ),
	inBags  = Turbine.UI.Color( 1, 0.90, 0.72, 0.10 ),
	missing = Turbine.UI.Color( 1, 0.85, 0.18, 0.18 ),
	count   = Turbine.UI.Color( 1, 1.00, 0.30, 0.30 ),   -- piece counts: brighter than the red border
	takeOff = Turbine.UI.Color( 1, 0.30, 0.55, 0.95 ),
	link    = Turbine.UI.Color( 1, 0.95, 0.50, 0.10 ),   -- a same-named piece that needs dragging on
	none    = Turbine.UI.Color( 1, 0.22, 0.22, 0.22 ),
	iconBg  = Turbine.UI.Color( 1, 0.05, 0.05, 0.05 ),
	-- solid: a part-transparent back colour replaces what is behind it instead of blending, so
	-- the highlight showed the world through the window
	selected = Turbine.UI.Color( 1, 0.47, 0.36, 0.10 ),
	rowBg    = Turbine.UI.Color( 1, 0.12, 0.12, 0.12 ),
	dim     = Turbine.UI.Color( 1, 0.65, 0.65, 0.65 ),
	text    = Turbine.UI.Color( 1, 0.95, 0.92, 0.80 ),
}

WARDROBE.SlotSize = 36   -- a stock quickslot
WARDROBE.IconSize = 32   -- item art

---------------------------------------------------------------------------------------------------
-- defaults
---------------------------------------------------------------------------------------------------
-- sets[i] = { name, chest, chestName, items = { { slot = <equipment index>, name, data, icon, store }, ... } }
-- A slot that has no entry is not part of the set: it is never checked and never equipped.
-- Positions are fractions of the screen, so a resolution change cannot strand a window off-screen.
---------------------------------------------------------------------------------------------------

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
