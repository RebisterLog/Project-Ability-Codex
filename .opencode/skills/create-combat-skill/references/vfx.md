# VFXService — exact signatures

Source: `src/server/services/VFXService.luau:20-68`, protocols in `src/shared/effects/*`.

```luau
VFXService:StartEffect(players: { Player | Model }, name: string, data: EffectData)
VFXService:StopEffect(players: { Player | Model }, name: string, data: EffectData)
VFXService:StartEffectExcept(players, name, data)  -- everyone NOT in players
VFXService:StopEffectExcept(players, name, data)
```

**Exactly three arguments.** `players` may contain `Player` objects or character `Model`s (a Model is converted with `Players:GetPlayerFromCharacter`). `data` is the protocol table declared by the effect module. Passing a `RootPart` or an animation as a fourth positional argument is a bug — that older idiom no longer exists.

## Animation — `src/shared/effects/Animation.luau`

```luau
-- start: `Animation` is the skin clip TABLE (with .Animation, .Priority, .Looped)
VFXService:StartEffect(Players:GetPlayers(), "Animation", {
	Character = self.Character.instance,     -- Model, required
	Animation = self:GetAsset("Animations/NAME"),
	Speed = seq.Speed,
	-- Type = "Play" | "AdjustSpeed" | "PauseAll" | "ResumeAll",
	-- AdjustSpeed = n, Characters = { Model },
})

-- stop: `Animation` is the raw Animation INSTANCE
VFXService:StopEffect(Players:GetPlayers(), "Animation", {
	Character = self.Character.instance,
	Animation = clip.Animation,
	FadeTime = 0.1,
	Overlay = false,
})
```

Note the asymmetry: start takes the clip table, stop takes `clip.Animation`.

## Sound — `src/shared/effects/Sound.luau`

```luau
VFXService:StartEffect(Players:GetPlayers(), "Sound", {
	Origin = self.Character.RootPart,               -- CFrame | Instance
	Sound = self:GetAsset("Sounds/NAME"),           -- Sound instance or clip table
	Volume = 1, MaxDistance = 100, MinDistance = 0,
})

VFXService:StopEffect(Players:GetPlayers(), "Sound", {
	Origin = self.Character.RootPart, Sound = clip, FadeOutSeconds = 0.1,
})
```

## EmitParticle — `src/shared/effects/EmitParticle.luau`

```luau
VFXService:StartEffect(Players:GetPlayers(), "EmitParticle", {
	UUID = self.ParticleUUID,                       -- number, keep it to stop later
	Particle = self:GetAsset("Models/ParticleName"),
	Origin = self.Character.RootPart,
	Offset = CFrame.new(), UseForge = false,
})
VFXService:StopEffect(Players:GetPlayers(), "EmitParticle", { UUID = self.ParticleUUID })
```

## Highlight — `src/shared/effects/Highlight.luau`

```luau
VFXService:StartEffect(Players:GetPlayers(), "Highlight", {
	Character = target.instance, -- or Adornee = Instance, or UUID = string
	FillColor = Color3.fromRGB(255, 0, 0),
	OutlineColor = Color3.fromRGB(255, 0, 0),
	FillTransparency = 0.5, OutlineTransparency = 0,
	Lifetime = 1, Tween = true,
})
VFXService:StopEffect(Players:GetPlayers(), "Highlight", { UUID = id })
```

## Other effect kinds

`Barrage`, `EquipShell`, `CameraShake`, `ForgeVFXHold`, `EmitFolder`, `Hitbox` and others exist under `src/shared/effects/`. Read the effect's module before using one — each declares its own protocol. When replicating to everyone except a set of players (e.g. hiding an effect from the caster), use `StartEffectExcept`/`StopEffectExcept`.

## Cleanup idiom

Register the stop call once at frame 0 so it runs on both natural end and interruption:

```luau
{ 0, function(seq)
	const clip = self:GetAsset("Animations/NAME")
	VFXService:StartEffect(Players:GetPlayers(), "Animation", {
		Character = self.Character.instance, Animation = clip, Speed = seq.Speed,
	})
	seq.Cleaner:Add(function()
		VFXService:StopEffect(Players:GetPlayers(), "Animation", {
			Character = self.Character.instance, Animation = clip.Animation,
		})
	end)
end },
```
