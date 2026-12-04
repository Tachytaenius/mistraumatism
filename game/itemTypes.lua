local game = {}

function game:validateItemTypes()
	for itemTypeName, itemType in pairs(self.state.itemTypes) do
		if itemType.isHealItem and not itemType.healItemDeleteOnUse and itemType.stackable and not itemType.healItemEndlessUse then
			error(itemTypeName .. " is a healing item type that will set an entire stack of it to be used")
		end
	end
end

function game:loadItemTypes()
	local state = self.state
	local itemTypes = {}
	state.itemTypes = itemTypes

	-- NOTE: The gun behaviour variables (like noChamber or alteredMagazineUse) were designed to reach specific intended behaviours, and random combinations of the variables probably won't lead to good results.

	-- NOTE: The differences between guns are not always only in the name. For example, the double action and single action revolvers both take different ammunition, the sawn-off shotgun has external manually-cocked hammers, etc.

	-- NOTE: The gun item type field names are informed by the hacky evolution of the codebase, not actual technical accuracy!

	itemTypes.pistol = {
		isGun = true,
		tile = "¬",
		ammoClass = "bulletSmall",
		displayName = "pistol",
		extraSpread = nil,
		shotCooldownTimerLength = 2,
		operationTimerLength = 2,
		manual = false,
		magazine = false,
		magazineRequired = true,
		magazineClass = "pistol",
		gunshotSoundRange = 14
	}

	itemTypes.pistolMagazine = {
		magazine = true,
		tile = "■",
		displayName = "pistol mag",
		magazineCapacity = 9,
		magazineClass = "pistol",
		ammoClass = "bulletSmall",
	}

	itemTypes.smallBullet = {
		isAmmo = true,
		stackable = true,
		maxStackSize = 8,
		tile = "i",
		ammoClass = "bulletSmall",
		displayName = "small bullet",
		spread = 0,
		damage = 16,
		bleedRateAdd = 20,
		-- instantBloodLoss = 2,
		bulletCount = 1,
		projectileSubtickMoveTimerLength = 18,
		range = 17,
		projectileTile = "·",
		projectileColour = "darkGrey"
	}

	itemTypes.assaultRifle = {
		isGun = true,
		tile = "¬",
		ammoClass = "bulletMedium",
		displayName = "assault rifle",
		extraSpread = nil,
		shotCooldownTimerLength = 1,
		operationTimerLength = 3,
		manual = false,
		magazine = false,
		magazineRequired = true,
		magazineClass = "assaultRifle",
		gunshotSoundRange = 16
	}

	itemTypes.rifleMagazine = {
		magazine = true,
		tile = "■",
		displayName = "rifle mag",
		magazineCapacity = 30,
		magazineClass = "assaultRifle",
		ammoClass = "bulletMedium",
	}

	itemTypes.revolverSingleAction = {
		isGun = true,
		tile = "¬",
		ammoClass = "bulletSmall",
		displayName = "SA revolver",
		extraSpread = nil,
		gunshotSoundRange = 15,
		manual = true,
		cycleDoesntMoveAmmo = true,
		displayAsRevolver = true, -- For item info
		breakAction = true,
		noChamber = true,
		magazine = true,
		alteredMagazineUse = "selectWholeMag",
		loadAsRevolver = true,
		loadMagazineStartOffset = 1,
		loadMagazineStartOffsetCocked = 0,
		selectMagazineTimerLength = 1, -- Rotate cylinder
		magazineCapacity = 1,
		magazineCount = 8,
		fixedMagazineSelection = true, -- Not strictly necessary since all the operation is done via the interaction type
		rotateForwardsWhenCocked = true,
		-- Using an interaction type instead of complicated behaviour dictated by confusing item type attributes
		interactable = true,
		interactionType = state.interactionTypes.revolver,
		revolverType = "singleAction"
	}

	itemTypes.revolverDoubleAction = {
		isGun = true,
		tile = "¬",
		ammoClass = "bulletMedium",
		displayName = "DA revolver",
		extraSpread = nil,
		gunshotSoundRange = 17,
		shootActionTimerLength = 3,
		rotateForwardsWhenShootActionTimerReaches = 2,
		cockWhenShootActionReaches = 2,
		engageCooldownOnClick = true,
		manual = true,
		cycleDoesntMoveAmmo = true,
		displayAsRevolver = true,
		breakAction = true,
		noChamber = true,
		magazine = true,
		alteredMagazineUse = "selectWholeMag",
		loadMagazineStartOffset = 1,
		loadAsRevolver = true,
		selectMagazineTimerLength = 1,
		magazineCapacity = 1,
		magazineCount = 6,
		fixedMagazineSelection = true, -- Not strictly necessary since all the operation is done via the interaction type
		-- Using an interaction type instead of complicated behaviour dictated by confusing item type attributes
		interactable = true,
		interactionType = state.interactionTypes.revolver,
		revolverType = "doubleAction"
	}

	itemTypes.mediumBullet = {
		isAmmo = true,
		stackable = true,
		maxStackSize = 6,
		tile = "ì",
		ammoClass = "bulletMedium",
		displayName = "medium bullet",
		spread = 0,
		damage = 21,
		bleedRateAdd = 36,
		-- instantBloodLoss = 3,
		bulletCount = 1,
		projectileSubtickMoveTimerLength = 16,
		range = 18,
		projectileTile = "·",
		projectileColour = "darkGrey"
	}

	itemTypes.rotaryCannon = {
		isGun = true,
		tile = "∟",
		ammoClass = "bulletLarge",
		displayName = "rotary cannon",
		autoFeed = true, -- Electronically self-operating, or whatever. Fired rounds in the magazine don't jam!
		extraSpread = nil,
		shotCooldownTimerLength = 1,
		operationTimerLength = 1,
		manual = false,
		magazine = false,
		magazineRequired = true,
		magazineClass = "largeBox",
		gunshotSoundRange = 15
	}

	itemTypes.largeBoxMagazine = {
		magazine = true,
		tile = "⌂",
		displayName = "large box mag",
		magazineCapacity = 99,
		magazineClass = "largeBox",
		ammoClass = "bulletLarge",
	}

	itemTypes.largeBullet = {
		isAmmo = true,
		stackable = true,
		maxStackSize = 4,
		tile = "î",
		ammoClass = "bulletLarge",
		displayName = "large bullet",
		spread = 0,
		damage = 26,
		bleedRateAdd = 96,
		-- instantBloodLoss = 5,
		bulletCount = 1,
		projectileSubtickMoveTimerLength = 14,
		range = 19,
		projectileTile = "∙",
		projectileColour = "darkGrey"
	}

	itemTypes.armArtillery = {
		isGun = true,
		tile = "∟",
		ammoClass = "bulletLarge",
		displayName = "arm artillery",
		autoFeed = true,
		extraSpread = nil,
		shotCooldownTimerLength = 1,
		-- shotsPerTick = 3,
		operationTimerLength = 1,
		manual = false,
		magazine = true,
		magazineCapacity = 99,
		gunshotSoundRange = 20
	}

	itemTypes.experimentalBullet = {
		isAmmo = true,
		stackable = true,
		maxStackSize = 3,
		tile = "î",
		ammoClass = "bulletLarge",
		displayName = "research round",
		spread = 0,
		damage = 28,
		bleedRateAdd = 80,
		-- instantBloodLoss = 6,
		bulletCount = 1,
		projectileSubtickMoveTimerLength = 512,
		projectileSubtickMoveTimerLengthChange = -40, -- Per tick
		projectileSubtickMoveTimerLengthMin = 16,
		range = 19,
		projectileTile = "∙",
		projectileColour = "yellow",
		projectileExplosionRadius = 1,
		projectileExplosionDamage = 10
	}

	itemTypes.pumpShotgun = {
		isGun = true,
		tile = "⌐",
		ammoClass = "shellMedium",
		displayName = "pump shotgun",
		extraSpread = nil,
		shotCooldownTimerLength = 1,
		operationTimerLength = 3,
		manual = true,
		magazine = true,
		magazineCapacity = 4,
		gunshotSoundRange = 16
	}

	itemTypes.autoShotgun = {
		isGun = true,
		tile = "⌐",
		ammoClass = "shellMedium",
		displayName = "auto shotgun",
		extraSpread = nil,
		shotCooldownTimerLength = 2,
		operationTimerLength = 2, -- Initial pump
		manual = false,
		magazine = true,
		magazineCapacity = 6,
		gunshotSoundRange = 16,
		alteredMagazineUse = "selectWholeMag", -- A number of integrated magazines (2 in this case)
		magazineCount = 2,
		selectMagazineTimerLength = 1
	}

	itemTypes.huntingShotgun = {
		isGun = true,
		displayAsDoubleShotgun = true, -- For held item info
		tile = "⌐",
		ammoClass = "shellMedium",
		displayName = "hunt shotgun",
		automaticEjection = true,
		extraSpread = 0.01,
		-- shotCooldownTimerLength = 1, -- Firing with both barrels doesn't work if this is present
		operationTimerLength = 3,
		manual = true,
		noChamber = true,
		breakAction = true, -- Either in open (load/unload) mode or closed (fire (if cocked)) mode
		cycleOnBreakActionClose = true,
		alteredMagazineUse = "selectEitherShot", -- Implies multiple cocking components (number: magazineCapacity)
		magazine = true,
		magazineCapacity = 2,
		gunshotSoundRange = 16
	}

	itemTypes.sawnShotgun = {
		isGun = true,
		displayAsDoubleShotgun = true, -- For held item info
		tile = "⌐",
		ammoClass = "shellMedium",
		displayName = "sawn shotgun",
		extraSpread = 0.1,
		operationTimerLength = 2,
		manual = true,
		noChamber = true,
		breakAction = true,
		cycleOnBreakActionClose = false, -- Manually-cocked external hammers
		manuallyOperateCockedStates = true,
		manualCockTime = 1,
		alteredMagazineUse = "selectEitherShot",
		magazine = true,
		magazineCapacity = 2,
		gunshotSoundRange = 16
	}

	itemTypes.buckshotShell = {
		isAmmo = true,
		stackable = true,
		maxStackSize = 4,
		tile = "▬",
		ammoClass = "shellMedium",
		displayName = "buckshot shell",
		spread = 0.125,
		damage = 4,
		bulletCount = 10,
		bleedRateAdd = 4,
		-- instantBloodLoss = 1,
		projectileSubtickMoveTimerLength = 20,
		range = 16,
		projectileTile = "·",
		projectileColour = "darkGrey"
	}

	itemTypes.slugShell = {
		isAmmo = true,
		stackable = true,
		maxStackSize = 4,
		tile = "▬",
		ammoClass = "shellMedium",
		displayName = "slug shell",
		damage = 33,
		bulletCount = 1,
		bleedRateAdd = 80,
		-- instantBloodLoss = 7,
		projectileSubtickMoveTimerLength = 32,
		range = 18,
		projectileTile = "∙",
		projectileColour = "darkGrey"
	}

	itemTypes.rocketLauncher = {
		isGun = true,
		cycleDoesntMoveAmmo = true,
		tile = "I",
		ammoClass = "rocket",
		displayName = "RPG launcher",
		extraSpread = nil,
		-- noCocking = true,
		operationTimerLength = 1,
		noChamber = true, -- Assumes magazine (can be inserted or integrated)
		alteredMagazineUse = "ignore", -- nil for normal use of magazine, or "ignore" or "selectEitherShot" or "selectWholeMag"
		manual = true,
		magazine = true,
		magazineCapacity = 1,
		gunshotSoundRange = 17
	}

	itemTypes.rocket = {
		isAmmo = true,
		stackable = false,
		noCasing = true,
		tile = "↑",
		projectileTile = "↑",
		projectileColour = "darkYellow",
		inheritAmmoColour = true, -- projectileColour is a default
		ammoClass = "rocket",
		displayName = "rocket",
		damage = 20,
		bulletCount = 1,
		bleedRateAdd = 20,
		-- instantBloodLoss = 6,
		projectileSubtickMoveTimerLength = 192,
		projectileSubtickMoveTimerLengthChange = -40, -- Per tick
		projectileSubtickMoveTimerLengthMin = 16,
		range = 18,
		projectileExplosionRadius = 4,
		projectileExplosionDamage = 450,
		-- projectileExplosionProjectiles = {
			-- {
			-- 	count = 12,
			-- 	tile = "*",
			-- 	colour = "yellow",
			-- 	subtickMoveTimerLength = 200,
			-- 	subtickMoveTimerLengthChange = 56,
			-- 	subtickMoveTimerLengthMax = 1024,
			-- 	damage = 1,
			-- 	maxPierces = 1,
			-- 	bleedRateAdd = 40,
			-- 	instantBloodLoss = 1,
			-- 	range = 2,
			-- 	hitDeadEntities = true
			-- },
			-- {
			-- 	count = 4,
			-- 	tile = "☼",
			-- 	colour = "red",
			-- 	subtickMoveTimerLength = 240,
			-- 	subtickMoveTimerLengthChange = 32,
			-- 	subtickMoveTimerLengthMax = 1024,
			-- 	damage = 2,
			-- 	maxPierces = 2,
			-- 	bleedRateAdd = 56,
			-- 	instantBloodLoss = 1,
			-- 	range = 3,
			-- 	hitDeadEntities = true
			-- }
		-- },
		projectileExplosionProjectiles = {
			{ -- Shrapnel
				count = 20,
				tile = "`",
				colour = "darkGrey",
				subtickMoveTimerLength = 96,
				damage = 4,
				maxPierces = 2,
				bleedRateAdd = 20,
				-- instantBloodLoss = 1,
				range = 4
			}
		},
		trailParticleInfo = {
			{
				-- count = 10,
				count = 1,
				tile = "▒",
				foregroundColour = "darkGrey",
				backgroundColour = "black",
				lifetime = 1
				-- lifetime = 8,
				-- subtickMoveTimerLength = 1024,
				-- randomTarget = 2
			}
		}
	}

	itemTypes.grenadeLauncher = {
		isGun = true,
		breakAction = true,
		automaticEjection = true,
		operationTimerLength = 5,
		cycleDoesntMoveAmmo = true,
		tile = "I",
		ammoClass = "grenade",
		displayName = "grenade firer",
		extraSpread = nil,
		cycleOnBreakActionClose = true,
		noChamber = true,
		alteredMagazineUse = "ignore",
		manual = true,
		magazine = true,
		magazineCapacity = 1,
		gunshotSoundRange = 16
	}

	itemTypes.ammoGrenade = {
		isAmmo = true,
		stackable = true,
		maxStackSize = 2,
		tile = "⌂",
		projectileTile = "^",
		projectileColour = "darkGrey",
		ammoClass = "grenade",
		displayName = "launch grenade",
		damage = 20,
		bulletCount = 1,
		bleedRateAdd = 50,
		-- instantBloodLoss = 5,
		projectileSubtickMoveTimerLength = 128,
		range = 14,
		projectileExplosionRadius = 4,
		projectileExplosionDamage = 150,
		projectileExplosionProjectiles = {
			{ -- Shrapnel
				count = 30,
				tile = "`",
				colour = "darkGrey",
				subtickMoveTimerLength = 96,
				damage = 4,
				maxPierces = 2,
				bleedRateAdd = 1,
				-- instantBloodLoss = 1,
				range = 4
			}
		}
	}

	itemTypes.thrownGrenade = {
		isThrownProjectile = true,
		projectileRangeStopsAtTargetPos = true,
		stackable = true,
		maxStackSize = 2,
		tile = "δ",
		projectileTile = "o",
		projectileColour = "darkGreen",
		inheritAmmoColour = true,
		displayName = "hand grenade",
		damage = 0, -- Damage from being hit by one, not from the explosion
		bulletCount = 1,
		bleedRateAdd = 0,
		-- instantBloodLoss = 0,
		projectileSubtickMoveTimerLength = 224,
		range = 9,
		projectileExplosionRadius = 3,
		projectileExplosionDamage = 240,
		projectileInitialDisappearTimer = 20, -- Explodes on disappear
		projectileStopOnHitButDontDisappear = true,
		projectileExplosionProjectiles = {
			{ -- Shrapnel
				count = 70,
				tile = "`",
				colour = "darkGrey",
				subtickMoveTimerLength = 96,
				damage = 3,
				maxPierces = 2,
				bleedRateAdd = 5,
				-- instantBloodLoss = 1,
				range = 3
			}
		}
	}

	itemTypes.railgun = {
		isGun = true,
		tile = "⌐",
		maxEnergy = 50,
		energyPerShot = 50,
		energyChargeRate = 1,
		energyDischargeRate = 2, -- Railgun to cell
		energyWeapon = true,
		displayName = "railgun",
		extraSpread = nil,
		shotCooldownTimerLength = 16,
		operationTimerLength = 1,
		manual = false,
		magazine = false,
		magazineRequired = true,
		worksInLiquid = true,
		magazineClass = "railgun",
		projectile = {
			projectileTile = "°",
			projectileColour = "white",
			spread = 0,
			damage = 500,
			bleedRateAdd = 500,
			-- instantBloodLoss = 2,
			bulletCount = 1,
			projectileSubtickMoveTimerLength = 8,
			range = 22,
			maxPierces = 5,
			trailParticleInfo = {
				{
					count = 1,
					tile = "█",
					foregroundColour = "cyan",
					backgroundColour = "white",
					lifetime = 1
				}
			}
		},
		gunshotSoundRange = 25
	}

	itemTypes.railgunEnergyCell = {
		energyBattery = true,
		maxEnergy = 200,
		energyDischargeRate = 2,
		energyChargeRate = 1, -- Railgun to cell
		displayName = "railgun cell",
		tile = "Φ",
		swapColours = true,
		secondaryColour = "cyan",
		magazineClass = "railgun"
	}

	itemTypes.plasmaShotgun = {
		isGun = true,
		tile = "⌐",
		maxEnergy = 12,
		energyPerShot = 8,
		energyChargeRate = 1,
		energyDischargeRate = 1,
		energyWeapon = true,
		displayName = "plasma shotgun",
		extraSpread = nil,
		shotCooldownTimerLength = 4,
		operationTimerLength = 1,
		manual = false,
		magazine = false,
		magazineRequired = true,
		worksInLiquid = false,
		magazineClass = "plasma",
		projectile = {
			projectileTile = "*",
			projectileColour = "lightGrey",
			spread = 0.12,
			damage = 5,
			bleedRateAdd = 1,
			-- instantBloodLoss = 1,
			bulletCount = 15,
			projectileSubtickMoveTimerLength = 64,
			range = 14,
			maxPierces = 2,
			trailParticleInfo = {
				{
					count = 1,
					tile = "▓",
					foregroundColour = "cyan",
					backgroundColour = "lightGrey",
					lifetime = 1
				}
			}
		},
		gunshotSoundRange = 15
	}

	itemTypes.plasmaRifle = {
		isGun = true,
		tile = "⌐",
		maxEnergy = 2,
		energyPerShot = 2,
		energyChargeRate = 2,
		energyDischargeRate = 1,
		energyWeapon = true,
		displayName = "plasma rifle",
		extraSpread = nil,
		shotCooldownTimerLength = 1,
		operationTimerLength = 1,
		manual = false,
		magazine = false,
		magazineRequired = true,
		worksInLiquid = false,
		magazineClass = "plasma",
		projectile = {
			projectileTile = "☼",
			projectileColour = "lightGrey",
			spread = 0,
			damage = 24,
			bleedRateAdd = 5,
			-- instantBloodLoss = 3,
			bulletCount = 1,
			projectileSubtickMoveTimerLength = 48,
			range = 15,
			maxPierces = 3,
			trailParticleInfo = {
				{
					count = 1,
					tile = "▓",
					foregroundColour = "cyan",
					backgroundColour = "lightGrey",
					lifetime = 1
				}
			}
		},
		gunshotSoundRange = 14
	}

	itemTypes.plasmathrower = {
		isGun = true,
		tile = "⌐",
		maxEnergy = 1,
		energyPerShot = 1,
		energyChargeRate = 1,
		energyDischargeRate = 1,
		energyWeapon = true,
		displayName = "plasmathrower",
		extraSpread = nil,
		shotCooldownTimerLength = 1,
		operationTimerLength = 1,
		manual = false,
		magazine = false,
		magazineRequired = true,
		worksInLiquid = false,
		magazineClass = "plasma",
		projectile = {
			projectileTile = nil,
			projectileColour = "yellow",
			spread = 0.5,
			damage = 1,
			bleedRateAdd = 1,
			-- instantBloodLoss = 0,
			bulletCount = 8,
			projectileSubtickMoveTimerLength = 128,
			range = 6,
			maxPierces = 1,
			trailParticleInfo = {
				{
					count = 1,
					tile = "▒",
					foregroundColour = "yellow",
					backgroundColour = "red",
					lifetime = 3
				}
			}
		},
		gunshotSoundRange = 5
	}

	itemTypes.plasmaEnergyCell = {
		energyBattery = true,
		maxEnergy = 64,
		energyDischargeRate = 2,
		energyChargeRate = 2, -- Weapon back into cell
		displayName = "plasma cell",
		tile = "=",
		swapColours = true,
		secondaryColour = "darkCyan",
		magazineClass = "plasma"
	}

	itemTypes.boxCutter = {
		tile = "`",
		displayName = "box cutter",
		isMeleeWeapon = true,
		meleeDamage = 5,
		meleeBleedRateAdd = 15
	}

	itemTypes.dagger = {
		tile = "`",
		displayName = "dagger",
		isMeleeWeapon = true,
		meleeDamage = 6,
		meleeBleedRateAdd = 18
	}

	itemTypes.combatKnife = {
		tile = "`",
		displayName = "combat knife",
		isMeleeWeapon = true,
		meleeDamage = 8,
		meleeBleedRateAdd = 24
	}

	itemTypes.scythe = {
		tile = "ƒ",
		displayName = "scythe",
		isMeleeWeapon = true,
		meleeDamage = 9,
		meleeBleedRateAdd = 32,
		meleeTimerAdd = 3
	}

	itemTypes.crowbar = {
		tile = "⌠",
		displayName = "crowbar",
		isMeleeWeapon = true,
		meleeDamage = 6,
		meleeBleedRateAdd = 2
	}

	itemTypes.note = {
		tile = "≡",
		displayName = "note",
		interactable = true,
		swapColours = true,
		interactionType = state.interactionTypes.readable,
		stackable = true,
		maxStackSize = 12
	}
	itemTypes.sheet = {
		tile = "■",
		displayName = "sheet",
		stackable = true,
		maxStackSize = 12
	}
	itemTypes.pen = {
		tile = "/",
		displayName = "pen"
	}
	itemTypes.pencil = {
		tile = "|",
		displayName = "pencil",
		stackable = true,
		maxStackSize = 3
	}

	itemTypes.flower = {
		tile = " ",
		readMaterialTileField = "flowerTile",
		displayName = "flower",
		stackable = true,
		maxStackSize = 6,
		interactable = true,
		interactionType = state.interactionTypes.flower
	}
	itemTypes.sapling = {
		tile = "τ",
		displayName = "sapling",
		stackable = true,
		maxStackSize = 3
	}
	itemTypes.vines = {
		tile = "½",
		displayName = "vines",
		stackable = true,
		maxStackSize = 4
	}

	itemTypes.labTable = {
		noPickUp = true,
		tile = "╥",
		displayName = "lab table"
	}
	itemTypes.desk = {
		noPickUp = true,
		tile = "╥",
		displayName = "desk"
	}
	itemTypes.officeChair = {
		noPickUp = true,
		tile = "h",
		displayName = "office chair"
	}
	itemTypes.throne = {
		noPickUp = true,
		tile = "H",
		displayName = "throne"
	}
	itemTypes.bedsideTable = {
		noPickUp = true,
		tile = "╥",
		displayName = "bedside table"
	}
	itemTypes.ornateTable = {
		noPickUp = true,
		tile = "╥",
		displayName = "ornate table"
	}
	itemTypes.bed = {
		noPickUp = true,
		tile = "Θ",
		displayName = "bed",
		interactable = true,
		interactionType = state.interactionTypes.bed,
	}
	itemTypes.toilet = {
		noPickUp = true,
		-- tile = "Ω",
		tile = "º",
		displayName = "toilet"
	}
	itemTypes.bathroomSink = {
		noPickUp = true,
		tile = "Ω",
		displayName = "bathroom sink"
	}
	itemTypes.kitchenSink = {
		noPickUp = true,
		tile = "Ω",
		displayName = "kitchen sink"
	}
	itemTypes.bathtub = {
		noPickUp = true,
		-- tile = "■",
		-- swapColours = true,
		tile = "u",
		displayName = "bathtub"
	}
	itemTypes.computer = {
		noPickUp = true,
		tile = "■",
		swapColours = true,
		displayName = "computer"
	}
	itemTypes.filingCabinet = {
		noPickUp = true,
		tile = "≡",
		swapColours = true,
		displayName = "filing cabinet"
	}
	itemTypes.wallCabinet = {
		noPickUp = true,
		tile = "■",
		displayName = "wall cabinet"
	}

	itemTypes.statue1 = {
		noPickUp = true,
		tile = "≥",
		displayName = "statue",
		interactable = true,
		interactionType = state.interactionTypes.observable
	}
	itemTypes.statue2 = {
		noPickUp = true,
		tile = "≤",
		displayName = "statue",
		interactable = true,
		interactionType = state.interactionTypes.observable
	}
	itemTypes.statue3 = {
		noPickUp = true,
		tile = "±",
		displayName = "statue",
		interactable = true,
		interactionType = state.interactionTypes.observable
	}
	itemTypes.altar = {
		noPickUp = true,
		tile = "▄",
		displayName = "altar"
	}
	itemTypes.gallows = {
		noPickUp = true,
		tile = "Γ",
		displayName = "gallows",
		anchorsOverPits = true
	}
	itemTypes.wallShackles = {
		noPickUp = true,
		tile = "∞",
		displayName = "wall shackles",
		anchorsOverPits = true
	}
	itemTypes.ornateChair = {
		noPickUp = true,
		tile = "h",
		displayName = "ornate chair"
	}
	itemTypes.ornateDesk = {
		noPickUp = true,
		tile = "╥",
		displayName = "ornate desk"
	}
	itemTypes.ornateDoor = {
		isDoor = true,
		anchorsOverPits = true,
		interactable = true,
		interactionType = state.interactionTypes.door,
		noPickUp = true,
		doorWindow = false,
		tile = "│",
		openTile = "╟",
		displayName = "ornate door",
		stateChangeSoundRange = 5,
		dynamicDoorTileInfo = {closedLineNumber = 1, openLineNumber = 2, perpendicularLineNumberOpen = 1} -- Only calculated on level generation finish
	}
	itemTypes.fenceGate = {
		isDoor = true,
		anchorsOverPits = true,
		interactable = true,
		interactionType = state.interactionTypes.door,
		noPickUp = true,
		doorWindow = true,
		tile = "│",
		openTile = "╟",
		displayName = "fence gate",
		isGate = true,
		stateChangeSoundRange = 5,
		dynamicDoorTileInfo = {closedLineNumber = 2, openLineNumber = 2, perpendicularLineNumberOpen = 2}
	}
	itemTypes.curtains = {
		isDoor = true,
		anchorsOverPits = true,
		interactable = true,
		interactionType = state.interactionTypes.door,
		noPickUp = true,
		doorWindow = false,
		tile = "│",
		openTile = "║",
		displayName = "curtains",
		swapColoursDoorState = false,
		isCurtains = true,
		stateChangeSoundRange = 1,
		swapColours = true,
		dynamicDoorTileInfo = {closedLineNumber = 1, openLineNumber = 2, perpendicularLineNumberOpen = 1, dontOpenRotate = true, alwaysRotation = 1, mirrorPerpendicular = true}
	}
	itemTypes.heavyDoor = {
		isDoor = true,
		anchorsOverPits = true,
		interactable = true,
		interactionType = state.interactionTypes.door,
		noPickUp = true,
		doorWindow = false,
		tile = "│",
		openTile = "╟",
		displayName = "heavy door",
		stateChangeSoundRange = 12,
		dynamicDoorTileInfo = {closedLineNumber = 1, openLineNumber = 2, perpendicularLineNumberOpen = 1}
	}

	itemTypes.door = {
		isDoor = true,
		anchorsOverPits = true,
		interactable = true,
		interactionType = state.interactionTypes.door,
		noPickUp = true,
		doorWindow = false,
		tile = "│",
		openTile = "╟",
		displayName = "door",
		stateChangeSoundRange = 4,
		dynamicDoorTileInfo = {closedLineNumber = 1, openLineNumber = 2, perpendicularLineNumberOpen = 1}
	}
	itemTypes.doorWindow = {
		isDoor = true,
		anchorsOverPits = true,
		interactable = true,
		interactionType = state.interactionTypes.door,
		noPickUp = true,
		doorWindow = true,
		tile = "│",
		openTile = "╟",
		displayName = "windowed door",
		stateChangeSoundRange = 4,
		dynamicDoorTileInfo = {closedLineNumber = 1, openLineNumber = 2, perpendicularLineNumberOpen = 1}
	}
	itemTypes.airlockDoor = {
		isDoor = true,
		anchorsOverPits = true,
		noPickUp = true,
		doorWindow = false,
		tile = "╪",
		openTile = "╡",
		displayName = "airlock door",
		stateChangeSoundRange = 14,
		dynamicDoorTileInfo = {
			mirrorPerpendicular = true, mirrorPerpendicularOpenOnly = true, dontOpenRotate = false, alwaysRotation = 1,
			openLineNumber = 1, perpendicularLineNumberOpen = 2,
			closedLineNumber = 2, perpendicularLineNumberClosed = 1
		}
	}
	itemTypes.castleDoorLeft = {
		isDoor = true,
		anchorsOverPits = true,
		noPickUp = true,
		doorWindow = false,
		tile = "║",
		openTile = "▐", -- Material colour will be on the left side because of swapColours
		swapColours = true,
		displayName = "castle door",
		stateChangeSoundRange = 22
	}
	itemTypes.castleDoorRight = {
		isDoor = true,
		anchorsOverPits = true,
		noPickUp = true,
		doorWindow = false,
		tile = "║",
		openTile = "▌",
		swapColours = true,
		displayName = "castle door",
		stateChangeSoundRange = 22
	}
	itemTypes.bench = {
		noPickUp = true,
		tile = "╤",
		displayName = "bench"
	}
	itemTypes.bigPlantPot = {
		noPickUp = true,
		tile = "u",
		displayName = "big plant pot"
	}
	itemTypes.plantPot = {
		noPickUp = true,
		tile = "u",
		displayName = "plant pot"
	}
	itemTypes.wardrobe = {
		noPickUp = true,
		tile = "╫",
		swapColours = true,
		displayName = "wardrobe"
	}

	itemTypes.button = {
		isButton = true,
		noPickUp = true,
		tile = "•",
		activeTile = "○",
		displayName = "button",
		interactable = true,
		interactionType = state.interactionTypes.button,
		stateChangeSoundRange = 2
	}

	itemTypes.lever = {
		isLever = true,
		noPickUp = true,
		tile = "ò",
		activeTile = "ó",
		displayName = "lever",
		interactable = true,
		interactionType = state.interactionTypes.lever,
		stateChangeSoundRange = 2
	}

	itemTypes.smallBook = {
		tile = "∞",
		displayName = "small book",
		interactable = true,
		interactionType = state.interactionTypes.observable
	}
	itemTypes.book = {
		tile = "∞",
		displayName = "book",
		interactable = true,
		interactionType = state.interactionTypes.observable
	}
	itemTypes.bookshelf = {
		tile = "≡",
		displayName = "bookshelf",
		swapColours = true,
		noPickUp = true
	}
	itemTypes.leverBook = {
		tile = "∞",
		activeTile = "φ",
		displayName = "book",
		interactable = true,
		interactionType = state.interactionTypes.lever,
		isLever = true,
		inactiveHidden = true, -- Hide "inactive" status
		onActivateMessage = "The book was a hidden lever!",
		noPickUp = true,
		stateChangeSoundRange = 2
	}
	itemTypes.largeBook = {
		tile = "∞",
		displayName = "large book",
		interactable = true,
		interactionType = state.interactionTypes.observable
	}

	itemTypes.bandage = {
		isHealItem = true,
		tile = "σ",
		displayName = "bandage",
		stackable = true,
		maxStackSize = 3,
		interactable = true,
		healItemHealthAdd = 0,
		healingRequiresHolding = true,
		healItemUseTimer = 16,
		healItemUseTimerOnGround = nil,
		healItemBleedRateSubtract = 15,
		healItemDeleteOnUse = true,
		interactionType = state.interactionTypes.healItem,
		healItemMessage = "You apply the bandage to your body.",
		healItemMessageColour = "lightGrey"
	}
	itemTypes.smallMedkit = {
		isHealItem = true,
		tile = "+",
		displayName = "small medkit",
		swapColours = true,
		secondaryColour = "white",
		interactable = true,
		healingRequiresHolding = false,
		healItemUseTimer = 22,
		healItemUseTimerOnGround = 25,
		healItemBleedRateSubtract = 60,
		healItemHealthAdd = 5,
		healItemBloodReplenish = 6,
		healItemDeleteOnUse = false,
		interactionType = state.interactionTypes.healItem,
		healItemMessage = "You use the contents of the medkit.",
		healItemMessageColour = "lightGrey"
	}
	itemTypes.largeMedkit = { 
		isHealItem = true,
		tile = "±",
		displayName = "large medkit",
		swapColours = true,
		secondaryColour = "white",
		stackable = false,
		interactable = true,
		healingRequiresHolding = false,
		healItemUseTimer = 24,
		healItemUseTimerOnGround = 27,
		healItemBleedRateSubtract = 120,
		healItemHealthAdd = 10,
		healItemBloodReplenish = 12,
		healItemDeleteOnUse = false,
		interactionType = state.interactionTypes.healItem,
		healItemMessage = "You use the contents of the medkit.",
		healItemMessageColour = "lightGrey"
	}
	itemTypes.healingRune = {
		isHealItem = true,
		tile = "♥",
		displayName = "healing rune",
		swapColours = true,
		secondaryColour = "magenta",
		interactable = true,
		healingRequiresHolding = true,
		healItemUseTimer = 8,
		healItemUseTimerOnGround = nil,
		healItemBleedRateSubtract = "all",
		healItemHealthAdd = "all",
		healItemBloodReplenish = "all",
		healItemAirTimeRefill = "all",
		healItemDeleteOnUse = true,
		interactionType = state.interactionTypes.healItem,
		healItemMessage = "You feel so much better!",
		healItemMessageColour = "green"
	}
	-- TODO: Stimpacks for short-term mitigation of shock and exhaustion?

	itemTypes.knightlyArmour = {
		tile = "┬",
		displayName = "knight armour",
		swapColours = true,
		wearable = true,
		armourDefence = 3,
		armourDurability = 10
	}
	itemTypes.tacticalArmour = {
		tile = "Ω",
		displayName = "tactic armour",
		wearable = true,
		armourDefence = 4,
		armourDurability = 20
	}

	itemTypes.ornateKey = {
		tile = "♪",
		displayName = "ornate key",
		isKey = true
	}
	itemTypes.keycard = {
		tile = "■",
		displayName = "keycard",
		isKey = true
	}

	itemTypes.longsword = {
		tile = "/",
		displayName = "longsword",
		isMeleeWeapon = true,
		meleeDamage = 8,
		meleeBleedRateAdd = 24
	}
	itemTypes.halberd = {
		tile = "/",
		displayName = "halberd",
		isMeleeWeapon = true,
		meleeDamage = 8,
		meleeBleedRateAdd = 24
	}
	itemTypes.armourStand = {
		tile = "┼",
		displayName = "armour stand",
		noPickUp = true
	}

	itemTypes.toothOutcrop = {
		tile = "▲",
		displayName = "tooth outcrop",
		noPickUp = true
	}
	itemTypes.boneOutcrop = {
		tile = "¶",
		displayName = "bone outcrop",
		noPickUp = true
	}
	itemTypes.hellTendril = {
		tile = "⌠",
		displayName = "hell tendril",
		noPickUp = true
	}

	itemTypes.crozier = {
		tile = "⌠",
		displayName = "crozier",
		isMeleeWeapon = true,
		meleeDamage = 6,
		meleeBleedRateAdd = 2
	}

	itemTypes.phallicSceptre = {
		tile = "↑",
		displayName = "phallic staff", -- Had to cut down on characters but phallic sceptre sounded better...
		forceRemoveBetweenLevels = true, -- Didn't want to make it a melee weapon because the player should not wield it
		psychicDamageIfInInventory = 7
	}

	itemTypes.cruelMitre = {
		tile = "♀",
		wearable = true,
		noArmourDetails = true,
		displayName = "caustic mitre", -- Also thought of using vicious
		psychicDamageIfInInventory = 4
	}

	itemTypes.coffin = {
		tile = "0",
		displayName = "coffin",
		noPickUp = true
	}

	itemTypes.exitSeal = {
		noPickUp = true,
		tile = "≡",
		interactable = true,
		interactionType = state.interactionTypes.observable,
		displayName = "malicious lock"
	}

	itemTypes.wogleStone = {
		-- Catweazle reference!
		-- Couldn't find out what it's made of. If I really wanted to I could ask geologists based on screenshots and also where the scenes were shot (assuming the stone was found nearby). This is all assuming the rock wasn't a fake so as to not be too heavy.
		noPickUp = true,
		tile = "☻",
		interactable = true,
		interactionType = state.interactionTypes.wogle,
		displayName = "wogle stone"
	}

	itemTypes.shawl = {
		tile = "^",
		displayName = "shawl",
		wearable = true,
		armourDefence = 1, -- Multiplicative
		armourDurability = 0, -- Additive
		forceKeepBetweenLevels = true
	}

	itemTypes.chest = {
		tile = "⌂",
		displayName = "chest",
		noPickUp = true
	}

	itemTypes.stove = {
		tile = "╤",
		swapColours = true,
		displayName = "stove",
		noPickUp = true
	}

	itemTypes.kitchenSurface = {
		tile = "╥",
		noPickUp = true,
		displayName = "countertop"
	}

	itemTypes.choppingBoard = {
		tile = "■",
		displayName = "cutting board"
	}

	itemTypes.ring = {
		tile = "°",
		displayName = "ring",
		wearable = true,
		noArmourDetails = true
	}
	itemTypes.bracelet = {
		tile = "o",
		displayName = "bracelet",
		wearable = true,
		noArmourDetails = true
	}

	itemTypes.vase = {
		tile = "o",
		displayName = "vase"
	}

	self:validateItemTypes()
end

return game
