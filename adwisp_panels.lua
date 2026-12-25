-- Adwisp fork: demo-mockup panels rendered through uosc's menu system.
-- Panels: main menu, playback settings,
-- video settings, main settings, seek preview info, and notifications.

local mp = require('mp')
local utils = require('mp.utils')

local function open(data)
	mp.commandv('script-message-to', 'uosc', 'open-menu', utils.format_json(data))
end

local function callback()
	return {mp.get_script_name(), 'adwisp-panel-action'}
end

local function num(value, fallback)
	local n = tonumber(value)
	return n and n or fallback
end

--[[ TOP / CONTEXT MENU ]]
local function show_main_menu()
	local current_path = mp.get_property_native('path')
	local has_media = type(current_path) == 'string' and current_path ~= ''
	local media_selectable = has_media
	open({
		type = 'adwisp-main',
		title = 'Menu',
		footnote = has_media and 'Enter select  ·  Esc close' or 'No media loaded · Open a file or Media Library to begin',
		callback = callback(),
		items = {
			{
				title = 'File', icon = 'folder',
				items = {
					{title = 'Open file', icon = 'file_open', value = 'open-file'},
					{title = 'Open recent', icon = 'history', value = 'recent'},
					{title = 'Media library', icon = 'video_library', value = 'library'},
					{separator = true, selectable = false, value = 'ignore'},
					{title = 'Properties', icon = 'info', value = 'properties', selectable = media_selectable},
					{title = 'Show info', icon = 'help', value = 'show-info', selectable = media_selectable},
				},
			},
			{
				title = 'Playback', icon = 'play_arrow',
				items = {
					{title = 'Play / Pause', hint = 'Space', icon = 'play_arrow', value = 'pause', selectable = media_selectable},
					{title = 'Stop', hint = 'S', icon = 'stop', value = 'stop', selectable = media_selectable},
					{title = 'Next', hint = 'N', icon = 'skip_next', value = 'next', selectable = media_selectable},
					{title = 'Previous', hint = 'B', icon = 'skip_previous', value = 'prev', selectable = media_selectable},
					{separator = true, selectable = false, value = 'ignore'},
					{title = 'Seek forward', hint = '→', icon = 'forward_10', value = 'seek-fwd', selectable = media_selectable},
					{title = 'Seek backward', hint = '←', icon = 'replay_10', value = 'seek-back', selectable = media_selectable},
					{title = 'Playback position', icon = 'schedule', value = 'seek-preview', selectable = media_selectable},
				},
			},
			{
				title = 'Audio', icon = 'graphic_eq',
				items = {
					{title = 'Audio tracks', icon = 'graphic_eq', value = 'audio-menu', selectable = media_selectable},
					{title = 'Audio devices', icon = 'speaker', value = 'audio-device-menu', selectable = media_selectable},
					{title = 'Mute', icon = 'volume_off', value = 'mute', selectable = media_selectable},
				},
			},
			{
				title = 'Subtitles', icon = 'subtitles',
				items = {
					{title = 'Subtitle tracks', icon = 'subtitles', value = 'subtitle-menu', selectable = media_selectable},
				},
			},
			{title = 'Video', icon = 'theaters', value = 'video-settings', selectable = media_selectable},
		},
	})
end

--[[ PLAYBACK SETTINGS ]]
local function show_playback_settings()
	local speed = num(mp.get_property_native('speed'), 1)
	local loop = mp.get_property_native('loop-file') or 'no'
	local hwdec = mp.get_property_native('hwdec') or 'auto'
	open({
		type = 'adwisp-playback-settings',
		title = 'Playback Settings',
		footnote = 'Adjust how your media plays',
		callback = callback(),
		items = {
			{title = 'Playback speed', hint = string.format('%.2fx', speed),
				icon = 'speed', value = 'speed'},
			{separator = true, selectable = false, value = 'ignore'},
			{title = 'A–B loop', hint = (tonumber(mp.get_property('ab-loop-a')) and tonumber(mp.get_property('ab-loop-b')))
				and (tonumber(mp.get_property('ab-loop-b')) > tonumber(mp.get_property('ab-loop-a')) and 'Active · click to clear' or 'Invalid range · click to clear')
				or tonumber(mp.get_property('ab-loop-a')) and 'A set · click to set B'
				or tonumber(mp.get_property('ab-loop-b')) and 'B set · click to set A' or 'Off · click to set A', icon = 'loop', value = 'ab-loop'},
			{title = 'Repeat current file', hint = loop == 'inf' and 'On' or loop == 'no' and 'Off' or ('Loop count: ' .. tostring(loop)), icon = 'repeat', value = 'repeat'},
			{title = 'Hardware decoding', hint = ({
				auto = 'Automatic', no = 'Disabled', ['auto-safe'] = 'Automatic (safe)',
				['auto-copy'] = 'Automatic (copy-back)',
			})[hwdec] or tostring(hwdec), icon = 'memory', value = 'hwdec'},
		},
	})
