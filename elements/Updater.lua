local Element = require('elements/Element')
local dots = {'.', '..', '...'}
local adwisp_version = '0.1.0'
local releases_api = 'https://api.github.com/repos/SakibShahariar/adwisp-uosc/releases/latest'
local releases_page = 'https://github.com/SakibShahariar/adwisp-uosc/releases'

local function parse_version(value)
	if type(value) ~= 'string' then return nil end
	value = value:gsub('^v', '')
	local core, build = value:match('^([^+]+)%+(.+)
local function cleanup_output(output)
	return tostring(output):gsub('%c*\n%c*', '\n'):match('^[%s%c]*(.-)[%s%c]*$')
end

---@class Updater : Element
local Updater = class(Element)

function Updater:new() return Class.new(self) --[[@as Updater]] end
function Updater:init()
	Element.init(self, 'updater', {render_order = 1000})
	self.output = nil
	self.title = ''
	self.state = 'circle' -- Also used as an icon name. 'pending' maps to 'spinner'.
	self.update_available = false

	-- Buttons
	self.check_button = {method = 'check', title = t('Check for updates')}
	self.update_button = {method = 'update', title = t('Update Adwisp'), color = config.color.success}
	self.changelog_button = {method = 'open_changelog', title = t('Open changelog')}
	self.close_button = {method = 'destroy', title = t('Close') .. ' (Esc)', color = config.color.error}
	self.quit_button = {method = 'quit', title = t('Quit')}
	self.buttons = {self.check_button, self.close_button}
	self.selected_button_index = 1

	-- Key bindings
	self:add_key_binding('right', 'select_next_button')
	self:add_key_binding('tab', 'select_next_button')
	self:add_key_binding('left', 'select_prev_button')
	self:add_key_binding('shift+tab', 'select_prev_button')
	self:add_key_binding('enter', 'activate_selected_button')
	self:add_key_binding('kp_enter', 'activate_selected_button')
	self:add_key_binding('esc', 'destroy')

	Elements:maybe('curtain', 'register', self.id)
	self:check()
end

function Updater:destroy()
	Elements:maybe('curtain', 'unregister', self.id)
	Element.destroy(self)
end

function Updater:quit()
	mp.command('quit')
end

function Updater:select_prev_button()
	self.selected_button_index = self.selected_button_index - 1
	if self.selected_button_index < 1 then self.selected_button_index = #self.buttons end
	request_render()
end

function Updater:select_next_button()
	self.selected_button_index = self.selected_button_index + 1
	if self.selected_button_index > #self.buttons then self.selected_button_index = 1 end
	request_render()
end

function Updater:activate_selected_button()
	local button = self.buttons[self.selected_button_index]
	if button then self[button.method](self) end
end

---@param msg string
function Updater:append_output(msg)
	self.output = (self.output or '') .. ass_escape('\n' .. cleanup_output(msg))
	request_render()
end

---@param msg string
function Updater:display_error(msg)
	self.state = 'error'
	self.title = t('An error has occurred.') .. ' ' .. t('See console for details.')
	self:append_output(msg)
	print(msg)
end

function Updater:open_changelog()
	if self.state == 'pending' then return end

	local url = releases_page

	self:append_output('Opening URL: ' .. url)

	call_ziggy_async({'open', url}, function(error)
		if error then
			self:display_error(error)
			return
		end
	end)
end

function Updater:check()
	if self.state == 'pending' then return end
	self.state = 'pending'
	self.title = t('Checking for updates') .. '...'

	local url = releases_api
	local headers = utils.format_json({
		Accept = 'application/vnd.github+json',
	})
	local args = {'http-get', '--headers', headers, url}

	self:append_output('Fetching: ' .. url)

	call_ziggy_async(args, function(error, response)
		if self.destroyed then return end
		if error then
			self:display_error(error)
			return
		end

		response = type(response) == 'table' and response or {}
		local body = type(response.body) == 'string' and response.body or ''
		local release = utils.parse_json(body)
		if response.status == 404 then
			self.release = nil
			self.update_available = false
			self.state = 'done'
			self.title = t('No Adwisp release has been published yet. Update manually from GitHub.')
			self.buttons = {self.check_button, self.close_button}
			self.selected_button_index = 1
			self:append_output('No latest release exists at ' .. releases_api)
		elseif response.status == 200 and type(release) == 'table'
			and type(release.tag_name) == 'string' and type(release.assets) == 'table' then
			local newer_release = is_newer_version(release.tag_name, adwisp_version)
			if newer_release == nil then
				self:display_error('Release tag is not a valid semantic version: ' .. tostring(release.tag_name))
				request_render()
				return
			end
			self.release = release
			local asset_name = state.platform == 'windows'
				and 'adwisp-install-windows.ps1' or 'adwisp-install-unix.sh'
			local has_installer = false
			for _, asset in ipairs(release.assets) do
				if type(asset) == 'table' and asset.name == asset_name then has_installer = true break end
			end
			self.update_available = newer_release and has_installer
			self:append_output('Response: 200 OK')
			self:append_output('Current Adwisp version: ' .. adwisp_version)
			self:append_output('Latest Adwisp version: ' .. release.tag_name)
			if self.update_available then
				self.state = 'upgrade'
				self.title = t('Update available')
				self.buttons = {self.update_button, self.changelog_button, self.close_button}
				self.selected_button_index = 1
			elseif newer_release then
				self.state = 'error'
				self.title = t('A newer Adwisp release exists, but its installer asset is missing.')
				self.buttons = {self.changelog_button, self.close_button}
				self.selected_button_index = 1
			else
				self.state = 'done'
				self.title = t('Adwisp is up to date')
			end
		else
			self:display_error('Response could not be parsed, is invalid, or returned a non-OK status.\nStatus: ' ..
				tostring(response.status) .. '\nBody: ' .. body)
		end

		request_render()
	end)
end

function Updater:update()
	if self.state == 'pending' then return end
	if not self.release or not self.update_available then
		self:display_error('No verified Adwisp release is available to install.')
		return
	end

	local asset_name = state.platform == 'windows'
		and 'adwisp-install-windows.ps1' or 'adwisp-install-unix.sh'
	local asset_url, expected_digest
	for _, asset in ipairs(self.release.assets or {}) do
		if type(asset) == 'table' and asset.name == asset_name and type(asset.browser_download_url) == 'string' then
			asset_url = asset.browser_download_url
			expected_digest = type(asset.digest) == 'string' and asset.digest:match('^sha256:([%da-fA-F]+)
	local expected_prefix = 'https://github.com/SakibShahariar/adwisp-uosc/releases/download/'
	if not asset_url or asset_url:sub(1, #expected_prefix) ~= expected_prefix then
		self:display_error('This Adwisp release does not contain the required installer asset: ' .. asset_name)
		return
	end
	if not expected_digest or #expected_digest ~= 64 then
		self:display_error('The installer has no valid SHA-256 digest in the GitHub release metadata. Update was blocked; install manually from GitHub.')
		return
	end

	self.state = 'pending'
	self.title = t('Updating Adwisp')
	self.output = nil
	request_render()

	local config_dir = mp.command_native({'expand-path', '~~/'})
	local function handle_result(success, result, error)
		if self.destroyed then return end
		result = result or {}
		if success and result.status == 0 then
			self.state = 'done'
			self.title = t('Adwisp has been installed. Restart mpv for it to take effect.')
			self.buttons = {self.quit_button, self.close_button}
			self.selected_button_index = 1
		else
			self.state = 'error'
			self.title = t('Adwisp update failed. See output for details.')
		end
		self:append_output((result.stdout or '') .. '\\n' .. (error or result.stderr or ''))
	end

	if state.platform == 'windows' then
		local command = "$ErrorActionPreference = 'Stop'; $p = Join-Path $env:TEMP 'adwisp-install.ps1'; " ..
			"Invoke-WebRequest -UseBasicParsing -Uri '" .. asset_url .. "' -OutFile $p; " ..
			"$h = (Get-FileHash -Algorithm SHA256 $p).Hash.ToLower(); " ..
			"if ($h -ne '" .. expected_digest:lower() .. "') { throw 'Installer SHA-256 mismatch' }; & $p"
		mp.command_native_async({
			name = 'subprocess', capture_stderr = true, capture_stdout = true,
			playback_only = false, args = {'powershell', '-NoProfile', '-Command', command},
			env = utils.get_env_list(),
		}, handle_result)
	else
		local missing = {}
		for _, name in ipairs({'curl', 'bash'}) do
			local result = mp.command_native({
				name = 'subprocess', capture_stdout = true, playback_only = false,
				args = {'which', name},
			})
			if cleanup_output(result and result.stdout or '') == '' then missing[#missing + 1] = name end
		end
		if #missing > 0 then
			handle_result(false, {stderr = 'Missing dependencies: ' .. table.concat(missing, ', ')})
		else
			local command = 'set -euo pipefail; tmp="$(mktemp)"; trap \'rm -f "$tmp"\' EXIT; ' ..
				'curl -fsSL --proto =https --tlsv1.2 ' .. string.format('%q', asset_url) .. ' -o "$tmp"; ' ..
				'echo ' .. string.format('%q', expected_digest .. '  ') .. '"$tmp" | sha256sum -c -; /bin/bash "$tmp"'
			local env = utils.get_env_list()
			env[#env + 1] = 'MPV_CONFIG_DIR=' .. config_dir
			mp.command_native_async({
				name = 'subprocess', capture_stderr = true, capture_stdout = true,
				playback_only = false, args = {'/bin/bash', '-c', command}, env = env,
			}, handle_result)
		end
	end
end

function Updater:render()
	local ass = assdraw.ass_new()

	local text_size = math.min(20 * state.scale, display.height / 20)
	local icon_size = text_size * 2
	local center_x = round(display.width / 2)

	local color = fg
	if self.state == 'done' or self.update_available then
		color = config.color.success
	elseif self.state == 'error' then
		color = config.color.error
	end

	-- Divider
	local divider_width = round(math.min(500 * state.scale, display.width * 0.8))
	local divider_half, divider_border_half, divider_y = divider_width / 2, round(1 * state.scale), display.height * 0.65
	local divider_ay, divider_by = round(divider_y - divider_border_half), round(divider_y + divider_border_half)
	ass:rect(center_x - divider_half, divider_ay, center_x - icon_size, divider_by, {
		color = color, border = options.text_border * state.scale, border_color = bg, opacity = 0.5,
	})
	ass:rect(center_x + icon_size, divider_ay, center_x + divider_half, divider_by, {
		color = color, border = options.text_border * state.scale, border_color = bg, opacity = 0.5,
	})
	if self.state == 'pending' then
		ass:spinner(center_x, divider_y, icon_size, {
			color = fg, border = options.text_border * state.scale, border_color = bg,
		})
	else
		ass:icon(center_x, divider_y, icon_size * 0.8, self.state, {
			color = color, border = options.text_border * state.scale, border_color = bg,
		})
	end

	-- Output
	local output = self.output or dots[math.ceil((mp.get_time() % 1) * #dots)]
	ass:txt(center_x, divider_y - icon_size, 2, output, {
		size = text_size, color = fg, border = options.text_border * state.scale, border_color = bg,
	})

	-- Title
	ass:txt(center_x, divider_y + icon_size, 5, self.title, {
		size = text_size, bold = true, color = color, border = options.text_border * state.scale, border_color = bg,
	})

	-- Buttons
	local outline = round(1 * state.scale)
	local spacing = outline * 9
	local padding = round(text_size * 0.5)

	local text_opts = {size = text_size, bold = true}

	-- Calculate button text widths
	local total_width = (#self.buttons - 1) * spacing
	for _, button in ipairs(self.buttons) do
		button.width = text_width(button.title, text_opts) + padding * 2
		total_width = total_width + button.width
	end

	-- Render buttons
	local ay = round(divider_y + icon_size * 1.8)
	local ax = round(display.width / 2 - total_width / 2)
	local height = text_size + padding * 2
	for index, button in ipairs(self.buttons) do
		local rect = {
			ax = ax,
			ay = ay,
			bx = ax + button.width,
			by = ay + height,
		}
		ax = rect.bx + spacing
		local is_hovered = get_point_to_rectangle_proximity(cursor, rect) == 0

		-- Background
		ass:rect(rect.ax, rect.ay, rect.bx, rect.by, {
			color = button.color or fg,
			radius = state.radius,
			opacity = is_hovered and 1 or 0.8,
		})
		-- Selected outline
		if index == self.selected_button_index then
			ass:rect(rect.ax - outline * 4, rect.ay - outline * 4, rect.bx + outline * 4, rect.by + outline * 4, {
				border = outline,
				border_color = button.color or fg,
				radius = state.radius + outline * 4,
				opacity = {primary = 0, border = 0.5},
			})
		end
		-- Text
		local x, y = rect.ax + (rect.bx - rect.ax) / 2, rect.ay + (rect.by - rect.ay) / 2
		ass:txt(x, y, 5, button.title, {size = text_size, bold = true, color = fgt})

		cursor:zone('primary_down', rect, self:create_action(button.method))

		-- Select hovered button
		if is_hovered then self.selected_button_index = index end
	end

	return ass
end

return Updater
)
	if core then value = core end
	local major, minor, patch, suffix = value:match('^(%d+)%.(%d+)%.(%d+)(.*)
local function cleanup_output(output)
	return tostring(output):gsub('%c*\n%c*', '\n'):match('^[%s%c]*(.-)[%s%c]*$')
end

---@class Updater : Element
local Updater = class(Element)

function Updater:new() return Class.new(self) --[[@as Updater]] end
function Updater:init()
	Element.init(self, 'updater', {render_order = 1000})
	self.output = nil
	self.title = ''
	self.state = 'circle' -- Also used as an icon name. 'pending' maps to 'spinner'.
	self.update_available = false

	-- Buttons
	self.check_button = {method = 'check', title = t('Check for updates')}
	self.update_button = {method = 'update', title = t('Update Adwisp'), color = config.color.success}
	self.changelog_button = {method = 'open_changelog', title = t('Open changelog')}
	self.close_button = {method = 'destroy', title = t('Close') .. ' (Esc)', color = config.color.error}
	self.quit_button = {method = 'quit', title = t('Quit')}
	self.buttons = {self.check_button, self.close_button}
	self.selected_button_index = 1

	-- Key bindings
	self:add_key_binding('right', 'select_next_button')
	self:add_key_binding('tab', 'select_next_button')
	self:add_key_binding('left', 'select_prev_button')
	self:add_key_binding('shift+tab', 'select_prev_button')
	self:add_key_binding('enter', 'activate_selected_button')
	self:add_key_binding('kp_enter', 'activate_selected_button')
	self:add_key_binding('esc', 'destroy')

	Elements:maybe('curtain', 'register', self.id)
	self:check()
end

function Updater:destroy()
	Elements:maybe('curtain', 'unregister', self.id)
	Element.destroy(self)
end

function Updater:quit()
	mp.command('quit')
end

function Updater:select_prev_button()
	self.selected_button_index = self.selected_button_index - 1
	if self.selected_button_index < 1 then self.selected_button_index = #self.buttons end
	request_render()
end

function Updater:select_next_button()
	self.selected_button_index = self.selected_button_index + 1
	if self.selected_button_index > #self.buttons then self.selected_button_index = 1 end
	request_render()
end

function Updater:activate_selected_button()
	local button = self.buttons[self.selected_button_index]
	if button then self[button.method](self) end
end

---@param msg string
function Updater:append_output(msg)
	self.output = (self.output or '') .. ass_escape('\n' .. cleanup_output(msg))
	request_render()
end

---@param msg string
function Updater:display_error(msg)
	self.state = 'error'
	self.title = t('An error has occurred.') .. ' ' .. t('See console for details.')
	self:append_output(msg)
	print(msg)
end

function Updater:open_changelog()
	if self.state == 'pending' then return end

	local url = releases_page

	self:append_output('Opening URL: ' .. url)

	call_ziggy_async({'open', url}, function(error)
		if error then
			self:display_error(error)
			return
		end
	end)
end

function Updater:check()
	if self.state == 'pending' then return end
	self.state = 'pending'
	self.title = t('Checking for updates') .. '...'

	local url = releases_api
	local headers = utils.format_json({
		Accept = 'application/vnd.github+json',
	})
	local args = {'http-get', '--headers', headers, url}

	self:append_output('Fetching: ' .. url)

	call_ziggy_async(args, function(error, response)
		if error then
			self:display_error(error)
			return
		end

		local release = utils.parse_json(type(response.body) == 'string' and response.body or '')
		if response.status == 404 then
			self.release = nil
			self.update_available = false
			self.state = 'done'
			self.title = t('No Adwisp release has been published yet. Update manually from GitHub.')
			self.buttons = {self.check_button, self.close_button}
			self.selected_button_index = 1
			self:append_output('No latest release exists at ' .. releases_api)
		elseif response.status == 200 and type(release) == 'table' and type(release.tag_name) == 'string' then
			self.release = release
			local current_tag = release.tag_name:gsub('^v', '')
			local newer_release = adwisp_version ~= current_tag
			local asset_name = state.platform == 'windows'
				and 'adwisp-install-windows.ps1' or 'adwisp-install-unix.sh'
			local has_installer = false
			for _, asset in ipairs(release.assets or {}) do
				if asset.name == asset_name then has_installer = true break end
			end
			self.update_available = newer_release and has_installer
			self:append_output('Response: 200 OK')
			self:append_output('Current Adwisp version: ' .. adwisp_version)
			self:append_output('Latest Adwisp version: ' .. release.tag_name)
			if self.update_available then
				self.state = 'upgrade'
				self.title = t('Update available')
				self.buttons = {self.update_button, self.changelog_button, self.close_button}
				self.selected_button_index = 1
			elseif newer_release then
				self.state = 'error'
				self.title = t('A newer Adwisp release exists, but its installer asset is missing.')
				self.buttons = {self.changelog_button, self.close_button}
				self.selected_button_index = 1
			else
				self.state = 'done'
				self.title = t('Adwisp is up to date')
			end
		else
			self:display_error('Response couldn\'t be parsed, is invalid, or not-OK status code.\nStatus: ' ..
				response.status .. '\nBody: ' .. response.body)
		end

		request_render()
	end)
end

function Updater:update()
	if self.state == 'pending' then return end
	if not self.release or not self.update_available then
		self:display_error('No verified Adwisp release is available to install.')
		return
	end

	local asset_name = state.platform == 'windows'
		and 'adwisp-install-windows.ps1' or 'adwisp-install-unix.sh'
	local asset_url
	for _, asset in ipairs(self.release.assets or {}) do
		if asset.name == asset_name and type(asset.browser_download_url) == 'string' then
			asset_url = asset.browser_download_url
			break
		end
	end
	local expected_prefix = 'https://github.com/SakibShahariar/adwisp-uosc/releases/download/'
	if not asset_url or asset_url:sub(1, #expected_prefix) ~= expected_prefix then
		self:display_error('This Adwisp release does not contain the required installer asset: ' .. asset_name)
		return
	end

	self.state = 'pending'
	self.title = t('Updating Adwisp')
	self.output = nil
	request_render()

	local config_dir = mp.command_native({'expand-path', '~~/'})
	local function handle_result(success, result, error)
		result = result or {}
		if success and result.status == 0 then
			self.state = 'done'
			self.title = t('Adwisp has been installed. Restart mpv for it to take effect.')
			self.buttons = {self.quit_button, self.close_button}
			self.selected_button_index = 1
		else
			self.state = 'error'
			self.title = t('Adwisp update failed. See output for details.')
		end
		self:append_output((result.stdout or '') .. '\\n' .. (error or result.stderr or ''))
	end

	if state.platform == 'windows' then
		local command = "$p = Join-Path $env:TEMP 'adwisp-install.ps1'; " ..
			"Invoke-WebRequest -UseBasicParsing -Uri '" .. asset_url .. "' -OutFile $p; & $p"
		mp.command_native_async({
			name = 'subprocess', capture_stderr = true, capture_stdout = true,
			playback_only = false, args = {'powershell', '-NoProfile', '-Command', command},
			env = utils.get_env_list(),
		}, handle_result)
	else
		local missing = {}
		for _, name in ipairs({'curl', 'bash'}) do
			local result = mp.command_native({
				name = 'subprocess', capture_stdout = true, playback_only = false,
				args = {'which', name},
			})
			if cleanup_output(result and result.stdout or '') == '' then missing[#missing + 1] = name end
		end
		if #missing > 0 then
			handle_result(false, {stderr = 'Missing dependencies: ' .. table.concat(missing, ', ')})
		else
			local command = 'set -o pipefail; curl -fsSL --proto =https --tlsv1.2 ' .. string.format('%q', asset_url) .. ' | /bin/bash'
			local env = utils.get_env_list()
			env[#env + 1] = 'MPV_CONFIG_DIR=' .. config_dir
			mp.command_native_async({
				name = 'subprocess', capture_stderr = true, capture_stdout = true,
				playback_only = false, args = {'/bin/bash', '-c', command}, env = env,
			}, handle_result)
		end
	end
end

function Updater:render()
	local ass = assdraw.ass_new()

	local text_size = math.min(20 * state.scale, display.height / 20)
	local icon_size = text_size * 2
	local center_x = round(display.width / 2)

	local color = fg
	if self.state == 'done' or self.update_available then
		color = config.color.success
	elseif self.state == 'error' then
		color = config.color.error
	end

	-- Divider
	local divider_width = round(math.min(500 * state.scale, display.width * 0.8))
	local divider_half, divider_border_half, divider_y = divider_width / 2, round(1 * state.scale), display.height * 0.65
	local divider_ay, divider_by = round(divider_y - divider_border_half), round(divider_y + divider_border_half)
	ass:rect(center_x - divider_half, divider_ay, center_x - icon_size, divider_by, {
		color = color, border = options.text_border * state.scale, border_color = bg, opacity = 0.5,
	})
	ass:rect(center_x + icon_size, divider_ay, center_x + divider_half, divider_by, {
		color = color, border = options.text_border * state.scale, border_color = bg, opacity = 0.5,
	})
	if self.state == 'pending' then
		ass:spinner(center_x, divider_y, icon_size, {
			color = fg, border = options.text_border * state.scale, border_color = bg,
		})
	else
		ass:icon(center_x, divider_y, icon_size * 0.8, self.state, {
			color = color, border = options.text_border * state.scale, border_color = bg,
		})
	end

	-- Output
	local output = self.output or dots[math.ceil((mp.get_time() % 1) * #dots)]
	ass:txt(center_x, divider_y - icon_size, 2, output, {
		size = text_size, color = fg, border = options.text_border * state.scale, border_color = bg,
	})

	-- Title
	ass:txt(center_x, divider_y + icon_size, 5, self.title, {
		size = text_size, bold = true, color = color, border = options.text_border * state.scale, border_color = bg,
	})

	-- Buttons
	local outline = round(1 * state.scale)
	local spacing = outline * 9
	local padding = round(text_size * 0.5)

	local text_opts = {size = text_size, bold = true}

	-- Calculate button text widths
	local total_width = (#self.buttons - 1) * spacing
	for _, button in ipairs(self.buttons) do
		button.width = text_width(button.title, text_opts) + padding * 2
		total_width = total_width + button.width
	end

	-- Render buttons
	local ay = round(divider_y + icon_size * 1.8)
	local ax = round(display.width / 2 - total_width / 2)
	local height = text_size + padding * 2
	for index, button in ipairs(self.buttons) do
		local rect = {
			ax = ax,
			ay = ay,
			bx = ax + button.width,
			by = ay + height,
		}
		ax = rect.bx + spacing
		local is_hovered = get_point_to_rectangle_proximity(cursor, rect) == 0

		-- Background
		ass:rect(rect.ax, rect.ay, rect.bx, rect.by, {
			color = button.color or fg,
			radius = state.radius,
			opacity = is_hovered and 1 or 0.8,
		})
		-- Selected outline
		if index == self.selected_button_index then
			ass:rect(rect.ax - outline * 4, rect.ay - outline * 4, rect.bx + outline * 4, rect.by + outline * 4, {
				border = outline,
				border_color = button.color or fg,
				radius = state.radius + outline * 4,
				opacity = {primary = 0, border = 0.5},
			})
		end
		-- Text
		local x, y = rect.ax + (rect.bx - rect.ax) / 2, rect.ay + (rect.by - rect.ay) / 2
		ass:txt(x, y, 5, button.title, {size = text_size, bold = true, color = fgt})

		cursor:zone('primary_down', rect, self:create_action(button.method))

		-- Select hovered button
		if is_hovered then self.selected_button_index = index end
	end

	return ass
end

return Updater
)
	if not major then return nil end
	local prerelease = suffix:match('^%-([%w%.%-]+)
local function cleanup_output(output)
	return tostring(output):gsub('%c*\n%c*', '\n'):match('^[%s%c]*(.-)[%s%c]*$')
end

---@class Updater : Element
local Updater = class(Element)

function Updater:new() return Class.new(self) --[[@as Updater]] end
function Updater:init()
	Element.init(self, 'updater', {render_order = 1000})
	self.output = nil
	self.title = ''
	self.state = 'circle' -- Also used as an icon name. 'pending' maps to 'spinner'.
	self.update_available = false

	-- Buttons
	self.check_button = {method = 'check', title = t('Check for updates')}
	self.update_button = {method = 'update', title = t('Update Adwisp'), color = config.color.success}
	self.changelog_button = {method = 'open_changelog', title = t('Open changelog')}
	self.close_button = {method = 'destroy', title = t('Close') .. ' (Esc)', color = config.color.error}
	self.quit_button = {method = 'quit', title = t('Quit')}
	self.buttons = {self.check_button, self.close_button}
	self.selected_button_index = 1

	-- Key bindings
	self:add_key_binding('right', 'select_next_button')
	self:add_key_binding('tab', 'select_next_button')
	self:add_key_binding('left', 'select_prev_button')
	self:add_key_binding('shift+tab', 'select_prev_button')
	self:add_key_binding('enter', 'activate_selected_button')
	self:add_key_binding('kp_enter', 'activate_selected_button')
	self:add_key_binding('esc', 'destroy')

	Elements:maybe('curtain', 'register', self.id)
	self:check()
end

function Updater:destroy()
	Elements:maybe('curtain', 'unregister', self.id)
	Element.destroy(self)
end

function Updater:quit()
	mp.command('quit')
end

function Updater:select_prev_button()
	self.selected_button_index = self.selected_button_index - 1
	if self.selected_button_index < 1 then self.selected_button_index = #self.buttons end
	request_render()
end

function Updater:select_next_button()
	self.selected_button_index = self.selected_button_index + 1
	if self.selected_button_index > #self.buttons then self.selected_button_index = 1 end
	request_render()
end

function Updater:activate_selected_button()
	local button = self.buttons[self.selected_button_index]
	if button then self[button.method](self) end
end

---@param msg string
function Updater:append_output(msg)
	self.output = (self.output or '') .. ass_escape('\n' .. cleanup_output(msg))
	request_render()
end

---@param msg string
function Updater:display_error(msg)
	self.state = 'error'
	self.title = t('An error has occurred.') .. ' ' .. t('See console for details.')
	self:append_output(msg)
	print(msg)
end

function Updater:open_changelog()
	if self.state == 'pending' then return end

	local url = releases_page

	self:append_output('Opening URL: ' .. url)

	call_ziggy_async({'open', url}, function(error)
		if error then
			self:display_error(error)
			return
		end
	end)
end

function Updater:check()
	if self.state == 'pending' then return end
	self.state = 'pending'
	self.title = t('Checking for updates') .. '...'

	local url = releases_api
	local headers = utils.format_json({
		Accept = 'application/vnd.github+json',
	})
	local args = {'http-get', '--headers', headers, url}

	self:append_output('Fetching: ' .. url)

	call_ziggy_async(args, function(error, response)
		if error then
			self:display_error(error)
			return
		end

		local release = utils.parse_json(type(response.body) == 'string' and response.body or '')
		if response.status == 404 then
			self.release = nil
			self.update_available = false
			self.state = 'done'
			self.title = t('No Adwisp release has been published yet. Update manually from GitHub.')
			self.buttons = {self.check_button, self.close_button}
			self.selected_button_index = 1
			self:append_output('No latest release exists at ' .. releases_api)
		elseif response.status == 200 and type(release) == 'table' and type(release.tag_name) == 'string' then
			self.release = release
			local current_tag = release.tag_name:gsub('^v', '')
			local newer_release = adwisp_version ~= current_tag
			local asset_name = state.platform == 'windows'
				and 'adwisp-install-windows.ps1' or 'adwisp-install-unix.sh'
			local has_installer = false
			for _, asset in ipairs(release.assets or {}) do
				if asset.name == asset_name then has_installer = true break end
			end
			self.update_available = newer_release and has_installer
			self:append_output('Response: 200 OK')
			self:append_output('Current Adwisp version: ' .. adwisp_version)
			self:append_output('Latest Adwisp version: ' .. release.tag_name)
			if self.update_available then
				self.state = 'upgrade'
				self.title = t('Update available')
				self.buttons = {self.update_button, self.changelog_button, self.close_button}
				self.selected_button_index = 1
			elseif newer_release then
				self.state = 'error'
				self.title = t('A newer Adwisp release exists, but its installer asset is missing.')
				self.buttons = {self.changelog_button, self.close_button}
				self.selected_button_index = 1
			else
				self.state = 'done'
				self.title = t('Adwisp is up to date')
			end
		else
			self:display_error('Response couldn\'t be parsed, is invalid, or not-OK status code.\nStatus: ' ..
				response.status .. '\nBody: ' .. response.body)
		end

		request_render()
	end)
end

function Updater:update()
	if self.state == 'pending' then return end
	if not self.release or not self.update_available then
		self:display_error('No verified Adwisp release is available to install.')
		return
	end

	local asset_name = state.platform == 'windows'
		and 'adwisp-install-windows.ps1' or 'adwisp-install-unix.sh'
	local asset_url
	for _, asset in ipairs(self.release.assets or {}) do
		if asset.name == asset_name and type(asset.browser_download_url) == 'string' then
			asset_url = asset.browser_download_url
			break
		end
	end
	local expected_prefix = 'https://github.com/SakibShahariar/adwisp-uosc/releases/download/'
	if not asset_url or asset_url:sub(1, #expected_prefix) ~= expected_prefix then
		self:display_error('This Adwisp release does not contain the required installer asset: ' .. asset_name)
		return
	end

	self.state = 'pending'
	self.title = t('Updating Adwisp')
	self.output = nil
	request_render()

	local config_dir = mp.command_native({'expand-path', '~~/'})
	local function handle_result(success, result, error)
		result = result or {}
		if success and result.status == 0 then
			self.state = 'done'
			self.title = t('Adwisp has been installed. Restart mpv for it to take effect.')
			self.buttons = {self.quit_button, self.close_button}
			self.selected_button_index = 1
		else
			self.state = 'error'
			self.title = t('Adwisp update failed. See output for details.')
		end
		self:append_output((result.stdout or '') .. '\\n' .. (error or result.stderr or ''))
	end

	if state.platform == 'windows' then
		local command = "$p = Join-Path $env:TEMP 'adwisp-install.ps1'; " ..
			"Invoke-WebRequest -UseBasicParsing -Uri '" .. asset_url .. "' -OutFile $p; & $p"
		mp.command_native_async({
			name = 'subprocess', capture_stderr = true, capture_stdout = true,
			playback_only = false, args = {'powershell', '-NoProfile', '-Command', command},
			env = utils.get_env_list(),
		}, handle_result)
	else
		local missing = {}
		for _, name in ipairs({'curl', 'bash'}) do
			local result = mp.command_native({
				name = 'subprocess', capture_stdout = true, playback_only = false,
				args = {'which', name},
			})
			if cleanup_output(result and result.stdout or '') == '' then missing[#missing + 1] = name end
		end
		if #missing > 0 then
			handle_result(false, {stderr = 'Missing dependencies: ' .. table.concat(missing, ', ')})
		else
			local command = 'set -o pipefail; curl -fsSL --proto =https --tlsv1.2 ' .. string.format('%q', asset_url) .. ' | /bin/bash'
			local env = utils.get_env_list()
			env[#env + 1] = 'MPV_CONFIG_DIR=' .. config_dir
			mp.command_native_async({
				name = 'subprocess', capture_stderr = true, capture_stdout = true,
				playback_only = false, args = {'/bin/bash', '-c', command}, env = env,
			}, handle_result)
		end
	end
end

function Updater:render()
	local ass = assdraw.ass_new()

	local text_size = math.min(20 * state.scale, display.height / 20)
	local icon_size = text_size * 2
	local center_x = round(display.width / 2)

	local color = fg
	if self.state == 'done' or self.update_available then
		color = config.color.success
	elseif self.state == 'error' then
		color = config.color.error
	end

	-- Divider
	local divider_width = round(math.min(500 * state.scale, display.width * 0.8))
	local divider_half, divider_border_half, divider_y = divider_width / 2, round(1 * state.scale), display.height * 0.65
	local divider_ay, divider_by = round(divider_y - divider_border_half), round(divider_y + divider_border_half)
	ass:rect(center_x - divider_half, divider_ay, center_x - icon_size, divider_by, {
		color = color, border = options.text_border * state.scale, border_color = bg, opacity = 0.5,
	})
	ass:rect(center_x + icon_size, divider_ay, center_x + divider_half, divider_by, {
		color = color, border = options.text_border * state.scale, border_color = bg, opacity = 0.5,
	})
	if self.state == 'pending' then
		ass:spinner(center_x, divider_y, icon_size, {
			color = fg, border = options.text_border * state.scale, border_color = bg,
		})
	else
		ass:icon(center_x, divider_y, icon_size * 0.8, self.state, {
			color = color, border = options.text_border * state.scale, border_color = bg,
		})
	end

	-- Output
	local output = self.output or dots[math.ceil((mp.get_time() % 1) * #dots)]
	ass:txt(center_x, divider_y - icon_size, 2, output, {
		size = text_size, color = fg, border = options.text_border * state.scale, border_color = bg,
	})

	-- Title
	ass:txt(center_x, divider_y + icon_size, 5, self.title, {
		size = text_size, bold = true, color = color, border = options.text_border * state.scale, border_color = bg,
	})

	-- Buttons
	local outline = round(1 * state.scale)
	local spacing = outline * 9
	local padding = round(text_size * 0.5)

	local text_opts = {size = text_size, bold = true}

	-- Calculate button text widths
	local total_width = (#self.buttons - 1) * spacing
	for _, button in ipairs(self.buttons) do
		button.width = text_width(button.title, text_opts) + padding * 2
		total_width = total_width + button.width
	end

	-- Render buttons
	local ay = round(divider_y + icon_size * 1.8)
	local ax = round(display.width / 2 - total_width / 2)
	local height = text_size + padding * 2
	for index, button in ipairs(self.buttons) do
		local rect = {
			ax = ax,
			ay = ay,
			bx = ax + button.width,
			by = ay + height,
		}
		ax = rect.bx + spacing
		local is_hovered = get_point_to_rectangle_proximity(cursor, rect) == 0

		-- Background
		ass:rect(rect.ax, rect.ay, rect.bx, rect.by, {
			color = button.color or fg,
			radius = state.radius,
			opacity = is_hovered and 1 or 0.8,
		})
		-- Selected outline
		if index == self.selected_button_index then
			ass:rect(rect.ax - outline * 4, rect.ay - outline * 4, rect.bx + outline * 4, rect.by + outline * 4, {
				border = outline,
				border_color = button.color or fg,
				radius = state.radius + outline * 4,
				opacity = {primary = 0, border = 0.5},
			})
		end
		-- Text
		local x, y = rect.ax + (rect.bx - rect.ax) / 2, rect.ay + (rect.by - rect.ay) / 2
		ass:txt(x, y, 5, button.title, {size = text_size, bold = true, color = fgt})

		cursor:zone('primary_down', rect, self:create_action(button.method))

		-- Select hovered button
		if is_hovered then self.selected_button_index = index end
	end

	return ass
end

return Updater
)
	if suffix ~= '' and not prerelease then return nil end
	return {tonumber(major), tonumber(minor), tonumber(patch), prerelease}
end

local function is_newer_version(candidate, current)
	local a, b = parse_version(candidate), parse_version(current)
	if not a or not b then return nil end
	for i = 1, 3 do
		if a[i] ~= b[i] then return a[i] > b[i] end
	end
	if a[4] == b[4] then return false end
	if not a[4] then return true end
	if not b[4] then return false end
	-- Compare prerelease identifiers using SemVer's numeric-vs-text ordering.
	local ai, bi = {}, {}
	for part in a[4]:gmatch('[^.]+') do ai[#ai + 1] = part end
	for part in b[4]:gmatch('[^.]+') do bi[#bi + 1] = part end
	for i = 1, math.max(#ai, #bi) do
		if not ai[i] then return false end
		if not bi[i] then return true end
		if ai[i] ~= bi[i] then
			local an, bn = tonumber(ai[i]), tonumber(bi[i])
			if an and bn then return an > bn end
			if an then return false end
			if bn then return true end
			return ai[i] > bi[i]
		end
	end
	return false
end

local function cleanup_output(output)
	return tostring(output):gsub('%c*\n%c*', '\n'):match('^[%s%c]*(.-)[%s%c]*$')
end

---@class Updater : Element
local Updater = class(Element)

function Updater:new() return Class.new(self) --[[@as Updater]] end
function Updater:init()
	Element.init(self, 'updater', {render_order = 1000})
	self.output = nil
	self.title = ''
	self.state = 'circle' -- Also used as an icon name. 'pending' maps to 'spinner'.
	self.update_available = false

	-- Buttons
	self.check_button = {method = 'check', title = t('Check for updates')}
	self.update_button = {method = 'update', title = t('Update Adwisp'), color = config.color.success}
	self.changelog_button = {method = 'open_changelog', title = t('Open changelog')}
	self.close_button = {method = 'destroy', title = t('Close') .. ' (Esc)', color = config.color.error}
	self.quit_button = {method = 'quit', title = t('Quit')}
	self.buttons = {self.check_button, self.close_button}
	self.selected_button_index = 1

	-- Key bindings
	self:add_key_binding('right', 'select_next_button')
	self:add_key_binding('tab', 'select_next_button')
	self:add_key_binding('left', 'select_prev_button')
	self:add_key_binding('shift+tab', 'select_prev_button')
	self:add_key_binding('enter', 'activate_selected_button')
	self:add_key_binding('kp_enter', 'activate_selected_button')
	self:add_key_binding('esc', 'destroy')

	Elements:maybe('curtain', 'register', self.id)
	self:check()
end

function Updater:destroy()
	Elements:maybe('curtain', 'unregister', self.id)
	Element.destroy(self)
end

function Updater:quit()
	mp.command('quit')
end

function Updater:select_prev_button()
	self.selected_button_index = self.selected_button_index - 1
	if self.selected_button_index < 1 then self.selected_button_index = #self.buttons end
	request_render()
end

function Updater:select_next_button()
	self.selected_button_index = self.selected_button_index + 1
	if self.selected_button_index > #self.buttons then self.selected_button_index = 1 end
	request_render()
end

function Updater:activate_selected_button()
	local button = self.buttons[self.selected_button_index]
	if button then self[button.method](self) end
end

---@param msg string
function Updater:append_output(msg)
	self.output = (self.output or '') .. ass_escape('\n' .. cleanup_output(msg))
	request_render()
end

---@param msg string
function Updater:display_error(msg)
	self.state = 'error'
	self.title = t('An error has occurred.') .. ' ' .. t('See console for details.')
	self:append_output(msg)
	print(msg)
end

function Updater:open_changelog()
	if self.state == 'pending' then return end

	local url = releases_page

	self:append_output('Opening URL: ' .. url)

	call_ziggy_async({'open', url}, function(error)
		if error then
			self:display_error(error)
			return
		end
	end)
end

function Updater:check()
	if self.state == 'pending' then return end
	self.state = 'pending'
	self.title = t('Checking for updates') .. '...'

	local url = releases_api
	local headers = utils.format_json({
		Accept = 'application/vnd.github+json',
	})
	local args = {'http-get', '--headers', headers, url}

	self:append_output('Fetching: ' .. url)

	call_ziggy_async(args, function(error, response)
		if error then
			self:display_error(error)
			return
		end

		local release = utils.parse_json(type(response.body) == 'string' and response.body or '')
		if response.status == 404 then
			self.release = nil
			self.update_available = false
			self.state = 'done'
			self.title = t('No Adwisp release has been published yet. Update manually from GitHub.')
			self.buttons = {self.check_button, self.close_button}
			self.selected_button_index = 1
			self:append_output('No latest release exists at ' .. releases_api)
		elseif response.status == 200 and type(release) == 'table' and type(release.tag_name) == 'string' then
			self.release = release
			local current_tag = release.tag_name:gsub('^v', '')
			local newer_release = adwisp_version ~= current_tag
			local asset_name = state.platform == 'windows'
				and 'adwisp-install-windows.ps1' or 'adwisp-install-unix.sh'
			local has_installer = false
			for _, asset in ipairs(release.assets or {}) do
				if asset.name == asset_name then has_installer = true break end
			end
			self.update_available = newer_release and has_installer
			self:append_output('Response: 200 OK')
			self:append_output('Current Adwisp version: ' .. adwisp_version)
			self:append_output('Latest Adwisp version: ' .. release.tag_name)
			if self.update_available then
				self.state = 'upgrade'
				self.title = t('Update available')
				self.buttons = {self.update_button, self.changelog_button, self.close_button}
				self.selected_button_index = 1
			elseif newer_release then
				self.state = 'error'
				self.title = t('A newer Adwisp release exists, but its installer asset is missing.')
				self.buttons = {self.changelog_button, self.close_button}
				self.selected_button_index = 1
			else
				self.state = 'done'
				self.title = t('Adwisp is up to date')
			end
		else
			self:display_error('Response couldn\'t be parsed, is invalid, or not-OK status code.\nStatus: ' ..
				response.status .. '\nBody: ' .. response.body)
		end

		request_render()
	end)
end

function Updater:update()
	if self.state == 'pending' then return end
	if not self.release or not self.update_available then
		self:display_error('No verified Adwisp release is available to install.')
		return
	end

	local asset_name = state.platform == 'windows'
		and 'adwisp-install-windows.ps1' or 'adwisp-install-unix.sh'
	local asset_url
	for _, asset in ipairs(self.release.assets or {}) do
		if asset.name == asset_name and type(asset.browser_download_url) == 'string' then
			asset_url = asset.browser_download_url
			break
		end
	end
	local expected_prefix = 'https://github.com/SakibShahariar/adwisp-uosc/releases/download/'
	if not asset_url or asset_url:sub(1, #expected_prefix) ~= expected_prefix then
		self:display_error('This Adwisp release does not contain the required installer asset: ' .. asset_name)
		return
	end

	self.state = 'pending'
	self.title = t('Updating Adwisp')
	self.output = nil
	request_render()

	local config_dir = mp.command_native({'expand-path', '~~/'})
	local function handle_result(success, result, error)
		result = result or {}
		if success and result.status == 0 then
			self.state = 'done'
			self.title = t('Adwisp has been installed. Restart mpv for it to take effect.')
			self.buttons = {self.quit_button, self.close_button}
			self.selected_button_index = 1
		else
			self.state = 'error'
			self.title = t('Adwisp update failed. See output for details.')
		end
		self:append_output((result.stdout or '') .. '\\n' .. (error or result.stderr or ''))
	end

	if state.platform == 'windows' then
		local command = "$p = Join-Path $env:TEMP 'adwisp-install.ps1'; " ..
			"Invoke-WebRequest -UseBasicParsing -Uri '" .. asset_url .. "' -OutFile $p; & $p"
		mp.command_native_async({
			name = 'subprocess', capture_stderr = true, capture_stdout = true,
			playback_only = false, args = {'powershell', '-NoProfile', '-Command', command},
			env = utils.get_env_list(),
		}, handle_result)
	else
		local missing = {}
		for _, name in ipairs({'curl', 'bash'}) do
			local result = mp.command_native({
				name = 'subprocess', capture_stdout = true, playback_only = false,
				args = {'which', name},
			})
			if cleanup_output(result and result.stdout or '') == '' then missing[#missing + 1] = name end
		end
		if #missing > 0 then
			handle_result(false, {stderr = 'Missing dependencies: ' .. table.concat(missing, ', ')})
		else
			local command = 'set -o pipefail; curl -fsSL --proto =https --tlsv1.2 ' .. string.format('%q', asset_url) .. ' | /bin/bash'
			local env = utils.get_env_list()
			env[#env + 1] = 'MPV_CONFIG_DIR=' .. config_dir
			mp.command_native_async({
				name = 'subprocess', capture_stderr = true, capture_stdout = true,
				playback_only = false, args = {'/bin/bash', '-c', command}, env = env,
			}, handle_result)
		end
	end
end

function Updater:render()
	local ass = assdraw.ass_new()

	local text_size = math.min(20 * state.scale, display.height / 20)
	local icon_size = text_size * 2
	local center_x = round(display.width / 2)

	local color = fg
	if self.state == 'done' or self.update_available then
		color = config.color.success
	elseif self.state == 'error' then
		color = config.color.error
	end

	-- Divider
	local divider_width = round(math.min(500 * state.scale, display.width * 0.8))
	local divider_half, divider_border_half, divider_y = divider_width / 2, round(1 * state.scale), display.height * 0.65
	local divider_ay, divider_by = round(divider_y - divider_border_half), round(divider_y + divider_border_half)
	ass:rect(center_x - divider_half, divider_ay, center_x - icon_size, divider_by, {
		color = color, border = options.text_border * state.scale, border_color = bg, opacity = 0.5,
	})
	ass:rect(center_x + icon_size, divider_ay, center_x + divider_half, divider_by, {
		color = color, border = options.text_border * state.scale, border_color = bg, opacity = 0.5,
	})
	if self.state == 'pending' then
		ass:spinner(center_x, divider_y, icon_size, {
			color = fg, border = options.text_border * state.scale, border_color = bg,
		})
	else
		ass:icon(center_x, divider_y, icon_size * 0.8, self.state, {
			color = color, border = options.text_border * state.scale, border_color = bg,
		})
	end

	-- Output
	local output = self.output or dots[math.ceil((mp.get_time() % 1) * #dots)]
	ass:txt(center_x, divider_y - icon_size, 2, output, {
		size = text_size, color = fg, border = options.text_border * state.scale, border_color = bg,
	})

	-- Title
	ass:txt(center_x, divider_y + icon_size, 5, self.title, {
		size = text_size, bold = true, color = color, border = options.text_border * state.scale, border_color = bg,
	})

	-- Buttons
	local outline = round(1 * state.scale)
	local spacing = outline * 9
	local padding = round(text_size * 0.5)

	local text_opts = {size = text_size, bold = true}

	-- Calculate button text widths
	local total_width = (#self.buttons - 1) * spacing
	for _, button in ipairs(self.buttons) do
		button.width = text_width(button.title, text_opts) + padding * 2
		total_width = total_width + button.width
	end

	-- Render buttons
	local ay = round(divider_y + icon_size * 1.8)
	local ax = round(display.width / 2 - total_width / 2)
	local height = text_size + padding * 2
	for index, button in ipairs(self.buttons) do
		local rect = {
			ax = ax,
			ay = ay,
			bx = ax + button.width,
			by = ay + height,
		}
		ax = rect.bx + spacing
		local is_hovered = get_point_to_rectangle_proximity(cursor, rect) == 0

		-- Background
		ass:rect(rect.ax, rect.ay, rect.bx, rect.by, {
			color = button.color or fg,
			radius = state.radius,
			opacity = is_hovered and 1 or 0.8,
		})
		-- Selected outline
		if index == self.selected_button_index then
			ass:rect(rect.ax - outline * 4, rect.ay - outline * 4, rect.bx + outline * 4, rect.by + outline * 4, {
				border = outline,
				border_color = button.color or fg,
				radius = state.radius + outline * 4,
				opacity = {primary = 0, border = 0.5},
			})
		end
		-- Text
		local x, y = rect.ax + (rect.bx - rect.ax) / 2, rect.ay + (rect.by - rect.ay) / 2
		ass:txt(x, y, 5, button.title, {size = text_size, bold = true, color = fgt})

		cursor:zone('primary_down', rect, self:create_action(button.method))

		-- Select hovered button
		if is_hovered then self.selected_button_index = index end
	end

	return ass
end

return Updater
) or nil
			break
		end
	end
	local expected_prefix = 'https://github.com/SakibShahariar/adwisp-uosc/releases/download/'
	if not asset_url or asset_url:sub(1, #expected_prefix) ~= expected_prefix then
		self:display_error('This Adwisp release does not contain the required installer asset: ' .. asset_name)
		return
	end

	self.state = 'pending'
	self.title = t('Updating Adwisp')
	self.output = nil
	request_render()

	local config_dir = mp.command_native({'expand-path', '~~/'})
	local function handle_result(success, result, error)
		result = result or {}
		if success and result.status == 0 then
			self.state = 'done'
			self.title = t('Adwisp has been installed. Restart mpv for it to take effect.')
			self.buttons = {self.quit_button, self.close_button}
			self.selected_button_index = 1
		else
			self.state = 'error'
			self.title = t('Adwisp update failed. See output for details.')
		end
		self:append_output((result.stdout or '') .. '\\n' .. (error or result.stderr or ''))
	end

	if state.platform == 'windows' then
		local command = "$p = Join-Path $env:TEMP 'adwisp-install.ps1'; " ..
			"Invoke-WebRequest -UseBasicParsing -Uri '" .. asset_url .. "' -OutFile $p; & $p"
		mp.command_native_async({
			name = 'subprocess', capture_stderr = true, capture_stdout = true,
			playback_only = false, args = {'powershell', '-NoProfile', '-Command', command},
			env = utils.get_env_list(),
		}, handle_result)
	else
		local missing = {}
		for _, name in ipairs({'curl', 'bash'}) do
			local result = mp.command_native({
				name = 'subprocess', capture_stdout = true, playback_only = false,
				args = {'which', name},
			})
			if cleanup_output(result and result.stdout or '') == '' then missing[#missing + 1] = name end
		end
		if #missing > 0 then
			handle_result(false, {stderr = 'Missing dependencies: ' .. table.concat(missing, ', ')})
		else
			local command = 'set -o pipefail; curl -fsSL --proto =https --tlsv1.2 ' .. string.format('%q', asset_url) .. ' | /bin/bash'
			local env = utils.get_env_list()
			env[#env + 1] = 'MPV_CONFIG_DIR=' .. config_dir
			mp.command_native_async({
				name = 'subprocess', capture_stderr = true, capture_stdout = true,
				playback_only = false, args = {'/bin/bash', '-c', command}, env = env,
			}, handle_result)
		end
	end
end

function Updater:render()
	local ass = assdraw.ass_new()

	local text_size = math.min(20 * state.scale, display.height / 20)
	local icon_size = text_size * 2
	local center_x = round(display.width / 2)

	local color = fg
	if self.state == 'done' or self.update_available then
		color = config.color.success
	elseif self.state == 'error' then
		color = config.color.error
	end

	-- Divider
	local divider_width = round(math.min(500 * state.scale, display.width * 0.8))
	local divider_half, divider_border_half, divider_y = divider_width / 2, round(1 * state.scale), display.height * 0.65
	local divider_ay, divider_by = round(divider_y - divider_border_half), round(divider_y + divider_border_half)
	ass:rect(center_x - divider_half, divider_ay, center_x - icon_size, divider_by, {
		color = color, border = options.text_border * state.scale, border_color = bg, opacity = 0.5,
	})
	ass:rect(center_x + icon_size, divider_ay, center_x + divider_half, divider_by, {
		color = color, border = options.text_border * state.scale, border_color = bg, opacity = 0.5,
	})
	if self.state == 'pending' then
		ass:spinner(center_x, divider_y, icon_size, {
			color = fg, border = options.text_border * state.scale, border_color = bg,
		})
	else
		ass:icon(center_x, divider_y, icon_size * 0.8, self.state, {
			color = color, border = options.text_border * state.scale, border_color = bg,
		})
	end

	-- Output
	local output = self.output or dots[math.ceil((mp.get_time() % 1) * #dots)]
	ass:txt(center_x, divider_y - icon_size, 2, output, {
		size = text_size, color = fg, border = options.text_border * state.scale, border_color = bg,
	})

	-- Title
	ass:txt(center_x, divider_y + icon_size, 5, self.title, {
		size = text_size, bold = true, color = color, border = options.text_border * state.scale, border_color = bg,
	})

	-- Buttons
	local outline = round(1 * state.scale)
	local spacing = outline * 9
	local padding = round(text_size * 0.5)

	local text_opts = {size = text_size, bold = true}

	-- Calculate button text widths
	local total_width = (#self.buttons - 1) * spacing
	for _, button in ipairs(self.buttons) do
		button.width = text_width(button.title, text_opts) + padding * 2
		total_width = total_width + button.width
	end

	-- Render buttons
	local ay = round(divider_y + icon_size * 1.8)
	local ax = round(display.width / 2 - total_width / 2)
	local height = text_size + padding * 2
	for index, button in ipairs(self.buttons) do
		local rect = {
			ax = ax,
			ay = ay,
			bx = ax + button.width,
			by = ay + height,
		}
		ax = rect.bx + spacing
		local is_hovered = get_point_to_rectangle_proximity(cursor, rect) == 0

		-- Background
		ass:rect(rect.ax, rect.ay, rect.bx, rect.by, {
			color = button.color or fg,
			radius = state.radius,
			opacity = is_hovered and 1 or 0.8,
		})
		-- Selected outline
		if index == self.selected_button_index then
			ass:rect(rect.ax - outline * 4, rect.ay - outline * 4, rect.bx + outline * 4, rect.by + outline * 4, {
				border = outline,
				border_color = button.color or fg,
				radius = state.radius + outline * 4,
				opacity = {primary = 0, border = 0.5},
			})
		end
		-- Text
		local x, y = rect.ax + (rect.bx - rect.ax) / 2, rect.ay + (rect.by - rect.ay) / 2
		ass:txt(x, y, 5, button.title, {size = text_size, bold = true, color = fgt})

		cursor:zone('primary_down', rect, self:create_action(button.method))

		-- Select hovered button
		if is_hovered then self.selected_button_index = index end
	end

	return ass
end

return Updater
)
	if core then value = core end
	local major, minor, patch, suffix = value:match('^(%d+)%.(%d+)%.(%d+)(.*)
local function cleanup_output(output)
	return tostring(output):gsub('%c*\n%c*', '\n'):match('^[%s%c]*(.-)[%s%c]*$')
end

---@class Updater : Element
local Updater = class(Element)

function Updater:new() return Class.new(self) --[[@as Updater]] end
function Updater:init()
	Element.init(self, 'updater', {render_order = 1000})
	self.output = nil
	self.title = ''
	self.state = 'circle' -- Also used as an icon name. 'pending' maps to 'spinner'.
	self.update_available = false

	-- Buttons
	self.check_button = {method = 'check', title = t('Check for updates')}
	self.update_button = {method = 'update', title = t('Update Adwisp'), color = config.color.success}
	self.changelog_button = {method = 'open_changelog', title = t('Open changelog')}
	self.close_button = {method = 'destroy', title = t('Close') .. ' (Esc)', color = config.color.error}
	self.quit_button = {method = 'quit', title = t('Quit')}
	self.buttons = {self.check_button, self.close_button}
	self.selected_button_index = 1

	-- Key bindings
	self:add_key_binding('right', 'select_next_button')
	self:add_key_binding('tab', 'select_next_button')
	self:add_key_binding('left', 'select_prev_button')
	self:add_key_binding('shift+tab', 'select_prev_button')
	self:add_key_binding('enter', 'activate_selected_button')
	self:add_key_binding('kp_enter', 'activate_selected_button')
	self:add_key_binding('esc', 'destroy')

	Elements:maybe('curtain', 'register', self.id)
	self:check()
end

function Updater:destroy()
	Elements:maybe('curtain', 'unregister', self.id)
	Element.destroy(self)
end

function Updater:quit()
	mp.command('quit')
end

function Updater:select_prev_button()
	self.selected_button_index = self.selected_button_index - 1
	if self.selected_button_index < 1 then self.selected_button_index = #self.buttons end
	request_render()
end

function Updater:select_next_button()
	self.selected_button_index = self.selected_button_index + 1
	if self.selected_button_index > #self.buttons then self.selected_button_index = 1 end
	request_render()
end

function Updater:activate_selected_button()
	local button = self.buttons[self.selected_button_index]
	if button then self[button.method](self) end
end

---@param msg string
function Updater:append_output(msg)
	self.output = (self.output or '') .. ass_escape('\n' .. cleanup_output(msg))
	request_render()
end

---@param msg string
function Updater:display_error(msg)
	self.state = 'error'
	self.title = t('An error has occurred.') .. ' ' .. t('See console for details.')
	self:append_output(msg)
	print(msg)
end

function Updater:open_changelog()
	if self.state == 'pending' then return end

	local url = releases_page

	self:append_output('Opening URL: ' .. url)

	call_ziggy_async({'open', url}, function(error)
		if error then
			self:display_error(error)
			return
		end
	end)
end

function Updater:check()
	if self.state == 'pending' then return end
	self.state = 'pending'
	self.title = t('Checking for updates') .. '...'

	local url = releases_api
	local headers = utils.format_json({
		Accept = 'application/vnd.github+json',
	})
	local args = {'http-get', '--headers', headers, url}

	self:append_output('Fetching: ' .. url)

	call_ziggy_async(args, function(error, response)
		if error then
			self:display_error(error)
			return
		end

		local release = utils.parse_json(type(response.body) == 'string' and response.body or '')
		if response.status == 404 then
			self.release = nil
			self.update_available = false
			self.state = 'done'
			self.title = t('No Adwisp release has been published yet. Update manually from GitHub.')
			self.buttons = {self.check_button, self.close_button}
			self.selected_button_index = 1
			self:append_output('No latest release exists at ' .. releases_api)
		elseif response.status == 200 and type(release) == 'table' and type(release.tag_name) == 'string' then
			self.release = release
			local current_tag = release.tag_name:gsub('^v', '')
			local newer_release = adwisp_version ~= current_tag
			local asset_name = state.platform == 'windows'
				and 'adwisp-install-windows.ps1' or 'adwisp-install-unix.sh'
			local has_installer = false
			for _, asset in ipairs(release.assets or {}) do
				if asset.name == asset_name then has_installer = true break end
			end
			self.update_available = newer_release and has_installer
			self:append_output('Response: 200 OK')
			self:append_output('Current Adwisp version: ' .. adwisp_version)
			self:append_output('Latest Adwisp version: ' .. release.tag_name)
			if self.update_available then
				self.state = 'upgrade'
				self.title = t('Update available')
				self.buttons = {self.update_button, self.changelog_button, self.close_button}
				self.selected_button_index = 1
			elseif newer_release then
				self.state = 'error'
				self.title = t('A newer Adwisp release exists, but its installer asset is missing.')
				self.buttons = {self.changelog_button, self.close_button}
				self.selected_button_index = 1
			else
				self.state = 'done'
				self.title = t('Adwisp is up to date')
			end
		else
			self:display_error('Response couldn\'t be parsed, is invalid, or not-OK status code.\nStatus: ' ..
				response.status .. '\nBody: ' .. response.body)
		end

		request_render()
	end)
end

function Updater:update()
	if self.state == 'pending' then return end
	if not self.release or not self.update_available then
		self:display_error('No verified Adwisp release is available to install.')
		return
	end

	local asset_name = state.platform == 'windows'
		and 'adwisp-install-windows.ps1' or 'adwisp-install-unix.sh'
	local asset_url
	for _, asset in ipairs(self.release.assets or {}) do
		if asset.name == asset_name and type(asset.browser_download_url) == 'string' then
			asset_url = asset.browser_download_url
			break
		end
	end
	local expected_prefix = 'https://github.com/SakibShahariar/adwisp-uosc/releases/download/'
	if not asset_url or asset_url:sub(1, #expected_prefix) ~= expected_prefix then
		self:display_error('This Adwisp release does not contain the required installer asset: ' .. asset_name)
		return
	end

	self.state = 'pending'
	self.title = t('Updating Adwisp')
	self.output = nil
	request_render()

	local config_dir = mp.command_native({'expand-path', '~~/'})
	local function handle_result(success, result, error)
		result = result or {}
		if success and result.status == 0 then
			self.state = 'done'
			self.title = t('Adwisp has been installed. Restart mpv for it to take effect.')
			self.buttons = {self.quit_button, self.close_button}
			self.selected_button_index = 1
		else
			self.state = 'error'
			self.title = t('Adwisp update failed. See output for details.')
		end
		self:append_output((result.stdout or '') .. '\\n' .. (error or result.stderr or ''))
	end

	if state.platform == 'windows' then
		local command = "$p = Join-Path $env:TEMP 'adwisp-install.ps1'; " ..
			"Invoke-WebRequest -UseBasicParsing -Uri '" .. asset_url .. "' -OutFile $p; & $p"
		mp.command_native_async({
			name = 'subprocess', capture_stderr = true, capture_stdout = true,
			playback_only = false, args = {'powershell', '-NoProfile', '-Command', command},
			env = utils.get_env_list(),
		}, handle_result)
	else
		local missing = {}
		for _, name in ipairs({'curl', 'bash'}) do
			local result = mp.command_native({
				name = 'subprocess', capture_stdout = true, playback_only = false,
				args = {'which', name},
			})
			if cleanup_output(result and result.stdout or '') == '' then missing[#missing + 1] = name end
		end
		if #missing > 0 then
			handle_result(false, {stderr = 'Missing dependencies: ' .. table.concat(missing, ', ')})
		else
			local command = 'set -o pipefail; curl -fsSL --proto =https --tlsv1.2 ' .. string.format('%q', asset_url) .. ' | /bin/bash'
			local env = utils.get_env_list()
			env[#env + 1] = 'MPV_CONFIG_DIR=' .. config_dir
			mp.command_native_async({
				name = 'subprocess', capture_stderr = true, capture_stdout = true,
				playback_only = false, args = {'/bin/bash', '-c', command}, env = env,
			}, handle_result)
		end
	end
end

function Updater:render()
	local ass = assdraw.ass_new()

	local text_size = math.min(20 * state.scale, display.height / 20)
	local icon_size = text_size * 2
	local center_x = round(display.width / 2)

	local color = fg
	if self.state == 'done' or self.update_available then
		color = config.color.success
	elseif self.state == 'error' then
		color = config.color.error
	end

	-- Divider
	local divider_width = round(math.min(500 * state.scale, display.width * 0.8))
	local divider_half, divider_border_half, divider_y = divider_width / 2, round(1 * state.scale), display.height * 0.65
	local divider_ay, divider_by = round(divider_y - divider_border_half), round(divider_y + divider_border_half)
	ass:rect(center_x - divider_half, divider_ay, center_x - icon_size, divider_by, {
		color = color, border = options.text_border * state.scale, border_color = bg, opacity = 0.5,
	})
	ass:rect(center_x + icon_size, divider_ay, center_x + divider_half, divider_by, {
		color = color, border = options.text_border * state.scale, border_color = bg, opacity = 0.5,
	})
	if self.state == 'pending' then
		ass:spinner(center_x, divider_y, icon_size, {
			color = fg, border = options.text_border * state.scale, border_color = bg,
		})
	else
		ass:icon(center_x, divider_y, icon_size * 0.8, self.state, {
			color = color, border = options.text_border * state.scale, border_color = bg,
		})
	end

	-- Output
	local output = self.output or dots[math.ceil((mp.get_time() % 1) * #dots)]
	ass:txt(center_x, divider_y - icon_size, 2, output, {
		size = text_size, color = fg, border = options.text_border * state.scale, border_color = bg,
	})

	-- Title
	ass:txt(center_x, divider_y + icon_size, 5, self.title, {
		size = text_size, bold = true, color = color, border = options.text_border * state.scale, border_color = bg,
	})

	-- Buttons
	local outline = round(1 * state.scale)
	local spacing = outline * 9
	local padding = round(text_size * 0.5)

	local text_opts = {size = text_size, bold = true}

	-- Calculate button text widths
	local total_width = (#self.buttons - 1) * spacing
	for _, button in ipairs(self.buttons) do
		button.width = text_width(button.title, text_opts) + padding * 2
		total_width = total_width + button.width
	end

	-- Render buttons
	local ay = round(divider_y + icon_size * 1.8)
	local ax = round(display.width / 2 - total_width / 2)
	local height = text_size + padding * 2
	for index, button in ipairs(self.buttons) do
		local rect = {
			ax = ax,
			ay = ay,
			bx = ax + button.width,
			by = ay + height,
		}
		ax = rect.bx + spacing
		local is_hovered = get_point_to_rectangle_proximity(cursor, rect) == 0

		-- Background
		ass:rect(rect.ax, rect.ay, rect.bx, rect.by, {
			color = button.color or fg,
			radius = state.radius,
			opacity = is_hovered and 1 or 0.8,
		})
		-- Selected outline
		if index == self.selected_button_index then
			ass:rect(rect.ax - outline * 4, rect.ay - outline * 4, rect.bx + outline * 4, rect.by + outline * 4, {
				border = outline,
				border_color = button.color or fg,
				radius = state.radius + outline * 4,
				opacity = {primary = 0, border = 0.5},
			})
		end
		-- Text
		local x, y = rect.ax + (rect.bx - rect.ax) / 2, rect.ay + (rect.by - rect.ay) / 2
		ass:txt(x, y, 5, button.title, {size = text_size, bold = true, color = fgt})

		cursor:zone('primary_down', rect, self:create_action(button.method))

		-- Select hovered button
		if is_hovered then self.selected_button_index = index end
	end

	return ass
end

return Updater
)
	if not major then return nil end
	local prerelease = suffix:match('^%-([%w%.%-]+)
local function cleanup_output(output)
	return tostring(output):gsub('%c*\n%c*', '\n'):match('^[%s%c]*(.-)[%s%c]*$')
end

---@class Updater : Element
local Updater = class(Element)

function Updater:new() return Class.new(self) --[[@as Updater]] end
function Updater:init()
	Element.init(self, 'updater', {render_order = 1000})
	self.output = nil
	self.title = ''
	self.state = 'circle' -- Also used as an icon name. 'pending' maps to 'spinner'.
	self.update_available = false

	-- Buttons
	self.check_button = {method = 'check', title = t('Check for updates')}
	self.update_button = {method = 'update', title = t('Update Adwisp'), color = config.color.success}
	self.changelog_button = {method = 'open_changelog', title = t('Open changelog')}
	self.close_button = {method = 'destroy', title = t('Close') .. ' (Esc)', color = config.color.error}
	self.quit_button = {method = 'quit', title = t('Quit')}
	self.buttons = {self.check_button, self.close_button}
	self.selected_button_index = 1

	-- Key bindings
	self:add_key_binding('right', 'select_next_button')
	self:add_key_binding('tab', 'select_next_button')
	self:add_key_binding('left', 'select_prev_button')
	self:add_key_binding('shift+tab', 'select_prev_button')
	self:add_key_binding('enter', 'activate_selected_button')
	self:add_key_binding('kp_enter', 'activate_selected_button')
	self:add_key_binding('esc', 'destroy')

	Elements:maybe('curtain', 'register', self.id)
	self:check()
end

function Updater:destroy()
	Elements:maybe('curtain', 'unregister', self.id)
	Element.destroy(self)
end

function Updater:quit()
	mp.command('quit')
end

function Updater:select_prev_button()
	self.selected_button_index = self.selected_button_index - 1
	if self.selected_button_index < 1 then self.selected_button_index = #self.buttons end
	request_render()
end

function Updater:select_next_button()
	self.selected_button_index = self.selected_button_index + 1
	if self.selected_button_index > #self.buttons then self.selected_button_index = 1 end
	request_render()
end

function Updater:activate_selected_button()
	local button = self.buttons[self.selected_button_index]
	if button then self[button.method](self) end
end

---@param msg string
function Updater:append_output(msg)
	self.output = (self.output or '') .. ass_escape('\n' .. cleanup_output(msg))
	request_render()
end

---@param msg string
function Updater:display_error(msg)
	self.state = 'error'
	self.title = t('An error has occurred.') .. ' ' .. t('See console for details.')
	self:append_output(msg)
	print(msg)
end

function Updater:open_changelog()
	if self.state == 'pending' then return end

	local url = releases_page

	self:append_output('Opening URL: ' .. url)

	call_ziggy_async({'open', url}, function(error)
		if error then
			self:display_error(error)
			return
		end
	end)
end

function Updater:check()
	if self.state == 'pending' then return end
	self.state = 'pending'
	self.title = t('Checking for updates') .. '...'

	local url = releases_api
	local headers = utils.format_json({
		Accept = 'application/vnd.github+json',
	})
	local args = {'http-get', '--headers', headers, url}

	self:append_output('Fetching: ' .. url)

	call_ziggy_async(args, function(error, response)
		if error then
			self:display_error(error)
			return
		end

		local release = utils.parse_json(type(response.body) == 'string' and response.body or '')
		if response.status == 404 then
			self.release = nil
			self.update_available = false
			self.state = 'done'
			self.title = t('No Adwisp release has been published yet. Update manually from GitHub.')
			self.buttons = {self.check_button, self.close_button}
			self.selected_button_index = 1
			self:append_output('No latest release exists at ' .. releases_api)
		elseif response.status == 200 and type(release) == 'table' and type(release.tag_name) == 'string' then
			self.release = release
			local current_tag = release.tag_name:gsub('^v', '')
			local newer_release = adwisp_version ~= current_tag
			local asset_name = state.platform == 'windows'
				and 'adwisp-install-windows.ps1' or 'adwisp-install-unix.sh'
			local has_installer = false
			for _, asset in ipairs(release.assets or {}) do
				if asset.name == asset_name then has_installer = true break end
			end
			self.update_available = newer_release and has_installer
			self:append_output('Response: 200 OK')
			self:append_output('Current Adwisp version: ' .. adwisp_version)
			self:append_output('Latest Adwisp version: ' .. release.tag_name)
			if self.update_available then
				self.state = 'upgrade'
				self.title = t('Update available')
				self.buttons = {self.update_button, self.changelog_button, self.close_button}
				self.selected_button_index = 1
			elseif newer_release then
				self.state = 'error'
				self.title = t('A newer Adwisp release exists, but its installer asset is missing.')
				self.buttons = {self.changelog_button, self.close_button}
				self.selected_button_index = 1
			else
				self.state = 'done'
				self.title = t('Adwisp is up to date')
			end
		else
			self:display_error('Response couldn\'t be parsed, is invalid, or not-OK status code.\nStatus: ' ..
				response.status .. '\nBody: ' .. response.body)
		end

		request_render()
	end)
end

function Updater:update()
	if self.state == 'pending' then return end
	if not self.release or not self.update_available then
		self:display_error('No verified Adwisp release is available to install.')
		return
	end

	local asset_name = state.platform == 'windows'
		and 'adwisp-install-windows.ps1' or 'adwisp-install-unix.sh'
	local asset_url
	for _, asset in ipairs(self.release.assets or {}) do
		if asset.name == asset_name and type(asset.browser_download_url) == 'string' then
			asset_url = asset.browser_download_url
			break
		end
	end
	local expected_prefix = 'https://github.com/SakibShahariar/adwisp-uosc/releases/download/'
	if not asset_url or asset_url:sub(1, #expected_prefix) ~= expected_prefix then
		self:display_error('This Adwisp release does not contain the required installer asset: ' .. asset_name)
		return
	end

	self.state = 'pending'
	self.title = t('Updating Adwisp')
	self.output = nil
	request_render()

	local config_dir = mp.command_native({'expand-path', '~~/'})
	local function handle_result(success, result, error)
		result = result or {}
		if success and result.status == 0 then
			self.state = 'done'
			self.title = t('Adwisp has been installed. Restart mpv for it to take effect.')
			self.buttons = {self.quit_button, self.close_button}
			self.selected_button_index = 1
		else
			self.state = 'error'
			self.title = t('Adwisp update failed. See output for details.')
		end
		self:append_output((result.stdout or '') .. '\\n' .. (error or result.stderr or ''))
	end

	if state.platform == 'windows' then
		local command = "$p = Join-Path $env:TEMP 'adwisp-install.ps1'; " ..
			"Invoke-WebRequest -UseBasicParsing -Uri '" .. asset_url .. "' -OutFile $p; & $p"
		mp.command_native_async({
			name = 'subprocess', capture_stderr = true, capture_stdout = true,
			playback_only = false, args = {'powershell', '-NoProfile', '-Command', command},
			env = utils.get_env_list(),
		}, handle_result)
	else
		local missing = {}
		for _, name in ipairs({'curl', 'bash'}) do
			local result = mp.command_native({
				name = 'subprocess', capture_stdout = true, playback_only = false,
				args = {'which', name},
			})
			if cleanup_output(result and result.stdout or '') == '' then missing[#missing + 1] = name end
		end
		if #missing > 0 then
			handle_result(false, {stderr = 'Missing dependencies: ' .. table.concat(missing, ', ')})
		else
			local command = 'set -o pipefail; curl -fsSL --proto =https --tlsv1.2 ' .. string.format('%q', asset_url) .. ' | /bin/bash'
			local env = utils.get_env_list()
			env[#env + 1] = 'MPV_CONFIG_DIR=' .. config_dir
			mp.command_native_async({
				name = 'subprocess', capture_stderr = true, capture_stdout = true,
				playback_only = false, args = {'/bin/bash', '-c', command}, env = env,
			}, handle_result)
		end
	end
end

function Updater:render()
	local ass = assdraw.ass_new()

	local text_size = math.min(20 * state.scale, display.height / 20)
	local icon_size = text_size * 2
	local center_x = round(display.width / 2)

	local color = fg
	if self.state == 'done' or self.update_available then
		color = config.color.success
	elseif self.state == 'error' then
		color = config.color.error
	end

	-- Divider
	local divider_width = round(math.min(500 * state.scale, display.width * 0.8))
	local divider_half, divider_border_half, divider_y = divider_width / 2, round(1 * state.scale), display.height * 0.65
	local divider_ay, divider_by = round(divider_y - divider_border_half), round(divider_y + divider_border_half)
	ass:rect(center_x - divider_half, divider_ay, center_x - icon_size, divider_by, {
		color = color, border = options.text_border * state.scale, border_color = bg, opacity = 0.5,
	})
	ass:rect(center_x + icon_size, divider_ay, center_x + divider_half, divider_by, {
		color = color, border = options.text_border * state.scale, border_color = bg, opacity = 0.5,
	})
	if self.state == 'pending' then
		ass:spinner(center_x, divider_y, icon_size, {
			color = fg, border = options.text_border * state.scale, border_color = bg,
		})
	else
		ass:icon(center_x, divider_y, icon_size * 0.8, self.state, {
			color = color, border = options.text_border * state.scale, border_color = bg,
		})
	end

	-- Output
	local output = self.output or dots[math.ceil((mp.get_time() % 1) * #dots)]
	ass:txt(center_x, divider_y - icon_size, 2, output, {
		size = text_size, color = fg, border = options.text_border * state.scale, border_color = bg,
	})

	-- Title
	ass:txt(center_x, divider_y + icon_size, 5, self.title, {
		size = text_size, bold = true, color = color, border = options.text_border * state.scale, border_color = bg,
	})

	-- Buttons
	local outline = round(1 * state.scale)
	local spacing = outline * 9
	local padding = round(text_size * 0.5)

	local text_opts = {size = text_size, bold = true}

	-- Calculate button text widths
	local total_width = (#self.buttons - 1) * spacing
	for _, button in ipairs(self.buttons) do
		button.width = text_width(button.title, text_opts) + padding * 2
		total_width = total_width + button.width
	end

	-- Render buttons
	local ay = round(divider_y + icon_size * 1.8)
	local ax = round(display.width / 2 - total_width / 2)
	local height = text_size + padding * 2
	for index, button in ipairs(self.buttons) do
		local rect = {
			ax = ax,
			ay = ay,
			bx = ax + button.width,
			by = ay + height,
		}
		ax = rect.bx + spacing
		local is_hovered = get_point_to_rectangle_proximity(cursor, rect) == 0

		-- Background
		ass:rect(rect.ax, rect.ay, rect.bx, rect.by, {
			color = button.color or fg,
			radius = state.radius,
			opacity = is_hovered and 1 or 0.8,
		})
		-- Selected outline
		if index == self.selected_button_index then
			ass:rect(rect.ax - outline * 4, rect.ay - outline * 4, rect.bx + outline * 4, rect.by + outline * 4, {
				border = outline,
				border_color = button.color or fg,
				radius = state.radius + outline * 4,
				opacity = {primary = 0, border = 0.5},
			})
		end
		-- Text
		local x, y = rect.ax + (rect.bx - rect.ax) / 2, rect.ay + (rect.by - rect.ay) / 2
		ass:txt(x, y, 5, button.title, {size = text_size, bold = true, color = fgt})

		cursor:zone('primary_down', rect, self:create_action(button.method))

		-- Select hovered button
		if is_hovered then self.selected_button_index = index end
	end

	return ass
end

return Updater
)
	if suffix ~= '' and not prerelease then return nil end
	return {tonumber(major), tonumber(minor), tonumber(patch), prerelease}
end

local function is_newer_version(candidate, current)
	local a, b = parse_version(candidate), parse_version(current)
	if not a or not b then return nil end
	for i = 1, 3 do
		if a[i] ~= b[i] then return a[i] > b[i] end
	end
	if a[4] == b[4] then return false end
	if not a[4] then return true end
	if not b[4] then return false end
	-- Compare prerelease identifiers using SemVer's numeric-vs-text ordering.
	local ai, bi = {}, {}
	for part in a[4]:gmatch('[^.]+') do ai[#ai + 1] = part end
	for part in b[4]:gmatch('[^.]+') do bi[#bi + 1] = part end
	for i = 1, math.max(#ai, #bi) do
		if not ai[i] then return false end
		if not bi[i] then return true end
		if ai[i] ~= bi[i] then
			local an, bn = tonumber(ai[i]), tonumber(bi[i])
			if an and bn then return an > bn end
			if an then return false end
			if bn then return true end
			return ai[i] > bi[i]
		end
	end
	return false
end

local function cleanup_output(output)
	return tostring(output):gsub('%c*\n%c*', '\n'):match('^[%s%c]*(.-)[%s%c]*$')
end

---@class Updater : Element
local Updater = class(Element)

function Updater:new() return Class.new(self) --[[@as Updater]] end
function Updater:init()
	Element.init(self, 'updater', {render_order = 1000})
	self.output = nil
	self.title = ''
	self.state = 'circle' -- Also used as an icon name. 'pending' maps to 'spinner'.
	self.update_available = false

	-- Buttons
	self.check_button = {method = 'check', title = t('Check for updates')}
	self.update_button = {method = 'update', title = t('Update Adwisp'), color = config.color.success}
	self.changelog_button = {method = 'open_changelog', title = t('Open changelog')}
	self.close_button = {method = 'destroy', title = t('Close') .. ' (Esc)', color = config.color.error}
	self.quit_button = {method = 'quit', title = t('Quit')}
	self.buttons = {self.check_button, self.close_button}
	self.selected_button_index = 1

	-- Key bindings
	self:add_key_binding('right', 'select_next_button')
	self:add_key_binding('tab', 'select_next_button')
	self:add_key_binding('left', 'select_prev_button')
	self:add_key_binding('shift+tab', 'select_prev_button')
	self:add_key_binding('enter', 'activate_selected_button')
	self:add_key_binding('kp_enter', 'activate_selected_button')
	self:add_key_binding('esc', 'destroy')

	Elements:maybe('curtain', 'register', self.id)
	self:check()
end

function Updater:destroy()
	Elements:maybe('curtain', 'unregister', self.id)
	Element.destroy(self)
end

function Updater:quit()
	mp.command('quit')
end

function Updater:select_prev_button()
	self.selected_button_index = self.selected_button_index - 1
	if self.selected_button_index < 1 then self.selected_button_index = #self.buttons end
	request_render()
end

function Updater:select_next_button()
	self.selected_button_index = self.selected_button_index + 1
	if self.selected_button_index > #self.buttons then self.selected_button_index = 1 end
	request_render()
end

function Updater:activate_selected_button()
	local button = self.buttons[self.selected_button_index]
	if button then self[button.method](self) end
end

---@param msg string
function Updater:append_output(msg)
	self.output = (self.output or '') .. ass_escape('\n' .. cleanup_output(msg))
	request_render()
end

---@param msg string
function Updater:display_error(msg)
	self.state = 'error'
	self.title = t('An error has occurred.') .. ' ' .. t('See console for details.')
	self:append_output(msg)
	print(msg)
end

function Updater:open_changelog()
	if self.state == 'pending' then return end

	local url = releases_page

	self:append_output('Opening URL: ' .. url)

	call_ziggy_async({'open', url}, function(error)
		if error then
			self:display_error(error)
			return
		end
	end)
end

function Updater:check()
	if self.state == 'pending' then return end
	self.state = 'pending'
	self.title = t('Checking for updates') .. '...'

	local url = releases_api
	local headers = utils.format_json({
		Accept = 'application/vnd.github+json',
	})
	local args = {'http-get', '--headers', headers, url}

	self:append_output('Fetching: ' .. url)

	call_ziggy_async(args, function(error, response)
		if error then
			self:display_error(error)
			return
		end

		local release = utils.parse_json(type(response.body) == 'string' and response.body or '')
		if response.status == 404 then
			self.release = nil
			self.update_available = false
			self.state = 'done'
			self.title = t('No Adwisp release has been published yet. Update manually from GitHub.')
			self.buttons = {self.check_button, self.close_button}
			self.selected_button_index = 1
			self:append_output('No latest release exists at ' .. releases_api)
		elseif response.status == 200 and type(release) == 'table' and type(release.tag_name) == 'string' then
			self.release = release
			local current_tag = release.tag_name:gsub('^v', '')
			local newer_release = adwisp_version ~= current_tag
			local asset_name = state.platform == 'windows'
				and 'adwisp-install-windows.ps1' or 'adwisp-install-unix.sh'
			local has_installer = false
			for _, asset in ipairs(release.assets or {}) do
				if asset.name == asset_name then has_installer = true break end
			end
			self.update_available = newer_release and has_installer
			self:append_output('Response: 200 OK')
			self:append_output('Current Adwisp version: ' .. adwisp_version)
			self:append_output('Latest Adwisp version: ' .. release.tag_name)
			if self.update_available then
				self.state = 'upgrade'
				self.title = t('Update available')
				self.buttons = {self.update_button, self.changelog_button, self.close_button}
				self.selected_button_index = 1
			elseif newer_release then
				self.state = 'error'
				self.title = t('A newer Adwisp release exists, but its installer asset is missing.')
				self.buttons = {self.changelog_button, self.close_button}
				self.selected_button_index = 1
			else
				self.state = 'done'
				self.title = t('Adwisp is up to date')
			end
		else
			self:display_error('Response couldn\'t be parsed, is invalid, or not-OK status code.\nStatus: ' ..
				response.status .. '\nBody: ' .. response.body)
		end

		request_render()
	end)
end

function Updater:update()
	if self.state == 'pending' then return end
	if not self.release or not self.update_available then
		self:display_error('No verified Adwisp release is available to install.')
		return
	end

	local asset_name = state.platform == 'windows'
		and 'adwisp-install-windows.ps1' or 'adwisp-install-unix.sh'
	local asset_url
	for _, asset in ipairs(self.release.assets or {}) do
		if asset.name == asset_name and type(asset.browser_download_url) == 'string' then
			asset_url = asset.browser_download_url
			break
		end
	end
	local expected_prefix = 'https://github.com/SakibShahariar/adwisp-uosc/releases/download/'
	if not asset_url or asset_url:sub(1, #expected_prefix) ~= expected_prefix then
		self:display_error('This Adwisp release does not contain the required installer asset: ' .. asset_name)
		return
	end

	self.state = 'pending'
	self.title = t('Updating Adwisp')
	self.output = nil
	request_render()

	local config_dir = mp.command_native({'expand-path', '~~/'})
	local function handle_result(success, result, error)
		result = result or {}
		if success and result.status == 0 then
			self.state = 'done'
			self.title = t('Adwisp has been installed. Restart mpv for it to take effect.')
			self.buttons = {self.quit_button, self.close_button}
			self.selected_button_index = 1
		else
			self.state = 'error'
			self.title = t('Adwisp update failed. See output for details.')
		end
		self:append_output((result.stdout or '') .. '\\n' .. (error or result.stderr or ''))
	end

	if state.platform == 'windows' then
		local command = "$p = Join-Path $env:TEMP 'adwisp-install.ps1'; " ..
			"Invoke-WebRequest -UseBasicParsing -Uri '" .. asset_url .. "' -OutFile $p; & $p"
		mp.command_native_async({
			name = 'subprocess', capture_stderr = true, capture_stdout = true,
			playback_only = false, args = {'powershell', '-NoProfile', '-Command', command},
			env = utils.get_env_list(),
		}, handle_result)
	else
		local missing = {}
		for _, name in ipairs({'curl', 'bash'}) do
			local result = mp.command_native({
				name = 'subprocess', capture_stdout = true, playback_only = false,
				args = {'which', name},
			})
			if cleanup_output(result and result.stdout or '') == '' then missing[#missing + 1] = name end
		end
		if #missing > 0 then
			handle_result(false, {stderr = 'Missing dependencies: ' .. table.concat(missing, ', ')})
		else
			local command = 'set -o pipefail; curl -fsSL --proto =https --tlsv1.2 ' .. string.format('%q', asset_url) .. ' | /bin/bash'
			local env = utils.get_env_list()
			env[#env + 1] = 'MPV_CONFIG_DIR=' .. config_dir
			mp.command_native_async({
				name = 'subprocess', capture_stderr = true, capture_stdout = true,
				playback_only = false, args = {'/bin/bash', '-c', command}, env = env,
			}, handle_result)
		end
	end
end

function Updater:render()
	local ass = assdraw.ass_new()

	local text_size = math.min(20 * state.scale, display.height / 20)
	local icon_size = text_size * 2
	local center_x = round(display.width / 2)

	local color = fg
	if self.state == 'done' or self.update_available then
		color = config.color.success
	elseif self.state == 'error' then
		color = config.color.error
	end

	-- Divider
	local divider_width = round(math.min(500 * state.scale, display.width * 0.8))
	local divider_half, divider_border_half, divider_y = divider_width / 2, round(1 * state.scale), display.height * 0.65
	local divider_ay, divider_by = round(divider_y - divider_border_half), round(divider_y + divider_border_half)
	ass:rect(center_x - divider_half, divider_ay, center_x - icon_size, divider_by, {
		color = color, border = options.text_border * state.scale, border_color = bg, opacity = 0.5,
	})
	ass:rect(center_x + icon_size, divider_ay, center_x + divider_half, divider_by, {
		color = color, border = options.text_border * state.scale, border_color = bg, opacity = 0.5,
	})
	if self.state == 'pending' then
		ass:spinner(center_x, divider_y, icon_size, {
			color = fg, border = options.text_border * state.scale, border_color = bg,
		})
	else
		ass:icon(center_x, divider_y, icon_size * 0.8, self.state, {
			color = color, border = options.text_border * state.scale, border_color = bg,
		})
	end

	-- Output
	local output = self.output or dots[math.ceil((mp.get_time() % 1) * #dots)]
	ass:txt(center_x, divider_y - icon_size, 2, output, {
		size = text_size, color = fg, border = options.text_border * state.scale, border_color = bg,
	})

	-- Title
	ass:txt(center_x, divider_y + icon_size, 5, self.title, {
		size = text_size, bold = true, color = color, border = options.text_border * state.scale, border_color = bg,
	})

	-- Buttons
	local outline = round(1 * state.scale)
	local spacing = outline * 9
	local padding = round(text_size * 0.5)

	local text_opts = {size = text_size, bold = true}

	-- Calculate button text widths
	local total_width = (#self.buttons - 1) * spacing
	for _, button in ipairs(self.buttons) do
		button.width = text_width(button.title, text_opts) + padding * 2
		total_width = total_width + button.width
	end

	-- Render buttons
	local ay = round(divider_y + icon_size * 1.8)
	local ax = round(display.width / 2 - total_width / 2)
	local height = text_size + padding * 2
	for index, button in ipairs(self.buttons) do
		local rect = {
			ax = ax,
			ay = ay,
			bx = ax + button.width,
			by = ay + height,
		}
		ax = rect.bx + spacing
		local is_hovered = get_point_to_rectangle_proximity(cursor, rect) == 0

		-- Background
		ass:rect(rect.ax, rect.ay, rect.bx, rect.by, {
			color = button.color or fg,
			radius = state.radius,
			opacity = is_hovered and 1 or 0.8,
		})
		-- Selected outline
		if index == self.selected_button_index then
			ass:rect(rect.ax - outline * 4, rect.ay - outline * 4, rect.bx + outline * 4, rect.by + outline * 4, {
				border = outline,
				border_color = button.color or fg,
				radius = state.radius + outline * 4,
				opacity = {primary = 0, border = 0.5},
			})
		end
		-- Text
		local x, y = rect.ax + (rect.bx - rect.ax) / 2, rect.ay + (rect.by - rect.ay) / 2
		ass:txt(x, y, 5, button.title, {size = text_size, bold = true, color = fgt})

		cursor:zone('primary_down', rect, self:create_action(button.method))

		-- Select hovered button
		if is_hovered then self.selected_button_index = index end
	end

	return ass
end

return Updater
