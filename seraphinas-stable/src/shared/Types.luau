--!strict

export type RGB = { number }
export type Vec3 = { number }

export type CareActionType = "Feed" | "Brush" | "Water" | "Hooves" | "Pet"
export type HorseLocation = "stall" | "paddock"
export type BreedCategory = "Realistic" | "Magical"
export type CosmeticCategory = "Natural" | "Magical"
export type MoodType = "Thriving" | "Happy" | "Content" | "Needs Care"
export type TackItemType = "color" | "accessory"

export type TackData = {
	SaddleColorId: string,
	BlanketColorId: string,
	BridleColorId: string,
	AccessoryId: string,
}

export type HorseStats = {
	Hunger: number,
	Cleanliness: number,
	Thirst: number,
	Happiness: number,
	BondXP: number,
	BondLevel: number,
	HoofBuffUntil: number,
}

export type HorseData = {
	Id: string,
	Name: string,
	BreedId: string,
	CoatId: string,
	MarkingId: string,
	ManeId: string,
	Location: HorseLocation,
	StallIndex: number,
	Tack: TackData,
	Stats: HorseStats,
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
	ActiveHorseId: string?,
	Horses: { HorseData },
	Treats: { [string]: number },
	UnlockedTack: UnlockedTack,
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
	ManeThickness: number,
	FeatheredHooves: boolean,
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
	HasHorn: boolean,
	HasWings: boolean,
	CanGlide: boolean,
	SparkleAura: boolean,
	DefaultCoatId: string,
	DefaultMarkingId: string,
	DefaultManeId: string,
	CustomModelName: string,
}

export type StarterPreset = {
	Id: string,
	Name: string,
	BreedId: string,
	CoatId: string,
	MarkingId: string,
	ManeId: string,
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

export type ManeInfo = {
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
	Stats: HorseStats,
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

return {}
