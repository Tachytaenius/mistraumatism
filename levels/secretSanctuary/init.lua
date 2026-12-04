-- Not accessible during normal gameplay

local util = require("util")

local levelName = (...):gsub("^levels.", "")

local info = {}

local trees = {
	{value = "elder", weight = 2},
	{value = "oak", weight = 10},
	{value = "appleWood", weight = 6}
}
local leaves = {
	elder = "elderLeaf",
	oak = "oakLeaf",
	appleWood = "appleLeaf"
}
local radii = {
	elder = 1,
	oak = 3,
	appleWood = 2
}

local flowers = {
	{value = "rose", weight = 3},
	{value = "bluebell", weight = 5},
	{value = "borage", weight = 2},
	{value = "foxglove", weight = 1},
	{value = "daisy", weight = 5}
}

local critters = {
	{value = "greySquirrel", weight = 4},
	{value = "redFox", weight = 1},
	{value = "blackbird", weight = 3}
}

-- self is game instance
function info:createLevel() -- name should be the name of the directory containing this file. levels/levelName/init.lua
	local totalW, totalH = 256, 256
	local imageOffsetX, imageOffsetY = 64, 64
	local imageData = love.image.newImageData("levels/" .. levelName .. "/map.png")
	local imageCentreX = imageOffsetX + imageData:getWidth() / 2
	local imageCentreY = imageOffsetY + imageData:getHeight() / 2
	self:initialiseMap(totalW, totalH)

	local types = {
		[0x00] = "fence",
		[0x11] = "grass",
		[0x22] = "brickWall",
		[0x33] = "wall",
		[0x44] = "floor",
		[0x45] = "ornateFloor",
		[0x55] = "glassWindow",
		[0x66] = "diningTable"
	}
	local materials = {
		[0x00] = "granite",
		[0x11] = "fescue",
		[0x22] = "oak"
	}
	local spawnX, spawnY
	local bedsideX, bedsideY
	local function decodeExtra(x, y, r, g, value, a)
		if value == 0x11 then
			self:placeDoorItem(x, y, "door", "oak")
		elseif value == 0x22 then
			self:placeDoorItem(x, y, "ornateDoor", "oak")
		elseif value == 0x23 then
			self:placeDoorItem(x, y, "fenceGate", "oak", true)
		elseif value == 0x24 then
			self:placeItem(x, y, "ornateChair", "oak")
			self:placeItem(x + 1, y, "ornateTable", "oak")
			self:placeItem(x + 1, y, "ring", "elder")
			self:placeItem(x + 2, y, "ornateChair", "oak")
			self:placeItem(x, y + 1, "chest", "oak")
			self:placeItem(x, y + 2, "kitchenSurface", "granite")
			self:placeItem(x, y + 2, "choppingBoard", "oak")
			self:placeItem(x, y + 3, "stove", "steel")
			self:placeItem(x, y + 4, "kitchenSink", "steel")
			self:placeItem(x, y + 5, "chest", "oak")
			self:placeItem(x + 2, y + 5, "wallCabinet", "oak")
			self:placeItem(x + 3, y + 5, "wallCabinet", "oak")
			self:placeItem(x + 4, y + 5, "wallCabinet", "oak")
		elseif value == 0x25 then
			self:placeItem(x + 1, y, "toilet", "porcelain")
			self:placeItem(x, y + 1, "wallCabinet", "oak")
			self:placeItem(x, y + 2, "bathroomSink", "porcelain")
			self:placeItem(x, y, "bathtub", "porcelain")
		elseif value == 0x26 then
			self:placeItem(x + 1, y + 1, "ornateChair", "oak")
			self:placeItem(x + 1, y + 3, "ornateChair", "oak")
			self:placeItem(x + 5, y + 1, "ornateChair", "oak")
			self:placeItem(x + 5, y + 3, "ornateChair", "oak")
			self:placeItem(x + 3, y + 2, "vase", "porcelain")
			self:placeItem(x + 3, y + 2, "flower", "rose")
			self:placeItem(x + 3, y + 2, "flower", "rose")
			self:placeItem(x + 3, y + 2, "flower", "bluebell")
			self:placeItem(x + 3, y + 2, "flower", "bluebell")
			self:placeItem(x + 3, y + 2, "flower", "daisy")
			self:placeItem(x + 7, y, "wallCabinet", "oak")
			self:placeItem(x + 7, y + 1, "wallCabinet", "oak")
			self:placeItem(x + 7, y + 2, "chest", "oak")
			self:placeItem(x + 7, y + 2, "bracelet", "silver")
		elseif value == 0x27 then
			self:placeItem(x, y + 4, "bookshelf", "oak")
			self:placeItem(x + 1, y + 4, "bookshelf", "oak")
			self:placeItem(x + 2, y + 4, "bookshelf", "oak")
			self:placeItem(x + 3, y + 4, "bookshelf", "oak")
			self:placeItem(x, y, "ornateChair", "oak")
			self:placeItem(x, y + 1, "ornateTable", "oak")
			self:placeItem(x, y + 2, "ornateChair", "oak")
			self:placeItem(x + 1, y, "chest", "oak")
			self:placeItem(x + 3, y, "chest", "oak")
			for _=1, 20 do
				self:placeItem(x + 3, y, "sheet", "paper")
			end
			self:placeItem(x + 3, y + 1, "chest", "oak")
			for _=1, 5 do
				self:placeItem(x + 3, y + 1, "pencil", "appleWood")
			end
			for _=1, 2 do
				self:placeItem(x + 3, y + 1, "pen", "aluminium")
			end
		elseif value == 0x28 then
			self:placeItem(x, y, "bedsideTable", "oak")
			bedsideX, bedsideY = x, y
			self:placeItem(x + 1, y, "bed", "oak")
			self:placeItem(x + 2, y, "wardrobe", "oak")
		elseif value == 0x29 then
			self:placeNote(x, y, "You're completely safe now. I would say something\nlike \"well done\" but, really you shouldn't've had to\ngo through all of that. I'm just glad you're here\nnow. Sleep whenever you wish─this is your home!\nPS: Check out the strange stone to the right outside\nthe front door. Bring your best magic!\n", true)
		elseif value == 0x33 then
			self:placeCritter(x, y, "greySquirrel")
		elseif value == 0x44 then
			-- No man can build where stands the wogle stone.
			self:placeItem(x, y, "wogleStone", "unknownRock")
			-- And yet there's a house here? I'unno :3
			-- Have fun interpreting it!
		elseif value == 0x55 then
			local _, doorData = self:placeDoorItem(x, y, "curtains", "cloth", true)
			doorData.secretSanctuaryDoorInsideHack = true
		elseif value == 0x56 then
			local _, doorData = self:placeDoorItem(x, y, "curtains", "cloth", false)
			doorData.secretSanctuaryDoorInsideHack = true
		elseif value == 0xff then
			spawnX, spawnY = x, y
		end
	end
	imageData:mapPixel(function(x, y, r, g, b, a)
		local x, y = x + imageOffsetX, y + imageOffsetY

		r = math.floor(r * 255 + 0.5)
		g = math.floor(g * 255 + 0.5)
		b = math.floor(b * 255 + 0.5)
		a = math.floor(a * 255 + 0.5)
		if a == 0 then
			self:getTile(x, y).generate = true
			return r, g, b, a
		end
		local tileType = types[r]
		local tileMaterial = materials[g]
		assert(tileType, "Unknown tile type encoded at " .. x .. ", " .. y .. " with " .. r .. " when creating level " .. levelName)
		assert(tileMaterial, "Unknown material type encoded at " .. x .. ", " .. y .. " with " .. g .. " when creating level " .. levelName)

		self:replaceTileInfo(x, y, {
			type = tileType,
			material = tileMaterial
		})
		decodeExtra(x, y, r, g, b, a)
		return r, g, b, a
	end)
	assert(spawnX and spawnY, "No spawn location")

	local seed = 9
	local function noise(x, y)
		return love.math.noise(x + totalW * seed, y + totalH * seed)
	end
	local generator = love.math.newRandomGenerator(seed)
	local placedTrees = {}
	for x = 0, totalW - 1 do
		for y = 0, totalH - 1 do
			local generate = self:getTile(x, y).generate or not (imageOffsetX <= x and x < imageOffsetX + imageData:getWidth() and imageOffsetY <= y and y < imageOffsetY + imageData:getHeight())
			if not generate then
				goto continue
			end
			self:getTile(x, y).generate = nil -- "wasGenerated" gets set
			local type, mat
			local autotileGroup
			mat = "fescue"
			local houseDist = self:distance(x, y, imageCentreX, imageCentreY)
			local radius = math.max(imageData:getDimensions()) / 2
			local woodiness = (1 - math.max(0, noise(x / 30, y / 30) * 0.75 + noise(x / 15, y / 15) * 0.25)) ^ 3
			local forceSapling = houseDist <= radius * 1.4
			local doTree = generator:random() < woodiness / 4
			local sapling, treeMat
			if doTree then
				sapling = generator:random() < 0.08 or forceSapling
				treeMat = util.weightedRandomChoice(trees, generator)
			end
			if doTree and sapling then
				self:placeItem(x, y, "sapling", treeMat)
			end
			if doTree and not sapling then
				type = "treeTrunk"
				mat = treeMat
				autotileGroup = self:getAutotileGroupId()
				table.insert(placedTrees, {x = x, y = y, type = treeMat})
			else
				local length = (
					noise(x / 15, y / 15) * 0.5 +
					noise(x / 6, y / 6) * 0.25 +
					noise(x / 3, y / 3) * 0.125 +
					generator:random() * 0.125
				) * (1 - woodiness)
				type = length < 1/4 and "softEarth" or length < 2/4 and "shortGrass" or length < 3/4 and "grass" or "longGrass"
				if type == "softEarth" then
					mat = "soilLoamy"
				end

				if not sapling then
					local flowerChance = (1 - woodiness) ^ 10 * 0.1
					if generator:random() < flowerChance then
						self:placeItem(x, y, "flower", util.weightedRandomChoice(flowers, generator))
					end
				end

				local critterChance = 0.0025
				if generator:random() < critterChance then
					self:placeCritter(x, y, util.weightedRandomChoice(critters, generator))
				end
			end
			self:replaceTileInfo(x, y, {
				type = type,
				material = mat,
				autotileGroup = autotileGroup,
				wasGenerated = true
			})
			::continue::
		end
	end

	-- Place leaf litter spatter
	for _, tree in ipairs(placedTrees) do
		local radius = radii[tree.type]
		for ox = -radius, radius do
			for oy = -radius, radius do
				local x = tree.x + ox
				local y = tree.y + oy
				-- I don't know why but artistically I feel like I want to use the manhattan distance to get a diamond shape
				local dist = math.abs(ox) + math.abs(oy)
				local amount = math.max(0, radius - dist + 1)
				-- local mul = generator:random() ^ 2.5 * 5
				local mul = generator:random(0, 1)
				amount = math.floor(amount * mul)
				local tile = self:getTile(x, y)
				if tile and tile.wasGenerated and not self:tileBlocksAirMotion(x, y) then
					self:addSpatter(x, y, leaves[tree.type], amount)
				end
			end
		end
	end

	return {
		spawnX = spawnX,
		spawnY = spawnY,
		postLevelGen = function()
			self:setReachedSafety()
			self:setMusic("sacrosanct", nil, true)
			if not self:checkForMagicBook() then
				self:placeMagicBook(bedsideX, bedsideY)
			end
		end
	}
end

return info
