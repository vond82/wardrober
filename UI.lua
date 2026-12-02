local W = Wardrober

function W.styleWindow(frame)
    frame:SetBackdrop({
        bgFile = 'Interface\\Buttons\\WHITE8X8',
        edgeFile = 'Interface\\DialogFrame\\UI-DialogBox-Border',
        edgeSize = 28,
        insets = {
            left = 9,
            right = 9,
            top = 9,
            bottom = 9
        }
    })
    frame:SetBackdropColor(0.17, 0.16, 0.15, 0.97)
    frame:SetBackdropBorderColor(0.82, 0.69, 0.42, 1)
end
function W.addRule(parent, y)
    local line = parent:CreateTexture(nil, 'ARTWORK')
    line:SetTexture('Interface\\Buttons\\WHITE8X8')
    line:SetVertexColor(0.62, 0.49, 0.28, 0.55)
    line:SetHeight(1)
    line:SetPoint('TOPLEFT', parent, 'TOPLEFT', 17, y)
    line:SetPoint('TOPRIGHT', parent, 'TOPRIGHT', -17, y)
end
local function addRowHighlight(row)
    local h = row:CreateTexture(nil, 'BACKGROUND')
    h:SetTexture('Interface\\Buttons\\WHITE8X8')
    h:SetVertexColor(0.73, 0.58, 0.28, 0.13)
    h:SetAllPoints(row)
    h:Hide()
    row.classicHighlight = h
end

local function hasBankTitle(frame, depth)
    if depth < 0 then
        return false
    end
    local regions = {frame:GetRegions()}
    for _, region in ipairs(regions) do
        if region and region.GetObjectType and region:GetObjectType() == 'FontString' then
            local value = region:GetText()
            if type(value) == 'string' and not (issecretvalue and issecretvalue(value)) and
                (value == 'Bank' or value:match("'s Bank$") or value:match('’s Bank$')) then
                return true
            end
        end
    end
    if depth > 0 then
        local children = {frame:GetChildren()}
        for _, child in ipairs(children) do
            if hasBankTitle(child, depth - 1) then
                return true
            end
        end
    end
    return false
end

local cachedBankWindow

local function isBankWindow(frame)
    if frame ~= W.panel and frame:IsShown() and frame:GetParent() == UIParent and frame:GetWidth() > 300 and
        frame:GetHeight() > 180 then

        local name = (frame:GetName() or ''):lower()

        return (name:find('baganator', 1, true) and name:find('bank', 1, true)) or hasBankTitle(frame, 2)
    end

    return false
end

local function findBankWindow()
    if cachedBankWindow then
        local ok, visible = pcall(function()
            return cachedBankWindow:IsVisible() and true or false
        end)

        if ok and visible then
            return cachedBankWindow
        end
    end

    cachedBankWindow = nil

    local frame = EnumerateFrames()

    while frame do
        local ok, matches = pcall(isBankWindow, frame)

        if ok and matches then
            cachedBankWindow = frame
            return frame
        end

        frame = EnumerateFrames(frame)
    end

    if BankFrame and BankFrame:IsShown() then
        cachedBankWindow = BankFrame
        return BankFrame
    end
end

-- bank takes priority when both windows are visible.
local function currentAnchorWindow()
    if not WardroberSettings then
        return
    end

    if not W.bankOpen then
        cachedBankWindow = nil
    end
    if W.bankOpen and WardroberSettings.bankAutoOpen then
        local bank = findBankWindow()
        if bank then
            return bank
        end
    end

    if WardroberSettings.charAutoOpen and CharacterFrame and CharacterFrame:IsShown() then
        return CharacterFrame
    end
end

