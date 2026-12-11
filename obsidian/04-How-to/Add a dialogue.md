# Add a dialogue

Dialogues use shared reply trees, client-owned navigation and authoritative server answer handlers. The persistent Fusion overlay is already mounted; adding content does not need another UI page.

## Config and registration

Create `src/shared/configs/Dialogues/<Id>.luau`. `Dialogues/init.luau` automatically requires its direct ModuleScript children, keyed by module name; `<Id>` is the requested dialogue ID. Configs are visible to clients, so keep rewards and eligibility checks on the server.

The existing `RFDArtifact.luau` has three plain replies followed by a choice:

```luau
return {
	Class = "RFDArtifact",
	Replies = {
		{ Text = "You found an artifact humming with an unfamiliar voice." },
		{ Text = "The voice offers a trial in exchange for its power." },
		{ Text = "It asks whether you are willing to accept the risk." },
		{
			Text = "Will you accept the artifact's trial?",
			Answers = {
				{
					Text = "Accept the trial",
					Handler = "Accept",
					Params = { QuestId = "Test" },
					Replies = {
						{ Text = "The artifact recognizes your resolve." },
						{ Text = "A new trial has begun." },
					},
				},
				{
					Text = "Refuse the trial",
					Replies = { { Text = "The artifact falls silent." } },
				},
			},
		},
	},
}
```

Use ordered `Replies` and `Answers` arrays. A reply has `Text` and optional `Answers`; an answer has `Text`, optional `Handler`, `Params` and nested `Replies`. Put branches under answers; there are no named nodes or `Next`. `RFDArtifactRepeat.luau` also uses `Class = "RFDArtifact"`, sharing the same server handlers.

## Paths and navigation

`src/shared/dialogue/Tree.luau` resolves numeric paths. Odd positions index `Replies`; even positions index `Answers`.

| Path or action | Meaning |
|---|---|
| `{4}` | Fourth root reply |
| `{4,1,1}` | First reply under answer 1 of root reply 4 |
| `{4,1,2}` | Second reply in that same branch |
| `Tree.EnterAnswer(path, i)` | Appends `i, 1` |
| Continue | Advances to the next sibling reply; no sibling closes the entire dialogue |
| Skip | Finds the next choice among following siblings in the current branch; none closes the dialogue |

Branches never return to their parent. Invalid reply paths or answer indices resolve to nil and are denied by server queries. Client `Answers` contains original config indices: `{2}` means render/select `currentReply.Answers[2]`, even when it is the only visible button.

## Text markup

Reply text is parsed by `src/shared/dialogue/Markup.luau`; this is a specific tag subset, not arbitrary RichText.

| Syntax | Effect |
|---|---|
| `<b>text</b>` | Bold |
| `<i>text</i>` | Italic |
| `<font color="#RRGGBB">text</font>` | Hex RGB color; double quotes required |
| `<br/>` | New row; repeated breaks preserve blank rows |
| `<speed=0.04>text</speed>` | Seconds per grapheme inside this span |
| `<pause=0.35/>` | Adds reveal time without creating a label |
| `&lt;`, `&gt;`, `&amp;` | Literal `<`, `>` and `&` |

Nest and close paired tags in order. Speed/pause use nonnegative decimal values, such as `0.04` and `0.35`. The view defaults to 0.04 seconds per grapheme, with a 0.06-second fade, one logical TextSize 42 and a scaled panel. Roblox uses native `utf8.graphemes`; Lune's fallback splits codepoints and cannot prove complex ZWJ/combining behavior. Keep a whole grapheme within one markup span.

`Markup.Validate(config, dialogueId)` checks reply and answer text recursively. Unknown or malformed tags return `false, message` with full context, for example `Dialogue RFDArtifact reply 4.1.1: unclosed tag <b>`. The server warns and blocks that config during startup; `Markup.Parse` errors on invalid programmer content. Answer button labels currently display their text literally, so use plain text for answers.

## World prompt

1. Put a `BasePart`, `Model` or `Attachment` in `Workspace`. For a Model prompt, assign its `PrimaryPart`; parent an Attachment to a part.
2. Set string attributes `Dialogue = "RFDArtifact"` (or your config ID) and `DisplayName = "Artifact"` on that exact source instance.
3. Add a child `ObjectValue` named `Character`; set `Character.Value` to the portrait `Model` available to the client. This reference is required even if the source itself is a Model.
4. Add the `Dialogue` tag to the source. `src/client/components/Dialogue.luau` creates a `ProximityPrompt` with `ActionText = "Talk"`, name from `DisplayName`, and `MaxActivationDistance = 10`.

Triggered reads the attributes and `ObjectValue.Character` and calls `DialogueService:Open(id, source, model, displayName)`; it never infers the portrait from the prompt parent. Missing/wrong attributes or Character reference prevent Open. Removing the tag/component destroys its prompt and connections.

At Start, the server requires the source to remain under `Workspace`, tagged `Dialogue`, with the matching requested-ID attribute, and within 16 studs of the player's `HumanoidRootPart`. Positions use `BasePart.Position`, `Model:GetPivot().Position` or `Attachment.WorldPosition`. A tagged source in `ReplicatedStorage` is rejected. Later answer queries do not repeat the source/range check; handlers must enforce any continuing proximity requirement themselves.

## Server classes and handlers

`src/server/services/DialogueService.luau` automatically loads direct ModuleScript children of `src/server/dialogues/` by module name. A config's `Class` selects that registry entry; a missing class falls back to `src/server/dialogue-classes/Dialogue.luau`. Add a class only when content needs custom behavior, following `src/server/dialogues/RFDArtifact.luau` and `Dialogue:Extend({ Answers = handlers })`. This static class inheritance is the approved metatable exception; player state belongs in `DialogueModule`.

