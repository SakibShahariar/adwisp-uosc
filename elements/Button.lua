local Element = require('elements/Element')

---@alias ButtonProps {icon: string; on_click?: function; is_clickable?: boolean; anchor_id?: string; active?: boolean; badge?: string|number; foreground?: string; background?: string; tooltip?: string}

---@class Button : Element
local Button = class(Element)

---@param id string
---@param props ButtonProps
function Button:new(id, props) return Class.new(self, id, props) --[[@as Button]] end
---@param id string
---@param props ButtonProps
function Button:init(id, props)
	self.icon = props.icon
	self.active = props.active
	self.tooltip = props.tooltip
	self.badge = props.badge
	self.foreground = props.foreground or fg
	self.primary = props.primary == true
	self.pressed = false
	-- Track release globally so a press is cleared even when the pointer leaves the button.
	self._release_pressed = function()
		if self.pressed then
			self.pressed = false
			request_render()
		end
	end
	self.background = props.background or bg
	self.is_clickable = true
	---@type fun()|nil
	self.on_click = props.on_click
	Element.init(self, id, props)
	-- Register after Element.init, which initializes the disposers table.
	self._release_disposer = cursor:on('primary_up', self._release_pressed)
	self:register_disposer(self._release_disposer)
end

function Button:on_coordinates() self.font_size = round((self.by - self.ay) * 0.7) end
function Button:handle_cursor_click()
	if not self.on_click or not self.is_clickable then return end
	-- We delay the callback to next tick, otherwise we are risking race
	-- conditions as we are in the middle of event dispatching.
	-- For example, handler might add a menu to the end of the element stack, and that
	-- than picks up this click event we are in right now, and instantly closes itself.
	mp.add_timeout(0.01, self.on_click)
end

function Button:render()
	local visibility = self:get_visibility()
	if visibility <= 0 then return end
	cursor:zone('primary_down', self, function()
		self.pressed = true
		request_render()
		self:handle_cursor_click()
	end)

	local ass = assdraw.ass_new()
	local is_clickable = self.is_clickable and self.on_click ~= nil
	local is_hover = self.proximity_raw == 0
	local interactive_hover = is_hover and is_clickable
	local interactive_pressed = self.pressed and is_clickable
	-- Keep selected state as the base layer, then add hover/pressed feedback
	-- on top. Every secondary toolbar button uses the same circular hit surface.
	local foreground = self.active and fgt or self.foreground
	local background = self.active and config.color.selected or self.background
	local background_opacity = self.active and config.opacity.active or config.opacity.controls
	local interaction_opacity = interactive_pressed
		and (config.opacity.pressed or config.opacity.active)
		or (interactive_hover and config.opacity.hover or 0)
	local interaction_color = interactive_pressed
		and (config.color.pressed or config.color.selected)
		or config.color.hover
	local button_size = math.min(self.bx - self.ax, self.by - self.ay)
	local center_x = (self.ax + self.bx) / 2
	local center_y = (self.ay + self.by) / 2
	local button_radius = button_size / 2

	-- Primary actions use the configurable Adwisp accent role.
	if self.primary then
		ass:rect(self.ax, self.ay, self.bx, self.by, {
			color = config.color.accent,
			radius = (self.by - self.ay) / 2,
			opacity = visibility,
		})
		-- Keep the primary accent fill, but add the same restrained hover and
		-- pressed feedback as secondary buttons using the paired text role.
		local primary_feedback = interactive_pressed and config.opacity.pressed
			or (interactive_hover and config.opacity.hover or 0)
		if primary_feedback > 0 then
			ass:rect(self.ax, self.ay, self.bx, self.by, {
				color = config.color.accent_text,
				radius = (self.by - self.ay) / 2,
				opacity = visibility * primary_feedback,
			})
		end
		else
			if background_opacity > 0 then
				ass:rect(
					center_x - button_radius, center_y - button_radius,
					center_x + button_radius, center_y + button_radius,
					{color = background, radius = button_radius, opacity = visibility * background_opacity}
				)
			end
			if interaction_opacity > 0 then
				ass:rect(
					center_x - button_radius, center_y - button_radius,
					center_x + button_radius, center_y + button_radius,
					{color = interaction_color, radius = button_radius, opacity = visibility * interaction_opacity}
				)
			end
		end
	end

	-- Tooltip on hover
	if is_hover and self.tooltip then ass:tooltip(self, self.tooltip) end

	-- Badge
	local icon_clip
	if self.badge then
		local badge_font_size = self.font_size * 0.6
		local badge_opts = {size = badge_font_size, color = background, opacity = visibility}
		local badge_width = text_width(self.badge, badge_opts)
		local width, height = math.ceil(badge_width + (badge_font_size / 7) * 2), math.ceil(badge_font_size * 0.93)
		local bx, by = self.bx - 1, self.by - 1
		ass:rect(bx - width, by - height, bx, by, {
			color = foreground,
			radius = state.radius,
			opacity = visibility,
			border = self.active and 0 or 1,
			border_color = background,
		})
		ass:txt(bx - width / 2, by - height / 2, 5, self.badge, badge_opts)

		local clip_border = math.max(self.font_size / 20, 1)
		local clip_path = assdraw.ass_new()
		clip_path:round_rect_cw(
			math.floor((bx - width) - clip_border), math.floor((by - height) - clip_border), bx, by, 3
		)
		icon_clip = '\\iclip(' .. clip_path.scale .. ', ' .. clip_path.text .. ')'
	end

	-- Icon
	local x, y = round(self.ax + (self.bx - self.ax) / 2), round(self.ay + (self.by - self.ay) / 2)
	-- Material play/pause glyphs sit optically high at geometric center;
	-- apply only a minimal optical correction to the primary transport glyph.
	if self.primary then y = y + round(self.font_size * 0.02) end
	local icon_color = self.primary and config.color.accent_text or foreground
	ass:icon(x, y, self.font_size, self.icon, {
		color = icon_color,
		border = self.active and 0 or options.text_border * state.scale,
		-- Primary icons sit on the accent fill; switching their border to the
		-- hover/selected color can make the glyph vanish against the accent.
		border_color = self.primary and self.background or background,
		opacity = visibility,
		clip = icon_clip,
	})

	return ass
end

return Button
