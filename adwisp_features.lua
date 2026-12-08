-- Adwisp features ported into the uosc fork.
-- Uses uosc's `open-menu` script message for its UI so there is no second
-- overlay or competing input system.
--
-- Features: recent history with resume, local video library with roots and
-- favourites, a preferences menu, and still-image controls.

local mp = require('mp')
local utils = require('mp.utils')
local msg = require('mp.msg')

local function json_file(path, fallback)
	local file = io.open(path, 'rb')
	if not file then return fallback end
	local contents = file:read('*a')
	file:close()
	local data = utils.parse_json(contents)
	return type(data) == 'table' and data or fallback
end

local function save_json(path, data)
	local file, open_error = io.open(path, 'wb')
	if not file then
		msg.error('Adwisp: could not write ' .. path .. ': ' .. tostring(open_error))
		return false
	end
	local ok, result = pcall(function() return file:write(utils.format_json(data)) end)
	local close_ok, close_result, close_error = pcall(function() return file:close() end)
	if not ok or result == nil or not close_ok or close_result == nil then
		msg.error('Adwisp: failed to save ' .. path .. ': ' .. tostring(result or close_error))
		return false
	end
	return true
end

local function option_path(name, default)
	local value = mp.get_property('options/' .. name)
	if type(value) ~= 'string' or value == '' then value = default end
	local ok, expanded = pcall(function()
		return mp.command_native({'expand-path', value})
	end)
	return ok and type(expanded) == 'string' and expanded ~= '' and expanded or value
end

local config = {
	history_path = option_path('adwisp-recent-file', '~~/adwisp-recent.json'),
	library_path = option_path('adwisp-library-file', '~~/adwisp-library.json'),
	preferences_path = option_path('adwisp-preferences-file', '~~/adwisp-preferences.json'),
	history_limit = 30,
	history_enabled = true,
}
do
	local prefs = json_file(config.preferences_path, {})
	if type(prefs.history_enabled) == 'boolean' then
		config.history_enabled = prefs.history_enabled
	end
	if type(prefs.history_limit) == 'number' and prefs.history_limit > 0 then
		config.history_limit = math.min(500, math.max(1, math.floor(prefs.history_limit)))
	end
end

local function open_uosc_menu(data)
	mp.commandv('script-message-to', 'uosc', 'open-menu', utils.format_json(data))
end

local function notify(text)
	mp.commandv('show-text', 'Adwisp: ' .. text, 2500)
end

--[[ RECENT HISTORY ]]
local recent = json_file(config.history_path, { entries = {} })
if type(recent.entries) ~= 'table' then recent = { entries = {} } end

local function valid_nonnegative_number(value)
	local number = tonumber(value)
	return number and number == number and number >= 0 and number < math.huge and number or nil
end

do
	local valid_entries = {}
	for _, entry in ipairs(recent.entries) do
		if type(entry) == 'table' and type(entry.path) == 'string' and entry.path ~= '' then
			valid_entries[#valid_entries + 1] = {
				path = entry.path,
				title = type(entry.title) == 'string' and entry.title or entry.path,
				position = valid_nonnegative_number(entry.position) or 0,
				duration = valid_nonnegative_number(entry.duration) or 0,
			}
		end
	end
	recent.entries = valid_entries
end

