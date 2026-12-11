--!strict

return table.freeze({
	Radius = 800,
	CandidateInterval = 0,
	MaxHeight = 1,
	MaxDepth = 1,
	Duration = 4,
	DurationVariation = 0.5,
	PauseDuration = 0,
	EasingStyle = Enum.EasingStyle.Sine,
	EasingDirection = Enum.EasingDirection.InOut,
	RotationSpeed = math.rad(5), -- Radians per second.
	AxisNoiseStuds = 50,
	AxisTimeScale = 0.05,
})
