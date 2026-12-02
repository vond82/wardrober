local W = Wardrober
local C = C_Container

-- find items that are also used in other sets
function W.getGUIDs(setID, excludeID)
    local protected = {}

    for _, otherID in ipairs(C_EquipmentSet.GetEquipmentSetIDs() or {}) do
        if otherID ~= setID and otherID ~= excludeID then
            for _, item in ipairs(W.setItems(otherID)) do
                if item.guid then
                    protected[item.guid] = true
                end
            end
        end
    end

    return protected
end

function W.execute(setID, direction, equippedChoice, spaceChoice, overrideShared)
    if W.busy then
        W.say('Wait for the current transfer to finish')
        return
    end
    if not W.bankOpen then
        W.say('Open your bank first');
        return
    end
    if InCombatLockdown() then
        W.say("Can't transfer items in combat")
        return
    end
    if CursorHasItem and CursorHasItem() then
        W.say("Put down the item you're holding first")
        return
    end
    local entries = W.setItems(setID)
    local matches = W.matchSet(entries, W.inventoryItems(true))
    local queue, equippedCount, sharedCount = {}, 0, 0
    local protectShared = direction == 'deposit' and WardroberSettings.protectShared and not overrideShared
    local protected = protectShared and W.getGUIDs(setID) or {}

    for i, e in ipairs(entries) do
        local c = matches[i]

        if c and
            ((direction == 'deposit' and c.where ~= 'bank' and (c.where ~= 'equipped' or equippedChoice ~= 'skip')) or
                (direction == 'withdraw' and c.where == 'bank')) then

            if protectShared and c.guid and protected[c.guid] then
                sharedCount = sharedCount + 1
            elseif protectShared and (not e.guid or not c.guid) then
                W.say("Couldn't identify the item in your " .. W.slotNames[e.slot] .. " slot")
                return
            else
                queue[#queue + 1] = {
                    id = e.id,
                    guid = e.guid,
                    where = c.where
                }

                if c.where == 'equipped' then
                    equippedCount = equippedCount + 1
                end
            end
        end
    end

    if #queue == 0 then
        if sharedCount > 0 then
            W.say(('Kept %d items used in other sets – Shift-click to deposit anyway'):format(sharedCount))
        else
            W.say('No items to ' .. direction)
        end
        return
    end
    if direction == 'deposit' and equippedCount > 0 and not equippedChoice then
        StaticPopupDialogs['SETBANKER_EQUIPPED_CONFIRM'] = {
            text = ('This set has %d equipped items. Deposit those too?'):format(equippedCount),
            button1 = YES,
            button2 = NO,
            button3 = CANCEL,
            timeout = 0,
            whileDead = false,
            hideOnEscape = false,
            OnAccept = function()
                W.execute(setID, direction, 'include', nil, overrideShared)
            end,
            OnCancel = function()
                W.execute(setID, direction, 'skip', nil, overrideShared)
            end,
            OnAlt = function()
            end
        }
        StaticPopup_Show('SETBANKER_EQUIPPED_CONFIRM')
        return
    end
    -- check bank space when we know which items to deposit
    if direction == 'deposit' and not spaceChoice then
        local free = W.countEmptyBankSlots()
        if free < #queue then
            StaticPopupDialogs['SETBANKER_BANK_SPACE_CONFIRM'] = {
                text = ('Not enough bank space (%d items, %d free slots). Deposit what fits?'):format(#queue, free),
                button1 = 'Deposit what fits',
                button2 = CANCEL,
                timeout = 0,
                whileDead = false,
                hideOnEscape = true,
                OnAccept = function()
                    W.execute(setID, direction, equippedChoice, 'partial', overrideShared)
                end,
                OnCancel = function()
                    W.say('Deposit cancelled')
                end
            }
            StaticPopup_Show('SETBANKER_BANK_SPACE_CONFIRM')
            return
        end
    end

    if sharedCount > 0 then
        W.say(('Kept %d items used in other sets'):format(sharedCount))
    end
    local name = C_EquipmentSet.GetEquipmentSetInfo(setID) or 'set'
    local statusText = (direction == 'deposit' and 'Depositing ' or 'Withdrawing ') .. name

    W.runTransferQueue(queue, direction, equippedCount, nil, statusText, name)
end

function W.runTransferQueue(queue, direction, equippedCount, onComplete, statusText, setName)
    W.busy = true
    W.updateButtons()
    local index, moved = 1, 0
    local function updateStatus()
        W.setStatusText(('%s... (%d/%d)'):format(statusText, moved, #queue))
    end
    local function finish(msg)
        W.busy = false
        W.setStatusText()
        local operation = direction == 'deposit' and 'Deposit' or direction == 'withdraw' and 'Withdraw' or 'Swap'

        if msg then
            W.say(('%s interrupted – %s (%d/%d items moved)'):format(operation, msg, moved, #queue))
        elseif direction == 'deposit' then
            W.say(('Deposited %d items from %s'):format(moved, setName))
        elseif direction == 'withdraw' then
            W.say(('Withdrew %d items from %s'):format(moved, setName))
        end

        if onComplete then
            onComplete(not msg and moved == #queue)
        end

        W.updateButtons()
        W.scheduleRefresh()
    end
    local function nextItem()
        if not W.bankOpen then
            finish('bank closed');
            return
        end
        if InCombatLockdown() then
            finish('entered combat');
            return
        end
        if CursorHasItem and CursorHasItem() then
            finish('put down the item you\'re holding');
            return
        end
        if index > #queue then
            finish();
            return
        end
        local item = queue[index];
        index = index + 1
        local itemDirection = item.direction or direction
        if itemDirection == 'deposit' and W.countEmptyBankSlots() == 0 then
            finish('bank full')
            return
        end
        local source = W.findInventoryItem(item, item.where)
        if not source then
            finish('an item was mvoed');
            return
        end
        if itemDirection == 'withdraw' and not W.emptySlot(W.bags()) then
            finish('bags full');
            return
        end
        local function verify(expected, afterAction)
            local started = GetTime()
            local function check()
                if not W.busy then
                    return
                end
                if not W.bankOpen then
                    finish('bank closed');
                    return
                end
                if W.findInventoryItem(item, expected) then
                    afterAction()
                elseif GetTime() - started >= 2.5 then
                    finish('item transfer timed out')
                else
                    C_Timer.After(0.12, check)
                end
            end
            C_Timer.After(0.12, check)
        end
        if source.where == 'equipped' then
            local bag, slot = W.emptySlot(W.bags())
            if not bag then
                finish('not enough bag space to unequip');
                return
            end
            local ok, err = pcall(function()
                PickupInventoryItem(source.slot)
                C.PickupContainerItem(bag, slot)
            end)
            if not ok or (CursorHasItem and CursorHasItem()) then
                if CursorHasItem and CursorHasItem() then
                    finish("couldn't unequip an item, put down the item you're holding")
                else
                    finish("couldn't unequip an item")
                end
                return
            end
            verify('bags', function()
                -- try to deposit once item is in bag
                item.where = 'bags';
                index = index - 1
                C_Timer.After(0.25, nextItem)
            end)
            return
        end
        local ok, err = pcall(function()
            C.UseContainerItem(source.bag, source.slot)
        end)
        if not ok then
            finish("couldn't move an item")
            return
        end
        verify(itemDirection == 'deposit' and 'bank' or 'bags', function()
            moved = moved + 1
            updateStatus()
            C_Timer.After(0.25, nextItem)
        end)
    end
    updateStatus()
    nextItem()
end

function W.request(setID, direction, overrideShared)
    if setID then
        W.execute(setID, direction, false, nil, overrideShared)
    end
end
