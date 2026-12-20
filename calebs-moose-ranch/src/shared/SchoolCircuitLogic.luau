--!strict

local Types = require(script.Parent.Types)

type SchoolMarkerInfo = Types.SchoolMarkerInfo
type CircuitDifficultyInfo = Types.CircuitDifficultyInfo
type CircuitSession = Types.CircuitSession

-- 8 classic trail school letter markers arranged clockwise around the 90x70 woodland arena.
local Markers: { SchoolMarkerInfo } = {
	{ Letter = "A", Name = "South Gate", Offset = { 0, 0, 29 }, Color = { 223, 110, 90 } },
	{ Letter = "K", Name = "South-West", Offset = { -35, 0, 23 }, Color = { 242, 191, 68 } },
	{ Letter = "E", Name = "West Rail", Offset = { -36, 0, 0 }, Color = { 63, 138, 91 } },
	{ Letter = "H", Name = "North-West", Offset = { -35, 0, -23 }, Color = { 92, 179, 217 } },
	{ Letter = "C", Name = "North Gate", Offset = { 0, 0, -29 }, Color = { 142, 122, 214 } },
	{ Letter = "M", Name = "North-East", Offset = { 35, 0, -23 }, Color = { 238, 152, 86 } },
	{ Letter = "B", Name = "East Rail", Offset = { 36, 0, 0 }, Color = { 94, 203, 176 } },
	{ Letter = "F", Name = "South-East", Offset = { 35, 0, 23 }, Color = { 216, 128, 154 } },
}

local MarkersByLetter: { [string]: SchoolMarkerInfo } = {}
for _, marker in Markers do
	MarkersByLetter[marker.Letter] = marker
end

local Difficulties: { CircuitDifficultyInfo } = {
	{
		Id = "calf_trail",
		Name = "Calf Club Trail",
		Description = "4 markers around the woodland ring—great for warming up!",
		Length = 4,
		BaseCoins = 50,
		PerfectBonusCoins = 25,
		BondReward = 18,
		MaxMistakes = 3,
	},
	{
		Id = "ranger_test",
		Name = "Ranger Trail Test",
		Description = "6 markers mixing pine rails and cross-arena diagonals.",
		Length = 6,
		BaseCoins = 95,
		PerfectBonusCoins = 35,
		BondReward = 30,
		MaxMistakes = 3,
	},
	{
		Id = "king_circuit",
		Name = "King Moose Circuit",
		Description = "8-marker memory circuit for true northern trail masters!",
		Length = 8,
		BaseCoins = 160,
		PerfectBonusCoins = 50,
		BondReward = 48,
		MaxMistakes = 3,
	},
}

local DifficultiesById: { [string]: CircuitDifficultyInfo } = {}
for _, diff in Difficulties do
	DifficultiesById[diff.Id] = diff
end

local SOUTH_ENTRY_LETTERS = { "A", "K", "F" }

local SchoolCircuitLogic = {
	Markers = Markers,
	MarkersByLetter = MarkersByLetter,
	Difficulties = Difficulties,
	DifficultiesById = DifficultiesById,
}

export type MarkerEvalResult = {
	Result: "correct" | "completed" | "wrong" | "failed" | "ignored",
	ExpectedLetter: string?,
	StepIndex: number,
	Mistakes: number,
	CoinsReward: number,
	PerfectBonus: number,
	BondReward: number,
}

export type CircuitSnapshot = {
	RoundId: number,
	DifficultyId: string,
	Phase: Types.CircuitPhase,
	Sequence: { string }?,
	TotalSteps: number,
	CompletedSteps: number,
	CompletedLetters: { string },
	Mistakes: number,
	MaxMistakes: number,
	UsedHint: boolean,
}

