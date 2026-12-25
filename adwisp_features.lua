-- Adwisp features ported into the uosc fork.
-- Uses uosc's `open-menu` script message for its UI so there is no second
-- overlay or competing input system.
--
-- Features: recent history with resume, local media library with roots and
-- favourites, a preferences menu, and still-image controls.

local mp = require('mp')
local utils = require('mp.utils')
local msg = require('mp.msg')

local function read_json_file(path)
	local file, open_error = io.open(path, 'rb')
	if not file then return nil, open_error end
	local contents, read_error = file:read('*a')
	local close_ok, close_result, close_error = pcall(function() return file:close() end)
	if type(contents) ~= 'string' or not close_ok or close_result == nil then
		return nil, read_error or close_error or 'read/close failed'
	end
	local parse_ok, data = pcall(utils.parse_json, contents)
	if not parse_ok or type(data) ~= 'table' then return nil, 'invalid JSON' end
	return data
end

local function json_file(path, fallback)
	local data, read_error = read_json_file(path)
	if data then return data end

	-- A previous interrupted replacement may have left the last valid copy
	-- beside the primary file. Prefer that copy over silently defaulting.
	local backup, backup_error = read_json_file(path .. '.bak')
	if backup then
		msg.warn('Adwisp: recovering ' .. path .. ' from its backup')
		return backup
	end

	if read_error and utils.file_info(path) then
		msg.warn('Adwisp: could not read ' .. path .. ': ' .. tostring(read_error))
	elseif backup_error and utils.file_info(path .. '.bak') then
		msg.warn('Adwisp: backup for ' .. path .. ' is also unreadable: ' .. tostring(backup_error))
	end
	return fallback
end

local function save_json(path, data)
	local ok_encode, contents = pcall(utils.format_json, data)
	if not ok_encode or type(contents) ~= 'string' or contents == '' then
		msg.error('Adwisp: could not encode JSON for ' .. path .. ': ' .. tostring(contents))
		return false
	end

	-- Keep the temporary file beside the destination so rename stays on the
	-- same filesystem and is atomic on platforms that support replacement.
	local suffix = tostring(math.floor(mp.get_time() * 1000)) .. '-' .. tostring(math.random(100000, 999999))
	local temp_path = path .. '.tmp-' .. suffix
	local file, open_error = io.open(temp_path, 'wb')
	if not file then
		msg.error('Adwisp: could not create temporary file for ' .. path .. ': ' .. tostring(open_error))
		return false
	end

	local write_ok, write_result = pcall(function()
		local result = file:write(contents)
		if result == nil then return nil end
		local flushed, flush_error = file:flush()
		if flushed == nil then error(flush_error or 'flush failed') end
		return result
	end)
	local close_ok, close_result, close_error = pcall(function() return file:close() end)
	if not write_ok or write_result == nil or not close_ok or close_result == nil then
		os.remove(temp_path)
		msg.error('Adwisp: failed writing ' .. path .. ': ' .. tostring(write_result or close_error))
		return false
	end

	local renamed, rename_error = os.rename(temp_path, path)
	if renamed then return true end

	-- Windows may not replace an existing destination. Move the old file to
	-- a recoverable backup first, then install the fully written temporary.
	local backup_path = path .. '.bak'
	local had_original = utils.file_info(path) ~= nil
	if had_original then
		os.remove(backup_path)
		local backed_up, backup_error = os.rename(path, backup_path)
		if not backed_up then
			os.remove(temp_path)
			msg.error('Adwisp: could not preserve previous ' .. path .. ': ' .. tostring(backup_error or rename_error))
			return false
		end
	end

	local installed, install_error = os.rename(temp_path, path)
	if installed then return true end
	if had_original then
		local restored, restore_error = os.rename(backup_path, path)
		if not restored then
			msg.error('Adwisp: install failed and backup restoration failed for ' .. path .. ': ' .. tostring(restore_error))
		end
	end
	os.remove(temp_path)
	msg.error('Adwisp: could not replace ' .. path .. ': ' .. tostring(install_error or rename_error))
	return false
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

-- A single file must not serve multiple stores: each save would otherwise
-- overwrite another store's schema. Fall back to the affected default path.
do
	local paths = {
		{key = 'history_path', default = option_path('adwisp-recent-file', '~~/adwisp-recent.json')},
		{key = 'library_path', default = option_path('adwisp-library-file', '~~/adwisp-library.json')},
		{key = 'preferences_path', default = option_path('adwisp-preferences-file', '~~/adwisp-preferences.json')},
	}
	local seen = {}
	local is_windows = package and package.config and package.config:sub(1, 1) == '\\'
	local function path_key(path)
		return is_windows and path:lower() or path
	end
	local function conflicts(path)
		return seen[path_key(path)] or seen[path_key(path .. '.bak')]
	end
	for _, item in ipairs(paths) do
		local key = path_key(config[item.key])
		if conflicts(config[item.key]) then
			msg.warn('Adwisp: ' .. item.key .. ' collides with another store or its backup; selecting a separate default path')
			local suffix = item.key:gsub('_path$', ''):gsub('_', '-')
			local fallback = item.default:gsub('%.json$', '-' .. suffix .. '.json')
			local index = 2
			while conflicts(fallback) do
				fallback = item.default:gsub('%.json$', '-' .. suffix .. '-' .. index .. '.json')
				index = index + 1
			end
			config[item.key] = fallback
			key = path_key(fallback)
		end
		seen[key] = item.key
		seen[path_key(config[item.key] .. '.bak')] = item.key .. ' backup'
	end
