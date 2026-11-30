-- Placeholder skin for Vampier. Every entry points at a stub instance under
-- ReplicatedStorage.assets.Vampier.None (attribute Placeholder = true).
-- shortcut: stubs reuse ids of unrelated existing clips/parts until the real assets land; swap the Studio instances in place and keep these keys.

const Assets = game:GetService("ReplicatedStorage").assets
const Animations = Assets.Vampier.None.Animations
const Sounds = Assets.Vampier.None.Sounds
const Models = Assets.Vampier.None.Models
const VFXs = Assets.Vampier.None.VFXs
const Helpers = require(script.Parent.Parent.helpers)
const actionAnimation = Helpers.actionAnimation
const loopedAnimation = Helpers.loopedAnimation
const sound = Helpers.sound

const None = {
	Rarity = "Common",

	Animations = {
		BloodSuckDash = actionAnimation(Animations.BloodSuckDash),
		BloodSuckGrab = actionAnimation(Animations.BloodSuckGrab),
		BloodSuckVictim = actionAnimation(Animations.BloodSuckVictim),
		LaserEyes = actionAnimation(Animations.LaserEyes),
		Counter = actionAnimation(Animations.Counter),
		CounterHit = actionAnimation(Animations.CounterHit),
		EnemyCounter = actionAnimation(Animations.EnemyCounter),
		ZombieSummon = actionAnimation(Animations.ZombieSummon),
		ZombieLunge = actionAnimation(Animations.ZombieLunge),
		ZombieHold = loopedAnimation(Animations.ZombieHold),
		ZombieVictim = actionAnimation(Animations.ZombieVictim),
	},
	Sounds = {
		BloodSuck = sound(Sounds.BloodSuck),
		BloodDrain = sound(Sounds.BloodDrain),
		LaserEyes = sound(Sounds.LaserEyes),
		CounterStart = sound(Sounds.CounterStart),
		CounterHit = sound(Sounds.CounterHit),
		ZombieSpawn = sound(Sounds.ZombieSpawn),
		ZombieGrowl = sound(Sounds.ZombieGrowl),
		ZombieClaw = sound(Sounds.ZombieClaw),
	},
	VFXs = {
		-- No VFX keys yet; the beam is welded inside the caster's head via ForgeVFXHold.
	},
	Models = {
		Zombie = Models.Zombie,
		BloodTrail = Models.BloodTrail,
		BloodBurst = Models.BloodBurst,
		BloodDrain = Models.BloodDrain,
		LaserGlow = Models.LaserGlow,
		LaserBeam = Models.LaserBeam,
		LaserImpact = Models.LaserImpact,
		CounterAura = Models.CounterAura,
		CounterBurst = Models.CounterBurst,
		CounterFrost = Models.CounterFrost,
		ZombieSpawn = Models.ZombieSpawn,
		ZombieClaw = Models.ZombieClaw,
		ZombieHold = Models.ZombieHold,
		ZombieDissolve = Models.ZombieDissolve,
	},
}

return None