end


local function show_speed_menu()
	local presets = {0.5, 0.75, 1, 1.25, 1.5, 1.75, 2, 2.5, 3, 4}
	local current = num(mp.get_property_native('speed'), 1)
	local items, matched = {}, false
	for _, preset in ipairs(presets) do
		local active = math.abs(preset - current) < 0.001
		matched = matched or active
		items[#items + 1] = {
			title = string.format('%.2fx', preset),
			hint = active and 'Current' or nil,
			icon = active and 'check' or 'speed',
			value = 'speed-set:' .. tostring(preset),
		}
	end
	if not matched then
		table.insert(items, 1, {
			title = string.format('Custom speed · %.2fx', current),
			hint = 'Current · choose a preset to change',
			icon = 'tune', selectable = false, value = 'ignore',
		})
	end
	open({
		type = 'adwisp-speed', title = 'Playback speed',
		footnote = 'Choose a playback speed',
		callback = callback(), items = items,
	})
end

--[[ VIDEO SETTINGS ]]
local function show_custom_video_value_menu(kind)
	local aspect = kind == 'aspect'
	open({
		type = aspect and 'adwisp-custom-aspect' or 'adwisp-custom-scaler',
		title = aspect and 'Set custom aspect ratio' or 'Set custom scaler',
		footnote = aspect and 'Enter a ratio such as 1.85:1, then press Enter'
			or 'Enter an mpv scaler name or filter expression, then press Enter',
		search_style = 'palette',
		search_debounce = 'submit',
		on_search = callback(),
		items = {
			{title = aspect and 'Example: 16:9 or 1.85:1' or 'Example: lanczos or ewa_lanczossharp', selectable = false, value = 'ignore'},
		},
	})
end

