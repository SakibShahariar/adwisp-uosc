# Adwisp uosc — working instructions

## Design direction

Use the UI UX Pro Max skill (`ui-ux-pro-max`) when reviewing and
implementing UI changes.

Our established design direction is Material You 3 with
GNOME/libadwaita visual principles, adapted to mpv's Lua and
ASS-based OSD.

Do not replace our existing design language with an unrelated
generated style. Use the skill to improve consistency, interaction
states, spacing, alignment, responsive behavior, and visual quality.

## Rendering reality check

The skill provides design guidance and checks; it does not
automatically make mpv's OSD behave like native GTK. Always verify
the actual rendering in mpv (screenshots, hover/pressed states)
before considering UI changes done. Web/mobile guidance in the
skill (touch targets, safe areas, frameworks) does not transfer
literally to this ASS overlay — adapt the underlying principle to
Lua/ASS constraints.
