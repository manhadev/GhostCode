# InventorySystem Skill Reference

## Overview
The InventorySystem skill provides a comprehensive item management system including inventory slots, stacking, equipment, containers, and serialization.

## Architecture

```lua
local InventorySystem = {}
InventorySystem.__index = InventorySystem

function InventorySystem.new(config: InventorySystemConfig?)
    local self = setmetatable({}, InventorySystem)
    self.config = config or {}
    self.items = {} -- Item definitions
    self.inventories = {} -- Player inventories
    self.equipment = {} -- Equipment slots
    self.containers = {} -- World containers
    self.logger = Logger.new("InventorySystem")
    return self
end
```

## Item Definitions

```lua
function InventorySystem:registerItem(itemId: string, definition: ItemDefinition)
    self.items[itemId] = definition
    self.logger:info("Registered item: " .. itemId)
end

function InventorySystem:getItem(itemId: string): ItemDefinition?
    return self.items[itemId]
end

function InventorySystem:createItemInstance(itemId: string, quantity: number?, metadata: {[string]: any}?): ItemInstance
    local definition = self.items[itemId]
    if not definition then
        error("Unknown item: " .. itemId)
    end
    
    return {
        id = itemId,
        quantity = quantity or 1,
        metadata = metadata or {},
        durability = definition.maxDurability,
        enchantments = {},
        created = tick()
    }
end
```

## Inventory Management

