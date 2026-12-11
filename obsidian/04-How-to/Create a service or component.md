# Create a service or component

## Service

```luau
local Service = Crane:CreateService({ Name = "MyService" })

function Service:onInit() end
function Service:onStart() end

return Service
```

- Place server services in `src/server/services/<Name>.luau` or `src/server/services/<Name>/init.luau`; client services in `src/client/services/`.
- Obtain dependencies with `Crane:GetService("Name")`; do not assume constructor injection.
- Register packets with `Crane:GetPacket("Name")` and signals with `Signal()`.
- Track timers, connections and instances with `Crane.Janitor` / `Crane.Buttler`.
- Ordering: `onInit` of all services runs before `onStart`; a service needed by another's `onStart` must be ready in time.

## Component

```luau
local Component = Crane:CreateComponent({ Name = "MyComponent" })
-- self.instance is the bound Instance
```

- Place components in `src/server/components/` or `src/client/components/`.
- Components are instance-bound; obtain one with `Crane:GetComponent`.
- After respawns, do not assume exactly one component per model. See [[Gotchas]].

## Templates

Starter templates exist under `tools/templates/` (`Service`, `Component`, `Spec`, `Hook`). Replace every `{{...}}` placeholder and then follow the relevant how-to. See [[Templates and generators]].

## Verification

- Lifecycle callbacks fire in the expected order.
- All resources are cleaned up when the component/service is removed.
- `lune run tools/format.luau --fix --src`.

Related: [[Services and dependencies]], [[Player modules]], [[Player and character lifecycle]].

## Windy decorative foliage

In Studio, apply the `Windy` tag to each independent, anchored decorative `BasePart` that should sway. Tag foliage only, not the whole tree or its wood; trunks and branches remain unchanged. Foliage must have no rigid joints to the trunk. Noncolliding decoration (`CanCollide = false`) is recommended.

Windy generates its own horizontal wind independently for every component. No `Workspace.GlobalWind` setup is needed: zero, unchanged or changing GlobalWind has no effect, and neither module reads it. Even foliage at the same position receives independently sampled targets, noise coordinates and phases.

Tune motion in `src/shared/configs/Wind.luau`; the config is authoritative for current tuning. The preserved values at this change are `MaxAngle = math.rad(25)`, `MaxDisplacement = 0.9` studs at the geometric base, `FullWindSpeed = 90` studs/s, `FadeStart = 110` and `Radius = 600` studs. Separate `MinSpeed = 15` and `MaxSpeed = 60` studs/s bound autonomous speed targets; strength still scales against `FullWindSpeed`. `TargetInterval = 120` seconds and `TransitionDuration = 5` seconds control target renewal and blending. `GustFrequency = 0.25` noise units/s with `FrequencyVariation = 0.4` gives frequency targets between 0.15 and 0.35; `DirectionVariation = math.rad(45)` scales continuous direction noise. `GustVariation` and `PositionVariation` scale two independent gust channels; the historical `PositionScale` field scales sampled noise-coordinate spread, with no world-position projection.

Each new State samples its initial wind immediately and first renews direction, speed and frequency targets at exactly **120 real elapsed seconds after State creation**, then every 120 seconds. Each change blends over **5 seconds**, with shortest-angle direction interpolation. Fixed per-component noise coordinates keep the chaotic sway continuous, and frequency is integrated into a continuous phase rather than multiplying elapsed time by a changing frequency. There is no frame randomness.

The target schedule advances while culled or outside Workspace. On return, the component calculates its current interval, adjacent targets and phase directly, without replaying missed intervals or creating timers. Initial activation and every reactivation start from rest with a 5-second ramp. Motion fades between the configured camera distances; culling or a missing camera restores rest immediately. Workspace exit restores rest; reentry captures the newly placed rest pose and ramps again. Cleanup restores each surviving safe part's rest pose.

Each `Windy` component owns its entire State: rest transform, geometric base, safety checks, seed, fixed noise coordinates, targets, phase, creation time, activation ramp, sway and restoration. `WindService` discovers these components through `Crane:GetAllComponents("Windy")` every 0.25 seconds and supplies elapsed time relative to service start plus camera culling through one shared `Heartbeat`, with no additional `Actor` instances. A replacement owner receives the whole State, including a transition in progress; the shared updater resolves a retired cached owner to its replacement on the next frame. Components and the service initialize `Cleaner = Crane.Buttler.new()` in `onStart`.

