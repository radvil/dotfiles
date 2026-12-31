local wz = require("wezterm")
local opts = {}

opts.window_background_opacity = 0.93
opts.hide_tab_bar_if_only_one_tab = true
opts.tab_bar_at_bottom = true
-- opts.window_background_image = '/path/to/wallpaper.jpg'
opts.window_padding = {
  left = 0,
  right = 0,
  top = 0,
  bottom = 0,
}
opts.cursor_blink_ease_in = "Constant"
opts.cursor_blink_ease_out = "Constant"
opts.cursor_blink_rate = 666
opts.force_reverse_video_cursor = false

local ok, theme = pcall(dofile, wz.config_dir .. "/colors/current.lua")
if ok and type(theme) == "table" then
	if theme.color_scheme then
		opts.color_scheme = theme.color_scheme
	end
	if theme.colors then
		opts.colors = theme.colors
	end
end

local ok_op, opacity = pcall(dofile, wz.config_dir .. "/opacity.lua")
if ok_op and type(opacity) == "table" and opacity.window_background_opacity ~= nil then
	opts.window_background_opacity = opacity.window_background_opacity
end

return {
	setup = function(config)
		for key, value in pairs(opts) do
			config[key] = value
		end
	end,
}
