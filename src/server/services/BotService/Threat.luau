--!native
--!optimize 2

local ServerScriptService = game:GetService("ServerScriptService")
local Tags = require(script.Parent.Tags)
local types = require(ServerScriptService.server.types)

local MELEE_LEAD = 8
local PROJECTILE_LEAD = 30
local MEMORY = 0.35
local EPISODE_MEMORY = 0.6

type Track = {
	Distance: number,
}

export type Threat = {
	Character: types.Character,
	Tracks: { [string]: Track },
	LastHit: number,
	Hits: number,
	Memory: number,
}

local Threat = {}
Threat.__index = Threat

function Threat.new(character: types.Character, reaction: number): Threat
	return setmetatable({
		Character = character,
		Tracks = {},
		LastHit = -math.huge,
		Hits = 0,
		Memory = MEMORY * (0.5 + reaction),
	}, Threat)
end

function Threat:Clear()
	table.clear(self.Tracks)
	self.LastHit = -math.huge
	self.Hits = 0
end

function Threat:AverageSize(size: Vector3 | number): number
	if typeof(size) == "number" then return size end

	return (size.X + size.Y + size.Z) / 3
end

function Threat:Track(data: types.HitboxData, target: types.Character, now: number): boolean
	local skill = data.Skill
	if not skill then return false end

	local tags = skill.Data.SkillCharacters
	if not Tags.Has(tags, "Hit") then return false end

	local info = data.Info
	local offset = info.Offset or CFrame.identity
	local origin = info.Origin or (target.RootPart.CFrame * offset)

	local distance = (self.Character.RootPart.Position - origin.Position).Magnitude
	local lead = MELEE_LEAD
	if Tags.Has(tags, "Projectile") then lead = PROJECTILE_LEAD end
	local threshold = self:AverageSize(info.Size) + lead

	local id = skill.Data.Id

	-- Every in-range cast is a hit to defend: requiring a smaller distance than
	-- the previous cast loses the rest of a combo once knockback pushes the bot
	-- back. Tracks stay for the sensor's last-known distance.
	local threat = distance <= threshold
	self.Tracks[id] = { Distance = distance }

	if threat then
		-- A combo is one episode: consecutive hits inside the window share a
		-- guard budget instead of reopening the block on every cast.
		self.Hits = if (now - self.LastHit) <= EPISODE_MEMORY then self.Hits + 1 else 1
		self.LastHit = now
	end

	return threat
end

function Threat:IsRecent(now: number): boolean
	return (now - self.LastHit) <= self.Memory
end

function Threat:IsEpisode(now: number): boolean
	return (now - self.LastHit) <= EPISODE_MEMORY
end

return Threat