`Windy` inherits Crane's native `Instantiate`. Its `onStart` initializes `Cleaner = Crane.Buttler.new()` and `Destroyed` before acquiring resources, transfers animation state from a previous live owner before cleaning it up, and tracks a narrow tag-removal handler in `Cleaner`. Crane tracks tag additions only, so that handler calls `Crane:RemoveComponent` for the current owner or cleans up a stale owner directly. `Destroy` only restores the pose, clears `State`, and destroys `Cleaner`, guarded against repeated calls. It never fires or destroys Crane's `Destroying` signal.

Explicit removal, service shutdown, and startup after service shutdown use `Crane:RemoveComponent` for the current owner; cleaning up a replaced owner must not remove its replacement. Native Crane retains its private instance-destruction listener after early removal and can retain stateless old registry entries after client component-ID loss. Each constructed owner's `Destroying` can therefore fire once on eventual instance destruction, including retired owners. An old callback under a reused ID can also clear the replacement's registry entry. Full native listener and registry retirement requires a framework fix; component cleanup prevents retired owners from animating. `WindService` does not subscribe to tags or keep a separate instance registry.

Manual checks in Studio Play:

- Confirm that only tagged foliage moves and wood stays fixed.
- Leave `Workspace.GlobalWind` at zero, then change it; motion must continue independently and unaffected. Compare adjacent foliage, including overlapping positions, for distinct motion. Observe through 120–125 and 240–245 seconds after tagging; check smooth target changes, continuous gusts and configured movement bounds.
- Move the camera across the configured radius and check the distance fade and rest restoration. Wait outside for more than 120 seconds, then return; the current target schedule must resume from rest over 5 seconds. Repeat with a missing/replaced camera.
- Remove and reapply `Windy` while foliage is moving; check that removal restores the rest pose and readding resumes motion without duplicate updates.
- With streaming enabled, travel until foliage streams out and back in; check that it resumes correctly without stale motion or duplicate updates.

## Levitating decoration

In Studio, apply the `Levitating` tag to a `Model` or `BasePart`. The client component and `LevitationService` are discovered automatically; no manual module registration is needed. Anchored decoration is recommended; avoid external physics or scripts competing to move the same target.

Tune shared defaults in `src/shared/configs/Levitating.luau`, a frozen flat table consumed by the component and service. The config is authoritative; the table records current tuning. Earlier radius, refresh, duration variation, easing and rotation defaults in the implementation plan are historical.

| Field | Default and units |
| --- | --- |
| `Radius` | `800` studs from the camera |
| `CandidateInterval` | `0` seconds between component refreshes (every frame) |
| `MaxHeight` | `1` stud above the original pose |
| `MaxDepth` | `1` stud below the original pose |
| `Duration` | `4` nominal seconds per vertical leg, before variation |
| `DurationVariation` | `0.5` fraction: ±50% of the base duration; `0` disables variation |
| `PauseDuration` | `0` seconds held at each endpoint; not randomized |
| `EasingStyle` | `Enum.EasingStyle.Sine` |
| `EasingDirection` | `Enum.EasingDirection.InOut` |
| `RotationSpeed` | `math.rad(5)` radians/second (5°/s) |
| `AxisNoiseStuds` | `50` studs per noise unit |
| `AxisTimeScale` | `0.05` noise units per active second |

Optional attributes on the tagged instance override `MaxHeight`, `MaxDepth`, `EasingStyle`, `Duration` and `PauseDuration`; missing or invalid values use the corresponding config default:

- `LevitatingMaxHeight`: number, default `1` stud; positive upward magnitude along world Y relative to the original pose.
- `LevitatingMaxDepth`: number, default `1` stud; positive downward magnitude along world Y relative to the original pose.
- `LevitatingEasingStyle`: string naming an `Enum.EasingStyle`, falling back to `Config.EasingStyle`; direction uses `Config.EasingDirection` (`InOut` by default).
- `LevitatingDuration`: positive finite base duration in seconds per vertical leg, nominally `4`; missing, zero, negative, non-finite, or malformed values fall back to the configured `Duration`.
- `LevitatingPauseDuration`: finite number of seconds `>= 0` held at each endpoint; missing, negative, non-finite, or malformed values fall back to `Config.PauseDuration`. Zero explicitly disables holds.

