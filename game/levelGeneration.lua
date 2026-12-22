local util = require("util")

local game = {}

function game:replaceTileInfo(x, y, info)
	local tile = self:getTile(x, y)
	if not tile then
		return
	end
	for k in pairs(tile) do -- Preserve links
		tile[k] = nil
	end
	tile.x = x
	tile.y = y
	for k, v in pairs(info) do
		tile[k] = v
	end
end

function game:overwriteTileInfo(x, y, info) -- No clear
	local tile = self:getTile(x, y)
	if not tile then
		return
	end
	for k, v in pairs(info) do
		tile[k] = v
	end
end

function game:placeRectangle(x, y, w, h, tileType, tileMaterial)
	for x = x, x + w - 1 do
		for y = y, y + h - 1 do
			self:replaceTileInfo(x, y, {
				type = tileType,
				material = tileMaterial
			})
		end
	end
end

function game:isRectangleType(x, y, w, h, type)
	for x = x, x + w - 1 do
		for y = y, y + h - 1 do
			if self.state.map[x][y].type ~= type then
				return false
			end
		end
	end
	return true
end

function game:getAutotileGroupId()
	local ret = self.state.nextAutotileGroup
	self.state.nextAutotileGroup = self.state.nextAutotileGroup + 1
	return ret
end

function game:placeCrate(x, y, w, h, material)
	if not self:isRectangleType(x, y, w, h, "floor") then
		self:logError("Tried to place a crate at " .. x .. ", " .. y .. " with size " .. w .. ", " .. h .. " but it wasn't all floor")
		return
	end
	self:placeRectangle(x, y, w, h, "crateWall", material)
	self:placeRectangle(x + 1, y + 1, w - 2, h - 2, "floor", material)
	local crateGroup = self:getAutotileGroupId()
	for x = x, x + w - 1 do
		for y = y, y + h - 1 do
			-- Not replacing
			self.state.map[x][y].autotileGroup = crateGroup
		end
	end
end

function game:carveRectangleRoom(x, y, w, h, material, floorMaterial)
	if not self:isRectangleType(x, y, w, h, "wall") then
		self:logError("Tried to carve a room but it wasn't all wall")
		return
	end
	self:placeRectangle(x, y, w, h, "wall", material)
	self:placeRectangle(x + 1, y + 1, w - 2, h - 2, "floor", floorMaterial or material)
end

function game:placeItem(x, y, itemTypeName, material)
	local entity = self:newItemEntity(x, y, self:newItemData({
		itemTypeName = itemTypeName,
		material = material
	}))
	return entity.itemData, entity
end

function game:placeKey(x, y, itemTypeName, material, lockName, breakOnUse)
	local itemData, entity = self:placeItem(x, y, itemTypeName, material)
	itemData.lockName = lockName
	itemData.breakOnUse = breakOnUse
	return itemData, entity
end

function game:placeMagazineWithAmmo(x, y, magazineType, magazineMaterial, ammoType, ammoMaterial, ammoCount)
	local magazine = self:placeItem(x, y, magazineType, magazineMaterial)
	assert(magazine.itemType.magazine, magazineType .. " is not a magazine item type")
	ammoCount = ammoCount or magazine.itemType.magazineCapacity
	assert(ammoCount <= magazine.itemType.magazineCapacity, ammoCount .. " is too much ammo for magazine item type " .. magazineType)
	assert(magazine.itemType.ammoClass == self.state.itemTypes[ammoType].ammoClass, "Magazine item type " .. magazineType .. " is not the same ammo class as ammo item type " .. ammoType)
	for i = 1, ammoCount do
		magazine.magazineData[i] = self:newItemData({
			itemTypeName = ammoType,
			material = ammoMaterial
		})
	end
end

function game:placeCreatureTeam(x, y, creatureTypeName, team, spawnItemType, spawnItemMaterial)
	local entity = self:newCreatureEntity({
		creatureTypeName = creatureTypeName,
		team = team,
		x = x, y = y
	})
	if spawnItemType and entity.creatureType.inventorySize >= 1 then
		entity.inventory[1].item = self:newItemData({itemTypeName = spawnItemType, material = spawnItemMaterial})
		entity.inventory.selectedSlot = 1
	end
	return entity
end

function game:placeCorpseTeam(x, y, creatureTypeName, team, ...)
	local entity = self:placeCreatureTeam(x, y, creatureTypeName, team, ...)
	-- In case any complex behaviour is needed
	entity.dead = true
	return entity
end

function game:placeMonster(x, y, creatureTypeName, ...)
	return self:placeCreatureTeam(x, y, creatureTypeName, "monster", ...)
end

function game:placeCritter(x, y, creatureTypeName, ...)
	return self:placeCreatureTeam(x, y, creatureTypeName, "critter", ...)
end

