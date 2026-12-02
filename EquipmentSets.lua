local W = Wardrober

-- protective wrapper for Equipment Manager
function W.apiCall(method, ...)
    if W.busy then
        W.say('Wait for current transfer to finish')
        return false
    end
    if method == 'UseEquipmentSet' and InCombatLockdown() then
        W.say("Can't equip sets in combat")
        return false
    end
    local api = C_EquipmentSet
    local fn = api and api[method]
    local message = ({
        CreateEquipmentSet = "Couldn't create set",
        ModifyEquipmentSet = "Couldn't rename set",
        DeleteEquipmentSet = "Couldn't delete set",
        SaveEquipmentSet = "Couldn't update set",
        UseEquipmentSet = "Couldn't equip set"
    })[method] or "Couldn't complete operation"

    if type(fn) ~= 'function' then
        W.say(message)
        return false
    end

    local ok, result, extra = pcall(fn, ...)

    if not ok or result == false then
        W.say(message)
        return false
    end

    return true, result, extra
end

function W.setNameAndIcon(id)
    local name, icon = C_EquipmentSet.GetEquipmentSetInfo(id)
    return name, icon
end

function W.popupEditBox(dialog)
    if not dialog then
        return nil
    end
    local edit = dialog.editBox or dialog.EditBox
    if edit then
        return edit
    end

    local name = dialog.GetName and dialog:GetName()
    return name and _G[name .. 'EditBox']
end

function W.popup(id, callback, body, accept, withInput, initial)
    StaticPopupDialogs[id] = {
        text = body,
        button1 = accept or 'Confirm',
        button2 = 'Cancel',
        hasEditBox = withInput,
        maxLetters = 48,
        timeout = 0,
        whileDead = true,
        hideOnEscape = true,
        OnShow = function(self)
            local edit = withInput and W.popupEditBox(self)
            if edit then
                edit:SetText(initial or '');
                edit:SetFocus();
                edit:HighlightText()
            end
        end,
        OnAccept = function(self)
            local edit = withInput and W.popupEditBox(self)
            local name = edit and edit:GetText() or nil
            if withInput and (not name or name:match('^%s*$')) then
                W.say('Enter a name for your set')
                return
            end
            callback(name)
        end
    }
    StaticPopup_Show(id)
end

function W.createSet()
    W.popup('SETBANKER_CREATE', function(name)
        W.apiCall('CreateEquipmentSet', name, 134400)
    end, 'Name your new equipment set:', 'Create', true, '')
end

function W.renameSet()
    if not W.selectedSet then
        return
    end
    local id = W.selectedSet;
    local name, icon = W.setNameAndIcon(id)
    W.popup('SETBANKER_RENAME', function(newName)
        W.apiCall('ModifyEquipmentSet', id, newName, icon or 134400)
    end, 'Enter a new name for this set:', 'Rename', true, name)
end

function W.deleteSet()
    if not W.selectedSet then
        return
    end
    local id = W.selectedSet;
    local name = W.setNameAndIcon(id)
    W.popup('SETBANKER_DELETE', function()
        if W.apiCall('DeleteEquipmentSet', id) then
            W.selectedSet = nil;
            if W.details then
                W.details:Hide()
            end
        end
    end, 'Delete "' .. (name or '?') .. '"? This cannot be undone', 'Delete', false)
end

function W.updateSet()
    if not W.selectedSet then
        return
    end
    local id = W.selectedSet;
    local name, icon = W.setNameAndIcon(id)
    W.popup('SETBANKER_UPDATE', function()
        W.apiCall('SaveEquipmentSet', id, icon or 134400, name)
    end, 'Update "' .. (name or '?') .. '" with your currently equipped gear?', 'Update', false)
end

function W.equipSet()
    if W.selectedSet then
        W.apiCall('UseEquipmentSet', W.selectedSet)
    end
end

function W.updateOneSlot(slot)
    if not W.selectedSet then
        return
    end
    local id = W.selectedSet
    local setName = W.setNameAndIcon(id) or 'Equipment set'
    local ids = C_EquipmentSet.GetItemIDs(id) or {}
    local ignored = C_EquipmentSet.GetIgnoredSlots and C_EquipmentSet.GetIgnoredSlots(id) or {}
    local names = W.slotNames
    if ignored[slot] then
        W.say('This slot is ignored in ' .. setName .. ' – use Update instead')
        return
    end
    local hasDifferences = false
    for s = 1, 19 do
        if s ~= slot and not ignored[s] then
            local expected = ids[s]
            local current = GetInventoryItemID('player', s)
            if expected == 0 then
                expected = nil
            end
            if current == 0 then
                current = nil
            end
            if expected ~= current then
                hasDifferences = true
                break
            end
        end
    end
    if hasDifferences then
        StaticPopupDialogs.SETBANKER_SLOT_EQUIP = {
            text = ('Equip "%s" first, then change your %s item and try again'):format(setName, names[slot]),
            button1 = 'Equip Set',
            button2 = 'Cancel',
            timeout = 0,
            whileDead = true,
            hideOnEscape = true,
            OnAccept = function()
                W.apiCall('UseEquipmentSet', id)
            end
        }
        StaticPopup_Show('SETBANKER_SLOT_EQUIP')
        return
    end
    for s = 1, 19 do
        if ignored[s] then
            W.say("Can't update individual slots in sets with ignored slots")
            return
        end
    end
    local current = GetInventoryItemID('player', slot)
    if (current or 0) == (ids[slot] or 0) then
        W.say('The ' .. names[slot] .. ' item already matches by item ID – no update needed')
        return
    end
    StaticPopupDialogs.SETBANKER_SLOT_UPDATE = {
        text = ('Update %s in "%s" using your equipped gear? All other slots will be saved too'):format(names[slot],
            setName),
        button1 = 'Update Slot',
        button2 = 'Cancel',
        timeout = 0,
        whileDead = true,
        hideOnEscape = true,
        OnAccept = function()
            if W.busy then
                W.say('Wait for current transfer to finish')
                return
            end
            if C_EquipmentSet.ClearIgnoredSlotsForSave then
                C_EquipmentSet.ClearIgnoredSlotsForSave()
            end
            if C_EquipmentSet.IsSlotIgnoredForSave then
                for s = 1, 19 do
                    if C_EquipmentSet.IsSlotIgnoredForSave(s) then
                        W.say("Couldn't reset ignored slots – update cancelled")
                        return
                    end
                end
            end
            local name, icon = W.setNameAndIcon(id)
            if W.apiCall('SaveEquipmentSet', id, icon or 134400, name) then
                W.say(('Updated %s in %s'):format(names[slot], name or setName))
            end
        end
    }
    StaticPopup_Show('SETBANKER_SLOT_UPDATE')
end
