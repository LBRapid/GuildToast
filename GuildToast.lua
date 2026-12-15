-- GuildToast: small, movable toast notifications for guild chat.
-- /gt          open settings
-- /gt unlock   show the anchor so you can drag it (then /gt lock)
-- /gt test     show a sample toast

local ADDON_NAME = ...

local DEFAULTS = {
    enabled      = true,
    point        = "TOP",
    relPoint     = "TOP",
    x            = 0,
    y            = -180,
    duration     = 6,      -- seconds a toast stays up
    maxToasts    = 4,      -- toasts on screen at once
    scale        = 1.0,
    growUp       = false,  -- stack new toasts upward instead of downward
    sound        = true,
    soundChoice  = "kit:TELL_MESSAGE", -- see BUILTIN_SOUNDS, "lsm:<name>", or "custom"
    soundChannel = "Master",
    customSound  = "",     -- sound kit ID or file path, used when soundChoice = "custom"
    officer      = false,  -- also toast officer chat
    showOwn      = false,  -- toast your own guild messages
    hideInCombat = false,
    theme        = "minimal", -- see THEMES
    font         = "Fonts\\FRIZQT__.TTF", -- see BUILTIN_FONTS, or "lsm:<name>"
    nameSize     = 12,
    messageSize  = 11,
    showUnread   = true,   -- unread guild message counter at the start of the stack
    openInWM     = true,   -- clicking the counter opens Whisper Messenger if installed
    classIcons   = true,   -- sender's class icon on toasts instead of the chat bubble
    width        = 300,    -- toast width in pixels
    groupMessages = true,  -- a new message from someone with a toast up updates that toast
}

local SPACING       = 6
local MAX_GROUPED   = 10   -- messages kept per grouped toast (shown on hover)
local FADE_IN       = 0.15
local FADE_OUT      = 0.6
local ICON          = "Interface\\FriendsFrame\\UI-Toast-ChatInviteIcon"

local db
local unlocked = false
local active, pool = {}, {}
local unread = 0       -- guild messages since you last read guild chat
local inCombat = false -- tracked from events; InCombatLockdown() lags PLAYER_REGEN_DISABLED
local lastSound = -math.huge

---------------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------------

-- Midnight-era clients can hand addons "secret" values (e.g. chat during
-- restricted content). Secrets can be displayed but not compared or edited.
local function IsSecret(v)
    return issecretvalue ~= nil and issecretvalue(v) == true
end

local function Print(msg)
    print("|cff40ff40GuildToast|r: " .. msg)
end

local function ChatColor(chatType)
    local info = ChatTypeInfo and ChatTypeInfo[chatType]
    if info and info.r then return info.r, info.g, info.b end
    if chatType == "OFFICER" then return 0.25, 0.75, 0.25 end
    return 0.25, 1, 0.25
end

-- The sender's class ("MAGE", "WARRIOR", ...), or nil when it can't be told.
local function ClassFromGUID(guid)
    if not guid or IsSecret(guid) or not GetPlayerInfoByGUID then return end
    local ok, _, classFile = pcall(GetPlayerInfoByGUID, guid)
    if not ok or type(classFile) ~= "string" or IsSecret(classFile) or classFile == "" then return end
    return classFile
end

local function ClassColor(classFile)
    if not classFile then return end
    local c = (C_ClassColor and C_ClassColor.GetClassColor and C_ClassColor.GetClassColor(classFile))
        or (RAID_CLASS_COLORS and RAID_CLASS_COLORS[classFile])
    if c then return c.r, c.g, c.b end
end

-- Older clients only have the class icons as one sheet, cut up by
-- CLASS_ICON_TCOORDS; the modern client also has a crisper atlas per class.
local CLASS_ICON_SHEET = "Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES"

-- Shows the class icon on a texture, or the chat bubble when the class is
-- unknown, the option is off, or the client has no icon for that class.
local function SetToastIcon(tex, classFile)
    if db.classIcons and classFile then
        local atlas = "classicon-" .. classFile:lower()
        if tex.SetAtlas and C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(atlas) then
            tex:SetAtlas(atlas)
            return
        end
        local coords = CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[classFile]
        if coords then
            tex:SetTexture(CLASS_ICON_SHEET)
            tex:SetTexCoord(unpack(coords))
            return
        end
    end
    tex:SetTexture(ICON)
    tex:SetTexCoord(0, 1, 0, 1) -- clear any class-icon cropping from a reused toast
end

local function OpenChat(cmd)
    local open = ChatFrame_OpenChat or (ChatFrameUtil and ChatFrameUtil.OpenChat)
    if open then pcall(open, cmd) end
end

local function InviteToGroup(name)
    local invite = (C_PartyInfo and C_PartyInfo.InviteUnit) or InviteUnit
    if invite then pcall(invite, name) end
end

local function InCombat()
    return inCombat or (InCombatLockdown and InCombatLockdown()) or false
end

-- Whisper Messenger (optional). Its public API can only open whisper
-- conversations, not its guild conversation, so we open its window and you
-- pick Groups > Guild there.
local function IsWhisperMessengerLoaded()
    return SlashCmdList ~= nil and type(SlashCmdList.WHISPERMESSENGER) == "function"
end

local function OpenGuildChat()
    if db.openInWM and IsWhisperMessengerLoaded() then
        local win = _G.WhisperMessengerWindow
        -- /wmsg toggles the window, so only call it when it isn't open yet.
        if not (win and win.IsShown and win:IsShown()) then
            pcall(SlashCmdList.WHISPERMESSENGER, "")
        end
        return
    end
    OpenChat("/g ")
end

local function Trim(s)
    return ((s or ""):gsub("^%s*(.-)%s*$", "%1"))
end

---------------------------------------------------------------------------
-- Sounds
---------------------------------------------------------------------------

-- Built-in game sounds. `kit` is the SOUNDKIT key (used when the client has
-- it); `id` is the numeric fallback.
local BUILTIN_SOUNDS = {
    { key = "kit:TELL_MESSAGE",     name = "Whisper",          kit = "TELL_MESSAGE",     id = 3081 },
    { key = "kit:UI_BNET_TOAST",    name = "Battle.net toast", kit = "UI_BNET_TOAST",    id = 18019 },
    { key = "kit:MAP_PING",         name = "Map ping",         kit = "MAP_PING",         id = 3175 },
    { key = "kit:READY_CHECK",      name = "Ready check",      kit = "READY_CHECK",      id = 8960 },
    { key = "kit:RAID_WARNING",     name = "Raid warning",     kit = "RAID_WARNING",     id = 8959 },
    { key = "kit:IG_PLAYER_INVITE", name = "Party invite",     kit = "IG_PLAYER_INVITE", id = 880 },
}
local CHANNELS = { "Master", "SFX", "Dialog", "Ambience", "Music" }