local function show_video_settings()
	local items = {}
	local function setting(title, prop, icon)
		local current = mp.get_property_native(prop)
		local hint = tostring(current or 'default')
		if prop == 'deinterlace' then
			hint = current == true and 'On' or 'Off'
		elseif prop == 'video-unscaled' then
			hint = ({
				yes = 'Original size',
				no = 'Fit (no crop)',
				['downscale-big'] = 'Downscale large only',
			})[current] or hint
		end
		items[#items + 1] = {title = title, hint = hint,
			icon = icon or 'tune', value = 'video:' .. prop}
	end
	local function adjustment(title, prop, icon, step)
		local current = num(mp.get_property_native(prop), 0)
		local hint = 'Current: ' .. tostring(current)
		items[#items + 1] = {
			title = title .. ' +', hint = hint, icon = icon,
			value = 'video-adjust:' .. prop .. ':' .. tostring(step),
		}
		items[#items + 1] = {
			title = title .. ' −', hint = hint, icon = icon,
			value = 'video-adjust:' .. prop .. ':' .. tostring(-step),
		}
		items[#items + 1] = {
			title = 'Reset ' .. title:lower(), icon = 'restart_alt',
			value = 'video-adjust:' .. prop .. ':reset',
		}
	end

	setting('Video size', 'video-unscaled', 'fit_screen')
	setting('Aspect ratio', 'video-aspect-override', 'aspect_ratio')
	items[#items + 1] = {title = 'Set custom aspect ratio…', value = 'custom-aspect-ratio', icon = 'edit'}
	setting('Scaler filter', 'scale', 'transform')
	items[#items + 1] = {title = 'Set custom scaler…', value = 'custom-scaler', icon = 'edit'}
	setting('Deinterlace', 'deinterlace', 'deinterlace')
	items[#items + 1] = {separator = true, selectable = false, value = 'ignore'}
	adjustment('Video zoom', 'video-zoom', 'zoom_in', 0.25)
	adjustment('Brightness', 'brightness', 'brightness_7', 5)
	adjustment('Contrast', 'contrast', 'contrast', 5)
	adjustment('Saturation', 'saturation', 'palette', 5)

	open({
		type = 'adwisp-video-settings',
		title = 'Video Settings',
		footnote = 'Use + / − for direct adjustments; reset each value independently',
		callback = callback(),
		items = items,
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
			{title = 'Adwisp preferences', icon = 'settings', value = 'preferences'},
			{title = 'Playback', icon = 'play_arrow', value = 'playback-settings'},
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
		title = 'Playback position',
		footnote = fmt(pos) .. ' / ' .. fmt(duration),
		callback = callback(),
		items = {
			{title = 'Current position', hint = fmt(pos), icon = 'schedule', selectable = false, value = 'ignore'},
			{title = 'Duration', hint = fmt(duration), icon = 'timer', selectable = false, value = 'ignore'},
		},
	})
end

--[[ NOTIFICATION TOAST ]]
local notification_timer
local function notify(text)
	if notification_timer then notification_timer:kill() end
	mp.commandv('script-message-to', 'uosc', 'set', 'adwisp_notification', tostring(text))
	mp.commandv('script-message-to', 'uosc', 'flash-elements', 'top_bar')
	notification_timer = mp.add_timeout(2.5, function()
		notification_timer = nil
		mp.commandv('script-message-to', 'uosc', 'set', 'adwisp_notification', '')
	end)
end

local function check_set(result, property)
	if not result then notify('mpv could not apply ' .. property) end
	return result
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
	if type(json) ~= 'string' then return end
	local parse_ok, event = pcall(utils.parse_json, json)
	if not parse_ok or type(event) ~= 'table' then
		msg.warn('Adwisp: ignored malformed panel action')
		return
	end
	if event.type == 'search' then
		local query = type(event.query) == 'string' and event.query:gsub('^%s+', ''):gsub('%s+$', '') or ''
		if event.menu_id == 'adwisp-custom-aspect' then
			local width, height = query:match('^(%d+%.?%d*)%s*:%s*(%d+%.?%d*)$')
			width, height = tonumber(width), tonumber(height)
			if width and height and width > 0 and height > 0 then
				check_set(mp.set_property('video-aspect-override', query), 'custom aspect ratio')
			else
				notify('enter a positive ratio such as 16:9')
			end
		elseif event.menu_id == 'adwisp-custom-scaler' then
			if query ~= '' and #query <= 120 and not query:find('[%c]') then
				check_set(mp.set_property('scale', query), 'custom scaler')
			else
				notify('enter a valid scaler name or filter expression')
			end
		end
		return
	end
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
	elseif value == 'mute' then
		mp.commandv('cycle', 'mute')
	elseif value == 'recent' then
		mp.commandv('script-message-to', 'adwisp_features', 'adwisp-recent')
	elseif value == 'library' then
		mp.commandv('script-message-to', 'adwisp_features', 'adwisp-library')
	elseif value == 'main-menu' then
		show_main_menu()
	elseif value == 'playback-settings' then
		show_playback_settings()
	elseif value == 'video-settings' then
		show_video_settings()
	elseif value == 'custom-aspect-ratio' then
		show_custom_video_value_menu('aspect')
	elseif value == 'custom-scaler' then
		show_custom_video_value_menu('scaler')
	elseif value == 'seek-preview' then
		show_seek_preview()
	elseif value == 'speed' then
		show_speed_menu()
	elseif value:match('^speed%-set:') then
		local selected = tonumber(value:match('^speed%-set:(.+)
		local a = tonumber(mp.get_property('ab-loop-a'))
		local b = tonumber(mp.get_property('ab-loop-b'))
		local position = num(mp.get_property_native('time-pos'), 0)
		if a and b then
			check_set(mp.set_property('ab-loop-a', 'no'), 'A-B loop')
			check_set(mp.set_property('ab-loop-b', 'no'), 'A-B loop')
		elseif a then
			if position <= a then
				notify('move playback past point A before setting point B')
			else
				check_set(mp.set_property_number('ab-loop-b', position), 'A-B loop end')
			end
		elseif b then
			if position >= b then
				notify('move playback before point B before setting point A')
			else
				check_set(mp.set_property_number('ab-loop-a', position), 'A-B loop start')
			end
		else
			check_set(mp.set_property_number('ab-loop-a', position), 'A-B loop start')
		end
		show_playback_settings()
	elseif value == 'repeat' then
		local loop = mp.get_property('loop-file') or 'no'
		check_set(mp.set_property('loop-file', loop == 'no' and 'inf' or 'no'), 'repeat mode')
		show_playback_settings()
	elseif value == 'hwdec' then
		local modes = {'auto', 'no', 'auto-safe', 'auto-copy'}
		local current = mp.get_property('hwdec') or 'auto'
		local next_index = 1
		for index, mode in ipairs(modes) do
			if mode == current then next_index = index % #modes + 1 break end
		end
		check_set(mp.set_property('hwdec', modes[next_index]), 'hardware decoding')
		show_playback_settings()
	elseif value == 'deinterlace' then
		check_set(mp.set_property_native('deinterlace', mp.get_property_native('deinterlace') ~= true), 'deinterlace')
		show_playback_settings()
	elseif value == 'remove-playlist' then
		local count = num(mp.get_property_native('playlist-count'), 0)
		if count > 0 then mp.commandv('playlist-remove', 'current') else notify('playlist is empty') end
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
		}, '\n')
		mp.commandv('show-text', details, 7000)
	elseif value == 'show-info' then
		mp.commandv('script-binding', 'stats/display-stats-toggle')
	elseif value == 'preferences' then
		mp.commandv('script-message-to', 'adwisp_features', 'adwisp-preferences')
	elseif value == 'open-file' then
		run_menu('open-file')
	elseif value == 'file-location' then
		mp.commandv('script-binding', 'uosc/show-in-directory')
	elseif value:match('^video%-adjust:') then
		local prop, amount = value:match('^video%-adjust:([^:]+):(.+)$')
		if prop and amount then
			if amount == 'reset' then
				check_set(mp.set_property_number(prop, 0), prop)
			else
				local step = tonumber(amount)
				local current = num(mp.get_property_native(prop), 0)
				local limit = prop == 'video-zoom' and 4 or 100
				if step then check_set(mp.set_property_number(prop, math.max(-limit, math.min(limit, current + step))), prop) end
			end
		end
		show_video_settings()
	elseif value:match('^video:') then
		local prop = value:sub(7)
		if prop == 'video-unscaled' then
			local choices = {'no', 'yes', 'downscale-big'}
			local current = mp.get_property(prop) or 'no'
			local next_index = 1
			for index, choice in ipairs(choices) do
				if choice == current then next_index = index % #choices + 1 break end
			end
			local selected = choices[next_index]
			if check_set(mp.set_property(prop, selected), prop) then
				mp.commandv('script-message-to', 'adwisp_features', 'adwisp-video-unscaled-preference', selected)
			end
		elseif prop == 'video-aspect-override' then
			local choices = {'no', '16:9', '4:3', '2.35:1'}
			local current = mp.get_property(prop) or 'no'
			local next_index = 1
			for index, choice in ipairs(choices) do
				if choice == current then next_index = index % #choices + 1 break end
			end
			check_set(mp.set_property(prop, choices[next_index]), prop)
		elseif prop == 'scale' then
			local choices = {'bilinear', 'bicubic', 'spline36', 'lanczos'}
			local current = mp.get_property(prop) or 'bilinear'
			local next_index = 1
			for index, choice in ipairs(choices) do
				if choice == current then next_index = index % #choices + 1 break end
			end
			check_set(mp.set_property(prop, choices[next_index]), prop)
		elseif prop == 'deinterlace' then
			check_set(mp.set_property_native(prop, mp.get_property_native(prop) ~= true), prop)
		end
		show_video_settings()
	elseif value:match('^uosc/') or value:match('^audio%-') or value:match('^subtitle%-') then
		run_menu(value)
	end
end)

mp.register_script_message('adwisp-main-menu', show_main_menu)
mp.register_script_message('adwisp-playback-settings', show_playback_settings)
mp.register_script_message('adwisp-video-settings', show_video_settings)
mp.register_script_message('adwisp-settings', show_settings)
mp.register_script_message('adwisp-seek-preview', show_seek_preview)
mp.register_script_message('adwisp-notify', function(text) notify(text or '') end)

mp.add_key_binding('CTRL+ALT+M', 'adwisp-main-menu', show_main_menu)
mp.add_key_binding('CTRL+ALT+F4', 'adwisp-settings', show_settings)
mp.add_key_binding('CTRL+ALT+F6', 'adwisp-playback-settings', show_playback_settings)
mp.add_key_binding('CTRL+ALT+F7', 'adwisp-video-settings', show_video_settings)

mp.register_event('file-loaded', function()
	local title = mp.get_property_native('media-title')
	if title then notify('Now playing: ' .. tostring(title)) end
end)
))
		if selected and selected >= 0.1 and selected <= 100 then
			check_set(mp.set_property_number('speed', selected), 'playback speed')
		end
		show_speed_menu()
	elseif value == 'ab-loop' then
		local a = tonumber(mp.get_property('ab-loop-a'))
		local b = tonumber(mp.get_property('ab-loop-b'))
		local position = num(mp.get_property_native('time-pos'), 0)
		if a and b then
			check_set(mp.set_property('ab-loop-a', 'no'), 'A-B loop')
			check_set(mp.set_property('ab-loop-b', 'no'), 'A-B loop')
		elseif a then
			if position <= a then
				notify('move playback past point A before setting point B')
			else
				check_set(mp.set_property_number('ab-loop-b', position), 'A-B loop end')
			end
		elseif b then
			if position >= b then
				notify('move playback before point B before setting point A')
			else
				check_set(mp.set_property_number('ab-loop-a', position), 'A-B loop start')
			end
		else
			check_set(mp.set_property_number('ab-loop-a', position), 'A-B loop start')
		end
		show_playback_settings()
	elseif value == 'repeat' then
		local loop = mp.get_property('loop-file') or 'no'
		check_set(mp.set_property('loop-file', loop == 'no' and 'inf' or 'no'), 'repeat mode')
		show_playback_settings()
	elseif value == 'hwdec' then
		local modes = {'auto', 'no', 'auto-safe', 'auto-copy'}
		local current = mp.get_property('hwdec') or 'auto'
		local next_index = 1
		for index, mode in ipairs(modes) do
			if mode == current then next_index = index % #modes + 1 break end
		end
		check_set(mp.set_property('hwdec', modes[next_index]), 'hardware decoding')
		show_playback_settings()
	elseif value == 'deinterlace' then
		check_set(mp.set_property_native('deinterlace', mp.get_property_native('deinterlace') ~= true), 'deinterlace')
		show_playback_settings()
	elseif value == 'remove-playlist' then
		local count = num(mp.get_property_native('playlist-count'), 0)
		if count > 0 then mp.commandv('playlist-remove', 'current') else notify('playlist is empty') end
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
		}, '\n')
		mp.commandv('show-text', details, 7000)
	elseif value == 'show-info' then
		mp.commandv('script-binding', 'stats/display-stats-toggle')
	elseif value == 'preferences' then
		mp.commandv('script-message-to', 'adwisp_features', 'adwisp-preferences')
	elseif value == 'open-file' then
		run_menu('open-file')
	elseif value == 'file-location' then
		mp.commandv('script-binding', 'uosc/show-in-directory')
	elseif value:match('^video%-adjust:') then
		local prop, amount = value:match('^video%-adjust:([^:]+):(.+)$')
		if prop and amount then
			if amount == 'reset' then
				check_set(mp.set_property_number(prop, 0), prop)
			else
				local step = tonumber(amount)
				local current = num(mp.get_property_native(prop), 0)
				local limit = prop == 'video-zoom' and 4 or 100
				if step then check_set(mp.set_property_number(prop, math.max(-limit, math.min(limit, current + step))), prop) end
			end
		end
		show_video_settings()
	elseif value:match('^video:') then
		local prop = value:sub(7)
		if prop == 'video-unscaled' then
			local choices = {'no', 'yes', 'downscale-big'}
			local current = mp.get_property(prop) or 'no'
			local next_index = 1
			for index, choice in ipairs(choices) do
				if choice == current then next_index = index % #choices + 1 break end
			end
			local selected = choices[next_index]
			if check_set(mp.set_property(prop, selected), prop) then
				mp.commandv('script-message-to', 'adwisp_features', 'adwisp-video-unscaled-preference', selected)
			end
		elseif prop == 'video-aspect-override' then
			local choices = {'no', '16:9', '4:3', '2.35:1'}
			local current = mp.get_property(prop) or 'no'
			local next_index = 1
			for index, choice in ipairs(choices) do
				if choice == current then next_index = index % #choices + 1 break end
			end
			check_set(mp.set_property(prop, choices[next_index]), prop)
		elseif prop == 'scale' then
			local choices = {'bilinear', 'bicubic', 'spline36', 'lanczos'}
			local current = mp.get_property(prop) or 'bilinear'
			local next_index = 1
			for index, choice in ipairs(choices) do
				if choice == current then next_index = index % #choices + 1 break end
			end
			check_set(mp.set_property(prop, choices[next_index]), prop)
		elseif prop == 'deinterlace' then
			check_set(mp.set_property_native(prop, mp.get_property_native(prop) ~= true), prop)
		end
		show_video_settings()
	elseif value:match('^uosc/') or value:match('^audio%-') or value:match('^subtitle%-') then
		run_menu(value)
	end