function SchoolCircuitLogic.GenerateSequence(
	length: number,
	rngFn: ((minVal: number, maxVal: number) -> number)?
): { string }
	local pick = rngFn or math.random
	local clampedLen = math.clamp(math.floor(length), 2, 12)
	local sequence: { string } = {}

	local firstIdx = math.clamp(pick(1, #SOUTH_ENTRY_LETTERS), 1, #SOUTH_ENTRY_LETTERS)
	table.insert(sequence, SOUTH_ENTRY_LETTERS[firstIdx])

	for i = 2, clampedLen do
		local prev = sequence[i - 1]
		local prev2 = if i > 2 then sequence[i - 2] else nil

		local preferred: { string } = {}
		local fallback: { string } = {}
		for _, marker in Markers do
			if marker.Letter ~= prev then
				table.insert(fallback, marker.Letter)
				if marker.Letter ~= prev2 then
					table.insert(preferred, marker.Letter)
				end
			end
		end

		local pool = if #preferred > 0 then preferred else fallback
		local nextIdx = math.clamp(pick(1, #pool), 1, #pool)
		table.insert(sequence, pool[nextIdx])
	end

	return sequence
end

function SchoolCircuitLogic.CreateSession(
	roundId: number,
	difficultyId: string,
	sequence: { string },
	nowTime: number?
): CircuitSession?
	local diff = DifficultiesById[difficultyId]
	if not diff or #sequence == 0 then
		return nil
	end
	for _, letter in sequence do
		if not MarkersByLetter[letter] then
			return nil
		end
	end

	return {
		RoundId = roundId,
		DifficultyId = difficultyId,
		Sequence = table.clone(sequence),
		Phase = "Teaching",
		CurrentIndex = 1,
		Mistakes = 0,
		MaxMistakes = diff.MaxMistakes,
		UsedHint = false,
		LastCompletedLetter = nil,
		StartedAt = if nowTime ~= nil then nowTime else os.time(),
	}
end

function SchoolCircuitLogic.BeginRepeat(session: CircuitSession): boolean
	if session.Phase ~= "Teaching" then
		return false
	end
	session.Phase = "Repeating"
	return true
end

function SchoolCircuitLogic.RequestReplayDemo(session: CircuitSession): (boolean, string?)
	if session.Phase ~= "Repeating" then
		return false, "You can only ask for a demo replay during your ride."
	end
	if session.UsedHint then
		return false, "You already used your ranger peek this round!"
	end
	session.UsedHint = true
	session.Phase = "Teaching"
	return true, nil
end

function SchoolCircuitLogic.EvaluateMarkerStep(
	session: CircuitSession,
	letter: string
): MarkerEvalResult
	local expected = session.Sequence[session.CurrentIndex]
	if session.Phase ~= "Repeating" or not MarkersByLetter[letter] then
		return {
			Result = "ignored",
			ExpectedLetter = expected,
			StepIndex = session.CurrentIndex,
			Mistakes = session.Mistakes,
			CoinsReward = 0,
			PerfectBonus = 0,
			BondReward = 0,
		}
	end

	-- Ignore lingering on the ring the rider just completed
	if letter ~= expected and letter == session.LastCompletedLetter then
		return {
			Result = "ignored",
			ExpectedLetter = expected,
			StepIndex = session.CurrentIndex,
			Mistakes = session.Mistakes,
			CoinsReward = 0,
			PerfectBonus = 0,
			BondReward = 0,
		}
	end

	if letter == expected then
		session.LastCompletedLetter = letter
		session.CurrentIndex += 1
		if session.CurrentIndex > #session.Sequence then
			session.Phase = "Completed"
			local diff = DifficultiesById[session.DifficultyId]
			local baseCoins = if diff then diff.BaseCoins else 0
			local bonusCoins = if diff
					and session.Mistakes == 0
					and not session.UsedHint
				then diff.PerfectBonusCoins
				else 0
			local bondReward = if diff then diff.BondReward else 0
			return {
				Result = "completed",
				ExpectedLetter = expected,
				StepIndex = #session.Sequence,
				Mistakes = session.Mistakes,
				CoinsReward = baseCoins + bonusCoins,
				PerfectBonus = bonusCoins,
				BondReward = bondReward,
			}
		end

		return {
			Result = "correct",
			ExpectedLetter = expected,
			StepIndex = session.CurrentIndex - 1,
			Mistakes = session.Mistakes,
			CoinsReward = 0,
			PerfectBonus = 0,
			BondReward = 0,
		}
	end

	session.Mistakes += 1
	if session.Mistakes >= session.MaxMistakes then
		session.Phase = "Failed"
		return {
			Result = "failed",
			ExpectedLetter = expected,
			StepIndex = session.CurrentIndex,
			Mistakes = session.Mistakes,
			CoinsReward = 0,
			PerfectBonus = 0,
			BondReward = 0,
		}
	end

	return {
		Result = "wrong",
		ExpectedLetter = expected,
		StepIndex = session.CurrentIndex,
		Mistakes = session.Mistakes,
		CoinsReward = 0,
		PerfectBonus = 0,
		BondReward = 0,
	}
end

function SchoolCircuitLogic.BuildClientSnapshot(session: CircuitSession): CircuitSnapshot
	local completedLetters: { string } = {}
	for i = 1, session.CurrentIndex - 1 do
		local letter = session.Sequence[i]
		if letter then
			table.insert(completedLetters, letter)
		end
	end

	-- Only include the full upcoming sequence while Teaching so Repeating stays a real memory test.
	local exposedSequence: { string }? = if session.Phase == "Teaching"
		then table.clone(session.Sequence)
		else nil

	return {
		RoundId = session.RoundId,
		DifficultyId = session.DifficultyId,
		Phase = session.Phase,
		Sequence = exposedSequence,
		TotalSteps = #session.Sequence,
		CompletedSteps = session.CurrentIndex - 1,
		CompletedLetters = completedLetters,
		Mistakes = session.Mistakes,
		MaxMistakes = session.MaxMistakes,
		UsedHint = session.UsedHint,
	}
end

return SchoolCircuitLogic