function game:placeDoorItem(x, y, itemTypeName, material, open, lockName, forceHinge)
	-- Proper locking/unlocking is TODO
	local tile = self:getTile(x, y)
	if not tile then
		return
	end
	if tile.doorItem then
		return
	end
	local doorItem = self:newItemData({
		itemTypeName = itemTypeName,
		material = material
	})
	local doorEntity = self:newItemEntity(x, y, doorItem, {doorTile = tile})
	tile.doorData = {entity = doorEntity, open = open, lockName = lockName, hinge = forceHinge}
	return doorEntity, tile.doorData
end

function game:randomSpatterRectangleDistribute(x, y, w, h, material, amount)
	for _=1, amount do
		self:addSpatter(love.math.random(x, x + w - 1), love.math.random(y, y + h - 1), material, 1)
	end
end

function game:randomSpatterRectangleChoose(x, y, w, h, material, maxAmount)
	for x = x, x + w - 1 do
		for y = y, y + h - 1 do
			self:addSpatter(x, y, material, love.math.random(0, maxAmount))
		end
	end
end

function game:placeNote(x, y, text, startLineBreak)
	local item, entity = self:placeItem(x, y, "note", "paper")
	item.writtenText = text
	item.writtenTextStartLineBreak = startLineBreak
end

function game:placeExaminable(x, y, type, material, text)
	local item, entity = self:placeItem(x, y, type, material)
	item.examineDescription = text
	return item, entity
end

function game:placeButton(x, y, material, onPress, onUnpress)
	local item = self:placeItem(x, y, "button", material)
	item.onPress = onPress
	item.onUnpress = onUnpress
end

function game:placeLever(x, y, material, active, onActivate, onDeactivate, onTickActive, onTickInactive, itemType)
	local item = self:placeItem(x, y, itemType or "lever", material)
	item.active = active
	item.onActivate = onActivate
	item.onDeactivate = onDeactivate
	item.onTickActive = onTickActive
	item.onTickInactive = onTickInactive
end

function game:mechanismOpenDoor(x, y)
	local tile = self:getTile(x, y)
	if tile.doorData and not tile.doorData.open then
		tile.doorData.open = true
		self:broadcastDoorStateChangedEvent(tile, nil, false)
	end
end

function game:mechanismShutDoor(x, y)
	local tile = self:getTile(x, y)
	if not tile.doorData then
		return
	end
	if tile.doorData.entity and self:isDoorBlocked(tile.doorData.entity) then
		return
	end
	if tile.doorData and tile.doorData.open then
		tile.doorData.open = false
		self:broadcastDoorStateChangedEvent(tile, nil, false)
	end
end

function game:getAirlockOnPress(airlockInfo)
	return function(self, item, x, y)
		-- TODO: Delay. Even more important now that door open/close events are announced
		if airlockInfo.airDoorOpen then
			if self:isDoorBlocked(airlockInfo.airDoor) then
				return
			end
			if airlockInfo.airDoor.doorTile then
				airlockInfo.airDoor.doorTile.doorData.open = false
				self:broadcastDoorStateChangedEvent(airlockInfo.airDoor.doorTile, nil, false)
			end
			if airlockInfo.otherDoor.doorTile then
				airlockInfo.otherDoor.doorTile.doorData.open = true
				self:broadcastDoorStateChangedEvent(airlockInfo.otherDoor.doorTile, nil, false)
			end
			if airlockInfo.liquidMaterial then
				for _, tile in ipairs(airlockInfo.liquidTiles) do
					tile.liquid = {material = airlockInfo.liquidMaterial}
				end
			end
		else
			if self:isDoorBlocked(airlockInfo.otherDoor) then
				return
			end
			if airlockInfo.otherDoor.doorTile then
				airlockInfo.otherDoor.doorTile.doorData.open = false
				self:broadcastDoorStateChangedEvent(airlockInfo.otherDoor.doorTile, nil, false)
			end
			if airlockInfo.airDoor.doorTile then
				airlockInfo.airDoor.doorTile.doorData.open = true
				self:broadcastDoorStateChangedEvent(airlockInfo.airDoor.doorTile, nil, false)
			end
			if airlockInfo.liquidMaterial then
				for _, tile in ipairs(airlockInfo.liquidTiles) do
					tile.liquid = nil
				end
			end
		end
		airlockInfo.airDoorOpen = not airlockInfo.airDoorOpen
	end
end