end
do
	local prefs = json_file(config.preferences_path, {})
	if type(prefs.history_enabled) == 'boolean' then
		config.history_enabled = prefs.history_enabled
	end
	if type(prefs.history_limit) == 'number' and prefs.history_limit > 0 then
		config.history_limit = math.min(500, math.max(1, math.floor(prefs.history_limit)))
	end
	if prefs.video_unscaled == 'yes' or prefs.video_unscaled == 'no' or prefs.video_unscaled == 'downscale-big' then
		config.video_unscaled = prefs.video_unscaled
	end
end

local function save_preferences()
	return save_json(config.preferences_path, {
		history_enabled = config.history_enabled,
		history_limit = config.history_limit,
		video_unscaled = config.video_unscaled,
	})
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

local function contains_sensitive_url_data(path)
	if type(path) ~= 'string' or not path:match('^%a[%w+.-]*://') then return false end
	local authority = path:match('^%a[%w+.-]*://([^/%?#]+)')
	if authority and authority:find('@', 1, true) then return true end
	local query = path:match('%?([^#]*)')
	local fragment = path:match('#(.*)$')
	local function has_sensitive_parameter(parameters)
		if not parameters then return false end
		for pair in parameters:gmatch('[^&]+') do
			local key = (pair:match('^([^=]+)') or pair):lower():gsub('%%[%da-f][%da-f]', '')
			if key:match('token') or key:match('secret') or key:match('password')
				or key:match('signature') or key:match('credential') or key:match('session')
				or key:match('authorization') or key == 'auth' or key == 'key'
				or key == 'api_key' or key == 'apikey' then
				return true
			end
		end
		return false
	end
	return has_sensitive_parameter(query) or has_sensitive_parameter(fragment)
end

do
	local valid_entries = {}
	for _, entry in ipairs(recent.entries) do
		if type(entry) == 'table' and type(entry.path) == 'string' and entry.path ~= ''
			and not contains_sensitive_url_data(entry.path) then
			local position = valid_nonnegative_number(entry.position) or 0
			local duration = valid_nonnegative_number(entry.duration) or 0
			if duration > 0 then position = math.min(position, duration) end
			valid_entries[#valid_entries + 1] = {
				path = entry.path,
				title = type(entry.title) == 'string' and entry.title or entry.path,
				position = position,
				duration = duration,
			}
		end
	end
	recent.entries = valid_entries
end

local function remember_current()
	if not config.history_enabled then return end
	local path = mp.get_property_native('path')
	if type(path) ~= 'string' or path == '' or contains_sensitive_url_data(path) then return end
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
		items[1] = { title = 'No recent files', selectable = false, value = 'ignore', icon = 'info' }
	end
	open_uosc_menu({
		type = 'adwisp-recent',
		title = 'Continue watching',
		items = items,
		callback = {mp.get_script_name(), 'adwisp-feature-action'},
	})
end

--[[ VIDEO LIBRARY ]]
local library = json_file(config.library_path, { roots = {}, favorites = {} })
if type(library.roots) ~= 'table' then library.roots = {} end
if type(library.favorites) ~= 'table' then library.favorites = {} end

local function is_remote_path(path)
	return type(path) ~= 'string' or path == '' or path:match('^%a[%w+.-]*://') ~= nil
end

local function entry_kind(path)
	if is_remote_path(path) then return 'missing' end
	local ok, info = pcall(utils.file_info, path)
	if not ok or type(info) ~= 'table' then return 'missing' end
	if info.is_dir then return 'dir' end
	if info.is_file then return 'file' end
	return 'missing'
end

