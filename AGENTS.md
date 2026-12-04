# PAC — Agent guidance

Documentation lives in `obsidian/` (English, canonical) with a complete Russian mirror in `obsidian/i18n/ru/`. Read the relevant note before editing code; update the note and its ` (RU)` twin when behaviour changes.

## Project basics

- Rojo mapping: `src/shared` → `ReplicatedStorage.shared`; `src/server` → `ServerScriptService.server`; `src/client` → `StarterPlayer.StarterPlayerScripts.client`.
- Pragmas: `--!strict` for type-checked modules; `--!native` and `--!optimize 2` at the top of performance-critical server combat code, above any `require`.
- Naming: PascalCase modules/classes/types, camelCase variables and functions, PascalCase service methods. Two call conventions coexist; match the file (`function Skill:Activate()` is preferred for new code).
- Crane: services via `Crane:CreateService({ Name = "..." })` with `onInit` / `onStart`; components via `Crane:CreateComponent`; access with `Crane:GetService` / `Crane:GetComponent`; cleanup with `Crane.Janitor` / `Crane.Buttler`; signals with `Signal()`; packets with `Crane:GetPacket`.
- Vendored libraries under `src/shared/packages/` are read-only and skipped by the formatter.
- Line endings are mixed CRLF/LF. Do not force a global conversion.
- Verification: there is no automated verification suite. Format with `lune run tools/format.luau --fix --src`; inspect with `lune run tools/context.luau` and `lune run tools/impact.luau <target>`; playtest manually in Studio.

## Route by task

| Task | Read first |
|---|---|
| Combat skill | `obsidian/04-How-to/Create a combat skill.md`, then `obsidian/03-Combat/Skill contract and lifecycle.md` and `obsidian/03-Combat/Sequencer.md` |
| Spec or subspec | `obsidian/04-How-to/Create a spec.md`, `obsidian/04-How-to/Create a subspec.md`, `obsidian/02-Architecture/Spec and SubSpec.md` |
| Attack / damage / block | `obsidian/03-Combat/AttackInfo and AttackData.md`, `obsidian/03-Combat/Attack hooks.md`, `obsidian/03-Combat/Character parameters.md` |
| Hitbox / knockback / VFX | `obsidian/03-Combat/Hitbox and targeting.md`, `obsidian/03-Combat/Knockback and movement.md`, `obsidian/03-Combat/VFX replication.md` |
| Bot behaviour | `obsidian/03-Combat/Bot combat AI.md` |
| Proxy / replication / input | `obsidian/02-Architecture/Data schemas and Proxy.md`, `obsidian/02-Architecture/Input and BindService.md` |
| UI element | `obsidian/04-How-to/Create a UI element.md` |
| Quest | `obsidian/04-How-to/Add a quest.md` |
| Service / component / hook | `obsidian/04-How-to/Create a service or component.md`, `obsidian/04-How-to/Create a hook.md` |
| Formatting and inspection | `obsidian/04-How-to/Formatting and inspection.md`, `obsidian/05-Reference/Gotchas.md` |
| Studio-only runtime control | `obsidian/05-Reference/Bridge (Studio only).md` |
| Newcomer orientation | `obsidian/Home.md`, `obsidian/01-Maps/Developer map.md` |

## Code style and patterns

These rules apply to all new and modified code. Existing code and the vendored libraries in `src/shared/packages/` are not rewritten to satisfy them.

**Error handling — `pcall` only where the engine documents it.** `pcall` converts failures into silent branches, hides type errors and defeats the optimizer, and usually papers over a wrong architectural decision instead of fixing it. Use it only where Roblox's own API documentation requires or recommends it — asynchronous, HTTP-backed calls (`HttpService`, `AssetService`, `DataStore*`, other `*Async` APIs) that can legitimately fail over the network. Never wrap ordinary logic, `require`, or internal module calls. When it is allowed, add a one-line comment naming the documented reason. Validate inputs and let real bugs surface instead.

**Prefer `const` over `local`.** `const` records that a binding never changes, which makes the intent explicit and lets the compiler keep it constant. Use it by default: `GetService` results, `require` results, config tables, computed temporaries. Keep `local` only for bindings you actually reassign — loop counters, accumulators, mutable state. This is already the prevailing style in this repository.

**No custom metatables without a strong reason.** Everything in this system is either a Crane service (`Crane:CreateService`) or a component (`Crane:CreateComponent`); shared behaviour belongs there. Do not invent ad-hoc class-like tables with `setmetatable`/`__index`, and never use `__mode` — weak tables make lifetime implicit and produce hard-to-reproduce GC bugs. If you believe a genuinely abstract class is needed, copy the shape of an existing one first and justify the deviation. Vendored packages and legacy bot structures are exempt.

**No leading underscores in parameter names.** A leading `_` marks a value as throwaway and invites ignoring it. Name every parameter for what it carries: `self` for the implicit argument of dot-called module functions, `context`, `data`, or `unused` when the value must be accepted but is not read. Never delete a positional parameter just to remove the underscore — callers pass by position and will break.

**Minimal comments, English only.** Code should read without commentary. Permit only a short explanatory header when a file's purpose is not obvious from its name, and rare one-line notes explaining *why* a non-obvious line exists (an engine quirk, a workaround, a non-obvious invariant). No commented-out code, no TODO journals, no section banners, no restating what the line already says. Detailed rationale belongs in `obsidian/`, not in source.

**Prefer class methods over local functions.** A local function is recreated when its enclosing scope runs and cannot be reused or overridden; a method (`function Foo:Bar()`) is defined once and follows the service/component pattern. Define behaviour as a method on the type that owns it. Keep a local function only when it captures per-call state a method cannot express, or when it is measurably cheaper — and say which in a comment.

**No `task.delay`, `task.wait`, `task.spawn` without a strong reason.** They detach work into coroutines with nondeterministic ordering, cancellation and cleanup, and `task.wait` is both a performance and determinism trap. Use Sequencer frames for timed skill steps, `Crane.Janitor`/`Buttler` for tracked cleanup, `Signal()` for event-driven wakeups, and plain synchronous calls otherwise. If a delayed or detached call is genuinely the stylistically correct, optimized choice, keep it with a one-line comment stating why. Existing VFX effects that use it are grandfathered.

## Before risky edits

Read `obsidian/05-Reference/Gotchas.md`. Do not assume a test runner exists, do not expose Studio-only tooling in a published game, and do not assume one component per instance after respawns.
