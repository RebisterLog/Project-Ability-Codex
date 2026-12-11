--[[
██████╗██████╗  █████╗ ███╗   ██╗███████╗
██╔════╝██╔══██╗██╔══██╗████╗  ██║██╔════╝
██║     ██████╔╝███████║██╔██╗ ██║█████╗
██║     ██╔══██╗██╔══██║██║╚██╗██║██╔══╝
╚██████╗██║  ██║██║  ██║██║ ╚████║███████╗
╚═════╝╚═╝  ╚═╝╚═╝  ╚═╝╚═╝  ╚═══╝╚══════╝

███████╗██████╗  █████╗ ███╗   ███╗███████╗██╗    ██╗ ██████╗ ██████╗ ██╗  ██╗
██╔════╝██╔══██╗██╔══██╗████╗ ████║██╔════╝██║    ██║██╔═══██╗██╔══██╗██║ ██╔╝
█████╗  ██████╔╝███████║██╔████╔██║█████╗  ██║ █╗ ██║██║   ██║██████╔╝█████╔╝
██╔══╝  ██╔══██╗██╔══██║██║╚██╔╝██║██╔══╝  ██║███╗██║██║   ██║██╔══██╗██╔═██╗
██║     ██║  ██║██║  ██║██║ ╚═╝ ██║███████╗╚███╔███╔╝╚██████╔╝██║  ██║██║  ██╗
╚═╝     ╚═╝  ╚═╝╚═╝  ╚═╝╚═╝     ╚═╝╚══════╝ ╚══╝╚══╝  ╚═════╝ ╚═╝  ╚═╝╚═╝  ╚═╝
by RebisterLog
]]

--!native
--!optimize 2

--[[
	This module contains the packets used by the Crane Framework.
	You can use any network library you want, such as ByteNet for example.
	Just return the packets table, and use it in your middleware or services!
]]

const ByteNet = require(script.Parent.packages.ByteNet)

return ByteNet.defineNamespace("CranePackets", function()
	return {
		packets = {
			RequestProxy = ByteNet.definePacket({
				value = ByteNet.optional(ByteNet.array(ByteNet.unknown)),
			}),

			Patch = ByteNet.definePacket({
				value = ByteNet.array(ByteNet.array(ByteNet.struct({
					Name = ByteNet.string,
					Path = ByteNet.array(ByteNet.string),
					Args = ByteNet.array(ByteNet.unknown),
				}))),
			}),

			StartVFX = ByteNet.definePacket({
				value = ByteNet.struct({
					name = ByteNet.string,
					args = ByteNet.array(ByteNet.unknown),
				}),
			}),

			StopVFX = ByteNet.definePacket({
				value = ByteNet.struct({
					name = ByteNet.string,
					args = ByteNet.array(ByteNet.unknown),
				}),
			}),

			StartSkill = ByteNet.definePacket({
				value = ByteNet.struct({
					Id = ByteNet.string,
					AimPoint = ByteNet.optional(ByteNet.vec3),
				}),
			}),

			StopSkill = ByteNet.definePacket({
				value = ByteNet.string,
			}),

			-- Client -> server pose sample for melee lag compensation. Position
			-- and Time always travel; Velocity/LookYaw are diffed on the client
			-- to stay inside ByteNet's shared 512 B/s budget. Append only:
			-- packet and struct IDs are declaration order and must not shift.
			ClientState = ByteNet.definePacket({
				reliabilityType = "unreliable",
				value = ByteNet.struct({
					-- GetServerTimeNow() is epoch-scale here; float32 would
					-- quantise it to ~128 s and break latency maths.
					Time = ByteNet.float64,
					Position = ByteNet.vec3,
					Velocity = ByteNet.optional(ByteNet.vec3),
					LookYaw = ByteNet.optional(ByteNet.float32),
					IsGrounded = ByteNet.bool,
				}),
			}),

			RebindSkill = ByteNet.definePacket({
				value = ByteNet.struct({
					SpecName = ByteNet.string,
					SkillId = ByteNet.string,
					Bind = ByteNet.string,
				}),
			}),

			SetSpecSlot = ByteNet.definePacket({
				value = ByteNet.struct({
					Slot = ByteNet.string,
					SpecName = ByteNet.optional(ByteNet.string),
				}),
			}),

			SetSkin = ByteNet.definePacket({
				value = ByteNet.struct({
					SpecName = ByteNet.string,
					SkinName = ByteNet.optional(ByteNet.string),
				}),
			}),

			DeleteItem = ByteNet.definePacket({
				value = ByteNet.struct({
					Kind = ByteNet.string,
					Id = ByteNet.string,
				}),
			}),

			CloseDialogue = ByteNet.definePacket({
				value = ByteNet.struct({
					Session = ByteNet.float64,
				}),
			}),
		},

		queries = {
			StartDialogue = ByteNet.defineQuery({
				request = ByteNet.struct({
					DialogueId = ByteNet.string,
					Source = ByteNet.inst,
					Session = ByteNet.float64,
				}),
				response = ByteNet.struct({
					CanStart = ByteNet.bool,
					DialogueId = ByteNet.string,
				}),
			}),

			GetDialogueAnswers = ByteNet.defineQuery({
				request = ByteNet.struct({
					DialogueId = ByteNet.string,
					Path = ByteNet.array(ByteNet.uint16),
				}),
				response = ByteNet.struct({
					AllowedAnswers = ByteNet.array(ByteNet.uint8),
				}),
			}),

			SelectDialogueAnswer = ByteNet.defineQuery({
				request = ByteNet.struct({
					DialogueId = ByteNet.string,
					Path = ByteNet.array(ByteNet.uint16),
					AnswerIndex = ByteNet.uint8,
				}),
				response = ByteNet.struct({
					Success = ByteNet.bool,
				}),
			}),
		},
	}
end)