end)

mp.register_script_message('adwisp-main-menu', show_main_menu)
mp.register_script_message('adwisp-playback-settings', show_playback_settings)
mp.register_script_message('adwisp-video-settings', show_video_settings)
mp.register_script_message('adwisp-settings', show_settings)
mp.register_script_message('adwisp-seek-preview', show_seek_preview)
mp.register_script_message('adwisp-notify', function(text) notify(text or '') end)

mp.add_key_binding('CTRL+ALT+M', 'adwisp-main-menu', show_main_menu)
mp.add_key_binding('CTRL+ALT+F4', 'adwisp-settings', show_settings)
mp.add_key_binding('CTRL+ALT+F6', 'adwisp-playback-settings', show_playback_settings)
mp.add_key_binding('CTRL+ALT+F7', 'adwisp-video-settings', show_video_settings)

mp.register_event('file-loaded', function()
	local title = mp.get_property_native('media-title')
	if title then notify('Now playing: ' .. tostring(title)) end
end)
))
		if selected and selected >= 0.1 and selected <= 100 then
			check_set(mp.set_property_number('speed', selected), 'playback speed')
		end
		show_speed_menu()
	elseif value == 'ab-loop' then
		local a = tonumber(mp.get_property('ab-loop-a'))
		local b = tonumber(mp.get_property('ab-loop-b'))
		local position = num(mp.get_property_native('time-pos'), 0)
		if a and b then
			check_set(mp.set_property('ab-loop-a', 'no'), 'A-B loop')
			check_set(mp.set_property('ab-loop-b', 'no'), 'A-B loop')
		elseif a then
			if position <= a then
				notify('move playback past point A before setting point B')
			else
				check_set(mp.set_property_number('ab-loop-b', position), 'A-B loop end')
			end
		elseif b then
			if position >= b then
				notify('move playback before point B before setting point A')
			else
				check_set(mp.set_property_number('ab-loop-a', position), 'A-B loop start')
			end
		else
			check_set(mp.set_property_number('ab-loop-a', position), 'A-B loop start')
		end
		show_playback_settings()
	elseif value == 'repeat' then
		local loop = mp.get_property('loop-file') or 'no'
		check_set(mp.set_property('loop-file', loop == 'no' and 'inf' or 'no'), 'repeat mode')
		show_playback_settings()
	elseif value == 'hwdec' then
		local modes = {'auto', 'no', 'auto-safe', 'auto-copy'}
		local current = mp.get_property('hwdec') or 'auto'
		local next_index = 1
		for index, mode in ipairs(modes) do
			if mode == current then next_index = index % #modes + 1 break end
		end
		check_set(mp.set_property('hwdec', modes[next_index]), 'hardware decoding')
		show_playback_settings()
	elseif value == 'deinterlace' then
		check_set(mp.set_property_native('deinterlace', mp.get_property_native('deinterlace') ~= true), 'deinterlace')
		show_playback_settings()
	elseif value == 'remove-playlist' then
		local count = num(mp.get_property_native('playlist-count'), 0)
		if count > 0 then mp.commandv('playlist-remove', 'current') else notify('playlist is empty') end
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
		}, '\n')
		mp.commandv('show-text', details, 7000)
	elseif value == 'show-info' then
		mp.commandv('script-binding', 'stats/display-stats-toggle')
	elseif value == 'preferences' then
		mp.commandv('script-message-to', 'adwisp_features', 'adwisp-preferences')
	elseif value == 'open-file' then
		run_menu('open-file')
	elseif value == 'file-location' then
		mp.commandv('script-binding', 'uosc/show-in-directory')
	elseif value:match('^video%-adjust:') then
		local prop, amount = value:match('^video%-adjust:([^:]+):(.+)$')
		if prop and amount then
			if amount == 'reset' then
				check_set(mp.set_property_number(prop, 0), prop)
			else
				local step = tonumber(amount)
				local current = num(mp.get_property_native(prop), 0)
				local limit = prop == 'video-zoom' and 4 or 100
				if step then check_set(mp.set_property_number(prop, math.max(-limit, math.min(limit, current + step))), prop) end
			end
		end
		show_video_settings()
	elseif value:match('^video:') then
		local prop = value:sub(7)
		if prop == 'video-unscaled' then
			local choices = {'no', 'yes', 'downscale-big'}
			local current = mp.get_property(prop) or 'no'
			local next_index = 1
			for index, choice in ipairs(choices) do
				if choice == current then next_index = index % #choices + 1 break end
			end
			local selected = choices[next_index]
			if check_set(mp.set_property(prop, selected), prop) then
				mp.commandv('script-message-to', 'adwisp_features', 'adwisp-video-unscaled-preference', selected)
			end
		elseif prop == 'video-aspect-override' then
			local choices = {'no', '16:9', '4:3', '2.35:1'}
			local current = mp.get_property(prop) or 'no'
			local next_index = 1
			for index, choice in ipairs(choices) do
				if choice == current then next_index = index % #choices + 1 break end
			end
			check_set(mp.set_property(prop, choices[next_index]), prop)
		elseif prop == 'scale' then
			local choices = {'bilinear', 'bicubic', 'spline36', 'lanczos'}
			local current = mp.get_property(prop) or 'bilinear'
			local next_index = 1
			for index, choice in ipairs(choices) do
				if choice == current then next_index = index % #choices + 1 break end
			end
			check_set(mp.set_property(prop, choices[next_index]), prop)
		elseif prop == 'deinterlace' then
			check_set(mp.set_property_native(prop, mp.get_property_native(prop) ~= true), prop)
		end
		show_video_settings()
	elseif value:match('^uosc/') or value:match('^audio%-') or value:match('^subtitle%-') then
		run_menu(value)
	end