function W.positionByWindow()
    if not W.panel or W.dragging then
        return
    end
    local anchor = currentAnchorWindow()
    if not anchor then
        W.restorePosition()
        return
    end
    local left, right = anchor:GetLeft(), anchor:GetRight()
    if not left or not right then
        return
    end
    local scale = W.panel:GetEffectiveScale()
    local uiScale = UIParent:GetEffectiveScale()
    local anchorScale = anchor:GetEffectiveScale()
    local screenWidth = UIParent:GetWidth() * uiScale / scale
    local windowLeft = left * anchorScale / scale
    local windowRight = right * anchorScale / scale

    local rightGap = (anchor == CharacterFrame) and 50 or 8
    local leftGap = 8
    local panelWidth = W.panel:GetWidth()
    local roomRight = screenWidth - windowRight
    local roomLeft = windowLeft
    local side
    if roomRight >= panelWidth + rightGap then
        side = 'right'
    elseif roomLeft >= panelWidth + leftGap then
        side = 'left'
    else
        side = (roomRight - rightGap) >= (roomLeft - leftGap) and 'right' or 'left'
    end
    local targetX = side == 'right' and windowRight + rightGap or windowLeft - panelWidth - leftGap
    targetX = math.max(0, math.min(screenWidth - panelWidth, targetX))
    local top = anchor:GetTop()
    if not top then
        return
    end
    local targetTop = top * anchorScale / scale
    local screenHeight = UIParent:GetHeight() * uiScale / scale
    targetTop = math.max(W.panel:GetHeight(), math.min(screenHeight, targetTop))
    local x = targetX * scale / uiScale
    local y = targetTop * scale / uiScale

    local point, relative, relativePoint, currentX, currentY = W.panel:GetPoint(1)

    if W.panel:GetNumPoints() ~= 1 or point ~= 'TOPLEFT' or relative ~= UIParent or relativePoint ~= 'BOTTOMLEFT' or
        math.abs(currentX - x) > 0.01 or math.abs(currentY - y) > 0.01 then

        W.panel:ClearAllPoints()
        W.panel:SetPoint('TOPLEFT', UIParent, 'BOTTOMLEFT', x, y)
    end

    W.bankAnchored = true
end

function W.restorePosition()
    if not W.panel or not W.bankAnchored then
        return
    end
    W.panel:ClearAllPoints()
    if W.manualPosition then
        W.panel:SetPoint(unpack(W.manualPosition))
    else
        W.panel:SetPoint('CENTER', UIParent, 'CENTER', 330, 0)
    end
    W.bankAnchored = false
end