```lua
function InventorySystem:createInventory(owner: Instance, size: number?, config: InventoryConfig?): Inventory
    local inventory = {
        owner = owner,
        size = size or self.config.defaultSize or 24,
        slots = {},
        weight = 0,
        maxWeight = config and config.maxWeight or self.config.defaultMaxWeight or 1000,
        config = config or {}
    }
    
    -- Initialize empty slots
    for i = 1, inventory.size do
        inventory.slots[i] = nil
    end
    
    self.inventories[owner] = inventory
    return inventory
end

function InventorySystem:getInventory(owner: Instance): Inventory?
    return self.inventories[owner]
end

function InventorySystem:addItem(owner: Instance, itemId: string, quantity: number?, metadata: {[string]: any}?): AddResult
    local inventory = self:getInventory(owner)
    if not inventory then
        return {success = false, error = "No inventory found"}
    end
    
    local definition = self.items[itemId]
    if not definition then
        return {success = false, error = "Unknown item"}
    end
    
    quantity = quantity or 1
    local remaining = quantity
    
    -- Try to stack with existing items
    if definition.stackable then
        for i = 1, inventory.size do
            local slot = inventory.slots[i]
            if slot and slot.id == itemId and slot.quantity < (definition.maxStack or 99) then
                local canAdd = math.min(remaining, (definition.maxStack or 99) - slot.quantity)
                slot.quantity += canAdd
                remaining -= canAdd
                if remaining <= 0 then
                    self:onInventoryChanged(owner)
                    return {success = true, slot = i, quantity = quantity}
                end
            end
        end
    end
    
    -- Find empty slots
    for i = 1, inventory.size do
        if not inventory.slots[i] and remaining > 0 then
            local stackSize = math.min(remaining, definition.maxStack or 99)
            inventory.slots[i] = self:createItemInstance(itemId, stackSize, metadata)
            remaining -= stackSize
            if remaining <= 0 then
                self:onInventoryChanged(owner)
                return {success = true, slot = i, quantity = quantity}
            end
        end
    end
    
    -- Check weight
    local totalWeight = self:calculateWeight(inventory)
    if totalWeight + (definition.weight or 0) * quantity > inventory.maxWeight then
        return {success = false, error = "Inventory overweight"}
    end
    
    self:onInventoryChanged(owner)
    return {success = false, error = "Inventory full", added = quantity - remaining}
end

function InventorySystem:removeItem(owner: Instance, itemId: string, quantity: number?): RemoveResult
    local inventory = self:getInventory(owner)
    if not inventory then
        return {success = false, error = "No inventory found"}
    end
    
    quantity = quantity or 1
    local remaining = quantity
    
    for i = 1, inventory.size do
        local slot = inventory.slots[i]
        if slot and slot.id == itemId then
            local canRemove = math.min(remaining, slot.quantity)
            slot.quantity -= canRemove
            remaining -= canRemove
            
            if slot.quantity <= 0 then
                inventory.slots[i] = nil
            end
            
            if remaining <= 0 then
                self:onInventoryChanged(owner)
                return {success = true, removed = quantity}
            end
        end
    end
    
    self:onInventoryChanged(owner)
    return {success = false, error = "Not enough items", removed = quantity - remaining}
end

function InventorySystem:moveItem(owner: Instance, fromSlot: number, toSlot: number): MoveResult
    local inventory = self:getInventory(owner)
    if not inventory then return {success = false} end
    
    local fromItem = inventory.slots[fromSlot]
    local toItem = inventory.slots[toSlot]
    
    if not fromItem then return {success = false, error = "Source slot empty"} end
    
    -- Try to stack
    if toItem and toItem.id == fromItem.id then
        local definition = self.items[fromItem.id]
        local maxStack = definition.maxStack or 99
        local space = maxStack - toItem.quantity
        
        if space > 0 then
            local moveAmount = math.min(fromItem.quantity, space)
            toItem.quantity += moveAmount
            fromItem.quantity -= moveAmount
            
            if fromItem.quantity <= 0 then
                inventory.slots[fromSlot] = nil
            end
            
            self:onInventoryChanged(owner)
            return {success = true, stacked = true}
        end
    end
    
    -- Swap
    inventory.slots[fromSlot], inventory.slots[toSlot] = inventory.slots[toSlot], inventory.slots[fromSlot]
    self:onInventoryChanged(owner)
    return {success = true, swapped = true}
end

function InventorySystem:splitStack(owner: Instance, slot: number, amount: number): SplitResult
    local inventory = self:getInventory(owner)
    if not inventory then return {success = false} end
    
    local item = inventory.slots[slot]
    if not item or item.quantity <= amount then
        return {success = false, error = "Invalid split amount"}
    end
    
    -- Find empty slot
    for i = 1, inventory.size do
        if not inventory.slots[i] then
            item.quantity -= amount
            inventory.slots[i] = {
                id = item.id,
                quantity = amount,
                metadata = TableUtils.deepCopy(item.metadata),
                durability = item.durability,
                enchantments = TableUtils.deepCopy(item.enchantments),
                created = tick()
            }
            self:onInventoryChanged(owner)
            return {success = true, newSlot = i}
        end
    end
    
    return {success = false, error = "No empty slot"}
end

function InventorySystem:calculateWeight(inventory: Inventory): number
    local weight = 0
    for i = 1, inventory.size do
        local slot = inventory.slots[i]
        if slot then
            local def = self.items[slot.id]
            weight += (def.weight or 0) * slot.quantity
        end
    end
    return weight
end

function InventorySystem:getItemCount(owner: Instance, itemId: string): number
    local inventory = self:getInventory(owner)
    if not inventory then return 0 end
    
    local count = 0
    for i = 1, inventory.size do
        local slot = inventory.slots[i]
        if slot and slot.id == itemId then
            count += slot.quantity
        end
    end
    return count
end

function InventorySystem:hasItem(owner: Instance, itemId: string, quantity: number?): boolean
    return self:getItemCount(owner, itemId) >= (quantity or 1)
end

function InventorySystem:clearInventory(owner: Instance)
    local inventory = self:getInventory(owner)
    if inventory then
        for i = 1, inventory.size do
            inventory.slots[i] = nil
        end
        self:onInventoryChanged(owner)
    end
end
```

## Equipment System

