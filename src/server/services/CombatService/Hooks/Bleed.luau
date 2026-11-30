const Players = game:GetService("Players")
const ReplicatedStorage = game:GetService("ReplicatedStorage")
const ServerScriptService = game:GetService("ServerScriptService")
const Crane = require(ReplicatedStorage.shared.packages.Crane)
const Damage = require(ServerScriptService.server.services.CombatService.Hooks.Damage)
const types = require(ServerScriptService.server.types)

const VFXService = Crane:GetService("VFXService")

return {
	Name = "Bleed",
	Type = "Cast",
	Priority = 94,
	Function = function(Data: types.AttackData)
		const State = Data.State
		const Info = Data.Info

		if not State.Success then return true end
		if not Info.Bleed then return true end
		if Data.Victim.Humanoid.Health <= 0 then return true end

		const Bleed = Info.Bleed
		const Interval = Bleed.Interval or 0.5

		const bleeding = Data.Victim:AddParameter("Bleeding", {
			Damage = Bleed.Damage,
			Duration = Bleed.Duration,
			Interval = Interval,
			Slow = Bleed.Slow,
		})

		-- The ticks live in the parameter's cleaner instead of their own
		-- scheduled calls: an effect removed early (a cleanse, a dispel) takes
		-- the ticks down with it, so a stale timer can never keep hurting a
		-- target that stopped bleeding. The expiry timer stays outside the
		-- cleaner so that Clean() never cancels the thread it runs on.
		bleeding.Cleaner:Every(Interval, function()
			if not Data.Victim.instance.Parent then return end
			if Data.Victim.Humanoid.Health <= 0 then return end

			const damage = Bleed.Damage
				* Data.Attacker:GetParameter("DamageMultiplier")
				* Data.Victim:GetParameter("DamageReceivalMultiplier")

			-- Same gate as Hooks/Damage, and for the same reason: what god mode
			-- removes is the damage, not the tick. `Damage.Apply` owns the hold
			-- bookkeeping: a DamageHold queues the tick, a NoDeath accumulates debt.
			if not Data.Victim:GetParameter("GodMode") then
				const debtBefore = Data.Victim.Parameters.NoDeath.Debt or 0
				Damage.Apply(Data.Victim, damage)

				if (Data.Victim.Parameters.NoDeath.Debt or 0) > debtBefore then
					Data.Victim.Parameters.NoDeath.DebtFrom = Data
				end
			end

			-- Same shape as Hooks/Damage: a tick is damage like any other, so it
			-- shows an indicator and lets the target's allies react to it.
			if damage > 0 then
				VFXService:StartEffect(Players:GetPlayers(), "DamageIndicator", {
					Character = Data.Victim.instance,
					Amount = damage,
				})
			end

			Data.Victim.OnTakeDamage:Fire(Data.Attacker, Data)
		end)

		-- The delay must outlive the last interval tick: `Every` waits before the
		-- first tick, so destroying at exactly Duration cancels the final tick.
		task.delay((Bleed.Duration or 0) + Interval, bleeding.Destroy, bleeding)

		return true
	end,
}
