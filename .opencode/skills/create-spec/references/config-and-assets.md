# Config, slots, binds, bots and verification

## `src/shared/configs/Specs.luau`

```luau
export type BindKey = Enum.KeyCode & Enum.UserInputType
export type SpecInfo = {
	DisplayName: string,
	IsPublic: boolean,
	Type: ("Spec" | "SubSpec")?,
	Binds: { [string]: BindKey },
}

const Specs = {
	["Name"] = {
		DisplayName = "Name",
		IsPublic = true,
		Binds = {
			["Dash"] = Enum.KeyCode.C,
			["Block"] = Enum.KeyCode.F,
			["Punch"] = Enum.UserInputType.MouseButton1,
			["Run"] = Enum.KeyCode.LeftControl,
			["UniqueSkill"] = Enum.KeyCode.E,
		},
	},
	["HamonMaster"] = {
		Type = "SubSpec",           -- slot routing; main spec owns body movement
		DisplayName = "Hamon Master",
		IsPublic = true,
		Binds = { ["Charge"] = Enum.KeyCode.LeftAlt },
	},
}
```

`Type = "SubSpec"` is the single source of truth (`SpecService:GetSpecType:62-72`, `Character.SetSpec:187-220`); the actual slot is stamped into `SpecData.Slot` at `SpecService.luau:55`. `TimeStopVision = true` on either slot lets wearers see through Time Stop (`types.luau:621-624`).

## Binds

- **Every skill needs a bind.** `SpecService.CreateSpec:96-107` logs `No bind for skill "<id>" of spec "<name>"` and skips the skill, because an unbound skill would inherit `Enum.KeyCode.Unknown` and fire on every mouse click.
- There is no `Hold` field. `src/client/services/BindService.luau` re-requests held skills on a shared ~12 packets/sec budget (interval `0.08`) and repeats `StopSkill` four times after release so a dropped packet cannot stick a skill.
- Press-to-flip exceptions: `Run` (client `Toggle` flag in `src/client/skills/Run.luau:25`) and `Summon` (`NON_REPEATABLE` list in `BindService.luau:22`).
- Colliding binds: candidates sort by slot (`Spec` before `SubSpec`), then alphabetically by skill id. The first skill that can actually cast takes the key; otherwise it passes to the next. If none can cast, the highest-priority candidate keeps the key until release (`:94-100,151-174`).
- Bind values are plain `Enum.KeyCode` / `Enum.UserInputType` enums. Gamepad bindings are remapped in `src/client/controls/JoystickBinds.luau`; `Touch` is not used in current configs.

## Bot configs (optional)

Bots reference specs/skins by string. Example — `src/shared/configs/Bots/SuperStandless.luau:11-13`:

```luau
return {
	Spec = "Standless",
	SubSpec = "JonathanHamon",
	SubSpecSkin = "PAC Hamon",
	-- ...
}
```

Per-spawn health and per-slot skins come from these configs (`c491f61`, `1603eb4`).

## Studio assets

Assets are **Studio-only** instances; no repo folder, no `.model.json`, no generator script:

```
ReplicatedStorage.assets.Default.*                       -- shared clips/models
ReplicatedStorage.assets.NPC.*                            -- bot spawners
ReplicatedStorage.assets.<Spec>.<Skin>.{Animations,Sounds,Models,VFXs,Stand}
```

`default.project.json` maps only `shared`, `server`, `client` into Rojo. When you create a new spec, create the matching `assets/<Name>/None` folder in Studio with the instances referenced by the skin config.

## Verification

```powershell
lune run tools/format.luau --fix --src
lune run tools/context.luau
lune run tools/impact.luau src/server/specs/<Name>.luau
```

Then in Studio: create the character, switch skin, cast every bound skill, check that `GetAsset` paths resolve for each skin, check colliding binds and hold behavior, and confirm a SubSpec does not overwrite body movement animations.
