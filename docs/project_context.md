# Project Context

`LibItemMove-1.0` is an asynchronous, cooperative item movement library for
World of Warcraft addons. It enables non-blocking item transfers between player
character bags, character bank, Guild Bank, and account Warbanks.

## Current State & Architecture

- **Cooperative Scheduler**: Drives coroutines using frame update (`OnUpdate`)
  ticks to execute item moves asynchronously without causing UI freezes.
- **Packed Slot IDs**: Optimizes memory and avoids GC spikes by representing
  container slots as single integers: `(BagID * 1000) + SlotIndex`.
- **API Adapter**: Standardizes compatibility between Classic (Vanilla/MoP), WoW
  Forever (Camelot), and Retail container APIs.
- Context Strategies: Strategy classes that encapsulate direction-specific
  business rules (such as stack consolidation and specialty bag placement).
- Embedded Include Pattern: A newly added XML manifest
  [libItemMove.xml](../libItemMove.xml) in the root directory that allows parent
  addons to include the library using a single `<Include>` tag.

## Documentation

- [Developer API Guide](api_guide.md): Developer guide for embedding, context
  configuration, callbacks, and examples.
- [Library Design](library_design.md): Deep-dive document explaining core
  abstractions, adapters, sorting algorithms, and rate-limiting.

## Completed Tasks

- Added `libItemMove.xml` for support of the "Embedded Include" pattern.
- Updated `docs/api_guide.md`, `docs/library_design.md`, and `README.md` to
  document the XML manifest usage and internal script loading order.
- Fixed an issue in container family resolution where bag family checks would
  fail due to client-side item link caching latency by using
  `GetInventoryItemID` as the primary lookup method.
- Introduced a diagnostic logging subsystem (`lib.Debug` and `Private.DebugLog`)
  to trace container family resolution, empty slot scanning, and item
  compatibility matching in real-time.
- Modernized TOC manifest [libItemMove.toc](../libItemMove.toc) interface
  numbers to 11509 (Classic Era), 50504 (MoP Classic), and 120007 (Retail),
  removing deprecated Cataclysm interface numbers.
- Added WoW Forever client support (interface 16001) and updated Retail
  interface to 120100 in [libItemMove.toc](../libItemMove.toc).
- Normalized TOC path delimiters to forward slashes (`/`) and cleaned up
  standalone library references while preserving `OptionalDeps`.
- Corrected Warbank container IDs from `13..17` to `12..16`
  (`Enum.BagIndex.AccountBankTab_1..5`) and added dynamic
  `C_Bank.FetchPurchasedBankTabIDs` resolution in
  [bag_to_warbank.lua](../contexts/bag_to_warbank.lua) and
  [warbank_to_bag.lua](../contexts/warbank_to_bag.lua).
- Centralized `GetContainerNumSlots` into
  [api_adapter.lua](../core/api_adapter.lua) and modernized Retail character
  bank tab resolution (`6..11`).
- Enhanced static typing in [types.lua](../core/types.lua), restricted
  `.luarc.json` `diagnostics.globals` to `LibStub`, configured
  [.luacheckrc](../.luacheckrc), and expanded unit test coverage in
  [mock_test.lua](../tests/mock_test.lua).
- Fixed `ContainerItemInfo.hyperlink` lowercase field normalization in
  [api_adapter.lua](../core/api_adapter.lua), ensuring item link variants and
  bonus IDs are preserved and compared in `Utils.IsItemMatching`.
- Fixed the Reagent Bank (`-3`) guard in
  [api_adapter.lua](../core/api_adapter.lua) to require
  `IsReagentBankUnlocked()`, preventing truthy `REAGENTBANK_CONTAINER` from
  falsely injecting container `-3` in Mists of Pandaria Classic (`50504`).
- Gated player Reagent Bag (`5`) inclusion on `NUM_REAGENTBAG_SLOTS` and
  `REAGENTBAG_CONTAINER == 5`, preserving `0..4` player bags and `5..11` bank
  bags in Mists of Pandaria Classic and Classic Era.