end)

mp.register_script_message('adwisp-main-menu', show_main_menu)
mp.register_script_message('adwisp-playback-settings', show_playback_settings)
mp.register_script_message('adwisp-video-settings', show_video_settings)
mp.register_script_message('adwisp-settings', show_settings)
mp.register_script_message('adwisp-seek-preview', show_seek_preview)
mp.register_script_message('adwisp-notify', function(text) notify(text or '') end)

mp.add_key_binding('CTRL+ALT+M', 'adwisp-main-menu', show_main_menu)
mp.add_key_binding('CTRL+ALT+F4', 'adwisp-settings', show_settings)
mp.add_key_binding('CTRL+ALT+F6', 'adwisp-playback-settings', show_playback_settings)
mp.add_key_binding('CTRL+ALT+F7', 'adwisp-video-settings', show_video_settings)

mp.register_event('file-loaded', function()
	local title = mp.get_property_native('media-title')
	if title then notify('Now playing: ' .. tostring(title)) end
end)
))
		if selected and selected >= 0.1 and selected <= 100 then
			check_set(mp.set_property_number('speed', selected), 'playback speed')
		end
		show_speed_menu()
	elseif value == 'ab-loop' then
		local a = tonumber(mp.get_property('ab-loop-a'))
		local b = tonumber(mp.get_property('ab-loop-b'))
		local position = num(mp.get_property_native('time-pos'), 0)
		if a and b then
			check_set(mp.set_property('ab-loop-a', 'no'), 'A-B loop')
			check_set(mp.set_property('ab-loop-b', 'no'), 'A-B loop')
		elseif a then
			if position <= a then
				notify('move playback past point A before setting point B')
			else
				check_set(mp.set_property_number('ab-loop-b', position), 'A-B loop end')
			end
		elseif b then
			if position >= b then
				notify('move playback before point B before setting point A')
			else
				check_set(mp.set_property_number('ab-loop-a', position), 'A-B loop start')
			end
		else
			check_set(mp.set_property_number('ab-loop-a', position), 'A-B loop start')
		end
		show_playback_settings()
	elseif value == 'repeat' then
		local loop = mp.get_property('loop-file') or 'no'
		check_set(mp.set_property('loop-file', loop == 'no' and 'inf' or 'no'), 'repeat mode')
		show_playback_settings()
	elseif value == 'hwdec' then
		local modes = {'auto', 'no', 'auto-safe', 'auto-copy'}
		local current = mp.get_property('hwdec') or 'auto'
		local next_index = 1
		for index, mode in ipairs(modes) do
			if mode == current then next_index = index % #modes + 1 break end
		end
		check_set(mp.set_property('hwdec', modes[next_index]), 'hardware decoding')
		show_playback_settings()
	elseif value == 'deinterlace' then
		check_set(mp.set_property_native('deinterlace', mp.get_property_native('deinterlace') ~= true), 'deinterlace')
		show_playback_settings()
	elseif value == 'remove-playlist' then
		local count = num(mp.get_property_native('playlist-count'), 0)
		if count > 0 then mp.commandv('playlist-remove', 'current') else notify('playlist is empty') end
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
		}, '\n')
		mp.commandv('show-text', details, 7000)
	elseif value == 'show-info' then
		mp.commandv('script-binding', 'stats/display-stats-toggle')
	elseif value == 'preferences' then
		mp.commandv('script-message-to', 'adwisp_features', 'adwisp-preferences')
	elseif value == 'open-file' then
		run_menu('open-file')
	elseif value == 'file-location' then
		mp.commandv('script-binding', 'uosc/show-in-directory')
	elseif value:match('^video%-adjust:') then
		local prop, amount = value:match('^video%-adjust:([^:]+):(.+)$')
		if prop and amount then
			if amount == 'reset' then
				check_set(mp.set_property_number(prop, 0), prop)
			else
				local step = tonumber(amount)
				local current = num(mp.get_property_native(prop), 0)
				local limit = prop == 'video-zoom' and 4 or 100
				if step then check_set(mp.set_property_number(prop, math.max(-limit, math.min(limit, current + step))), prop) end
			end
		end
		show_video_settings()
	elseif value:match('^video:') then
		local prop = value:sub(7)
		if prop == 'video-unscaled' then
			local choices = {'no', 'yes', 'downscale-big'}
			local current = mp.get_property(prop) or 'no'
			local next_index = 1
			for index, choice in ipairs(choices) do
				if choice == current then next_index = index % #choices + 1 break end
			end
			local selected = choices[next_index]
			if check_set(mp.set_property(prop, selected), prop) then
				mp.commandv('script-message-to', 'adwisp_features', 'adwisp-video-unscaled-preference', selected)
			end
		elseif prop == 'video-aspect-override' then
			local choices = {'no', '16:9', '4:3', '2.35:1'}
			local current = mp.get_property(prop) or 'no'
			local next_index = 1
			for index, choice in ipairs(choices) do
				if choice == current then next_index = index % #choices + 1 break end
			end
			check_set(mp.set_property(prop, choices[next_index]), prop)
		elseif prop == 'scale' then
			local choices = {'bilinear', 'bicubic', 'spline36', 'lanczos'}
			local current = mp.get_property(prop) or 'bilinear'
			local next_index = 1
			for index, choice in ipairs(choices) do
				if choice == current then next_index = index % #choices + 1 break end
			end
			check_set(mp.set_property(prop, choices[next_index]), prop)
		elseif prop == 'deinterlace' then
			check_set(mp.set_property_native(prop, mp.get_property_native(prop) ~= true), prop)
		end
		show_video_settings()
	elseif value:match('^uosc/') or value:match('^audio%-') or value:match('^subtitle%-') then
		run_menu(value)
	end
end)

mp.register_script_message('adwisp-main-menu', show_main_menu)
mp.register_script_message('adwisp-playback-settings', show_playback_settings)
mp.register_script_message('adwisp-video-settings', show_video_settings)
mp.register_script_message('adwisp-settings', show_settings)
mp.register_script_message('adwisp-seek-preview', show_seek_preview)
mp.register_script_message('adwisp-notify', function(text) notify(text or '') end)

mp.add_key_binding('CTRL+ALT+M', 'adwisp-main-menu', show_main_menu)
mp.add_key_binding('CTRL+ALT+F4', 'adwisp-settings', show_settings)
mp.add_key_binding('CTRL+ALT+F6', 'adwisp-playback-settings', show_playback_settings)
mp.add_key_binding('CTRL+ALT+F7', 'adwisp-video-settings', show_video_settings)

mp.register_event('file-loaded', function()
	local title = mp.get_property_native('media-title')
	if title then notify('Now playing: ' .. tostring(title)) end
end)