```lua
function InventorySystem:createEquipment(owner: Instance, slots: {EquipmentSlot}): Equipment
    local equipment = {
        owner = owner,
        slots = {},
        bonuses = {}
    }
    
    for _, slot in ipairs(slots) do
        equipment.slots[slot] = nil
    end
    
    self.equipment[owner] = equipment
    return equipment
end

function InventorySystem:equipItem(owner: Instance, slot: number, equipmentSlot: string): EquipResult
    local inventory = self:getInventory(owner)
    local equipment = self.equipment[owner]
    
    if not inventory or not equipment then
        return {success = false, error = "No inventory/equipment"}
    end
    
    local item = inventory.slots[slot]
    if not item then return {success = false, error = "Slot empty"} end
    
    local definition = self.items[item.id]
    if not definition.equipable or not TableUtils.contains(definition.equipSlots or {}, equipmentSlot) then
        return {success = false, error = "Item cannot be equipped in this slot"}
    end
    
    -- Unequip current
    local current = equipment.slots[equipmentSlot]
    if current then
        self:unequipItem(owner, equipmentSlot)
    end
    
    -- Equip
    equipment.slots[equipmentSlot] = item
    inventory.slots[slot] = nil
    
    -- Apply bonuses
    self:applyEquipmentBonuses(owner, item, true)
    
    self:onInventoryChanged(owner)
    self:onEquipmentChanged(owner)
    
    return {success = true, item = item}
end

function InventorySystem:unequipItem(owner: Instance, equipmentSlot: string): UnequipResult
    local inventory = self:getInventory(owner)
    local equipment = self.equipment[owner]
    
    if not inventory or not equipment then return {success = false} end
    
    local item = equipment.slots[equipmentSlot]
    if not item then return {success = false, error = "Slot empty"} end
    
    -- Find empty inventory slot
    for i = 1, inventory.size do
        if not inventory.slots[i] then
            -- Remove bonuses
            self:applyEquipmentBonuses(owner, item, false)
            
            inventory.slots[i] = item
            equipment.slots[equipmentSlot] = nil
            
            self:onInventoryChanged(owner)
            self:onEquipmentChanged(owner)
            
            return {success = true, item = item, slot = i}
        end
    end
    
    return {success = false, error = "Inventory full"}
end

function InventorySystem:applyEquipmentBonuses(owner: Instance, item: ItemInstance, apply: boolean)
    local definition = self.items[item.id]
    if not definition.stats then return end
    
    local equipment = self.equipment[owner]
    local multiplier = apply and 1 or -1
    
    for stat, value in pairs(definition.stats) do
        equipment.bonuses[stat] = (equipment.bonuses[stat] or 0) + value * multiplier
    end
    
    -- Apply to combatant
    local CombatSystem = require(script.Parent.combat_system)
    local combatant = CombatSystem.getCombatant(owner)
    if combatant then
        for stat, value in pairs(definition.stats) do
            combatant.stats[stat] = (combatant.stats[stat] or 0) + value * multiplier
        end
    end
end

function InventorySystem:getEquipmentBonus(owner: Instance, stat: string): number
    local equipment = self.equipment[owner]
    return equipment and equipment.bonuses[stat] or 0
end
```

## Container System

