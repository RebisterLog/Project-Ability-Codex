# Items and inventory

`Stackable: boolean?` controls stacking in ItemData. Items are separate entries by default (nil/false); only `Stackable = true` combines copies. Every entry (item or stack) has a stable GUID key. Separate items omit Count (implicitly 1); stacks always carry Count, including stacks of 1. Stacks have no separate quantity limit; their contents count toward the shared inventory limit. IronIngot has Stackable = true; Rock and Stick remain separate. MaxStackSize is no longer used.

Item definitions live in `src/shared/configs/ItemData.luau`: `Rock`, `Stick`, and `IronIngot` (display name **Iron Ingot**). Definitions are frozen and shared; owned quantities are separate.

`PlayerSaveData.Inventory` stores `{ [entryId]: { ItemId: string, Count: number? } }`, starts empty, persists through the existing Lapis save flow, and replicates only to its owner through Player Proxy. It does not create Roblox Tools or use Backpack. `InventoryModule:onInit()` migrates former string arrays and item-to-count dictionaries to entries, sanitizes invalid quantities, and retains unknown string IDs and their counts. Existing stacks of one item type merge on load, preserving one GUID and all quantities; individual items retain their IDs. No items are discarded to enforce capacity during migration.

`PlayerSaveData.InventoryLimit` is a saved per-player total item limit (default 100). `GetTotalCount()` sums `entry.Count or 1` over all entries, including unknown items. Two individual Rocks and 98 IronIngot use the entire limit of 100, even though they occupy only three records. Missing/invalid limits reset to 100 on initialization; zero is valid. AddItem checks total owned quantity plus the grant amount before mutating and returns `(false, "InventoryFull")` atomically if it would exceed the limit. This also blocks additions to existing stacks when full. Removing items frees capacity. Lowering the saved limit never removes owned items; all grants remain blocked until they fit. Server code can update InventoryLimit through a Proxy ChangeValue patch; the next grant reads the current value. This capacity applies to Inventory only, not Specs/Skins.

Server code obtains `playerComponent:GetModule("InventoryModule")`. Methods: `AddItem(id, amount?)`, `RemoveItem(id, amount?)`, `HasItem(id, amount?)`, `GetCount(id)`, `GetItems()`. Amount defaults to 1; mutations return `(success, reason?)`. AddItem increases the existing stack or creates one GUID entry for a new stackable type. RemoveItem consumes across entries and deletes empty entries. Only positive integer amounts are accepted; counts cannot exceed 2147483647. Removal fails atomically when insufficient. GetItems returns a dictionary of entries with each entry copied. GetCount/HasItem/RemoveItem still operate by item type across entries. Never mutate Proxy data directly. No client grant/consume remote exists.

```luau
local inventory = playerComponent:GetModule("InventoryModule")
inventory:AddItem("Rock", 3)
inventory:AddItem("Stick", 2)
inventory:AddItem("IronIngot", 1)
```

Open the existing inventory with M and select **Items**. Cards show each entry separately; only stackable cards show xCount. Cards show descriptions; material actions are hidden. Proxy subscriptions are cleaned by the Fusion scope. Icons come from ItemData. No automatic starter items, pickups, crafting or trading are added.

Manual verification: grant each ID on the server, check owner UI updates, remove partially and completely, reject invalid amounts/unknown IDs/insufficient stock, respawn, and rejoin to check existing persistence. Check migration from a legacy array and count dictionary separately. Grant three items with Stackable absent/false (three IDs/cards), then with true (one entry/card with Count = 3). With limit 100, grant two Rocks and 98 IronIngot: GetTotalCount() = 100 across three records. Adding any item (including another IronIngot) fails atomically. Remove 10 IronIngot: exactly 10 items can now be granted. A batch exceeding the remaining allowance fails without a partial grant. With custom limit 200, grant 130 IronIngot into one stack. Verify zero/custom limits, loading older saves without InventoryLimit, merging prior 64-sized stacks, and preserving over-capacity inventories and individual IDs.

## Cmdr grants

`giveItem <players> <item> [amount]` (alias `gi`, Admin group) grants through InventoryModule.AddItem. Examples: `giveItem me Rock 10`, `giveItem me Stick`, `giveItem all IronIngot 5`. The `item` enum is registered from ItemData by terminal-types/ItemType, with autocomplete. Amount defaults to 1 and must be a positive integer up to 2147483647. Each target receives a separate success/failure result; unloaded inventories are skipped. Existing Cmdr BeforeRun permissions apply.
