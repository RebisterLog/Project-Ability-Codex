const Assets = game:GetService("ReplicatedStorage").assets
const Animations = Assets.Ghost.None.Animations
const Sounds = Assets.Ghost.None.Sounds
const Models = Assets.Ghost.None.Models
const Helpers = require(script.Parent.Parent.helpers)
const idleAnimation = Helpers.idleAnimation
const movementAnimation = Helpers.movementAnimation
const actionAnimation = Helpers.actionAnimation
const sound = Helpers.sound

const None = {
	Rarity = "Common",

	Animations = {
		Idle = idleAnimation(Animations.Movements.Idle),
		Walk = movementAnimation(Animations.Movements.Walk),
		Run = movementAnimation(Animations.Movements.Run),
		Punch1 = actionAnimation(Animations.Punches.Punch1),
		Punch2 = actionAnimation(Animations.Punches.Punch2),
		Punch3 = actionAnimation(Animations.Punches.Punch3),
		Barrage = actionAnimation(Animations.Barrage),
		Smoke = actionAnimation(Animations.Smoke),
	},
	Sounds = {
		Punch1 = sound(Sounds.Punch1),
		Punch2 = sound(Sounds.Punch2),
		Punch3 = sound(Sounds.Punch3),
		Barrage = sound(Sounds.Barrage, 0.25),
		Smoke = sound(Sounds.Smoke),
	},
	Models = {
		GhostDust = Models.GhostDust,
		GhostFlame = Models.GhostFlame,
	},
}

return None
