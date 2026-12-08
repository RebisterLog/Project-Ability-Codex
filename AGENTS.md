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
- Semantic docs search: the `rag_search` tool searches project docs and Roblox docs; on a fresh clone run `npm install` then `npm run rag:index` once (first build downloads the model and Roblox snapshot).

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

**Prefer `const` over `local`.** Use `const` whenever a binding is not reassigned: `require` results, service references, cached assets, computed values and immutable config. Use `local` only for reassigned bindings and local function declarations. In skills, keep one-use frame numbers and values inline in the sequence instead of hoisting them into constants; put skill-specific data in the `SkillData` table and read it through `self.Data`, and keep runtime state on `self`.

**No custom metatables without a strong reason.** Everything in this system is either a Crane service (`Crane:CreateService`) or a component (`Crane:CreateComponent`); shared behaviour belongs there. Do not invent ad-hoc class-like tables with `setmetatable`/`__index`, and never use `__mode` — weak tables make lifetime implicit and produce hard-to-reproduce GC bugs. If you believe a genuinely abstract class is needed, copy the shape of an existing one first and justify the deviation. Vendored packages and legacy bot structures are exempt.

**No leading underscores in parameter names.** A leading `_` marks a value as throwaway and invites ignoring it. Name every parameter for what it carries: `self` for the implicit argument of dot-called module functions, `context`, `data`, or `unused` when the value must be accepted but is not read. Never delete a positional parameter just to remove the underscore — callers pass by position and will break.

**Minimal comments, English only.** Add a short one-line comment only when it explains a non-obvious reason, engine quirk, workaround or combat invariant. Do not comment routine/template code, obvious lines, or duplicate asset paths already visible in `GetAsset` calls. No commented-out code, TODO journals, section banners or multi-paragraph comments. Detailed rationale belongs in `obsidian/`, not in source.

**Use local helper functions in skills.** Keep one-off helpers local to the skill module or cast when that makes the flow easier to read; do not turn them into `Skill` methods just to avoid a local function. Use `Skill` methods for lifecycle callbacks or behavior genuinely shared/reused by the skill.

**Avoid defensive checks for framework guarantees.** Do not add nil checks around values the lifecycle guarantees, such as a service returned by `Crane:GetService`, `self.Character`, or a sequence created unconditionally in `onInit`. In validators, check only conditions that can actually change or invalidate the cast. Keep checks for genuinely optional values, external input and documented fallible APIs.

**Prefer arrays for ordered collections.** Use maps only when keyed lookup is needed. For arrays, use `table.find`, `table.insert`, `table.remove` and `table.clear`; avoid converting a list into a dictionary without a concrete need.

**Avoid `table.clone` in combat paths.** It is shallow and allocates a new table; prefer reusing a table when ownership and concurrent use make that safe. Clone only when an independent snapshot is required, and do not assume nested tables were copied.

**Keep visual movement client-side where possible.** Use client-side VFX/animation for movement that is presentation-only. Create server movers when gameplay needs authoritative physics, such as bot movement or a real knockback—not just to make a player look like they moved.

**Use Sequencer and signals instead of `task` scheduling.** Never use `task.wait`. Put timed skill work in Sequencer frames and wait for events through signals. Use `task.delay`, `task.defer` or `task.spawn` only when detaching/scheduling work is necessary and no suitable synchronous, Sequencer or event-driven option fits; add a one-line comment stating why and track cleanup. Existing use elsewhere is not a reason to copy it.

## Before risky edits

Read `obsidian/05-Reference/Gotchas.md`. Do not assume a test runner exists, do not expose Studio-only tooling in a published game, and do not assume one component per instance after respawns.
