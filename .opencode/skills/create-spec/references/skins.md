# Skin configs — `src/shared/configs/Skins/<Spec>/<Skin>.luau`

## Loading and inheritance

`src/shared/configs/Skins/init.luau:20-37` iterates **Folders** named after specs. It requires `None` as the fallback, then for every other ModuleScript does a recursive `mergeSkin(fallback, override)` — plain tables merge, Roblox instances / CFrames / enums are leaves. `helpers.luau` is a root ModuleScript and is skipped.

Therefore:

- Every spec needs a `None.luau`; it must contain the full asset set.
- Extra skins are **partial overrides** — list only what changes (`JonathanHamon/PAC Hamon.luau` overrides two Models).
- Skin names may contain spaces (`"PAC Hamon"`), and bot configs reference them by string.

## Helpers (`src/shared/configs/Skins/helpers.luau`)

```luau
const Helpers = require(script.Parent.Parent.helpers)
const idleAnimation = Helpers.idleAnimation     -- { Animation, Priority = Idle }
const movementAnimation = Helpers.movementAnimation -- Priority = Movement
const actionAnimation = Helpers.actionAnimation -- Priority = Action, Looped = false
const loopedAnimation = Helpers.loopedAnimation -- Priority = Action, Looped = true
const sound = Helpers.sound                     -- { Sound, Volume = Volume or 1 }
```

All six current `None` skins require these helpers.

## Full key reference (current names)

```luau
const Assets = game:GetService("ReplicatedStorage").assets
const Animations = Assets.Name.None.Animations
const Sounds = Assets.Name.None.Sounds
const Models = Assets.Name.None.Models
const VFXs = Assets.Name.None.VFXs
const GlobalAnimations = Assets.Default        -- global Dash / movements / hits
-- const NonArmedSpecs = ...                    -- seen in Standless/None.luau

return {
	Animations = {
		-- Body movement: Idle, Walk, Run, Jump, FreeFall (Idle/Walk/Run required by Spec.Init)
		Idle = idleAnimation(Animations.User.Movements.Idle),
		Walk = movementAnimation(Animations.User.Movements.Walk),
		Run = movementAnimation(Animations.User.Movements.Run),

		-- Combat
		Block = actionAnimation(Animations.User.Block),
		Punch1 = actionAnimation(Animations.User.Punches.Punch1), -- ..Punch4
		DashForward = actionAnimation(GlobalAnimations.Dash.Forward), -- Back/Left/Right too
		Grab = actionAnimation(Animations.User.GrabStart),
		GrabThrow = actionAnimation(Animations.User.GrabHit),
		GrabThrowVictim = actionAnimation(Animations.Enemy.Grab),

		-- Stand-on grab variants come from `Stand/Animations/...`, not StandOffGrab*
		-- Character-specific skills: any key the skill reads with GetAsset
		Charge = loopedAnimation(Animations.Charge),
	},
	Sounds = {
		Punch1 = sound(Sounds.Punches.Punch1), -- ..Punch4
		Grab = sound(Sounds.GrabStart),
		Grabbed = sound(Sounds.GrabHit),
		GrabVL = sound(Sounds.GrabVoice),
		Charge = sound(Sounds.Charge),
	},
	Models = {
		DashEffect = Models.DashEffect,
		ArmPunchTrail = Models.ArmPunchTrail,
		SendoHamon = Models.SendoHamon,
	},
	VFXs = { Charge = VFXs.Charge },
	Stand = {
		Animations = { Summon = actionAnimation(Assets.Name.None.Stand.Animations.Summon) },
		Sounds = { Summon = sound(Assets.Name.None.Stand.Sounds.Summon) },
		Models = {},
		-- Aura = Folder?,
	},
	Stats = {
		Grab = {
			AnimationOffset = CFrame.new(0, 0, -4) * CFrame.Angles(0, math.pi, 0),
			FinalFrame = 75,
		},
	},
}
```

Notes:

- `PunchHit`, `StandOffGrab`, `StandOnGrab`, `StartHitFrame`, `EndHitFrame` **do not exist** in current skins. `Grab.luau` reads only `Stats/Grab/AnimationOffset` and `Stats/Grab/FinalFrame` (`Grab.luau:92-96`); `StartHitFrame` is used only by `Counter.luau:99-102`.
- `Looped` is set by `actionAnimation`/`loopedAnimation`; do not hand-write `Priority` tables.
- `Stats.Grab.FinalFrame` varies: 30 for Standless, 75 for Gerson/Undyne.
- While skill code uses `self:GetAsset("Stand/...")` for stand assets, skin configs put stand content under the separate top-level `Stand` table (see `TheWorld/None.luau:60-109`).

## Extra skins and ownership

```luau
-- src/shared/configs/Skins/JonathanHamon/PAC Hamon.luau
const Assets = game:GetService("ReplicatedStorage").assets
const Models = Assets.JonathanHamon["PAC Hamon"].Models

return { Models = {
	SendoHamon = Models.SendoHamon,
	YellowOverdrive = Models.YellowOverdrive,
} }
```

Non-default skins are not auto-equipped. Grant via the `addSkin` terminal command (`src/server/terminal-commands/addSkinServer.luau:7-30`) and equip via `changeSkin` (`changeSkinServer.luau:5-15`); ownership/equipped state lives in `SkinModule.luau:15-72`. Bot configs can select a skin per slot, e.g. `Bots/SuperStandless.luau:11-13` sets `SubSpec = "JonathanHamon"` and `SubSpecSkin = "PAC Hamon"`.

## Studio asset layout

```
ReplicatedStorage.assets.<Spec>.<Skin>/
    Animations/ (User/, Enemy/, Stand/, Punches/, Movements/ ...)
    Sounds/     (Punches/, Stand/ ...)
    Models/
    VFXs/
    Stand/       (Animations/, Sounds/, Models/, Aura)
```

Global clips live in `ReplicatedStorage.assets.Default`. There is no `Music/` folder in use and no asset generator in `tools/`.