local media_extensions = {
	mp4 = true, mkv = true, webm = true, mov = true, m4v = true,
	avi = true, mpg = true, mpeg = true, m2v = true, ts = true,
	wmv = true, flv = true, ogv = true, ogm = true, ['3gp'] = true,
	mts = true, m2ts = true, vob = true, asf = true, rm = true,
	rmvb = true, f4v = true, divx = true,
	mp3 = true, m4a = true, aac = true, flac = true, ogg = true,
	opus = true, wav = true, wma = true, ape = true, aiff = true,
	aif = true, alac = true, ac3 = true, dts = true, mka = true,
	mid = true, midi = true, amr = true, au = true, caf = true,
	wv = true, tta = true, mpc = true,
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
	local removed = false
	for index = #list, 1, -1 do
		if list[index] == value then
			table.remove(list, index)
			removed = true
		end
	end
	return removed
end

-- Roll back in-memory mutations when persistence fails so the menu never
-- reports a change that only exists until mpv exits.
local function mutate_library_list(key, mutate)
	local list = library[key]
	local backup = {}
	for index, item in ipairs(list) do backup[index] = item end
	if not mutate(list) then return nil end
	if save_json(config.library_path, library) then return true end
	library[key] = backup
	return false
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

local library_browse_path = ''
local library_browse_root = ''
local library_page = 1
local library_cache = {}
local library_page_size = 60

local library_cache_limit = 64

local function read_library_directory(path, force_refresh)
	local info_ok, info = pcall(utils.file_info, path)
	if not info_ok or type(info) ~= 'table' or not info.is_dir then
		return nil, nil, 'directory is unavailable'
	end
	local cached = library_cache[path]
	if force_refresh then
		library_cache[path] = nil
		cached = nil
	end
	if not force_refresh and cached and cached.mtime == info.mtime
		and mp.get_time() - cached.time < 5 then
		cached.time = mp.get_time()
		return cached.dirs, cached.files
	end

	local dirs_ok, dirs, dirs_error = pcall(utils.readdir, path, 'dirs')
	local files_ok, files, files_error = pcall(utils.readdir, path, 'files')
	if not dirs_ok or not files_ok or type(dirs) ~= 'table' or type(files) ~= 'table' then
		return nil, nil, dirs_error or files_error or dirs or files or 'directory read failed'
	end
	local function valid_names(names)
		local result = {}
		for _, name in ipairs(names) do
			if type(name) == 'string' and name ~= '' and name ~= '.' and name ~= '..'
				and not name:find('/', 1, true) and not name:find('\\', 1, true)
				and not name:find('%z') then
				result[#result + 1] = name
			end
		end
		table.sort(result, function(a, b) return a:lower() < b:lower() end)
		return result
	end
	dirs, files = valid_names(dirs), valid_names(files)
	if not cached then
		local count, oldest_path, oldest_time = 0, nil, math.huge
		for cache_path, item in pairs(library_cache) do
			count = count + 1
			if item.time < oldest_time then
				oldest_path, oldest_time = cache_path, item.time
			end
		end
		if count >= library_cache_limit and oldest_path then
			library_cache[oldest_path] = nil
		end
	end
	library_cache[path] = {mtime = info.mtime, time = mp.get_time(), dirs = dirs, files = files}
	return dirs, files
end

local function show_library_menu(path, page, force_refresh)
	path = path or ''
	if path == '' then library_browse_root = '' end
	library_browse_path = path
	library_page = math.max(1, tonumber(page) or 1)
	local entries = {}
	if path == '' then
		for _, favorite in ipairs(library.favorites) do
			if type(favorite) == 'string' then
				local kind = entry_kind(favorite)
				entries[#entries + 1] = {
					title = favorite:match('([^/\\\\]+)$') or favorite,
					hint = kind == 'missing' and 'unavailable' or 'favorite',
					value = kind == 'dir' and ('browse:' .. favorite)
						or kind == 'file' and ('play:' .. favorite) or 'ignore',
					selectable = kind ~= 'missing',
					icon = kind == 'dir' and 'folder' or 'star',
				}
			end
		end
		for _, root in ipairs(library.roots) do
			if type(root) == 'string' then
				local available = entry_kind(root) == 'dir'
				entries[#entries + 1] = {
					title = root:match('([^/\\\\]+)$') or root,
					hint = available and 'root' or 'unavailable',
					value = available and ('browse:' .. root) or 'ignore',
					selectable = available,
					icon = 'folder',
				}
			end
		end
		if #entries > 0 then entries[#entries + 1] = {separator = true, selectable = false, value = 'ignore'} end
		local management_entries = {
			{title = 'Add folder by path…', value = 'add-root-path', icon = 'create_new_folder'},
			{title = 'Add current folder as library root', value = 'add-current-root', icon = 'folder_plus'},
			{title = 'Add current file to favorites', value = 'favorite-current', icon = 'star'},
		}
		for _, root in ipairs(library.roots) do
			if type(root) == 'string' then
				management_entries[#management_entries + 1] = {
					title = 'Remove root: ' .. (root:match('([^/\\\\]+)$') or root),
					value = 'remove-root:' .. root, icon = 'delete',
				}
			end
		end
		for _, favorite in ipairs(library.favorites) do
			if type(favorite) == 'string' then
				management_entries[#management_entries + 1] = {
					title = 'Remove favorite: ' .. (favorite:match('([^/\\\\]+)$') or favorite),
					value = 'remove-favorite:' .. favorite, icon = 'star_outline',
				}
			end
		end
		entries[#entries + 1] = {
			title = 'Manage library',
			hint = tostring(#library.roots) .. ' roots · ' .. tostring(#library.favorites) .. ' favorites',
			icon = 'settings',
			items = management_entries,
		}
		if #library.roots == 0 and #library.favorites == 0 then
			entries[#entries + 1] = {title = 'Your library is empty', hint = 'Add a folder in Manage library', selectable = false, value = 'ignore', icon = 'info'}
		end
	else
		if path ~= library_browse_root then
			entries[#entries + 1] = {title = '..', hint = 'Parent folder', value = 'browse:' .. utils.join_path(path, '..'), icon = 'arrow_upward'}
		end
		entries[#entries + 1] = {
			title = contains(library.favorites, path) and 'Remove folder from favorites' or 'Add folder to favorites',
			value = 'favorite-toggle:' .. path, icon = 'star',
		}
		entries[#entries + 1] = {title = 'Refresh folder', value = 'library-refresh', icon = 'refresh'}
		local dirs, files, read_error = read_library_directory(path, force_refresh)
		if dirs and files then
			local candidates = {}
			for _, name in ipairs(dirs) do
				if type(name) == 'string' and not name:match('^%.') then
					local full = utils.join_path(path, name)
					candidates[#candidates + 1] = {title = name, value = 'browse:' .. full, icon = 'folder'}
				end
			end
			for _, name in ipairs(files) do
				if type(name) == 'string' and not name:match('^%.') and is_media_file(name) then
					local full = utils.join_path(path, name)
					candidates[#candidates + 1] = {title = name, value = 'play:' .. full, icon = 'movie'}
				end
			end
			local total_pages = math.max(1, math.ceil(#candidates / library_page_size))
			library_page = math.min(library_page, total_pages)
			local first = (library_page - 1) * library_page_size + 1
			local last = math.min(#candidates, first + library_page_size - 1)
			if total_pages > 1 then
				entries[#entries + 1] = {title = 'Page ' .. library_page .. ' of ' .. total_pages, selectable = false, value = 'ignore', icon = 'list'}
			end
			if library_page > 1 then entries[#entries + 1] = {title = 'Previous page', value = 'library-page:prev', icon = 'chevron_left'} end
			for index = first, last do entries[#entries + 1] = candidates[index] end
			if library_page < total_pages then entries[#entries + 1] = {title = 'Next page', value = 'library-page:next', icon = 'chevron_right'} end
			if #candidates == 0 then
				entries[#entries + 1] = {title = 'No supported media or folders', selectable = false, value = 'ignore', icon = 'info'}
			end
		else
			msg.warn('Adwisp: could not read library directory ' .. path .. ': ' .. tostring(read_error))
			entries[#entries + 1] = {title = 'Unable to read folder', selectable = false, value = 'ignore', icon = 'warning'}
		end
	end
	open_uosc_menu({
		type = 'adwisp-library', title = path ~= '' and path or 'Media library',
		search_style = path ~= '' and 'palette' or nil,
		search_debounce = path ~= '' and 'submit' or nil,
		items = entries,
		callback = {mp.get_script_name(), 'adwisp-feature-action'},
	})
end

local function show_add_root_menu()
	open_uosc_menu({
		type = 'adwisp-library-add-root',
		title = 'Add library folder',
		footnote = 'Type a path and press Ctrl+Enter, or paste a folder path.',
		search_style = 'palette',
		search_debounce = 'submit',
		on_search = 'callback',
		on_paste = 'callback',
		items = {
			{title = 'Enter an existing local folder path', selectable = false, value = 'ignore', icon = 'folder'},
		},
		callback = {mp.get_script_name(), 'adwisp-feature-action'},
	})
end

local function add_library_root(path)
	if type(path) ~= 'string' then return false end
	path = path:gsub('^%s+', ''):gsub('%s+$', '')
	if #path >= 2 then
		local first, last = path:sub(1, 1), path:sub(-1)
		if (first == '"' and last == '"') or (first == "'" and last == "'") then
			path = path:sub(2, -2)
		end
	end
	if is_remote_path(path) then
		notify('enter a local folder path, not a URL')
		return false
	end
	local ok, expanded = pcall(function()
		return mp.command_native({'expand-path', path})
	end)
	if ok and type(expanded) == 'string' and expanded ~= '' then path = expanded end
	if entry_kind(path) ~= 'dir' then
		notify('folder does not exist or cannot be accessed')
		return false
	end
	local saved = mutate_library_list('roots', function(roots)
		return add_unique(roots, path)
	end)
	if saved == true then
		notify('added library root')
		show_library_menu()
		return true
	elseif saved == nil then
		notify('library root already exists')
	else
		notify('could not save library root')
	end
	return false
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
			{ title = 'Open media library', value = 'library', icon = 'folder' },
			{ title = 'Continue watching', value = 'recent', icon = 'play_arrow' },
			{ title = 'Fit image to window', value = 'image-fit', icon = 'fit_screen' },
			{ title = 'Reset image zoom', value = 'image-reset', icon = 'restart_alt' },
		},
		callback = {mp.get_script_name(), 'adwisp-feature-action'},
	})
end

--[[ IMAGE CONTROLS ]]
local function change_zoom(delta)
	local current = tonumber((mp.get_property_native('video-zoom'))) or 0
	mp.set_property('video-zoom', math.max(-4, math.min(4, current + delta)))
end

local function fit_image()
	-- Fit explicitly returns the image to window-scaled mode as well as
	-- clearing user zoom/pan offsets.
	mp.set_property('video-unscaled', 'no')
	mp.set_property('video-zoom', 0)
	mp.set_property_number('video-pan-x', 0)
	mp.set_property_number('video-pan-y', 0)
end

local function reset_image_zoom()
	-- Reset zoom without changing the user's selected sizing mode.
	mp.set_property('video-zoom', 0)
	mp.set_property_number('video-pan-x', 0)
	mp.set_property_number('video-pan-y', 0)
end

--[[ ACTION HANDLER ]]
mp.register_script_message('adwisp-feature-action', function(json)
	if type(json) ~= 'string' then return end
	local parse_ok, event = pcall(utils.parse_json, json)
	if not parse_ok or type(event) ~= 'table' then
		msg.warn('Adwisp: ignored malformed feature-menu action')
		return
	end
	if event.type == 'search' then
		add_library_root(event.query)
		return
	elseif event.type == 'paste' then
		add_library_root(event.value)
		return
	end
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
		if directory then
			local saved = mutate_library_list('roots', function(roots)
				return add_unique(roots, directory)
			end)
			if saved == true then notify('added library root')
			elseif saved == nil then notify('library root already exists')
			else notify('could not save library root') end
		else
			notify('open a local file before adding its folder')
		end
		show_library_menu()
	elseif value == 'add-root-path' then
		show_add_root_menu()
	elseif value == 'favorite-current' then
		local current = mp.get_property_native('path')
		if type(current) == 'string' and current ~= '' and not is_remote_path(current) then
			local saved = mutate_library_list('favorites', function(favorites)
				return add_unique(favorites, current)
			end)
			if saved == true then notify('added favorite')
			elseif saved == nil then notify('already in favorites')
			else notify('could not save favorite') end
		else
			notify('no current file to favorite')
		end
		show_library_menu()
	elseif value:match('^favorite%-toggle:') then
		local favorite = value:sub(17)
		local saved = mutate_library_list('favorites', function(favorites)
			if contains(favorites, favorite) then return remove_value(favorites, favorite) end
			return add_unique(favorites, favorite)
		end)
		if saved == true then notify(contains(library.favorites, favorite) and 'added favorite' or 'removed favorite')
		elseif saved == false then notify('could not save favorite') end
		show_library_menu(library_browse_path)
	elseif value:match('^remove%-root:') then
		local saved = mutate_library_list('roots', function(roots) return remove_value(roots, value:sub(13)) end)
		if saved == true then notify('removed library root')
		elseif saved == false then notify('could not save library root') end
		show_library_menu()
	elseif value:match('^remove%-favorite:') then
		local saved = mutate_library_list('favorites', function(favorites) return remove_value(favorites, value:sub(17)) end)
		if saved == true then notify('removed favorite')
		elseif saved == false then notify('could not save favorite') end
		show_library_menu()
	elseif value == 'library-refresh' then
		show_library_menu(library_browse_path, 1, true)
	elseif value == 'library-page:next' then
		show_library_menu(library_browse_path, library_page + 1)
	elseif value == 'library-page:prev' then
		show_library_menu(library_browse_path, library_page - 1)
	elseif value:match('^browse:') then
		local target = value:sub(8)
		if library_browse_path == '' then library_browse_root = target end
		show_library_menu(target)
	elseif value:match('^play:') then
		mp.commandv('loadfile', value:sub(6), 'replace')
	elseif value == 'toggle-history' then
		config.history_enabled = not config.history_enabled
		save_preferences()
		show_preferences_menu()
	elseif value == 'cycle-limit' then
		local limits = { 10, 20, 30, 50, 100 }
		local next_limit = limits[1]
		for _, limit in ipairs(limits) do
			if limit > config.history_limit then next_limit = limit break end
		end
		config.history_limit = next_limit
		while #recent.entries > config.history_limit do recent.entries[#recent.entries] = nil end
		save_json(config.history_path, recent)
		save_preferences()
		show_preferences_menu()
	elseif value == 'library' then
		show_library_menu()
	elseif value == 'recent' then
		show_recent_menu()
	elseif value == 'image-fit' then
		fit_image()
	elseif value == 'image-reset' then
		reset_image_zoom()
	elseif value == 'noop' then
		-- informational row
	end
end)

mp.register_script_message('adwisp-video-unscaled-preference', function(value)
	if value ~= 'yes' and value ~= 'no' and value ~= 'downscale-big' then
		msg.warn('Adwisp: ignoring invalid video-unscaled preference: ' .. tostring(value))
		return
	end
	config.video_unscaled = value
	save_preferences()
end)

mp.register_script_message('adwisp-library-root-add', function(path)
	add_library_root(path)
end)

mp.register_script_message('adwisp-library-root-remove', function(path)
	if type(path) ~= 'string' then return end
	mutate_library_list('roots', function(roots) return remove_value(roots, path) end)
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
	-- Defer until all file-loaded handlers have run: uosc also applies its
	-- startup default during this event and must not overwrite the saved choice.
	if config.video_unscaled then
		mp.add_timeout(0, function()
			if config.video_unscaled then mp.set_property('video-unscaled', config.video_unscaled) end
		end)
	end
	if config.history_enabled then remember_current() end
end)
mp.register_event('end-file', function() remember_current() end)
mp.register_event('shutdown', function() remember_current() end)
mp.add_periodic_timer(15, function()
	if config.history_enabled then remember_current() end
end)

msg.info('Adwisp features loaded (library, history, preferences, image controls).')
)
	local function has_sensitive_parameter(parameters)
		if not parameters then return false end
		for pair in parameters:gmatch('[^&]+') do
			local key = (pair:match('^([^=]+)') or pair):lower():gsub('%%[%da-f][%da-f]', '')
			if key:match('token') or key:match('secret') or key:match('password')
				or key:match('signature') or key:match('credential') or key:match('session')
				or key:match('authorization') or key == 'auth' or key == 'key'
				or key == 'api_key' or key == 'apikey' then
				return true
			end
		end
		return false
	end
	return has_sensitive_parameter(query) or has_sensitive_parameter(fragment)
end

do
	local valid_entries = {}
	for _, entry in ipairs(recent.entries) do
		if type(entry) == 'table' and type(entry.path) == 'string' and entry.path ~= ''
			and not contains_sensitive_url_data(entry.path) then
			local position = valid_nonnegative_number(entry.position) or 0
			local duration = valid_nonnegative_number(entry.duration) or 0
			if duration > 0 then position = math.min(position, duration) end
			valid_entries[#valid_entries + 1] = {
				path = entry.path,
				title = type(entry.title) == 'string' and entry.title or entry.path,
				position = position,
				duration = duration,
			}
		end
	end
	recent.entries = valid_entries
end

local function remember_current()
	if not config.history_enabled then return end
	local path = mp.get_property_native('path')
	if type(path) ~= 'string' or path == '' or contains_sensitive_url_data(path) then return end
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
		items[1] = { title = 'No recent files', selectable = false, value = 'ignore', icon = 'info' }
	end
	open_uosc_menu({
		type = 'adwisp-recent',
		title = 'Continue watching',
		items = items,
		callback = {mp.get_script_name(), 'adwisp-feature-action'},
	})
end

--[[ VIDEO LIBRARY ]]
local library = json_file(config.library_path, { roots = {}, favorites = {} })
if type(library.roots) ~= 'table' then library.roots = {} end
if type(library.favorites) ~= 'table' then library.favorites = {} end

local function is_remote_path(path)
	return type(path) ~= 'string' or path == '' or path:match('^%a[%w+.-]*://') ~= nil
end

local function entry_kind(path)
	if is_remote_path(path) then return 'missing' end
	local ok, info = pcall(utils.file_info, path)
	if not ok or type(info) ~= 'table' then return 'missing' end
	if info.is_dir then return 'dir' end
	if info.is_file then return 'file' end
	return 'missing'
end

local media_extensions = {
	mp4 = true, mkv = true, webm = true, mov = true, m4v = true,
	avi = true, mpg = true, mpeg = true, m2v = true, ts = true,
	wmv = true, flv = true, ogv = true, ogm = true, ['3gp'] = true,
	mts = true, m2ts = true, vob = true, asf = true, rm = true,
	rmvb = true, f4v = true, divx = true,
	mp3 = true, m4a = true, aac = true, flac = true, ogg = true,
	opus = true, wav = true, wma = true, ape = true, aiff = true,
	aif = true, alac = true, ac3 = true, dts = true, mka = true,
	mid = true, midi = true, amr = true, au = true, caf = true,
	wv = true, tta = true, mpc = true,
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
	local removed = false
	for index = #list, 1, -1 do
		if list[index] == value then
			table.remove(list, index)
			removed = true
		end
	end
	return removed
end

-- Roll back in-memory mutations when persistence fails so the menu never
-- reports a change that only exists until mpv exits.
local function mutate_library_list(key, mutate)
	local list = library[key]
	local backup = {}
	for index, item in ipairs(list) do backup[index] = item end
	if not mutate(list) then return nil end
	if save_json(config.library_path, library) then return true end
	library[key] = backup
	return false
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

local library_browse_path = ''
local library_page = 1
local library_cache = {}
local library_page_size = 60

local library_cache_limit = 64

local function read_library_directory(path, force_refresh)
	local info_ok, info = pcall(utils.file_info, path)
	if not info_ok or type(info) ~= 'table' or not info.is_dir then
		return nil, nil, 'directory is unavailable'
	end
	local cached = library_cache[path]
	if force_refresh then
		library_cache[path] = nil
		cached = nil
	end
	if not force_refresh and cached and cached.mtime == info.mtime
		and mp.get_time() - cached.time < 5 then
		cached.time = mp.get_time()
		return cached.dirs, cached.files
	end

	local dirs_ok, dirs, dirs_error = pcall(utils.readdir, path, 'dirs')
	local files_ok, files, files_error = pcall(utils.readdir, path, 'files')
	if not dirs_ok or not files_ok or type(dirs) ~= 'table' or type(files) ~= 'table' then
		return nil, nil, dirs_error or files_error or dirs or files or 'directory read failed'
	end
	local function valid_names(names)
		local result = {}
		for _, name in ipairs(names) do
			if type(name) == 'string' and name ~= '' and name ~= '.' and name ~= '..'
				and not name:find('/', 1, true) and not name:find('\\', 1, true)
				and not name:find('%z') then
				result[#result + 1] = name
			end
		end
		table.sort(result, function(a, b) return a:lower() < b:lower() end)
		return result
	end
	dirs, files = valid_names(dirs), valid_names(files)
	if not cached then
		local count, oldest_path, oldest_time = 0, nil, math.huge
		for cache_path, item in pairs(library_cache) do
			count = count + 1
			if item.time < oldest_time then
				oldest_path, oldest_time = cache_path, item.time
			end
		end
		if count >= library_cache_limit and oldest_path then
			library_cache[oldest_path] = nil
		end
	end
	library_cache[path] = {mtime = info.mtime, time = mp.get_time(), dirs = dirs, files = files}
	return dirs, files
end

local function show_library_menu(path, page, force_refresh)
	path = path or ''
	library_browse_path = path
	library_page = math.max(1, tonumber(page) or 1)
	local entries = {}
	if path == '' then
		for _, favorite in ipairs(library.favorites) do
			if type(favorite) == 'string' then
				local kind = entry_kind(favorite)
				entries[#entries + 1] = {
					title = favorite:match('([^/\\\\]+)$') or favorite,
					hint = kind == 'missing' and 'unavailable' or 'favorite',
					value = kind == 'dir' and ('browse:' .. favorite)
						or kind == 'file' and ('play:' .. favorite) or 'ignore',
					selectable = kind ~= 'missing',
					icon = kind == 'dir' and 'folder' or 'star',
				}
			end
		end
		for _, root in ipairs(library.roots) do
			if type(root) == 'string' then
				local available = entry_kind(root) == 'dir'
				entries[#entries + 1] = {
					title = root:match('([^/\\\\]+)$') or root,
					hint = available and 'root' or 'unavailable',
					value = available and ('browse:' .. root) or 'ignore',
					selectable = available,
					icon = 'folder',
				}
			end
		end
		if #entries > 0 then entries[#entries + 1] = {separator = true, selectable = false, value = 'ignore'} end
		local management_entries = {
			{title = 'Add folder by path…', value = 'add-root-path', icon = 'create_new_folder'},
			{title = 'Add current folder as library root', value = 'add-current-root', icon = 'folder_plus'},
			{title = 'Add current file to favorites', value = 'favorite-current', icon = 'star'},
		}
		for _, root in ipairs(library.roots) do
			if type(root) == 'string' then
				management_entries[#management_entries + 1] = {
					title = 'Remove root: ' .. (root:match('([^/\\\\]+)$') or root),
					value = 'remove-root:' .. root, icon = 'delete',
				}
			end
		end
		for _, favorite in ipairs(library.favorites) do
			if type(favorite) == 'string' then
				management_entries[#management_entries + 1] = {
					title = 'Remove favorite: ' .. (favorite:match('([^/\\\\]+)$') or favorite),
					value = 'remove-favorite:' .. favorite, icon = 'star_outline',
				}
			end
		end
		entries[#entries + 1] = {
			title = 'Manage library',
			hint = tostring(#library.roots) .. ' roots · ' .. tostring(#library.favorites) .. ' favorites',
			icon = 'settings',
			items = management_entries,
		}
		if #library.roots == 0 and #library.favorites == 0 then
			entries[#entries + 1] = {title = 'Your library is empty', hint = 'Add a folder in Manage library', selectable = false, value = 'ignore', icon = 'info'}
		end
	else
		entries[#entries + 1] = {title = '..', hint = 'Parent folder', value = 'browse:' .. utils.join_path(path, '..'), icon = 'arrow_upward'}
		entries[#entries + 1] = {
			title = contains(library.favorites, path) and 'Remove folder from favorites' or 'Add folder to favorites',
			value = 'favorite-toggle:' .. path, icon = 'star',
		}
		entries[#entries + 1] = {title = 'Refresh folder', value = 'library-refresh', icon = 'refresh'}
		local dirs, files, read_error = read_library_directory(path, force_refresh)
		if dirs and files then
			local candidates = {}
			for _, name in ipairs(dirs) do
				if type(name) == 'string' and not name:match('^%.') then
					local full = utils.join_path(path, name)
					candidates[#candidates + 1] = {title = name, value = 'browse:' .. full, icon = 'folder'}
				end
			end
			for _, name in ipairs(files) do
				if type(name) == 'string' and not name:match('^%.') and is_media_file(name) then
					local full = utils.join_path(path, name)
					candidates[#candidates + 1] = {title = name, value = 'play:' .. full, icon = 'movie'}
				end
			end
			local total_pages = math.max(1, math.ceil(#candidates / library_page_size))
			library_page = math.min(library_page, total_pages)
			local first = (library_page - 1) * library_page_size + 1
			local last = math.min(#candidates, first + library_page_size - 1)
			if total_pages > 1 then
				entries[#entries + 1] = {title = 'Page ' .. library_page .. ' of ' .. total_pages, selectable = false, value = 'ignore', icon = 'list'}
			end
			if library_page > 1 then entries[#entries + 1] = {title = 'Previous page', value = 'library-page:prev', icon = 'chevron_left'} end
			for index = first, last do entries[#entries + 1] = candidates[index] end
			if library_page < total_pages then entries[#entries + 1] = {title = 'Next page', value = 'library-page:next', icon = 'chevron_right'} end
			if #candidates == 0 then
				entries[#entries + 1] = {title = 'No supported media or folders', selectable = false, value = 'ignore', icon = 'info'}
			end
		else
			msg.warn('Adwisp: could not read library directory ' .. path .. ': ' .. tostring(read_error))
			entries[#entries + 1] = {title = 'Unable to read folder', selectable = false, value = 'ignore', icon = 'warning'}
		end
	end
	open_uosc_menu({
		type = 'adwisp-library', title = path ~= '' and path or 'Media library',
		search_style = path ~= '' and 'palette' or nil,
		search_debounce = path ~= '' and 'submit' or nil,
		items = entries,
		callback = {mp.get_script_name(), 'adwisp-feature-action'},
	})
end

local function show_add_root_menu()
	open_uosc_menu({
		type = 'adwisp-library-add-root',
		title = 'Add library folder',
		footnote = 'Type a path and press Ctrl+Enter, or paste a folder path.',
		search_style = 'palette',
		search_debounce = 'submit',
		on_search = 'callback',
		on_paste = 'callback',
		items = {
			{title = 'Enter an existing local folder path', selectable = false, value = 'ignore', icon = 'folder'},
		},
		callback = {mp.get_script_name(), 'adwisp-feature-action'},
	})
end

local function add_library_root(path)
	if type(path) ~= 'string' then return false end
	path = path:gsub('^%s+', ''):gsub('%s+$', '')
	if #path >= 2 then
		local first, last = path:sub(1, 1), path:sub(-1)
		if (first == '"' and last == '"') or (first == "'" and last == "'") then
			path = path:sub(2, -2)
		end
	end
	if is_remote_path(path) then
		notify('enter a local folder path, not a URL')
		return false
	end
	local ok, expanded = pcall(function()
		return mp.command_native({'expand-path', path})
	end)
	if ok and type(expanded) == 'string' and expanded ~= '' then path = expanded end
	if entry_kind(path) ~= 'dir' then
		notify('folder does not exist or cannot be accessed')
		return false
	end
	local saved = mutate_library_list('roots', function(roots)
		return add_unique(roots, path)
	end)
	if saved == true then
		notify('added library root')
		show_library_menu()
		return true
	elseif saved == nil then
		notify('library root already exists')
	else
		notify('could not save library root')
	end
	return false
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
			{ title = 'Open media library', value = 'library', icon = 'folder' },
			{ title = 'Continue watching', value = 'recent', icon = 'play_arrow' },
			{ title = 'Fit image to window', value = 'image-fit', icon = 'fit_screen' },
			{ title = 'Reset image zoom', value = 'image-reset', icon = 'restart_alt' },
		},
		callback = {mp.get_script_name(), 'adwisp-feature-action'},
	})
end

--[[ IMAGE CONTROLS ]]
local function change_zoom(delta)
	local current = tonumber((mp.get_property_native('video-zoom'))) or 0
	mp.set_property('video-zoom', math.max(-4, math.min(4, current + delta)))
end

local function fit_image()
	-- Fit explicitly returns the image to window-scaled mode as well as
	-- clearing user zoom/pan offsets.
	mp.set_property('video-unscaled', 'no')
	mp.set_property('video-zoom', 0)
	mp.set_property_number('video-pan-x', 0)
	mp.set_property_number('video-pan-y', 0)
end

local function reset_image_zoom()
	-- Reset zoom without changing the user's selected sizing mode.
	mp.set_property('video-zoom', 0)
	mp.set_property_number('video-pan-x', 0)
	mp.set_property_number('video-pan-y', 0)
end

--[[ ACTION HANDLER ]]
mp.register_script_message('adwisp-feature-action', function(json)
	if type(json) ~= 'string' then return end
	local parse_ok, event = pcall(utils.parse_json, json)
	if not parse_ok or type(event) ~= 'table' then
		msg.warn('Adwisp: ignored malformed feature-menu action')
		return
	end
	if event.type == 'search' then
		add_library_root(event.query)
		return
	elseif event.type == 'paste' then
		add_library_root(event.value)
		return
	end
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
		if directory then
			local saved = mutate_library_list('roots', function(roots)
				return add_unique(roots, directory)
			end)
			if saved == true then notify('added library root')
			elseif saved == nil then notify('library root already exists')
			else notify('could not save library root') end
		else
			notify('open a local file before adding its folder')
		end
		show_library_menu()
	elseif value == 'add-root-path' then
		show_add_root_menu()
	elseif value == 'favorite-current' then
		local current = mp.get_property_native('path')
		if type(current) == 'string' and current ~= '' and not is_remote_path(current) then
			local saved = mutate_library_list('favorites', function(favorites)
				return add_unique(favorites, current)
			end)
			if saved == true then notify('added favorite')
			elseif saved == nil then notify('already in favorites')
			else notify('could not save favorite') end
		else
			notify('no current file to favorite')
		end
		show_library_menu()
	elseif value:match('^favorite%-toggle:') then
		local favorite = value:sub(17)
		local saved = mutate_library_list('favorites', function(favorites)
			if contains(favorites, favorite) then return remove_value(favorites, favorite) end
			return add_unique(favorites, favorite)
		end)
		if saved == true then notify(contains(library.favorites, favorite) and 'added favorite' or 'removed favorite')
		elseif saved == false then notify('could not save favorite') end
		show_library_menu(library_browse_path)
	elseif value:match('^remove%-root:') then
		local saved = mutate_library_list('roots', function(roots) return remove_value(roots, value:sub(13)) end)
		if saved == true then notify('removed library root')
		elseif saved == false then notify('could not save library root') end
		show_library_menu()
	elseif value:match('^remove%-favorite:') then
		local saved = mutate_library_list('favorites', function(favorites) return remove_value(favorites, value:sub(17)) end)
		if saved == true then notify('removed favorite')
		elseif saved == false then notify('could not save favorite') end
		show_library_menu()
	elseif value == 'library-refresh' then
		show_library_menu(library_browse_path, 1, true)
	elseif value == 'library-page:next' then
		show_library_menu(library_browse_path, library_page + 1)
	elseif value == 'library-page:prev' then
		show_library_menu(library_browse_path, library_page - 1)
	elseif value:match('^browse:') then
		show_library_menu(value:sub(8))
	elseif value:match('^play:') then
		mp.commandv('loadfile', value:sub(6), 'replace')
	elseif value == 'toggle-history' then
		config.history_enabled = not config.history_enabled
		save_preferences()
		show_preferences_menu()
	elseif value == 'cycle-limit' then
		local limits = { 10, 20, 30, 50, 100 }
		local next_limit = limits[1]
		for _, limit in ipairs(limits) do
			if limit > config.history_limit then next_limit = limit break end
		end
		config.history_limit = next_limit
		while #recent.entries > config.history_limit do recent.entries[#recent.entries] = nil end
		save_json(config.history_path, recent)
		save_preferences()
		show_preferences_menu()
	elseif value == 'library' then
		show_library_menu()
	elseif value == 'recent' then
		show_recent_menu()
	elseif value == 'image-fit' then
		fit_image()
	elseif value == 'image-reset' then
		reset_image_zoom()
	elseif value == 'noop' then
		-- informational row
	end
end)

mp.register_script_message('adwisp-video-unscaled-preference', function(value)
	if value ~= 'yes' and value ~= 'no' and value ~= 'downscale-big' then
		msg.warn('Adwisp: ignoring invalid video-unscaled preference: ' .. tostring(value))
		return
	end
	config.video_unscaled = value
	save_preferences()
end)

mp.register_script_message('adwisp-library-root-add', function(path)
	add_library_root(path)
end)

mp.register_script_message('adwisp-library-root-remove', function(path)
	if type(path) ~= 'string' then return end
	mutate_library_list('roots', function(roots) return remove_value(roots, path) end)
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
	-- Defer until all file-loaded handlers have run: uosc also applies its
	-- startup default during this event and must not overwrite the saved choice.
	if config.video_unscaled then
		mp.add_timeout(0, function()
			if config.video_unscaled then mp.set_property('video-unscaled', config.video_unscaled) end
		end)
	end
	if config.history_enabled then remember_current() end
end)
mp.register_event('end-file', function() remember_current() end)
mp.register_event('shutdown', function() remember_current() end)
mp.add_periodic_timer(15, function()
	if config.history_enabled then remember_current() end
end)

msg.info('Adwisp features loaded (library, history, preferences, image controls).')
