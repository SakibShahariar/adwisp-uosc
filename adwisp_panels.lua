-- Adwisp fork: demo-mockup panels rendered through uosc's menu system.
-- Panels: top/context menu, right-click quick menu, playback settings,
-- video settings, main settings, seek preview info, and notifications.

local mp = require('mp')
local utils = require('mp.utils')

local function open(data)
	mp.commandv('script-message-to', 'uosc', 'open-menu', utils.format_json(data))
end

local function callback()
	return {'script-message-to', mp.get_script_name(), 'adwisp-panel-action'}
end

local function num(value, fallback)
	local n = tonumber(value)
	return n and n or fallback
end

--[[ TOP / CONTEXT MENU ]]
local function show_main_menu()
	open({
		type = 'adwisp-main',
		title = 'Menu',
		footnote = 'Enter select  ·  Esc close',
		callback = callback(),
		items = {
			{
				title = 'File', icon = 'folder',
				items = {
					{title = 'Open file', icon = 'file_open', value = 'open-file'},
					{title = 'Open recent', icon = 'history', value = 'recent'},
					{title = 'Video library', icon = 'video_library', value = 'library'},
					{separator = true, selectable = false, value = 'ignore'},
					{title = 'Properties', icon = 'info', value = 'properties'},
					{title = 'Show info', icon = 'help', value = 'show-info'},
				},
			},
			{
				title = 'Playback', icon = 'play_arrow',
				items = {
					{title = 'Play / Pause', hint = 'Space', icon = 'play_arrow', value = 'pause'},
					{title = 'Stop', hint = 'S', icon = 'stop', value = 'stop'},
					{title = 'Next', hint = 'N', icon = 'skip_next', value = 'next'},
					{title = 'Previous', hint = 'B', icon = 'skip_previous', value = 'prev'},
					{separator = true, selectable = false, value = 'ignore'},
					{title = 'Seek forward', hint = '→', icon = 'forward_10', value = 'seek-fwd'},
					{title = 'Seek backward', hint = '←', icon = 'replay_10', value = 'seek-back'},
					{title = 'Skip to…', hint = 'S', icon = 'schedule', value = 'skip-to'},
				},
			},
			{
				title = 'Audio', icon = 'graphic_eq',
				items = {
					{title = 'Audio tracks', icon = 'graphic_eq', value = 'audio-menu'},
					{title = 'Audio devices', icon = 'speaker', value = 'audio-device-menu'},
					{title = 'Mute', icon = 'volume_off', value = 'mute'},
				},
			},
			{
				title = 'Subtitles', icon = 'subtitles',
				items = {
					{title = 'Subtitle tracks', icon = 'subtitles', value = 'subtitle-menu'},
				},
			},
			{title = 'Video', icon = 'theaters', value = 'video-settings'},
			{title = 'Tools', icon = 'build', value = 'settings'},
		},
	})
end

--[[ RIGHT CLICK QUICK MENU ]]
local function show_quick_menu()
	open({
		type = 'adwisp-quick',
		title = 'Quick actions',
		footnote = 'Enter select  ·  Esc close',
		callback = callback(),
		items = {
			{
				title = mp.get_property_native('pause') and 'Play' or 'Pause',
				hint = 'Space', icon = 'play_arrow', value = 'pause',
			},
			{title = 'Remove from playlist', hint = 'Del', icon = 'close', value = 'remove-playlist'},
			{separator = true, selectable = false, value = 'ignore'},
			{title = 'Properties', hint = 'I', icon = 'info', value = 'properties'},
			{title = 'Open file location', hint = 'Ctrl+O', icon = 'folder_open', value = 'file-location'},
			{title = 'Show info', hint = 'Tab', icon = 'help', value = 'show-info'},
		},
	})
end

