return {
	run = function()
		fassert(rawget(_G, "new_mod"), "`Driptide` encountered an error loading the Darktide Mod Framework.")

		new_mod("Driptide", {
			mod_script       = "Driptide/scripts/mods/Driptide/Driptide",
			mod_data         = "Driptide/scripts/mods/Driptide/Driptide_data",
			mod_localization = "Driptide/scripts/mods/Driptide/Driptide_localization",
		})
	end,
	load_after = {
		"weapon_customization",
	},
	load_before = {},
	packages = {},
}
