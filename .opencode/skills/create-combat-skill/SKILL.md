---
name: create-combat-skill
description: "Generate new Luau combat skills for Project-Ability-Codex (PAC) — src/server/skills/*.luau with correct SkillData, Sequencer frames, CombatService Hitbox/Attack, VFX effects, asset lookup and registration in specs/Specs.luau. Use this skill whenever the user asks to add, write, implement, create or refactor a combat ability, skill or move in PAC: «создай скилл», «напиши абилку», «новый приём для персонажа», «добавь удар/блок/чардж», even if they never say the words skill module. This skill produces the actual Luau module; for explanations of how PAC combat works, use pac-combat. Do NOT use it for a Russian ТЗ/technical design doc (use create-tech-spec) or for whole character specs, skins and binds (use create-spec)."
---

# Create Combat Skill

Create a combat skill module under `src/server/skills/` and wire it into a spec. Skills in PAC are deliberately **not** template-driven: each one defines its own private data and flow. The only real contract is that the module returns a table shaped like `types.SkillData`.

## Workflow

1. **Find the closest existing skill** and read it — do not invent a structure. `src/server/skills/TEMPLATE.luau` is the canonical stub; `patterns.md` maps intent → example file.
2. **Copy the idiom, not the numbers**: `const` for immutable bindings, `function Skill.onInit(self)`, `self.Cleaner` (a `Crane.Buttler`), `self:GetAsset("Category/Name")`. Keep one-use frame values inline; put skill-specific data in the `SkillData` table and read it through `self.Data`.
3. **Choose the flow the skill needs**: a Sequencer, a promise over signals, or a direct toggle. For distinct outcomes such as miss vs. successful grab/throw, use separate sequences when that keeps each path and its cleanup clear. Store the initial sequence as `self.Sequence`; create/store the follow-up sequence only when its branch starts.
4. **Read only the references you need**, from the index at the bottom.
5. **Register**: add the module key to the spec's `Skills` table and a bind to `src/shared/configs/Specs.luau`.
6. **Verify** with `lune run tools/format.luau --fix --src`, then `lune run tools/context.luau` / `lune run tools/impact.luau <target>`. There is no test runner; sanity-check in Studio.

## Rules that break code if ignored

These are the highest-frequency mistakes. They are expanded in the references.

- `VFXService:StartEffect/StopEffect` take **exactly three arguments**: `(players, effectName, dataTable)`. Never pass `RootPart` or an animation as a positional argument.
- Skills own `self.Cleaner` (Buttler), **not** `self.Janitor`. Sequences own `seq.Cleaner`.
- A Sequencer validator key is `Validator`, not `Validate`. `Validate = function() ... end` inside a sequence is silently ignored (and exists as dead code in a couple of older skills).
- Repeated frames use `Interval = N` / `Offset = M` keys on the frame entry, not `if frame % N ~= 0 then return end`.
- `SkillCharacters` are **typed bot tags** (`"Hit"`, `"Stun"`, `"Blockable"`, `"PerfectBlock"`, `"BlockBreak"`, ...), not free-form strings. `OnlyForStand` is a `Tag` value, `BaseSpec` is the asset-fallback field, `Checks` is a private table read by `Skill:Validate`.
- A **guard-breaking** hit must set `PerfectBlockable = false`: a perfect block parries first, and `BlockBreak` never applies in that branch (`Block.luau:89-96`). Leaving it `true` produces a finisher that can never break a held guard.
- `DisplayName` is required. The module **filename** is the skill `Id` and must equal the key in the spec's `Skills` table; the string value (`~/skills/...`) is only a convention.
- Every bind is hold-to-cast on the server. Long casts should release on `self.Deactivated` rather than assuming a single press.
- Use `const` for immutable imports, services, cached assets and computed bindings; use `local` for local helper functions. Do not hoist one-use frame numbers or skill-only tuning above the `Skill` table: keep frame literals in `Frames`, and put tunable skill data in the table for access through `self.Data`.
- Keep helper logic local to the skill when it is only used there. Use `Skill` methods for lifecycle callbacks or behavior genuinely shared by the skill, not to avoid local functions.
- Keep arrays as arrays and use `table.find`, `table.insert`, `table.remove` and `table.clear`. Avoid `table.clone` in combat paths; `CombatService:Attack` already clones and freezes `Info`. Clone only when independent shallow ownership is needed.
- Trust framework guarantees (`Crane:GetService`, `self.Character`, and an unconditionally created `self.Sequence`). Do not guard that sequence with `if self.Sequence` in `Activate` or `Interrupt`; guard an alternate sequence only if its branch may not have created it. Validators should contain only checks that can actually change or invalidate the cast.
- Use client-side VFX/animation for presentation-only player movement. Use server movers only for necessary authoritative gameplay motion; avoid bot movers except when the bot genuinely needs physics-driven movement.
- A skill is interruptible when it has an active cast window without `Armor`; inspect the sequence frames rather than guessing from the skill type. `Interrupt` is the handler for being interrupted while active, not normal completion/deactivation. Provide cleanup there and use the `Interruptable` tag when the bot AI needs to recognize the cast as interruptible. `Armor` during the active cast prevents interruption for that protected window.
- Never use `task.wait`. Prefer Sequencer frames and signals. Use `task.delay`, `task.defer` or `task.spawn` only when no suitable synchronous, Sequencer or event-driven option fits; explain the specific reason in a one-line comment and track cleanup.

