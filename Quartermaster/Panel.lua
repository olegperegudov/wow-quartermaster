-- Quartermaster/Panel.lua — the window in the game's own style, as Hearth and Courier build theirs
-- (mock quartermaster.html, 26.11.2026; player report: "I open the auction house and the list
-- is already there, with how many to buy"). One row per item: icon, have / keep (keep is typed in the row), the count
-- to buy in gold; red rule when short, green when stocked. Drop an item from the bags on the dashed row to add it.
-- Opening the auction house rebuilds Auctionator's list "Quartermaster"; the red button there rebuilds it after buying.
-- At the bank, Balance moves the extra into the bank and takes what is missing out of it.
local ADDON, NS = ...
local Stock = NS.Stock

local W = 340
local CW = W - 46
local ROW_H = 34
local LIST_MAX = 300
local TOP = -32
local OWNER, LIST = "Quartermaster", "Quartermaster"
local DEFAULT_KEEP = 10

local GOLD, GOOD, BAD = { 1, 0.82, 0 }, { 0.2, 0.83, 0.37 }, { 1, 0.23, 0.18 }
-- the folded window (mock 11.12.2026, player report: "take the icons and the yellow numbers and push them together"): a column
-- titled QM, each row the rule, the icon and a big gold count of what is in the bags
local MINI_CW = 70
-- the game's red window buttons beside the X, as Spoken folds its window; the scroll bar's arrows, as ForeverFishing
local FOLD, UNFOLD = "Interface\\Buttons\\UI-Panel-SmallerButton-Up", "Interface\\Buttons\\UI-Panel-BiggerButton-Up"
local ARROW = "Interface\\Buttons\\UI-ScrollBar-Scroll%sButton-%s"
local MUTED = { 0.72, 0.67, 0.56 }

local db
local function DB()
    QuartermasterDB = QuartermasterDB or {}
    db = QuartermasterDB
    db.items = db.items or {}
    return db
end

local function Count(id) return C_Item.GetItemCount(id, db.bank and true or false) or 0 end

-- the name Auctionator searches for; nil until the game has the item cached (it asks, and the panel redraws)
local function Name(id)
    local n = C_Item.GetItemNameByID(id)
    if not n then C_Item.RequestLoadItemDataByID(id) end
    return n
end

local function Auctionator1() return Auctionator and Auctionator.API and Auctionator.API.v1 end

-- Auctionator's list "Quartermaster": what is short, each with the count to buy. Returns how many items it holds.
local function MakeList()
    DB()
    local a = Auctionator1()
    if not (a and a.CreateShoppingList) then return nil end
    local terms = Stock.Terms((Stock.Rows(db.items, Count)), Name)
    local out = {}
    for _, t in ipairs(terms) do
        out[#out + 1] = a.ConvertToSearchString(OWNER, { searchString = t[1], isExact = true, quantity = t[2] })
    end
    a.CreateShoppingList(OWNER, LIST, out)
    return #out
end
NS.MakeList = MakeList

-- ── Balance at the bank ──
-- bag ids as Syndicator lists them for Forever: the backpack and four bags; the character bank tabs (retail-style
-- bank), or the classic bank and its bag slots on a client without tabs
local BAGS = { 0, 1, 2, 3, 4 }
local BANK = {}
for i = 1, 9 do local b = Enum.BagIndex["CharacterBankTab_" .. i]; if b then BANK[#BANK + 1] = b end end
if #BANK == 0 then
    BANK[1] = Enum.BagIndex.Bank or -1
    for i = 1, 7 do BANK[#BANK + 1] = NUM_BAG_SLOTS + i end
end

local function Slots()
    local out = {}
    for _, list in ipairs({ BAGS, BANK }) do
        local bank = list == BANK or nil
        for _, bag in ipairs(list) do
            for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
                local info = C_Container.GetContainerItemInfo(bag, slot)
                local id = info and info.itemID
                out[#out + 1] = { bag = bag, slot = slot, bank = bank, id = id, count = info and info.stackCount or 0,
                    locked = info and info.isLocked or false, max = id and C_Item.GetItemMaxStackSizeByID(id) or 1 }
            end
        end
    end
    return out
end

local bankOpen = false
local ticker, steps, quiet, phase
-- the game's own sorts first (as Baganator calls them on Forever): they join split stacks. One at a time, each after
-- a quiet moment: both at once gave "Item is locked", the bank sort hit what the bag sort held (player report 28.11.2026)
local SORTS = { function() C_Container.SortBags() end, function() C_Container.SortBank(Enum.BankType.Character) end }
local MAX_STEPS, TICK = 60, 0.25

local function Stop()
    if ticker then ticker:Cancel() end
    ticker = nil
end

-- one move per quiet moment: nothing locked and nothing on the cursor for two ticks in a row. A move locks both slots
-- until the server answers, and the sort before it moves many; acting on a half-moved bag gave "Couldn't split those
-- items" (player report 27.11.2026, potions lying 1 + 4).
local function Tick()
    if not bankOpen or InCombatLockdown() or steps <= 0 then return Stop() end
    local slots = Slots()
    local busy = GetCursorInfo() ~= nil
    for _, sl in ipairs(slots) do if sl.locked then busy = true end end
    if busy then quiet = 0; return end
    quiet = quiet + 1
    if quiet < 2 then return end
    if phase <= #SORTS then
        SORTS[phase]()
        phase, quiet = phase + 1, -2
        return
    end
    quiet, steps = 0, steps - 1
    local m = Stock.Move(db.items, slots)
    if m == "wait" then return end
    if m == "full" then UIErrorsFrame:AddMessage("Quartermaster: no room to move items", 1, 0.1, 0.1); return Stop() end
    if not m then return Stop() end
    if m.n < m.from.count then
        C_Container.SplitContainerItem(m.from.bag, m.from.slot, m.n)
    else
        C_Container.PickupContainerItem(m.from.bag, m.from.slot)
    end
    C_Container.PickupContainerItem(m.to.bag, m.to.slot)
    ClearCursor()
end

local function Balance()
    DB()
    if not bankOpen or ticker then return end
    SORTS[1]()
    steps, quiet, phase = MAX_STEPS, -2, 2
    ticker = C_Timer.NewTicker(TICK, Tick)
end
NS.Balance = Balance

-- ── the window ──
local panel, drop
local rows = {}
local Render

local function Font(parent, object, color)
    local fs = parent:CreateFontString(nil, "ARTWORK", object)
    if color then fs:SetTextColor(unpack(color)) end
    return fs
end

local function Fill(parent, layer, color)
    local t = parent:CreateTexture(nil, layer)
    t:SetColorTexture(unpack(color))
    return t
end

local function Add(id)
    DB()
    for _, it in ipairs(db.items) do if it.id == id then return end end
    db.items[#db.items + 1] = { id = id, keep = DEFAULT_KEEP }
    Name(id)
    Render()
end

-- an item on the cursor (picked up from the bags) lands in the list
local function TakeCursor()
    local kind, id = GetCursorInfo()
    if kind ~= "item" then return end
    ClearCursor()
    Add(id)
end

-- the whole window takes a dropped item, not only the dashed row (player report 27.11.2026): every part that catches the mouse
local function Catch(f)
    f:SetScript("OnReceiveDrag", TakeCursor)
    f:SetScript("OnMouseUp", TakeCursor)
end

local function Row(parent)
    local r = CreateFrame("Frame", nil, parent)
    r:SetSize(CW, ROW_H)
    r.bg = Fill(r, "BACKGROUND", { 0.12, 0.11, 0.09, 0.7 })
    r.bg:SetAllPoints()
    r.rule = Fill(r, "ARTWORK", GOLD)
    r.rule:SetWidth(2)
    r.rule:SetPoint("TOPLEFT")
    r.rule:SetPoint("BOTTOMLEFT")
    r.slot = CreateFrame("Button", nil, r)
    r.slot:SetSize(28, 28)
    r.slot:SetPoint("LEFT", 8, 0)
    r.icon = r.slot:CreateTexture(nil, "ARTWORK")
    r.icon:SetAllPoints()
    r.slot:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetItemByID(r.id)
        GameTooltip:Show()
    end)
    r.slot:SetScript("OnLeave", function() GameTooltip:Hide() end)
    r.slot:SetScript("OnReceiveDrag", TakeCursor)
    r.slot:SetScript("OnClick", TakeCursor)
    r.del = CreateFrame("Button", nil, r, "UIPanelCloseButton")
    r.del:SetSize(22, 22)
    r.del:SetPoint("RIGHT", -2, 0)
    r.del:SetScript("OnClick", function()
        for i, it in ipairs(db.items) do if it.id == r.id then table.remove(db.items, i) break end end
        Render()
    end)
    r.buy = Font(r, "GameFontNormalLarge", GOLD)
    r.buy:SetPoint("RIGHT", r.del, "LEFT", -4, 0)
    r.buy:SetWidth(30)
    r.buy:SetJustifyH("RIGHT")
    r.keep = CreateFrame("EditBox", nil, r, "InputBoxTemplate")
    r.keep:SetSize(34, 20)
    r.keep:SetPoint("RIGHT", r.buy, "LEFT", -24, 0)
    r.keep:SetAutoFocus(false)
    r.keep:SetNumeric(true)
    r.keep:SetMaxLetters(4)
    r.keep:SetJustifyH("CENTER")
    local function Keep(self)
        local n = tonumber(self:GetText())
        for _, it in ipairs(db.items) do if it.id == r.id and n then it.keep = n end end
        self:ClearFocus()
        Render()
    end
    r.keep:SetScript("OnEnterPressed", Keep)
    r.keep:SetScript("OnEditFocusLost", Keep)
    r.keep:SetScript("OnEscapePressed", function(self) self:ClearFocus(); Render() end)
    -- up and down beside the box (player report 11.12.2026: "so I can press them, not only type the number")
    local function Arrow(dir, d)
        local b = CreateFrame("Button", nil, r)
        b:SetSize(16, 13)
        b:SetNormalTexture(ARROW:format(dir, "Up"))
        b:SetPushedTexture(ARROW:format(dir, "Down"))
        b:SetHighlightTexture(ARROW:format(dir, "Highlight"), "ADD")
        for _, t in ipairs({ b:GetNormalTexture(), b:GetPushedTexture(), b:GetHighlightTexture() }) do
            t:SetTexCoord(0.2, 0.8, 0.25, 0.75) -- the art has a transparent frame around it
        end
        b:SetScript("OnClick", function()
            for _, it in ipairs(db.items) do if it.id == r.id then it.keep = math.max(0, it.keep + d) end end
            Render()
        end)
        return b
    end
    r.up, r.down = Arrow("Up", 1), Arrow("Down", -1)
    r.up:SetPoint("BOTTOMLEFT", r.keep, "RIGHT", 2, 0)
    r.down:SetPoint("TOPLEFT", r.keep, "RIGHT", 2, 0)
    r.have = Font(r, "GameFontHighlightSmall")
    r.have:SetPoint("RIGHT", r.keep, "LEFT", -8, 0)
    r.name = Font(r, "GameFontHighlight")
    r.name:SetPoint("LEFT", r.slot, "RIGHT", 8, 0)
    r.name:SetPoint("RIGHT", r.have, "LEFT", -6, 0)
    r.name:SetJustifyH("LEFT")
    r.name:SetWordWrap(false)
    r.count = Font(r, "GameFontNormalHuge", GOLD)
    r.count:SetPoint("RIGHT", -4, 0)
    r.full = { r.name, r.have, r.keep, r.up, r.down, r.buy, r.del }
    return r
end

local function Paint(r, v)
    r.id = v.id
    r.icon:SetTexture(C_Item.GetItemIconByID(v.id))
    local name, q = Name(v.id), C_Item.GetItemQualityByID(v.id)
    local col = q and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
    r.name:SetText(name or ("item " .. v.id))
    r.name:SetTextColor(col and col.r or 1, col and col.g or 1, col and col.b or 1)
    local ok = v.buy == 0
    r.have:SetText(("%d /"):format(v.have))
    r.have:SetTextColor(unpack(ok and GOOD or BAD))
    if not r.keep:HasFocus() then r.keep:SetText(tostring(v.keep)) end
    r.buy:SetText(ok and "" or tostring(v.buy))
    r.rule:SetColorTexture(unpack(ok and GOOD or BAD))
    r.bg:SetColorTexture(unpack(ok and { 0.09, 0.14, 0.10, 0.85 } or { 0.12, 0.11, 0.09, 0.7 }))
    local mini = db.mini
    for _, part in ipairs(r.full) do part:SetShown(not mini) end
    r.count:SetShown(mini)
    r:SetWidth(mini and MINI_CW or CW)
    if mini then -- folded: what is in the bags; the rule green when kept, yellow from half, red below half
        r.count:SetText(tostring(v.have))
        r.rule:SetColorTexture(unpack(ok and GOOD or (v.have * 2 >= v.keep and GOLD or BAD)))
    end
end

Render = function()
    if not (panel and panel:IsShown()) then return end
    DB()
    local list, short = Stock.Rows(db.items, Count)
    if db.mini then -- folded, the most missing first (player report 11.12.2026: "many consumables don't fit; red on top")
        local at = {}
        for i, v in ipairs(list) do at[v] = i end
        local function Full(v) return v.keep > 0 and v.have / v.keep or math.huge end
        table.sort(list, function(a, b)
            if Full(a) ~= Full(b) then return Full(a) < Full(b) end
            return at[a] < at[b]
        end)
        -- stocked rows sank to the bottom: cut them off (player report 28.12.2026: "only the yellow and the red")
        while db.hideStocked and list[1] and list[#list].buy == 0 do list[#list] = nil end
    end
    local y = 0
    for i, v in ipairs(list) do
        local r = rows[i] or Row(panel.scroll.content)
        rows[i] = r
        Paint(r, v)
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", panel.scroll.content, "TOPLEFT", 0, -y)
        r:Show()
        y = y + ROW_H + 4
    end
    for i = #list + 1, #rows do rows[i]:Hide() end
    local mini = db.mini
    drop:ClearAllPoints()
    drop:SetPoint("TOPLEFT", panel.scroll.content, "TOPLEFT", 0, -y)
    drop:SetShown(not mini)
    if not mini then y = y + ROW_H end
    local h = math.min(y, LIST_MAX)
    panel.scroll.content:SetHeight(y)
    panel.scroll:SetHeight(h)
    panel.foot:ClearAllPoints()
    panel.foot:SetPoint("TOPLEFT", 14, TOP - 12 - h)
    panel.foot:SetText(short > 0 and ("|cff33d35e%d|r item%s short"):format(short, short == 1 and "" or "s") or "all stocked")
    panel.balance:ClearAllPoints()
    panel.balance:SetPoint("TOP", panel, "TOP", -10, TOP - 6 - h)
    panel.balance:SetEnabled(bankOpen)
    panel.bank:ClearAllPoints()
    panel.bank:SetPoint("TOPRIGHT", -90, TOP - 6 - h)
    panel.bank:SetChecked(db.bank and true or false)
    panel.hide:ClearAllPoints()
    panel.hide:SetPoint("TOPLEFT", 10, TOP - 30 - h)
    panel.hide:SetChecked(db.hideStocked and true or false)
    local toBuy = 0
    for _, v in ipairs(list) do toBuy = toBuy + v.buy end
    panel.toBuy:SetText(toBuy > 0 and (toBuy .. " to buy") or "")
    for _, part in ipairs(panel.full) do part:SetShown(not mini) end
    local none = mini and #list == 0 and #db.items > 0 -- every row hidden: say so, not an empty box
    panel.foot:SetShown(not mini or none)
    panel.scroll:SetShown(not none)
    panel:SetWidth(mini and MINI_CW + 46 or W)
    panel.scroll:SetWidth(mini and MINI_CW or CW)
    panel.scroll.content:SetWidth(mini and MINI_CW or CW)
    if panel.TitleText then panel.TitleText:SetText(mini and "QM" or "Quartermaster") end
    panel.fold.icon:SetTexture(mini and UNFOLD or FOLD)
    panel:SetHeight(-TOP + h + (none and 32 or mini and 12 or 68))
end
NS.Render = Render

local function Build()
    DB()
    panel = CreateFrame("Frame", "QuartermasterPanel", UIParent, "BasicFrameTemplate")
    panel:SetSize(W, 200)
    panel:SetFrameStrata("MEDIUM")
    panel:SetClampedToScreen(true)
    panel:SetMovable(true)
    panel:EnableMouse(true)
    panel:RegisterForDrag("LeftButton")
    panel:SetScript("OnShow", function() Render() end) -- hidden by another addon it missed the bag updates
    panel:SetScript("OnDragStart", panel.StartMoving)
    Catch(panel)
    panel:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local p, _, rp, x, y = self:GetPoint()
        db.pos = { p, rp, x, y }
    end)
    if db.pos then panel:SetPoint(db.pos[1], UIParent, db.pos[2], db.pos[3], db.pos[4]) else panel:SetPoint("CENTER", 300, 0) end
    if panel.TitleText then panel.TitleText:SetText("Quartermaster") end
    panel.CloseButton:SetScript("OnClick", function() NS.Show(false) end)
    -- fold into the QM column and back; the window remembers which it was. Built as the bag window's buttons beside its
    -- X (Baganator: the game's red button, an icon in the middle, flush to the X, as tall as it; player report 11.12.2026: "the
    -- same size as the cross"); the icon is the arrow of the game's own fold button, its red frame cut off
    panel.fold = CreateFrame("Button", "QuartermasterFold", panel, "UIPanelButtonTemplate")
    panel.fold:SetWidth(24)
    panel.fold:SetPoint("TOPRIGHT", panel.CloseButton, "TOPLEFT", 0, 0)
    panel.fold:SetPoint("BOTTOMRIGHT", panel.CloseButton, "BOTTOMLEFT", 0, 0)
    panel.fold.icon = panel.fold:CreateTexture(nil, "ARTWORK")
    panel.fold.icon:SetSize(14, 14)
    panel.fold.icon:SetPoint("CENTER")
    panel.fold.icon:SetTexCoord(0.3, 0.7, 0.3, 0.7)
    panel.fold:SetScript("OnClick", function() db.mini = not db.mini or nil; Render() end)
    panel.toBuy = Font(panel, "GameFontHighlightSmall", MUTED)
    panel.toBuy:SetPoint("RIGHT", panel.fold, "LEFT", -2, 0)

    panel.scroll = CreateFrame("ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate")
    panel.scroll:SetPoint("TOPLEFT", 12, TOP - 4)
    panel.scroll:SetSize(CW, 10)
    panel.scroll.content = CreateFrame("Frame", nil, panel.scroll)
    panel.scroll.content:SetSize(CW, 10)
    panel.scroll.content:EnableMouse(true)
    Catch(panel.scroll.content)
    panel.scroll:SetScrollChild(panel.scroll.content)

    -- the dashed row: drop an item from the bags here (or click it holding one)
    drop = CreateFrame("Button", "QuartermasterDrop", panel.scroll.content)
    drop:SetSize(CW, ROW_H - 4)
    for _, side in ipairs({ { "TOPLEFT", "TOPRIGHT", 0, 1 }, { "BOTTOMLEFT", "BOTTOMRIGHT", 0, 1 }, { "TOPLEFT", "BOTTOMLEFT", 1, 0 }, { "TOPRIGHT", "BOTTOMRIGHT", 1, 0 } }) do
        local t = Fill(drop, "BORDER", { 0.55, 0.51, 0.44, 0.6 })
        t:SetPoint(side[1])
        t:SetPoint(side[2])
        if side[3] == 1 then t:SetWidth(1) else t:SetHeight(1) end
    end
    -- an empty bag slot from the game's own art (player report 27.11.2026: "a black square is ugly, take the empty slot with
    -- rounded corners, as in the bag"): the retail atlas Baganator uses, else the classic backpack slot
    local slot = drop:CreateTexture(nil, "ARTWORK")
    if not slot:SetAtlas("bags-item-slot64") then slot:SetTexture("Interface\\PaperDoll\\UI-Backpack-EmptySlot") end
    slot:SetSize(26, 26)
    slot:SetPoint("LEFT", 8, 0)
    local hint = Font(drop, "GameFontDisableSmall")
    hint:SetPoint("LEFT", slot, "RIGHT", 10, 0)
    hint:SetText("Drop an item here")
    drop:SetScript("OnReceiveDrag", TakeCursor)
    drop:SetScript("OnClick", TakeCursor)

    panel.foot = Font(panel, "GameFontHighlightSmall", MUTED)
    panel.bank = CreateFrame("CheckButton", "QuartermasterBank", panel, "UICheckButtonTemplate")
    panel.bank:SetSize(22, 22)
    panel.bank:SetScript("OnClick", function(self) db.bank = self:GetChecked() and true or false; Render() end)
    local bankText = Font(panel, "GameFontHighlightSmall")
    bankText:SetPoint("LEFT", panel.bank, "RIGHT", 2, 0)
    bankText:SetText("Count bank")
    panel.hide = CreateFrame("CheckButton", "QuartermasterHideStocked", panel, "UICheckButtonTemplate")
    panel.hide:SetSize(22, 22)
    panel.hide:SetScript("OnClick", function(self) db.hideStocked = self:GetChecked() and true or nil; Render() end)
    local hideText = Font(panel, "GameFontHighlightSmall")
    hideText:SetPoint("LEFT", panel.hide, "RIGHT", 2, 0)
    hideText:SetText("Hide stocked when folded")
    panel.balance = CreateFrame("Button", "QuartermasterBalance", panel, "UIPanelButtonTemplate")
    panel.balance:SetText("Balance")
    panel.balance:SetSize(72, 22)
    panel.balance:SetScript("OnClick", Balance)
    panel.balance:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine("Balance")
        GameTooltip:AddLine(bankOpen and "Extra goes to the bank, missing comes out of it." or "Open the bank first.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    panel.balance:SetScript("OnLeave", function() GameTooltip:Hide() end)
    panel.full = { panel.bank, bankText, panel.hide, hideText, panel.balance, panel.toBuy } -- folded, the footer goes
end

NS.Show = function(on)
    if on == nil then on = not (panel and panel:IsShown()) end
    if on and not panel then Build() end
    if panel then panel:SetShown(on) end
    if on then Render() end
end

-- the red button on the auction house: rebuild the list after buying part of it
local ahButton
local function AHButton()
    local host = AuctionatorShoppingFrame or AuctionHouseFrame
    if ahButton or not host then return end
    ahButton = CreateFrame("Button", "QuartermasterAHButton", host, "UIPanelButtonTemplate")
    ahButton:SetText("Quartermaster")
    ahButton:SetSize(120, 22)
    ahButton:SetPoint("TOPRIGHT", host, "TOPRIGHT", -30, -30)
    ahButton:SetScript("OnClick", function() MakeList() end)
end

-- the minimap button, as Hearth and Courier: LibDBIcon when some addon brought it, so the minimap's addon list collects
-- it (player report 27.11.2026: "I don't see Quartermaster in the minimap list")
local function Minimap()
    local ldb = LibStub and LibStub("LibDataBroker-1.1", true)
    local icon = LibStub and LibStub("LibDBIcon-1.0", true)
    if not (ldb and icon) then return end
    db.minimap = db.minimap or {}
    local obj = ldb:NewDataObject(ADDON, {
        type = "launcher", icon = "Interface\\Icons\\INV_Misc_Bag_10", label = "Quartermaster",
        OnClick = function() NS.Show() end,
        OnTooltipShow = function(tip) tip:AddLine("Quartermaster"); tip:AddLine("Click: show or hide", 1, 1, 1) end,
    })
    icon:Register(ADDON, obj, db.minimap)
end

BINDING_HEADER_QUARTERMASTER = "Quartermaster"
BINDING_NAME_QUARTERMASTER_TOGGLE = "Show / hide Quartermaster"
function Quartermaster_Toggle() NS.Show() end

SLASH_QUARTERMASTER1 = "/qm"
SLASH_QUARTERMASTER2 = "/quartermaster"
SlashCmdList.QUARTERMASTER = function() NS.Show() end

local driver = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_LOGIN", "AUCTION_HOUSE_SHOW", "BAG_UPDATE_DELAYED", "GET_ITEM_INFO_RECEIVED", "BANKFRAME_OPENED",
    "BANKFRAME_CLOSED" }) do driver:RegisterEvent(e) end
driver:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        DB()
        for _, it in ipairs(db.items) do Name(it.id) end -- names cached before the first auction house visit
        Minimap()
    elseif event == "AUCTION_HOUSE_SHOW" then
        MakeList()
        C_Timer.After(0, AHButton) -- Auctionator builds its Shopping tab on this same event; ours goes on it a frame later
    else
        if event == "BANKFRAME_OPENED" or event == "BANKFRAME_CLOSED" then
            bankOpen = event == "BANKFRAME_OPENED"
            if not bankOpen then Stop() end
        end
        Render()
    end
end)
