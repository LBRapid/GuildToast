# GuildToast

Small, movable toast notifications for guild chat in World of Warcraft:
Forever. A popup shows the sender (in class color) and the message,
whisper-messenger style, with a sound you can choose.

## Install

**WowUp:** Get Addons → Install from URL →
`https://github.com/LBRapid/GuildToast`

**By hand:** download the zip from the
[latest release](https://github.com/LBRapid/GuildToast/releases/latest) and
unzip it into `World of Warcraft/_forever_/Interface/AddOns`, so you end up
with `AddOns/GuildToast/GuildToast.toc`.

## Use

| Command | What it does |
| --- | --- |
| `/gt` | Settings window (also in the minimap addon menu) |
| `/gt unlock` / `/gt lock` | Show / hide the anchor so you can drag the toasts |
| `/gt test` | Show a sample toast |
| `/gt reset` | Put the toasts back in the default spot |
| `/gt sound <ID or file path>` | Use a custom sound (`on` / `off` also work) |

- **Left-click** a toast to reply in guild chat, **right-click** to dismiss
  it, **Shift-drag** it to move the stack.
- Settings: sound (built-in sounds, LibSharedMedia sounds, or custom),
  sound channel, officer chat, your own messages, hide in combat, stack
  direction, time on screen, max toasts, scale.

## Releasing

Add a `## vX.Y.Z` section to the top of [CHANGELOG.md](CHANGELOG.md) and
commit it; that section becomes the release notes WowUp shows as the
changelog. Then tag and push, and the workflow builds the zip and publishes
the release (it stops if the changelog section is missing):

```bash
git tag v1.1.0
git push origin v1.1.0
```