The class API is `Start(player, requestedDialogueId, source, playerComponent) -> (boolean, resolvedId)`. RFDArtifact returns `RFDArtifactRepeat` when `Proxy().Quests.Test` exists; both IDs must have valid configs. Otherwise it keeps the requested ID.

Each `Answers[handlerName]` entry may define `Condition(player, params, context)` and `Action(player, params, context)`. `params` is the config answer's `Params`; context is `{ PlayerComponent, DialogueId, Path, AnswerIndex, Source }`. No `Handler` means allowed with no action; an unknown named handler is denied. An explicit `false` from Condition denies the answer, and Action returning `false` prevents entering the branch. Return booleans deliberately. Condition runs during filtering and again immediately before Action, even if filtering was skipped. Ordinary handlers are not wrapped in `pcall`.

The sample Accept validates `QuestId`, checks the authoritative Proxy for absence, then calls `QuestService:GiveQuest(player, questId)`; see [[Add a quest]]. Every handler must own its eligibility, costs and idempotency: an active client can submit any valid path/index repeatedly or out of order. The stateless server cannot enforce reading order. `AnswerInProgress` blocks overlapping selection for that player, but does not make a reward handler repeat-safe.

`src/server/player-modules/DialogueModule.luau` stores `ActiveDialogueId`, `Source`, `AnswerInProgress`, the latest `SessionToken` and `SessionCancelled`. A newer Start claims its token before class resolution and checks it again before activation; stale/duplicate/cancelled Starts are denied. Player cleanup cancels pending resolution and clears active state. It stores no navigation path. The project's startup contract starts client gameplay after server readiness and receipt of the player's Proxy; dialogue requests rely on that contract, without a separate pre-Proxy flow.

## Network and persistent UI

The existing Crane declarations in `src/shared/packages/Crane/Packets.luau` provide `StartDialogue`, `GetDialogueAnswers` and `SelectDialogueAnswer` queries plus the last packet, `CloseDialogue`. Use `Crane:GetQuery` / `Crane:GetPacket`; content needs no declaration edits. Expected denials still return `{ CanStart = false, DialogueId = "" }`, `{ AllowedAnswers = {} }` or `{ Success = false }`.

The client `DialogueService` owns `Open`, `Continue`, `Skip`, `SelectAnswer(originalIndex)`, `Close`, `GetState` and `Changed`. Pending queries set Busy; session token, dialogue ID and path checks discard late results after Close or navigation. Queries have no dialogue-level timeout. Close hides the overlay while retaining drawable fields for its exit fade.

Start sends `{ DialogueId, Source, Session }`; Close sends `{ Session }`, independent of requested/resolved IDs. `Session` reuses the client's increasing token as a float64-encoded positive integer through `9007199254740991`; invalid values are rejected before changing server state. A Close older than the latest token is ignored; a current/newer Close cancels that token even before Start arrives or while class resolution yields. Thus an old Close cannot clear a fresh same-ID session, and redirecting Start does not lose cancellation. State is bounded to two scalars per player. Tokens persist through respawns; a reconnect creates a new client singleton and player module starting from zero. This narrowly amends the original Start/Close schemas and three-field state after both lifecycle defects were reproduced; answer query schemas stay unchanged.

`src/client/ui/main.luau` already mounts `DialogueComponent` once inside the persistent `Root` ScreenGui (`ResetOnSpawn = false`). The component copies service snapshots to a Fusion Value; it adds no Router page or dialogue Proxy schema. `DialogueView/{init,Text,Portrait}.luau` handles transitions, indexed answer/grapheme rendering, Heartbeat reveal cleanup and a static model clone in a WorldModel. Portrait replacement/close destroys the old clone. Preview `src/client/ui/stories/Dialogue.story.luau` in UI Labs for Unicode, styles, branches and controls.

## Verification

Run the five focused scripts and parse every dialogue-touched Luau file with `luau-compile --only-parse`; then build with `rojo build -o PAC.rbxlx`. Use `lune run tools/context.luau`, `lune run tools/impact.luau src/shared/dialogue/Tree.luau` and a line-ending-aware format check (`lune run tools/format.luau --src`). Apply fixes only to owned files when the shared working tree has unrelated changes; see [[Formatting and inspection]].

```sh
lune run tools/tests/dialogueTree.luau
lune run tools/tests/dialogueMarkup.luau
lune run tools/tests/dialogueSource.luau
lune run tools/tests/dialogueClient.luau
lune run tools/tests/dialogueSessions.luau
```

In Studio, verify actual persistent UI/network navigation, invalid path/index denial, repeated/out-of-order handler calls, filtered `{2}` selecting answer 2, a late response after Close, branch AnimationId restart, native complex Unicode graphemes/wrapping and portrait/prompt cleanup. Restore handlers and quest data after fixtures, remove injections and return to Edit without saving or publishing. A successful build/parse is not a full Roblox typecheck.

Integrated verification on 2026-12-11 passed the four scripts (26 tests), parse/build and the focused real-client UI/network/Unicode/cleanup checks. The same-ID reopen defect above reproduced in 3/3 traced attempts and remains open for final review. Full-source formatting also has seven unrelated baseline files with drift; a full Roblox typecheck was not available. This records a verified limitation, not an all-green release gate.

Related: [[Add a quest]], [[Runtime boundaries]], [[Data schemas and Proxy]], [[Create a UI element]], [[Implemented systems]].