local function remember_current()
	if not config.history_enabled then return end
	local path = mp.get_property_native('path')
	if type(path) ~= 'string' or path == '' then return end
	local pos = valid_nonnegative_number(mp.get_property_native('time-pos')) or 0
	local duration = valid_nonnegative_number(mp.get_property_native('duration')) or 0
	if duration > 0 and pos > duration * 0.98 then pos = 0 end
	local title = mp.get_property_native('media-title') or path:match('([^/\\]+)$') or path
	local entries = {}
	for _, entry in ipairs(recent.entries) do
		if type(entry) == 'table' and entry.path ~= path then
			entries[#entries + 1] = entry
		end
	end
	table.insert(entries, 1, {
		path = path, title = tostring(title), position = pos, duration = duration,
	})
	while #entries > config.history_limit do entries[#entries] = nil end
	recent.entries = entries
	save_json(config.history_path, recent)
end

local function show_recent_menu()
	local items = {}
	for index, entry in ipairs(recent.entries) do
		if type(entry) == 'table' and type(entry.path) == 'string' and entry.path ~= '' then
			local position = valid_nonnegative_number(entry.position) or 0
			local hint = position > 1 and string.format('%ds', math.floor(position)) or ''
			items[#items + 1] = {
				title = type(entry.title) == 'string' and entry.title or entry.path,
				hint = hint,
				value = 'resume:' .. index,
				icon = 'history',
			}
		end
	end
	if #items == 0 then
		items[1] = { title = 'No recent files', value = 'noop', icon = 'info' }
	end
	open_uosc_menu({
		type = 'adwisp-recent',
		title = 'Continue watching',
		items = items,
		callback = {'script-message-to', mp.get_script_name(), 'adwisp-feature-action'},
	})
end

--[[ VIDEO LIBRARY ]]
local library = json_file(config.library_path, { roots = {}, favorites = {} })
if type(library.roots) ~= 'table' then library.roots = {} end
if type(library.favorites) ~= 'table' then library.favorites = {} end

local function entry_kind(path)
	local info = utils.file_info(path)
	return info and info.is_dir and 'dir' or 'file'
end

local media_extensions = {
	mp4 = true, mkv = true, webm = true, mov = true, m4v = true,
	avi = true, mpg = true, mpeg = true, m2v = true, ts = true,
	wmv = true, flv = true, ogv = true, ['3gp'] = true, mts = true,
	m2ts = true, mp3 = true, m4a = true, aac = true, flac = true,
	ogg = true, opus = true, wav = true, wma = true, ape = true,
}

local function is_media_file(name)
	local extension = name:match('%.([^%.]+)$')
	return extension ~= nil and media_extensions[extension:lower()] == true
end

local function contains(list, value)
	for _, item in ipairs(list) do if item == value then return true end end
	return false
end

local function add_unique(list, value)
	if type(value) ~= 'string' or value == '' or contains(list, value) then return false end
	list[#list + 1] = value
	return true
end

local function remove_value(list, value)
	for index = #list, 1, -1 do
		if list[index] == value then table.remove(list, index) end
	end
end

local function current_file_directory()
	local path = mp.get_property_native('path')
	if type(path) ~= 'string' or path == '' or path:match('^%a[%w+.-]*://') then return nil end
	local directory = path:match('^(.*)[/\\\\][^/\\\\]+$')
	if directory == '' and path:sub(1, 1) == '/' then return '/' end
	if directory and directory:match('^%a:$') then directory = directory .. '\\' end
	if not directory then return nil end
	local info = utils.file_info(directory)
	return info and info.is_dir and directory or nil
end

local function show_library_menu(path)
	path = path or ''
	local entries = {}
	if path == '' then
		for _, favorite in ipairs(library.favorites) do
			if type(favorite) == 'string' then
				local kind = entry_kind(favorite)
				entries[#entries + 1] = {
					title = favorite:match('([^/\\\\]+)$') or favorite,
					hint = 'favorite',
					value = kind == 'dir' and ('browse:' .. favorite) or ('play:' .. favorite),
					icon = 'star',
				}
			end
		end
		for _, root in ipairs(library.roots) do
			if type(root) == 'string' then
				entries[#entries + 1] = {
					title = root:match('([^/\\\\]+)$') or root,
					hint = 'root', value = 'browse:' .. root, icon = 'folder',
				}
			end
		end
		entries[#entries + 1] = { title = 'Add current folder as library root', value = 'add-current-root', icon = 'create_new_folder' }
		entries[#entries + 1] = { title = 'Add current file to favorites', value = 'favorite-current', icon = 'star' }
		for _, root in ipairs(library.roots) do
			if type(root) == 'string' then
				entries[#entries + 1] = { title = 'Remove root: ' .. (root:match('([^/\\\\]+)$') or root), value = 'remove-root:' .. root, icon = 'delete' }
			end
		end
		for _, favorite in ipairs(library.favorites) do
			if type(favorite) == 'string' then
				entries[#entries + 1] = { title = 'Remove favorite: ' .. (favorite:match('([^/\\\\]+)$') or favorite), value = 'remove-favorite:' .. favorite, icon = 'star_outline' }
			end
		end
		if #library.roots == 0 and #library.favorites == 0 then
			entries[#entries + 1] = { title = 'No roots or favorites configured yet', value = 'noop', icon = 'info' }
		end
	else
		entries[#entries + 1] = { title = '..', hint = 'Parent folder', value = 'browse:' .. utils.join_path(path, '..'), icon = 'arrow_upward' }
		entries[#entries + 1] = {
			title = contains(library.favorites, path) and 'Remove folder from favorites' or 'Add folder to favorites',
			value = 'favorite-toggle:' .. path, icon = 'star',
		}
		local ok, listing, read_error = pcall(utils.readdir, path)
		if ok and type(listing) == 'table' then
			table.sort(listing, function(a, b)
				local a_dir = entry_kind(utils.join_path(path, a)) == 'dir'
				local b_dir = entry_kind(utils.join_path(path, b)) == 'dir'
				if a_dir ~= b_dir then return a_dir end
				return a:lower() < b:lower()
			end)
			for _, name in ipairs(listing) do
				if type(name) == 'string' and not name:match('^%.') then
					local full = utils.join_path(path, name)
					if entry_kind(full) == 'dir' then
						entries[#entries + 1] = { title = name, value = 'browse:' .. full, icon = 'folder' }
					elseif is_media_file(name) then
						entries[#entries + 1] = { title = name, value = 'play:' .. full, icon = 'movie' }
					end
				end
			end
		else
			msg.warn('Adwisp: could not read library directory ' .. path .. ': ' .. tostring(read_error or listing))
			entries[#entries + 1] = { title = 'Unable to read folder', value = 'noop', icon = 'warning' }
		end
		if #entries == 2 then entries[#entries + 1] = { title = 'No supported media or folders', value = 'noop', icon = 'info' } end
	end
	open_uosc_menu({
		type = 'adwisp-library', title = path ~= '' and path or 'Video library',
		items = entries,
		callback = {'script-message-to', mp.get_script_name(), 'adwisp-feature-action'},
	})
end

--[[ PREFERENCES ]]
local function show_preferences_menu()
	open_uosc_menu({
		type = 'adwisp-preferences',
		title = 'Adwisp preferences',
		items = {
			{
				title = 'Recent history',
				hint = config.history_enabled and 'enabled' or 'disabled',
				value = 'toggle-history', icon = 'history', active = config.history_enabled,
			},
			{
				title = 'History limit',
				hint = tostring(config.history_limit),
				value = 'cycle-limit', icon = 'format_list_numbered',
			},
			{ title = 'Open video library', value = 'library', icon = 'folder' },
			{ title = 'Continue watching', value = 'recent', icon = 'play_arrow' },
			{ title = 'Fit image to window', value = 'image-fit', icon = 'fit_screen' },
			{ title = 'Reset image zoom', value = 'image-reset', icon = 'restart_alt' },
		},
		callback = {'script-message-to', mp.get_script_name(), 'adwisp-feature-action'},
	})
end

--[[ IMAGE CONTROLS ]]
local function change_zoom(delta)
	local current = tonumber((mp.get_property_native('video-zoom'))) or 0
	mp.set_property('video-zoom', math.max(-4, math.min(4, current + delta)))
end

local function fit_image()
	mp.set_property('video-zoom', 0)
	mp.set_property_number('video-pan-x', 0)
	mp.set_property_number('video-pan-y', 0)
end

--[[ ACTION HANDLER ]]
mp.register_script_message('adwisp-feature-action', function(json)
	local event = utils.parse_json(json)
	if type(event) ~= 'table' then return end
	local value = tostring(event.value or '')
	if event.type == 'adwisp-recent' and value:match('^resume:') then
		local index = tonumber(value:match('resume:(%d+)'))
		local entry = index and recent.entries[index]
		if entry and type(entry.path) == 'string' and entry.path ~= '' then
			local options = {}
			local position = valid_nonnegative_number(entry.position)
			if position and position > 0 then
				options.start = tostring(position)
			end
			mp.commandv('loadfile', entry.path, 'replace', utils.format_json(options))
		end
		return
	end
	if value == 'add-current-root' then
		local directory = current_file_directory()
		if directory and add_unique(library.roots, directory) then
			save_json(config.library_path, library)
			notify('added library root')
		elseif not directory then
			notify('open a local file before adding its folder')
		else
			notify('library root already exists')
		end
		show_library_menu()
	elseif value == 'favorite-current' then
		local current = mp.get_property_native('path')
		if type(current) == 'string' and current ~= '' then
			if add_unique(library.favorites, current) then
				save_json(config.library_path, library)
				notify('added favorite')
			else
				notify('already in favorites')
			end
		else
			notify('no current file to favorite')
		end
		show_library_menu()
	elseif value:match('^favorite%-toggle:') then
		local favorite = value:sub(17)
		if contains(library.favorites, favorite) then
			remove_value(library.favorites, favorite)
			notify('removed favorite')
		else
			add_unique(library.favorites, favorite)
			notify('added favorite')
		end
		save_json(config.library_path, library)
		show_library_menu(path)
	elseif value:match('^remove%-root:') then
		remove_value(library.roots, value:sub(13))
		save_json(config.library_path, library)
		notify('removed library root')
		show_library_menu()
	elseif value:match('^remove%-favorite:') then
		remove_value(library.favorites, value:sub(17))
		save_json(config.library_path, library)
		notify('removed favorite')
		show_library_menu()
	elseif value:match('^browse:') then
		show_library_menu(value:sub(8))
	elseif value:match('^play:') then
		mp.commandv('loadfile', value:sub(6), 'replace')
	elseif value == 'toggle-history' then
		config.history_enabled = not config.history_enabled
		save_json(config.preferences_path, {
			history_enabled = config.history_enabled,
			history_limit = config.history_limit,
		})
		show_preferences_menu()
	elseif value == 'cycle-limit' then
		local limits = { 10, 20, 30, 50, 100 }
		for index, limit in ipairs(limits) do
			if limit == config.history_limit then
				config.history_limit = limits[index % #limits + 1]
				while #recent.entries > config.history_limit do recent.entries[#recent.entries] = nil end
				save_json(config.history_path, recent)
				break
			end
		end
		save_json(config.preferences_path, {
			history_enabled = config.history_enabled,
			history_limit = config.history_limit,
		})
		show_preferences_menu()
	elseif value == 'library' then
		show_library_menu()
	elseif value == 'recent' then
		show_recent_menu()
	elseif value == 'image-fit' then
		fit_image()
	elseif value == 'image-reset' then
		fit_image()
	elseif value == 'noop' then
		-- informational row
	end
end)

mp.register_script_message('adwisp-library-root-add', function(path)
	if type(path) ~= 'string' or path == '' or path:match('^%a[%w+.-]*://') then return end
	local info = utils.file_info(path)
	if not info or not info.is_dir then
		notify('library root must be an existing directory')
		return
	end
	if add_unique(library.roots, path) then
		save_json(config.library_path, library)
		notify('added library root')
	end
end)

mp.register_script_message('adwisp-library-root-remove', function(path)
	for index, root in ipairs(library.roots) do
		if root == path then table.remove(library.roots, index) end
	end
	save_json(config.library_path, library)
end)

mp.register_script_message('adwisp-recent', show_recent_menu)
mp.register_script_message('adwisp-library', function() show_library_menu() end)
mp.register_script_message('adwisp-preferences', show_preferences_menu)

mp.add_key_binding('CTRL+ALT+F3', 'adwisp-recent-menu', show_recent_menu)
mp.add_key_binding('CTRL+ALT+F2', 'adwisp-library-menu', function() show_library_menu() end)
mp.add_key_binding('CTRL+ALT+F5', 'adwisp-preferences-menu', show_preferences_menu)
mp.add_key_binding('CTRL+ALT+HOME', 'adwisp-image-fit', fit_image)
mp.add_key_binding('CTRL+ALT+KP_ADD', 'adwisp-image-zoom-in', function() change_zoom(0.25) end)
mp.add_key_binding('CTRL+ALT+KP_SUBTRACT', 'adwisp-image-zoom-out', function() change_zoom(-0.25) end)

mp.register_event('file-loaded', function()
	if config.history_enabled then remember_current() end
end)
mp.register_event('end-file', function() remember_current() end)
mp.register_event('shutdown', function() remember_current() end)
mp.add_periodic_timer(15, function()
	if config.history_enabled then remember_current() end
end)

msg.info('Adwisp features loaded (library, history, preferences, image controls).')
) then directory = directory .. '\\' end
	if not directory then return nil end
	local info = utils.file_info(directory)
	return info and info.is_dir and directory or nil
end

local function show_library_menu(path)
	path = path or ''
	local entries = {}
	if path == '' then
		for _, favorite in ipairs(library.favorites) do
			if type(favorite) == 'string' then
				local kind = entry_kind(favorite)
				entries[#entries + 1] = {
					title = favorite:match('([^/\\\\]+)$') or favorite,
					hint = 'favorite',
					value = kind == 'dir' and ('browse:' .. favorite) or ('play:' .. favorite),
					icon = 'star',
				}
			end
		end
		for _, root in ipairs(library.roots) do
			if type(root) == 'string' then
				entries[#entries + 1] = {
					title = root:match('([^/\\\\]+)$') or root,
					hint = 'root', value = 'browse:' .. root, icon = 'folder',
				}
			end
		end
		entries[#entries + 1] = { title = 'Add current folder as library root', value = 'add-current-root', icon = 'create_new_folder' }
		entries[#entries + 1] = { title = 'Add current file to favorites', value = 'favorite-current', icon = 'star' }
		for _, root in ipairs(library.roots) do
			if type(root) == 'string' then
				entries[#entries + 1] = { title = 'Remove root: ' .. (root:match('([^/\\\\]+)$') or root), value = 'remove-root:' .. root, icon = 'delete' }
			end
		end
		for _, favorite in ipairs(library.favorites) do
			if type(favorite) == 'string' then
				entries[#entries + 1] = { title = 'Remove favorite: ' .. (favorite:match('([^/\\\\]+)$') or favorite), value = 'remove-favorite:' .. favorite, icon = 'star_outline' }
			end
		end
		if #library.roots == 0 and #library.favorites == 0 then
			entries[#entries + 1] = { title = 'No roots or favorites configured yet', value = 'noop', icon = 'info' }
		end
	else
		entries[#entries + 1] = { title = '..', hint = 'Parent folder', value = 'browse:' .. utils.join_path(path, '..'), icon = 'arrow_upward' }
		entries[#entries + 1] = {
			title = contains(library.favorites, path) and 'Remove folder from favorites' or 'Add folder to favorites',
			value = 'favorite-toggle:' .. path, icon = 'star',
		}
		local ok, listing = pcall(utils.readdir, path)
		if ok and type(listing) == 'table' then
			table.sort(listing, function(a, b)
				local a_dir = entry_kind(utils.join_path(path, a)) == 'dir'
				local b_dir = entry_kind(utils.join_path(path, b)) == 'dir'
				if a_dir ~= b_dir then return a_dir end
				return a:lower() < b:lower()
			end)
			for _, name in ipairs(listing) do
				if type(name) == 'string' and not name:match('^%.') then
					local full = utils.join_path(path, name)
					if entry_kind(full) == 'dir' then
						entries[#entries + 1] = { title = name, value = 'browse:' .. full, icon = 'folder' }
					elseif is_media_file(name) then
						entries[#entries + 1] = { title = name, value = 'play:' .. full, icon = 'movie' }
					end
				end
			end
		elseif not ok then
			msg.warn('Adwisp: could not read library directory ' .. path .. ': ' .. tostring(listing))
		end
		if #entries == 2 then entries[#entries + 1] = { title = 'No supported media or folders', value = 'noop', icon = 'info' } end
	end
	open_uosc_menu({
		type = 'adwisp-library', title = path ~= '' and path or 'Video library',
		items = entries,
		callback = {'script-message-to', mp.get_script_name(), 'adwisp-feature-action'},
	})
end

--[[ PREFERENCES ]]
local function show_preferences_menu()
	open_uosc_menu({
		type = 'adwisp-preferences',
		title = 'Adwisp preferences',
		items = {
			{
				title = 'Recent history',
				hint = config.history_enabled and 'enabled' or 'disabled',
				value = 'toggle-history', icon = 'history', active = config.history_enabled,
			},
			{
				title = 'History limit',
				hint = tostring(config.history_limit),
				value = 'cycle-limit', icon = 'format_list_numbered',
			},
			{ title = 'Open video library', value = 'library', icon = 'folder' },
			{ title = 'Continue watching', value = 'recent', icon = 'play_arrow' },
			{ title = 'Fit image to window', value = 'image-fit', icon = 'fit_screen' },
			{ title = 'Reset image zoom', value = 'image-reset', icon = 'restart_alt' },
		},
		callback = {'script-message-to', mp.get_script_name(), 'adwisp-feature-action'},
	})
end

--[[ IMAGE CONTROLS ]]
local function change_zoom(delta)
	local current = tonumber((mp.get_property_native('video-zoom'))) or 0
	mp.set_property('video-zoom', math.max(-4, math.min(4, current + delta)))
end

local function fit_image()
	mp.set_property('video-zoom', 0)
	mp.set_property_number('video-pan-x', 0)
	mp.set_property_number('video-pan-y', 0)
end

--[[ ACTION HANDLER ]]
mp.register_script_message('adwisp-feature-action', function(json)
	local event = utils.parse_json(json)
	if type(event) ~= 'table' then return end
	local value = tostring(event.value or '')
	if event.type == 'adwisp-recent' and value:match('^resume:') then
		local index = tonumber(value:match('resume:(%d+)'))
		local entry = index and recent.entries[index]
		if entry and type(entry.path) == 'string' and entry.path ~= '' then
			local options = {}
			local position = valid_nonnegative_number(entry.position)
			if position and position > 0 then
				options.start = tostring(position)
			end
			mp.commandv('loadfile', entry.path, 'replace', utils.format_json(options))
		end
		return
	end
	if value == 'add-current-root' then
		local directory = current_file_directory()
		if directory and add_unique(library.roots, directory) then
			save_json(config.library_path, library)
			notify('added library root')
		elseif not directory then
			notify('open a local file before adding its folder')
		else
			notify('library root already exists')
		end
		show_library_menu()
	elseif value == 'favorite-current' then
		local current = mp.get_property_native('path')
		if type(current) == 'string' and current ~= '' then
			if add_unique(library.favorites, current) then
				save_json(config.library_path, library)
				notify('added favorite')
			else
				notify('already in favorites')
			end
		else
			notify('no current file to favorite')
		end
		show_library_menu()
	elseif value:match('^favorite%-toggle:') then
		local favorite = value:sub(17)
		if contains(library.favorites, favorite) then
			remove_value(library.favorites, favorite)
			notify('removed favorite')
		else
			add_unique(library.favorites, favorite)
			notify('added favorite')
		end
		save_json(config.library_path, library)
		show_library_menu(path)
	elseif value:match('^remove%-root:') then
		remove_value(library.roots, value:sub(13))
		save_json(config.library_path, library)
		notify('removed library root')
		show_library_menu()
	elseif value:match('^remove%-favorite:') then
		remove_value(library.favorites, value:sub(17))
		save_json(config.library_path, library)
		notify('removed favorite')
		show_library_menu()
	elseif value:match('^browse:') then
		show_library_menu(value:sub(8))
	elseif value:match('^play:') then
		mp.commandv('loadfile', value:sub(6), 'replace')
	elseif value == 'toggle-history' then
		config.history_enabled = not config.history_enabled
		save_json(config.preferences_path, {
			history_enabled = config.history_enabled,
			history_limit = config.history_limit,
		})
		show_preferences_menu()
	elseif value == 'cycle-limit' then
		local limits = { 10, 20, 30, 50, 100 }
		for index, limit in ipairs(limits) do
			if limit == config.history_limit then
				config.history_limit = limits[index % #limits + 1]
				while #recent.entries > config.history_limit do recent.entries[#recent.entries] = nil end
				save_json(config.history_path, recent)
				break
			end
		end
		save_json(config.preferences_path, {
			history_enabled = config.history_enabled,
			history_limit = config.history_limit,
		})
		show_preferences_menu()
	elseif value == 'library' then
		show_library_menu()
	elseif value == 'recent' then
		show_recent_menu()
	elseif value == 'image-fit' then
		fit_image()
	elseif value == 'image-reset' then
		fit_image()
	elseif value == 'noop' then
		-- informational row
	end
end)

mp.register_script_message('adwisp-library-root-add', function(path)
	if type(path) ~= 'string' or path == '' then return end
	for _, root in ipairs(library.roots) do
		if root == path then return end
	end
	library.roots[#library.roots + 1] = path
	save_json(config.library_path, library)
	notify('added library root')
end)

mp.register_script_message('adwisp-library-root-remove', function(path)
	for index, root in ipairs(library.roots) do
		if root == path then table.remove(library.roots, index) end
	end
	save_json(config.library_path, library)
end)

mp.register_script_message('adwisp-recent', show_recent_menu)
mp.register_script_message('adwisp-library', function() show_library_menu() end)
mp.register_script_message('adwisp-preferences', show_preferences_menu)

mp.add_key_binding('CTRL+ALT+F3', 'adwisp-recent-menu', show_recent_menu)
mp.add_key_binding('CTRL+ALT+F2', 'adwisp-library-menu', function() show_library_menu() end)
mp.add_key_binding('CTRL+ALT+F4', 'adwisp-preferences-menu', show_preferences_menu)
mp.add_key_binding('CTRL+ALT+HOME', 'adwisp-image-fit', fit_image)
mp.add_key_binding('CTRL+ALT+KP_ADD', 'adwisp-image-zoom-in', function() change_zoom(0.25) end)
mp.add_key_binding('CTRL+ALT+KP_SUBTRACT', 'adwisp-image-zoom-out', function() change_zoom(-0.25) end)

mp.register_event('file-loaded', function()
	if config.history_enabled then remember_current() end
end)
mp.register_event('end-file', function() remember_current() end)
mp.register_event('shutdown', function() remember_current() end)
mp.add_periodic_timer(15, function()
	if config.history_enabled then remember_current() end
end)

msg.info('Adwisp features loaded (library, history, preferences, image controls).')