Set attributes before activation; they are captured on activation or Workspace reentry. Remove and reapply `Levitating` to refresh a running target's configuration.

Each new component `State` samples its own uniform multiplier between `1 - Config.DurationVariation` and `1 + Config.DurationVariation` once. The actual leg duration is the validated base duration multiplied by that value: base `4` with variation `0.5` gives `2–6` seconds per leg. The multiplier stays fixed across cycles, camera pause/resume, Workspace reentry and `State` handoff to a replacement owner; removing and reapplying the tag creates a new state and samples again. Variation `0` uses the base duration exactly. Endpoint pauses are not multiplied by this variation.

Let `D` be the actual leg duration and `P` the validated endpoint pause. The first ascent moves from authored offset `0` to the upper bound over `D`, with no initial hold or offset jump. It then holds at the upper bound for `P`, descends over `D`, holds at the lower bound for `P`, and repeats upward. A repeated up/down cycle lasts `2 * (D + P)` seconds; large frame deltas resolve the current phase directly. With `P = 0`, default `Sine/InOut` has no finite hold: zero velocity at each reversal is instantaneous.

Configured and per-instance easing overrides remain supported, with eased alpha clamped to `[0, 1]` to enforce vertical bounds. Explicit `Back`, `Elastic` or `Bounce` can introduce nonmonotonic motion or apparent pauses; overshoot clamping can create dwell even with `P = 0`. Select `Sine` for monotonic travel.

Continuous rotation runs at the configured speed even during endpoint holds, around a smoothly, chaotically changing axis centered on the geometry, including when the pivot is offset. Animation runs only while `Workspace.CurrentCamera` is within the configured radius; outside the radius or without a camera, the whole active clock freezes, including travel, endpoint holds and rotation, then resumes without a jump. Removing the tag restores the original pivot.

Each `Levitating` component owns attribute validation, original pivot, geometric center, active time, rotation, motion and restoration. `LevitationService` discovers components through `Crane:GetAllComponents("Levitating")` at the configured `CandidateInterval` and owns camera culling and one `Heartbeat`. Rotation axes sample coherent position-based `math.noise` using `AxisNoiseStuds` and `AxisTimeScale`; distinct coordinate planes separate yaw and pitch. Camera culling freezes animation; Workspace exit restores the original pivot and reentry captures the newly placed pose and attributes.

`Levitating` inherits Crane's native `Instantiate`. Its `onStart` initializes `Cleaner = Crane.Buttler.new()` and `Destroyed` before acquiring resources, transfers any previous live owner's `State` before cleaning it up, and tracks a tag-removal handler in `Cleaner`. That handler uses the public `Crane:RemoveComponent` for the current owner or cleans up the stale owner directly. `Destroy` only restores the pose, clears `State`, and destroys `Cleaner`, guarded against repeated calls. The component never manually fires or destroys `Destroying`; the native instance-destruction callback controls that signal.

Explicit removal, service shutdown, and startup after service shutdown use `Crane:RemoveComponent` for the current owner. Service shutdown calls `Destroy` directly on stale owners. Replaced owners receive feature cleanup only, preserving the new owner's registry entry. `Cleaner` releases the component-owned tag listener. The native `Instantiate` listener remains after early removal, and client component-ID loss can leave destroyed, stateless registry entries. Retired owners can still receive their native `Destroying` signal on instance destruction; an old callback under a reused ID can clear the replacement's registry entry. Full native listener and registry retirement requires a framework fix. `LevitationService` owns shared updates and camera culling, with no tag subscriptions or separate instance registry.

Manual checks in Studio Play:

- Try default/custom and invalid attributes on both target types with rotated, offset pivots; check world-Y bounds, initial ascent without a hold, actual leg durations, and repeat cycles. Check no finite hold with default `Sine/InOut` and `PauseDuration = 0`, positive pauses at both endpoints, and continuous centered rotation during holds. With `DurationVariation = 0`, check exact base-duration timing.
- Move the current camera across the configured radius, wait, then return; check that motion freezes and resumes without a jump or a new duration multiplier.
- Change `LevitatingDuration` and `LevitatingPauseDuration`, then remove and reapply the tag during motion; check the new durations, sampled travel multiplier, original-pose restoration, and no duplicate updates.
- With streaming enabled, stream both target types out and back in; check restoration on exit, one animation after reentry, and the same duration multiplier when the existing `State` survives.