--[[ PLAYBACK SETTINGS ]]
local function show_playback_settings()
	local speed = num(mp.get_property_native('speed'), 1)
	local loop = mp.get_property_native('loop-file') or 'no'
	local hwdec = mp.get_property_native('hwdec') or 'auto'
	local deint = mp.get_property_native('deinterlace') or 'no'
	open({
		type = 'adwisp-playback-settings',
		title = 'Playback Settings',
		footnote = 'Adjust how your media plays',
		callback = callback(),
		items = {
			{title = 'Playback speed', hint = string.format('%.2fx', speed),
				icon = 'speed', value = 'speed'},
			{separator = true, selectable = false, value = 'ignore'},
			{title = 'A-B loop', hint = (mp.get_property_native('ab-loop-a') and mp.get_property_native('ab-loop-a') ~= 'no') and 'Active' or 'Off', icon = 'loop', value = 'ab-loop'},
			{title = 'Repeat mode', hint = tostring(loop), icon = 'repeat', value = 'repeat'},
			{title = 'Hardware decoding', hint = tostring(hwdec), icon = 'memory', value = 'hwdec'},
			{title = 'Deinterlace', hint = tostring(deint), icon = 'deinterlace', value = 'deinterlace'},
		},
	})
end

--[[ VIDEO SETTINGS ]]
local function show_video_settings()
	local function setting(title, prop, icon)
		return {title = title, hint = tostring(mp.get_property_native(prop) or 'default'),
			icon = icon or 'tune', value = 'video:' .. prop}
	end
	local function adjustment(title, prop, icon, step)
		local current = num(mp.get_property_native(prop), 0)
		return {
			title = title, hint = tostring(current), icon = icon,
			items = {
				{title = 'Increase', value = 'video-adjust:' .. prop .. ':' .. tostring(step)},
				{title = 'Decrease', value = 'video-adjust:' .. prop .. ':' .. tostring(-step)},
				{title = 'Reset', value = 'video-adjust:' .. prop .. ':reset'},
			},
		}
	end
	open({
		type = 'adwisp-video-settings',
		title = 'Video Settings',
		footnote = 'Select a setting to adjust it',
		callback = callback(),
		items = {
			setting('Aspect ratio', 'video-aspect-override', 'aspect_ratio'),
			adjustment('Video zoom', 'video-zoom', 'zoom_in', 0.25),
			setting('Scaling mode', 'scale', 'transform'),
			setting('Deinterlace', 'deinterlace', 'deinterlace'),
			{separator = true, selectable = false, value = 'ignore'},
			adjustment('Brightness', 'brightness', 'brightness_7', 5),
			adjustment('Contrast', 'contrast', 'contrast', 5),
			adjustment('Saturation', 'saturation', 'palette', 5),
		},
	})
end

--[[ MAIN SETTINGS PANEL ]]
local function show_settings()
	open({
		type = 'adwisp-settings',
		title = 'Settings',
		footnote = 'Everything you need, in one place',
		callback = callback(),
		items = {
			{title = 'Adwisp preferences', icon = 'settings', active = true, value = 'preferences'},
			{title = 'Playback', icon = 'play_arrow', value = 'playback-settings'},
			{title = 'Audio', icon = 'graphic_eq', value = 'audio-menu'},
			{title = 'Subtitles', icon = 'subtitles', value = 'subtitle-menu'},
			{title = 'Video', icon = 'theaters', value = 'video-settings'},
		},
	})
end

--[[ SEEK PREVIEW INFO ]]
local function show_seek_preview()
	local pos = num(mp.get_property_native('time-pos'), 0)
	local duration = num(mp.get_property_native('duration'), 0)
	local function fmt(s)
		if type(s) ~= 'number' or s < 0 then return '--:--' end
		s = math.floor(s)
		return string.format('%d:%02d:%02d', math.floor(s / 3600),
			math.floor(s % 3600 / 60), s % 60)
	end
	open({
		type = 'adwisp-seek-preview',
		title = 'Seek preview',
		footnote = fmt(pos) .. ' / ' .. fmt(duration),
		callback = callback(),
		items = {
			{title = 'Current position', hint = fmt(pos), icon = 'schedule', value = 'noop'},
			{title = 'Duration', hint = fmt(duration), icon = 'timer', value = 'noop'},
		},
	})
