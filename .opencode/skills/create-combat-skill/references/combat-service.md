# CombatService, attack data and enums

Source: `src/server/services/CombatService/init.luau`, `src/server/types.luau:83-177`, `src/shared/combat/*`, `src/server/Enums.luau`.

## `CombatService:Hitbox(data)`

```luau
const targets = CombatService:Hitbox({
	Skill = self,                    -- optional; fires Casted signal
	Caster = self.Character,         -- required
	Info = {
		Size = Vector3.new(7, 7, 7), -- Vector3 -> GetPartBoundsInBox; number -> radius
		Offset = CFrame.new(0, 0, -3),
		Origin = CFrame.new(...),    -- optional, overrides RootPart.CFrame
		SortByDistance = true,
		CanQueryCaster = false,
		Parameters = OverlapParams,
		Debug = true,
		MovementCorrection = true,   -- NEW: bounded lag compensation for melee
	},
})
```

`MovementCorrection` (`:65,85-102` of CombatService) uses `ClientStateService:GetMetadata(Caster).Predicted` when available, otherwise a velocity heuristic clamped by `MOVEMENT_CORRECTION_LIMIT = 2`. It is ignored when `Info.Origin` is explicitly set. `Punch.luau` uses it.

## `CombatService:Attack(data)`

`Attacker` may be omitted when `Skill = self` is present. `Info` is cloned and deep-frozen; `OriginalInfo` is kept on the result. Returns a Promise resolved after all hooks apply.

```luau
CombatService:Attack({
	Attacker = self.Character,
	Victim = Target,
	Info = AttackInfo,
}):andThen(function(data: types.AttackData)
	if not data.State.Success then return end
	-- data.State.Continue / Blocked / BlockBroken / PerfectBlocked ...
end)
```

### AttackInfo fields

`Priority`, `Hitbox` (a skill-private convention, not part of the type), `Damage`, `Restand`, `Block`, `Stun`, `Bleed`, `Burn`, `Knockback`, `Ragdoll`, `Angular`, `HitEffects`, `HitSounds`, `HitAnimations`.

**Block flags are all required booleans** (`src/shared/combat/Block.luau:14-20`):

```luau
Block = {
	Blockable = true, PerfectBlockable = false,
	BlockBreak = false, BlockCancel = false, BlockIgnore = false,
}
```

`BlockIgnore` is dominant; `BlockBreak` is independent of `Blockable`. However, a perfect block against `PerfectBlockable = true` is resolved **before** the guard-break branch: it sets `PerfectBlocked`/`Absorbed` and `BlockBreak` never fires (`Block.luau:89-96`). So a guard-breaking finisher needs `PerfectBlockable = false` even though `Blockable = true`. A blocked hit produces `State.Absorbed` (`Hooks/Block.luau:35-46`), which strips Damage, Ragdoll, Restand, Stun, Bleed, HitEffects, Knockback and Angular from the applied hit.

### `AttackData.State`

`Success`, `Continue`, `Blocking`, `Blocked`, `BlockBroken`, `BlockCanceled`, `PerfectBlocking`, `PerfectBlocked`, `BlockIgnored`, `IFrames`, `Armored` (and an untyped `Ragdolled`). `AttackData` also carries `OriginalInfo`, `DamageDealt`, `NoDeathDeferred`.

## Stun / IFrames / knockback

```luau
Enums.Stun = { None = 0, Light = 10, Medium = 20, Heavy = 30 }
Enums.IFrames = { Ragdoll = 10, Dodge = 15, Grab = 50, True = 10000 }
Enums.StunTime, Enums.StunSpeed, Enums.Ragdoll, Enums.CastSpeed  -- also available
```

```luau
Knockback = {
	Direction = { Mode = "AwayFromAttacker" },  -- TowardsAttacker | FromPoint | Custom | ToFront
	Push = 40, Lift = 50, Hold = 0.1,
	Stiffness = math.huge,                     -- default
	MaxForce = "Auto",                         -- default: unlock Y only when Lift ~= 0; may be a Vector3
}
```

Presets: `"Launch"`, plus `"Tap"`, `"Shove"`, `"Slam"`. `Direction.Add` accepts `ToFront`/`Custom` offsets. `Hold` is the mover lifetime, not damping.

## Character parameters

`character:AddParameter(name, value)` returns `{ Value, Cleaner, Destroy }`. Removal is by destroying the returned object. Layering is parser-based, not "newest wins": `LowestParser` for `MaxWalkSpeed`/`MaxJumpPower`, `HighestParser` for `MinWalkSpeed`/`IFrames`, priority parser for `Stun`, `MultParser` for multipliers, `ORParser` for booleans, `LastParser` for `CastingSkill`.

Common names: `MaxWalkSpeed`, `MinWalkSpeed`, `MaxJumpPower`, `IFrames`, `Stun`, `Armor`, `Timescale`, `Ragdoll`, `Restrain`, `NoCollision`, `CastingSkill`, `CooldownMultiplier`, `DamageMultiplier`, `DamageReceivalMultiplier`, `HealMultiplier`, `NoRotate`, `Bleeding`, `Burning`, `GodMode`, `Restand`, `NoSkillCast`, `NoDeath`, `DamageHold`, `HamonCharge`.

Use `Enums.CastSpeed.Medium` (not a literal) for cast-time speed caps. Other helpers: `SetParameterValue`, `RefreshParameter`, `WatchParameter`.

## Other CombatService helpers

- `CombatService.CreateSequence(character, data)` → Sequencer, speed adjusted from `Timescale` (clamped 0..10).
- `CombatService:CreateGrab(...)` — used by `Grab.luau` for the grab bind.
- `CombatService:Equip(character, model)` — welds a weapon model and returns an object to add to `self.Cleaner` (used by `Undyne.luau`).
- `CombatService:AddArmor(character, true)` — returns a cleanup object.
- `CombatService.Attacked`, `CombatService.Interrupted` — signals; `Interrupted` is auto-connected by `Skill:Init` when `Interrupt` exists.

GUID registration inside `Hook` is internal to `CombatService:onStart`; skills do not register hooks by name.
