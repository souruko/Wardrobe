---------------------------------------------------------------------------------------------------
-- Wardrobe - the panel shown in the plugin manager
---------------------------------------------------------------------------------------------------
-- Sets are managed in their own window (drag and drop needs the room), so this panel only opens it
-- and shows or hides the floating equip button.
---------------------------------------------------------------------------------------------------

function WARDROBE.CreateOptionsPanel()

	local panel = Turbine.UI.Control()
	panel:SetSize( 360, 70 )

	local function Button( text, left, top, width, onClick )
		local button = Turbine.UI.Lotro.Button()
		button:SetParent( panel )
		button:SetPosition( left, top )
		button:SetSize( width, 20 )
		button:SetText( text )
		button.Click = onClick
		return button
	end

	Button( "Open Wardrobe", 10, 10, 200, function()
		WARDROBE.Window:Show()
	end )

	local toggle = Button( "", 10, 36, 200, function()
		WARDROBE.SetButtonVisible( not WARDROBE.Settings.button.visible )
	end )

	local function Render()
		toggle:SetText( WARDROBE.Settings.button.visible and "Hide equip button" or "Show equip button" )
	end

	Render()

	WARDROBE.RenderOptions = Render

	return panel

end
