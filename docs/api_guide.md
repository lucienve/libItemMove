# LibItemMove-1.0 Developer API Guide

`LibItemMove-1.0` is an asynchronous, cooperative item movement library for
World of Warcraft addons. It enables non-blocking item transfers between player
character bags, character bank, Guild Bank, and account Warbanks while
respecting client/server latency, rate limits, specialty bag restrictions, and
cursor safety.

---

## Table of Contents

1. [Embedding in Your Addon](#1-embedding-in-your-addon)
2. [Contexts Overview & Meanings](#2-contexts-overview--meanings)
3. [Packed SlotId Specification](#3-packed-slotid-specification)
4. [Callback System & Error Handling](#4-callback-system--error-handling)
5. [Code Examples for Typical Tasks](#5-code-examples-for-typical-tasks)
   - [Example A: Moving Items from Bags to Character Bank](#example-a-moving-items-from-bags-to-character-bank)
   - [Example B: Withdrawing Items from Character Bank to Bags](#example-b-withdrawing-items-from-character-bank-to-bags)
   - [Example C: Depositing Items into Guild Bank (Rate-Limited)](#example-c-depositing-items-into-guild-bank-rate-limited)
   - [Example C.2: Sequential Multi-Tab Guild Bank Transfers](#example-c2-sequential-multi-tab-guild-bank-transfers)
   - [Example D: Transferring Items to Account Warbank](#example-d-transferring-items-to-account-warbank)
   - [Example E: Global Event Subscriptions via CallbackHandler-1.0](#example-e-global-event-subscriptions-via-callbackhandler-10)
6. [Debugging & Diagnostic Logs](#6-debugging--diagnostic-logs)

---

## 1. Embedding in Your Addon

### XML Include Pattern (Recommended)

The recommended and standard way to embed `LibItemMove-1.0` in your addon is via
an XML layout file (e.g. `embeds.xml` or custom manifest) using an `<Include>`
tag:

```xml
<Ui xmlns="http://www.blizzard.com/wow/ui/">
    <!-- Load LibItemMove-1.0 using the XML manifest -->
    <Include file="libs/LibItemMove-1.0/libItemMove.xml"/>
</Ui>
```

> [!NOTE]
> The World of Warcraft engine TOC parser only loads `.lua` and `.xml` files;
> it does not process nested `.toc` manifests. As with other major WoW
> libraries, embedded includes should be loaded via XML or by listing the files
> from `libItemMove.xml` directly in your parent TOC. Ensure `LibStub` is loaded
> prior to `libItemMove.xml`.

### Acquiring the Library Instance

Inside your Lua script, request the library from `LibStub`:

```lua
local LibItemMove = LibStub:GetLibrary("LibItemMove-1.0")
if not LibItemMove then return end
```

---

## 2. Contexts Overview & Meanings

Move operations require a `MoveContext` strategy object describing the transfer
direction and container rules. You retrieve context strategies via
`LibItemMove:GetContext(direction)`.

| Direction String                          | Context Class    | Description / Constraints                                                                                                                                                                                                                                                                                                                                                                                                                                           |
| :---------------------------------------- | :--------------- | :------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| `"BagToBank"` / `"bag_to_bank"`           | `BagToBank`      | Moves items from player Bags (`0..4` in Classic/MoP, `0..5` with Reagent Bag in Retail/WoW Forever) to Character Bank containers (`-1`, optional unlocked `-3`, `5..11` in Classic, `6..14` in Retail 12.1.7+ and WoW Forever (`6..11` in pre-12.1.7 Retail), resolved dynamically via `C_Bank.FetchPurchasedBankTabIDs` when available). Checks `C_Bank.CanUseBank`, filters deposits via `C_Bank.IsItemAllowedInBankType`, and consolidates partial stacks first. |
| `"BankToBag"` / `"bank_to_bag"`           | `BankToBag`      | Moves items from Character Bank containers (`-1`, optional unlocked `-3`, `5..11` in Classic, `6..14` in Retail 12.1.7+ and WoW Forever (`6..11` in pre-12.1.7 Retail), resolved dynamically via `C_Bank.FetchPurchasedBankTabIDs` when available) to player Bags (`0..4` or `0..5`). Checks `C_Bank.CanUseBank` and consolidates partial stacks first.                                                                                                             |
| `"BagToGuildBank"` / `"bag_to_guildbank"` | `BagToGuildBank` | Moves non-soulbound items from player Bags (`0..4` or `0..5`) to Guild Bank (single active tab or sequential multi-tab dictionary). Consolidates partial stacks first, checks `C_GuildBank.IsGuildBankEnabled()` and tab deposit permissions, and **enforces 1 move per verification cycle with a 0.2s cooldown**.                                                                                                                                                  |
| `"GuildBankToBag"` / `"guildbank_to_bag"` | `GuildBankToBag` | Moves items from Guild Bank (single active tab or sequential multi-tab dictionary) to player Bags (`0..4` or `0..5`). Consolidates partial stacks first, checks `C_GuildBank.IsGuildBankEnabled()` and tab withdraw permissions, and **enforces 1 move per verification cycle with a 0.2s cooldown**.                                                                                                                                                               |
| `"BagToWarbank"` / `"bag_to_warbank"`     | `BagToWarbank`   | Moves items from player Bags (`0..5`) to Account Warbank tabs (`15..23` in Retail 12.1.7+ and WoW Forever (`12..16` in pre-12.1.7 Retail), resolved dynamically via `C_Bank.FetchPurchasedBankTabIDs`). Checks `C_Bank.CanUseBank` (fails closed with `PERMISSION_ERROR` on Classic/MoP where `C_Bank` is unavailable), filters via `C_Bank.IsItemAllowedInBankType`, and consolidates partial stacks first.                                                        |
| `"WarbankToBag"` / `"warbank_to_bag"`     | `WarbankToBag`   | Moves items from Account Warbank tabs (`15..23` in Retail 12.1.7+ and WoW Forever (`12..16` in pre-12.1.7 Retail), resolved dynamically via `C_Bank.FetchPurchasedBankTabIDs`) to player Bags (`0..5`). Checks `C_Bank.CanUseBank` (fails closed with `PERMISSION_ERROR` on Classic/MoP) and consolidates partial stacks first.                                                                                                                                     |

---

## 3. Packed SlotId Specification

To eliminate table allocations during scanning, slots are packed into single
integer identifiers:

$$\text{SlotId} = (\text{BagID} \times 1000) + \text{SlotIndex}$$

### Helper Utility Functions

```lua
-- Encode bag 1, slot 15 -> 1015
local slotId = LibItemMove.encode_bagslot(1, 15)

-- Decode -995 -> bag -1 (Bank), slot 5
local bag, slot = LibItemMove.decode_bagslot(-995)
```

> [!NOTE]
> WoW container IDs can be negative (e.g. `BANK_CONTAINER = -1`).
> `decode_bagslot` correctly restores negative bag indices.

---

## 4. Callback System & Error Handling

`LibItemMove-1.0` uses a **hybrid callback system**. You can provide an inline
callback function when calling `Move()`, and/or register for global events via
`CallbackHandler-1.0`.

### Event Types & Arguments

| Event Name              | Signature                       | Description                                                                                                                              |
| :---------------------- | :------------------------------ | :--------------------------------------------------------------------------------------------------------------------------------------- |
| `"PROGRESS"`            | `(event, itemString, qtyMoved)` | Fired immediately after a single stack slot transfer is verified.                                                                        |
| `"UPDATE_UI"`           | `(event)`                       | Fired after one or more successful moves to signal UI redraw.                                                                            |
| `"CURSOR_LOCKED_ERROR"` | `(event)`                       | Fired if `GetCursorInfo()` is non-nil at routine start or before issuing a move (protects player's held cursor items).                   |
| `"PERMISSION_ERROR"`    | `(event)`                       | Fired if the player lacks bank or Guild Bank access (`C_GuildBank.IsGuildBankEnabled()`, tab rights, or `C_Bank.CanUseBank`).            |
| `"TIMEOUT_ERROR"`       | `(event)`                       | Fired if slot locks or a move transaction fail to verify within 5 seconds. The cursor is cleared via `ClearCursor()`.                    |
| `"DONE"`                | `(event)`                       | Fired when single-tab or multi-tab execution finishes (omitted on early aborts and multi-tab errors; emitted after single-tab timeouts). |

> [!NOTE]
> Calling `LibItemMove:Move()` while another move transaction is already active
> raises a Lua `error()`. On early aborts (`CURSOR_LOCKED_ERROR`,
> `PERMISSION_ERROR`, slot-lock `TIMEOUT_ERROR`) or errors inside a multi-tab
> sequence, `"DONE"` is not fired. In single-tab execution, a verification
> `TIMEOUT_ERROR` clears the cursor and still emits `"DONE"`.

---

## 5. Code Examples for Typical Tasks

### Example A: Moving Items from Bags to Character Bank

```lua
local LibItemMove = LibStub("LibItemMove-1.0")

-- Define item strings and quantities to deposit
local moveQueue = {
    ["i:12345"] = 20, -- Move up to 20 of Item 12345
    ["item:67890:0:0"] = 5 -- Move up to 5 of Item 67890
}

-- Execute transfer using direct callback
LibItemMove:Move(moveQueue, "BagToBank", function(event, item, qty)
    if event == "PROGRESS" then
        print(string.format("Moved %d of %s to Bank.", qty, item))
    elseif event == "UPDATE_UI" then
        MyAddonFrame:UpdateBagView()
    elseif event == "CURSOR_LOCKED_ERROR" then
        print("|cffff0000Please release your cursor item before moving items.|r")
    elseif event == "TIMEOUT_ERROR" then
        print("|cffff0000Item transfer timed out! Please try again.|r")
    elseif event == "DONE" then
        print("All bank deposits completed!")
    end
end)
```

### Example B: Withdrawing Items from Character Bank to Bags

```lua
local moveQueue = {
    ["i:12345"] = 10 -- Withdraw 10 items
}

LibItemMove:Move(moveQueue, "BankToBag", function(event, item, qty)
    if event == "DONE" then
        print("Withdrawal complete!")
    end
end)
```

### Example C: Depositing Items into Guild Bank (Rate-Limited)

```lua
local moveQueue = {
    ["i:20001"] = 100 -- Deposit 100 herbs into Guild Bank
}

-- Guild Bank moves check tab deposit permissions and execute 1 item per yield cycle
LibItemMove:Move(moveQueue, "BagToGuildBank", function(event, item, qty)
    if event == "PERMISSION_ERROR" then
        print("|cffff0000You do not have deposit permissions on this Guild Bank tab.|r")
    elseif event == "PROGRESS" then
        print("Guild Bank deposit progress:", item, qty)
    elseif event == "DONE" then
        print("Guild Bank deposit finished!")
    end
end)
```

### Example C.2: Sequential Multi-Tab Guild Bank Transfers

You can deposit or withdraw items across multiple specific Guild Bank tabs
(with `"BagToGuildBank"` or `"GuildBankToBag"`) by formatting the `moveQueue` as
a tab-keyed dictionary containing nested item-quantity structures:

```lua
-- Define specific tabs and item lists
local multiTabQueue = {
    [2] = {
        ["i:20001"] = 20, -- Deposit 20 herbs to Tab 2
    },
    [3] = {
        ["i:20002"] = 10, -- Deposit 10 ore to Tab 3
    }
}

-- Execute multi-tab transfer
LibItemMove:Move(multiTabQueue, "BagToGuildBank", function(event, item, qty)
    if event == "PROGRESS" then
        print(string.format("Moved %d of %s to current tab.", qty, item))
    elseif event == "TIMEOUT_ERROR" then
        print("|cffff0000Transfer timed out! Sequence aborted.|r")
    elseif event == "DONE" then
        print("All multi-tab transfers finished successfully!")
    end
end)
```

### Example D: Transferring Items to Account Warbank

```lua
local moveQueue = {
    ["i:30002"] = 50
}

LibItemMove:Move(moveQueue, "BagToWarbank", function(event, item, qty)
    if event == "DONE" then
        print("Warbank deposit finished!")
    end
end)
```

### Example E: Global Event Subscriptions via CallbackHandler-1.0

If your addon consists of multiple independent UI widgets, you can register
global event listeners:

```lua
local MyWidget = {}

-- Register for global LibItemMove events
LibItemMove.RegisterCallback(MyWidget, "LibItemMove_PROGRESS", function(event, itemString, qtyMoved)
    print("Global Listener Progress:", itemString, qtyMoved)
end)

LibItemMove.RegisterCallback(MyWidget, "LibItemMove_DONE", function(event)
    print("Global Listener: All moves finished!")
end)

-- Initiate move (events will be broadcast to MyWidget)
LibItemMove:Move({ ["i:12345"] = 5 }, "BagToBank")
```

---

## 6. Debugging & Diagnostic Logs

`LibItemMove-1.0` includes an optional diagnostic logging subsystem to help
trace item family resolution, empty slot scanning, and compatibility checks.
This is particularly useful for debugging why certain items (like trade goods or
quest materials) are placed in general-purpose bags instead of specialty bags.

### Enabling Verbosity

You can enable log printing by setting the `Debug` property to `true` on the
library instance before executing any move operations:

```lua
local LibItemMove = LibStub("LibItemMove-1.0")
LibItemMove.Debug = true
```

When enabled, the library will log diagnostic messages directly to the default
game chat frame (`DEFAULT_CHAT_FRAME`) or stdout. Diagnostic output includes:

- **Bag Family Mapping**: Queries `C_Container.GetContainerNumFreeSlots` first
  (defaulting the Retail/WoW Forever Reagent Bag to family `2048` when `0` or
  unavailable), returns `0` for modern virtual bank tabs without querying
  inventory slots, and falls back to `ContainerIDToInventoryID`,
  `GetInventoryItemID`, and `GetInventoryItemLink` on legacy containers.
- **Scan Empty Slots**: Lists which bags are checked, their capacity, resolved
  families, and how empty slots are prioritized.
- **Slot Filtering**: Logs `itemFamily`, `isCraftingReagent`, and step-by-step
  evaluations of items checking against empty slots to trace why
  compatibilities fail or match.
- **Timeout Diagnostics**: Prints `TIMEOUT DETAILS` with source quantity,
  destination item ID and quantity, and cursor state when a verification window
  expires.
