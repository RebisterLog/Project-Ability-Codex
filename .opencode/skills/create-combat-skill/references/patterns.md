# Skill patterns — current implementations

Always open the named file before writing; these notes flag what actually changed.

## Single hit with sequence — `TEMPLATE.luau`, `Undyne/ArcSpearStrike.luau`

Frame 0: parameters + animation/sound + cleanup. Hit frame: `Hitbox` → `Attack` with `AlreadyHit` dedupe. Final frame marker. `Activate` plays and awaits; `Interrupt` stops.

## Combo — `Punch.luau`

Fields: `ComboCooldown = 1.5`, `ComboResetTime = 1.5`, `MaxCombo = 4`. Animations `Punch1`..`Punch4`; sounds `Punch1`..`Punch4`.

Current order in `Activate`: cancel any pending reset timer, play and await the sequence, **then** increment `PunchCount`, and either set the combo cooldown at max or schedule a reset. Use `Enums.CastSpeed.Medium` for the walk-speed cap. Tags: `{ "Hit", "Stun", "ComboStarter", "Blockable" }`. Dynamic asset key: `"Animations/Punch" .. self.PunchCount`.

## Dash — `Dash.luau`, shared `DashMovement`

`DashProperties = { Speed = Config.Speed }` — **there is no `Time` field any more**; tuning lives in `DashMovement.Config`. Direction comes from `DashMovement.GetDashDirection(Normal)` → `"Forward"/"Back"/"Left"/"Right"`; animations `DashForward`, `DashBack`, `DashLeft`, `DashRight` (often global `Assets.Default.Dash.*`). `Activate` deliberately does **not** await the sequence (`Dash.luau:17-19,182-185`) because dash owns its own mover; mover state lives in `self.Cleaner`, walk lock via `seq.Cleaner:Set("DashWalkLock", ..., "Destroy")`. It registers its own `CombatService.Interrupted` connection for that reason.

## Grab — `Grab.luau`

Two sequences: `Sequence` (approach/hitbox) then `GrabSequence` (throw), plus `CombatService:CreateGrab(...)` for the bind.

There are **no** `OnGrab`/`OnThrow` fields, no `Prefix`, no `StartHitFrame`/`EndHitFrame`. Current asset reads:

```luau
const offset = self:TryGetAsset("Stats/Grab/AnimationOffset")
	or CFrame.new(0, 0, -4) * CFrame.Angles(0, math.pi, 0)
const finalFrame = self:TryGetAsset("Stats/Grab/FinalFrame") or 30
const prefix = self.AssetPrefix or ""      -- "Stand" for stand-on grabs
const grabAnim = self:GetAsset(prefix .. "Animations/Grab")
```

Skin keys are `Grab`, `GrabThrow`, `GrabThrowVictim` (and `Sounds.Grab`, `Grabbed`, `GrabVL`). `Throw` data: `Priority = Enums.IFrames.Grab`, Damage 10, `Push = 100`, `Lift = 30`, `Hold = 0.1`, `MaxForce` Vector3, Stun Heavy 1s, Ragdoll 0.75. Use `Validator` (not `Validate`) on the sequence; `Grab.luau`'s `Validate = ...` is dead code.

## Barrage — `Barrage.luau`

Three phases: `PreBarrageInfo`, `BarrageInfo` (looping section), `PostBarrageInfo`; `BarrageInfo` also carries `HitAnimations`.

Current hit scheduling uses frame keys — do not use `if frame % 4 ~= 0 then return end`:

```luau
{ 45, function(seq, frame) ... end, 190, Interval = 4, Offset = 3 },
```

End/stop frames are 191, 205 and 235. Hold-to-cast release is driven by `self.Deactivated:Once(...)`.

## Block — `Block.luau`

Promise over signals; no sequence. Local `Crane.Janitor.new()` collector, `CombatService.Attacked:Connect` with a `Precast` check on `Data.Victim`, `self.Deactivated:Once(resolve)`, then:

```luau
Promise.new(function(resolve)
	Collector:Add(self.Deactivated:Once(resolve))
	Collector:Add(CombatService.Attacked:Connect(function(Type, Data) ... end))
end):finallyCall(Collector.Destroy, Collector):catch(warn):await()
```

Block flags are handled independently per flag (see `references/combat-service.md`); block resolution is centralised, so do not reimplement guard logic.

## Stand-tagged skills — `StandBarrage.luau`, `StarStrike.luau`, `GroundSlam.luau`, `Summon.luau`

Set `Tag = "OnlyForStand"` on the module. `Summon` toggles these with `Spec:SetEnableSkills("OnlyForStand", state)` (`Spec.luau:85-89`). Stand assets live under `Assets.Stand.*` — read them as `self:GetAsset("Stand/Animations/NAME")` or set `AssetPrefix = "Stand/"` at runtime. `BaseSpec = "<Spec>"` provides asset fallback for shared skills used by multiple specs (e.g. `Charge.luau:44`).

## Hold-to-cast charge — `JonathanHamon/Charge.luau`

Every bind is re-sent while held, so a charge skill accumulates over repeated activations and finishes on `self.Deactivated`. Keep the hold state on `self`, use `loopedAnimation` assets, and release cleanly on `Interrupt`.
