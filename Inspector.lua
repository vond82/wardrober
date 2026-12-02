local W = Wardrober

function W.setStatus(match, canReadBank)
    if not match then
        return canReadBank and 'Missing' or 'Unknown / bank'
    end
    if match.where == 'equipped' then
        return 'Equipped'
    end
    if match.where == 'bags' then
        return 'Bags'
    end
    return 'Bank'
end
function W.resolveSet(setID, candidates, cachedCounts, index)
    local entries = W.setItems(setID)
    candidates = candidates or W.inventoryItems(W.bankOpen)

    local matches = W.matchSet(entries, candidates, index)

    if not W.bankOpen then
        W.matchCachedBank(entries, matches, cachedCounts)
    end

    return entries, matches
end
function W.refreshDetails(entries, matches)
    if not W.details or not W.detailRows or not W.detailRows[19] then
        return
    end
    if not W.selectedSet then
        W.details:Hide();
        return
    end
    local setName = C_EquipmentSet.GetEquipmentSetInfo(W.selectedSet)
    W.details.heading:SetText((setName or 'Equipment set') .. ' - items')
    if not entries or not matches then
        entries, matches = W.resolveSet(W.selectedSet)
    end
    local slots = {}
    for i, e in ipairs(entries) do
        slots[e.slot] = {
            entry = e,
            match = matches[i]
        }
    end
    for slot = 1, 19 do
        local row = W.detailRows[slot]
        local data = slots[slot]
        row.itemID = data and data.entry.id or nil
        row.cached = data and data.match and data.match.cached or false
        local icon = row.itemID and
                         ((C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(row.itemID)) or
                             (GetItemIcon and GetItemIcon(row.itemID)))
        row.icon:SetTexture(icon or 'Interface\\Icons\\INV_Misc_QuestionMark')
        if data then
            local name = C_Item and C_Item.GetItemInfo and C_Item.GetItemInfo(data.entry.id)
            row.name:SetText(name or ('Item ' .. data.entry.id))
            local status = W.setStatus(data.match, W.bankOpen)
            row.status:SetText(status)
            if status == 'Missing' then
                row.status:SetTextColor(1, .35, .35)
            elseif status == 'Unknown / bank' then
                row.status:SetTextColor(.8, .7, .45)
            elseif status == 'Bank' then
                if row.cached then
                    row.status:SetTextColor(.45, .60, .70)
                else
                    row.status:SetTextColor(.5, .8, 1)
                end
            elseif status == 'Bags' then
                row.status:SetTextColor(.90, .85, .65)
            else
                row.status:SetTextColor(.4, 1, .5)
            end
        else
            row.name:SetText('—');
            row.status:SetText('');
            row.status:SetTextColor(1, 1, 1)
        end
    end
    W.details:Show()
end
