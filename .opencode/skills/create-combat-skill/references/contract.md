# Skill contract and lifecycle

Source of truth: `src/server/types.luau:539-590`, `src/server/combat-classes/Skill.luau`.

## `types.SkillData` (exact fields)

```luau
export type SkillData = {
	Id: string,                                  -- assigned by SkillService from the module name
	Tag: string?,                                -- e.g. "OnlyForStand" — gates enablement via Spec:SetEnableSkills
	BaseSpec: string?,                           -- fallback spec id for asset lookup
	Cooldown: number,
	DisplayName: string,                         -- required
	AttackInfo: AttackInfo,
	SkillCharacters: { BotsCharacters.SkillCharacter },
	onInit: (self: Skill) -> (),
	onDestroy: (self: Skill) -> (),
	Activate: (self: Skill) -> (),
	Interrupt: (self: Skill) -> (),
}
```

`Cooldown` and `AttackInfo` are declared required in the strict type but guarded at runtime — a skill without them still works (`Skill.luau:88`, `:56`). All callbacks are guarded at runtime too.

### Private fields are normal

There is no fixed schema beyond the table above. Real skills add their own:
Punch → `ComboCooldown`, `ComboResetTime`, `MaxCombo`; Dash → `DashProperties`; Barrage → `PreBarrageInfo`, `BarrageInfo`, `PostBarrageInfo`; Grab → `Throw`; `Checks` (read by `Skill:Validate`); `AssetPrefix` (runtime state, not a SkillData field).

### `SkillCharacters` is an enum, not free text

Allowed values are keys of `src/shared/bot-characters.luau:1-29`:

`Hit`, `Ragdoll`, `Defense`, `Escape`, `Stun`, `Counter`, `ComboStarter`, `ComboExtender`, `ComboEnder`, `Solo`, `Automatic`, `Buff`, `Debuff`, `Heal`, `Grab`, `Blockable`, `IgnoreBlock`, `BlockBreaker`, `PerfectBlockable`, `Armored`, `Projectile`.

The bot AI consumes these to score skills. Prefer the canonical values: `"PerfectBlock"` and `"BlockBreak"`; the aliases `PerfectBlockable`/`BlockBreaker` exist only as legacy strings and are not recognised by every bot tag mask. `OnlyForStand` is a **Tag**, not a SkillCharacter and not a SkillData field.

## Skill instance (`types.Skill`)

Properties: `Character`, `Spec`, `Data`, `Active`, `Holding`, `Enabled`, `Initialized`, `Cleaner` (Buttler), `Proxy`, `Deactivated` (Signal), `Sequence`.

Methods: `Activate`, `Deactivate`, `Interrupt`, `Pause`, `Resume`, `Validate`, `Init`, `Destroy`, `GetAsset`, `TryGetAsset`, `SetCooldown`, `SetDisplayName`, `SetEnabled`, `SetBind`, `IsOnCooldown`.

## Lifecycle — what actually happens

- `Skill.new` sets `Cleaner = Crane.Buttler.new()` (`:15-37`). There is no `Janitor` field.
- `Spec:AddSkill` calls `skill:Init()` (`:91-98`).
- `Skill:Init` fetches `PathUtil` and `ClientStateService`, calls `Data.onInit(self)`, connects `CombatService.Interrupted` **only when `Data.Interrupt` exists**, enables untagged skills (`Tag == nil`), and publishes `DisplayName` (`:172-192`).
- `Skill.Activate` guards `Active`, sets `Holding`, adds a `CastingSkill` parameter for the whole activation, calls `Data.Activate` under `xpcall`, destroys the guard, then applies `Data.Cooldown` (`:54-89`). Errors stop the sequence + call `Interrupt` and warn (except `Skill:GetAsset:` errors, which are already reported by `GetAsset`).
- `Skill.Deactivate` fires `Deactivated` only if `Holding` (`:91-97`). `Activate` does **not** fire it.
- `Skill.Interrupt` calls `Data.Interrupt` only while `Active` (`:99-103`). The `CombatService.Interrupted` connection in `Init` means you usually don't add your own.
- `Skill.Destroy` calls `Data.onDestroy` then destroys `Cleaner` (`:274-278`).

Cooldowns are multiplied by the character's `CooldownMultiplier`, clamped to ≥ 0, and stored as replicated server time (`ReleaseTime`, `:105-118`). Use `self:SetCooldown(n)` for dynamic cooldowns (e.g. combo end).

## `GetAsset` / `TryGetAsset` / `BaseSpec`

Paths are slash-separated keys into `Spec.Data.Assets`, which is the merged skin table.

```luau
const anim  = self:GetAsset("Animations/Punch" .. self.PunchCount)
const sound = self:GetAsset("Sounds/UppercutVL")
const opt   = self:TryGetAsset("Stats/Grab/FinalFrame") or 30
const stand = self:GetAsset("Stand/Animations/Barrage")
const prefix = self.AssetPrefix or ""                 -- user/stand runtime context
const grab  = self:GetAsset(prefix .. "Animations/Grab")
```

- `TryGetAsset` returns `nil` silently (`:235-244`).
- `GetAsset` warns with the path, spec and skill id, soft-stops the active skill, then `error("Skill:GetAsset: ...")` (`:246-272`). Missing required assets therefore abort the cast loudly — that is intentional.
- Lookup order: current spec's assets → `Data.BaseSpec` spec's assets via `SpecService:GetSpecData({ Id = baseSpecId })` (`:215-232`). There is no per-path "None" fallback in `GetAsset`: `None` is simply `SpecService`'s default skin name.
- Import concrete assets where used, not whole category tables.

## `Checks` and validation

`Skill:Validate` (`:152-170`) rejects a cast when: `NoSkillCast` is set, the skill is disabled, a `Stun`/`Ragdoll`/`Dead` check fails, `Metadata.IsGrounded` disagrees with `Checks.IsGrounded`, `Restand` is set, or the skill is on cooldown.

Set on the module data to opt out of default checks:

```luau
Skill.Checks = { IsGrounded = true, Stunned = false }
```

## Cleanup conventions

- Put sequence-local state/effects in `seq.Cleaner`; put skill-lifetime objects and movers in `self.Cleaner`.
- `Seq.Cleaner:Add(obj)` / `:Set(key, obj)` / `:Remove(key)` are Butler methods.
- `Interrupt` should stop the sequence; VFX cleanup is usually registered as `seq.Cleaner:Add(function() ... end)` at frame 0 rather than repeated in `Interrupt`.
