local ns = MansaberTools

-- Icon positions are the client's raid target IDs. Only the preset is saved.
local Marks = {
    icons = { "Star", "Circle", "Diamond", "Triangle", "Moon", "Square", "Cross", "Skull" },
    index = 1,
}
ns.Marks = Marks

function Marks:NextIcon()
    return tonumber(ns.db.marks.sequence:sub(self.index, self.index))
end

function Marks:Describe()
    return (ns.Enabled("marks") and "On" or "Off") ..
        (ns.db.marks.mouseover and "  /  Mouseover first" or "  /  Target only") ..
        "  /  Next: " .. self.icons[self:NextIcon()]
end

function Marks:SequenceText()
    local names = {}
    for digit in ns.db.marks.sequence:gmatch(".") do
        names[#names + 1] = self.icons[tonumber(digit)]
    end
    return table.concat(names, " ")
end

Marks.DEFAULT_SEQUENCE = "8756"
Marks.ICON_TEXTURE = "Interface\\TargetingFrame\\UI-RaidTargetingIcons"
Marks.ICON_COORDS = {
    [1] = { 0.00, 0.25, 0.00, 0.25 }, -- Star
    [2] = { 0.25, 0.50, 0.00, 0.25 }, -- Circle
    [3] = { 0.50, 0.75, 0.00, 0.25 }, -- Diamond
    [4] = { 0.75, 1.00, 0.00, 0.25 }, -- Triangle
    [5] = { 0.00, 0.25, 0.25, 0.50 }, -- Moon
    [6] = { 0.25, 0.50, 0.25, 0.50 }, -- Square
    [7] = { 0.50, 0.75, 0.25, 0.50 }, -- Cross
    [8] = { 0.75, 1.00, 0.25, 0.50 }, -- Skull
}

function Marks:GetSequenceList()
    local ids = {}
    local seq = (ns.db and ns.db.marks and ns.db.marks.sequence) or self.DEFAULT_SEQUENCE
    for digit in seq:gmatch(".") do
        local id = tonumber(digit)
        if id and self.icons[id] then
            ids[#ids + 1] = id
        end
    end
    return ids
end

function Marks:GetAllOrderedIds()
    local active = self:GetSequenceList()
    local inSeq = {}
    local out = {}
    for i = 1, #active do
        local id = active[i]
        inSeq[id] = i
        out[#out + 1] = id
    end
    for id = 8, 1, -1 do
        if not inSeq[id] then
            out[#out + 1] = id
        end
    end
    return out, inSeq, #active
end

function Marks:SetSequenceIds(ids)
    if type(ids) ~= "table" or #ids == 0 then return false end
    local parts = {}
    for i = 1, #ids do
        parts[i] = tostring(ids[i])
    end
    return self:Configure("sequence " .. table.concat(parts, " "))
end

function Marks:ToggleInSequence(id, included)
    id = tonumber(id)
    if not id or not self.icons[id] then return false end
    local active = self:GetSequenceList()
    local pos
    for i = 1, #active do
        if active[i] == id then pos = i; break end
    end
    if included then
        if pos then return false end
        active[#active + 1] = id
    else
        if not pos or #active <= 1 then return false end
        table.remove(active, pos)
    end
    return self:SetSequenceIds(active)
end

function Marks:MoveInSequence(id, targetRowIndex)
    id = tonumber(id)
    targetRowIndex = tonumber(targetRowIndex)
    if not id or not self.icons[id] or not targetRowIndex then return false end
    local active = self:GetSequenceList()
    local pos
    for i = 1, #active do
        if active[i] == id then pos = i; break end
    end
    local dest = math.max(1, math.floor(targetRowIndex))
    if pos then
        dest = math.min(#active, dest)
        if dest == pos then return false end
        table.remove(active, pos)
        table.insert(active, dest, id)
    else
        -- Dragging/placing an excluded icon into the list includes it at that slot.
        dest = math.min(#active + 1, dest)
        table.insert(active, dest, id)
    end
    return self:SetSequenceIds(active)
end

function Marks:ResetSequence()
    return self:Configure("sequence 8 7 5 6")
end

function Marks:Configure(option)
    if InCombatLockdown() then
        ns.Print("Change mark settings outside combat. Use the Reset binding during combat.")
        return false
    end
    local settings = ns.db.marks
    if option == "reset" then
        self.index = 1
    elseif option == "target" or option == "mouseover" then
        settings.mouseover = option == "mouseover"
    elseif option:match("^sequence%s") then
        local sequence = ""
        for token in option:match("^sequence%s+(.*)"):gmatch("[^,%s]+") do
            local id
            for i, icon in ipairs(self.icons) do
                if token == icon:lower() or token == tostring(i) then id = tostring(i) end
            end
            if not id or sequence:find(id, 1, true) then return false end
            sequence = sequence .. id
        end
        if sequence == "" then return false end
        settings.sequence, self.index = sequence, 1
    else
        return false
    end
    self:SyncButton()
    ns:Emit("MARKS_CHANGED")
    return true
end

-- The hardware binding clicks a SecureActionButton directly. Only the secure
-- wrapper can change its unit, marker and sequence position during combat.
local markClick = [[
    local held = "held-" .. button
    if not down then
        self:SetAttribute(held, nil)
        return false
    end
    if self:GetAttribute(held) then return false end
    self:SetAttribute(held, true)
    if self:GetAttribute("cancel") then return false end
    if button == "RESET" then
        self:SetAttribute("position", 1)
        return false
    end
    if PlayerInGroup() == "raid" and not self:GetAttribute("raidAllowed") then return false end
    local unit = "target"
    if self:GetAttribute("preferMouseover") and UnitExists("mouseover") then unit = "mouseover" end
    if not UnitExists(unit) then return false end

    local marker = self:GetAttribute("icon-" .. button)
    if button == "NEXT" then
        local order = self:GetAttribute("sequence")
        local pos = self:GetAttribute("position")
        marker = tonumber(string.sub(order, pos, pos))
        self:SetAttribute("position", pos % #order + 1)
    end
    if not marker then return false end
    self:SetAttribute("unit", unit)
    self:SetAttribute("marker", marker)
    self:SetAttribute("action", marker == 0 and "clear" or "set")
    self:SetAttribute("type", "raidtarget")
    return nil, true
]]

local function raidAllowed()
    return ns.Read(UnitIsGroupLeader, "player") or ns.Read(UnitIsGroupAssistant, "player") or false
end

local function beforeMark(btn, button, down)
    if not down then return end
    local locked = InCombatLockdown()
    local cancel = ns.IsTyping() or not ns.Enabled("marks")
    if not cancel and button ~= "RESET" then
        local raid = ns.Read(IsInRaid)
        if raid == nil then
            cancel = true
            ns.Print("Raid status unavailable.")
        elseif raid and not raidAllowed() then
            cancel = true
            ns.Print("Raid marks need leader or assistant permission.")
        elseif not locked then
            local over = ns.db.marks.mouseover and UnitExists("mouseover")
            if ns.IsSecret(over) or (not over and not ns.Read(UnitExists, "target")) then
                cancel = true
                ns.Print("Select a target to mark.")
            end
        end
    end
    if not locked then
        btn:SetAttribute("raidAllowed", raidAllowed())
        btn:SetAttribute("cancel", cancel)
    end
end

local function afterMark(btn, button, down)
    if not down then return end
    local cancelled = btn:GetAttribute("cancel")
    if not InCombatLockdown() then btn:SetAttribute("cancel", nil) end
    if cancelled or (button ~= "RESET" and ns.Read(IsInRaid) and not raidAllowed()) then return end
    local index = btn:GetAttribute("position")
    if index ~= Marks.index then
        Marks.index = index
        ns:Emit("MARKS_CHANGED")
    end
    if button == "RESET" then ns.Print("Next mark: " .. Marks.icons[Marks:NextIcon()]) end
end

function Marks:SyncButton()
    if InCombatLockdown() or not ns.ready or ns.conflict or not SecureHandlerWrapScript then return end
    if not self.button then
        local btn = CreateFrame("Button", "MansaberToolsMarkButton", UIParent, "SecureActionButtonTemplate")
        btn:RegisterForClicks("AnyDown", "AnyUp")
        btn:SetAttribute("useOnKeyDown", true)
        for id, name in ipairs(self.icons) do btn:SetAttribute("icon-" .. name:upper(), id) end
        btn:SetAttribute("icon-CLEAR", 0)
        btn:SetScript("PreClick", beforeMark)
        btn:SetScript("PostClick", afterMark)
        SecureHandlerWrapScript(btn, "OnClick", btn, markClick, [[self:SetAttribute("type", nil)]])
        self.button = btn
    end
    self.button:SetAttribute("raidAllowed", raidAllowed())
    self.button:SetAttribute("sequence", ns.db.marks.sequence)
    self.button:SetAttribute("position", self.index)
    self.button:SetAttribute("preferMouseover", ns.db.marks.mouseover)
end
