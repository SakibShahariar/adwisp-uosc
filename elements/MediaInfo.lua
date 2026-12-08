-- Adwisp fork element: media info band above the timeline.
-- Shows a small artwork placeholder, the media title, and the time label,
-- matching the demo mockup's "media row".

local Element = require('elements/Element')

---@class MediaInfo : Element
local MediaInfo = class(Element)

function MediaInfo:new() return Class.new(self) --[[@as MediaInfo]] end

function MediaInfo:init()
	Element.init(self, 'media_info', {render_order = 3})
	self.font_size = 12
	self.thumb_size = 34
	self:observe_mp_property('media-title', 'string', function() request_render() end)
	self:observe_mp_property('title', 'string', function() request_render() end)
	self:observe_mp_property('duration', 'number', function() request_render() end)
	self:observe_mp_property('time-pos', 'number', function() request_render() end)
	self:update_dimensions()
end

function MediaInfo:update_dimensions()
	local window_border = Elements:v('window_border', 'size', 0)
	local scale = state.scale
	self.font_size = round(11 * scale)
	self.thumb_size = round(34 * scale)
	local timeline_ay = Elements:v('timeline', 'ay', display.height - window_border)
	self.by = timeline_ay - round(10 * scale)
	self.ay = self.by - round(38 * scale)
	self.ax = window_border + round(12 * scale)
	self.bx = display.width - window_border - round(12 * scale)
	request_render()
end

function MediaInfo:on_display() self:update_dimensions() end
function MediaInfo:on_prop_border() self:update_dimensions() end
function MediaInfo:on_prop_title_bar() self:update_dimensions() end
function MediaInfo:on_prop_fullormaxed() self:update_dimensions() end
function MediaInfo:on_timeline_enabled() self:update_dimensions() end

local function format_time(seconds)
	if type(seconds) ~= 'number' or seconds < 0 then return '--:--' end
	seconds = math.floor(seconds)
	local hours = math.floor(seconds / 3600)
	local minutes = math.floor((seconds % 3600) / 60)
	local secs = seconds % 60
	if hours > 0 then
		return string.format('%d:%02d:%02d', hours, minutes, secs)
	end
	return string.format('%d:%02d', minutes, secs)
end

function MediaInfo:render()
	local visibility = self:get_visibility()
	if visibility <= 0 then return end
	local ass = assdraw.ass_new()

	-- Raised media row surface.
	ass:rect(self.ax, self.ay, self.bx, self.by, {
		color = config.color.surface, radius = state.radius, opacity = visibility * config.opacity.menu,
	})

	-- Artwork placeholder (rounded square with a play glyph).
	local thumb = self.thumb_size
	local thumb_y = round(self.ay + (self.by - self.ay - thumb) / 2)
	ass:rect(self.ax, thumb_y, self.ax + thumb, thumb_y + thumb, {
		color = config.color.surface_variant, radius = state.radius, opacity = visibility,
	})
	ass:icon(self.ax + thumb / 2, thumb_y + thumb / 2, thumb * 0.45, 'music_note', {
		color = config.color.accent, opacity = visibility,
	})

	-- Title text, clipped to available width.
	local title = mp.get_property_native('media-title') or mp.get_property_native('title')
		or mp.get_property_native('path') or ''
	local time_text = format_time(mp.get_property_native('time-pos') or 0) .. ' / '
		.. format_time(mp.get_property_native('duration') or 0)
	local time_width = round(text_width(time_text, {size = self.font_size}) + self.font_size)
	local text_x = self.ax + thumb + round(8 * state.scale)
	local text_bx = self.bx - time_width - round(8 * state.scale)
	ass:txt(text_x, (self.ay + self.by) / 2, 4, tostring(title), {
		size = self.font_size, color = bgt, wrap = 1,
		opacity = visibility, clip = string.format('\\clip(%d, %d, %d, %d)',
			math.floor(text_x), math.floor(self.ay), math.floor(text_bx), math.floor(self.by)),
	})
	ass:txt(self.bx, (self.ay + self.by) / 2, 6, time_text, {
		size = self.font_size, color = fgt, opacity = visibility,
	})

	return ass
end

return MediaInfo