end

--[[ NOTIFICATION TOAST ]]
local function notify(text)
	mp.commandv('script-message-to', 'uosc', 'set', 'adwisp_notification', tostring(text))
	mp.commandv('script-message-to', 'uosc', 'flash-elements', 'top_bar')
	mp.add_timeout(2.5, function()
		mp.commandv('script-message-to', 'uosc', 'set', 'adwisp_notification', '')
	end)
end

--[[ ACTIONS ]]
local function run_menu(name)
	if name == 'uosc/menu-blurred' then
		mp.commandv('script-binding', 'uosc/menu-blurred')
	elseif name == 'uosc/audio' or name == 'audio-menu' then
		mp.commandv('script-binding', 'uosc/audio')
	elseif name == 'uosc/subtitles' or name == 'subtitle-menu' then
		mp.commandv('script-binding', 'uosc/subtitles')
	elseif name == 'audio-device-menu' then
		mp.commandv('script-binding', 'uosc/audio-device')
	elseif name == 'uosc/open-file' or name == 'open-file' then
		mp.commandv('script-binding', 'uosc/open-file')
	elseif name == 'subtitle-settings' then
		mp.commandv('script-binding', 'uosc/subtitles')
	else
		mp.commandv('script-binding', name)
	end
end

mp.register_script_message('adwisp-panel-action', function(json)
	local event = utils.parse_json(json)
	if type(event) ~= 'table' then return end
	local value = tostring(event.value or '')
	if value == 'pause' then
		mp.commandv('cycle', 'pause')
	elseif value == 'stop' then
		mp.commandv('stop')
	elseif value == 'next' then
		mp.commandv('playlist-next', 'weak')
	elseif value == 'prev' then
		mp.commandv('playlist-prev', 'weak')
	elseif value == 'seek-fwd' then
		mp.commandv('add', 'time-pos', 5)
	elseif value == 'seek-back' then
		mp.commandv('add', 'time-pos', -5)
	elseif value == 'skip-to' then
		mp.commandv('script-binding', 'uosc/timeline')
	elseif value == 'mute' then
		mp.commandv('cycle', 'mute')
	elseif value == 'recent' then
		mp.commandv('script-message', 'adwisp-recent')
	elseif value == 'library' then
		mp.commandv('script-message', 'adwisp-library')
	elseif value == 'main-menu' then
		show_main_menu()
	elseif value == 'quick-menu' then
		show_quick_menu()
	elseif value == 'playback-settings' then
		show_playback_settings()
	elseif value == 'video-settings' then
		show_video_settings()
	elseif value == 'settings' then
		show_settings()
	elseif value == 'seek-preview' then
		show_seek_preview()
	elseif value == 'speed' then
		local presets = {0.5, 0.75, 1, 1.25, 1.5, 1.75, 2, 2.5, 3, 4}
		local current = num(mp.get_property_native('speed'), 1)
		local next_index = 1
		for index, preset in ipairs(presets) do
			if math.abs(preset - current) < 0.001 then
				next_index = index % #presets + 1
				break
			elseif preset > current then
				next_index = index
				break
			end
		end
		mp.set_property_number('speed', presets[next_index])
		show_playback_settings()
	elseif value == 'ab-loop' then
		local a = tonumber(mp.get_property('ab-loop-a'))
		local b = tonumber(mp.get_property('ab-loop-b'))
		local position = num(mp.get_property_native('time-pos'), 0)
		if not a then
			mp.set_property_number('ab-loop-a', position)
		elseif not b then
			mp.set_property_number('ab-loop-b', position)
		else
			mp.set_property('ab-loop-a', 'no')
			mp.set_property('ab-loop-b', 'no')
		end
		show_playback_settings()
	elseif value == 'repeat' then
		local loop = mp.get_property('loop-file') or 'no'
		mp.set_property('loop-file', loop == 'no' and 'inf' or 'no')
		show_playback_settings()
	elseif value == 'hwdec' then
		local modes = {'auto', 'no', 'auto-safe', 'auto-copy'}
		local current = mp.get_property('hwdec') or 'auto'
		local next_index = 1
		for index, mode in ipairs(modes) do
			if mode == current then next_index = index % #modes + 1 break end
		end
		mp.set_property('hwdec', modes[next_index])
		show_playback_settings()
	elseif value == 'deinterlace' then
		local enabled = mp.get_property_native('deinterlace') == true
		mp.set_property_native('deinterlace', not enabled)
		show_playback_settings()
	elseif value == 'remove-playlist' then
		local count = num(mp.get_property_native('playlist-count'), 0)
		if count > 0 then
			mp.commandv('playlist-remove', 'current')
		else
			notify('playlist is empty')
		end
	elseif value == 'properties' then
		local path = mp.get_property('path') or 'No file loaded'
		local title = mp.get_property('media-title') or ''
		local duration = num(mp.get_property_native('duration'), 0)
		local video = mp.get_property_native('video-params') or {}
		local dimensions = type(video) == 'table' and video.w and video.h
			and (tostring(video.w) .. ' × ' .. tostring(video.h)) or 'Unknown'
		local details = table.concat({
			'File: ' .. path,
			'Title: ' .. title,
			'Duration: ' .. string.format('%.0f seconds', duration),
			'Resolution: ' .. dimensions,
		}, '\\n')
		mp.commandv('show-text', details, 7000)
	elseif value == 'show-info' then
		mp.commandv('script-binding', 'stats/display-stats-toggle')
	elseif value == 'preferences' then
		mp.commandv('script-message', 'adwisp-preferences')
	elseif value == 'open-file' then
		run_menu('open-file')
	elseif value == 'file-location' then
		local path = mp.get_property_native('path') or ''
		if path ~= '' then
			local directory = utils.split_path(path)
			local separator = package.config:sub(1, 1)
			local opener = separator == '\\\\' and 'explorer' or 'xdg-open'
			if separator ~= '\\\\' and mp.get_property_native('platform') == 'darwin' then opener = 'open' end
			mp.commandv('run', opener, directory)
		end
	elseif value == 'wallpaper' then
		notify('Set as wallpaper requires a desktop integration script')
	elseif value:match('^video%-adjust:') then
		local prop, amount = value:match('^video%-adjust:([^:]+):(.+)
		local prop = value:sub(7)
		if prop == 'video-aspect-override' then
			local choices = {'no', '16:9', '4:3', '2.35:1'}
			local current = mp.get_property(prop) or ''
			local next_index = 1
			for index, choice in ipairs(choices) do
				if choice == current then next_index = index % #choices + 1 break end
			end
			mp.set_property(prop, choices[next_index])
		elseif prop == 'video-zoom' then
			local current = num(mp.get_property_native(prop), 0)
			mp.set_property_number(prop, math.max(-4, math.min(4, current + 0.25)))
		elseif prop == 'scale' then
			local choices = {'bilinear', 'bicubic', 'spline36', 'lanczos'}
			local current = mp.get_property(prop) or 'bilinear'
			local next_index = 1
			for index, choice in ipairs(choices) do
				if choice == current then next_index = index % #choices + 1 break end
			end
			mp.set_property(prop, choices[next_index])
		elseif prop == 'deinterlace' then
			mp.set_property_native(prop, mp.get_property_native(prop) ~= true)
		else
			local current = num(mp.get_property_native(prop), 0)
			mp.set_property_number(prop, math.max(-100, math.min(100, current + 5)))
		end
		show_video_settings()
	elseif value:match('^uosc/') or value:match('^audio%-') or value:match('^subtitle%-') then
		run_menu(value)
	end
end)

mp.register_script_message('adwisp-main-menu', show_main_menu)
mp.register_script_message('adwisp-quick-menu', show_quick_menu)
mp.register_script_message('adwisp-playback-settings', show_playback_settings)
mp.register_script_message('adwisp-video-settings', show_video_settings)
mp.register_script_message('adwisp-settings', show_settings)
mp.register_script_message('adwisp-seek-preview', show_seek_preview)
mp.register_script_message('adwisp-notify', function(text) notify(text or '') end)

mp.add_key_binding('CTRL+ALT+M', 'adwisp-main-menu', show_main_menu)
mp.add_key_binding('MBTN_RIGHT', 'adwisp-quick-menu', show_quick_menu)
mp.add_key_binding('CTRL+ALT+F4', 'adwisp-settings', show_settings)
mp.add_key_binding('CTRL+ALT+F6', 'adwisp-playback-settings', show_playback_settings)
mp.add_key_binding('CTRL+ALT+F7', 'adwisp-video-settings', show_video_settings)

mp.register_event('file-loaded', function()
	local title = mp.get_property_native('media-title')
	if title then notify('Now playing: ' .. tostring(title)) end
end)
)
		if prop and amount then
			if amount == 'reset' then
				mp.set_property_number(prop, 0)
			else
				local step = tonumber(amount)
				local current = num(mp.get_property_native(prop), 0)
				local limit = prop == 'video-zoom' and 4 or 100
				if step then mp.set_property_number(prop, math.max(-limit, math.min(limit, current + step))) end
			end
		end
		show_video_settings()
	elseif value:match('^video:') then
		local prop = value:sub(7)
		if prop == 'video-aspect-override' then
			local choices = {'no', '16:9', '4:3', '2.35:1'}
			local current = mp.get_property(prop) or ''
			local next_index = 1
			for index, choice in ipairs(choices) do
				if choice == current then next_index = index % #choices + 1 break end
			end
			mp.set_property(prop, choices[next_index])
		elseif prop == 'video-zoom' then
			local current = num(mp.get_property_native(prop), 0)
			mp.set_property_number(prop, math.max(-4, math.min(4, current + 0.25)))
		elseif prop == 'scale' then
			local choices = {'bilinear', 'bicubic', 'spline36', 'lanczos'}
			local current = mp.get_property(prop) or 'bilinear'
			local next_index = 1
			for index, choice in ipairs(choices) do
				if choice == current then next_index = index % #choices + 1 break end
			end
			mp.set_property(prop, choices[next_index])
		elseif prop == 'deinterlace' then
			mp.set_property_native(prop, mp.get_property_native(prop) ~= true)
		else
			local current = num(mp.get_property_native(prop), 0)
			mp.set_property_number(prop, math.max(-100, math.min(100, current + 5)))
		end
		show_video_settings()
	elseif value:match('^uosc/') or value:match('^audio%-') or value:match('^subtitle%-') then
		run_menu(value)
	end
end)

mp.register_script_message('adwisp-main-menu', show_main_menu)
mp.register_script_message('adwisp-quick-menu', show_quick_menu)
mp.register_script_message('adwisp-playback-settings', show_playback_settings)
mp.register_script_message('adwisp-video-settings', show_video_settings)
mp.register_script_message('adwisp-settings', show_settings)
mp.register_script_message('adwisp-seek-preview', show_seek_preview)
mp.register_script_message('adwisp-notify', function(text) notify(text or '') end)

mp.add_key_binding('CTRL+ALT+M', 'adwisp-main-menu', show_main_menu)
mp.add_key_binding('MBTN_RIGHT', 'adwisp-quick-menu', show_quick_menu)
mp.add_key_binding('CTRL+ALT+F4', 'adwisp-settings', show_settings)
mp.add_key_binding('CTRL+ALT+F6', 'adwisp-playback-settings', show_playback_settings)
mp.add_key_binding('CTRL+ALT+F7', 'adwisp-video-settings', show_video_settings)

mp.register_event('file-loaded', function()
	local title = mp.get_property_native('media-title')
	if title then notify('Now playing: ' .. tostring(title)) end
end)
