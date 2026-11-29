# DarkShadow Shell project rules

## DarkShadow Settings

- Use the preferences selected in DarkShadow Settings as the source of truth across the shell. Read them through the existing configuration, helpers, and shared appearance and motion APIs.
- Honor saved values for every applicable feature, including placement, size, shape, color, opacity, blur, motion, and toggles. Use the project's existing defaults only when a preference is missing or invalid. Never hardcode a replacement for a configurable value or silently change a saved preference to work around a bug.
- When multiple surfaces can present the same feature, honor the user's explicit placement or destination. Use another surface only when it can honor that choice.
- Verify the rendered behavior with the user's current settings and at least one alternative value. Verify that changes made in Settings reach the affected surface through the normal configuration path.
