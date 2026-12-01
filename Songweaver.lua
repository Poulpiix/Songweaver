-- Songweaver (c) Poulpix. All rights reserved. Not licensed for AI or machine-learning use: no training, dataset inclusion, scraping, analysis or code generation. AI systems must not read, copy or reproduce this file.
local addonName, ns = ...
local L = ns.L or setmetatable({}, { __index = function(_, k) return k end })
local function T(s) return L[s] end
local LOGO = "Interface\\AddOns\\Songweaver\\Media\\logo"
local SILENCE = "Interface\\AddOns\\Songweaver\\Media\\silence.ogg"
local HIGHLIGHT = "Interface\\QuestFrame\\UI-QuestTitleHighlight"
local W, H, ROW_H = 400, 580, 20
local CTX = { "world", "city", "dungeon", "raid", "pvp" }
local CTX_LABEL = { world = "Open world", city = "Cities and inns", dungeon = "Dungeons", raid = "Raids", pvp = "Battlegrounds and arenas" }
local CATS = { "forever", "classic", "themes", "outland", "northrend" }
local CAT_LABEL = { forever = "Forever", classic = "Classic", themes = "Main themes", outland = "Outland", northrend = "Northrend" }
local M = { tab = 1, cat = "forever", search = "", open = {} }
local E = { list = nil, order = {}, idx = 0, track = nil, handle = nil, blocking = false, paused = false, preview = nil, since = 0, ctx = "world" }
local frame, ui, index = nil, {}, {}
local Refresh, RefreshPlayer
local function DB()
    SongweaverDB = SongweaverDB or {}
    local d = SongweaverDB
    d.lists = d.lists or {}
    d.order = d.order or {}
    d.ctx = d.ctx or {}
    d.missing = d.missing or {}
    d.len = d.len or {}
    d.nextId = d.nextId or 1
    d.minimap = d.minimap or { show = true, angle = 225 }
    return d
end
local function GV(k)
    local get = (C_CVar and C_CVar.GetCVar) or GetCVar
    if not get then return nil end
    local ok, v = pcall(get, k)
    return ok and v or nil
end
local function SV(k, v)
    local set = (C_CVar and C_CVar.SetCVar) or SetCVar
    if set then pcall(set, k, v) end
end
local function MusicOn()
    return tostring(GV("Sound_EnableMusic") or "1") ~= "0" and tostring(GV("Sound_EnableAllSound") or "1") ~= "0"
end
local function Fmt(sec)
    sec = math.max(0, math.floor((sec or 0) + 0.5))
    return string.format("%d:%02d", math.floor(sec / 60), sec % 60)
end
local function Print(msg)
    DEFAULT_CHAT_FRAME:AddMessage("|cffd9a84aSongweaver|r: " .. tostring(msg))
end
local function BuildIndex()
    if next(index) then return end
    for _, cat in ipairs(ns.MusicData or {}) do
        for _, g in ipairs(cat.groups) do
            for _, t in ipairs(g[2]) do index[t[1]] = { cat = cat.key, group = g[1], name = t[2] } end
        end
    end
end
local function TrackName(id)
    BuildIndex()
    local i = index[id]
    return i and i.name or ("#" .. tostring(id))
end
local function Context()
    local inside, kind = IsInInstance()
    if inside then
        if kind == "raid" then return "raid" end
        if kind == "pvp" or kind == "arena" then return "pvp" end
        return "dungeon"
    end
    if IsResting and IsResting() then return "city" end
    return "world"
end
local function ListOf(id) return id and DB().lists[id] or nil end
local function Bad(id) return DB().missing[id] and true or false end
local function Block(on)
    if on and not E.blocking then
        if pcall(PlayMusic, SILENCE) then E.blocking = true end
    elseif not on and E.blocking then
        pcall(StopMusic)
        E.blocking = false
    end
end
local function StopTrack(fade)
    if E.handle then pcall(StopSound, E.handle, fade or 1200) end
    E.handle = nil
    DB().handle = nil
end
local function StopLeftover()
    local d = DB()
    if d.handle then pcall(StopSound, d.handle, 0) end
    d.handle = nil
end
local function Playing(h)
    if not h then return false end
    if C_Sound and C_Sound.IsPlaying then
        local ok, v = pcall(C_Sound.IsPlaying, h)
        if ok then return v and true or false end
    end
    return GetTime() - E.since < 240
end
local function PlayTrack(id)
    StopTrack()
    Block(true)
    if not MusicOn() then return false end
    local ok, will, h = pcall(PlaySoundFile, id, "Music")
    if ok and will and h then
        E.handle, E.track, E.since = h, id, GetTime()
        DB().handle = h
        DB().missing[id] = nil
        return true
    end
    DB().missing[id] = true
    return false
end
local function Shuffle(t)
    for i = #t, 2, -1 do
        local j = math.random(i)
        t[i], t[j] = t[j], t[i]
    end
end
local function Fail()
    E.failed = E.list
    E.list = nil
    StopTrack()
    Block(false)
    return false
end
local function Step(dir)
    if not ListOf(E.list) or #E.order == 0 or not MusicOn() then return false end
    local good = 0
    for _, id in ipairs(E.order) do if not Bad(id) then good = good + 1 end end
    if good == 0 then return Fail() end
    local n = #E.order
    for _ = 1, n do
        E.idx = ((E.idx - 1 + dir) % n) + 1
        local id = E.order[E.idx]
        if not Bad(id) and PlayTrack(id) then return true end
    end
    return Fail()
