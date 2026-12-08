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
	ass:icon(icon_x, track_y, self.icon_size, muted and 'volume_off' or 'volume_up', {
		color = fg, opacity = visibility,
	})

	-- Track
	local track_ax = self.ax + self.icon_size + round(8 * state.scale)
	local track_bx = math.min(self.bx, track_ax + self.track_width)
	local h = math.max(2, round(3 * state.scale))
	ass:rect(track_ax, track_y - h / 2, track_bx, track_y + h / 2, {
		color = config.color.surface_variant, opacity = visibility, radius = h / 2,
	})
	local fill_bx = track_ax + self.track_width * fraction
	if fill_bx > track_ax then
		ass:rect(track_ax, track_y - h / 2, fill_bx, track_y + h / 2, {
			color = config.color.accent, opacity = visibility, radius = h / 2,
		})
		ass:rect(fill_bx - h, track_y - h, fill_bx + h, track_y + h, {
			color = config.color.accent_text, opacity = visibility, radius = h,
		})
	end

	-- Click/drag zones
	local rect = {ax = track_ax - h, ay = self.ay, bx = track_bx + h, by = self.by}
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