function game:makeAirlock(params)
	local info = {}
	-- TODO: Initial state from parameters
	info.airDoorOpen = false
	local airHinge, otherHinge = util.conditionalSwap("down", "up", params.swapHinges)
	info.airDoor = self:placeDoorItem(params.airDoorX, params.airDoorY, "airlockDoor", params.airDoorMaterial, false, nil, airHinge)
	info.otherDoor = self:placeDoorItem(params.otherDoorX, params.otherDoorY, "airlockDoor", params.otherDoorMaterial, true, nil, otherHinge)
	info.liquidMaterial = params.liquidMaterial
	info.liquidTiles = {}
	for i, coord in ipairs(params.liquidTileCoords) do
		local tile = self:getTile(coord[1], coord[2])
		info.liquidTiles[i] = tile
		assert(tile, "No tile to be marked for airlock liquid at " .. coord[1] .. ", " .. coord[2])
	end
	if params.liquidMaterial then
		for _, tile in ipairs(info.liquidTiles) do
			tile.liquid = {material = info.liquidMaterial}
		end
	end
	local pressFunction = self:getAirlockOnPress(info)
	for _, buttonInfo in ipairs(params.buttonData) do
		self:placeButton(buttonInfo.x, buttonInfo.y, buttonInfo.material, pressFunction)
	end
	self.state.airlockData[#self.state.airlockData+1] = info
end

function game:placeMagicBook(x, y)
	local book = self:placeExaminable(x, y, "smallBook", "ginkgo", "It seems to be a benevolent book of spells...\nBut whose was it?")
	book.isSecretLevelKey = true
	book.isMagicSpellbook = true
end

function game:checkForMagicBook()
	local found = false
	self:tickItems(function(item)
		if item.isMagicSpellbook then
			found = true
		end
	end)
	return found
end

function game:removeAllBleedReductionHealItems()
	local found = false
	self:tickItems(function(item)
		local slowsBleeding = item.itemType.healItemBleedRateSubtract == "all" or item.itemType.healItemBleedRateSubtract and item.itemType.healItemBleedRateSubtract > 0
		if slowsBleeding then
			return true
		end
	end)
	return found
end

function game:initialiseMap(width, height)
	local group = self:getAutotileGroupId()
	local state = self.state
	local map = {}
	state.map = map
	map.width = width
	map.height = height
	for x = 0, map.width - 1 do
		map[x] = {}
		for y = 0, map.height - 1 do
			local newTile = {}
			newTile.x = x
			newTile.y = y
			newTile.type = "roughWall"
			newTile.material = "granite"
			newTile.autotileGroup = group
			map[x][y] = newTile
		end
	end

	map.explosionTiles = {}
	map.spatteredTiles = {}
	map.tileMessages = {}
end

function game:newTileMessage(message, colour, tileCoords)
	local map = self.state.map
	local newTileMessageId = #map.tileMessages + 1
	local newTileMessage = {text = message, colour = colour, active = true}
	map.tileMessages[newTileMessageId] = newTileMessage
	if tileCoords then
		for _, tileCoord in ipairs(tileCoords) do
			local tile = self:getTile(tileCoord.x or tileCoord[1], tileCoord.y or tileCoord[2])
			tile.message = newTileMessage
		end
	end
	return newTileMessage
end

function game:placeTileMessage(x, y, message)
	local tile = self:getTile(x, y)
	tile.message = message
end

function game:checkTileMessages()
	local state = self.state
	if not state.player or state.player.dead then
		return
	end
	local tile = self:getTile(state.player.x, state.player.y)
	if not tile or not tile.message then
		return
	end
	local message = tile.message
	if not message.active then
		return
	end

	message.active = false
	self:announce(message.text, message.colour)
end

function game:setDoorHinges()
	for _, entity in ipairs(self.state.entities) do
		if entity.entityType == "item" and entity.itemData.itemType.isDoor and entity.itemData.itemType.dynamicDoorTileInfo then
			local up = self:getTile(entity.x, entity.y - 1)
			local down = self:getTile(entity.x, entity.y + 1)
			local left = self:getTile(entity.x - 1, entity.y)
			local right = self:getTile(entity.x + 1, entity.y)

			local up = up and self.state.tileTypes[up.type].solidity
			local down = down and self.state.tileTypes[down.type].solidity
			local left = left and self.state.tileTypes[left.type].solidity
			local right = right and self.state.tileTypes[right.type].solidity

			local up = not up or up == "solid" or up == "projectilePassable"
			local down = not down or down == "solid" or down == "projectilePassable"
			local left = not left or left == "solid" or left == "projectilePassable"
			local right = not right or right == "solid" or right == "projectilePassable"

			local hinge
			if up and down then
				hinge = "up"
			elseif left and right then
				hinge = "left"
			elseif up then
				hinge = "up"
			elseif down then
				hinge = "down"
			elseif left then
				hinge = "left"
			elseif right then
				hinge = "right"
			else
				hinge = "up"
			end

			local doorData = entity.doorTile and entity.doorTile.doorData
			if doorData and not doorData.hinge then
				doorData.hinge = hinge
			end
		end
	end
end

function game:allowLevelAccess(levelName)
	local str = love.filesystem.read("progress.txt") or ""
	if not str:match(levelName) then
		if str:sub(-1) ~= "\n" and #str ~= 0 then
			str = str .. "\n"
		end
		str = str .. levelName .. "\n"
		love.filesystem.write("progress.txt", str)
	end
end

function game:generateLevel(parameters)
	local info = love.filesystem.load("levels/" .. parameters.levelName .. "/init.lua")()
	self.state.levelName = parameters.levelName

	self:allowLevelAccess(parameters.levelName)

	local result = info.createLevel(self)
	self:setDoorHinges()
	self.state.levelAnnouncement = result.levelAnnouncement
	self.state.levelAnnouncementColour = result.levelAnnouncementColour
	return result
end

return game
