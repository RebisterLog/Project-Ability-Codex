# Add a quest

Quests are configured data; `QuestService` runs them. No server quest module is needed.

## Checklist

1. Create `src/shared/configs/Quests/<Id>.luau` with `DisplayName`, `Temporary`, optional `Repeatable`, `SubQuests` (each with `Objectives` mapping an objective ID to a positive integer), and `Rewards` (reward type -> value).
2. The config is picked up automatically by `Quests/init.luau` and `ConfigService`; there is no registration step.
3. Call `QuestService:Progress(player, objectiveId, amount)` from existing gameplay code when an objective event happens (see `src/server/skills/Dash.luau`). Do not add listeners per quest.
4. Register a handler for every reward type in `src/server/services/QuestService/RewardCallbacks.luau`. A missing handler makes the claim fail.
5. Give and claim through `QuestService:GiveQuest` / `QuestService:ClaimQuest` (admin commands: `giveQuest`, `claimQuest`, `progressObjective`).

## Flags

- `Temporary = true` — session only; `PlayersService` strips the quest from saved data.
- `Repeatable` (default `false`) — a claimed quest stays in `PlayerSaveData.Quests` with `ClaimedAt` and its `RewardsGranted` map and cannot be given again. Set `true` to let `GiveQuest` reset the quest under the same ID; the previous reward history is cleared.

Claiming a completed quest grants each reward once and writes `ClaimedAt`. Failed rewards are not marked, so a later `ClaimQuest` retries only those. The quest stays in the proxy so the client can show which rewards were already received. See [[Data schemas and Proxy]].

## Server API

- `QuestService:GiveQuest(player, questId, temporaryOverride?)` issues a quest with every objective at zero; `temporaryOverride` overrides the config's `Temporary`. Returns `false` when the ID is unknown or the quest is already held (see `Repeatable`).
- `QuestService:Progress(player, objectiveId, amount?)` adds a positive integer (default 1) to every matching active objective, capped at its requirement. Returns the number of objectives changed and the IDs of quests completed by the call; completion does not grant rewards.
- `QuestService:ClaimQuest(player, questId)` grants the rewards of a completed quest and returns whether all of them succeeded.
- `QuestService:RemoveQuest(player, questId)` deletes a quest without granting rewards.

A reward handler receives `(player, rewardValue, questId, playerComponent)`. An error or `false` leaves that reward unmarked, so a later `ClaimQuest` retries it.

## Existing seed

`src/shared/configs/Quests/Test.luau` is the minimal working example; its lore text is a placeholder. See [[Quest seeds]].

## Verification

- In Studio: `giveQuest`, `progressObjective`, `claimQuest` — objectives reach their caps, `CompletedAt` and `ClaimedAt` are written, `RewardsGranted` stays in the proxy.
- Claim twice: the second `ClaimQuest` fails; `giveQuest` for the same ID also fails unless `Repeatable = true`.
- For `Repeatable = true`: claim the rewards, give the same ID again, complete it and claim again — rewards are paid a second time.
- `lune run tools/format.luau --fix --src`.

Related: [[Services and dependencies]], [[Lore home]], [[Quest template]].
