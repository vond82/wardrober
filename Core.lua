Wardrober = Wardrober or {}
local W = Wardrober
W.bankOpen, W.busy = false, false
W.autoOpenedByBank = false
local C = C_Container

function W.say(message)
    print('|cff80c8ffWardrober:|r ' .. message)
end

function W.emptySlot(bagList)
    for _, bag in ipairs(bagList) do
        local free, family = C.GetContainerNumFreeSlots(bag)

        -- skip ammo/reagent bags
        if family == 0 and free > 0 then
            local n = C.GetContainerNumSlots(bag) or 0

            for slot = 1, n do
                if not C.GetContainerItemInfo(bag, slot) then
                    return bag, slot
                end
            end
        end
    end
end

local bags = {}

for b = 0, (NUM_BAG_SLOTS or 4) do
    bags[#bags + 1] = b
end

function W.bags()
    return bags
end

function W.locationFor(bag, slot)
    if not ItemLocation then
        return nil
    end
    local ok, loc = pcall(ItemLocation.CreateFromBagAndSlot, ItemLocation, bag, slot)
    if ok then
        return loc
    end
end

function W.guidAt(bag, slot)
    local loc = W.locationFor(bag, slot)
    if not loc or not C_Item or not C_Item.GetItemGUID then
        return nil
    end
    local ok, guid = pcall(C_Item.GetItemGUID, loc)
    if ok then
        return guid
    end
end

function W.guidEquipped(slot)
    if not ItemLocation or not C_Item or not C_Item.GetItemGUID then
        return nil
    end
    local ok, loc = pcall(ItemLocation.CreateFromEquipmentSlot, ItemLocation, slot)
    if not ok or not loc then
        return nil
    end
    local good, guid = pcall(C_Item.GetItemGUID, loc)
    if good then
        return guid
    end
end

-- read saved blizz equipment set
function W.setItems(setID)
    local ids = C_EquipmentSet.GetItemIDs(setID) or {}
    local locs = C_EquipmentSet.GetItemLocations(setID) or {}
    local ignored = C_EquipmentSet.GetIgnoredSlots and C_EquipmentSet.GetIgnoredSlots(setID)
    local result = {}
    for slot = 1, 19 do
        local id = ids[slot]
        if id and id > 0 and locs[slot] ~= 1 and not (ignored and ignored[slot]) then
            local guid, loc = nil, locs[slot]
            if loc and loc ~= 0 and loc ~= -1 and EquipmentManager_GetLocationData then
                local ok, d = pcall(EquipmentManager_GetLocationData, loc)
                if ok and d then
                    if (d.isPlayer or d.isBank) and d.isBags then
                        guid = W.guidAt(d.bag, d.slot)
                    elseif d.isPlayer then
                        guid = W.guidEquipped(d.slot)
                    elseif d.isBank and not d.isBags and BankButtonIDToInvSlotID then
                        guid = W.guidAt(-1, d.slot - BankButtonIDToInvSlotID(0))
                    end
                end
            end
            result[#result + 1] = {
                id = id,
                guid = guid,
                slot = slot
            }
        end
    end
    return result
end

function W.bankTabs()
    local result = {}
    if Enum and Enum.BagIndex then
        for i = 1, 9 do
            local b = Enum.BagIndex['CharacterBankTab_' .. i]
            if b and (C.GetContainerNumSlots(b) or 0) > 0 then
                result[#result + 1] = b
            end
        end
    end
    return result
end

function W.inventoryItems(includeBank)
    local out = {}
    local function scan(b, where)
        for slot = 1, (C.GetContainerNumSlots(b) or 0) do
            local id = C.GetContainerItemID(b, slot)
            if id then
                out[#out + 1] = {
                    id = id,
                    guid = W.guidAt(b, slot),
                    bag = b,
                    slot = slot,
                    where = where
                }
            end
        end
    end
    for _, b in ipairs(W.bags()) do
        scan(b, 'bags')
    end
    if includeBank then
        for _, b in ipairs(W.bankTabs()) do
            scan(b, 'bank')
        end
    end
    for slot = 1, 19 do
        local id = GetInventoryItemID('player', slot)
        if id then
            out[#out + 1] = {
                id = id,
                guid = W.guidEquipped(slot),
                slot = slot,
                where = 'equipped'
            }
        end
    end
    return out
end

-- find item without having to scan the entire inventory
function W.findInventoryItem(item, where)
    if not item or not item.id then
        return nil
    end

    if where == 'equipped' then
        for slot = 1, 19 do
            if GetInventoryItemID('player', slot) == item.id then
                local guid = W.guidEquipped(slot)

                if not item.guid or guid == item.guid then
                    return {
                        id = item.id,
                        guid = guid,
                        slot = slot,
                        where = where
                    }
                end
            end
        end

        return nil
    end

    local bagList

    if where == 'bags' then
        bagList = W.bags()
    elseif where == 'bank' and W.bankOpen then
        bagList = W.bankTabs()
    else
        return nil
    end

    for _, bag in ipairs(bagList) do
        for slot = 1, (C.GetContainerNumSlots(bag) or 0) do
            if C.GetContainerItemID(bag, slot) == item.id then
                local guid = W.guidAt(bag, slot)

                if not item.guid or guid == item.guid then
                    return {
                        id = item.id,
                        guid = guid,
                        bag = bag,
                        slot = slot,
                        where = where
                    }
                end
            end
        end
    end
end

function W.indexInventory(candidates)
    local index = {
        byGUID = {},
        byID = {}
    }

    for _, candidate in ipairs(candidates) do
        if candidate.guid then
            index.byGUID[candidate.guid] = candidate
        end

        local items = index.byID[candidate.id]

        if not items then
            items = {}
            index.byID[candidate.id] = items
        end

        items[#items + 1] = candidate
    end

    return index
end

-- match known GUIDs first
function W.matchSet(entries, candidates, index)
    index = index or W.indexInventory(candidates)

    local matches, used = {}, {}

    for i, entry in ipairs(entries) do
        if entry.guid then
            local candidate = index.byGUID[entry.guid]

            if candidate and not used[candidate] then
                matches[i] = candidate
                used[candidate] = true
            end
        end
    end

    -- fallback to itemID for items without GUID
    for i, entry in ipairs(entries) do
        if not entry.guid then
            local items = index.byID[entry.id]

            if items then
                for _, candidate in ipairs(items) do
                    if not used[candidate] then
                        matches[i] = candidate
                        used[candidate] = true
                        break
                    end
                end
            end
        end
    end

    return matches
end

-- require an exact item match for swap
function W.matchByGUID(entries, index)
    local matches, used = {}, {}

    for i, entry in ipairs(entries) do
        if not entry.guid then
            return nil, "Couldn't identify the item for your " .. W.slotNames[entry.slot] .. " slot"
        end

        local candidate = index.byGUID[entry.guid]

        if not candidate or candidate.id ~= entry.id or used[candidate] then
            return nil, "Couldn't find the item for your " .. W.slotNames[entry.slot] .. " slot"
        end

        matches[i] = candidate
        used[candidate] = true
    end

    return matches
end

function W.countEmptyBankSlots()
    local free = 0

    for _, bag in ipairs(W.bankTabs()) do
        free = free + (C.GetContainerNumFreeSlots(bag) or 0)
    end

    return free
end

function W.countEmptyBagSlots()
    local free = 0

    for _, bag in ipairs(W.bags()) do
        local slots, family = C.GetContainerNumFreeSlots(bag)

        if family == 0 then
            free = free + (slots or 0)
        end
    end

    return free
end

W.slotNames = {'Head', 'Neck', 'Shoulder', 'Shirt', 'Chest', 'Waist', 'Legs', 'Feet', 'Wrist', 'Hands', 'Finger 1',
               'Finger 2', 'Trinket 1', 'Trinket 2', 'Back', 'Main hand', 'Off hand', 'Ranged / relic', 'Tabard'}

local version = C_AddOns.GetAddOnMetadata('Wardrober', 'Version')

if version then
    version = version:gsub('^(%d+%.%d+)%.0$', '%1')
end

W.displayName = version and ('Wardrober ' .. version) or 'Wardrober'