```lua
function InventorySystem:createContainer(position: Vector3, size: number, config: ContainerConfig?): Container
    local container = Instance.new("Part")
    container.Size = Vector3.new(4, 4, 4)
    container.Position = position
    container.Anchored = true
    container.Transparency = config and config.transparency or 0.5
    container.Color = config and config.color or Color3.fromRGB(100, 100, 100)
    container.Material = Enum.Material.Metal
    container.Parent = workspace
    
    local attachment = Instance.new("Attachment", container)
    local prompt = Instance.new("ProximityPrompt", attachment)
    prompt.ActionText = "Open"
    prompt.ObjectText = config and config.name or "Container"
    prompt.HoldDuration = 0.5
    
    local containerData = {
        instance = container,
        inventory = self:createInventory(container, size, config),
        config = config or {},
        prompt = prompt
    }
    
    self.containers[container] = containerData
    
    prompt.Triggered:Connect(function(player)
        self:openContainer(player, container)
    end)
    
    return containerData
end

function InventorySystem:openContainer(player: Player, container: Instance)
    local containerData = self.containers[container]
    if not containerData then return end
    
    -- Create UI for container
    local UIBuilder = require(script.Parent.ui_builder)
    local builder = UIBuilder.new()
    
    local screenGui = builder:createComponent("ScreenGui", {
        Name = "ContainerUI_" .. container:GetDebugId(),
        ResetOnSpawn = false
    })
    
    local frame = builder:card({
        size = UDim2.new(0, 500, 0, 400),
        padding = 16
    }, {screenGui})
    
    frame.Position = UDim2.new(0.5, -250, 0.5, -200)
    frame.AnchorPoint = Vector2.new(0.5, 0.5)
    
    -- Title
    InstanceUtils.create("TextLabel", {
        Size = UDim2.new(1, 0, 0, 30),
        Text = containerData.config.name or "Container",
        TextSize = 20,
        TextColor3 = builder.theme.colors.text,
        Font = builder.theme.fonts.heading,
        BackgroundTransparency = 1,
        LayoutOrder = 1
    }, {frame})
    
    -- Container grid
    local containerFrame = InstanceUtils.create("Frame", {
        Size = UDim2.new(0.5, -20, 1, -50),
        BackgroundTransparency = 1,
        LayoutOrder = 2
    }, {frame})
    
    local gridLayout = InstanceUtils.create("UIGridLayout", {
        CellSize = UDim2.new(0, 50, 0, 50),
        CellPadding = UDim2.new(0, 5, 0, 5)
    }, {containerFrame})
    
    -- Player inventory grid
    local playerFrame = InstanceUtils.create("Frame", {
        Size = UDim2.new(0.5, -20, 1, -50),
        Position = UDim2.new(0.5, 20, 0, 0),
        BackgroundTransparency = 1,
        LayoutOrder = 2
    }, {frame})
    
    local playerGridLayout = InstanceUtils.create("UIGridLayout", {
        CellSize = UDim2.new(0, 50, 0, 50),
        CellPadding = UDim2.new(0, 5, 0, 5)
    }, {playerFrame})
    
    -- Populate grids
    self:populateInventoryGrid(containerFrame, containerData.inventory, player, true)
    self:populateInventoryGrid(playerFrame, self:getInventory(player.Character), player, false)
    
    screenGui.Parent = game:GetService("CoreGui")
    
    return screenGui
end

function InventorySystem:populateInventoryGrid(frame: Frame, inventory: Inventory, player: Player, isContainer: boolean)
    for i = 1, inventory.size do
        local slot = inventory.slots[i]
        local button = InstanceUtils.create("TextButton", {
            Size = UDim2.new(0, 50, 0, 50),
            Text = "",
            BackgroundColor3 = slot and Color3.fromRGB(60, 60, 70) or Color3.fromRGB(40, 40, 50),
            BorderSizePixel = 0
        }, {frame})
        
        InstanceUtils.create("UICorner", {CornerRadius = UDim.new(0, 4)}, {button})
        
        if slot then
            local def = self.items[slot.id]
            if def then
                InstanceUtils.create("TextLabel", {
                    Size = UDim2.new(1, 0, 0, 20),
                    Position = UDim2.new(0, 0, 1, -20),
                    Text = slot.quantity > 1 and tostring(slot.quantity) or "",
                    TextSize = 12,
                    TextColor3 = Color3.fromRGB(255, 255, 255),
                    Font = Enum.Font.GothamBold,
                    TextXAlignment = Enum.TextXAlignment.Right,
                    BackgroundTransparency = 1
                }, {button})
                
                -- Item icon (placeholder)
                InstanceUtils.create("TextLabel", {
                    Size = UDim2.new(1, -10, 1, -30),
                    Position = UDim2.new(0, 5, 0, 5),
                    Text = def.icon or "📦",
                    TextSize = 24,
                    BackgroundTransparency = 1
                }, {button})
            end
        end
        
        button.MouseButton1Click:Connect(function()
            -- Handle item interaction
        end)
    end
end
```

## Serialization

```lua
function InventorySystem:serializeInventory(owner: Instance): string
    local inventory = self:getInventory(owner)
    if not inventory then return "{}" end
    
    local data = {
        size = inventory.size,
        maxWeight = inventory.maxWeight,
        slots = {}
    }
    
    for i = 1, inventory.size do
        local slot = inventory.slots[i]
        if slot then
            data.slots[i] = {
                id = slot.id,
                quantity = slot.quantity,
                metadata = slot.metadata,
                durability = slot.durability,
                enchantments = slot.enchantments,
                created = slot.created
            }
        end
    end
    
    return JSON.encode(data)
end

function InventorySystem:deserializeInventory(owner: Instance, data: string): Inventory
    local parsed = JSON.decode(data)
    local inventory = self:createInventory(owner, parsed.size, {maxWeight = parsed.maxWeight})
    
    for i, slotData in pairs(parsed.slots) do
        inventory.slots[i] = slotData
    end
    
    return inventory
end

function InventorySystem:serializeEquipment(owner: Instance): string
    local equipment = self.equipment[owner]
    if not equipment then return "{}" end
    
    local data = {slots = {}}
    
    for slot, item in pairs(equipment.slots) do
        data.slots[slot] = {
            id = item.id,
            quantity = item.quantity,
            metadata = item.metadata,
            durability = item.durability,
            enchantments = item.enchantments,
            created = item.created
        }
    end
    
    return JSON.encode(data)
end

function InventorySystem:deserializeEquipment(owner: Instance, data: string): Equipment
    local parsed = JSON.decode(data)
    local equipment = self:createEquipment(owner, {})
    
    for slot, itemData in pairs(parsed.slots) do
        equipment.slots[slot] = itemData
    end
    
    -- Reapply bonuses
    for slot, item in pairs(equipment.slots) do
        self:applyEquipmentBonuses(owner, item, true)
    end
    
    return equipment
end
```

