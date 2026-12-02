local W = Wardrober

local function positionButton()
    local angle = math.rad(WardroberSettings.minimapAngle)
    local radius = Minimap:GetWidth() / 2 + 5

    W.minimapButton:ClearAllPoints()
    W.minimapButton:SetPoint('CENTER', Minimap, 'CENTER', math.cos(angle) * radius, math.sin(angle) * radius)
end

local function openSettingsMenu(button)
    GameTooltip:Hide()

    MenuUtil.CreateContextMenu(button, function(_, root)
        root:CreateTitle('Wardrober Settings')

        root:CreateCheckbox('Bank auto-open', function()
            return WardroberSettings.bankAutoOpen
        end, function()
            SlashCmdList.WARDROBER('toggle bank')
        end)

        root:CreateCheckbox('Character auto-open', function()
            return WardroberSettings.charAutoOpen
        end, function()
            SlashCmdList.WARDROBER('toggle char')
        end)

        root:CreateCheckbox('Show minimap button', function()
            return WardroberSettings.minimapShow
        end, function()
            SlashCmdList.WARDROBER('toggle minimap')
        end)
        root:CreateCheckbox('Keep items used in other sets', function()
            return WardroberSettings.protectShared
        end, function()
            SlashCmdList.WARDROBER('toggle shared')
        end)
    end)
end
function W.createMinimapButton()
    if W.minimapButton then
        return
    end

    local button = CreateFrame('Button', 'WardroberMinimapButton', Minimap)

    button:SetSize(32, 32)
    button:SetFrameStrata('MEDIUM')
    button:SetFrameLevel(Minimap:GetFrameLevel() + 8)
    button:RegisterForClicks('LeftButtonUp', 'RightButtonUp')
    button:RegisterForDrag('RightButton')

    local icon = button:CreateTexture(nil, 'ARTWORK')
    icon:SetSize(20, 20)
    icon:SetPoint('CENTER')
    icon:SetTexture('Interface\\AddOns\\Wardrober\\icon')
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    local border = button:CreateTexture(nil, 'OVERLAY')
    border:SetSize(54, 54)
    border:SetPoint('TOPLEFT')
    border:SetTexture('Interface\\Minimap\\MiniMap-TrackingBorder')

    button:SetHighlightTexture('Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight')

    button:SetScript('OnClick', function(self, mouseButton)
        if self.wasDragged then
            self.wasDragged = false
            return
        end

        if mouseButton == 'RightButton' then
            openSettingsMenu(self)
        else
            SlashCmdList.WARDROBER('')
        end
    end)

    button:SetScript('OnMouseDown', function(self)
        self.wasDragged = false
    end)

    button:SetScript('OnDragStart', function(self)
        self.wasDragged = true
        GameTooltip:Hide()

        self:SetScript('OnUpdate', function()
            local x, y = GetCursorPosition()
            local scale = Minimap:GetEffectiveScale()
            local mx, my = Minimap:GetCenter()

            x = x / scale - mx
            y = y / scale - my

            WardroberSettings.minimapAngle = math.deg(math.atan2(y, x))

            positionButton()
        end)
    end)

    button:SetScript('OnDragStop', function(self)
        self:SetScript('OnUpdate', nil)
    end)

    button:SetScript('OnEnter', function(self)
        GameTooltip:SetOwner(self, 'ANCHOR_LEFT')
        GameTooltip:SetText(W.displayName)
        GameTooltip:AddLine('Left-click: Open or close Wardrober', 1, 1, 1)
        GameTooltip:AddLine('Right-click: Settings', 1, 1, 1)
        GameTooltip:AddLine('Right-click and drag: Move button', 1, 1, 1)
        GameTooltip:Show()
    end)

    button:SetScript('OnLeave', function()
        GameTooltip:Hide()
    end)

    W.minimapButton = button
    positionButton()
    W.refreshMinimapButton()
end

function W.refreshMinimapButton()
    if W.minimapButton then
        W.minimapButton:SetShown(WardroberSettings.minimapShow)
    end
end
