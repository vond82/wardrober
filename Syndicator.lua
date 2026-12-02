local W = Wardrober

function W.getCachedBankCounts()
    local counts = {}

    if W.bankOpen then
        return counts
    end

    local api = Syndicator and Syndicator.API

    if not api or not api.IsReady or not api.IsReady() then
        return counts
    end

    local character = api.GetCharacter(api.GetCurrentCharacter())

    if not character or not character.bankTabs then
        return counts
    end

    for _, tab in pairs(character.bankTabs) do
        if tab.slots then
            for _, item in pairs(tab.slots) do
                if item.itemID then
                    counts[item.itemID] = (counts[item.itemID] or 0) + 1
                end
            end
        end
    end

    return counts
end

function W.matchCachedBank(entries, matches, counts)
    if W.bankOpen then
        return
    end

    counts = counts or W.getCachedBankCounts()
    if not next(counts) then
        return
    end

    local used = {}

    for i, entry in ipairs(entries) do
        local count = used[entry.id] or 0

        if not matches[i] and (counts[entry.id] or 0) > count then
            matches[i] = {
                id = entry.id,
                where = 'bank',
                cached = true
            }

            used[entry.id] = count + 1
        end
    end
end
