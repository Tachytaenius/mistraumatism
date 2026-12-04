local game = {}

function game:loadMaterials()
	local state = self.state

	state.materials = {}
	local function addMaterial(name, displayName, colour, matterState)
		local newMaterial = {
			displayName = displayName,
			colour = colour,
			matterState = matterState
		}
		state.materials[name] = newMaterial
		return newMaterial
	end

	state.materialSoundCategories = {}
	local function addMaterialSoundCategory(name, displayName)
		local newMaterialSoundCategory = {
			displayName = displayName
		}
		state.materialSoundCategories[name] = newMaterialSoundCategory
		return newMaterialSoundCategory
	end

	local function applySoundCategory(soundCategory, ...)
		for i = 1, select("#", ...) do
			select(i, ...).soundCategory = soundCategory
		end
	end

	applySoundCategory(addMaterialSoundCategory("blood", "blood"),
		addMaterial("bloodRed", "blood", "darkRed", "liquid"),
		addMaterial("bloodBlue", "blue blood", "darkBlue", "liquid"),
		addMaterial("bloodGreen", "green blood", "darkGreen", "liquid")
	)
	applySoundCategory(addMaterialSoundCategory("flesh", "flesh"),
		addMaterial("fleshRed", "flesh", "red", "solid"),
		addMaterial("fleshYellow", "yellow flesh", "yellow", "solid")
	)
	applySoundCategory(addMaterialSoundCategory("bone", "bone"),
		addMaterial("bone", "bone", "white", "solid")
	)
	addMaterial("tooth", "tooth", "white", "solid")

	addMaterial("water", "water", "darkBlue", "liquid")
	addMaterial("ice", "ice", "cyan", "solid")
	local snow = addMaterial("snow", "snow", "white", "solid")
	snow.spatterCharSet = "layerCovering"

	local steel = addMaterial("steel", "steel", "darkGrey", "solid")
	steel.armourInfo = {
		defence = 3,
		durability = 6
	}
	local iron = addMaterial("iron", "iron", "darkGrey", "solid")
	iron.armourInfo = {
		defence = 3,
		durability = 4
	}
	applySoundCategory(addMaterialSoundCategory("metal", "metal"),
		steel,
		iron,
		addMaterial("gold", "gold", "yellow", "solid"),
		addMaterial("copper", "copper", "darkYellow", "solid"),
		addMaterial("brass", "brass", "yellow", "solid"),
		addMaterial("aluminium", "aluminium", "lightGrey", "solid"),
		addMaterial("silver", "silver", "white", "solid")
	)

	addMaterial("concrete", "concrete", "lightGrey", "solid")
	addMaterial("plaster", "plaster", "white", "solid")
	addMaterial("leather", "leather", "darkYellow", "solid")
	addMaterial("quartz", "quartz", "white", "solid")

	addMaterial("polymer", "polymer", "darkGrey", "solid")
	local superPolymer = addMaterial("superPolymer", "super polymer", "darkCyan", "solid")
	superPolymer.armourInfo = {
		defence = 4,
		durability = 8
	}
	local hyperPolymer = addMaterial("hyperPolymer", "hyper polymer", "darkMagenta", "solid")
	hyperPolymer.armourInfo = {
		defence = 6,
		durability = 14
	}

	applySoundCategory(addMaterialSoundCategory("stone", "stone"),
		addMaterial("slate", "slate", "darkGrey", "solid"),
		addMaterial("granite", "granite", "lightGrey", "solid"),
		addMaterial("marble", "marble", "white", "solid"),
		addMaterial("marbleGreen", "green marble", "darkGreen", "solid"),
		addMaterial("obsidian", "obsidian", "darkGrey", "solid"),
		addMaterial("basalt", "basalt", "darkGrey", "solid"),
		addMaterial("unknownRock", "unknown rock", "darkYellow", "solid")
	)

	local salt = addMaterial("salt", "salt", "white", "solid")
	salt.spatterCharSet = "layerCovering"

	addMaterial("porcelain", "porcelain", "white", "solid")
	addMaterial("plywood", "plywood", "darkYellow", "solid")
	addMaterial("lino", "lino", "darkGrey", "solid")

	addMaterial("ornateCarpet", "gold and cloth", "red", "solid")

	addMaterial("soilLoamless", "loamless soil", "darkYellow", "solid")
	addMaterial("soilLoamy", "loamy soil", "darkYellow", "solid")
	applySoundCategory(addMaterial("grass", "grass"),
		addMaterial("zoysia", "zoysia", "green", "solid"),
		addMaterial("fescue", "fescue", "green", "solid")
	)

	addMaterial("ivy", "ivy", "darkGreen", "solid")

	local borage = addMaterial("borage", "borage", "blue", "solid")
	borage.flowerTile = "*"
	borage.effectOnFlowerEat = function(self, entity)
		entity.borageCourage = true
	end

	local daisy = addMaterial("daisy", "daisy", "white", "solid")
	daisy.flowerTile = "*"

	local bluebell = addMaterial("bluebell", "bluebell", "blue", "solid")
	bluebell.flowerTile = "⌠"

	local foxglove = addMaterial("foxglove", "foxglove", "darkMagenta", "solid")
	foxglove.flowerTile = "⌠"

	local rose = addMaterial("rose", "rose", "red", "solid")
	rose.flowerTile = "@"
	rose.effectOnFlowerEat = function(self, entity)
		if entity == self.state.player and not self.state.reachedSafety then
			entity.roseRage = true -- This is set to false upon reaching safety
		end
	end

	local roseWithered = addMaterial("roseWithered", "withered rose", "darkYellow", "solid")
	roseWithered.flowerTile = "§"

	applySoundCategory(addMaterialSoundCategory("wood", "wood"),
		addMaterial("mahogany", "mahogany", "darkYellow", "solid"),
		addMaterial("ginkgo", "ginkgo", "darkYellow", "solid"),
		addMaterial("palm", "palm", "darkYellow", "solid"),
		addMaterial("elder", "elder", "darkYellow", "solid"),
		addMaterial("oak", "oak", "darkYellow", "solid"),
		addMaterial("appleWood", "apple wood", "darkYellow", "solid"),
		addMaterial("willow", "willow", "darkYellow", "solid")
	)
	local leaves = {
		addMaterial("elderLeaf", "elder leaf", "darkGreen", "solid"),
		addMaterial("oakLeaf", "oak leaf", "darkGreen", "solid"),
		addMaterial("appleLeaf", "apple leaf", "darkGreen", "solid")
	}
	for _, leaf in ipairs(leaves) do
		leaf.spatterCharSet = "leafLitter"
	end
	applySoundCategory(addMaterialSoundCategory("leaves", "leaves"), unpack(leaves))

	addMaterial("paper", "paper", "white", "solid")
	addMaterial("cloth", "cloth", "white", "solid")

	applySoundCategory(addMaterialSoundCategory("plastic", "plastic"),
		addMaterial("plasticRed", "red plastic", "red", "solid"),
		addMaterial("plasticGreen", "green plastic", "darkGreen", "solid"),
		addMaterial("plasticBlack", "black plastic", "darkGrey", "solid"),
		addMaterial("plasticBrown", "brown plastic", "darkYellow", "solid"),
		addMaterial("plasticYellow", "yellow plastic", "yellow", "solid")
	)

	addMaterial("inflictionMagic", "grief and pain", "magenta", "liquid")

	addMaterial("aquariumGlass", "aquarium glass", "cyan", "solid").spatterCharSet = "leafLitter"
	addMaterial("glass", "glass", "cyan", "solid").spatterCharSet = "leafLitter"

	addMaterial("wardingMagic", "warding magic", "darkGrey", "solid").armourInfo = {
		defence = 26,
		durability = 100
	}
end

return game
