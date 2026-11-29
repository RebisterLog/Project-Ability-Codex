--[=[ VampierLaserEyes

   Client effect for the Laser Eyes beam. Server calls it with
   { Character, Beam, CFrame, Length, UUID } once per sweep frame.

   shortcut: no visual is drawn until the real beam asset/logic lands; the
   stub only keeps VFXService:StartEffect from erroring on a missing onStart.
   Upgrade path: implement onStart/onStop in this module when Laser Eyes is written.
]=]

const module = {}

function module.Validate(_self, data)
	return data ~= nil
end

function module.onStart(_self, _data)
	-- Placeholder: no beam until Models/LaserBeam is replaced with the real asset.
end

function module.onStop(_self, _data)
	-- Placeholder: nothing to clean up yet.
end

return module
