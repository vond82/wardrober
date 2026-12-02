local W = Wardrober

local addon = CreateFrame('Frame')
addon:RegisterEvent('BANKFRAME_OPENED')
addon:RegisterEvent('BANKFRAME_CLOSED')
addon:RegisterEvent('EQUIPMENT_SETS_CHANGED')
addon:RegisterEvent('PLAYER_EQUIPMENT_CHANGED')
addon:RegisterEvent('BAG_UPDATE_DELAYED')

local function characterVisible()
    return WardroberSettings and WardroberSettings.charAutoOpen and CharacterFrame and CharacterFrame:IsShown()
end

local function bankVisible()
    return WardroberSettings and WardroberSettings.bankAutoOpen and W.bankOpen
end

local function showForWindow()
    if not W.panel or not W.panel:IsShown() then
        W.autoOpenedByBank = true
    end
    W.refresh()
    W.panel:Show()
    W.positionByWindow()
end

local function windowClosed()
    if bankVisible() or characterVisible() then
        if W.panel and W.panel:IsShown() then
            W.refresh()
            W.positionByWindow()
        end
        return
    end
    W.restorePosition()
    if W.panel then
        if W.autoOpenedByBank then
            W.selectedSet = nil
            W.details:Hide()
            W.panel:Hide()
            W.autoOpenedByBank = false
        elseif W.panel:IsShown() then
            W.refresh()
        end
    end
end

local refreshPending = false

function W.scheduleRefresh()
    if refreshPending or W.busy or not W.panel or not W.panel:IsShown() then
        return
    end

    refreshPending = true

    C_Timer.After(0.05, function()
        refreshPending = false

        if W.busy or not W.panel or not W.panel:IsShown() then
            return
        end

        W.refresh()

        if W.swapDialog and W.swapDialog:IsVisible() then
            W.refreshSwapDialog()
        end
    end)
end
addon:SetScript('OnEvent', function(_, event)
    if event == 'BANKFRAME_OPENED' then
        W.bankOpen = true

        if WardroberSettings.bankAutoOpen then
            showForWindow()
        elseif W.panel and W.panel:IsShown() then
            W.refresh()
        end

    elseif event == 'BANKFRAME_CLOSED' then
        W.bankOpen = false

        if W.swapDialog then
            W.swapDialog:Hide()
        end

        windowClosed()

    else
        W.scheduleRefresh()
    end
end)

-- hook to characterframe
local characterHooked = false
local function hookCharacterFrame()
    if characterHooked or not CharacterFrame then
        return
    end
    characterHooked = true
    CharacterFrame:HookScript('OnShow', function()
        if characterVisible() then
            showForWindow()
        end
    end)

    CharacterFrame:HookScript('OnHide', function()
        windowClosed()
    end)

    if characterVisible() then
        showForWindow()
    end
end

local loader = CreateFrame('Frame')
loader:RegisterEvent('ADDON_LOADED')

loader:SetScript('OnEvent', function(_, event, addonName)
    if addonName == 'Wardrober' then
        WardroberSettings = WardroberSettings or {}

        if WardroberSettings.charAutoOpen == nil then
            WardroberSettings.charAutoOpen = false
        end
        if WardroberSettings.bankAutoOpen == nil then
            WardroberSettings.bankAutoOpen = true
        end
        if WardroberSettings.depositPrevious == nil then
            WardroberSettings.depositPrevious = true
        end
        if WardroberSettings.minimapShow == nil then
            WardroberSettings.minimapShow = true
        end

        if WardroberSettings.minimapAngle == nil then
            WardroberSettings.minimapAngle = 220
        end

        if WardroberSettings.protectShared == nil then
            WardroberSettings.protectShared = false
        end

        W.createMinimapButton()
    end

    if WardroberSettings then
        if not characterHooked then
            hookCharacterFrame()
        end

        if characterHooked then
            loader:UnregisterEvent('ADDON_LOADED')
        end
    end
end)

SLASH_WARDROBER1 = '/wr'
SLASH_WARDROBER2 = '/wardrober'
SlashCmdList.WARDROBER = function(msg)
    msg = (msg or ''):lower():trim()

    if msg == 'toggle char' then
        WardroberSettings.charAutoOpen = not WardroberSettings.charAutoOpen

        W.say('Character auto-open: ' .. (WardroberSettings.charAutoOpen and 'ON' or 'OFF'))
        return

    elseif msg == 'toggle bank' then
        WardroberSettings.bankAutoOpen = not WardroberSettings.bankAutoOpen

        W.say('Bank auto-open: ' .. (WardroberSettings.bankAutoOpen and 'ON' or 'OFF'))
        return

    elseif msg == 'toggle minimap' then
        WardroberSettings.minimapShow = not WardroberSettings.minimapShow

        W.refreshMinimapButton()

        W.say('Minimap button: ' .. (WardroberSettings.minimapShow and 'ON' or 'OFF'))
        return

    elseif msg == 'toggle shared' then
        WardroberSettings.protectShared = not WardroberSettings.protectShared

        W.say('Keep items used in other sets: ' .. (WardroberSettings.protectShared and 'ON' or 'OFF'))
        return

    elseif msg == 'toggle' then
        W.say('Character auto-open: ' .. (WardroberSettings.charAutoOpen and 'ON' or 'OFF'))

        W.say('Bank auto-open: ' .. (WardroberSettings.bankAutoOpen and 'ON' or 'OFF'))
        W.say('Minimap button: ' .. (WardroberSettings.minimapShow and 'ON' or 'OFF'))
        W.say('Keep items used in other sets: ' .. (WardroberSettings.protectShared and 'ON' or 'OFF'))
        return

    elseif msg ~= '' then
        W.say('Usage: /wr [toggle [char|bank|minimap|shared]]')
        return
    end

    if not W.panel then
        W.makePanel()
    end
    if W.panel:IsShown() then
        W.selectedSet = nil
        W.autoOpenedByBank = false
        W.details:Hide()
        W.panel:Hide()
    else
        W.autoOpenedByBank = false
        W.refresh()
        W.panel:Show()
        W.positionByWindow()
    end
end
