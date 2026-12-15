-- Runs GuildToast against a small fake WoW API, outside the game.
-- Usage (from the repo root):  luajit tests/run_tests.lua
-- Needs Lua 5.1 or LuaJIT, the Lua version WoW uses.

local addonPath = arg[1] or "GuildToast.lua"

---------------------------------------------------------------------------
-- Fake frames
---------------------------------------------------------------------------

local frames = {}
local now = 0
local sounds, lastSound = 0, nil
local opened = {}
local shift = false

-- Stand-in for a value the game hides from addons: any comparison or
-- string use of it errors, like the real thing.
local SECRET = setmetatable({}, {
  __tostring = function() return "<secret>" end,
  __eq = function() error("compared a secret") end,
  __concat = function() error("concatenated a secret") end,
  __len = function() error("length of a secret") end,
})

local Methods = {}

local function newObj(kind)
  local o = { _kind = kind, _scripts = {}, _points = {}, _alpha = 1, _mouse = false, _checked = false, _shown = true }
  return setmetatable(o, { __index = function(t, k)
    local m = Methods[k]
    if m then return m end
    -- Any other widget method is a harmless no-op; plain fields stay nil.
    if type(k) == "string" and k:match("^%u") then return function() end end
    return nil
  end })
end

function Methods.SetScript(self, n, f) self._scripts[n] = f end
function Methods.GetScript(self, n) return self._scripts[n] end
function Methods.Show(self) self._shown = true; if self._scripts.OnShow then self._scripts.OnShow(self) end end
function Methods.Hide(self) self._shown = false end
function Methods.SetShown(self, s) if s then self:Show() else self:Hide() end end
function Methods.IsShown(self) return self._shown end
function Methods.SetAlpha(self, a) self._alpha = a end
function Methods.GetAlpha(self) return self._alpha end
function Methods.IsMouseOver(self) return self._mouse end
function Methods.SetPoint(self, ...) self._points[#self._points + 1] = { ... } end
function Methods.ClearAllPoints(self) self._points = {} end
function Methods.GetPoint(self, i)
  local p = self._points[i or 1]
  if p then return p[1], p[2], p[3], p[4], p[5] end
end
function Methods.SetText(self, t) self._text = t end
function Methods.GetText(self) return self._text end
function Methods.SetChecked(self, c) self._checked = c end
function Methods.GetChecked(self) return self._checked end
function Methods.GetFrameLevel() return 1 end
function Methods.RegisterEvent(self, e) rawset(self, "_events", rawget(self, "_events") or {}); self._events[e] = true end
function Methods.UnregisterEvent(self, e) self._events[e] = nil end
function Methods.CreateTexture() return newObj("Texture") end
function Methods.CreateFontString() return newObj("FontString") end
function Methods.SetFont(self, path, size)
  if path:find("BAD") then return false end -- a font file the game can't load
  self._font = { path, size }
  return true
end
function Methods.SetBackdrop(self, b) self._backdrop = b end
function Methods.SetBackdropBorderColor(self, r, g, b, a) self._border = { r, g, b, a } end
function Methods.SetSize(self, w, h) self._w, self._h = w, h end
function Methods.SetHeight(self, h) self._h = h end
function Methods.GetHeight(self) return self._h end
function Methods.SetTexture(self, path) self._texture = path; self._atlas = nil end
function Methods.SetAtlas(self, name) self._atlas = name; self._texture = nil; self._coords = nil end
function Methods.SetTexCoord(self, ...) self._coords = { ... } end
function Methods.SetHyperlinksEnabled(self, on) self._links = on end
function Methods.Disable(self) self._disabled = true end
function Methods.GetTop(self) return self._top end
function Methods.SetTextColor(self, r, g, b) self._color = { r, g, b } end

---------------------------------------------------------------------------
-- Fake game API
---------------------------------------------------------------------------

function CreateFrame(kind, name, parent, template)
  local f = newObj(kind)
  f._name, f._parent, f._template = name, parent, template
  frames[#frames + 1] = f
  if name then _G[name] = f end
  return f
end

UIParent = newObj("Frame")
-- A tooltip that remembers its owner and lines, and can't show player links.
GameTooltip = newObj("GameTooltip")
GameTooltip._lines = {}
function GameTooltip.SetOwner(self, owner) self._owner = owner; self._lines = {}; self._link = nil end
function GameTooltip.SetText(self, text) self._lines = { text } end
function GameTooltip.AddLine(self, text) self._lines[#self._lines + 1] = text end
function GameTooltip.Show(self) self._shown = true end
function GameTooltip.Hide(self) self._shown = false; self._owner = nil end
function GameTooltip.IsOwned(self, f) return self._owner == f end
function GameTooltip.SetHyperlink(self, link)
  if link:find("^player:") then error("no tooltip for player links") end
  self._link = link
end
UISpecialFrames = {}
tinsert = table.insert
SlashCmdList = {}
ChatTypeInfo = { GUILD = { r = 0.25, g = 1, b = 0.25 }, OFFICER = { r = 0.25, g = 0.75, b = 0.25 } }
RAID_CLASS_COLORS = { MAGE = { r = 0.25, g = 0.78, b = 0.92 } }
CLASS_ICON_TCOORDS = { MAGE = { 0.25, 0.49609375, 0, 0.25 } }
local atlases = { ["classicon-mage"] = true }
C_Texture = { GetAtlasInfo = function(name) return atlases[name] and {} or nil end }
SOUNDKIT = { TELL_MESSAGE = 3081 }

function GetTime() return now end
function PlaySound(id, ch) sounds = sounds + 1; lastSound = { "kit", id, ch } end
function PlaySoundFile(path, ch) sounds = sounds + 1; lastSound = { "file", path, ch } end
function IsShiftKeyDown() return shift end
local ctrl = false
function IsControlKeyDown() return ctrl end
local invites, itemRefs = {}, {}
C_PartyInfo = { InviteUnit = function(name) invites[#invites + 1] = name end }
function SetItemRef(link) itemRefs[#itemRefs + 1] = link end
function InCombatLockdown() return false end
function ChatFrame_OpenChat(cmd) opened[#opened + 1] = cmd end
function issecretvalue(v) return rawequal(v, SECRET) end
function Ambiguate(n) return (n:gsub("%-.*", "")) end
function UnitName() return "Me" end
function UnitGUID() return "Player-1-ME" end
function GetPlayerInfoByGUID(g)
  if rawequal(g, SECRET) or g == "" then error("bad guid") end
  return "Mage", "MAGE"
end

-- LibSharedMedia with a couple of extra sounds and fonts.
local lsmMedia = { sound = { "None", "Ding", "Bell" }, font = { "Friz Quadrata", "Expressway" } }
local function makeLibStub()
  return function()
    return {
      List = function(_, kind) return lsmMedia[kind] end,
      Fetch = function(_, kind, n)
        if kind == "font" then return "Fonts\\LSM\\" .. n .. ".ttf" end
        return "Sound\\" .. n .. ".ogg"
      end,
    }
  end
end
LibStub = makeLibStub()

-- Capture chat output so tests can read the addon's messages.
local said = {}
function print(...) said[#said + 1] = table.concat({ ... }, " ") end
local function lastSaid() return said[#said] or "" end

---------------------------------------------------------------------------
-- Test helpers
---------------------------------------------------------------------------

local passed = 0
local function check(cond, msg)
  if not cond then error("FAIL: " .. msg, 2) end
  passed = passed + 1
  io.write("ok - ", msg, "\n")
end

assert(loadfile(addonPath))("GuildToast", {})

local events
for _, f in ipairs(frames) do
  local ev = rawget(f, "_events")
  if ev and ev.CHAT_MSG_GUILD then events = f end
end
local function fire(ev, ...) events._scripts.OnEvent(events, ev, ...) end
local function chatArgs(text, sender, guid) return text, sender, "", "", "", "", 0, 0, "", 0, 1, guid end
local function guildMsg(text, sender, guid) fire("CHAT_MSG_GUILD", chatArgs(text, sender, guid)) end
local function officerMsg(text, sender, guid) fire("CHAT_MSG_OFFICER", chatArgs(text, sender, guid)) end

-- Toasts are the buttons with a chat-color strip.
local function toasts()
  local l = {}
  for _, f in ipairs(frames) do if rawget(f, "accent") then l[#l + 1] = f end end
  return l
end
local function shownToasts()
  local n = 0
  for _, t in ipairs(toasts()) do if t._shown then n = n + 1 end end
  return n
end
local function toastWith(text)
  for _, t in ipairs(toasts()) do if t._shown and rawequal(t.body._text, text) then return t end end
end
local function tick(dt)
  now = now + dt
  for _, f in ipairs(frames) do
    if f._shown and f._scripts.OnUpdate then f._scripts.OnUpdate(f, dt) end
  end
end
-- Let every toast time out, so none are left to group new messages into.
local function hideAllToasts()
  for _, t in ipairs(toasts()) do t._mouse = false end
  for _ = 1, 40 do tick(1) end
end
local function settingsButtons(filter)
  local l = {}
  for _, f in ipairs(frames) do
    if f._template == "UIPanelButtonTemplate" and f._scripts.OnClick and (not filter or filter(f._text)) then
      l[#l + 1] = f
    end
  end
  return l
end

---------------------------------------------------------------------------
-- Basics
---------------------------------------------------------------------------

fire("ADDON_LOADED", "GuildToast")
check(GuildToastDB and GuildToastDB.duration == 6, "defaults applied")

guildMsg("hello", "Bob-Realm", "Player-1-BOB")
check(shownToasts() == 1, "guild message shows a toast")
check(sounds == 1, "sound played")

guildMsg("me talking", "Me-Realm", "Player-1-ME")
check(shownToasts() == 1, "own message ignored by default")

officerMsg("secret plans", "Bob-Realm", "Player-1-BOB")
check(shownToasts() == 1, "officer chat ignored by default")

for i = 1, 6 do guildMsg("msg " .. i, "P" .. i .. "-Realm", "Player-1-P" .. i) end
check(shownToasts() == 4, "capped at 4 toasts")

guildMsg(SECRET, SECRET, SECRET)
check(shownToasts() == 4, "hidden (secret) chat values don't error")

tick(3); check(shownToasts() == 4, "still visible at 3s")
for _ = 1, 40 do tick(0.1) end
check(shownToasts() == 0, "toasts expire after 6s")

guildMsg("hover me", "Bob-Realm", "Player-1-BOB")
local t = toastWith("hover me")
t._mouse = true; for _ = 1, 100 do tick(0.1) end
check(t._shown, "hovered toast stays")
t._mouse = false; for _ = 1, 70 do tick(0.1) end
check(not t._shown, "toast leaves after hover ends")

guildMsg("reply me", "Bob-Realm", "Player-1-BOB")
t = toastWith("reply me")
t._scripts.OnClick(t, "LeftButton")
check(opened[#opened] == "/g " and not t._shown, "left-click opens /g and dismisses")

---------------------------------------------------------------------------
-- Commands, settings window, position
---------------------------------------------------------------------------

SlashCmdList.GUILDTOAST("unlock"); SlashCmdList.GUILDTOAST("lock")
SlashCmdList.GUILDTOAST("")
check(GuildToastConfig and GuildToastConfig._shown, "/gt opens settings")
SlashCmdList.GUILDTOAST("reset")
SlashCmdList.GUILDTOAST("test")
GuildToast_OnAddonCompartmentClick()
check(not GuildToastConfig._shown, "minimap addon menu toggles settings")

GuildToastAnchor:ClearAllPoints(); GuildToastAnchor:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 100, 200)
GuildToastAnchor._scripts.OnDragStop(GuildToastAnchor)
check(GuildToastDB.point == "BOTTOMLEFT" and GuildToastDB.x == 100, "dragging the anchor saves the position")

GuildToastDB.officer = true
officerMsg("officer stuff", "Bob-Realm", "Player-1-BOB")
t = toastWith("officer stuff")
check(t and t.chatCmd == "/o ", "officer toast replies with /o")
GuildToastDB.officer = false

---------------------------------------------------------------------------
-- Sounds
---------------------------------------------------------------------------

GuildToastDB.soundChoice, GuildToastDB.soundChannel = "kit:READY_CHECK", "SFX"
now = now + 5; guildMsg("ding", "Bob-Realm", "Player-1-BOB")
check(lastSound[1] == "kit" and lastSound[2] == 8960 and lastSound[3] == "SFX", "built-in sound on the chosen channel")

GuildToastDB.soundChoice = "lsm:Bell"; now = now + 5; guildMsg("ding", "Bob-Realm", "Player-1-BOB")
check(lastSound[1] == "file" and lastSound[2] == "Sound\\Bell.ogg", "LibSharedMedia sound")

SlashCmdList.GUILDTOAST("sound Interface\\AddOns\\My\\Ping.OGG")
check(GuildToastDB.soundChoice == "custom" and GuildToastDB.customSound == "Interface\\AddOns\\My\\Ping.OGG",
  "/gt sound sets a custom path, keeping its case")
check(lastSound[2] == "Interface\\AddOns\\My\\Ping.OGG", "custom sound plays as a preview")
SlashCmdList.GUILDTOAST("sound 12867")
check(lastSound[1] == "kit" and lastSound[2] == 12867, "custom sound ID")

SlashCmdList.GUILDTOAST("sound off")
local before = sounds
now = now + 5; guildMsg("quiet", "Bob-Realm", "Player-1-BOB")
check(sounds == before, "/gt sound off mutes")
SlashCmdList.GUILDTOAST("sound on")

GuildToastDB.soundChoice = "lsm:Missing"; LibStub = nil
now = now + 5; guildMsg("x", "Bob-Realm", "Player-1-BOB")
check(lastSound[2] == 3081, "missing sound falls back to the whisper sound")
LibStub = makeLibStub()

SlashCmdList.GUILDTOAST("")
local clicked = 0
for _, b in ipairs(settingsButtons(function(x) return x == ">" or x == "<" or x == "Play" or x == "Use" end)) do
  b._scripts.OnClick(b); clicked = clicked + 1
end
check(clicked >= 6, "picker, Play and Use buttons work (" .. clicked .. ")")

---------------------------------------------------------------------------
-- Dragging toasts
---------------------------------------------------------------------------

SlashCmdList.GUILDTOAST("lock")
guildMsg("drag me", "Bob-Realm", "Player-1-BOB")
local d = toastWith("drag me")
d._scripts.OnDragStart(d); check(not d.dragging, "plain drag does nothing while locked")
shift = true; d._scripts.OnDragStart(d); check(d.dragging, "Shift-drag starts moving")
GuildToastAnchor:ClearAllPoints(); GuildToastAnchor:SetPoint("LEFT", UIParent, "LEFT", 42, 7)
d._scripts.OnDragStop(d)
check(GuildToastDB.point == "LEFT" and GuildToastDB.x == 42, "Shift-drag saves the position")
local opens = #opened; d._scripts.OnClick(d, "LeftButton")
check(#opened == opens and d._shown, "letting go after a drag isn't a click")
shift = false

---------------------------------------------------------------------------
-- Themes and fonts
---------------------------------------------------------------------------

local all = toasts()
check(GuildToastDB.theme == "minimal", "default theme is Minimal")
check(all[1]._backdrop.edgeFile:find("WHITE8X8") and all[1].accent._shown and not all[1].divider._shown,
  "Minimal: flat border and color strip, no divider")
check(all[1].title._font[1] == "Fonts\\FRIZQT__.TTF" and all[1].title._font[2] == 12 and all[1].body._font[2] == 11,
  "default font and sizes")
local h0 = all[1]._h

SlashCmdList.GUILDTOAST("theme forever")
check(GuildToastDB.theme == "forever", "/gt theme forever")
for _, x in ipairs(toasts()) do
  assert(x._backdrop.edgeFile:find("Tooltip") and x._border[1] == 0.85 and x.divider._shown and not x.accent._shown)
end
check(true, "WoW Forever theme reaches every toast, spares included")
SlashCmdList.GUILDTOAST("theme Classic WoW"); check(GuildToastDB.theme == "classic", "/gt theme by display name")
SlashCmdList.GUILDTOAST("theme clas"); check(GuildToastDB.theme == "classic", "/gt theme by short name")
SlashCmdList.GUILDTOAST("theme bogus")
check(GuildToastDB.theme == "classic" and lastSaid():find("No theme"), "unknown theme is rejected")

SlashCmdList.GUILDTOAST("font arial")
check(GuildToastDB.font == "Fonts\\ARIALN.TTF" and toasts()[1].title._font[1] == "Fonts\\ARIALN.TTF", "/gt font arial")
SlashCmdList.GUILDTOAST("font expressway")
check(GuildToastDB.font == "lsm:Expressway" and toasts()[1].body._font[1] == "Fonts\\LSM\\Expressway.ttf",
  "LibSharedMedia font")
GuildToastDB.font = "Fonts\\BAD.TTF"; SlashCmdList.GUILDTOAST("theme minimal")
check(toasts()[1].title._font[1] == "Fonts\\FRIZQT__.TTF", "unusable font falls back to Friz Quadrata")

GuildToastDB.nameSize, GuildToastDB.messageSize = 20, 16
SlashCmdList.GUILDTOAST("theme minimal")
local big = toasts()[1]
check(big._h > h0 and big.title._font[2] == 20 and big.body._font[2] == 16,
  "bigger text makes taller toasts (" .. h0 .. " -> " .. big._h .. ")")
check(GuildToastAnchor._h == big._h, "anchor matches toast height")
GuildToastDB.nameSize, GuildToastDB.messageSize, GuildToastDB.font = 12, 11, "Fonts\\FRIZQT__.TTF"
SlashCmdList.GUILDTOAST("theme minimal")

GuildToastConfig:Hide(); SlashCmdList.GUILDTOAST("")
local n = 0
for _, b in ipairs(settingsButtons(function(x) return x ~= "Close" end)) do b._scripts.OnClick(b); n = n + 1 end
check(n >= 18, "every settings button works (" .. n .. ")")

---------------------------------------------------------------------------
-- Unread counter
---------------------------------------------------------------------------

local B = GuildToastUnread
SlashCmdList.GUILDTOAST("lock"); SlashCmdList.GUILDTOAST("read")
check(not B._shown, "counter hidden at 0 unread")
guildMsg("one", "Bob-Realm", "Player-1-BOB")
check(B._shown and B.text._text == "1 unread guild message", "1 message, singular")
guildMsg("two", "Al-Realm", "Player-1-AL"); guildMsg("three", "Al-Realm", "Player-1-AL")
check(B.text._text == "3 unread guild messages", "counts up")
local p1, rel, p2 = B:GetPoint(1)
check(p1 == "BOTTOMLEFT" and rel == GuildToastAnchor and p2 == "TOPLEFT", "sits above the stack")
guildMsg("me", "Me-Realm", "Player-1-ME")
check(not B._shown, "your own guild message marks read")

guildMsg("a", "Bob-Realm", "Player-1-BOB")
B._scripts.OnClick(B, "RightButton"); check(not B._shown, "right-click marks read")
guildMsg("a", "Bob-Realm", "Player-1-BOB"); before = #opened
B._scripts.OnClick(B, "LeftButton")
check(#opened == before + 1 and opened[#opened] == "/g " and not B._shown, "left-click opens /g and marks read")

local wmCalls = 0
SlashCmdList.WHISPERMESSENGER = function() wmCalls = wmCalls + 1 end
guildMsg("a", "Bob-Realm", "Player-1-BOB"); before = #opened
B._scripts.OnClick(B, "LeftButton")
check(wmCalls == 1 and #opened == before, "opens Whisper Messenger instead of chat")
CreateFrame("Frame", "WhisperMessengerWindow"):Show()
guildMsg("a", "Bob-Realm", "Player-1-BOB"); B._scripts.OnClick(B, "LeftButton")
check(wmCalls == 1, "doesn't toggle Whisper Messenger closed when it's open")
WhisperMessengerWindow:Hide()
guildMsg("a", "Bob-Realm", "Player-1-BOB"); B._scripts.OnClick(B, "LeftButton")
check(wmCalls == 2, "reopens Whisper Messenger when it's hidden")
GuildToastDB.openInWM = false
guildMsg("a", "Bob-Realm", "Player-1-BOB"); before = #opened; B._scripts.OnClick(B, "LeftButton")
check(wmCalls == 2 and #opened == before + 1, "setting off -> plain guild chat")
GuildToastDB.openInWM = true; SlashCmdList.WHISPERMESSENGER = nil

GuildToastDB.hideInCombat = true
guildMsg("pre", "Bob-Realm", "Player-1-BOB")
fire("PLAYER_REGEN_DISABLED")
check(not B._shown, "counter hidden in combat")
hideAllToasts()
guildMsg("c1", "Bob-Realm", "Player-1-BOB"); guildMsg("c2", "Bob-Realm", "Player-1-BOB")
check(shownToasts() == 0 and not B._shown, "no toasts or counter during combat")
fire("PLAYER_REGEN_ENABLED")
check(B._shown and B.text._text == "3 unread guild messages", "counter returns after combat with what was missed")
GuildToastDB.hideInCombat = false
fire("PLAYER_REGEN_DISABLED"); check(B._shown, "counter stays in combat when Hide during combat is off")
fire("PLAYER_REGEN_ENABLED")

GuildToastDB.showUnread = false; SlashCmdList.GUILDTOAST("theme minimal")
check(not B._shown, "Show unread counter off hides it")
GuildToastDB.showUnread, GuildToastDB.growUp = true, true; SlashCmdList.GUILDTOAST("theme classic")
p1, rel, p2 = B:GetPoint(1)
check(B._shown and p1 == "TOPLEFT" and p2 == "BOTTOMLEFT", "stacking upward puts it below the stack")
check(B._backdrop.edgeFile:find("Tooltip"), "counter follows the theme")
GuildToastDB.growUp = false
SlashCmdList.GUILDTOAST("read"); check(not B._shown, "/gt read")
SlashCmdList.GUILDTOAST("unlock")
check(B._shown and B.text._text == "Unread counter", "sample counter while moving")
SlashCmdList.GUILDTOAST("lock"); check(not B._shown, "sample hidden after locking")
GuildToastDB.enabled = false; guildMsg("x", "Bob-Realm", "Player-1-BOB")
check(not B._shown, "turned-off addon doesn't count")
GuildToastDB.enabled = true

guildMsg("d", "Bob-Realm", "Player-1-BOB"); shift = true
B._scripts.OnDragStart(B)
GuildToastAnchor:ClearAllPoints(); GuildToastAnchor:SetPoint("RIGHT", UIParent, "RIGHT", -50, 10)
B._scripts.OnDragStop(B)
check(GuildToastDB.point == "RIGHT", "Shift-drag on the counter moves the stack")
B._scripts.OnClick(B, "LeftButton"); check(B._shown, "letting go after a drag isn't a click")
shift = false
SlashCmdList.GUILDTOAST("read"); SlashCmdList.GUILDTOAST("theme minimal")

---------------------------------------------------------------------------
-- Class icons
---------------------------------------------------------------------------

hideAllToasts()
guildMsg("icon test", "Bob-Realm", "Player-1-BOB")
t = toastWith("icon test")
check(t.icon._atlas == "classicon-mage", "class icon from the modern atlas")

local savedCT = C_Texture; C_Texture = nil
guildMsg("sheet test", "Cid-Realm", "Player-1-CID")
t = toastWith("sheet test")
check(t.icon._texture:find("UI%-CHARACTERCREATE%-CLASSES") and t.icon._coords[1] == 0.25,
  "falls back to the class icon sheet")
C_Texture = savedCT

guildMsg("no class", "Al-Realm", nil)
t = toastWith("no class")
check(t.icon._texture:find("ChatInvite") and t.icon._coords[1] == 0 and t.icon._coords[2] == 1,
  "unknown class -> chat bubble, with cropping reset on a reused toast")

guildMsg(SECRET, SECRET, SECRET)
t = toastWith(SECRET)
check(t and t.icon._texture:find("ChatInvite"), "hidden (secret) sender -> chat bubble")

local mageCoords = CLASS_ICON_TCOORDS.MAGE
CLASS_ICON_TCOORDS.MAGE = nil; C_Texture = nil
guildMsg("no icon for class", "Dee-Realm", "Player-1-DEE")
check(toastWith("no icon for class").icon._texture:find("ChatInvite"), "class with no icon -> chat bubble")
CLASS_ICON_TCOORDS.MAGE = mageCoords; C_Texture = savedCT

hideAllToasts()
guildMsg("toggle me", "Bob-Realm", "Player-1-BOB")
t = toastWith("toggle me")
check(t.icon._atlas == "classicon-mage", "class icon before toggling")
GuildToastConfig:Hide(); SlashCmdList.GUILDTOAST("")
-- Find the "Show class icons" checkbox by clicking each one off until that
-- setting changes, then put every other setting back.
local snapshot = {}
for k, v in pairs(GuildToastDB) do snapshot[k] = v end
local cb
for _, f in ipairs(frames) do
  if f._kind == "CheckButton" and f._scripts.OnClick then
    f._checked = false; f._scripts.OnClick(f)
    if GuildToastDB.classIcons == false then cb = f; break end
  end
end
for k, v in pairs(snapshot) do
  if k ~= "classIcons" then GuildToastDB[k] = v end
end
GuildToastConfig.Refresh()
check(cb and GuildToastDB.classIcons == false, "Show class icons checkbox turns it off")
check(t.icon._texture and t.icon._texture:find("ChatInvite"), "toast on screen switches to the chat bubble")
cb._checked = true; cb._scripts.OnClick(cb)
check(GuildToastDB.classIcons and t.icon._atlas == "classicon-mage", "and back to the class icon")

---------------------------------------------------------------------------
-- Toast width
---------------------------------------------------------------------------

hideAllToasts()
GuildToastDB.width = 420; SlashCmdList.GUILDTOAST("theme minimal")
guildMsg("wide", "Bob-Realm", "Player-1-BOB")
check(toastWith("wide")._w == 420 and GuildToastAnchor._w == 420, "toast width setting resizes toasts and anchor")
for _, x in ipairs(toasts()) do assert(x._w == 420) end
check(true, "spare toasts resized too")
GuildToastDB.width = 300; SlashCmdList.GUILDTOAST("theme minimal")

---------------------------------------------------------------------------
-- Click actions
---------------------------------------------------------------------------

hideAllToasts()
guildMsg("whisper me", "Bob-Realm", "Player-1-BOB")
t = toastWith("whisper me")
shift = true; t._scripts.OnClick(t, "LeftButton"); shift = false
check(opened[#opened] == "/w Bob-Realm " and not t._shown, "Shift-click whispers the sender (with realm)")

guildMsg("invite me", "Bob-Realm", "Player-1-BOB")
t = toastWith("invite me")
ctrl = true; t._scripts.OnClick(t, "LeftButton"); ctrl = false
check(invites[#invites] == "Bob-Realm" and not t._shown, "Ctrl-click invites the sender")

guildMsg(SECRET, SECRET, SECRET)
t = toastWith(SECRET); before = #opened
shift = true; t._scripts.OnClick(t, "LeftButton"); shift = false
check(opened[#opened] == "/g " and #opened == before + 1, "hidden sender: Shift-click just replies in guild")

guildMsg("tooltip", "Bob-Realm", "Player-1-BOB")
t = toastWith("tooltip"); t._scripts.OnEnter(t)
local tipText = table.concat(GameTooltip._lines, "\n")
check(tipText:find("Shift%-click: whisper") and tipText:find("Ctrl%-click: invite"), "tooltip lists the new clicks")
t._scripts.OnLeave(t)

---------------------------------------------------------------------------
-- Links
---------------------------------------------------------------------------

hideAllToasts()
local itemLink = "item:19019::::::::60"
guildMsg("look at [Thunderfury]", "Bob-Realm", "Player-1-BOB")
t = toastWith("look at [Thunderfury]")
check(t._links == true, "links are enabled on toasts")
t._scripts.OnHyperlinkEnter(t, itemLink, "[Thunderfury]")
check(GameTooltip._link == itemLink and GameTooltip._shown, "hovering a link shows its tooltip")
t._scripts.OnHyperlinkClick(t, itemLink, "[Thunderfury]", "LeftButton")
before = #opened
t._scripts.OnClick(t, "LeftButton")
check(itemRefs[#itemRefs] == itemLink, "clicking a link opens it like in chat")
check(t._shown and #opened == before, "clicking a link doesn't also reply or dismiss")
t._mouse = true
t._scripts.OnHyperlinkLeave(t)
check(t.overLink == nil and GameTooltip._lines[1] == "look at [Thunderfury]", "leaving the link brings back the message tooltip")
t._mouse = false
t._scripts.OnHyperlinkEnter(t, "player:Bob", "[Bob]")
check(not GameTooltip._shown, "links without a tooltip don't error")
t._scripts.OnHyperlinkLeave(t)

---------------------------------------------------------------------------
-- Grouping
---------------------------------------------------------------------------

hideAllToasts()
guildMsg("first", "Bob-Realm", "Player-1-BOB")
guildMsg("second", "Bob-Realm", "Player-1-BOB")
guildMsg("third", "Bob-Realm", "Player-1-BOB")
check(shownToasts() == 1, "three messages from one person -> one toast")
t = toastWith("third")
check(t and t.title._text == "Bob  |cff999999(3)|r", "grouped toast shows a count")
check(#t.messages == 3 and t.messages[1] == "first", "grouped toast keeps the messages")
t._scripts.OnEnter(t)
check(GameTooltip._lines[1] == "first" and GameTooltip._lines[3] == "third", "hover lists every grouped message")
t._scripts.OnLeave(t)

guildMsg("from al", "Al-Realm", "Player-1-AL")
check(shownToasts() == 2, "someone else gets their own toast")
guildMsg("fourth", "Bob-Realm", "Player-1-BOB")
local pt, _, _, _, py = t:GetPoint(1)
check(shownToasts() == 2 and pt == "TOP" and py == 0, "grouped toast moves back to the top")
local al = toastWith("from al"); local _, _, _, _, ay = al:GetPoint(1)
check(ay < 0, "the other toast moves down")

tick(5); guildMsg("fifth", "Bob-Realm", "Player-1-BOB"); tick(3)
check(t._shown and t.title._text:find("%(5%)"), "a new message restarts the grouped toast's timer")

for i = 6, 14 do guildMsg("m" .. i, "Bob-Realm", "Player-1-BOB") end
check(#t.messages == 10 and t.messages[10] == "m14" and t.title._text:find("%(14%)"),
  "keeps the last 10 messages but counts them all")

GuildToastDB.officer = true
officerMsg("officer line", "Bob-Realm", "Player-1-BOB")
check(toastWith("officer line") ~= t, "officer chat isn't grouped with guild chat")
GuildToastDB.officer = false

hideAllToasts()
GuildToastDB.groupMessages = false
guildMsg("a1", "Bob-Realm", "Player-1-BOB"); guildMsg("a2", "Bob-Realm", "Player-1-BOB")
check(shownToasts() == 2, "grouping off -> separate toasts")
GuildToastDB.groupMessages = true

hideAllToasts()
guildMsg(SECRET, SECRET, SECRET); guildMsg(SECRET, SECRET, SECRET)
check(shownToasts() == 2, "hidden senders are never grouped")

---------------------------------------------------------------------------
-- Settings window layout
---------------------------------------------------------------------------

local C = GuildToastConfig
if C._shown then C:Hide() end
SlashCmdList.GUILDTOAST("")
check(C._shown and C.selectedTab == "general" and C.pages.general._shown and not C.pages.sound._shown,
  "settings open on the General tab")
C.tabs.sound._scripts.OnClick(C.tabs.sound)
check(C.pages.sound._shown and not C.pages.general._shown and C.tabs.sound.underline._shown
  and not C.tabs.general.underline._shown, "clicking a tab shows only that page")
for _, key in ipairs({ "general", "look", "sound", "counter" }) do
  C.tabs[key]._scripts.OnClick(C.tabs[key])
  assert(C.pages[key]._shown)
end
check(true, "all four tabs open")

-- Controls live on their tab's page.
local function pageButtons(page, text)
  local l = {}
  for _, f in ipairs(frames) do
    if f._parent == page and f._kind == "Button" and f._text == text then l[#l + 1] = f end
  end
  return l
end
check(#pageButtons(C.pages.look, "Test") == 2, "theme and font pickers are on Look")
check(#pageButtons(C.pages.sound, "Play") == 2 and #pageButtons(C.pages.sound, "Use") == 1, "sound controls are on Sound")

-- "None" in the sound picker replaces the old on/off checkbox.
GuildToastDB.sound, GuildToastDB.soundChoice = true, "kit:TELL_MESSAGE"
C.Refresh()
local soundPrev = pageButtons(C.pages.sound, "<")[1]
local soundNext = pageButtons(C.pages.sound, ">")[1]
before = sounds
soundPrev._scripts.OnClick(soundPrev)
check(GuildToastDB.sound == false and sounds == before, "picking None turns the sound off, silently")
hideAllToasts(); before = sounds
now = now + 5; guildMsg("silent", "Bob-Realm", "Player-1-BOB")
check(sounds == before, "no sound plays with None picked")
soundNext._scripts.OnClick(soundNext)
check(GuildToastDB.sound == true and GuildToastDB.soundChoice == "kit:TELL_MESSAGE" and sounds == before + 1,
  "picking a sound turns it back on and previews it")

-- Counter tab
local markRead = pageButtons(C.pages.counter, "Mark all as read")[1]
guildMsg("unread", "Al-Realm", "Player-1-AL")
check(GuildToastUnread._shown, "counter showing before Mark all as read")
markRead._scripts.OnClick(markRead)
check(not GuildToastUnread._shown, "Mark all as read clears the counter")
local wmBox
for _, f in ipairs(frames) do
  if f._kind == "CheckButton" and f._parent == C.pages.counter and f._disabled then wmBox = f end
end
check(wmBox ~= nil, "Whisper Messenger option is greyed out when it isn't installed")

-- Close button and footer
local closeBtn = pageButtons(C, "x")[1]
closeBtn._scripts.OnClick(closeBtn)
check(not C._shown, "x closes the window")
check(#pageButtons(C, "Move toasts") == 1 and #pageButtons(C, "Reset position") == 1 and #pageButtons(C, "Test toast") == 1,
  "footer has Move, Reset position and Test toast")

---------------------------------------------------------------------------
-- Centering
---------------------------------------------------------------------------

local function boxButton(text)
  for _, f in ipairs(frames) do
    if f._kind == "Button" and f._text == text and f._parent and f._parent._parent == GuildToastAnchor then return f end
  end
end
local centerBtn, doneBtn = boxButton("Center"), boxButton("Done")
check(centerBtn and doneBtn, "the move box has Center and Done buttons")

SlashCmdList.GUILDTOAST("unlock")
local moveBox = centerBtn._parent
check(moveBox._shown, "move box shows when unlocked")
GuildToastAnchor:ClearAllPoints(); GuildToastAnchor:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 37, -120)
GuildToastAnchor._top = 650
centerBtn._scripts.OnClick(centerBtn)
local cp, crel, crp, cx, cy = GuildToastAnchor:GetPoint(1)
check(cp == "TOP" and crel == UIParent and crp == "BOTTOM" and cx == 0 and cy == 650,
  "Center centers it left-to-right at the same height")
check(GuildToastDB.point == "TOP" and GuildToastDB.relPoint == "BOTTOM" and GuildToastDB.x == 0 and GuildToastDB.y == 650,
  "centered position is saved")
doneBtn._scripts.OnClick(doneBtn)
check(not moveBox._shown and lastSaid():find("Anchor locked"), "Done locks the toasts again")

GuildToastAnchor:ClearAllPoints(); GuildToastAnchor:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 500, -40)
GuildToastAnchor._top = 720
SlashCmdList.GUILDTOAST("center")
check(GuildToastDB.x == 0 and GuildToastDB.y == 720 and lastSaid():find("centered"), "/gt center works while locked")

GuildToastAnchor._top = nil
SlashCmdList.GUILDTOAST("center")
check(GuildToastDB.y == 720, "no position yet -> nothing changes")

-- Logging in again puts it back where it was centered.
GuildToastAnchor:ClearAllPoints()
fire("ADDON_LOADED", "GuildToast")
cp, crel, crp, cx, cy = GuildToastAnchor:GetPoint(1)
check(cp == "TOP" and crp == "BOTTOM" and cx == 0 and cy == 720, "centered position is restored on login")

io.write(("ALL %d TESTS PASSED\n"):format(passed))