function W.makePanel()
    W.panel = CreateFrame('Frame', 'WardroberPanel', UIParent, 'BackdropTemplate')
    W.panel:SetSize(428, 435);
    W.panel:SetPoint('CENTER', UIParent, 'CENTER', 330, 0)
    W.panel:SetFrameStrata('MEDIUM')
    W.panel:SetToplevel(true)
    W.styleWindow(W.panel)
    W.panel:EnableMouse(true);
    W.panel:SetMovable(true);
    W.panel:RegisterForDrag('LeftButton')
    W.panel:SetScript('OnDragStart', function(self)
        W.dragging = true
        self:StartMoving()
    end)
    W.panel:SetScript('OnDragStop', function(self)
        self:StopMovingOrSizing()
        W.dragging = false
        local point, relative, relativePoint, x, y = self:GetPoint(1)
        W.manualPosition = {point, relative, relativePoint, x, y}
        W.bankAnchored = false
    end)
    W.panel:SetScript('OnUpdate', function(self, elapsed)
        if W.dragging then
            return
        end
        W.bankAnchorElapsed = (W.bankAnchorElapsed or 0) + elapsed
        if W.bankAnchorElapsed >= 0.25 then
            W.bankAnchorElapsed = 0
            W.positionByWindow()
        end
    end)
    local title = W.panel:CreateFontString(nil, 'OVERLAY', 'GameFontNormalLarge');
    title:SetPoint('TOPLEFT', 18, -18);
    title:SetText(W.displayName)
    title:SetTextColor(1, 0.82, 0.36)
    W.addRule(W.panel, -42)
    local close = CreateFrame('Button', nil, W.panel, 'UIPanelCloseButton');
    close:SetPoint('TOPRIGHT', -5, -5);
    close:SetScript('OnClick', function()
        W.selectedSet = nil;
        W.autoOpenedByBank = false;
        W.details:Hide();
        W.panel:Hide()
    end)
    W.panel.rows = {}
    for i = 1, 10 do
        local row = CreateFrame('Frame', nil, W.panel);
        row:SetSize(398, 29)
        row:SetPoint('TOPLEFT', 15, -48 - (i - 1) * 31)
        addRowHighlight(row)
        local quickEquip = CreateFrame('Button', nil, row, 'UIPanelButtonTemplate')
        quickEquip:SetSize(60, 24)
        quickEquip:SetPoint('LEFT', 0, 0)

        quickEquip:SetScript('OnClick', function()
            if not row.setID then
                return
            end

            if W.bankOpen then
                W.openSwapDialog(row.setID)
            else
                W.apiCall('UseEquipmentSet', row.setID)
            end
        end)

        quickEquip:SetScript('OnEnter', function(self)
            GameTooltip:SetOwner(self, 'ANCHOR_RIGHT')
            GameTooltip:SetText(W.bankOpen and 'Swap to this set' or 'Equip this set')
            GameTooltip:Show()
        end)
        quickEquip:SetScript('OnLeave', function()
            GameTooltip:Hide()
        end)
        local checkIcon = quickEquip:CreateTexture(nil, 'OVERLAY')
        checkIcon:SetSize(19, 19)
        checkIcon:SetPoint('CENTER', 0, 0)
        checkIcon:SetTexture('Interface\\RaidFrame\\ReadyCheck-Ready')
        checkIcon:Hide()
        row.quickEquipCheck = checkIcon
        row.quickEquip = quickEquip
        local inspect = CreateFrame('Button', nil, row, 'UIPanelButtonTemplate');
        inspect:SetSize(150, 24);
        inspect:SetPoint('LEFT', 65, 0)
        inspect:SetScript('OnClick', function()
            if W.selectedSet == row.setID and W.details:IsShown() then
                W.selectedSet = nil
                W.details:Hide()
                return
            end

            W.selectedSet = row.setID
            local ok, err = pcall(W.refreshDetails)
            if not ok then
                W.say("Couldn't display set details")
            end
        end)
        row.inspect = inspect
        inspect:HookScript('OnEnter', function()
            row.classicHighlight:Show()
        end)
        inspect:HookScript('OnLeave', function()
            row.classicHighlight:Hide()
        end)
        local function button(text, x, dir)
            local b = CreateFrame('Button', nil, row, 'UIPanelButtonTemplate');
            b:SetSize(80, 24);
            b:SetPoint('LEFT', x, 0)
            b:SetText(text)
            b:SetScript('OnClick', function()
                local overrideShared = dir == 'deposit' and IsShiftKeyDown()
                W.request(row.setID, dir, overrideShared)
            end)

            if dir == 'deposit' then
                b:SetScript('OnEnter', function(self)
                    GameTooltip:SetOwner(self, 'ANCHOR_RIGHT')
                    GameTooltip:SetText('Deposit set')

                    if WardroberSettings.protectShared then
                        GameTooltip:AddLine('Items used in other sets will not be deposited', .4, 1, .5)
                        GameTooltip:AddLine('Shift-click to deposit all items', 1, 1, 1)
                    end

                    GameTooltip:Show()
                end)

                b:SetScript('OnLeave', function()
                    GameTooltip:Hide()
                end)
            end
            return b
        end
        row.deposit = button('Deposit', 220, 'deposit');
        row.withdraw = button('Withdraw', 304, 'withdraw')

        inspect:HookScript('OnEnter', function(self)
            GameTooltip:SetOwner(self, 'ANCHOR_RIGHT')
            GameTooltip:SetText('Set availability')

            GameTooltip:AddLine(('Available: %d/%d'):format(row.available, row.total), .4, 1, .5)

            if row.bank - row.cached > 0 then
                GameTooltip:AddLine(('Bank: %d'):format(row.bank - row.cached), .5, .8, 1)
            end

            if row.cached > 0 then
                GameTooltip:AddLine(('Bank (Syndicator): %d'):format(row.cached), .45, .60, .70)
            end

            if row.unknown > 0 then
                GameTooltip:AddLine(('Unknown / bank: %d'):format(row.unknown), .8, .7, .45)
            end

            if row.missing > 0 then
                GameTooltip:AddLine(('Missing: %d'):format(row.missing), 1, .35, .35)
            end

            GameTooltip:Show()
        end)

        inspect:HookScript('OnLeave', function()
            GameTooltip:Hide()
        end)
        W.panel.rows[i] = row
    end
    local hint = W.panel:CreateFontString(nil, 'OVERLAY', 'GameFontDisableSmall');
    hint:SetPoint('BOTTOM', 0, 17)
    hint:SetText('Click a set to inspect | /wr')
    W.panel.hint = hint
    local create = CreateFrame('Button', nil, W.panel, 'UIPanelButtonTemplate');
    create:SetSize(115, 24);
    create:SetPoint('BOTTOMLEFT', 15, 40);
    create:SetText('Create Set');
    create:SetScript('OnClick', W.createSet)
    W.panel.createButton = create
    W.panel:Hide()
    W.details = CreateFrame('Frame', 'WardroberDetails', W.panel, 'BackdropTemplate')
    W.details:SetSize(365, 630);
    W.details:SetPoint('TOPLEFT', W.panel, 'TOPRIGHT', 8, 0)
    W.styleWindow(W.details)
    W.details.heading = W.details:CreateFontString(nil, 'OVERLAY', 'GameFontNormalLarge');
    W.details.heading:SetPoint('TOPLEFT', 18, -18);
    W.details.heading:SetTextColor(1, 0.82, 0.36)
    W.addRule(W.details, -42)
    local detailClose = CreateFrame('Button', nil, W.details, 'UIPanelCloseButton');
    detailClose:SetPoint('TOPRIGHT', -5, -5)
    detailClose:SetScript('OnClick', function()
        W.selectedSet = nil;
        W.details:Hide()
    end)
    W.detailRows = {}
    for slot = 1, 19 do
        local row = CreateFrame('Frame', nil, W.details);
        row:SetSize(330, 26);
        row:SetPoint('TOPLEFT', 16, -49 - (slot - 1) * 26);
        addRowHighlight(row)
        row.icon = row:CreateTexture(nil, 'ARTWORK');
        row.icon:SetSize(22, 22);
        row.icon:SetPoint('LEFT', 0, 0)
        local iconBorder = row:CreateTexture(nil, 'OVERLAY');
        iconBorder:SetTexture('Interface\\Buttons\\UI-Quickslot2');
        iconBorder:SetSize(36, 36);
        iconBorder:SetPoint('CENTER', row.icon, 'CENTER', 0, 0)
        row.slotText = row:CreateFontString(nil, 'OVERLAY', 'GameFontDisableSmall');
        row.slotText:SetPoint('LEFT', row.icon, 'RIGHT', 5, 0);
        row.slotText:SetText(W.slotNames[slot])
        row.slotText:SetWidth(76);
        row.slotText:SetJustifyH('LEFT')
        row.name = row:CreateFontString(nil, 'OVERLAY', 'GameFontHighlightSmall');
        row.name:SetPoint('LEFT', row.slotText, 'RIGHT', 2, 0);
        row.name:SetWidth(139);
        row.name:SetJustifyH('LEFT');
        row.name:SetWordWrap(false)
        row.status = row:CreateFontString(nil, 'OVERLAY', 'GameFontHighlightSmall');
        row.status:SetPoint('LEFT', row.name, 'RIGHT', 2, 0);
        row.status:SetWidth(84);
        row.status:SetJustifyH('LEFT')
        row:EnableMouse(true)
        local rowSlot = slot
        row:SetScript('OnMouseUp', function(self, button)
            if button == 'RightButton' and not W.busy then
                W.updateOneSlot(rowSlot)
            end
        end)
        row:SetScript('OnEnter', function(self)
            self.classicHighlight:Show()
            if self.itemID then
                GameTooltip:SetOwner(self, 'ANCHOR_RIGHT');
                GameTooltip:SetHyperlink('item:' .. self.itemID)

                if self.cached then
                    GameTooltip:AddLine('Bank (Syndicator)', .45, .60, .70)
                end

                GameTooltip:Show()
            end
        end)
        row:SetScript('OnLeave', function(self)
            self.classicHighlight:Hide();
            GameTooltip:Hide()
        end)
        W.detailRows[slot] = row
    end
    W.details.buttons = {}
    local function action(label, x, w, fn)
        local b = CreateFrame('Button', nil, W.details, 'UIPanelButtonTemplate');
        b:SetSize(w, 24);
        b:SetPoint('BOTTOMLEFT', x, 47);
        b:SetText(label);
        b:SetScript('OnClick', fn)
        W.details.buttons[#W.details.buttons + 1] = b
    end
    action('Equip', 15, 75, W.equipSet);
    action('Update', 94, 75, W.updateSet);
    action('Rename', 173, 75, W.renameSet);
    action('Delete', 252, 95, W.deleteSet)
    local foot = W.details:CreateFontString(nil, 'OVERLAY', 'GameFontDisableSmall');
    foot:SetPoint('BOTTOM', 0, 17)
    foot:SetText('Right-click a slot to update it from equipped gear')
    W.details:Hide()
end

function W.setStatusText(message)
    if not W.panel or not W.panel.hint then
        return
    end

    local hint = W.panel.hint

    if message then
        hint:SetText(message)
        hint:SetTextColor(1, 0.82, 0.36)
    else
        hint:SetText('Click a set to inspect | /wr')
        hint:SetTextColor(0.5, 0.5, 0.5)
    end
end

function W.updateButtons()
    if not W.panel then
        return
    end

    for _, row in ipairs(W.panel.rows) do
        if row.setID then
            row.quickEquip:SetEnabled(not W.busy and not row.isEquipped)
            row.deposit:SetEnabled(not W.busy and W.bankOpen)
            row.withdraw:SetEnabled(not W.busy and W.bankOpen)
        end
    end

    W.panel.createButton:SetEnabled(not W.busy)

    for _, button in ipairs(W.details.buttons) do
        button:SetEnabled(not W.busy)
    end
end

function W.refresh()
    if not W.panel then
        W.makePanel()
    end
    local ids = C_EquipmentSet.GetEquipmentSetIDs() or {}
    local found = false
    local candidates = W.inventoryItems(W.bankOpen)
    local index = W.indexInventory(candidates)
    local cachedCounts = W.getCachedBankCounts()
    local selectedEntries, selectedMatches
    for i, row in ipairs(W.panel.rows) do
        local setID = ids[i];
        row.setID = setID
        if setID then
            local name, _, _, isEquipped = C_EquipmentSet.GetEquipmentSetInfo(setID)
            local entries, matches = W.resolveSet(setID, candidates, cachedCounts, index)

            local total = #entries
            local available, bank, cached, unknown, missing = 0, 0, 0, 0, 0

            for index in ipairs(entries) do
                local match = matches[index]

                if match then
                    if match.where == 'bank' then
                        bank = bank + 1

                        if match.cached then
                            cached = cached + 1
                        end
                    else
                        available = available + 1
                    end
                elseif W.bankOpen then
                    missing = missing + 1
                else
                    unknown = unknown + 1
                end
            end

            row.total = total
            row.available = available
            row.bank = bank
            row.cached = cached
            row.unknown = unknown
            row.missing = missing

            local label = name or ('Set ' .. setID)

            if available < total then
                local color

                if missing > 0 then
                    color = '|cffff5959'
                elseif unknown > 0 then
                    color = '|cffccb373'
                else
                    color = '|cff80ccff'
                end

                label = label .. ' ' .. color .. ('(%d/%d)'):format(available, total) .. '|r'
            end

            row.isEquipped = isEquipped
            row.inspect:SetText(label)
            if isEquipped then
                row.quickEquip:SetText('')
                row.quickEquipCheck:Show()
                row.quickEquip:Disable()
            else
                row.quickEquipCheck:Hide()
                row.quickEquip:SetText(W.bankOpen and 'Swap' or 'Equip')
            end
            row:Show()
            if W.selectedSet == setID then
                found = true
                selectedEntries = entries
                selectedMatches = matches
            end
        else
            row:Hide()
        end
    end
    local visibleCount = math.min(#ids, #W.panel.rows)
    local height = math.max(175, 48 + visibleCount * 31 + 66)
    if W.panel:GetHeight() ~= height then
        W.panel:SetHeight(height)
    end
    if not found then
        W.selectedSet = nil
    end
    W.updateButtons()
    local ok, err = pcall(W.refreshDetails, selectedEntries, selectedMatches)
    if not ok then
        W.say("Couldn't display set details")
    end
end
