# Quest template

> Status: `template` — copy this file before writing.

**Id:** [TODO]
**Title:** [TODO]
**Quest giver:** [TODO: character note]
**Level / requirement:** [TODO]
**Location:** [TODO: location note]
**Status:** [TODO: draft / canon]

## Premise

[TODO: two or three sentences.]

## Objectives

| # | Objective | Trigger | Reward |
|---|---|---|---|
| 1 | [TODO] | [TODO] | [TODO] |
| 2 | [TODO] | [TODO] | [TODO] |

## Steps and dialogue

1. [TODO: opening dialogue]
2. [TODO: mid-quest event]
3. [TODO: completion dialogue]

## Failure / abandonment

[TODO: what happens, what is cleaned up.]

## Rewards

[TODO: items, progression, unlocks.]

## Implementation

- Config: `src/shared/configs/Quests/<Id>.luau` (`Temporary`, optional `Repeatable`, `SubQuests`, `Rewards`)
- Runtime: `src/server/services/QuestService/init.luau`; reward handlers in `RewardCallbacks.luau`
- How-to: [[Add a quest]]
- Related mechanic note: [[Services and dependencies]]

## Lore continuity

[TODO: which characters, factions and story arcs this quest touches.]

## Open questions

- [TODO]
