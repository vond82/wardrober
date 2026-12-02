local W = Wardrober

local function sharedItems(source, target)
    local targetGUIDs = {}
    local shared = {}
    local sharedCount = 0

    for _, item in ipairs(target) do
        targetGUIDs[item.guid] = true
    end

    for _, item in ipairs(source) do
        if targetGUIDs[item.guid] then
            shared[item.guid] = true
            sharedCount = sharedCount + 1
        end
    end

    return shared, sharedCount, targetGUIDs
end

local function getEquippedSet()
    local ids = C_EquipmentSet.GetEquipmentSetIDs() or {}

    for _, setID in ipairs(ids) do
        local _, _, _, isEquipped = C_EquipmentSet.GetEquipmentSetInfo(setID)

        if isEquipped then
            return setID
        end
    end
end

local function isGeneralBag(bag)
    local _, family = C_Container.GetContainerNumFreeSlots(bag)
    return family == 0
end

local function planTransferOrder(plan)
    local queue = {}
    local bagDeposits = {}
    local equippedDeposits = {}

    local freeBank = plan.freeBank
    local freeBags = plan.freeBags

    -- deposit items already in the bags first so we free up space
    for _, item in ipairs(plan.deposits) do
        if item.where == 'bags' then
            bagDeposits[#bagDeposits + 1] = item
        else
            equippedDeposits[#equippedDeposits + 1] = item
        end
    end

    local bagIndex = 1
    local equippedIndex = 1
    local withdrawIndex = 1

    local function addToQueue(item, direction)
        queue[#queue + 1] = {
            id = item.id,
            guid = item.guid,
            where = item.where,
            direction = direction
        }
    end

    while bagIndex <= #bagDeposits or equippedIndex <= #equippedDeposits or withdrawIndex <= #plan.withdrawals do

        if freeBank > 0 and bagIndex <= #bagDeposits then
            local item = bagDeposits[bagIndex]

            addToQueue(item, 'deposit')
            bagIndex = bagIndex + 1
            freeBank = freeBank - 1

            if isGeneralBag(item.bag) then
                freeBags = freeBags + 1
            end

            -- Equipped items need a temporary bag slot.
        elseif freeBank > 0 and freeBags > 0 and equippedIndex <= #equippedDeposits then

            addToQueue(equippedDeposits[equippedIndex], 'deposit')
            equippedIndex = equippedIndex + 1
            freeBank = freeBank - 1

        elseif freeBags > 0 and withdrawIndex <= #plan.withdrawals then
            addToQueue(plan.withdrawals[withdrawIndex], 'withdraw')
            withdrawIndex = withdrawIndex + 1
            freeBank = freeBank + 1
            freeBags = freeBags - 1

        else
            if freeBank == 0 and freeBags == 0 then
                return nil, 'Not enough bank or bag space'
            elseif freeBank == 0 then
                return nil, 'Not enough bank space'
            else
                return nil, 'Not enough bag space'
            end
        end
    end

    return queue, freeBank, freeBags
end

-- calculate bagspace after equipping
local function calculateEquipSpace(plan, target, candidates, targetGUIDs)
    local deposited = {}
    local ignored = C_EquipmentSet.GetIgnoredSlots(plan.targetID) or {}

    local enteringBags = 0
    local leavingBags = 0

    for _, item in ipairs(plan.deposits) do
        deposited[item.guid] = true
    end

    for _, item in ipairs(target) do
        if item.where == 'bank' or (item.where == 'bags' and isGeneralBag(item.bag)) then
            leavingBags = leavingBags + 1
        end
    end

    for _, item in ipairs(candidates) do
        if item.where == 'equipped' and not deposited[item.guid] and not targetGUIDs[item.guid] and
            not ignored[item.slot] then

            enteringBags = enteringBags + 1
        end
    end

    return plan.bagsAfter + leavingBags - enteringBags
end

-- look for changes midswap
local function getSetSnapshot(setID, entries)
    if not C_EquipmentSet.GetEquipmentSetInfo(setID) then
        return nil
    end

    local snapshot = {}
    local ignored = C_EquipmentSet.GetIgnoredSlots(setID) or {}
    local ids = C_EquipmentSet.GetItemIDs(setID) or {}

    for slot = 1, 19 do
        snapshot[#snapshot + 1] = tostring(ids[slot] or 0)
        snapshot[#snapshot + 1] = ignored[slot] and '1' or '0'
    end

    for _, entry in ipairs(entries) do
        snapshot[#snapshot + 1] = entry.slot .. ':' .. tostring(entry.guid)
    end

    return table.concat(snapshot, '|')
end

function W.buildSwapPlan(targetID, depositPrevious, sourceID, protectShared)
    if not W.bankOpen then
        return nil, 'Open your bank first'
    end

    if W.busy then
        return nil, 'Wait for current transfer to finish'
    end

    if not C_EquipmentSet.GetEquipmentSetInfo(targetID) then
        return nil, 'This set no longer exists'
    end
    -- don't look up the equipped set twice
    if sourceID == nil then
        sourceID = getEquippedSet()
    end

    if sourceID == targetID then
        return nil, 'This set is already equipped'
    end

    local candidates = W.inventoryItems(true)
    local index = W.indexInventory(candidates)

    local targetEntries = W.setItems(targetID)
    local target, err = W.matchByGUID(targetEntries, index)

    if not target then
        return nil, err
    end

    local source = {}

    if sourceID then
        source, err = W.matchByGUID(W.setItems(sourceID), index)

        if not source then
            return nil, err
        end
    end

    local shared, sharedCount, targetGUIDs = sharedItems(source, target)

    local plan = {
        targetID = targetID,
        targetSnapshot = getSetSnapshot(targetID, targetEntries),
        deposits = {},
        withdrawals = {},
        sharedCount = sharedCount,
        protectedCount = 0,
        protectableCount = 0,
        freeBank = W.countEmptyBankSlots(),
        freeBags = W.countEmptyBagSlots()
    }

    if depositPrevious and sourceID then
        if protectShared == nil then
            protectShared = WardroberSettings.protectShared
        end

        local protected = W.getGUIDs(sourceID, targetID)

        for _, item in ipairs(source) do
            if not shared[item.guid] and item.where ~= 'bank' then
                if protected[item.guid] then
                    plan.protectableCount = plan.protectableCount + 1
                end

                if protectShared and protected[item.guid] then
                    plan.protectedCount = plan.protectedCount + 1
                else
                    plan.deposits[#plan.deposits + 1] = item
                end
            end
        end
    end

    for _, item in ipairs(target) do
        if item.where == 'bank' then
            plan.withdrawals[#plan.withdrawals + 1] = item
        end
    end

    local queue, bankAfter, bagsAfter = planTransferOrder(plan)

    if not queue then
        plan.error = bankAfter
    else
        plan.queue = queue
        plan.bankAfter = bankAfter
        plan.bagsAfter = bagsAfter

        plan.bagsAfterEquip = calculateEquipSpace(plan, target, candidates, targetGUIDs)

        if plan.bagsAfterEquip < 0 then
            plan.error = 'Not enough bag space to equip set'
        end
    end

    return plan
end

function W.executeSwap(targetID, depositPrevious, preparedPlan)
    if W.busy then
        W.say('Wait for current transfer to finish')
        return
    end
    if InCombatLockdown() then
        W.say('Can\'t swap in combat')
        return
    end

    if CursorHasItem and CursorHasItem() then
        W.say('Put down the item you\'re holding first')
        return
    end

    local plan, err = preparedPlan, nil

    if not plan then
        plan, err = W.buildSwapPlan(targetID, depositPrevious)
    end

    if not plan then
        W.say(err)
        return
    end

    if plan.error then
        W.say(plan.error)
        return
    end

    local queue = plan.queue
    local equippedCount = 0

    for _, item in ipairs(queue) do
        if not item.guid then
            W.say('Couldn\'t identify an item')
            return
        end

        if item.where == 'equipped' then
            equippedCount = equippedCount + 1
        end
    end

    local targetName = C_EquipmentSet.GetEquipmentSetInfo(targetID) or 'set'
    W.runTransferQueue(queue, 'Swap', equippedCount, function(success)
        if not success then
            return
        end

        if InCombatLockdown() then
            W.say("Can't equip sets in combat")
            return
        end

        if CursorHasItem and CursorHasItem() then
            W.say('Put down the item you\'re holding first')
            return
        end

        -- make sure all items from chosen set are available before equipping the set
        local entries = W.setItems(targetID)
        local index = W.indexInventory(W.inventoryItems(false))
        local matches, err = W.matchByGUID(entries, index)

        if not matches then
            W.say(err)
            return
        end

        if getSetSnapshot(targetID, entries) ~= plan.targetSnapshot then
            W.say('Swap stopped – the set was changed')
            return
        end

        W.setStatusText('Equipping ' .. targetName .. '...')
        if not W.apiCall('UseEquipmentSet', targetID) then
            W.setStatusText()
            return
        end

        local started = GetTime()

        local function verifyEquip()
            local name, _, _, isEquipped = C_EquipmentSet.GetEquipmentSetInfo(targetID)

            if isEquipped then
                W.busy = false
                W.setStatusText()
                W.updateButtons()
                W.say('Equipped ' .. (name or targetName))
                W.scheduleRefresh()
            elseif GetTime() - started >= 3 then
                W.busy = false
                W.setStatusText()
                W.updateButtons()
                W.say("Couldn't equip " .. targetName)
                W.scheduleRefresh()
            else
                C_Timer.After(0.15, verifyEquip)
            end
        end

        W.busy = true
        C_Timer.After(0.15, verifyEquip)
    end, 'Swapping to ' .. targetName)
end

function W.makeSwapDialog()
    local f = CreateFrame('Frame', 'WardroberSwapDialog', W.panel, 'BackdropTemplate')

    f:SetSize(340, 340)
    f:SetPoint('CENTER', UIParent, 'CENTER')
    f:SetFrameStrata('FULLSCREEN_DIALOG')
    f:EnableMouse(true)
    f:SetClampedToScreen(true)

    W.styleWindow(f)

    local function text(template, x, y)
        local t = f:CreateFontString(nil, 'OVERLAY', template)
        t:SetPoint('TOPLEFT', x, y)
        return t
    end

    local title = text('GameFontNormalLarge', 18, -18)
    title:SetText('Swap equipment set')
    title:SetTextColor(1, 0.82, 0.36)

    W.addRule(f, -42)

    f.route = text('GameFontNormal', 18, -55)

    f.withdraw = text('GameFontHighlight', 18, -84)
    f.shared = text('GameFontHighlight', 18, -105)

    f.deposit = CreateFrame('CheckButton', nil, f, 'UICheckButtonTemplate')
    f.deposit:SetPoint('TOPLEFT', 12, -124)
    f.deposit:SetSize(28, 28)

    f.depositLabel = text('GameFontHighlight', 42, -132)

    f.protect = CreateFrame('CheckButton', nil, f, 'UICheckButtonTemplate')
    f.protect:SetPoint('TOPLEFT', 12, -154)
    f.protect:SetSize(28, 28)

    f.protectLabel = text('GameFontHighlight', 42, -162)

    W.addRule(f, -190)

    f.spaceHeader = text('GameFontNormal', 18, -203)
    f.spaceHeader:SetText('Free slots: current / after')

    f.bankSpace = text('GameFontHighlight', 18, -225)
    f.bagSpace = text('GameFontHighlight', 18, -246)

    f.error = text('GameFontHighlightSmall', 18, -269)
    f.error:SetWidth(304)
    f.error:SetJustifyH('LEFT')
    f.error:SetTextColor(1, 0.3, 0.3)

    f.confirm = CreateFrame('Button', nil, f, 'UIPanelButtonTemplate')
    f.confirm:SetSize(145, 24)
    f.confirm:SetPoint('BOTTOMLEFT', 18, 18)
    f.confirm:SetText('Swap')

    local cancel = CreateFrame('Button', nil, f, 'UIPanelButtonTemplate')
    cancel:SetSize(145, 24)
    cancel:SetPoint('BOTTOMRIGHT', -18, 18)
    cancel:SetText('Cancel')
    cancel:SetScript('OnClick', function()
        f:Hide()
    end)

    f.deposit:SetScript('OnClick', function(self)
        WardroberSettings.depositPrevious = self:GetChecked() and true or false

        W.refreshSwapDialog()
    end)

    f.protect:SetScript('OnClick', function()
        W.refreshSwapDialog()
    end)

    -- rebuild incase anything changed mid-dialog
    f.confirm:SetScript('OnClick', function()
        local plan = W.refreshSwapDialog()

        if not plan then
            return
        end

        f:Hide()
        W.executeSwap(f.targetID, f.deposit:GetChecked(), plan)
    end)

    f:Hide()
    W.swapDialog = f
end

function W.refreshSwapDialog()
    local f = W.swapDialog
    if not f then
        return false
    end

    local sourceID = getEquippedSet()
    local sourceName = 'No equipped set'

    if sourceID then
        sourceName = C_EquipmentSet.GetEquipmentSetInfo(sourceID) or 'Unknown set'
    end

    local targetName = C_EquipmentSet.GetEquipmentSetInfo(f.targetID) or 'Unknown set'

    f.route:SetText(sourceName .. '  >  ' .. targetName)

    f.deposit:SetEnabled(sourceID ~= nil)
    f.deposit:SetChecked(sourceID ~= nil and WardroberSettings.depositPrevious)

    local plan, err = W.buildSwapPlan(f.targetID, f.deposit:GetChecked(), sourceID or false,
        f.protect:GetChecked() and true or false)

    f.confirm:Disable()

    f.error:SetText('')

    if not plan then
        f.withdraw:SetText('Items to withdraw: -')
        f.shared:SetText('Shared items: -')
        f.depositLabel:SetText('Deposit old set')
        f.protectLabel:SetText('Keep items used in other sets')
        f.protect:Disable()
        f.protectLabel:SetTextColor(0.5, 0.5, 0.5)
        f.bankSpace:SetText('Bank: -')
        f.bagSpace:SetText('Bags: -')
        f.error:SetText(err)
        return false
    end

    f.withdraw:SetText('Items to withdraw: ' .. #plan.withdrawals)

    f.shared:SetText('Shared items: ' .. plan.sharedCount)

    f.depositLabel:SetText('Deposit old set (' .. #plan.deposits .. ' items)')
    f.protectLabel:SetText('Keep items used in other sets (' .. plan.protectableCount .. ')')

    local canProtect = plan.protectableCount > 0
    f.protect:SetEnabled(canProtect)

    if canProtect then
        f.protectLabel:SetTextColor(1, 1, 1)
    else
        f.protectLabel:SetTextColor(0.5, 0.5, 0.5)
    end

    f.bankSpace:SetText('Bank: ' .. plan.freeBank .. ' / ' .. (plan.bankAfter or '-'))

    f.bagSpace:SetText('Bags: ' .. plan.freeBags .. ' / ' .. (plan.bagsAfterEquip or '-'))

    if plan.error then
        f.error:SetText(plan.error)
        return false
    end

    if InCombatLockdown() then
        f.error:SetText('Can\'t swap in combat')
        return false
    end

    if CursorHasItem and CursorHasItem() then
        f.error:SetText('Put down the item you\'re holding first')
        return false
    end

    f.confirm:Enable()
    return plan
end

function W.openSwapDialog(targetID)
    if not W.bankOpen then
        W.say('Open your bank first')
        return
    end

    if W.busy then
        W.say('Wait for the current transfer to finish')
        return
    end

    if not W.panel then
        W.makePanel()
    end
    if not W.swapDialog then
        W.makeSwapDialog()
    end

    W.swapDialog.targetID = targetID
    W.swapDialog.protect:SetChecked(WardroberSettings.protectShared)

    W.refreshSwapDialog()
    W.swapDialog:Show()
end
