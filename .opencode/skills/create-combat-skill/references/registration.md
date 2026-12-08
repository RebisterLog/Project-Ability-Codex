# Registration, paths and verification

## Where files go

```
src/server/skills/<Skill>.luau              -- shared, usable by any spec
src/server/skills/<Spec>/<Skill>.luau       -- spec-unique
src/server/specs/<Spec>.luau                -- spec's Skills table
src/shared/configs/Specs.luau               -- DisplayName, Type, Binds
src/shared/configs/Skins/<Spec>/<Skin>.luau -- assets the skill reads
```

## How IDs actually resolve

The spec's `Skills` table maps skill id → a **convention string**:

```luau
["Dash"] = "~/skills/Dash"                        -- shared
["ArcSpearStrike"] = "@Specs/Undyne/ArcSpearStrike" -- spec-unique
["WaitALittleBit"] = "~/skills/Undyne/WaitALittleBit" -- spec-owned, stored in a subfolder
```

`SkillService:CreateSkill` (`src/server/services/SkillService.luau:61-78`) scans `ServerScriptService.server.skills` descendants and matches by **module name**. It never dereferences the string value. Therefore:

- The key **must equal the module filename**.
- Two modules with the same name resolve by traversal order — avoid that.
- `PathUtil:Parse` exists but its `@Specs` branch calls a nonexistent `SpecService:GetInfo`; treat the prefix strings as documentation only.

## Binds

```luau
["YourSkill"] = Enum.KeyCode.R,
["Punch"] = Enum.UserInputType.MouseButton1,
```

- There is no `Hold` field any more. Every bound skill is hold-to-cast: `BindService` re-requests it at a shared ~12 packets/sec budget and repeats `StopSkill` briefly after release.
- Press-to-flip exceptions: `Run` (client `Toggle` flag) and `Summon` (explicit `NON_REPEATABLE` list in `BindService`).
- Colliding binds: candidates are sorted by slot (`Spec` before `SubSpec`) then alphabetically by skill id; the first castable skill takes the key, otherwise it passes to the next. If none can cast, the highest-priority one waits until release.
- A skill with no bind logs `No bind for skill "<id>" of spec "<name>"` and is skipped (`SpecService.luau:96-107`).
- Gamepad binds are remapped in `src/client/controls/JoystickBinds.luau`.

## What to copy from — real files

| Intent | File |
|---|---|
| Canonical stub | `src/server/skills/TEMPLATE.luau` |
| Simple toggle / onDestroy | `Run.luau` |
| Single hit + sequence | `ArcSpearStrike.luau` (in `Undyne/`), `TEMPLATE.luau` |
| Combo | `Punch.luau` |
| Defensive / promise flow | `Block.luau` |
| Mobility | `Dash.luau` |
| Multi-phase / repeated hits | `Barrage.luau` |
| Grab / throw | `Grab.luau` |
| Ground pound / kick | `Standless/Footrest.luau`, `Standless/CircularKick.luau` |
| Launch / uppercut | `Standless/Uppercut.luau` |
| Stand skills | `StarPlatinum/{GroundSlam,StarFinger,StarStrike,GrabSlam}.luau`, `StandBarrage.luau` |
| Counter / conditional cast | `Standless/Counter.luau`, `JonathanHamon/Charge.luau` |
| Perf/pragma examples | `Standless/{CircularKick,Counter,DualPistols,KnifeStab}.luau`, `Undyne/WaitALittleBit.luau` |
| VFX config example | `JonathanHamon/None.luau` (`VFXs.Charge`) |

31 skill modules exist; the table above is a starting point, not an exhaustive list.

## Verification

There is no automated test runner for skills.

```powershell
lune run tools/format.luau --fix --src
lune run tools/context.luau
lune run tools/impact.luau src/server/skills/<Skill>.luau
```

Then playtest in Studio: cast, interrupt mid-sequence, hold the bind, check cooldown/block interactions and that all `GetAsset` paths resolve for every skin of the spec.
