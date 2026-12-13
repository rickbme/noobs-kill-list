# Changelog

## 0.3.0 (unreleased)

- List window: a minimap icon (bottom-left of the minimap) opens a window showing
  the kill list — names, encounter counts, last-seen dates, per-row remove
  buttons, and page navigation for long lists. Left-click the icon for the list,
  right-click for the options panel.
- Options panel: all settings are now configurable under Esc -> Options ->
  AddOns -> Noobs Kill List (chat warnings, sound, target notifications,
  right-click menu, plus button, guild sync).
- New commands: `/nkl options` opens the panel; `/nkl list` opens the window.
- The list window closes with Esc.

## 0.2.0

- Guild sync: kill lists are automatically shared with guildmates who also run
  this addon, over the GUILD addon-message channel. Union-only merge: peers'
  entries are added and marked "(from guild)"; syncs never delete anything.
- Only name + surname + GUID are shared; encounter counts stay local.
- New toggle: `/nkl guild on|off` (default on).
- Robustness: payloads chunked under the 255-byte message cap, throttled sends
  retried, each install has its own sync ID (sender strings not trusted), and
  sync silently skips restricted contexts (encounters, PvP, trial accounts).

## 0.1.0

- Initial version for WoW: Forever (Interface 16001).
- Kill list stored in SavedVariables, keyed by name + surname with GUID fallback.
- Add players via right-click menu on the target frame, a small button on the
  target frame, or `/nkl add`.
- Notifications when a listed player's nameplate appears or you target them:
  chat warning + raid-warning sound, with a configurable cooldown.
- Slash commands `/nkl` and `/killlist` for list management and options.