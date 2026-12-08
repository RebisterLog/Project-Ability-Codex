# Sequencer patterns

Source: `src/server/services/CombatService/init.luau:204-210`, `src/shared/packages/Sequencer/*`.

## Creating a sequence

```luau
self.Sequence = self.Cleaner:Add(CombatService.CreateSequence(self.Character, {
	Frames = { ... },
	Validator = function() return self.Target and self.Target.Parent end,
}))
```

`CreateSequence` constructs a `Sequencer` and calls `AdjustSpeed(character:GetParameter("Timescale"))`, so any `data.Speed` is overridden by the character's Timescale (clamped 0..10).

`Play()`, `Await()`, `Stop()`, `IsPlaying()`, `IsPaused()`, `Pause()`, `Resume()` are available. `Stop()` cleans the `seq.Cleaner`. `Skill:Pause()/Resume()` wrap the sequence.

## Frame entries

Positional form `{startFrame, callback?, endFrame?}` plus optional named keys:

```luau
{ 0, function(seq) ... end }                                  -- fires once at frame 0
{ 30, function(seq, frame) ... end, 35 }                      -- fires on every crossed frame 30..35
{ 45, function(seq, frame) ... end, 190, Interval = 4, Offset = 3 }  -- fires 48, 52, ... 188
{ 205 }                                                       -- end marker, no callback
```

`Interval = N` fires every N frames (default 1); `Offset = M` shifts the first fire M frames past `start` (default 0). A ranged entry is **not** a loop — the playhead moves forward once. The old `{15, fn, 20}` "loopEndFrame" wording is legacy. `if frame % 4 ~= 0 then return end` is obsolete: use `Interval`/`Offset`.

Validation happens once at construction: frames must be a non-empty array, `start`/`end` integers, `end >= start`, callback a function, `Interval >= 1`, `Offset >= 0`. The callback receives `(seq, currentFrame)` where `currentFrame` is the exact frame crossed.

## Validator, not Validate

The Sequencer reads `data.Validator` (`Sequencer/init.luau:176,247-252,357`). `data.Validate` is ignored — `Grab.luau:105` and `Counter.luau:110` contain that dead pattern; do not copy it. Working examples: `YellowOverdrive.luau:90`, `GrabSlam.luau:78`.

## Cleanup

`seq.Cleaner` is a `Crane.Buttler`: `Add(object, method?, label?)`, `Set(label, object, method?)`, `Remove(labelOrObject)`, `Has`, `Clean`, `Destroy`. Add parameters, effects and one-shot cleanup here:

```luau
{ 0, function(seq)
	seq.Cleaner:Add(self.Character:AddParameter("MaxWalkSpeed", 3))
	seq.Cleaner:Set("DashWalkLock", self.Character:AddParameter("MinWalkSpeed", 25), "Destroy")
	seq.Cleaner:Add(function()
		VFXService:StopEffect(Players:GetPlayers(), "Animation", {
			Character = self.Character.instance, Animation = anim.Animation,
		})
	end)
end },
```

Use `self.Cleaner` for things that must survive the sequence (e.g. a mover created in `Activate` that does not await).

Do **not** repeat the same `StopEffect` in `seq.Cleaner` and in `Interrupt`: `Sequence:Stop()` already cleans `seq.Cleaner`, so duplicated teardown stops the same effect twice and can fight a newer cast's animation. Register teardown once at frame 0 and let `Interrupt` only stop the sequence.

## Hit frame recipe

```luau
{ 30, function()
	const targets = CombatService:Hitbox({
		Skill = self, Caster = self.Character, Info = self.Data.AttackInfo.Hitbox,
	})
	for _, target in targets do
		if table.find(self.AlreadyHit, target) then continue end
		CombatService:Attack({
			Attacker = self.Character, Victim = target, Info = self.Data.AttackInfo,
		}):andThen(function(data: types.AttackData)
			if data.State.Success then table.insert(self.AlreadyHit, target) end
		end)
	end
end, 35 },
```

Clear `self.AlreadyHit` at frame 0 if the skill can be cast twice. For hold-to-cast skills, release on `self.Deactivated:Once(...)` instead of assuming one activation.