- Removed prohibited blind inline suppressions
  (`---@diagnostic disable-next-line`) from [utils.lua](../core/utils.lua),
  queried `C_Item.GetItemInfo` before falling back to `GetItemInfo`, and typed
  `GUILDBANKBAGSLOTS_CHANGED` in [mover.lua](../mover.lua).
- Formatted repository Markdown files with Prettier and resolved all
  markdownlint diagnostics.
- Removed static-analysis-only [types.lua](../core/types.lua) from
  [libItemMove.toc](../libItemMove.toc) and
  [libItemMove.xml](../libItemMove.xml) so it is not executed at runtime and
  does not taint Blizzard globals, and updated
  [library_design.md](library_design.md) Section 5 accordingly.
- Fixed `pData.currentQty` accumulation during sequential partial-stack merges
  in [mover.lua](../mover.lua) (`Mover.MoveThread`) to prevent premature
  transaction verification, and added multi-source partial-stack regression
  tests in [mock_test.lua](../tests/mock_test.lua).
- Fixed dynamic Character Bank and Warbank container ID resolution for WoW
  Forever (`16001` 9-tab Camelot layout) in
  [api_adapter.lua](../core/api_adapter.lua),
  [bag_to_warbank.lua](../contexts/bag_to_warbank.lua), and
  [warbank_to_bag.lua](../contexts/warbank_to_bag.lua), trusting
  `C_Bank.FetchPurchasedBankTabIDs` directly on empty returns and discovering
  contiguous `Enum.BagIndex` tab entries dynamically, with regression tests in
  [mock_test.lua](../tests/mock_test.lua) (Issue #2).
- Failed closed in [bag_to_warbank.lua](../contexts/bag_to_warbank.lua) and
  [warbank_to_bag.lua](../contexts/warbank_to_bag.lua) when `C_Bank` is
  unavailable, guarded `AccountBankTab_*` fallback in
  [api_adapter.lua](../core/api_adapter.lua), preferred
  `ITEM_INVENTORY_BANK_BAG_OFFSET` for legacy bank bag resolution (`5..11` on
  MoP Classic), and added `C_GuildBank.IsGuildBankEnabled()` checks in
  [bag_to_guildbank.lua](../contexts/bag_to_guildbank.lua),
  [guildbank_to_bag.lua](../contexts/guildbank_to_bag.lua), and
  [mover.lua](../mover.lua) with regression tests in
  [mock_test.lua](../tests/mock_test.lua) (Issue #5).
- Updated `APIAdapter.GetBagItemFamily` in
  [api_adapter.lua](../core/api_adapter.lua) to query
  `C_Container.GetContainerNumFreeSlots` first and return `0` for modern virtual
  bank tabs without calling `ContainerIDToInventoryID`, added
  `C_Bank.IsItemAllowedInBankType` deposit filtering in
  [base_context.lua](../contexts/base_context.lua),
  [bag_to_bank.lua](../contexts/bag_to_bank.lua), and
  [bag_to_warbank.lua](../contexts/bag_to_warbank.lua), and added
  `C_Bank.CanUseBank` permission checks in
  [bag_to_bank.lua](../contexts/bag_to_bank.lua) and
  [bank_to_bag.lua](../contexts/bank_to_bag.lua) with regression tests in
  [mock_test.lua](../tests/mock_test.lua) (Issue #3).
- Fixed Retail (`120100`) and WoW Forever (`16001`) Reagent Bag (Bag `5`) family
  resolution and compatibility matching in
  [api_adapter.lua](../core/api_adapter.lua), [utils.lua](../core/utils.lua),
  [mover.lua](../mover.lua), and
  [base_context.lua](../contexts/base_context.lua) so uncached or zero-family
  Reagent Bags default to `2048` (`0x800`) instead of `0` and crafting reagents
  (`isCraftingReagent == true` from `C_Item.GetItemInfo`) are accepted
  regardless of legacy `GetItemFamily` bitmasks, with regression tests in
  [mock_test.lua](../tests/mock_test.lua) (Issue #6).
- Fixed `Utils.IsItemMatching` in [utils.lua](../core/utils.lua) to handle
  empty-field item strings (`item:<id>:`) and preserve negative `suffixID` /
  `uniqueID` values via `(item:[%-%d:]+)`, and changed `Utils.GetItemMaxStack`
  to fail closed to `1` instead of `100` for uncached items, with regression
  tests in [mock_test.lua](../tests/mock_test.lua) (Issue #8).
- Updated `MoveSlot` across all six contexts
  ([bag_to_bank.lua](../contexts/bag_to_bank.lua),
  [bank_to_bag.lua](../contexts/bank_to_bag.lua),
  [bag_to_guildbank.lua](../contexts/bag_to_guildbank.lua),
  [guildbank_to_bag.lua](../contexts/guildbank_to_bag.lua),
  [bag_to_warbank.lua](../contexts/bag_to_warbank.lua), and
  [warbank_to_bag.lua](../contexts/warbank_to_bag.lua)) to use
  `PickupContainerItem` / `PickupGuildBankItem` for full stacks and
  single/unstackable items while reserving `SplitContainerItem` /
  `SplitGuildBankItem` for partial stacks
  (`currentQty > 1 and quantity < currentQty`), with regression tests in
  [mock_test.lua](../tests/mock_test.lua) (Issue #7).
- Reconciled [README.md](../README.md), [api_guide.md](api_guide.md),
  [library_design.md](library_design.md), LuaLS annotations in
  [types.lua](../core/types.lua) and [LibItemMove.lua](../LibItemMove.lua), and
  inline code comments across core and context modules with the current
  implementation (5s timeouts, 10-retry cursor recovery, 0.2s Guild Bank
  cooldown, Warbank/Forever container IDs, Reagent Bag `isCraftingReagent`
  matching, GFM alert syntax), and fixed the `nil` case loop in Test 18d Case 3
  of [mock_test.lua](../tests/mock_test.lua).
- Removed unused symbols, shadowed context methods, and unreachable guards
  across core modules, [mover.lua](../mover.lua),
  [LibItemMove.lua](../LibItemMove.lua), and all movement contexts after
  verifying compatibility with `lucienve/bagnon_consolidator` (`Scheduler.Stop`,
  `MoveData` / `isPartial`, `isWarbank`, `GetSlotQuantity`, `GetSlotItemId`,
  `GetSourceSlotItemId`, `IsSlotLocked`, `SlotIdIterator`, redundant context
  overrides, unused `ADDON_NAME` bindings, and unused
  [.luacheckrc](../.luacheckrc) globals).
- Normalized zero-value returns from `GetCursorInfo` and `GetContainerItemID` to
  explicit `nil` in [api_adapter.lua](../core/api_adapter.lua), guarded and
  bound timeout log values in [mover.lua](../mover.lua) (`Mover.MoveThread`),
  and updated the empty-cursor mock with regression tests in
  [mock_test.lua](../tests/mock_test.lua) (Issue #17).
- Updated the Retail TOC interface in [libItemMove.toc](../libItemMove.toc) from
  `120100` (12.1.0) to `120107` (12.1.7) after verifying live game versions
  across all supported branches (`16001` WoW Forever 1.60.1, `120107` Retail
  12.1.7, `50504` Mists of Pandaria Classic 5.5.4, and `11509` Classic Era
  1.15.9).
- Audited cross-flavor APIs for Patch 12.1.7 and aligned bank/Warbank container
  ID comments, [api_guide.md](api_guide.md), and
  [mock_test.lua](../tests/mock_test.lua) with Retail 12.1.7's 9-tab
  `Enum.BagIndex` expansion (`6..14` Character Bank, `15..23` Account Warbank).
