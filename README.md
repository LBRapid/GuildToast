# GuildToast

Small, movable toast notifications for guild chat in World of Warcraft:
Forever. When someone talks in guild chat, a popup shows who said it (in
class color) and what they said, whisper-messenger style, with a sound you
can choose.

- [Install](#install)
- [Getting started](#getting-started)
- [Usage](#usage)
- [Settings](#settings)
- [Troubleshooting](#troubleshooting)

## Install

GuildToast is published as GitHub releases. Pick whichever addon manager
you use, or install it by hand.

### WowUp (recommended, gets updates automatically)

1. Open WowUp and choose your **WoW Forever** installation at the top.
2. Go to **Get Addons** and click **Install from URL**.
3. Paste `https://github.com/LBRapid/GuildToast` and click **Import**,
   then **Install**.
4. Start the game, or type `/reload` if it's already running.

New releases show up in WowUp's **My Addons** list like any other update.

### CurseForge app

GuildToast isn't listed on CurseForge, so the CurseForge app can't search
for it or update it. You can still use it alongside the app:

1. In the CurseForge app, open **World of Warcraft**, choose your
   **WoW Forever** installation, then use the **⋯** menu → **Open Folder**
   to open its addons folder.
2. Download `GuildToast-vX.Y.Z.zip` from the
   [latest release](https://github.com/LBRapid/GuildToast/releases/latest).
3. Unzip it into that folder so you end up with
   `AddOns/GuildToast/GuildToast.toc` (not `AddOns/GuildToast/GuildToast/…`).
4. Start the game, or type `/reload`.

The CurseForge app will list GuildToast as an addon it doesn't manage. To
update, repeat steps 2–3 with the newer zip (your settings are kept).

### By hand

1. Download `GuildToast-vX.Y.Z.zip` from the
   [latest release](https://github.com/LBRapid/GuildToast/releases/latest).
2. Unzip it into your WoW Forever addons folder:
   - **macOS:** `/Applications/World of Warcraft/_forever_/Interface/AddOns`
   - **Windows:** `C:\Program Files (x86)\World of Warcraft\_forever_\Interface\AddOns`
3. Check you have `AddOns/GuildToast/GuildToast.toc`, then start the game
   or `/reload`.

## Getting started

1. On the character select screen, open **AddOns** and make sure
   **GuildToast** is ticked. If it says *out of date*, tick
   **Load out of date AddOns**.
2. In game, type `/gt test` to see a sample toast.
3. Type `/gt unlock` and drag the green box to where you want toasts to
   appear (click **Center** on it to center them left-to-right), then click
   **Done**.
4. Type `/gt` to open settings and pick your theme, font and sound.

That's it. Guild messages from other players now pop up as toasts.

## Usage

### The toasts

Each toast shows the sender's class icon and their name in class color,
with the message below (up to two lines). Toasts stack, newest first, and
fade out after a few seconds. When the class can't be told, the toast shows
a chat bubble instead; untick **Show class icons** on the **Look** tab of `/gt` to always use
the chat bubble.

| Mouse | What it does |
| --- | --- |
| **Hover** | Keeps the toast open and shows its messages in full in a tooltip |
| **Left-click** | Opens chat ready to reply in guild (or officer) chat |
| **Shift-click** | Opens a whisper to the sender |
| **Ctrl-click** | Invites the sender to your group |
| **Right-click** | Dismisses the toast |
| **Shift-drag** | Moves the whole stack (works any time) |

**Links** in a message (items, spells, quests, achievements) work like they
do in chat: hover one for its tooltip, click it to open it, or Shift-click
it to link it into your chat box. Clicking a link doesn't reply to or
dismiss the toast.

**Grouping:** if someone sends another message while their toast is still
up, that toast updates instead of a new one appearing. It moves back to the
top, shows a count like **Bob (3)**, shows their newest message, and starts
its timer over. Hover it to read their recent messages (the last 10). Guild
and officer messages are grouped separately. Untick **Group messages from
one person** on the **General** tab of `/gt` to give every message its own
toast.

### Unread counter

A small counter at the start of the stack shows how many guild messages
came in since you last looked: **3 unread guild messages**. It sits above
the first toast, or below it if you stack toasts upward. It matches your
theme and font, and only appears when something is unread.

- **Left-click** opens guild chat and marks everything read. If
  [Whisper Messenger](https://www.curseforge.com/wow/addons/whisper-messenger)
  is installed, it opens the messenger window instead. Whisper Messenger
  doesn't let other addons pick a conversation, so choose **Groups → Guild**
  there.
- **Right-click** (or `/gt read`) marks everything read without opening
  anything.
- Sending a guild message yourself also marks everything read.
- Messages keep counting while toasts are hidden in combat. With **Hide
  during combat** on, the counter hides too, then comes back after combat
  with everything you missed.
- **Shift-drag** it to move the whole stack.

Turn it off with **Show unread counter** on the **Counter** tab of `/gt`.
Untick **Open in Whisper Messenger** there to always use regular guild chat.

### Moving the toasts

- **Shift-drag** any toast, or
- type `/gt unlock` (or click **Move toasts** in settings) and drag the
  green box. The box has two buttons: **Center** puts the toasts in the
  middle of the screen left-to-right, at the same height, and **Done**
  locks them again (same as `/gt lock`).

The position is saved. `/gt center` centers the toasts without unlocking
them, and `/gt reset` puts them back in the default spot near the top of
the screen.

### Themes and fonts

Open `/gt` and go to the **Look** tab. Click **<** or **>** to switch,
and **Test** to see a sample toast. Toasts already on screen change right
away.

| Theme | Look |
| --- | --- |
| **Minimal** (default) | Flat dark panel, thin black border, a colored strip in the chat's color |
| **Classic WoW** | The classic tooltip: navy panel, silver tooltip border |
| **WoW Forever** | Classic art with a modern finish: warm dark panel, gold trim, a thin gold line under the name |

- **Font:** Friz Quadrata (the game's default), Arial Narrow, Skurri,
  Morpheus, plus every font from **LibSharedMedia** if one of your other
  addons includes it.
- **Name size** (8–24) and **Message size** (8–20) are separate. Toasts grow
  taller to fit bigger text.

You can also type `/gt theme forever` or `/gt font arial`. Names can be
shortened, and leaving the name off lists the options.

### Changing the sound

Open `/gt` and go to the **Sound** tab. Click **<** or **>** on the
**Sound** row to cycle through sounds (each one plays as you pick it), or
**Play** to hear the current one. The list includes:

- **None**, to turn the sound off.
- Built-in game sounds: Whisper (default), Battle.net toast, Map ping,
  Ready check, Raid warning, Party invite.
- Every sound from **LibSharedMedia**, if any of your other addons include it
  (many popular ones do).
- **Custom:** type a game sound ID or a sound file path into the
  **Your own sound** box and press **Use** (or Enter).

The **Volume channel** row picks which volume slider the sound follows
(Master, SFX, Dialog, Ambience, Music).

For your own sound file, put it in a folder of its own, like
`Interface\AddOns\MySounds\ping.ogg` (not inside the GuildToast folder,
which updates replace), restart the game so it sees the new file, then enter
that path as the custom sound.

### Commands

| Command | What it does |
| --- | --- |
| `/gt` | Open or close the settings window (also in the minimap addon menu) |
| `/gt test` | Show a sample toast |
| `/gt unlock` / `/gt lock` | Show / hide the draggable anchor |
| `/gt reset` | Reset the position |
| `/gt center` | Center the toasts left-to-right, keeping their height |
| `/gt read` | Mark guild chat as read (clears the unread counter) |
| `/gt theme <name>` | Switch theme: `minimal`, `classic` or `forever` |
| `/gt font <name>` | Switch font, e.g. `arial`, `morpheus` (no name lists them) |
| `/gt sound` | Show the current sound |
| `/gt sound <ID or file path>` | Use a custom sound |
| `/gt sound off` / `/gt sound on` | Mute / unmute |

`/guildtoast` works the same as `/gt`.

## Settings

Type `/gt` (or click GuildToast in the minimap addon menu). The window has
four tabs, and three buttons along the bottom that are always there:
**Move toasts**, **Reset position** and **Test toast**. Settings are saved
for your whole account.

**General:** which messages pop up, and for how long.

| Setting | Default | What it does |
| --- | --- | --- |
| Show toasts for guild chat | On | Turn all toasts on or off |
| Include officer chat | Off | Also toast officer chat (left-click replies with `/o`) |
| Show my own messages | Off | Toast your own guild messages too |
| Group messages from one person | On | A new message from someone with a toast up updates that toast |
| Hide during combat | Off | No toasts (or counter) while you're in combat |
| Seconds on screen | 6 | 2–30 seconds |
| Max toasts at once | 4 | 1–10; the oldest goes first |

**Look:** style, then size and layout.

| Setting | Default | What it does |
| --- | --- | --- |
| Theme | Minimal | See [Themes and fonts](#themes-and-fonts) |
| Font | Friz Quadrata | Any built-in or LibSharedMedia font |
| Show class icons | On | Sender's class icon on toasts instead of a chat bubble |
| Toast width | 300 | 200–600 pixels |
| Name size / Message size | 12 / 11 | 8–24 / 8–20 |
| Scale | 1.0 | 0.5–2.0 |
| Stack new toasts upward | Off | Grow the stack up instead of down |

**Sound:** see [Changing the sound](#changing-the-sound).

| Setting | Default | What it does |
| --- | --- | --- |
| Sound | Whisper | The notification sound; **None** turns it off |
| Volume channel | Master | Which volume slider the sound follows |
| Your own sound | — | A sound ID or file path, used when you press **Use** |

**Counter:** see [Unread counter](#unread-counter).

| Setting | Default | What it does |
| --- | --- | --- |
| Show unread counter | On | Count unread guild messages at the start of the stack |
| Open in Whisper Messenger | On | Clicking the counter opens Whisper Messenger (greyed out if it isn't installed) |

The Counter tab also has a **Mark all as read** button.

## Troubleshooting

- **Nothing pops up:** check **Show toasts for guild chat** and **Hide
  during combat** on the **General** tab of `/gt`.
  Your own messages are hidden unless **Show my own messages** is on, so
  test with `/gt test` or have a guildmate say something.
- **Toasts are off screen:** type `/gt reset`.
- **Two toasts for every message:** another addon or aura is also showing
  guild chat popups. Turn one of them off.
- **No class color or class icon:** in some restricted content the game
  hides chat details from addons. GuildToast still shows the message, with
  a plain name and a chat bubble.
- **Custom sound doesn't play:** the file path must be inside the game's
  `Interface` folder, and the game must be restarted after adding a new file.

## Running the tests

`tests/run_tests.lua` runs the addon against a small fake WoW API, outside
the game. It needs LuaJIT or Lua 5.1 (the Lua version WoW uses):

```bash
luajit tests/run_tests.lua
```

It covers the addon's logic (toasts, sounds, themes, fonts, the unread
counter, class icons, click actions, links, grouping, width), not how
things look in game.

## Releasing

Add a `## vX.Y.Z` section to the top of [CHANGELOG.md](CHANGELOG.md) and
commit it; that section becomes the release notes WowUp shows as the
changelog. Then tag and push, and the workflow builds the zip and publishes
the release (it stops if the changelog section is missing):

```bash
git tag v1.1.0
git push origin v1.1.0
```