## Configuration

```lua
type InventorySystemConfig = {
    defaultSize: number?,
    defaultMaxWeight: number?
}

type ItemDefinition = {
    name: string,
    description: string?,
    icon: string?,
    stackable: boolean?,
    maxStack: number?,
    weight: number?,
    equipable: boolean?,
    equipSlots: {string}?,
    stats: {[string]: number}?,
    maxDurability: number?,
    value: number?,
    rarity: "common" | "uncommon" | "rare" | "epic" | "legendary"?
}

type ItemInstance = {
    id: string,
    quantity: number,
    metadata: {[string]: any},
    durability: number?,
    enchantments: {[string]: any},
    created: number
}

type Inventory = {
    owner: Instance,
    size: number,
    slots: {[number]: ItemInstance?},
    weight: number,
    maxWeight: number,
    config: InventoryConfig
}

type InventoryConfig = {
    maxWeight: number?
}

type EquipmentSlot = string

type Equipment = {
    owner: Instance,
    slots: {[EquipmentSlot]: ItemInstance?},
    bonuses: {[string]: number}
}

type AddResult = {
    success: boolean,
    slot: number?,
    quantity: number?,
    added: number?,
    error: string?
}

type RemoveResult = {
    success: boolean,
    removed: number?,
    error: string?
}

type MoveResult = {
    success: boolean,
    stacked: boolean?,
    swapped: boolean?,
    error: string?
}

type SplitResult = {
    success: boolean,
    newSlot: number?,
    error: string?
}

type EquipResult = {
    success: boolean,
    item: ItemInstance?,
    error: string?
}

type UnequipResult = {
    success: boolean,
    item: ItemInstance?,
    slot: number?,
    error: string?
}

type ContainerConfig = {
    name: string?,
    transparency: number?,
    color: Color3?
}

type Container = {
    instance: Instance,
    inventory: Inventory,
    config: ContainerConfig,
    prompt: ProximityPrompt
}
```

## Usage Example

```lua
local InventorySystem = require(path.to.InventorySystem)

local inventory = InventorySystem.new({
    defaultSize = 24,
    defaultMaxWeight = 1000
})

-- Register items
inventory:registerItem("iron_sword", {
    name = "Iron Sword",
    description = "A sturdy iron sword",
    icon = "⚔️",
    stackable = false,
    equipable = true,
    equipSlots = {"Weapon"},
    stats = {attackPower = 15, physicalDamageBonus = 0.2},
    weight = 5,
    value = 100,
    rarity = "common"
})

inventory:registerItem("health_potion", {
    name = "Health Potion",
    description = "Restores 50 health",
    icon = "🧪",
    stackable = true,
    maxStack = 10,
    weight = 0.5,
    value = 25,
    rarity = "common"
})

inventory:registerItem("iron_ore", {
    name = "Iron Ore",
    description = "Raw iron ore",
    icon = "🪨",
    stackable = true,
    maxStack = 99,
    weight = 1,
    value = 5,
    rarity = "common"
})

-- Create inventory for player
local player = game:GetService("Players").LocalPlayer
local inv = inventory:createInventory(player.Character, 30)

-- Add items
inventory:addItem(player.Character, "health_potion", 5)
inventory:addItem(player.Character, "iron_sword", 1)
inventory:addItem(player.Character, "iron_ore", 50)

-- Create equipment
inventory:createEquipment(player.Character, {"Weapon", "Helmet", "Chestplate", "Leggings", "Boots", "Ring1", "Ring2", "Amulet"})

-- Equip sword
inventory:equipItem(player.Character, 2, "Weapon") -- Slot 2 has iron_sword

-- Check
print("Has potion:", inventory:hasItem(player.Character, "health_potion", 3))
print("Potion count:", inventory:getItemCount(player.Character, "health_potion"))

-- Serialize
local invData = inventory:serializeInventory(player.Character)
local eqData = inventory:serializeEquipment(player.Character)

-- Create container
local chest = inventory:createContainer(Vector3.new(0, 5, 0), 27, {name = "Chest"})
```