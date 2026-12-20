--!strict

export type RGB = { number }
export type Vec3 = { number }

export type CareActionType = "Feed" | "Brush" | "Water" | "Hooves" | "Pet"
export type MooseLocation = "stall" | "paddock"
export type BreedCategory = "Realistic" | "Magical"
export type CosmeticCategory = "Natural" | "Magical"
export type AntlerStyle = "buds" | "forked" | "palmate" | "royal_crown"
export type MoodType = "Thriving" | "Happy" | "Content" | "Needs Care"
export type TackItemType = "color" | "accessory"

export type TackData = {
	SaddleColorId: string,
	BlanketColorId: string,
	BridleColorId: string,
	AccessoryId: string,
}

export type MooseStats = {
	Hunger: number,
	Cleanliness: number,
	Thirst: number,
	Happiness: number,
	BondXP: number,
	BondLevel: number,
	HoofBuffUntil: number,
}

export type MooseData = {
	Id: string,
	Name: string,
	BreedId: string,
	CoatId: string,
	MarkingId: string,
	AntlerId: string,
	Location: MooseLocation,
	StallIndex: number,
	Tack: TackData,
	Stats: MooseStats,
	CreatedAt: number,
}

export type UnlockedTack = {
	Colors: { [string]: boolean },
	Accessories: { [string]: boolean },
}

export type PlayerData = {
	SchemaVersion: number,
	Coins: number,
	UnlockedStalls: number,
	HasClaimedStarter: boolean,
	ActiveMooseId: string?,
	Moose: { MooseData },
	Treats: { [string]: number },
	UnlockedTack: UnlockedTack,
	ProcessedReceipts: { string }?,
	SchoolCircuitsCompleted: number?,
	LastSavedAt: number,
}

export type BreedScale = {
	BodyLength: number,
	BodyHeight: number,
	BodyWidth: number,
	LegLength: number,
	LegThickness: number,
	NeckLength: number,
	HeadScale: number,
	AntlerScale: number,
	ShaggyHooves: boolean,
}

export type BreedStats = {
	TopSpeed: number,
	Stamina: number,
	JumpPower: number,
	TurnRate: number,
}

export type BreedInfo = {
	Id: string,
	Name: string,
	Category: BreedCategory,
	Description: string,
	Price: number,
	Scale: BreedScale,
	Stats: BreedStats,
	AntlerStyle: AntlerStyle,
	HasGlowingAntlers: boolean,
	HasRoyalCrown: boolean,
	HasWings: boolean,
	CanGlide: boolean,
	SparkleAura: boolean,
	OwnerOnly: boolean?,
	DefaultCoatId: string,
	DefaultMarkingId: string,
	DefaultAntlerId: string,
	CustomModelName: string,
}

export type StarterPreset = {
	Id: string,
	Name: string,
	BreedId: string,
	CoatId: string,
	MarkingId: string,
	AntlerId: string,
	Description: string,
}

export type CoatInfo = {
	Id: string,
	Name: string,
	Category: CosmeticCategory,
	Color: RGB,
	SecondaryColor: RGB,
	Price: number,
}

export type MarkingInfo = {
	Id: string,
	Name: string,
	Price: number,
	AccentColor: RGB,
}

export type AntlerFinishInfo = {
	Id: string,
	Name: string,
	Category: CosmeticCategory,
	Color: RGB,
	HighlightColor: RGB,
	Price: number,
}

export type TreatInfo = {
	Id: string,
	Name: string,
	Price: number,
	HungerGain: number,
	HappinessGain: number,
	BondGain: number,
	CoinReward: number,
	Color: RGB,
	Infinite: boolean,
}

export type TackColorInfo = {
	Id: string,
	Name: string,
	Price: number,
	Color: RGB,
}

export type AccessoryInfo = {
	Id: string,
	Name: string,
	Price: number,
	Description: string,
	Color: RGB,
}

export type CareResult = {
	Success: boolean,
	Stats: MooseStats,
	Action: CareActionType,
	CoinReward: number,
	BondGain: number,
	LeveledUp: boolean,
	NewBondLevel: number,
	UsedTreatId: string?,
	ConsumeTreat: boolean,
	HoofBuffApplied: boolean,
	Error: string?,
}

export type ProductCategory = "Stalls" | "Coins" | "Items"
export type ProductRewardKind =
	"Coins"
	| "UnlockNextStall"
	| "UnlockAllStalls"
	| "TreatBundle"
	| "UnlockAllTack"

export type DeveloperProductInfo = {
	Id: string,
	Name: string,
	Description: string,
	Category: ProductCategory,
	ProductId: number,
	SuggestedRobux: number,
	RewardKind: ProductRewardKind,
	CoinsAmount: number?,
	Treats: { [string]: number }?,
	AccentColor: RGB,
}

export type SchoolMarkerInfo = {
	Letter: string,
	Name: string,
	Offset: Vec3,
	Color: RGB,
}

export type CircuitDifficultyInfo = {
	Id: string,
	Name: string,
	Description: string,
	Length: number,
	BaseCoins: number,
	PerfectBonusCoins: number,
	BondReward: number,
	MaxMistakes: number,
}

export type CircuitPhase = "Idle" | "Teaching" | "Repeating" | "Completed" | "Failed"

export type CircuitSession = {
	RoundId: number,
	DifficultyId: string,
	Sequence: { string },
	Phase: CircuitPhase,
	CurrentIndex: number,
	Mistakes: number,
	MaxMistakes: number,
	UsedHint: boolean,
	LastCompletedLetter: string?,
	StartedAt: number,
}

return {}