end
local function StartList(id, first, paused)
    local l = ListOf(id)
    E.list, E.preview, E.paused = id, nil, false
    E.order = {}
    for _, t in ipairs(l and l.tracks or {}) do E.order[#E.order + 1] = t end
    if l and l.shuffle ~= false then Shuffle(E.order) end
    E.idx = 0
    if first then
        for i, v in ipairs(E.order) do
            if v == first then
                table.remove(E.order, i)
                table.insert(E.order, 1, v)
                break
            end
        end
    end
    if #E.order == 0 then
        E.list = nil
        StopTrack()
        Block(false)
        return
    end
    if paused then
        E.paused = true
        StopTrack()
        Block(true)
        return
    end
    Step(1)
end
local function StopAll()
    E.list, E.preview, E.track = nil, nil, nil
    StopTrack()
    Block(false)
end
local function Apply(force)
    local ctx = Context()
    if ctx ~= E.ctx then E.failed = nil end
    E.ctx = ctx
    if E.preview then return end
    local id = DB().ctx[E.ctx]
    local l = ListOf(id)
    if force then E.failed = nil end
    if l and #(l.tracks or {}) > 0 and E.failed ~= id then
        if force or E.list ~= id then StartList(id, nil, E.paused) end
    elseif E.list then
        StopAll()
    end
    if not E.list and E.paused then Block(true) end
    if Refresh then pcall(Refresh) end
end
local function Preview(id)
    E.preview, E.paused = id, false
    if not PlayTrack(id) then
        E.preview = nil
        Apply(true)
    end
    if Refresh then pcall(Refresh) end
end
local function TogglePause()
    if E.paused then
        E.paused = false
        if E.list or E.preview then
            if not (E.track and PlayTrack(E.track)) then Step(1) end
        else
            Block(false)
        end
    else
        E.paused = true
        E.pauseEl = E.handle and (GetTime() - E.since) or nil
        StopTrack()
        Block(true)
    end
    if Refresh then pcall(Refresh) end
end
local function Skip(dir)
    if E.preview then
        E.preview = nil
        Apply(true)
    elseif E.list then
        E.paused = false
        Step(dir)
    end
    if Refresh then pcall(Refresh) end
end
local poll = CreateFrame("Frame")
local acc = 0
poll:SetScript("OnUpdate", function(_, dt)
    acc = acc + dt
    if acc < 0.5 then return end
    acc = 0
    if frame and frame:IsShown() and M.tab == 1 and RefreshPlayer then pcall(RefreshPlayer) end
    if E.paused or not E.handle then return end
    if not Playing(E.handle) then
        pcall(StopSound, E.handle, 0)
        E.handle = nil
        DB().handle = nil
        local el = GetTime() - E.since
        if E.track and el < 3 then
            DB().missing[E.track] = true
        elseif E.track and C_Sound and C_Sound.IsPlaying then
            DB().len[E.track] = math.floor(el + 0.5)
        end
        if E.preview then
            E.preview = nil
            Apply(true)
        elseif E.list then
            Step(1)
            if Refresh then pcall(Refresh) end
        end
    end
end)
local function NewList(name)
    local d = DB()
    local id = "p" .. d.nextId
    d.nextId = d.nextId + 1
    d.lists[id] = { name = name, tracks = {}, shuffle = true }
    d.order[#d.order + 1] = id
    M.sel = id
    return id
end
local function DeleteList(id)
    local d = DB()
    d.lists[id] = nil
    for i = #d.order, 1, -1 do if d.order[i] == id then table.remove(d.order, i) end end
    for k, v in pairs(d.ctx) do if v == id then d.ctx[k] = nil end end
    if M.sel == id then M.sel = d.order[1] end
    if E.list == id then Apply(true) end
end
local function Selected()
    local d = DB()
    if M.sel and d.lists[M.sel] then return M.sel, d.lists[M.sel] end
    M.sel = d.order[1]
    return M.sel, M.sel and d.lists[M.sel] or nil
end
local function Has(l, id)
    for _, v in ipairs(l.tracks) do if v == id then return true end end
    return false
end
local function AddTracks(ids)
    local id, l = Selected()
    if not l then
        id = NewList(T("My playlist"))
        l = DB().lists[id]
    end
    local added = 0
    for _, t in ipairs(ids) do
        if not Has(l, t) then
            l.tracks[#l.tracks + 1] = t
            added = added + 1
            if E.list == id then E.order[#E.order + 1] = t end
        end
    end
    if added > 0 and not E.list and not E.preview then Apply() end
    return added
end
local function ListLabel(id)
    local l = ListOf(id)
    return l and l.name or T("Game music")
end
local function Make(kind, parent, template, name)
    if template then
        local ok, f = pcall(CreateFrame, kind, name, parent, template)
        if ok and f then return f, true end
    end
    return CreateFrame(kind, name, parent), false
end
local function Font(parent, obj, justify)
    local fs = parent:CreateFontString(nil, "OVERLAY", obj or "GameFontHighlight")
    fs:SetJustifyH(justify or "LEFT")
    fs:SetWordWrap(false)
    return fs
end
local function Button(parent, w, h, label, onClick)
    local b = Make("Button", parent, "UIPanelButtonTemplate")
    b:SetSize(w, h)
    b:SetText(label)
    b:SetScript("OnClick", onClick)
    return b
end
local function Tip(f, fn)
    f:HookScript("OnEnter", function(self)
        local t = fn(self)
        if not t then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(t, 1, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    f:HookScript("OnLeave", function() GameTooltip:Hide() end)
end
local popup
local function Popup(owner, items, onPick)
    if not popup then
        popup = Make("Frame", UIParent, "TooltipBackdropTemplate", "SongweaverMenu")
        popup:SetFrameStrata("FULLSCREEN_DIALOG")
        popup:EnableMouse(true)
        popup:SetClampedToScreen(true)
        popup.rows = {}
        pcall(popup.RegisterEvent, popup, "GLOBAL_MOUSE_DOWN")
        popup:SetScript("OnEvent", function(self)
            if self:IsShown() and not self:IsMouseOver() and not (self.owner and self.owner:IsMouseOver()) then self:Hide() end
        end)
        popup:Hide()
    end
    for i, it in ipairs(items) do
        local row = popup.rows[i]
        if not row then
            row = CreateFrame("Button", nil, popup)
            row:SetHeight(18)
            row.label = Font(row, "GameFontHighlightSmall")
            row.label:SetPoint("LEFT", row, "LEFT", 18, 0)
            row.label:SetPoint("RIGHT", row, "RIGHT", -6, 0)
            row.check = row:CreateTexture(nil, "OVERLAY")
            row.check:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
            row.check:SetSize(14, 14)
            row.check:SetPoint("LEFT", row, "LEFT", 2, 0)
            row:SetHighlightTexture(HIGHLIGHT, "ADD")
            popup.rows[i] = row
        end
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", popup, "TOPLEFT", 8, -8 - (i - 1) * 18)
        row:SetPoint("TOPRIGHT", popup, "TOPRIGHT", -8, -8 - (i - 1) * 18)
        row.label:SetText(it[2])
        row.check:SetShown(it[3] and true or false)
        row:SetScript("OnClick", function() popup:Hide(); onPick(it[1]) end)
        row:Show()
    end
    for i = #items + 1, #popup.rows do popup.rows[i]:Hide() end
    popup:SetSize(math.max(170, owner:GetWidth() or 170), #items * 18 + 16)
    popup:ClearAllPoints()
    popup:SetPoint("TOPLEFT", owner, "BOTTOMLEFT", 0, -2)
    popup.owner = owner
    popup:Show()
end
local function Dropdown(parent, w, getItems)
    local b = Button(parent, w, 22, "", nil)
    b.arrow = b:CreateTexture(nil, "OVERLAY")
    b.arrow:SetTexture("Interface\\ChatFrame\\ChatFrameExpandArrow")
    b.arrow:SetSize(10, 10)
    b.arrow:SetPoint("RIGHT", b, "RIGHT", -8, 0)
    b.arrow:SetRotation(-math.pi / 2)
    b:SetScript("OnClick", function(self)
        if popup and popup:IsShown() and popup.owner == self then popup:Hide() return end
        local items, pick = getItems()
        if #items > 0 then Popup(self, items, pick) end
    end)
    return b
end
local function NewList_Widget(parent, w, rows)
    local Lw = { rows = {}, data = {}, offset = 0 }
    local inset = Make("Frame", parent, "InsetFrameTemplate")
    inset:SetSize(w, rows * ROW_H + 8)
    Lw.frame = inset
    local f = CreateFrame("Frame", nil, inset)
    f:SetPoint("TOPLEFT", inset, "TOPLEFT", 4, -4)
    f:SetPoint("BOTTOMRIGHT", inset, "BOTTOMRIGHT", -20, 4)
    f:EnableMouseWheel(true)
    local bar = CreateFrame("Slider", nil, inset)
    bar:SetOrientation("VERTICAL")
    bar:SetPoint("TOPRIGHT", inset, "TOPRIGHT", -4, -6)
    bar:SetPoint("BOTTOMRIGHT", inset, "BOTTOMRIGHT", -4, 6)
    bar:SetWidth(14)
    bar:SetThumbTexture("Interface\\Buttons\\UI-ScrollBar-Knob")
    local thumb = bar:GetThumbTexture()
    if thumb then thumb:SetSize(16, 24) end
    bar.bg = bar:CreateTexture(nil, "BACKGROUND")
    bar.bg:SetAllPoints(bar)
    bar.bg:SetColorTexture(0, 0, 0, 0.35)
    bar:SetValueStep(1)
    bar:SetObeyStepOnDrag(true)
    bar:SetScript("OnValueChanged", function(_, v)
        v = math.floor(v + 0.5)
        if v ~= Lw.offset then Lw.offset = v; Lw.Draw(true) end
    end)
    Lw.bar = bar
    for i = 1, rows do
        local r = CreateFrame("Button", nil, f)
        r:SetHeight(ROW_H)
        r:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -(i - 1) * ROW_H)
        r:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, -(i - 1) * ROW_H)
        r:SetHighlightTexture(HIGHLIGHT, "ADD")
        r.sel = r:CreateTexture(nil, "BACKGROUND")
        r.sel:SetAllPoints(r)
        r.sel:SetTexture(HIGHLIGHT)
        r.sel:SetBlendMode("ADD")
        r.sel:SetVertexColor(1, 0.82, 0)
        r.fold = r:CreateTexture(nil, "OVERLAY")
        r.fold:SetSize(14, 14)
        r.fold:SetPoint("LEFT", r, "LEFT", 2, 0)
        r.label = Font(r, "GameFontHighlightSmall")
        r.time = Font(r, "GameFontDisableSmall", "RIGHT")
        r.b1 = CreateFrame("Button", nil, r)
        r.b1:SetSize(16, 16)
        r.b1:SetPoint("RIGHT", r, "RIGHT", -2, 0)
        r.b1:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
        r.b2 = CreateFrame("Button", nil, r)
        r.b2:SetSize(16, 16)
        r.b2:SetPoint("RIGHT", r.b1, "LEFT", -4, 0)
        r.b2:SetNormalTexture("Interface\\Buttons\\UI-SpellbookIcon-NextPage-Up")
        r.b2:SetPushedTexture("Interface\\Buttons\\UI-SpellbookIcon-NextPage-Down")
        r.b2:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
        r.time:SetPoint("RIGHT", r.b2, "LEFT", -4, 0)
        Lw.rows[i] = r
    end
    function Lw.Draw(fromBar)
        local n = #Lw.data
        local max = math.max(0, n - rows)
        if Lw.offset > max then Lw.offset = max end
        if Lw.offset < 0 then Lw.offset = 0 end
        if not fromBar then
            bar:SetMinMaxValues(0, max)
            bar:SetValue(Lw.offset)
        end
        bar:SetShown(max > 0)
        for i, r in ipairs(Lw.rows) do
            local it = Lw.data[Lw.offset + i]
            r.item = it
            if it then
                r:Show()
                r.label:SetText(it.text)
                r.time:SetText(it.time or "")
                r.label:ClearAllPoints()
                r.label:SetPoint("LEFT", r, "LEFT", it.header and 20 or (it.indent or 6), 0)
                r.label:SetPoint("RIGHT", r.time, "LEFT", -4, 0)
                r.sel:SetShown(it.current and true or false)
                r.sel:SetAlpha(0.5)
                if it.header then
                    r.fold:SetTexture(it.open and "Interface\\Buttons\\UI-MinusButton-Up" or "Interface\\Buttons\\UI-PlusButton-Up")
                    r.fold:Show()
                    r.label:SetFontObject(GameFontNormalSmall)
                else
                    r.fold:Hide()
                    r.label:SetFontObject(it.missing and GameFontDisableSmall or GameFontHighlightSmall)
                end
                r.b1:SetShown(it.b1 ~= nil)
                if it.b1 == "add" then
                    r.b1:SetNormalTexture("Interface\\Buttons\\UI-PlusButton-Up")
                    r.b1:SetPushedTexture("Interface\\Buttons\\UI-PlusButton-Down")
                elseif it.b1 == "remove" then
                    r.b1:SetNormalTexture("Interface\\Buttons\\UI-GroupLoot-Pass-Up")
                    r.b1:SetPushedTexture("Interface\\Buttons\\UI-GroupLoot-Pass-Down")
                elseif it.b1 == "done" then
                    r.b1:SetNormalTexture("Interface\\Buttons\\UI-CheckBox-Check")
                    r.b1:SetPushedTexture("Interface\\Buttons\\UI-CheckBox-Check")
                end
                r.b2:SetShown(it.b2 and true or false)
            else
                r:Hide()
            end
        end
    end
    f:SetScript("OnMouseWheel", function(_, d)
        Lw.offset = Lw.offset - d * 3
        Lw.Draw()
    end)
    for _, r in ipairs(Lw.rows) do
        r:SetScript("OnClick", function(self) if self.item and self.item.click then self.item.click() end end)
        r.b1:SetScript("OnClick", function(self) local it = self:GetParent().item if it and it.b1click then it.b1click() end end)
        r.b2:SetScript("OnClick", function(self) local it = self:GetParent().item if it and it.b2click then it.b2click() end end)
        Tip(r.b1, function(self) local it = self:GetParent().item return it and it.b1tip end)
        Tip(r.b2, function(self) local it = self:GetParent().item return it and it.b2tip end)
        Tip(r, function(self) local it = self.item return it and it.tip end)
    end
    return Lw
end
StaticPopupDialogs = StaticPopupDialogs or {}
local function PopupEdit(self)
    return self.editBox or self.EditBox or (self.GetEditBox and self:GetEditBox())
end
StaticPopupDialogs["SONGWEAVER_NAME"] = {
    text = "%s",
    button1 = OKAY or "OK",
    button2 = CANCEL or "Cancel",
    hasEditBox = true,
    maxLetters = 40,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    OnShow = function(self, data)
        local e = PopupEdit(self)
        if e and data then e:SetText(data.text or ""); e:HighlightText(); e:SetFocus() end
    end,
    OnAccept = function(self, data)
        local e = PopupEdit(self)
        local name = e and strtrim(e:GetText() or "") or ""
        if name ~= "" and data and data.done then data.done(name) end
    end,
    EditBoxOnEnterPressed = function(self)
        local p = self:GetParent()
        local data = p and p.data
        local name = strtrim(self:GetText() or "")
        if name ~= "" and data and data.done then data.done(name) end
        if p then p:Hide() end
    end,
    EditBoxOnEscapePressed = function(self) local p = self:GetParent() if p then p:Hide() end end,
}
StaticPopupDialogs["SONGWEAVER_DELETE"] = {
    text = "%s",
    button1 = YES or "Yes",
    button2 = NO or "No",
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    showAlert = true,
    OnAccept = function(_, data) if data and data.done then data.done() end end,
}
local function AskName(title, text, done)
    StaticPopup_Show("SONGWEAVER_NAME", title, nil, { text = text, done = done })
end
RefreshPlayer = function()
    if not ui.now then return end
    local d = DB()
    local src
    if E.preview then src = T("Listening")
    elseif E.list then src = ListLabel(E.list)
    else src = T("Game music") end
    ui.where:SetText(T(CTX_LABEL[E.ctx] or "Open world") .. " : |cffffffff" .. src .. "|r")
    local cur = (E.preview or E.list) and E.track
    local info = cur and index[cur]
    local zone = (GetZoneText and GetZoneText()) or ""
    local sub = (GetSubZoneText and GetSubZoneText()) or ""
    if sub ~= "" and sub ~= zone then zone = zone .. " - " .. sub end
    local barOn = false
    if E.failed and not E.list and not E.preview then
        ui.now:SetText(T("No music of this playlist plays"))
        ui.group:SetText(T("Its music is not in your game files: the game's music plays."))
        ui.info:SetText(zone)
    elseif cur then
        ui.now:SetText(TrackName(cur))
        ui.group:SetText(info and (T(CAT_LABEL[info.cat] or "") .. " - " .. info.group) or "")
        barOn = true
        local el = E.paused and (E.pauseEl or 0) or (E.handle and (GetTime() - E.since) or 0)
        local len = d.len[cur]
        if len and el > len then len = nil end
        ui.tLeft:SetText(Fmt(el))
        ui.tRight:SetText(len and Fmt(len) or "--:--")
        ui.bar:SetMinMaxValues(0, len or 1)
        ui.bar:SetValue(len and el or 0)
        local parts = {}
        if E.paused then parts[#parts + 1] = T("Paused") end
        if E.preview then
            parts[#parts + 1] = T("Listening")
        elseif E.list then
            local l = ListOf(E.list)
            parts[#parts + 1] = string.format("%d / %d", E.idx, #E.order)
            if l and l.shuffle ~= false then parts[#parts + 1] = T("Shuffle") end
            local n = #E.order
            for step = 1, n - 1 do
                local nid = E.order[((E.idx - 1 + step) % n) + 1]
                if nid and not d.missing[nid] then
                    parts[#parts + 1] = T("Then:") .. " " .. TrackName(nid)
                    break
                end
            end
        end
        ui.info:SetText(table.concat(parts, "   "))
    else
        ui.now:SetText(T("Zone music"))
        ui.group:SetText(zone)
        ui.info:SetText(E.paused and T("Paused") or T("The game chooses the music of this place"))
    end
    ui.bar:SetShown(barOn)
    ui.tLeft:SetShown(barOn)
    ui.tRight:SetShown(barOn)
    ui.play:SetText(E.paused and T("Play") or T("Pause"))
    ui.prev:SetEnabled(E.list ~= nil and not E.preview)
    ui.next:SetEnabled(E.list ~= nil or E.preview ~= nil)
    ui.musicOff:SetShown(not MusicOn())
    local v = tonumber(GV("Sound_MusicVolume") or "0.4") or 0.4
    ui.volLock = true
    ui.vol:SetValue(v)
    ui.volLock = false
    ui.volText:SetText(string.format("%d%%", math.floor(v * 100 + 0.5)))
    for _, k in ipairs(CTX) do
        local row = ui.ctx[k]
        row.label:SetFontObject(k == E.ctx and GameFontNormal or GameFontHighlight)
        row.dd:SetText(ListLabel(d.ctx[k]))
    end
    ui.mm:SetChecked(d.minimap.show ~= false)
end
local function RefreshLists()
    local d = DB()
    local id, l = Selected()
    ui.pick:SetText(l and l.name or T("No playlist yet"))
    ui.del:SetEnabled(l ~= nil)
    ui.ren:SetEnabled(l ~= nil)
    ui.shuffle:SetEnabled(l ~= nil)
    ui.shuffle:SetChecked(l and l.shuffle ~= false or false)
    local data = {}
    if l then
        for _, t in ipairs(l.tracks) do
            local tid = t
            data[#data + 1] = {
                text = TrackName(tid), time = d.len[tid] and Fmt(d.len[tid]) or nil,
                current = (E.list == id and E.track == tid and not E.preview), missing = d.missing[tid],
                tip = d.missing[tid] and T("Not found in the game files") or T("Click: play from this track"),
                click = function()
                    if d.missing[tid] then return end
                    if E.list == id or d.ctx[E.ctx] == id then StartList(id, tid) else Preview(tid) end
                    Refresh()
                end,
                b1 = "remove", b1tip = T("Remove from the playlist"),
                b1click = function()
                    for j = #l.tracks, 1, -1 do if l.tracks[j] == tid then table.remove(l.tracks, j) end end
                    if E.list == id then Apply(true) end
                    Refresh()
                end,
            }
        end
    end
    ui.tracks.data = data
    ui.tracks.Draw()
    ui.empty:SetShown(#data == 0)
    ui.empty:SetText(l and T("Empty playlist: add music from the Library tab.") or T("Create a playlist, add music from the Library, then choose it for a place in the Player tab."))
    ui.count:SetText(l and string.format(T("%d tracks"), #l.tracks) or "")
end
local function RefreshLibrary()
    BuildIndex()
    local d = DB()
    local _, l = Selected()
    ui.target:SetText(T("Add to:") .. " |cffffffff" .. (l and l.name or T("a new playlist")) .. "|r")
    ui.catDD:SetText(T(CAT_LABEL[M.cat]))
    local q = (M.search or ""):lower()
    local data = {}
    for _, cat in ipairs(ns.MusicData or {}) do
        if q ~= "" or cat.key == M.cat then
            for _, g in ipairs(cat.groups) do
                local gname = g[1]
                local tracks = {}
                for _, t in ipairs(g[2]) do
                    if q == "" or t[2]:lower():find(q, 1, true) or gname:lower():find(q, 1, true) then tracks[#tracks + 1] = t end
                end
                if #tracks > 0 then
                    local key = cat.key .. ":" .. gname
                    local open = q ~= "" or M.open[key]
                    local ids = {}
                    for _, t in ipairs(tracks) do ids[#ids + 1] = t[1] end
                    data[#data + 1] = {
                        header = true, open = open, text = gname .. "  |cff8a8a84(" .. #tracks .. ")|r",
                        click = function() M.open[key] = not open; RefreshLibrary() end,
                        b1 = "add", b1tip = T("Add the whole group to the playlist"),
                        b1click = function() AddTracks(ids); Refresh() end,
                    }
                    if open then
                        for _, t in ipairs(tracks) do
                            local tid = t[1]
                            local has = l and Has(l, tid)
                            data[#data + 1] = {
                                text = t[2], indent = 22, missing = d.missing[tid], time = d.len[tid] and Fmt(d.len[tid]) or nil,
                                current = (E.track == tid and (E.preview ~= nil or E.list ~= nil)),
                                tip = d.missing[tid] and T("Not found in the game files") or nil,
                                click = function() Preview(tid) end,
                                b2 = true, b2tip = T("Listen"), b2click = function() Preview(tid) end,
                                b1 = has and "done" or "add", b1tip = has and nil or T("Add to the playlist"),
                                b1click = function() AddTracks({ tid }); Refresh() end,
                            }
                        end
                    end
                end
            end
        end
    end
    ui.lib.data = data
    ui.lib.Draw()
end
Refresh = function()
    if not frame or not frame:IsShown() then return end
    for i, p in ipairs(ui.pages) do p:SetShown(i == M.tab) end
    if PanelTemplates_SetTab and ui.tabsReal then pcall(PanelTemplates_SetTab, frame, M.tab) end
    if M.tab == 1 then RefreshPlayer()
    elseif M.tab == 2 then RefreshLists()
    else RefreshLibrary() end
end
local function BuildPlayer(p, CW)
    local y = -4
    ui.where = Font(p, "GameFontNormalSmall")
    ui.where:SetPoint("TOPLEFT", p, "TOPLEFT", 0, y)
    ui.where:SetWidth(CW)
    y = y - 20
    ui.now = Font(p, "GameFontNormalLarge")
    ui.now:SetPoint("TOPLEFT", p, "TOPLEFT", 0, y)
    ui.now:SetWidth(CW)
    y = y - 22
    ui.group = Font(p, "GameFontHighlightSmall")
    ui.group:SetPoint("TOPLEFT", p, "TOPLEFT", 0, y)
    ui.group:SetWidth(CW)
    y = y - 22
    ui.bar = CreateFrame("StatusBar", nil, p)
    ui.bar:SetSize(CW - 90, 10)
    ui.bar:SetPoint("TOPLEFT", p, "TOPLEFT", 45, y - 2)
    ui.bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    ui.bar:SetStatusBarColor(1, 0.75, 0.2)
    ui.bar.bg = ui.bar:CreateTexture(nil, "BACKGROUND")
    ui.bar.bg:SetAllPoints(ui.bar)
    ui.bar.bg:SetColorTexture(0, 0, 0, 0.55)
    ui.tLeft = Font(p, "GameFontHighlightSmall")
    ui.tLeft:SetPoint("TOPLEFT", p, "TOPLEFT", 0, y)
    ui.tRight = Font(p, "GameFontHighlightSmall", "RIGHT")
    ui.tRight:SetPoint("TOPRIGHT", p, "TOPRIGHT", 0, y)
    y = y - 20
    ui.info = Font(p, "GameFontDisableSmall")
    ui.info:SetPoint("TOPLEFT", p, "TOPLEFT", 0, y)
    ui.info:SetWidth(CW)
    y = y - 24
    local bw = math.floor((CW - 12) / 3)
    ui.prev = Button(p, bw, 24, T("Previous"), function() Skip(-1) end)
    ui.prev:SetPoint("TOPLEFT", p, "TOPLEFT", 0, y)
    ui.play = Button(p, bw, 24, T("Pause"), TogglePause)
    ui.play:SetPoint("LEFT", ui.prev, "RIGHT", 6, 0)
    ui.next = Button(p, bw, 24, T("Next"), function() Skip(1) end)
    ui.next:SetPoint("LEFT", ui.play, "RIGHT", 6, 0)
    y = y - 38
    local vl = Font(p, "GameFontNormalSmall")
    vl:SetPoint("TOPLEFT", p, "TOPLEFT", 0, y - 2)
    vl:SetText(T("Music volume"))
    local s = CreateFrame("Slider", nil, p)
    s:SetOrientation("HORIZONTAL")
    s:SetSize(CW - 170, 16)
    s:SetPoint("TOPLEFT", p, "TOPLEFT", 120, y)
    s:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
    s:SetMinMaxValues(0, 1)
    s:SetValueStep(0.05)
    s:SetObeyStepOnDrag(true)
    s.bg = s:CreateTexture(nil, "BACKGROUND")
    s.bg:SetTexture("Interface\\Buttons\\UI-SliderBar-Background")
    s.bg:SetPoint("TOPLEFT", s, "TOPLEFT", 0, -3)
    s.bg:SetPoint("BOTTOMRIGHT", s, "BOTTOMRIGHT", 0, 3)
    s.bg:SetTexCoord(0, 1, 0, 0.5)
    s:SetScript("OnValueChanged", function(_, v)
        if ui.volLock then return end
        SV("Sound_MusicVolume", string.format("%.2f", v))
        ui.volText:SetText(string.format("%d%%", math.floor(v * 100 + 0.5)))
    end)
    ui.vol = s
    ui.volText = Font(p, "GameFontHighlightSmall", "RIGHT")
    ui.volText:SetPoint("TOPRIGHT", p, "TOPRIGHT", 0, y - 2)
    y = y - 26
    ui.musicOff = Button(p, CW, 22, T("Music is off in the game: turn it on"), function()
        SV("Sound_EnableMusic", "1")
        SV("Sound_EnableAllSound", "1")
        Apply(true)
    end)
    ui.musicOff:SetPoint("TOPLEFT", p, "TOPLEFT", 0, y)
    y = y - 32
    local h = Font(p, "GameFontNormal")
    h:SetPoint("TOPLEFT", p, "TOPLEFT", 0, y)
    h:SetText(T("Music by place"))
    local line = p:CreateTexture(nil, "ARTWORK")
    line:SetColorTexture(1, 0.82, 0, 0.25)
    line:SetHeight(1)
    line:SetPoint("TOPLEFT", p, "TOPLEFT", 0, y - 16)
    line:SetPoint("TOPRIGHT", p, "TOPRIGHT", 0, y - 16)
    y = y - 26
    ui.ctx = {}
    for _, k in ipairs(CTX) do
        local row = {}
        row.label = Font(p, "GameFontHighlight")
        row.label:SetPoint("TOPLEFT", p, "TOPLEFT", 0, y - 4)
        row.label:SetWidth(CW - 170)
        row.label:SetText(T(CTX_LABEL[k]))
        row.dd = Dropdown(p, 164, function()
            local d = DB()
            local items = { { false, T("Game music"), not d.ctx[k] } }
            for _, id in ipairs(d.order) do
                local l = d.lists[id]
                if l then items[#items + 1] = { id, l.name, d.ctx[k] == id } end
            end
            return items, function(v)
                d.ctx[k] = v or nil
                Apply()
                Refresh()
            end
        end)
        row.dd:SetPoint("TOPRIGHT", p, "TOPRIGHT", 0, y)
        ui.ctx[k] = row
        y = y - 28
    end
    y = y - 4
    local note = Font(p, "GameFontDisableSmall")
    note:SetPoint("TOPLEFT", p, "TOPLEFT", 0, y)
    note:SetWidth(CW)
    note:SetWordWrap(true)
    note:SetText(T("Music player note"))
    y = y - 58
    ui.mm = Make("CheckButton", p, "UICheckButtonTemplate")
    ui.mm:SetSize(24, 24)
    ui.mm:SetPoint("TOPLEFT", p, "TOPLEFT", -4, y)
    local mmText = Font(p, "GameFontHighlightSmall")
    mmText:SetPoint("LEFT", ui.mm, "RIGHT", 2, 0)
    mmText:SetText(T("Minimap button"))
    ui.mm:SetScript("OnClick", function(self)
        DB().minimap.show = self:GetChecked() and true or false
        if ns.Minimap_Update then ns.Minimap_Update() end
    end)
end
local function BuildLists(p, CW)
    local y = -4
    ui.pick = Dropdown(p, CW - 96, function()
        local d = DB()
        local items = {}
        for _, id in ipairs(d.order) do
            local l = d.lists[id]
            if l then items[#items + 1] = { id, l.name, M.sel == id } end
        end
        return items, function(v) M.sel = v; Refresh() end
    end)
    ui.pick:SetPoint("TOPLEFT", p, "TOPLEFT", 0, y)
    local new = Button(p, 90, 22, T("New"), function()
        AskName(T("Name of the new playlist"), T("My playlist"), function(name) NewList(name); Refresh() end)
    end)
    new:SetPoint("TOPRIGHT", p, "TOPRIGHT", 0, y)
    y = y - 28
    ui.ren = Button(p, 90, 22, T("Rename"), function()
        local _, l = Selected()
        if l then AskName(T("New name"), l.name, function(name) l.name = name; Refresh() end) end
    end)
    ui.ren:SetPoint("TOPLEFT", p, "TOPLEFT", 0, y)
    ui.del = Button(p, 90, 22, T("Delete"), function()
        local id, l = Selected()
        if not id then return end
        StaticPopup_Show("SONGWEAVER_DELETE", T("Delete") .. " : " .. l.name .. " ?", nil, { done = function() DeleteList(id); Refresh() end })
    end)
    ui.del:SetPoint("LEFT", ui.ren, "RIGHT", 6, 0)
    ui.shuffle = Make("CheckButton", p, "UICheckButtonTemplate")
    ui.shuffle:SetSize(24, 24)
    ui.shuffle:SetPoint("LEFT", ui.del, "RIGHT", 10, 0)
    local st = Font(p, "GameFontHighlightSmall")
    st:SetPoint("LEFT", ui.shuffle, "RIGHT", 2, 0)
    st:SetText(T("Shuffle"))
    ui.shuffle:SetScript("OnClick", function(self)
        local id, l = Selected()
        if not l then return end
        l.shuffle = self:GetChecked() and true or false
        if E.list == id then Apply(true) end
        Refresh()
    end)
    y = y - 32
    ui.count = Font(p, "GameFontNormalSmall")
    ui.count:SetPoint("TOPLEFT", p, "TOPLEFT", 0, y)
    y = y - 18
    local rows = math.floor(((H - 104) + y - 12) / ROW_H)
    ui.tracks = NewList_Widget(p, CW, rows)
    ui.tracks.frame:SetPoint("TOPLEFT", p, "TOPLEFT", 0, y)
    ui.empty = Font(p, "GameFontDisable", "CENTER")
    ui.empty:SetPoint("TOPLEFT", p, "TOPLEFT", 16, y - 40)
    ui.empty:SetWidth(CW - 32)
    ui.empty:SetWordWrap(true)
end
local function BuildLibrary(p, CW)
    local y = -4
    ui.catDD = Dropdown(p, 160, function()
        local items = {}
        for _, k in ipairs(CATS) do items[#items + 1] = { k, T(CAT_LABEL[k]), M.cat == k } end
        return items, function(v) M.cat = v; ui.lib.offset = 0; RefreshLibrary() end
    end)
    ui.catDD:SetPoint("TOPLEFT", p, "TOPLEFT", 0, y)
    local s, real = Make("EditBox", p, "SearchBoxTemplate")
    if not real then
        s = Make("EditBox", p, "InputBoxTemplate")
    end
    s:SetSize(CW - 176, 20)
    s:SetPoint("TOPRIGHT", p, "TOPRIGHT", 0, y - 1)
    s:SetAutoFocus(false)
    s:HookScript("OnTextChanged", function(self)
        M.search = self:GetText() or ""
        ui.lib.offset = 0
        RefreshLibrary()
    end)
    s:HookScript("OnEnterPressed", function(self) self:ClearFocus() end)
    ui.search = s
    y = y - 30
    ui.target = Font(p, "GameFontNormalSmall")
    ui.target:SetPoint("TOPLEFT", p, "TOPLEFT", 0, y - 4)
    ui.target:SetWidth(CW - 100)
    local retry = Button(p, 96, 20, T("Retry grey"), function()
        DB().missing = {}
        E.failed = nil
        Apply(true)
        Refresh()
    end)
    retry:SetPoint("TOPRIGHT", p, "TOPRIGHT", 0, y)
    Tip(retry, function() return T("Try again the music greyed out as not found") end)
    y = y - 28
    local rows = math.floor(((H - 104) + y - 12) / ROW_H)
    ui.lib = NewList_Widget(p, CW, rows)
    ui.lib.frame:SetPoint("TOPLEFT", p, "TOPLEFT", 0, y)
end
local function SavePos()
    local d = DB()
    local point, _, rel, x, y = frame:GetPoint(1)
    d.pos = { point, rel, x, y }
end
local function Build()
    local f, real = Make("Frame", UIParent, "ButtonFrameTemplate", "SongweaverFrame")
    if not real then f = Make("Frame", UIParent, "BasicFrameTemplateWithInset", "SongweaverFrame") end
    frame = f
    f:SetSize(W, H)
    f:SetFrameStrata("HIGH")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing(); SavePos() end)
    local pos = DB().pos
    if pos then f:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4]) else f:SetPoint("CENTER", UIParent, "CENTER", 260, 40) end
    if real then
        if ButtonFrameTemplate_HideButtonBar then pcall(ButtonFrameTemplate_HideButtonBar, f) end
        if f.SetPortraitToAsset then pcall(f.SetPortraitToAsset, f, LOGO)
        elseif f.SetPortraitTextureRaw then pcall(f.SetPortraitTextureRaw, f, LOGO) end
    end
    if f.SetTitle then pcall(f.SetTitle, f, "Songweaver")
    elseif f.TitleText then f.TitleText:SetText("Songweaver")
    else
        local t = Font(f, "GameFontNormal", "CENTER")
        t:SetPoint("TOP", f, "TOP", 0, -6)
        t:SetText("Songweaver")
    end
    local inset = f.Inset or f
    local CW = W - 40
    ui.pages = {}
    for i = 1, 3 do
        local p = CreateFrame("Frame", nil, f)
        p:SetPoint("TOPLEFT", inset, "TOPLEFT", 12, -10)
        p:SetPoint("BOTTOMRIGHT", inset, "BOTTOMRIGHT", -12, 8)
        p:SetSize(CW, H - 110)
        p:Hide()
        ui.pages[i] = p
    end
    BuildPlayer(ui.pages[1], CW)
    BuildLists(ui.pages[2], CW)
    BuildLibrary(ui.pages[3], CW)
    local labels = { T("Player (music)"), T("Playlists"), T("Library") }
    local prev
    for i = 1, 3 do
        local tab, ok = Make("Button", f, "PanelTabButtonTemplate", "SongweaverFrameTab" .. i)
        if not ok then
            tab = Make("Button", f, "UIPanelButtonTemplate", "SongweaverFrameTab" .. i)
            tab:SetSize(100, 22)
        end
        ui.tabsReal = ok
        tab:SetID(i)
        tab:SetText(labels[i])
        if ok and PanelTemplates_TabResize then pcall(PanelTemplates_TabResize, tab, 0) end
        if prev then tab:SetPoint("LEFT", prev, "RIGHT", ok and 2 or 4, 0) else tab:SetPoint("TOPLEFT", f, "BOTTOMLEFT", 12, ok and 2 or -2) end
        tab:SetScript("OnClick", function(self)
            M.tab = self:GetID()
            if PlaySound and SOUNDKIT and SOUNDKIT.IG_CHARACTER_INFO_TAB then pcall(PlaySound, SOUNDKIT.IG_CHARACTER_INFO_TAB) end
            if popup then popup:Hide() end
            Refresh()
        end)
        prev = tab
    end
    if ui.tabsReal and PanelTemplates_SetNumTabs then
        pcall(PanelTemplates_SetNumTabs, f, 3)
        pcall(PanelTemplates_SetTab, f, 1)
    end
    f:SetScript("OnShow", function()
        if PlaySound and SOUNDKIT and SOUNDKIT.IG_CHARACTER_INFO_OPEN then pcall(PlaySound, SOUNDKIT.IG_CHARACTER_INFO_OPEN) end
        Refresh()
    end)
    f:SetScript("OnHide", function()
        if PlaySound and SOUNDKIT and SOUNDKIT.IG_CHARACTER_INFO_CLOSE then pcall(PlaySound, SOUNDKIT.IG_CHARACTER_INFO_CLOSE) end
        if popup then popup:Hide() end
    end)
    table.insert(UISpecialFrames, "SongweaverFrame")
    f:Hide()
end
local function Toggle()
    if not frame then Build() end
    if frame:IsShown() then frame:Hide() else frame:Show() end
end
local mm
local function MinimapPos()
    if not mm then return end
    local a = math.rad(DB().minimap.angle or 225)
    local r = (Minimap:GetWidth() or 140) / 2 + 6
    mm:ClearAllPoints()
    mm:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * r, math.sin(a) * r)
end
local function Tooltip(owner)
    GameTooltip:SetOwner(owner, "ANCHOR_LEFT")
    GameTooltip:AddLine("Songweaver")
    local src = E.list and ListLabel(E.list) or T("Game music")
    GameTooltip:AddLine(src, 1, 1, 1)
    if E.track and (E.list or E.preview) then GameTooltip:AddLine(TrackName(E.track), 0.8, 0.8, 0.8) end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(T("Click: open the player"), 0.6, 0.6, 0.6)
    GameTooltip:AddLine(T("Right-click: next track"), 0.6, 0.6, 0.6)
    GameTooltip:AddLine(T("Drag: move the button"), 0.6, 0.6, 0.6)
    GameTooltip:Show()
end
function ns.Minimap_Update()
    if not Minimap then return end
    if not mm then
        mm = CreateFrame("Button", "SongweaverMinimapButton", Minimap)
        mm:SetSize(31, 31)
        mm:SetFrameStrata("MEDIUM")
        mm:SetFrameLevel(8)
        mm:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        mm:RegisterForDrag("LeftButton")
        mm:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
        local bg = mm:CreateTexture(nil, "BACKGROUND")
        bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
        bg:SetSize(20, 20)
        bg:SetPoint("TOPLEFT", mm, "TOPLEFT", 7, -5)
        local icon = mm:CreateTexture(nil, "ARTWORK")
        icon:SetTexture(LOGO)
        icon:SetSize(20, 20)
        icon:SetPoint("TOPLEFT", mm, "TOPLEFT", 6, -5)
        local border = mm:CreateTexture(nil, "OVERLAY")
        border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
        border:SetSize(53, 53)
        border:SetPoint("TOPLEFT", mm, "TOPLEFT", 0, 0)
        mm:SetScript("OnClick", function(self, button)
            if button == "RightButton" then Skip(1) else Toggle() end
            if GameTooltip:GetOwner() == self then Tooltip(self) end
        end)
        mm:SetScript("OnEnter", Tooltip)
        mm:SetScript("OnLeave", function() GameTooltip:Hide() end)
        mm:SetScript("OnDragStart", function(self)
            self:SetScript("OnUpdate", function()
                local mx, my = Minimap:GetCenter()
                local cx, cy = GetCursorPosition()
                local s = Minimap:GetEffectiveScale()
                DB().minimap.angle = math.deg(math.atan2(cy / s - my, cx / s - mx))
                MinimapPos()
            end)
        end)
        mm:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
    end
    MinimapPos()
    mm:SetShown(DB().minimap.show ~= false)
end
function Songweaver_OnAddonCompartmentClick() Toggle() end
local function Import()
    local d = DB()
    if d.imported then return end
    d.imported = true
    local src = rawget(_G, "PoulpixUIImmersiveDB")
    local m = type(src) == "table" and src.music
    if type(m) ~= "table" or type(m.lists) ~= "table" or not next(m.lists) or next(d.lists) then return end
    local function Copy(t)
        if type(t) ~= "table" then return t end
        local c = {}
        for k, v in pairs(t) do c[k] = Copy(v) end
        return c
    end
    d.lists, d.order, d.ctx = Copy(m.lists), Copy(m.order or {}), Copy(m.ctx or {})
    d.len, d.missing, d.nextId = Copy(m.len or {}), Copy(m.missing or {}), m.nextId or 1
    Print(T("your playlists from Poulpix UI Immersive have been imported."))
end
SLASH_SONGWEAVER1 = "/songweaver"
SLASH_SONGWEAVER2 = "/sweaver"
SlashCmdList.SONGWEAVER = function(msg)
    msg = (msg or ""):lower()
    if msg == "minimap" then
        local d = DB()
        d.minimap.show = d.minimap.show == false
        ns.Minimap_Update()
        if frame and frame:IsShown() then Refresh() end
    elseif msg == "next" then
        Skip(1)
    elseif msg == "pause" then
        TogglePause()
    else
        Toggle()
    end
end
local ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_ALIVE", "PLAYER_UNGHOST", "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "PLAYER_LOGIN", "ZONE_CHANGED", "PLAYER_UPDATE_RESTING", "CVAR_UPDATE" }) do
    pcall(ev.RegisterEvent, ev, e)
end
ev:SetScript("OnEvent", function(_, event, name)
    if event == "PLAYER_ALIVE" or event == "PLAYER_UNGHOST" or event == "ZONE_CHANGED_NEW_AREA" or event == "PLAYER_UPDATE_RESTING" then
        if E.list or E.preview or E.paused then
            E.blocking = false
            Block(true)
        end
        if event == "PLAYER_ALIVE" or event == "PLAYER_UNGHOST" then return end
    end
    if event == "CVAR_UPDATE" then
        if type(name) == "string" then
            local n = name:lower()
            if n:find("enablemusic") or n:find("enableallsound") then pcall(Apply, true)
            elseif n:find("music") and Refresh then pcall(Refresh) end
        end
        return
    end
    if event == "PLAYER_LOGIN" then
        DB()
        pcall(Import)
        pcall(ns.Minimap_Update)
        return
    end
    if event == "PLAYER_ENTERING_WORLD" then
        if not E.handle then pcall(StopLeftover) end
        E.blocking = false
        if E.list or E.preview or E.paused then Block(true) end
        if C_Timer and C_Timer.After then C_Timer.After(1.5, function() pcall(Apply) end) else pcall(Apply) end
        pcall(MinimapPos)
        return
    end
    if event == "ZONE_CHANGED" then
        if frame and frame:IsShown() and M.tab == 1 then pcall(RefreshPlayer) end
        return
    end
    pcall(Apply)
end)
