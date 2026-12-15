# Changelog

Each release's section below becomes its GitHub release notes, which WowUp
shows as the changelog. Add a new `## vX.Y.Z` section at the top before
tagging.

## v1.4.1

- While moving the toasts, the green box has a **Center** button that
  centers them left-to-right at the same height, and a **Done** button to
  lock them again.
- New `/gt center` command does the same without unlocking.

## v1.4.0

- **Shift-click** a toast to whisper the sender, **Ctrl-click** to invite
  them to your group.
- Links in toasts (items, spells, quests, achievements) work like in chat:
  hover for the tooltip, click to open, Shift-click to link it.
- Grouping: another message from someone whose toast is still up updates
  that toast with a count, like **Bob (3)**. Hover it to read their recent
  messages. Turn it off with **Group messages from one person**.
- New **Toast width** setting (200–600 pixels).
- Simpler settings window: four short tabs (**General**, **Look**, **Sound**,
  **Counter**) instead of one long two-column page, with **Move toasts**,
  **Reset position** and **Test toast** always at the bottom.
- The sound list now starts with **None**, replacing the separate
  "Play a sound" checkbox.
- The Counter tab has a **Mark all as read** button, and the Whisper
  Messenger option is greyed out when Whisper Messenger isn't installed.

## v1.3.0

- Toasts show the sender's class icon instead of the chat bubble. The chat
  bubble is still used when the class can't be told.
- New setting: **Show class icons** (on by default) to switch back to the
  chat bubble.

## v1.2.0

- Unread counter: a small "3 unread guild messages" counter at the start of
  the toast stack, styled to match your theme. Messages keep counting while
  toasts are hidden in combat.
- Left-click it to open guild chat, or Whisper Messenger if it's installed.
  Right-click, `/gt read`, or sending a guild message yourself marks
  everything read.
- New settings: **Show unread counter** and **Open in Whisper Messenger**.

## v1.1.0

- Themes: **Minimal** (the original look), **Classic WoW** (navy tooltip,
  silver border) and **WoW Forever** (warm dark panel, gold trim).
- Pick the font: the game's fonts or any LibSharedMedia font.
- Separate name and message font sizes; toasts grow to fit bigger text.
- New `/gt theme` and `/gt font` commands.
- Settings window reorganized into two columns: Behavior, and Appearance +
  Sound.

## v1.0.1

No changes to the addon itself.

- New README with install steps for WowUp, the CurseForge app, and manual
  installs, plus a full usage guide: moving the toasts, sounds, commands,
  settings, and troubleshooting.
- Release notes (shown as the changelog in WowUp) now come from this file.

## v1.0.0

First release.

- Toast popups for guild chat: sender name in class color, message below.
- Officer chat toasts (off by default) and an option to show your own messages.
- Move the toasts anywhere: `/gt unlock` and drag, or Shift-drag any toast.
- Pick the notification sound: built-in game sounds, any LibSharedMedia sound,
  or your own sound ID or file path (`/gt sound`). Choose the sound channel too.
- Settings window (`/gt` or the minimap addon menu): time on screen, max
  toasts, scale, stack direction, hide during combat.
- Left-click a toast to reply in guild chat, right-click to dismiss it, hover
  to keep it open and read the full message.
- Still shows a toast when the game hides chat from addons in restricted
  content (no class color in that case).