-- LibSharedMedia ships inside many popular addons; if it's loaded, every
-- sound registered with it shows up in the picker too.
local function GetLSM()
    return LibStub and LibStub("LibSharedMedia-3.0", true)
end

local function SoundOptions()
    local list = {}
    for _, s in ipairs(BUILTIN_SOUNDS) do
        list[#list + 1] = { key = s.key, name = s.name }
    end
    local lsm = GetLSM()
    if lsm then
        for _, name in ipairs(lsm:List("sound")) do
            if name ~= "None" then list[#list + 1] = { key = "lsm:" .. name, name = name } end
        end
    end
    if db.customSound ~= "" then
        list[#list + 1] = { key = "custom", name = "Custom" }
    end
    return list
end

local function ChannelOptions()
    local list = {}
    for _, c in ipairs(CHANNELS) do list[#list + 1] = { key = c, name = c } end
    return list
end

local function SoundName(key)
    for _, o in ipairs(SoundOptions()) do
        if o.key == key then return o.name end
    end
    return "Whisper"
end

local function PlayChoice(key)
    local channel = db.soundChannel or "Master"
    if key == "custom" and db.customSound ~= "" then
        local id = tonumber(db.customSound)
        if id then pcall(PlaySound, id, channel) else pcall(PlaySoundFile, db.customSound, channel) end
        return
    end
    local lsmName = key and key:match("^lsm:(.+)$")
    if lsmName then
        local lsm = GetLSM()
        local path = lsm and lsm:Fetch("sound", lsmName, true)
        if path then pcall(PlaySoundFile, path, channel) return end
    end
    for _, s in ipairs(BUILTIN_SOUNDS) do
        if s.key == key then
            pcall(PlaySound, (SOUNDKIT and SOUNDKIT[s.kit]) or s.id, channel)
            return
        end
    end
    -- Unknown or missing choice: fall back to the whisper sound.
    pcall(PlaySound, (SOUNDKIT and SOUNDKIT.TELL_MESSAGE) or 3081, channel)
end

---------------------------------------------------------------------------
-- Themes and fonts
---------------------------------------------------------------------------

local WHITE    = "Interface\\Buttons\\WHITE8X8"
local TIP_BG   = "Interface\\Tooltips\\UI-Tooltip-Background"
local TIP_EDGE = "Interface\\Tooltips\\UI-Tooltip-Border"

-- pad:        space between the toast's edge and its contents
-- accent:     colored strip down the left edge (in the chat type's color)
-- divider:    color of a thin line under the name, or false
-- titleColor: name color when the sender's class is unknown
-- tagColor:   color of the "Guild"/"Officer" tag; nil = chat type's color
local THEMES = {
    {
        key = "minimal", name = "Minimal",
        backdrop = { bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 },
        bg = { 0.05, 0.05, 0.07, 0.92 }, border = { 0, 0, 0, 1 },
        pad = 9, accent = true, divider = false,
        titleColor = { 1, 0.82, 0 }, bodyColor = { 1, 1, 1 }, tagColor = nil,
    },
    {
        -- The classic tooltip: navy panel, silver border.
        key = "classic", name = "Classic WoW",
        backdrop = { bgFile = TIP_BG, edgeFile = TIP_EDGE, edgeSize = 16,
                     insets = { left = 4, right = 4, top = 4, bottom = 4 } },
        bg = { 0.09, 0.09, 0.19, 0.95 }, border = { 1, 1, 1, 1 },
        pad = 11, accent = false, divider = false,
        titleColor = { 1, 0.82, 0 }, bodyColor = { 1, 1, 1 }, tagColor = { 0.6, 0.6, 0.6 },
    },
    {
        -- Classic art with a modern finish: warm dark panel, gold trim.
        key = "forever", name = "WoW Forever",
        backdrop = { bgFile = TIP_BG, edgeFile = TIP_EDGE, edgeSize = 14,
                     insets = { left = 4, right = 4, top = 4, bottom = 4 } },
        bg = { 0.08, 0.06, 0.04, 0.94 }, border = { 0.85, 0.68, 0.32, 1 },
        pad = 11, accent = false, divider = { 0.85, 0.68, 0.32, 0.35 },
        titleColor = { 1, 0.82, 0 }, bodyColor = { 0.95, 0.9, 0.78 }, tagColor = { 0.85, 0.68, 0.32 },
    },
}

local BUILTIN_FONTS = {
    { key = "Fonts\\FRIZQT__.TTF", name = "Friz Quadrata" },
    { key = "Fonts\\ARIALN.TTF",   name = "Arial Narrow" },
    { key = "Fonts\\skurri.ttf",   name = "Skurri" },
    { key = "Fonts\\MORPHEUS.TTF", name = "Morpheus" },
}
local DEFAULT_FONT = "Fonts\\FRIZQT__.TTF"

local function GetTheme()
    for _, th in ipairs(THEMES) do
        if th.key == db.theme then return th end
    end
    return THEMES[1]
end

local function ThemeOptions()
    local list = {}
    for _, th in ipairs(THEMES) do list[#list + 1] = { key = th.key, name = th.name } end
    return list
end

local function FontOptions()
    local list = {}
    for _, f in ipairs(BUILTIN_FONTS) do list[#list + 1] = { key = f.key, name = f.name } end
    local lsm = GetLSM()
    if lsm then
        local seen = {}
        for _, f in ipairs(BUILTIN_FONTS) do seen[f.name] = true end
        for _, name in ipairs(lsm:List("font")) do
            if not seen[name] then list[#list + 1] = { key = "lsm:" .. name, name = name } end
        end
    end
    return list
end

local function ResolveFont(key)
    local lsmName = key and key:match("^lsm:(.+)$")
    if lsmName then
        local lsm = GetLSM()
        return (lsm and lsm:Fetch("font", lsmName, true)) or DEFAULT_FONT
    end
    return key or DEFAULT_FONT
end

-- Sets a font, falling back to the default font if the file can't be used
-- (a missing font would otherwise make the text invisible).
local function SetFontSafe(fs, path, size)
    if not fs:SetFont(path, size, "") then
        fs:SetFont(DEFAULT_FONT, size, "")
    end
    fs:SetShadowOffset(1, -1)
    fs:SetShadowColor(0, 0, 0, 1)
end

local ICON_SIZE = 28
local LINE_GAP  = 4

-- Tall enough for the name plus two lines of message at the current sizes.
local function ToastHeight()
    local th = GetTheme()
    local content = db.nameSize + LINE_GAP + 2 * (db.messageSize + 2)
    return math.floor(math.max(ICON_SIZE, content) + th.pad * 2 + 0.5)
end

---------------------------------------------------------------------------
-- Anchor (what you drag to position the toasts)
---------------------------------------------------------------------------

local anchor = CreateFrame("Frame", "GuildToastAnchor", UIParent)
anchor:SetSize(300, 58) -- resized to the settings once they load
anchor:SetFrameStrata("HIGH")
anchor:SetClampedToScreen(true)
anchor:SetMovable(true)
anchor:EnableMouse(false)
anchor:RegisterForDrag("LeftButton")

local box = CreateFrame("Frame", nil, anchor, "BackdropTemplate")
box:SetAllPoints()
box:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
box:SetBackdropColor(0.1, 0.6, 0.1, 0.35)
box:SetBackdropBorderColor(0.25, 1, 0.25, 0.9)
box:SetFrameLevel(anchor:GetFrameLevel() + 20)
box:Hide()
local boxText = box:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
boxText:SetPoint("LEFT", 10, 0)
boxText:SetJustifyH("LEFT")
boxText:SetText("GuildToast\n|cffaaaaaaDrag to move|r")

-- Buttons on the box while it's unlocked: Center (top) and Done (bottom).
box.center = CreateFrame("Button", nil, box, "UIPanelButtonTemplate")
box.center:SetSize(72, 20)
box.center:SetPoint("BOTTOMRIGHT", box, "RIGHT", -6, 2)
box.center:SetText("Center")
box.done = CreateFrame("Button", nil, box, "UIPanelButtonTemplate")
box.done:SetSize(72, 20)
box.done:SetPoint("TOPRIGHT", box, "RIGHT", -6, -2)
box.done:SetText("Done")

local function SavePosition()
    local point, _, relPoint, x, y = anchor:GetPoint(1)
    db.point, db.relPoint, db.x, db.y = point, relPoint, x, y
end

-- Centers the stack left-to-right on the screen, keeping its height.
-- Offsets are in the anchor's own (scaled) units, same as GetTop's.
local function CenterHorizontally()
    local top = anchor:GetTop()
    if not top then return false end
    anchor:ClearAllPoints()
    anchor:SetPoint("TOP", UIParent, "BOTTOM", 0, top)
    SavePosition()
    return true
end
box.center:SetScript("OnClick", CenterHorizontally)

local function ApplyPosition()
    anchor:SetScale(db.scale)
    anchor:ClearAllPoints()
    anchor:SetPoint(db.point, UIParent, db.relPoint, db.x, db.y)
end

anchor:SetScript("OnDragStart", function(self) self:StartMoving() end)
anchor:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    self:SetUserPlaced(false) -- we save the position ourselves
    SavePosition()
end)

---------------------------------------------------------------------------
-- Toasts
---------------------------------------------------------------------------

local Release -- forward declaration

local function Layout()
    local height = ToastHeight()
    for i, t in ipairs(active) do
        local offset = (i - 1) * (height + SPACING)
        t:ClearAllPoints()
        if db.growUp then
            t:SetPoint("BOTTOM", anchor, "BOTTOM", 0, offset)
        else
            t:SetPoint("TOP", anchor, "TOP", 0, -offset)
        end
    end
end

local function Toast_OnUpdate(self, elapsed)
    self.age = self.age + elapsed
    if not self:IsMouseOver() then
        self.remaining = self.remaining - elapsed
    end
    if self.remaining <= 0 then
        Release(self)
        return
    end
    local alpha = 1
    if self.age < FADE_IN then alpha = self.age / FADE_IN end
    if self.remaining < FADE_OUT then alpha = math.min(alpha, self.remaining / FADE_OUT) end
    self:SetAlpha(alpha)
end

-- Hover tooltip: the toast's recent messages in full, then what clicks do.
local function ShowToastTooltip(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    local msgs = self.messages
    if msgs and #msgs > 0 then
        GameTooltip:SetText(msgs[1], 1, 1, 1, 1, true)
        for i = 2, #msgs do GameTooltip:AddLine(msgs[i], 1, 1, 1, true) end
    else
        GameTooltip:SetText(self.chatCmd == "/o " and "Officer chat" or "Guild chat", 1, 0.82, 0)
    end
    GameTooltip:AddLine("Left-click: reply   Right-click: dismiss", 0.6, 0.6, 0.6)
    if self.sender then
        GameTooltip:AddLine("Shift-click: whisper   Ctrl-click: invite", 0.6, 0.6, 0.6)
    end
    GameTooltip:AddLine("Shift-drag: move", 0.6, 0.6, 0.6)
    GameTooltip:Show()
end

local function Toast_OnEnter(self)
    self.remaining = math.max(self.remaining, FADE_OUT)
    self:SetAlpha(1)
    ShowToastTooltip(self)
end

local function Toast_OnLeave()
    GameTooltip:Hide()
end

-- Item, spell, quest and achievement links inside a toast work like they do
-- in chat: hover for the tooltip, click to open (or Shift-click to link it).
local function Toast_OnHyperlinkEnter(self, link)
    self.overLink = link
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    if pcall(GameTooltip.SetHyperlink, GameTooltip, link) then
        GameTooltip:Show()
    else
        GameTooltip:Hide() -- some links (like player names) have no tooltip
    end
end

local function Toast_OnHyperlinkLeave(self)
    self.overLink = nil
    if self:IsMouseOver() then ShowToastTooltip(self) else GameTooltip:Hide() end
end

local function Toast_OnHyperlinkClick(self, link, text, button)
    self.linkClickAt = GetTime()
    if SetItemRef then pcall(SetItemRef, link, text, button, self) end
end

-- Shift-drag any toast (or plain drag while unlocked) to move the whole stack.
local function Toast_OnDragStart(self)
    if unlocked or IsShiftKeyDown() then
        self.dragging = true
        anchor:StartMoving()
    end
end

local function Toast_OnDragStop(self)
    if not self.dragging then return end
    self.dragging = false
    self.dragEnd = GetTime()
    anchor:StopMovingOrSizing()
    anchor:SetUserPlaced(false)
    SavePosition()
end

local function Toast_OnClick(self, button)
    -- A drag ends with a mouse-up; don't treat that as a click.
    if self.dragging or (self.dragEnd and GetTime() - self.dragEnd < 0.3) then return end
    -- A click on a link inside the toast belongs to the link.
    if self.overLink or (self.linkClickAt and GetTime() - self.linkClickAt < 0.1) then return end
    if button == "LeftButton" then
        if IsShiftKeyDown() and self.sender then
            OpenChat("/w " .. self.sender .. " ")
        elseif IsControlKeyDown and IsControlKeyDown() and self.sender then
            InviteToGroup(self.sender)
        elseif self.chatCmd then
            OpenChat(self.chatCmd)
        end
    end
    Release(self)
end

-- Applies the current theme, font and sizes to one toast.
local function ApplyStyle(t)
    local th = GetTheme()
    local pad = th.pad
    local font = ResolveFont(db.font)

    t:SetSize(db.width, ToastHeight())
    t:SetBackdrop(th.backdrop)
    t:SetBackdropColor(unpack(th.bg))
    t:SetBackdropBorderColor(unpack(th.border))

    t.accent:SetShown(th.accent)

    local iconLeft = pad + (th.accent and 3 or 0)
    t.icon:ClearAllPoints()
    t.icon:SetPoint("LEFT", iconLeft, 0)

    SetFontSafe(t.tag, font, math.max(8, db.messageSize - 1))
    t.tag:ClearAllPoints()
    t.tag:SetPoint("TOPRIGHT", -pad, -pad)

    SetFontSafe(t.title, font, db.nameSize)
    t.title:ClearAllPoints()
    t.title:SetPoint("TOPLEFT", iconLeft + ICON_SIZE + 8, -pad)
    t.title:SetPoint("RIGHT", t.tag, "LEFT", -6, 0)

    t.divider:SetShown(th.divider and true or false)
    if th.divider then
        t.divider:SetColorTexture(unpack(th.divider))
        t.divider:ClearAllPoints()
        t.divider:SetPoint("TOPLEFT", t.title, "BOTTOMLEFT", 0, -(LINE_GAP / 2))
        t.divider:SetPoint("RIGHT", t, "RIGHT", -pad, 0)
    end

    SetFontSafe(t.body, font, db.messageSize)
    t.body:SetTextColor(unpack(th.bodyColor))
    t.body:ClearAllPoints()
    t.body:SetPoint("TOPLEFT", t.title, "BOTTOMLEFT", 0, -LINE_GAP)
    t.body:SetPoint("RIGHT", t, "RIGHT", -pad, 0)
end

local function CreateToast()
    local t = CreateFrame("Button", nil, anchor, "BackdropTemplate")
    t:RegisterForClicks("LeftButtonUp", "RightButtonUp")

    t.accent = t:CreateTexture(nil, "ARTWORK")
    t.accent:SetPoint("TOPLEFT", 1, -1)
    t.accent:SetPoint("BOTTOMLEFT", 1, 1)
    t.accent:SetWidth(3)

    t.icon = t:CreateTexture(nil, "ARTWORK")
    t.icon:SetSize(ICON_SIZE, ICON_SIZE)
    t.icon:SetTexture(ICON)

    t.tag = t:CreateFontString(nil, "OVERLAY")

    t.title = t:CreateFontString(nil, "OVERLAY")
    t.title:SetJustifyH("LEFT")
    t.title:SetWordWrap(false)

    t.divider = t:CreateTexture(nil, "ARTWORK")
    t.divider:SetHeight(1)

    t.body = t:CreateFontString(nil, "OVERLAY")
    t.body:SetJustifyH("LEFT")
    t.body:SetJustifyV("TOP")
    t.body:SetWordWrap(true)
    if t.body.SetMaxLines then t.body:SetMaxLines(2) end

    ApplyStyle(t)

    t:SetScript("OnUpdate", Toast_OnUpdate)
    t:SetScript("OnEnter", Toast_OnEnter)
    t:SetScript("OnLeave", Toast_OnLeave)
    t:SetScript("OnClick", Toast_OnClick)
    t:RegisterForDrag("LeftButton")
    t:SetScript("OnDragStart", Toast_OnDragStart)
    t:SetScript("OnDragStop", Toast_OnDragStop)
    if t.SetHyperlinksEnabled then
        t:SetHyperlinksEnabled(true)
        t:SetScript("OnHyperlinkEnter", Toast_OnHyperlinkEnter)
        t:SetScript("OnHyperlinkLeave", Toast_OnHyperlinkLeave)
        t:SetScript("OnHyperlinkClick", Toast_OnHyperlinkClick)
    end
    return t
end

Release = function(t)
    for i, a in ipairs(active) do
        if a == t then
            table.remove(active, i)
            break
        end
    end
    if GameTooltip:IsOwned(t) then GameTooltip:Hide() end
    t:Hide()
    t.chatCmd, t.chatType, t.sender, t.displayName = nil, nil, nil, nil
    t.messages, t.count, t.overLink = nil, nil, nil
    pool[#pool + 1] = t
    Layout()
end

---------------------------------------------------------------------------
-- Unread counter
---------------------------------------------------------------------------

-- A small pill at the start of the stack: above the first toast, or below it
-- when toasts stack upward. Counts guild messages until you click it, or
-- send a guild message yourself.
local badge = CreateFrame("Button", "GuildToastUnread", anchor, "BackdropTemplate")
badge:RegisterForClicks("LeftButtonUp", "RightButtonUp")
badge:RegisterForDrag("LeftButton")
badge:Hide()
badge.icon = badge:CreateTexture(nil, "ARTWORK")
badge.icon:SetSize(14, 14)
badge.icon:SetTexture(ICON)
badge.text = badge:CreateFontString(nil, "OVERLAY")
badge.text:SetPoint("LEFT", badge.icon, "RIGHT", 5, 0)
badge.text:SetWordWrap(false)

local function BadgePad()
    return (GetTheme().backdrop.edgeSize > 1) and 9 or 7
end

local function ApplyBadgeStyle()
    local th = GetTheme()
    local tooltipEdge = th.backdrop.edgeSize > 1
    badge:SetBackdrop({
        bgFile = th.backdrop.bgFile,
        edgeFile = th.backdrop.edgeFile,
        edgeSize = tooltipEdge and 12 or 1,
        insets = tooltipEdge and { left = 3, right = 3, top = 3, bottom = 3 } or nil,
    })
    badge:SetBackdropColor(unpack(th.bg))
    badge:SetBackdropBorderColor(unpack(th.border))
    local size = math.max(9, db.messageSize)
    SetFontSafe(badge.text, ResolveFont(db.font), size)
    badge.text:SetTextColor(unpack(th.titleColor))
    badge:SetHeight(math.max(22, size + 12))
    badge.icon:ClearAllPoints()
    badge.icon:SetPoint("LEFT", BadgePad(), 0)
end

local function UpdateBadge()
    if not db then return end
    local show = db.enabled and db.showUnread and (unread > 0 or unlocked)
        and not (db.hideInCombat and InCombat())
    if not show then
        badge:Hide()
        return
    end

    if unread == 1 then
        badge.text:SetText("1 unread guild message")
    elseif unread > 1 then
        badge.text:SetText(unread .. " unread guild messages")
    else
        badge.text:SetText("Unread counter") -- sample while moving the toasts
    end
    local pad = BadgePad()
    badge:SetWidth(pad + 14 + 5 + (badge.text:GetStringWidth() or 0) + pad + 2)

    badge:ClearAllPoints()
    if db.growUp then
        badge:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -SPACING)
    else
        badge:SetPoint("BOTTOMLEFT", anchor, "TOPLEFT", 0, SPACING)
    end
    badge:Show()
end

local function AddUnread()
    unread = unread + 1
    UpdateBadge()
end

local function MarkRead()
    unread = 0
    UpdateBadge()
end

badge:SetScript("OnClick", function(self, button)
    if self.dragging or (self.dragEnd and GetTime() - self.dragEnd < 0.3) then return end
    if button == "LeftButton" then OpenGuildChat() end
    MarkRead()
end)
badge:SetScript("OnDragStart", Toast_OnDragStart)
badge:SetScript("OnDragStop", Toast_OnDragStop)
badge:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText("Guild chat", 1, 0.82, 0)
    if db.openInWM and IsWhisperMessengerLoaded() then
        GameTooltip:AddLine("Left-click: open Whisper Messenger (Groups > Guild)", 0.8, 0.8, 0.8)
    else
        GameTooltip:AddLine("Left-click: open guild chat", 0.8, 0.8, 0.8)
    end
    GameTooltip:AddLine("Right-click: mark as read", 0.8, 0.8, 0.8)
    GameTooltip:AddLine("Shift-drag: move", 0.8, 0.8, 0.8)
    GameTooltip:Show()
end)
badge:SetScript("OnLeave", function() GameTooltip:Hide() end)

-- Restyles every toast (on screen and pooled) after a look setting changes.
local function ApplyStyleAll()
    anchor:SetSize(db.width, ToastHeight())
    for _, t in ipairs(active) do ApplyStyle(t) end
    for _, t in ipairs(pool) do ApplyStyle(t) end
    Layout()
    ApplyBadgeStyle()
    UpdateBadge()
end

local function PlayToastSound()
    if db.sound and GetTime() - lastSound > 1 then
        lastSound = GetTime()
        PlayChoice(db.soundChoice)
    end
end

-- Keeps the toast's recent messages for its hover tooltip.
local function RememberMessage(t, text)
    if IsSecret(text) then return end
    t.messages = t.messages or {}
    t.messages[#t.messages + 1] = text
    while #t.messages > MAX_GROUPED do table.remove(t.messages, 1) end
end

-- A toast on screen from the same person in the same chat, if grouping is on.
local function FindGroupToast(sender, chatType)
    if not db.groupMessages or not sender or IsSecret(sender) then return end
    for _, t in ipairs(active) do
        if t.sender == sender and t.chatType == chatType then return t end
    end
end

-- Another message from someone whose toast is still up: update that toast,
-- move it to the top, show a count, and restart its timer.
local function AddToGroup(t, text)
    for i, a in ipairs(active) do
        if a == t then table.remove(active, i) break end
    end
    table.insert(active, 1, t)

    t.count = t.count + 1
    RememberMessage(t, text)
    t.body:SetText(text)
    t.title:SetText(t.displayName .. "  |cff999999(" .. t.count .. ")|r")
    t.age = math.max(t.age, FADE_IN) -- already visible; no fade-in
    t.remaining = db.duration
    Layout()
    if GameTooltip:IsOwned(t) and not t.overLink then ShowToastTooltip(t) end
    PlayToastSound()
end

local function ShowToast(sender, text, guid, chatType)
    local group = FindGroupToast(sender, chatType)
    if group then
        AddToGroup(group, text)
        return
    end

    local t = table.remove(pool) or CreateToast()
    t.chatType, t.count, t.messages, t.overLink = chatType, 1, nil, nil
    t.sender = (sender and not IsSecret(sender)) and sender or nil

    -- Sender name in class color, and the class icon, when we can tell the class.
    local classFile = ClassFromGUID(guid)
    t.classFile = classFile
    SetToastIcon(t.icon, classFile)
    if IsSecret(sender) then
        t.displayName = nil
        t.title:SetText(sender)
        t.title:SetTextColor(1, 1, 1)
    else
        local name = (Ambiguate and sender) and Ambiguate(sender, "short") or sender or "?"
        t.displayName = name
        t.title:SetText(name)
        local r, g, b = ClassColor(classFile)
        if r then
            t.title:SetTextColor(r, g, b)
        else
            t.title:SetTextColor(unpack(GetTheme().titleColor))
        end
    end

    t.body:SetText(text)
    RememberMessage(t, text)

    local r, g, b = ChatColor(chatType)
    t.accent:SetColorTexture(r, g, b, 1)
    t.tag:SetText(chatType == "OFFICER" and "Officer" or "Guild")
    local tagColor = GetTheme().tagColor
    if tagColor then
        t.tag:SetTextColor(unpack(tagColor))
    else
        t.tag:SetTextColor(r, g, b)
    end
    t.chatCmd = (chatType == "OFFICER") and "/o " or "/g "

    t.age, t.remaining = 0, db.duration
    t:SetAlpha(0)
    t:Show()

    table.insert(active, 1, t)
    while #active > db.maxToasts do
        Release(active[#active])
    end
    Layout()
    PlayToastSound()
end

local function IsOwnMessage(sender, guid)
    if guid and not IsSecret(guid) then
        local me = UnitGUID("player")
        if me and not IsSecret(me) then return guid == me end
    end
    if sender and not IsSecret(sender) and Ambiguate then
        return Ambiguate(sender, "short") == UnitName("player")
    end
    return false
end

local TEST_LINES = {
    "Anyone up for a dungeon run?",
    "Grats on the mount!!",
    "Raid invites going out in 10 minutes, be ready.",
    "Does anyone have a spare stack of linen cloth? Will pay, just whisper me whenever you are free.",
}

local function ShowTest()
    local line = TEST_LINES[math.random(#TEST_LINES)]
    ShowToast(UnitName("player"), line, UnitGUID("player"), "GUILD")
end

---------------------------------------------------------------------------
-- Lock / unlock
---------------------------------------------------------------------------

local RefreshConfig -- forward declaration

local function SetUnlocked(state)
    unlocked = state
    anchor:EnableMouse(state)
    box:SetShown(state)
    if state then
        Print("Anchor unlocked. Drag the green box, click Center to center it, then Done.")
        ShowTest()
    else
        Print("Anchor locked.")
    end
    UpdateBadge()
    if RefreshConfig then RefreshConfig() end
end
box.done:SetScript("OnClick", function() SetUnlocked(false) end)

---------------------------------------------------------------------------
-- Settings window
---------------------------------------------------------------------------

local config

local function MakeCheck(parent, label, key, y, onChange)
    local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    cb:SetSize(26, 26)
    cb:SetPoint("TOPLEFT", 16, y)
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    fs:SetPoint("LEFT", cb, "RIGHT", 4, 0)
    fs:SetText(label)
    cb:SetScript("OnClick", function(self)
        db[key] = self:GetChecked() and true or false
        if onChange then onChange() end
    end)
    cb.Refresh = function(self) self:SetChecked(db[key]) end
    return cb
end

local function MakeStepper(parent, label, key, y, minV, maxV, step, fmt, onChange)
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    fs:SetPoint("TOPLEFT", 20, y)
    fs:SetText(label)

    local plus = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    plus:SetSize(24, 22)
    plus:SetPoint("TOPRIGHT", -16, y + 4)
    plus:SetText("+")

    local value = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    value:SetPoint("RIGHT", plus, "LEFT", -6, 0)
    value:SetWidth(44)

    local minus = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    minus:SetSize(24, 22)
    minus:SetPoint("RIGHT", value, "LEFT", -6, 0)
    minus:SetText("-")

    local ctl = {}
    ctl.Refresh = function() value:SetText(string.format(fmt, db[key])) end
    local function change(delta)
        local v = db[key] + delta
        v = math.floor(v / step + 0.5) * step -- avoid float drift
        db[key] = math.max(minV, math.min(maxV, v))
        ctl.Refresh()
        if onChange then onChange() end
    end
    minus:SetScript("OnClick", function() change(-step) end)
    plus:SetScript("OnClick", function() change(step) end)
    return ctl
end

-- "<  value  >" picker. getOptions() returns { {key=, name=}, ... }.
local function MakeCycler(parent, label, y, getOptions, getKey, setKey, preview, previewLabel)
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    fs:SetPoint("TOPLEFT", 20, y)
    fs:SetText(label)

    local play
    if preview then
        play = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
        play:SetSize(44, 22)
        play:SetPoint("TOPRIGHT", -16, y + 4)
        play:SetText(previewLabel or "Play")
        play:SetScript("OnClick", preview)
    end

    local nextB = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    nextB:SetSize(24, 22)
    nextB:SetText(">")
    if play then
        nextB:SetPoint("RIGHT", play, "LEFT", -4, 0)
    else
        nextB:SetPoint("TOPRIGHT", -16, y + 4)
    end

    local value = parent:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    value:SetPoint("RIGHT", nextB, "LEFT", -4, 0)
    value:SetWidth(play and 110 or 158)
    value:SetWordWrap(false)

    local prevB = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    prevB:SetSize(24, 22)
    prevB:SetPoint("RIGHT", value, "LEFT", -4, 0)
    prevB:SetText("<")

    local ctl = {}
    ctl.Refresh = function()
        local key, name = getKey(), getKey()
        for _, o in ipairs(getOptions()) do
            if o.key == key then name = o.name end
        end
        value:SetText(name)
    end
    local function step(delta)
        local opts = getOptions()
        if #opts == 0 then return end
        local idx = 1
        for i, o in ipairs(opts) do
            if o.key == getKey() then idx = i end
        end
        idx = ((idx - 1 + delta) % #opts) + 1
        setKey(opts[idx].key)
        ctl.Refresh()
        if preview then preview() end
    end
    prevB:SetScript("OnClick", function() step(-1) end)
    nextB:SetScript("OnClick", function() step(1) end)
    return ctl
end

local function MakeHeader(parent, text, y)
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    fs:SetPoint("TOPLEFT", 16, y)
    fs:SetText(text)
    local line = parent:CreateTexture(nil, "ARTWORK")
    line:SetColorTexture(1, 0.82, 0, 0.25)
    line:SetHeight(1)
    line:SetPoint("LEFT", fs, "RIGHT", 8, 0)
    line:SetPoint("RIGHT", parent, "RIGHT", -16, 0)
end

-- A short grey explanation under a group of settings.
local function MakeNote(parent, text, y)
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    fs:SetPoint("TOPLEFT", 20, y)
    fs:SetPoint("RIGHT", parent, "RIGHT", -16, 0)
    fs:SetJustifyH("LEFT")
    fs:SetWordWrap(true)
    fs:SetText(text)
    return fs
end

-- The sound picker, with "None" in place of a separate on/off checkbox.
local function SoundPickerOptions()
    local list = { { key = "none", name = "None" } }
    for _, o in ipairs(SoundOptions()) do list[#list + 1] = o end
    return list
end

local CONFIG_WIDTH  = 360
local CONFIG_HEIGHT = 430
local TAB_TOP       = -40  -- tab row
local PAGE_TOP      = -66  -- where each tab's page starts
local FOOTER        = 52   -- room for the buttons at the bottom

local TABS = {
    { key = "general", name = "General" },
    { key = "look",    name = "Look" },
    { key = "sound",   name = "Sound" },
    { key = "counter", name = "Counter" },
}

local function BuildConfig()
    local f = CreateFrame("Frame", "GuildToastConfig", UIParent, "BackdropTemplate")
    f:SetSize(CONFIG_WIDTH, CONFIG_HEIGHT)
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    f:SetBackdropColor(0.06, 0.06, 0.08, 0.96)
    f:SetBackdropBorderColor(0.3, 0.3, 0.34, 1)
    tinsert(UISpecialFrames, "GuildToastConfig") -- Esc closes it

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -12)
    title:SetText("GuildToast")

    local close = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    close:SetSize(24, 22)
    close:SetPoint("TOPRIGHT", -10, -9)
    close:SetText("x")
    close:SetScript("OnClick", function() f:Hide() end)

    local controls = {}
    local function add(ctl) controls[#controls + 1] = ctl; return ctl end

    -- Tabs: a row of flat buttons, each showing one page.
    f.pages, f.tabs = {}, {}
    local tabWidth = (CONFIG_WIDTH - 32) / #TABS
    local function selectTab(key)
        for _, tab in ipairs(TABS) do
            local on = (tab.key == key)
            f.pages[tab.key]:SetShown(on)
            local b = f.tabs[tab.key]
            b.underline:SetShown(on)
            if on then b.label:SetTextColor(1, 0.82, 0) else b.label:SetTextColor(0.7, 0.7, 0.7) end
        end
        f.selectedTab = key
    end
    f.SelectTab = selectTab

    local tabLine = f:CreateTexture(nil, "ARTWORK")
    tabLine:SetColorTexture(1, 1, 1, 0.1)
    tabLine:SetHeight(1)
    tabLine:SetPoint("TOPLEFT", 16, TAB_TOP - 24)
    tabLine:SetPoint("TOPRIGHT", -16, TAB_TOP - 24)

    for i, tab in ipairs(TABS) do
        local b = CreateFrame("Button", nil, f)
        b:SetSize(tabWidth, 24)
        b:SetPoint("TOPLEFT", 16 + (i - 1) * tabWidth, TAB_TOP)
        b.label = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        b.label:SetPoint("CENTER")
        b.label:SetText(tab.name)
        b.underline = b:CreateTexture(nil, "ARTWORK")
        b.underline:SetColorTexture(1, 0.82, 0, 0.9)
        b.underline:SetHeight(2)
        b.underline:SetPoint("BOTTOMLEFT", 6, 0)
        b.underline:SetPoint("BOTTOMRIGHT", -6, 0)
        b.hover = b:CreateTexture(nil, "BACKGROUND")
        b.hover:SetAllPoints()
        b.hover:SetColorTexture(1, 1, 1, 0.06)
        b.hover:Hide()
        b:SetScript("OnEnter", function(self) self.hover:Show() end)
        b:SetScript("OnLeave", function(self) self.hover:Hide() end)
        b:SetScript("OnClick", function() selectTab(tab.key) end)
        f.tabs[tab.key] = b

        local page = CreateFrame("Frame", nil, f)
        page:SetPoint("TOPLEFT", 0, PAGE_TOP)
        page:SetPoint("BOTTOMRIGHT", 0, FOOTER)
        f.pages[tab.key] = page
    end

    -- General: which messages pop up, and for how long.
    local p, y = f.pages.general, -6
    MakeHeader(p, "Messages", y); y = y - 22
    add(MakeCheck(p, "Show toasts for guild chat", "enabled", y, UpdateBadge)); y = y - 26
    add(MakeCheck(p, "Include officer chat", "officer", y)); y = y - 26
    add(MakeCheck(p, "Show my own messages", "showOwn", y)); y = y - 26
    add(MakeCheck(p, "Group messages from one person", "groupMessages", y)); y = y - 34
    MakeHeader(p, "Timing", y); y = y - 22
    add(MakeCheck(p, "Hide during combat", "hideInCombat", y, UpdateBadge)); y = y - 34
    add(MakeStepper(p, "Seconds on screen", "duration", y, 2, 30, 1, "%d")); y = y - 30
    add(MakeStepper(p, "Max toasts at once", "maxToasts", y, 1, 10, 1, "%d", function()
        while #active > db.maxToasts do Release(active[#active]) end
    end))

    -- Look: style first, then size and layout.
    p, y = f.pages.look, -6
    MakeHeader(p, "Style", y); y = y - 26
    add(MakeCycler(p, "Theme", y, ThemeOptions,
        function() return db.theme end,
        function(k) db.theme = k; ApplyStyleAll() end,
        ShowTest, "Test")); y = y - 30
    add(MakeCycler(p, "Font", y, FontOptions,
        function() return db.font end,
        function(k) db.font = k; ApplyStyleAll() end,
        ShowTest, "Test")); y = y - 28
    add(MakeCheck(p, "Show class icons", "classIcons", y, function()
        for _, t in ipairs(active) do SetToastIcon(t.icon, t.classFile) end
    end)); y = y - 34
    MakeHeader(p, "Size and layout", y); y = y - 26
    add(MakeStepper(p, "Toast width", "width", y, 200, 600, 20, "%d", ApplyStyleAll)); y = y - 30
    add(MakeStepper(p, "Name size", "nameSize", y, 8, 24, 1, "%d", ApplyStyleAll)); y = y - 30
    add(MakeStepper(p, "Message size", "messageSize", y, 8, 20, 1, "%d", ApplyStyleAll)); y = y - 30
    add(MakeStepper(p, "Scale", "scale", y, 0.5, 2, 0.1, "%.1f", ApplyPosition)); y = y - 26
    add(MakeCheck(p, "Stack new toasts upward", "growUp", y, function()
        Layout()
        UpdateBadge()
    end))

    -- Sound: one picker (None = silent), a channel, and an optional custom sound.
    p, y = f.pages.sound, -6
    local function preview()
        if db.sound then PlayChoice(db.soundChoice) end
    end
    MakeHeader(p, "Notification sound", y); y = y - 26
    add(MakeCycler(p, "Sound", y, SoundPickerOptions,
        function() return db.sound and db.soundChoice or "none" end,
        function(k)
            if k == "none" then
                db.sound = false
            else
                db.sound, db.soundChoice = true, k
            end
        end,
        preview)); y = y - 30
    add(MakeCycler(p, "Volume channel", y, ChannelOptions,
        function() return db.soundChannel end,
        function(k) db.soundChannel = k end,
        preview)); y = y - 38

    MakeHeader(p, "Your own sound", y); y = y - 22
    MakeNote(p, "A game sound ID, or a sound file inside your Interface folder, "
        .. "like Interface\\AddOns\\MySounds\\ping.ogg. Restart the game after adding a file.", y)
    y = y - 44
    local input = CreateFrame("EditBox", nil, p, "InputBoxTemplate")
    input:SetSize(240, 20)
    input:SetPoint("TOPLEFT", 26, y)
    input:SetAutoFocus(false)
    local function applyCustom()
        db.customSound = Trim(input:GetText())
        if db.customSound ~= "" then
            db.soundChoice, db.sound = "custom", true
            PlayChoice("custom")
        elseif db.soundChoice == "custom" then
            db.soundChoice = DEFAULTS.soundChoice
        end
        input:ClearFocus()
        f.Refresh()
    end
    input:SetScript("OnEnterPressed", applyCustom)
    input:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    add({ Refresh = function() input:SetText(db.customSound or "") end })
    local use = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
    use:SetSize(48, 22)
    use:SetPoint("TOPRIGHT", -16, y + 1)
    use:SetText("Use")
    use:SetScript("OnClick", applyCustom)

    -- Counter: the unread guild message counter.
    p, y = f.pages.counter, -6
    MakeHeader(p, "Unread counter", y); y = y - 22
    add(MakeCheck(p, "Show unread counter", "showUnread", y, UpdateBadge)); y = y - 26
    local wmInstalled = IsWhisperMessengerLoaded()
    local wm = add(MakeCheck(p, wmInstalled and "Open in Whisper Messenger"
        or "|cff808080Open in Whisper Messenger (not installed)|r", "openInWM", y))
    if not wmInstalled then wm:Disable() end
    y = y - 34
    MakeNote(p, "Counts guild messages since you last read guild chat. Left-click it to open guild "
        .. "chat; right-click it, type /gt read, or say something in guild to mark it read.", y)
    y = y - 56
    local markRead = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
    markRead:SetSize(150, 24)
    markRead:SetPoint("TOPLEFT", 20, y)
    markRead:SetText("Mark all as read")
    markRead:SetScript("OnClick", MarkRead)

    -- Footer: the actions you reach for most, on every tab.
    local footerWidth = (CONFIG_WIDTH - 32 - 16) / 3
    local function button(text, i, onClick)
        local b = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        b:SetSize(footerWidth, 24)
        b:SetPoint("BOTTOMLEFT", 16 + (i - 1) * (footerWidth + 8), 16)
        b:SetText(text)
        b:SetScript("OnClick", onClick)
        return b
    end
    local move = button("Move toasts", 1, function() SetUnlocked(not unlocked) end)
    button("Reset position", 2, function()
        db.point, db.relPoint, db.x, db.y = DEFAULTS.point, DEFAULTS.relPoint, DEFAULTS.x, DEFAULTS.y
        ApplyPosition()
    end)
    button("Test toast", 3, ShowTest)

    f.Refresh = function()
        for _, c in ipairs(controls) do c:Refresh() end
        move:SetText(unlocked and "Lock position" or "Move toasts")
    end
    f:SetScript("OnShow", f.Refresh)
    selectTab("general")
    f:Hide()
    return f
end

RefreshConfig = function()
    if config and config:IsShown() then config.Refresh() end
end

local function ToggleConfig()
    config = config or BuildConfig()
    config:SetShown(not config:IsShown())
end

-- Clicking GuildToast in the minimap addon compartment opens settings.
function GuildToast_OnAddonCompartmentClick()
    ToggleConfig()
end

---------------------------------------------------------------------------
-- Slash commands
---------------------------------------------------------------------------

-- Finds an option by key or name (case-insensitive), then by name prefix.
local function FindOption(options, query)
    local q = query:lower()
    for _, o in ipairs(options) do
        if o.key:lower() == q or o.name:lower() == q then return o end
    end
    for _, o in ipairs(options) do
        if o.name:lower():sub(1, #q) == q then return o end
    end
end

local function OptionNames(options)
    local names = {}
    for _, o in ipairs(options) do names[#names + 1] = o.name end
    return table.concat(names, ", ")
end

-- /gt theme <name> and /gt font <name>
local function PickByCommand(label, value, options, key)
    if value == "" then
        local current = FindOption(options, db[key])
        Print(label .. ": " .. (current and current.name or db[key]) .. ". Options: " .. OptionNames(options))
        return
    end
    local o = FindOption(options, value)
    if not o then
        Print("No " .. label:lower() .. " called '" .. value .. "'. Options: " .. OptionNames(options))
        return
    end
    db[key] = o.key
    ApplyStyleAll()
    ShowTest()
    Print(label .. " set to " .. o.name .. ".")
end

SLASH_GUILDTOAST1 = "/gt"
SLASH_GUILDTOAST2 = "/guildtoast"
SlashCmdList.GUILDTOAST = function(msg)
    local cmd = (msg or ""):lower():match("^%s*(%S*)")
    local rest = Trim((msg or ""):match("^%s*%S+(.*)$"))
    if cmd == "" or cmd == "config" or cmd == "options" then
        ToggleConfig()
    elseif cmd == "unlock" or cmd == "move" then
        SetUnlocked(true)
    elseif cmd == "lock" then
        SetUnlocked(false)
    elseif cmd == "test" then
        ShowTest()
    elseif cmd == "read" or cmd == "clear" then
        MarkRead()
        Print("Guild chat marked as read.")
    elseif cmd == "theme" then
        PickByCommand("Theme", rest, ThemeOptions(), "theme")
        RefreshConfig()
    elseif cmd == "font" then
        PickByCommand("Font", rest, FontOptions(), "font")
        RefreshConfig()
    elseif cmd == "sound" then
        local value = rest
        if value == "" then
            Print("Sound: " .. (db.sound and SoundName(db.soundChoice) or "off")
                .. ". Pick one in /gt, or use /gt sound <sound ID or file path> | off | on")
        elseif value:lower() == "off" then
            db.sound = false
            Print("Sound off.")
        elseif value:lower() == "on" then
            db.sound = true
            Print("Sound on: " .. SoundName(db.soundChoice))
        else
            db.customSound, db.soundChoice, db.sound = value, "custom", true
            PlayChoice("custom")
            Print("Custom sound set to " .. value)
        end
        RefreshConfig()
    elseif cmd == "reset" then
        db.point, db.relPoint, db.x, db.y = DEFAULTS.point, DEFAULTS.relPoint, DEFAULTS.x, DEFAULTS.y
        ApplyPosition()
        Print("Position reset.")
    elseif cmd == "center" or cmd == "centre" then
        if CenterHorizontally() then Print("Toasts centered horizontally.") end
    else
        Print("/gt (settings), /gt unlock, /gt lock, /gt test, /gt reset, /gt center, /gt read, "
            .. "/gt theme <name>, /gt font <name>, /gt sound <ID|path|on|off>")
    end
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("CHAT_MSG_GUILD")
events:RegisterEvent("CHAT_MSG_OFFICER")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:RegisterEvent("PLAYER_REGEN_ENABLED")

events:SetScript("OnEvent", function(_, event, ...)
    if event == "ADDON_LOADED" then
        if ... ~= ADDON_NAME then return end
        GuildToastDB = GuildToastDB or {}
        db = GuildToastDB
        for k, v in pairs(DEFAULTS) do
            if db[k] == nil then db[k] = v end
        end
        inCombat = (InCombatLockdown and InCombatLockdown()) and true or false
        ApplyPosition()
        ApplyStyleAll()
        events:UnregisterEvent("ADDON_LOADED")
        return
    end

    if not db then return end

    if event == "PLAYER_REGEN_DISABLED" then
        inCombat = true
        if db.hideInCombat then
            while #active > 0 do Release(active[1]) end
        end
        UpdateBadge()
        return
    elseif event == "PLAYER_REGEN_ENABLED" then
        inCombat = false
        UpdateBadge() -- brings back the counter, with anything missed in combat
        return
    end

    if not db.enabled then return end

    local chatType = (event == "CHAT_MSG_OFFICER") and "OFFICER" or "GUILD"
    if chatType == "OFFICER" and not db.officer then return end

    local text, sender = ...
    local guid = select(12, ...)

    if not IsSecret(text) and (text == nil or text == "") then return end

    -- Talking in guild chat means you're caught up; anyone else's message
    -- counts as unread, even while toasts are hidden in combat.
    if IsOwnMessage(sender, guid) then
        MarkRead()
        if not db.showOwn then return end
    else
        AddUnread()
    end

    if db.hideInCombat and InCombat() then return end
    ShowToast(sender, text, guid, chatType)
end)