## Minimal correct stub

```luau
const Players = game:GetService("Players")
const ReplicatedStorage = game:GetService("ReplicatedStorage")
const ServerScriptService = game:GetService("ServerScriptService")
const Crane = require(ReplicatedStorage.shared.packages.Crane)
const types = require(ServerScriptService.server.types)

const Skill: types.SkillData = {
	DisplayName = "NAME",
	Cooldown = 2,
	AttackInfo = {
		Hitbox = { Size = Vector3.new(7, 7, 7), Offset = CFrame.new(0, 0, -3) },
		Damage = 15,
		Block = {
			Blockable = true,
			PerfectBlockable = false,
			BlockBreak = false,
			BlockCancel = false,
			BlockIgnore = false,
		},
		Stun = { Priority = Enums.Stun.Medium, Duration = 0.7 },
	},
}

function Skill.onInit(self)
	const CombatService = Crane:GetService("CombatService")
	self.AlreadyHit = {}
	self.Sequence = self.Cleaner:Add(CombatService.CreateSequence(self.Character, {
		Frames = {
			{ 0, function(seq)
				const anim = self:GetAsset("Animations/NAME")
				seq.Cleaner:Add(function()
					VFXService:StopEffect(Players:GetPlayers(), "Animation", {
						Character = self.Character.instance, Animation = anim.Animation,
					})
				end)
			end },
			{ 30, function()
				const Targets = CombatService:Hitbox({
					Skill = self, Caster = self.Character,
					Info = self.Data.AttackInfo.Hitbox,
				})
				for _, Target in Targets do
					if table.find(self.AlreadyHit, Target) then continue end
					CombatService:Attack({
						Attacker = self.Character, Victim = Target,
						Info = self.Data.AttackInfo,
					}):andThen(function(data: types.AttackData)
						if data.State.Success then table.insert(self.AlreadyHit, Target) end
					end)
				end
			end },
			{ 45 },
		},
	}))
end

function Skill.Activate(self)
	self.Sequence:Play()
	self.Sequence:Await()
end

function Skill.Interrupt(self)
	self.Sequence:Stop()
end

return Skill
```

Treat this as a skeleton: real skills frequently differ, and `Enums`/`VFXService` locals must be declared as in `TEMPLATE.luau`.

## Comments and assets

Do not add a large asset-list comment above the skill. The `GetAsset`/`TryGetAsset` calls and skin config are the source of truth. Add only a short one-line comment when a non-obvious combat invariant or engine behavior needs explanation. Use `GetAsset` for required assets and `TryGetAsset` for optional ones with an `or` default.

## Registration

```luau
-- src/server/specs/<Spec>.luau
Skills = {
	["YourSkill"] = "~/skills/YourSkill",              -- shared
	["YourSkill"] = "@Specs/<Spec>/YourSkill",          -- spec-unique
}

-- src/shared/configs/Specs.luau, inside the spec's Binds
["YourSkill"] = Enum.KeyCode.R,
```

The key must match the module filename. A missing bind produces a warning and the skill is skipped.

## References — read when you need the detail

| File | Read when... |
|---|---|
| `references/contract.md` | defining SkillData fields, lifecycle, `GetAsset`/`BaseSpec`, `Checks`, `Tag`, cooldowns, typed bot tags |
| `references/combat-service.md` | building hitboxes, attacks, block/stun/knockback data, lag compensation, `CreateGrab`, `Equip` |
| `references/sequencer.md` | authoring frames, repeated hits, validators, cleanup, pause/resume |
| `references/vfx.md` | playing/stopping any effect — exact 3-argument signatures and payload fields |
| `references/patterns.md` | implementing combo, dash, grab, barrage, block or stand-tagged skills |
| `references/registration.md` | choosing the analog file, placing the module, debugging binds/IDs |
