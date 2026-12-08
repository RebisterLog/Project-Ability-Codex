# Spec module — `src/server/specs/<Name>.luau`

## Current template

```luau
const ReplicatedStorage = game:GetService("ReplicatedStorage")
const ServerScriptService = game:GetService("ServerScriptService")
const Configs = ReplicatedStorage.shared.configs            -- NOT Configuration.ConfigsFolder.Value
const SpecsConfig = require(Configs.Specs)
const types = require(ServerScriptService.server.types)

const Spec = {
	Skills = {
		["Dash"] = "~/skills/Dash",
		["Punch"] = "~/skills/Punch",
		["Block"] = "~/skills/Block",
		["Run"] = "~/skills/Run",
		-- ["Grab"] = "~/skills/Grab",  -- currently commented out in most specs

		["ShellLaunch"] = "@Specs/Gerson/ShellLaunch",
		["UniqueSkill"] = "@Specs/Name/UniqueSkill",
	},

	onInit = function(self: types.Spec)
		-- see patterns below
	end,
}

return Spec
```

`Configuration`/`skills` locals linger in a few real files but are not part of the contract. The spec module itself only has `Skills` and optional `onInit`; SubSpecs, skins, bind lists and `Type` live in `Specs.luau` / `Skins/`, not here.

## `Skills` path conventions (documentation only)

| Value | Meaning | File |
|---|---|---|
| `~/skills/Dash` | shared skill | `src/server/skills/Dash.luau` |
| `@Specs/Undyne/ArcSpearStrike` | spec-unique skill | `src/server/skills/Undyne/ArcSpearStrike.luau` |
| `~/skills/Undyne/WaitALittleBit` | spec-owned skill stored in a subfolder | `src/server/skills/Undyne/WaitALittleBit.luau` |

`SkillService:CreateSkill` (`:61-78`) scans `ServerScriptService.server.skills` descendants and matches **module name to the key**. The value string is never dereferenced; `PathUtil`'s `@Specs` branch calls a nonexistent `SpecService:GetInfo`. Keep the convention for readability, but the key and filename must match.

Skill modules need `DisplayName`; use `BaseSpec = "<Spec>"` when a shared skill should fall back to another spec's skin assets (e.g. `JonathanHamon/Charge.luau:44`).

## `onInit` — real patterns

**Gerson** (`src/server/specs/Gerson.luau:21-33`) — clone a model and reuse its existing Motor6D:

```luau
onInit = function(self: types.Spec)
	const hammer = self.Data.Assets.Models["Hammer"] :: Model
	if hammer then
		const copy = self.Cleaner:Clone(hammer)
		copy:PivotTo(self.Character.instance:GetPivot())
		const motor = copy:FindFirstChildOfClass("Motor6D")
		motor.Part0 = self.Character.instance:WaitForChild("Right Arm")
		copy.Parent = self.Character.instance
	end
end,
```

**Undyne** (`src/server/specs/Undyne.luau:24-28`) — let CombatService weld it:

```luau
onInit = function(self: types.Spec)
	const CombatService = Crane:GetService("CombatService")
	const spear = CombatService:Equip(self.Character, self.Data.Assets.Models["Spear"])
	self.Cleaner:Add(spear)
end,
```

**Standless** (`src/server/specs/Standless.luau:25-33`) — cosmetic clones on both arms; **JonathanHamon** (`src/server/specs/JonathanHamon.luau:12`) — empty (`function(_self) end`).

**TheWorld / StarPlatinum** (`src/server/specs/TheWorld.luau:24-40`, `StarPlatinum.luau:22-41`) — register the stand with `StandService`, set model attributes, no manual weld.

Always use `self.Cleaner:Clone(...)` / `self.Cleaner:Add(...)` so the model is destroyed with the spec. The old `weapon:Clone()` + hand-built `Motor6D` snippet is obsolete except as a loose analogy.

## `SpecData` — what config + module + skin are merged into

`src/server/types.luau:614-669`: `Id`, `Slot`, `InstanceId?`, `DisplayName`, `IsPublic`, `TimeStopVision?`, `Binds`, `Assets` (`Animations`, `Sounds`, `Models`, optional `Stand` with its own animations/sounds/models/aura), `Skills`, `onInit`. Config entries override module fields (`SpecService.luau:50-56`); `Assets` comes from the selected skin (`:56`).

`Slot` comes from `Type` in `Specs.luau` (default `"Spec"`). `SpecService:GetSpecType` (`:62-72`) is the routing source of truth. `InstanceId` is stamped per owned spec copy (`:80-81`).

## Lifecycle — accurate line references

1. `Character.SetSpec` (`src/server/components/Character/init.luau:187-220`) calls `SpecService:CreateSpec` at `:198`, then `created:Init({ Movement = slot == "Spec" })` at `:217`. A SubSpec therefore does not own body movement animations.
2. `SpecService.CreateSpec` (`:74-120`) gets merged data, shallow-clones it per owner, creates skills via `SkillService:CreateSkill` (`:86-89`), adds them with `spec:AddSkill` (`:91`), assigns binds (`:93-109`), and returns the spec. **It does not call `Init`.**
3. `Spec.Init` (`src/server/combat-classes/Spec.luau:37-63`) sets `Idle/Run/Walk/Jump/FreeFall` attributes (falling back to `ConfigService:Get("DefaultAnimations").Movement` at `:42-59`), respects `options.Movement`, then calls `self.Data.onInit(self)` at `:62`.
4. `Spec:AddSkill` (`:91-98`) calls `skill:Init()`, which calls the skill's `onInit` (`Skill.luau:172-192`).
