# Noobs Kill List

An addon for **World of Warcraft: Forever** (Blizzard's Classic+ client, `Interface: 16001`).

It keeps a list of players you want to remember. When one of them shows up —
their nameplate appears, or you target them — you get a chat warning and a sound.

**License:** MIT — see [LICENSE](LICENSE). Copyright (c) 2026 Rick Walton.

## Installing

1. Download the latest release zip from this repository's [Releases](../../releases) page.
2. Extract it so you have a `NoobsKillList` folder.
3. Put that folder in `World of Warcraft\_forever_\Interface\AddOns\`.
4. Restart the game (new folders need a full restart, not `/reload`).
5. On the character select screen or in-game AddOns list, make sure Noobs Kill List is enabled.

## Using it

**Adding players** (three ways, all optional — turn any off with the commands below):

- Right-click the enemy's portrait (your target frame) and choose *Add ... to kill list*.
- Click the small red square button that appears on the corner of the target frame when a player is targeted (left-click adds, right-click removes).
- `/nkl add` while the player is your target.

**Getting warnings:** when a listed player's nameplate appears or you target them,
you get a chat line (*"Name Surname spotted! Encounter #3."*) and the raid-warning sound.

**Commands:**

| Command | What it does |
|---|---|
| `/nkl` | Show help |
| `/nkl add` | Add current target |
| `/nkl remove <name>` | Remove an entry (partial name is fine) |
| `/nkl list` | Open the kill list window |
| `/nkl clear` | Remove every entry |
| `/nkl chat on\|off` | Toggle chat warnings |
| `/nkl sound on\|off` | Toggle the warning sound |
| `/nkl target on\|off` | Notify when you *target* a listed player |
| `/nkl rightclick on\|off` | Toggle the right-click menu on the target portrait |
| `/nkl plusbutton on\|off` | Toggle the small add/remove button |
| `/nkl guild on\|off` | Toggle guild list sharing (default on) |
| `/nkl options` | Open the addon options panel |
| `/nkl renotify <seconds>` | Change the warning cooldown (default 30s) |

## List window and minimap icon

A small icon sits at the bottom-left corner of the minimap:

- **Left-click** opens the kill list window: every entry with its encounter
  count, last-seen date, a remove button per row, and Prev/Next pages for long
  lists. The window closes with Esc or the X button.
- **Right-click** opens the addon options panel.

## Options panel

All settings live under **Esc -> Options -> AddOns -> Noobs Kill List**:

- Chat warnings when a listed player is spotted
- Sound with the warning
- Notify when you *target* a listed player
- Right-click menu on the target portrait
- Add/remove button on the target frame
- Guild list sharing

The `/nkl` slash toggles above still work and stay in sync with the panel.

## Guild sync

If other guild members also run Noobs Kill List, your lists sync automatically
with theirs over the guild addon channel:

- On login, each addon announces itself and shares its list; when someone new
  comes online, existing users share with them. New entries you add are sent
  immediately.
- Merging is **union-only**: entries from guildmates are added to your list and
  marked "(from guild)" in `/nkl list`. Syncs never delete your entries, and
  your own entries are never changed by anyone else.
- Only **name + surname + GUID** are shared. Encounter counts ("spotted 7
  times") stay local to your own client.
- Sync is skipped automatically in restricted contexts (combat encounters, PvP
  matches, trial accounts) and retries when the message channel is throttled.
- Turn it off entirely with `/nkl guild off`.

## How it works on Forever

- Players in Forever have **surnames instead of realm names**, and names are region-unique.
  Entries are matched by name + surname, with the player's GUID as a secondary key
  (GUIDs can be hidden in some restricted contexts, so name matching is primary).
- Forever's **secret values** system can hide unit names in certain contexts
  (combat restrictions). When a name cannot be read, the addon stays silent rather
  than erroring. Warnings are most reliable in the open world.
- Detection uses the `NAME_PLATE_UNIT_ADDED` event (nameplate appears) and
  `PLAYER_TARGET_CHANGED` (you target them).
- Settings and the list persist in `NoobsKillListDB` (SavedVariables).

## Known limitations / to verify in game

- Right-clicking the target frame already opens Blizzard's own popup menu in
  Forever; our menu opens on top of it. If both end up visible, turn the right-click
  option off (`/nkl rightclick off`) and use the plus button instead. A deeper
  integration into Blizzard's menu may be added later.
- SavedVariables persistence was broken during the Forever beta; it should be fixed
  now, but verify your list survives a relog.

## Development

- Language: Lua 5.1 (WoW flavor). No libraries required.
- API reference: the `forever` branch of [Gethe/wow-ui-source](https://github.com/Gethe/wow-ui-source/tree/forever).
- Lint before committing: `luacheck .` (config in `.luacheckrc`).
- Test in game: open world, dungeon, and boss encounter; check `/run print(WOW_PROJECT_ID)` shows 18.

## Releasing

1. Bump `## Version` in `NoobsKillList.toc` (or keep `@project-version@` and let the packager fill it).
2. Add a CHANGELOG entry.
3. Commit, tag `vX.Y.Z`, push the tag.
4. The GitHub Action builds the zip and publishes a GitHub Release automatically.

## License

MIT — see [LICENSE](LICENSE). Not affiliated with or endorsed by Blizzard Entertainment.
World of Warcraft is a trademark of Blizzard Entertainment.