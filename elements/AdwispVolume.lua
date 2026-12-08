-- Adwisp fork: horizontal volume slider placed in the control row,
-- matching the demo mockup. uosc's built-in Volume is vertical; disable it.

local Element = require('elements/Element')

local AdwispVolume = class(Element)

function AdwispVolume:new(props) return Class.new(self, props) --[[@as AdwispVolume]] end

function AdwispVolume:init(props)
	Element.init(self, 'adwisp_volume', props)
	self.icon_size = 0
	self.track_width = 0
	self:observe_mp_property('volume', 'number', function() request_render() end)
	self:observe_mp_property('mute', 'bool', function() request_render() end)
	self:update_dimensions()
end

function AdwispVolume:update_dimensions()
	self.icon_size = round(20 * state.scale)
	self.track_width = math.max(0, self.bx - self.ax - self.icon_size - round(8 * state.scale))
	request_render()
end

function AdwispVolume:on_display() self:update_dimensions() end
function AdwispVolume:on_options() self:update_dimensions() end
function AdwispVolume:on_coordinates() self:update_dimensions() end

function AdwispVolume:render()
	local visibility = self:get_visibility()
	if visibility <= 0 then return end
	local ass = assdraw.ass_new()
	local volume = mp.get_property_native('volume') or 0
	local max_volume = state.volume_max or 100
	local fraction = math.max(0, math.min(1, volume / max_volume))
	local track_y = round((self.ay + self.by) / 2)
	local icon_x = self.ax + self.icon_size / 2
	local muted = mp.get_property_native('mute')

	-- Clicking the icon toggles mute; the adjacent slider adjusts volume.
	local icon_rect = {ax = self.ax, ay = self.ay, bx = self.ax + self.icon_size, by = self.by}
	cursor:zone('primary_down', icon_rect, function() mp.commandv('cycle', 'mute') end)
	local track_ax = self.ax + self.icon_size + round(8 * state.scale)
	local track_bx = math.min(self.bx, track_ax + self.track_width)
	local h = math.max(2, round(3 * state.scale))
	local rect = {ax = track_ax - h, ay = self.ay, bx = track_bx + h, by = self.by}

	-- Hover feedback matching the standard buttons: subtle pill behind the
	-- whole control, brighter icon, and tooltips naming the actual actions.
	local is_hover = self.proximity_raw == 0
	local icon_hover = is_hover and get_point_to_rectangle_proximity(cursor, icon_rect) == 0
	local track_hover = is_hover and get_point_to_rectangle_proximity(cursor, rect) == 0
	if is_hover then
		ass:rect(self.ax, self.ay, self.bx, self.by, {
			color = config.color.hover, opacity = visibility * config.opacity.hover,
			radius = state.radius,
		})
	end
	ass:icon(icon_x, track_y, self.icon_size, muted and 'volume_off' or 'volume_up', {
		-- Keep the light foreground on hover like standard buttons; the dark
		-- foreground_text color would vanish against the hover pill.
		color = fg, opacity = visibility,
	})

	-- Track
	ass:rect(track_ax, track_y - h / 2, track_bx, track_y + h / 2, {
		color = config.color.surface_variant, opacity = visibility, radius = h / 2,
	})
	local fill_bx = track_ax + self.track_width * fraction
	if fill_bx > track_ax then
		ass:rect(track_ax, track_y - h / 2, fill_bx, track_y + h / 2, {
			color = config.color.accent, opacity = visibility, radius = h / 2,
		})
		-- The knob straddles the light accent fill and the dark track, so give
		-- it a dark border to stay visible on both sides.
		local knob_r = track_hover and h * 1.4 or h
		ass:rect(fill_bx - knob_r, track_y - knob_r, fill_bx + knob_r, track_y + knob_r, {
			color = config.color.accent_text, opacity = visibility, radius = knob_r,
			border = math.max(1, round(0.8 * state.scale)), border_color = bg,
		})
	end

	if icon_hover then
		ass:tooltip(icon_rect, muted and 'Unmute' or 'Mute')
	elseif track_hover then
		ass:tooltip(rect, 'Volume')
	end

	-- Click/drag zones
	cursor:zone('primary_down', rect, function()
		local x = cursor.x
		local f = math.max(0, math.min(1, (x - track_ax) / math.max(1, track_bx - track_ax)))
		mp.set_property_number('volume', f * max_volume)
	end)
	cursor:zone('wheel_up', rect, function() mp.commandv('add', 'volume', options.volume_step) end)
	cursor:zone('wheel_down', rect, function() mp.commandv('add', 'volume', -options.volume_step) end)
	return ass
end

return AdwispVolume
