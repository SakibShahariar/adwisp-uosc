-- Adwisp fork: horizontal volume slider placed in the control row,
-- matching the demo mockup. uosc's built-in Volume is vertical; disable it.

local Element = require('elements/Element')

local AdwispVolume = class(Element)

function AdwispVolume:new() return Class.new(self) --[[@as AdwispVolume]] end

function AdwispVolume:init()
	Element.init(self, 'adwisp_volume', {render_order = 5})
	self.size = 0
	self.track_width = 0
	self:observe_mp_property('volume', 'number', function() request_render() end)
	self:observe_mp_property('mute', 'bool', function() request_render() end)
	self:update_dimensions()
end

function AdwispVolume:update_dimensions()
	local scale = state.scale
	self.icon_size = round(20 * scale)
	self.track_width = round(90 * scale)
	self.size = self.icon_size + round(8 * state.scale) + self.track_width
	local controls = Elements.controls
	local by = controls and controls.by or display.height - round(40 * scale)
	self.by = by
	self.ay = by - round(28 * scale)
	self.ax = display.width - round(24 * scale) - self.size
	self.bx = self.ax + self.size
	request_render()
end

function AdwispVolume:on_display() self:update_dimensions() end
function AdwispVolume:on_prop_fullormaxed() self:update_dimensions() end
function AdwispVolume:on_timeline_enabled() self:update_dimensions() end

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

	-- Icon
	ass:icon(icon_x, track_y, self.icon_size, muted and 'volume_off' or 'volume_up', {
		color = fg, opacity = visibility,
	})

	-- Track
	local track_ax = self.ax + self.icon_size + round(8 * state.scale)
	local track_bx = track_ax + self.track_width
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
		local f = math.max(0, math.min(1, (x - track_ax) / self.track_width))
		mp.set_property('volume', f * max_volume)
	end)
	return ass
end

return AdwispVolume
