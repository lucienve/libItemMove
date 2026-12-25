---@type string, LibItemMovePrivate
local _, Private = ...
Private = Private or {}
local BaseContext = Private.BaseContext
local Utils = Private.Utils
local APIAdapter = Private.APIAdapter

---@class BankToBag : BaseContext
local BankToBag = BaseContext:New({
    isGuildBank = false
}) --[[@as BankToBag]]
Private.BankToBag = BankToBag

--- Returns list of player bag IDs dynamically based on WoW client version.
--- @return number[]
function BankToBag:GetPlayerBags()
    return APIAdapter.GetPlayerBagIDs()
end

--- Returns list of bank container IDs dynamically based on WoW client version (-1, optional -3, 5..11 in Classic; 6..14 in Retail 12.1.7+ / WoW Forever, 6..11 in pre-12.1.7 Retail).
--- @return number[]
function BankToBag:GetBankContainers()
    return APIAdapter.GetBankContainerIDs()
end

--- Checks if player can access the Character Bank.
--- Falls back to true on legacy clients where C_Bank is unavailable.
--- @return boolean
function BankToBag:HasPermission()
    if C_Bank and C_Bank.CanUseBank then
        local bankTypeCharacter = (Enum and Enum.BankType and Enum.BankType.Character) or 0
        return not not C_Bank.CanUseBank(bankTypeCharacter)
    end
    return true
end

--- Moves item from bank slot to target bag slot, splitting partial stacks and picking up full stacks.
--- @param fromSlotId SlotId Packed source slot ID
--- @param toSlotId SlotId Packed target slot ID
--- @param quantity number Quantity to move
function BankToBag:MoveSlot(fromSlotId, toSlotId, quantity)
    if not quantity or quantity <= 0 then
        return
    end
    local currentQty = self:GetSourceSlotQuantity(fromSlotId)
    if currentQty <= 0 then
        return
    end
    local sBag, sSlot = Utils.decode_bagslot(fromSlotId)
    local tBag, tSlot = Utils.decode_bagslot(toSlotId)
    if currentQty > 1 and quantity < currentQty then
        APIAdapter.SplitContainerItem(sBag, sSlot, quantity)
    else
        APIAdapter.PickupContainerItem(sBag, sSlot)
    end
    APIAdapter.PickupContainerItem(tBag, tSlot)
end

--- Drops item from cursor onto container slot or picks up slot item.
--- @param bag number Container ID
--- @param slot number Slot index
function BankToBag:PickupItem(bag, slot)
    APIAdapter.PickupContainerItem(bag, slot)
end

--- Retrieves list of empty slot IDs in destination player bags sorted by family.
--- @param emptySlotIdsTable SlotId[] Array to populate
function BankToBag:GetEmptySlots(emptySlotIdsTable)
    self:ScanEmptySlots(self:GetPlayerBags(), emptySlotIdsTable)
end

--- Retrieves list of partial stack slots in destination player bags.
--- @param itemString string|number
--- @param partialSlotsTable table[]
function BankToBag:GetPartialSlots(itemString, partialSlotsTable)
    self:ScanPartialSlots(self:GetPlayerBags(), itemString, partialSlotsTable)
end

--- Iterates bank slots containing specified item.
--- @param itemString string|number
--- @return fun(): number?, SlotId?, number?
function BankToBag:SlotIterator(itemString)
    return self:ScanSourceSlots(self:GetBankContainers(), itemString)
end
