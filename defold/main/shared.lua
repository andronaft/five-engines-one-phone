-- State shared between main.script, the render script and the HUD (all scripts share one Lua state).
return {
	view = nil, proj = nil,
	sun_on = false,      -- day: the sun light and its shadow pass are on
	sun_view = nil, sun_proj = nil,
	to_unit = vmath.matrix4_translation(vmath.vector3(0.5, 0.5, 0.5)) * vmath.matrix4_scale(vmath.vector3(0.5, 0.5, 0.5)), -- clip -1..1 -> 0..1
	constants = {},      -- name -> vector4 for terrain, keeper, flowers
	sky = {},            -- name -> vector4 for the sky
	hud_text = "",
}
