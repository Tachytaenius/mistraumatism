local utf8 = require("utf8")

local util = require("util")

local settings = require("settings")
local consts = require("consts")
local commands = require("commands")
local commandTypes = require("commandTypes")

local game = {}

function game:clearFramebuffer()
	local framebuffer = self.framebuffer
	for x = 0, self.framebufferWidth - 1 do
		local column = framebuffer[x]
		for y = 0, self.framebufferHeight - 1 do
			local cell = column[y]
			cell.character = " "
			cell.foregroundColour = "white"
			cell.backgroundColour = "black"
		end
	end
end

function game:draw()
	if self.noDraw then
		return
	end

	local framebuffer = self.framebuffer
	self:clearFramebuffer()

	if self.mode == "gameplay" then
		self:drawFramebufferGameplay(framebuffer)
	elseif self.mode == "text" then
		self:drawFramebufferText(framebuffer)
	elseif self.mode == "title" then
		self:drawFramebufferTitle(framebuffer)
	elseif self.mode == "levelSelect" then
		self:drawFramebufferLevelSelect(framebuffer)
	elseif self.mode == "menu" then
		self:drawFramebufferMenu(framebuffer)
	end

	local fontImage = self.fontImage
	local paletteImage = self.paletteImage
	local terminalShader = self.terminalShader

	local characterWidth = fontImage:getWidth() / consts.fontWidthCharacters
	local characterHeight = fontImage:getHeight() / consts.fontHeightCharacters
	love.graphics.setShader(terminalShader)
	terminalShader:send("palette", paletteImage)
	terminalShader:send("font", fontImage)
	terminalShader:send("framebufferSize", {self.framebufferWidth, self.framebufferHeight})
	-- terminalShader:send("charSize", {characterWidth, characterHeight})
	local framebufferData = self.framebufferData
	local width, height = self:getCanvasSize()
	local xOffset = (love.graphics.getWidth() - width * settings.graphics.canvasScale) / 2
	local yOffset = (love.graphics.getHeight() - height * settings.graphics.canvasScale) / 2
	for x = 0, self.framebufferWidth - 1 do
		local column = self.framebuffer[x]
		for y = 0, self.framebufferHeight - 1 do
			local cell = column[y]
			local characterId = consts.cp437Map[cell.character]
			local fgInfo = consts.colourIds[cell.foregroundColour]
			local bgInfo = consts.colourIds[cell.backgroundColour]
			framebufferData:setPixel(x, y, love.math.colorFromBytes(characterId, fgInfo, bgInfo, 255))
		end
	end
	self.framebufferImage:replacePixels(self.framebufferData)
	love.graphics.draw(self.framebufferImage, xOffset, yOffset, 0, characterWidth * settings.graphics.canvasScale, characterHeight * settings.graphics.canvasScale)
	love.graphics.setShader()

	if self.endingSequenceGraphics and self.endingSequenceGraphics.show(self) then
		-- The fantasy computer's graphics suddenly transcend the limitations of a text-only terminal. Magical!
		love.graphics.setColor(1, 1, 1, self.endingSequenceGraphics.fade)
		self.endingSequenceGraphics.draw(self)
		love.graphics.draw(self.endingSequenceGraphics.canvas, xOffset, yOffset + self.endingSequenceGraphics.canvas:getHeight(), 0, 1, -1)
		love.graphics.setColor(1, 1, 1)
	end
end

function game:drawFramebufferGameplay(framebuffer) -- After this function completes, the result is in currentFramebuffer
	local state = self.state

	local cameraX, cameraY, cameraSightDistance
	if state.player then
		cameraX, cameraY, cameraSightDistance = state.player.x, state.player.y, state.player.creatureType.sightDistance
	else
		cameraX, cameraY, cameraSightDistance = state.lastPlayerX, state.lastPlayerY, state.lastPlayerSightDistance
	end
	local removePlayerTileFromVisibilityMap = false
	if state.changeToLevelTimer then
		local proportion = math.max(0, state.changeToLevelTimer / consts.changeToLevelTimerLength) ^ 2
		cameraSightDistance = math.floor(proportion * cameraSightDistance)
	elseif state.startLevelTimer then
		local proportion = math.max(0, 1 - state.startLevelTimer / consts.startLevelTimerLength) ^ 0.8
		cameraSightDistance = math.floor(proportion * cameraSightDistance)
	elseif self.gameOverScreenTimer then
		local proportion = math.max(0, 1 - self.gameOverScreenTimer / consts.gameOverScreenTimerLength) ^ 1.25
		cameraSightDistance = math.floor(proportion * cameraSightDistance)
		if proportion == 0 then
			removePlayerTileFromVisibilityMap = true
		end
	elseif self.state.sleepTimer then
		local time = state.sleepTimerStart - state.sleepTimer
		local timerMore = time * 1.15
		local proportion = math.max(0, 1 - timerMore / state.sleepTimerStart) ^ 2.5
		cameraSightDistance = math.floor(proportion * cameraSightDistance)
		if proportion == 0 then
			removePlayerTileFromVisibilityMap = true
		end
	end
	if self.state.noVision then
		cameraSightDistance = 0
		removePlayerTileFromVisibilityMap = true
	end

	local viewportScreenX, viewportScreenY = 1, 1
	local topLeftX = cameraX - math.floor(self.viewportWidth / 2)
	local topLeftY = cameraY - math.floor(self.viewportHeight / 2)

	local visibilityMap, visibilityMapTopLeftX, visibilityMapTopLeftY, visibilityMapWidth, visibilityMapHeight, edgeVisibilityMap = self:computeVisibilityMap(cameraX, cameraY, cameraSightDistance, nil, self.state.debugFullVision, true)
	assert(visibilityMapTopLeftX == topLeftX)
	assert(visibilityMapTopLeftY == topLeftY)
	assert(visibilityMapWidth == self.viewportWidth)
	assert(visibilityMapHeight == self.viewportHeight)
	if removePlayerTileFromVisibilityMap then
		local viewportX = cameraX - topLeftX
		local viewportY = cameraY - topLeftY
		if
			0 <= viewportX and viewportX < self.viewportWidth and
			0 <= viewportY and viewportY < self.viewportHeight
		then
			local visibilityColumn = visibilityMap[viewportX]
			if visibilityColumn then
				visibilityColumn[viewportY] = false
			end
		end
	end

	local function getCreatureColour(entity)
		local colour = entity.creatureType.colour
		if entity.creatureType.flashDarkerColour and self.realTime % 1 < 0.5 then
			return consts.darkerColours[colour]
		end
		return colour
	end

	local function isTileVisible(x, y)
		local viewportX = x - topLeftX
		local viewportY = y - topLeftY
		if
			0 <= viewportX and viewportX < self.viewportWidth and
			0 <= viewportY and viewportY < self.viewportHeight
		then
			local visibilityColumn = visibilityMap[viewportX]
			return visibilityColumn and visibilityColumn[viewportY]
		end
		return false
	end
	local function isEdgeVisible(x, y, type)
		return edgeVisibilityMap[type][x] and edgeVisibilityMap[type][x][y]
	end

	local function getWallConnections(neighbours)
		-- Returns right, up, left, down
	
		if neighbours.right and neighbours.up and neighbours.left and neighbours.down then
			if neighbours.upRight and neighbours.upLeft and neighbours.downLeft and neighbours.downRight then
				return true, true, true, true
			end
	
			if neighbours.upRight and neighbours.downLeft and neighbours.downRight then
				return false, true, true, false
			end
			if neighbours.upLeft and neighbours.downLeft and neighbours.downRight then
				return true, true, false, false
			end
			if neighbours.upLeft and neighbours.upRight and neighbours.downRight then
				return false, false, true, true
			end
			if neighbours.upLeft and neighbours.upRight and neighbours.downLeft then
				return true, false, false, true
			end
			return true, true, true, true
		end
	
		if neighbours.up and neighbours.down and neighbours.left then
			if neighbours.upLeft and neighbours.downLeft then
				return false, true, false, true
			end
			return false, true, true, true
		end
		if neighbours.up and neighbours.down and neighbours.right then
			if neighbours.upRight and neighbours.downRight then
				return false, true, false, true
			end
			return true, true, false, true
		end
		if neighbours.up and neighbours.left and neighbours.right then
			if neighbours.upLeft and neighbours.upRight then
				return true, false, true, false
			end
			return true, true, true, false
		end
		if neighbours.down and neighbours.left and neighbours.right then
			if neighbours.downLeft and neighbours.downRight then
				return true, false, true, false
			end
			return true, false, true, true
		end
	
		return neighbours.right, neighbours.up, neighbours.left, neighbours.down
	end
	
	local function getTileCharacter(x, y)
		local state = self.state
		local tile = self:getTile(x, y)
		local tileType = state.tileTypes[tile.type]
		if tileType.animationTiles then
			local animationFrame = math.floor((state.tick % (#tileType.animationTiles * tileType.animationTime)) / tileType.animationTime)
			return tileType.animationTiles[animationFrame + 1]
		elseif tileType.boxDrawingNumber then
			local neighbours = {}
			for ox = -1, 1 do
				for oy = -1, 1 do
					if ox == 0 and oy == 0 then
						goto continue
					end
					local direction = self:getDirection(ox, oy)
					local tileX, tileY = x + ox, y + oy
					local otherTile = self:getTile(tileX, tileY)
					if not otherTile then
						goto continue
					end
					local otherType = state.tileTypes[otherTile.type]
					local sameType =
						(otherType.pretendConnectionTypeName or otherTile.type) ==
						(tileType.pretendConnectionTypeName or tile.type) or
						otherType.allowIncomingConnectionTypeNames and otherType.allowIncomingConnectionTypeNames[tileType.pretendConnectionTypeName or tile.type]
					local doorWithWall = otherTile.doorData and (tileType.pretendConnectionTypeName or tile.type) == "wall"
					local groupedAutotiling = tile.autotileGroup or otherTile.autotileGroup
					local sameGroup = tile.autotileGroup == otherTile.autotileGroup
					neighbours[direction] = otherTile and (sameType or doorWithWall) and (not groupedAutotiling or sameGroup)
					::continue::
				end
			end
	
			local right, up, left, down = getWallConnections(neighbours)
		
			if not tileType.alwaysShowConnections then
				-- Sever any connections that don't have the right visibility
				local rightMask, upMask, leftMask, downMask = false, false, false, false

				local rightEdge = isEdgeVisible(x, y, "vertical")
				if rightEdge then
					rightMask = true
					if not self:tileBlocksLight(x + 1, y, true) then
						upMask = true
						downMask = true
					end
				end
		
				local upEdge = isEdgeVisible(x, y - 1, "horizontal")
				if upEdge then
					upMask = true
					if not self:tileBlocksLight(x, y - 1, true) then
						rightMask = true
						leftMask = true
					end
				end
		
				local leftEdge = isEdgeVisible(x - 1, y, "vertical")
				if leftEdge then
					leftMask = true
					if not self:tileBlocksLight(x - 1, y, true) then
						upMask = true
						downMask = true
					end
				end
		
				local downEdge = isEdgeVisible(x, y, "horizontal")
				if downEdge then
					downMask = true
					if not self:tileBlocksLight(x, y + 1, true) then
						rightMask = true
						leftMask = true
					end
				end
		
				right = right and rightMask
				up = up and upMask
				left = left and leftMask
				down = down and downMask
			end
	
			local num = tileType.boxDrawingNumber
			local boxCharacter
			if not (right and up and left and down and tileType.no4WayJunction) then
				boxCharacter = util.getBoxDrawingCharacter(
					right and num or 0,
					up and num or 0,
					left and num or 0,
					down and num or 0
				)
			end

			if boxCharacter then
				return boxCharacter, true
			else
				return tileType.character, false
			end
		else
			return tileType.character, false
		end
	end

	local function drawCharacterFramebuffer(framebufferX, framebufferY, character, foregroundColour, backgroundColour)
		assert(consts.cp437Map[character], "Invalid character " .. tostring(character))
		assert(consts.colourIds[foregroundColour], "Invalid foreground colour " .. tostring(foregroundColour))
		assert(consts.colourIds[backgroundColour], "Invalid background colour " .. tostring(backgroundColour))
		if
			0 <= framebufferX and framebufferX < self.framebufferWidth and
			0 <= framebufferY and framebufferY < self.framebufferHeight
		then
			local cell = framebuffer[framebufferX][framebufferY]
			cell.character = character
			cell.foregroundColour = foregroundColour
			cell.backgroundColour = backgroundColour
		end
	end
	local function drawStringFramebuffer(framebufferX, framebufferY, str, foregroundColour, backgroundColour)
		local x = 0
		local y = 0
		for _, code in utf8.codes(str) do
			local char = utf8.char(code)
			if char == "\n" then
				x = 0
				y = y + 1
				goto continue
			end
			drawCharacterFramebuffer(framebufferX + x, framebufferY + y, char, foregroundColour, backgroundColour)
			x = x + 1
		    ::continue::
		end
	end

	local announcementFlash = self.realTime % 3 < 1.5

	local function drawConsole(height)
		local y = self.framebufferHeight - 1 - height
		local rows = {}
		for i = #state.splitAnnouncements - (state.consoleHistoryScroll or 0), 1, -1 do
			local line = state.splitAnnouncements[i]
			table.insert(rows, 1, {
				text = line.text,
				colour = line.announcement.colour,
				isContinuedLine = line.isContinuedLine,
				isFirstOfTick = line.announcement.isFirstOfTick,
				isFirstAfterPlayerControlLost = line.announcement.isFirstAfterPlayerControlLost,
				wasUnread = self.state.unreadAnnouncementsOnHistoryOpen and self.state.unreadAnnouncementsOnHistoryOpen[line.announcement]
			})
			if #rows >= height then
				break
			end
		end
		for rowI, row in ipairs(rows) do
			local textI = 1
			local icon
			if row.isContinuedLine then
				icon = " "
			-- elseif row.isFirstAfterPlayerControlLost then
			-- 	icon = "•"
			elseif row.isFirstOfTick then
				icon = "∙"
			else
				icon = "·"
			end
			drawCharacterFramebuffer(
				1,
				y + rowI - 1,
				icon,
				row.wasUnread and (announcementFlash and "yellow" or "darkYellow") or "darkGrey",
				"black"
			)
			for _, code in utf8.codes(row.text) do
				local char = utf8.char(code)
				drawCharacterFramebuffer(
					2 + textI - 1,
					y + rowI - 1,
					char,
					row.colour,
					"black"
				)
				textI = textI + 1
			end
		end
	end

	if self.state.consoleHistoryMode then
		drawConsole(self.framebufferHeight - 2)
	end

	-- Draw borders
	local borderDouble = true
	local borderNum = borderDouble and 2 or 1
	local borderForeground = "lightGrey"
	local borderBackground = "darkGrey"
	local rectangles
	if self.state.consoleHistoryMode then
		rectangles = {
			{x = 0, y = 0, w = self.framebufferWidth, h = self.framebufferHeight}
		}
	else
		rectangles = {
			{x = 0, y = 0, w = self.viewportWidth + 2, h = self.viewportHeight + 2},
			{x = 0, y = self.viewportHeight + 1, w = self.consoleWidth + 2, h = self.consoleHeight + 2},
			{x = self.viewportWidth + 1, y = 0, w = self.framebufferWidth - self.viewportWidth - 1, h = self.framebufferHeight - self.consoleHeight - 1}
		}
	end
	local function isBorder(x, y)
		for _, rectangle in ipairs(rectangles) do
			local dx, dy = x - rectangle.x, y - rectangle.y
			if dx >= 0 and dy >= 0 and dx <= rectangle.w - 1 and dy <= rectangle.h - 1 then
				if not (dx > 0 and dy > 0 and dx < rectangle.w - 1 and dy < rectangle.h - 1) then
					return true
				end
			end
		end
		return false
	end
	for x = 0, self.framebufferWidth - 1 do
		for y = 0, self.framebufferHeight - 1 do
			if not isBorder(x, y) then
				goto continue
			end
			local character = util.getBoxDrawingCharacter(
				isBorder(x + 1, y) and borderNum or 0,
				isBorder(x, y - 1) and borderNum or 0,
				isBorder(x - 1, y) and borderNum or 0,
				isBorder(x, y + 1) and borderNum or 0
			)
			if character then
				drawCharacterFramebuffer(x, y, character, borderForeground, borderBackground)
			end
		    ::continue::
		end
	end
	if state.linesSincePlayerInControl > self.consoleHeight or state.unreadAnnouncementsWarn then
		local char = "↑"
		local col = announcementFlash and "yellow" or "darkYellow"
		drawStringFramebuffer(2, self.framebufferHeight - 1, char, col, "black")
		drawStringFramebuffer(self.framebufferWidth - 3, self.framebufferHeight - 1, char, col, "black")
	end
	if self.state.consoleHistoryMode then
		if #state.splitAnnouncements > 0 then
			local screenMax = self.framebufferHeight - 2
			local first = #state.splitAnnouncements - (state.consoleHistoryScroll or 0)
			local last = math.max(1, first - screenMax + 1)
			drawStringFramebuffer(2, 0, last .. "-" .. first .. "/" .. #self.state.splitAnnouncements, "lightGrey", "black")
		else
			drawStringFramebuffer(2, 0, "No announcements", "lightGrey", "black")
		end
		return
	end
	drawStringFramebuffer(self.state.consoleHistoryMode and self.framebufferWidth - 3 or self.viewportWidth + 1, self.state.consoleHistoryMode and 0 or (self.viewportHeight + 1), state.linesPrintedIndicator and "│" or "─", "lightGrey", "darkGrey") -- If re-printing the same message(s) over and over, this lets the player know that more were printed

	local function drawCharacterWorldToViewport(worldX, worldY, character, foregroundColour, backgroundColour)
		local viewportX = worldX - topLeftX
		local viewportY = worldY - topLeftY
		if
			0 <= viewportX and viewportX < self.viewportWidth and
			0 <= viewportY and viewportY < self.viewportHeight
		then
			drawCharacterFramebuffer(viewportX + viewportScreenX, viewportY + viewportScreenY, character, foregroundColour, backgroundColour)
		end
	end
	local function drawCharacterWorldToViewportVisibleOnly(worldX, worldY, character, foregroundColour, backgroundColour) -- Returns whether the character was drawn
		local viewportX = worldX - topLeftX
		local viewportY = worldY - topLeftY
		if
			0 <= viewportX and viewportX < self.viewportWidth and
			0 <= viewportY and viewportY < self.viewportHeight
		then
			local visibilityColumn = visibilityMap[viewportX]
			if not (visibilityColumn and visibilityColumn[viewportY]) then
				return false
			end
			drawCharacterFramebuffer(viewportX + viewportScreenX, viewportY + viewportScreenY, character, foregroundColour, backgroundColour)
			return true
		end
		return false
	end

	for viewportSpaceX = 0, self.viewportWidth - 1 do
		local visibilityColumn = visibilityMap[viewportSpaceX]
		local framebufferX = viewportSpaceX + viewportScreenX
		local column = framebuffer[framebufferX]
		for viewportSpaceY = 0, self.viewportHeight - 1 do
			if not visibilityColumn[viewportSpaceY] then
				goto continue
			end
			local framebufferY = viewportSpaceY + viewportScreenY
			local cell = column[framebufferY]

			local tileX, tileY = viewportSpaceX + topLeftX, viewportSpaceY + topLeftY
			local tile = self:getTile(tileX, tileY)

			if not tile then
				cell.character = " "
				cell.foregroundColour = "white"
				cell.backgroundColour = "black"
				goto continue
			end

			cell.backgroundColour = "black"

			local tileType = state.tileTypes[tile.type]
			cell.foregroundColour = state.materials[tile.material].colour
			cell.backgroundColour = state.tileTypes[tile.type].secondaryColour or "black"
			if tileType.darkenColour then
				local darker = consts.darkerColours[cell.foregroundColour]
				if darker then
					cell.foregroundColour = darker
				end
			end
			if tileType.secondaryColourDarkenedMaterial then
				local darker = consts.darkerColours[state.materials[tile.material].colour]
				if darker then
					cell.backgroundColour = darker
				end
			end
			local box
			cell.character, box = getTileCharacter(tileX, tileY)
			if tileType.swapColours and not (box and tileType.swapColoursSingleOnly) then
				cell.foregroundColour, cell.backgroundColour = cell.backgroundColour, cell.foregroundColour
			end
			if not tileType.ignoreSpatter then
				local largestSpatter
				if tile.spatter then
					for _, spatter in ipairs(tile.spatter) do
						if not largestSpatter or spatter.amount >= largestSpatter.amount then
							largestSpatter = spatter
						end
					end
				end
				if largestSpatter and largestSpatter.amount >= consts.spatterThreshold1 then
					local material = state.materials[largestSpatter.materialName]
					local matterState = material.matterState
					local noRecolour = false
					if tileType.solidity ~= "solid" and not (tile.liquid and matterState == "liquid") then
						local amountRank
						if largestSpatter.amount >= consts.spatterThreshold4 then
							amountRank = 4
						elseif largestSpatter.amount >= consts.spatterThreshold3 then
							amountRank = 3
						elseif largestSpatter.amount >= consts.spatterThreshold2 then
							amountRank = 2
						elseif largestSpatter.amount >= 1 then
							amountRank = 1
						end

						local set = material.spatterCharSet or matterState
						local spatterChar = consts.spatterCharacters[set][amountRank]
						if spatterChar then
							if type(spatterChar) == "table" then
								noRecolour = spatterChar.noRecolour

								spatterChar = spatterChar.char
							end
							if spatterChar then
								cell.character = spatterChar
							end
						end
					end

					if not noRecolour then
						if tileType.liquidSpatterColourInvert and matterState == "liquid" then
							cell.backgroundColour = material.colour
						else
							cell.foregroundColour = material.colour
						end
					end
				end
			end
			if tile.liquid then
				cell.character = "≈" -- What about a more full tile?
				cell.foregroundColour = state.materials[tile.liquid.material].colour
				cell.backgroundColour = "black"
			end

			::continue::
		end
	end

	local function getDoorDataDisplayTile(doorData)
		local dynamicDoorTileInfo = doorData.entity.itemData.itemType.dynamicDoorTileInfo
		if not dynamicDoorTileInfo then
			return nil
		end

		local closedNum = dynamicDoorTileInfo.closedLineNumber or 0
		local openNum = dynamicDoorTileInfo.openLineNumber or 0
		local closedOtherNum = dynamicDoorTileInfo.perpendicularLineNumberClosed or 0
		local openOtherNum = dynamicDoorTileInfo.perpendicularLineNumberOpen or 0
		local dontOpenRotate = dynamicDoorTileInfo.dontOpenRotate
		local alwaysRotation = dynamicDoorTileInfo.alwaysRotation
		local mirrorPerpendicular = dynamicDoorTileInfo.mirrorPerpendicular
		local mirrorPerpendicularOpenOnly = dynamicDoorTileInfo.mirrorPerpendicularOpenOnly

		local open = doorData.open

		local hinge = open and openNum or closedNum
		local opposite = open and openNum or closedNum
		local perpendicular1 = open and openOtherNum or closedOtherNum
		local perpendicular2 = mirrorPerpendicular and (not open or not mirrorPerpendicularOpenOnly) and perpendicular1 or 0

		local function cycle(n, a, b, c, d)
			n = n % 4
			for _=1, n do
				a, b, c, d = d, a, b, c
			end
			return a, b, c, d
		end

		local hingeSide = doorData.hinge

		-- For the sake of double doors opening the same way. NOTE: Could make doors open in the direction opposite to the interactor, with levers etc able to set what they do too
		-- if hingeSide == "up" then
		-- 	hingeSide = "down"
		-- elseif hingeSide == "left" then
		-- 	hingeSide = "right"
		-- end

		local cycleCount = hingeSide == "right" and 0 or hingeSide == "up" and 1 or hingeSide == "left" and 2 or hingeSide == "down" and 3 or 0
		if open and not dontOpenRotate then
			cycleCount = cycleCount - 1
		end
		cycleCount = cycleCount + (alwaysRotation or 0)

		local char = util.getBoxDrawingCharacter(cycle(cycleCount, hinge, perpendicular1, opposite, perpendicular2))
		return char
	end

	local indicatorTiles = {} -- To stop indicators from clashing
	local drawActionIndicators = self.realTime % 1.5 < 0.5
	local drawCursor = self.realTime % 0.5 < (commands.checkModifier("moveCursorMode") and 0.4 or 0.25)
	local drawJumpableTiles = self.realTime % 1 < 0.5 and commands.checkCommand("viewJumpReach")
	local drawEnemyAim = self.realTime % 0.75 < 0.375
	local drawEntityWarnings = (self.realTime + 0.1875) % 0.75 < 0.375
	local drawActionTime = false
	local function getOffsetSymbol(ox, oy)
		if ox == -1 then
			if oy == -1 then
				return "┌"
			elseif oy == 0 then
				return "<" 
			elseif oy == 1 then
				return "└"
			end
		elseif ox == 0 then
			if oy == -1 then
				return "^"
			elseif oy == 0 then
				return "*"
			elseif oy == 1 then
				return "v"
			end
		elseif ox == 1 then
			if oy == -1 then
				return "┐"
			elseif oy == 0 then
				return ">"
			elseif oy == 1 then
				return "┘"
			end
		end
	end
	local function drawIndicator(destX, destY, character, foreground, background)
		indicatorTiles[destX] = indicatorTiles[destX] or {}
		local current = indicatorTiles[destX][destY]
		local colour = foreground
		if current and (current.character ~= character or current.colour ~= colour or current.clashed) then
			character = "?"
			colour = "darkGrey"
			indicatorTiles[destX][destY] = {
				clashed = true,
				character = character,
				colour = colour
			}
		else
			indicatorTiles[destX][destY] = {
				clashed = false,
				character = character,
				colour = colour
			}
		end
		drawCharacterWorldToViewport(destX, destY, character, colour, "black")
	end
	local function shouldReplaceWithSwitchIndicator(entity)
		if state.suppressIncrementEntityDisplaysIndicator then
			return false
		end
		local x, y = entity.x, entity.y
		if state.tileEntityLists[x] and state.tileEntityLists[x][y] then
			if #state.tileEntityLists[x][y].all <= 1 then
				return false
			end
		end
		if state.incrementingEntityDisplays then
			return true
		end
		if state.incrementEntityDisplaysTimerLength - state.incrementEntityDisplaysTimer < state.incrementEntityDisplaysSwitchIndicatorTime then
			return true
		end
	end
	local entitiesToDrawVisible = {}
	for _, entity in ipairs(state.entitiesToDraw) do
		local viewportX = entity.x - topLeftX
		local viewportY = entity.y - topLeftY
		if
			0 <= viewportX and viewportX < self.viewportWidth and
			0 <= viewportY and viewportY < self.viewportHeight
		then
			local visibilityColumn = visibilityMap[viewportX]
			if not (visibilityColumn and visibilityColumn[viewportY]) then
				goto continue
			end
			entitiesToDrawVisible[#entitiesToDrawVisible+1] = entity
		end
	    ::continue::
	end
	local drawnEntities = {}
	for _, entity in ipairs(entitiesToDrawVisible) do
		if shouldReplaceWithSwitchIndicator(entity) then
			drawCharacterWorldToViewportVisibleOnly(entity.x, entity.y, "&", "darkGreen", "black")
			goto continue
		end

		if entity.entityType == "creature" then
			local foreground = getCreatureColour(entity)
			local background = entity.dead and (entity.creatureType.bloodMaterialName and state.materials[entity.creatureType.bloodMaterialName].colour or (foreground == "darkGrey" and "lightGrey" or "darkGrey")) or "black"
			drawnEntities[entity] = drawCharacterWorldToViewportVisibleOnly(entity.x, entity.y, entity.creatureType.tile, foreground, background)
			if
				drawEntityWarnings and entity ~= state.player and entity.actions[1] and
				(
					entity.actions[1].type == "shoot" or
					entity.actions[1].type == "mindAttack"
				)
			then
				drawIndicator(entity.x, entity.y, "!", "red", "black")
			end
		else
			local itemMaterial = state.materials[entity.itemData.material]
			local background = entity.itemData.itemType.secondaryColour or "black"
			local foreground = itemMaterial.colour
			if entity.itemData.itemType.swapColours and not (entity.itemData.itemType.swapColoursDoorState ~= nil and entity.itemData.itemType.swapColoursDoorState ~= not not entity.doorTile.doorData.open) then
				foreground, background = background, foreground
			end
			local tile = entity.itemData.itemType.tile
			local readMaterialTileField = entity.itemData.itemType.readMaterialTileField
			if readMaterialTileField then
				tile = itemMaterial[readMaterialTileField]
			end
			if entity.doorTile and entity.doorTile.doorData.open then
				tile = entity.itemData.itemType.openTile
			end
			if entity.doorTile and entity.doorTile.doorData then
				tile = getDoorDataDisplayTile(entity.doorTile.doorData) or tile
			end
			if entity.itemData.itemType.isButton and entity.itemData.pressed or entity.itemData.itemType.isLever and entity.itemData.active then
				tile = entity.itemData.itemType.activeTile
			end
			drawnEntities[entity] = drawCharacterWorldToViewportVisibleOnly(entity.x, entity.y, tile, foreground, background)
		end
	    ::continue::
	end

	for _, particle in ipairs(state.particles) do
		drawCharacterWorldToViewportVisibleOnly(particle.currentX, particle.currentY, particle.tile, particle.foregroundColour, particle.backgroundColour or "black")
	end
	for _, gib in ipairs(state.gibs) do
		-- Expect gibs without any flesh or blood to have been deleted
		local tile = gib.fleshAmount > 0 and gib.fleshTile or gib.bloodAmount > 10 and "•" or gib.bloodAmount >= 3 and "∙" or "·"
		local colour = state.materials[gib.fleshAmount > 0 and gib.fleshMaterial or gib.bloodMaterial].colour
		drawCharacterWorldToViewportVisibleOnly(gib.currentX, gib.currentY, tile, colour, "black")
	end
	for _, projectile in ipairs(state.projectiles) do
		if projectile.tile then
			drawCharacterWorldToViewportVisibleOnly(projectile.currentX, projectile.currentY, projectile.tile, projectile.colour, "black")
		end
	end
	for tile in pairs(state.map.explosionTiles) do
		local gradientValue = tile.explosionInfo.visual * #consts.explosionGradient / consts.explosionGradientMax
		local index = math.max(0, math.min(#consts.explosionGradient, math.floor(gradientValue + 0.5))) + 1
		local foregroundIndex = math.min(#consts.explosionGradient, index)
		local backgroundIndex = math.max(1, index - 1)
		local x, y = tile.x, tile.y
		local char = gradientValue % 1 >= 0.5 and "░" or "▒"
		if (foregroundIndex == 1 and backgroundIndex == 1) then
			char = "░"
			foregroundIndex = 2
		end
		drawCharacterWorldToViewportVisibleOnly(x, y, char, consts.explosionGradient[foregroundIndex], consts.explosionGradient[backgroundIndex])
	end

	for _, entity in ipairs(entitiesToDrawVisible) do
		if entity.entityType ~= "creature" then
			goto continue
		end
		if not (drawActionIndicators and drawnEntities[entity] and entity ~= state.player) then
			goto continue
		end
		local character, colour
		local action = entity.actions[1]
		if not action or action.type ~= "move" and action.type ~= "melee" then
			goto continue
		end
		local ox, oy = self:getDirectionOffset(action.direction)
		local destX, destY = entity.x + ox, entity.y + oy
		colour = action.type == "melee" and "red" or "green"
		if drawActionTime then
			local time = action.timer
			if time > 9 then
				character = "#"
			else
				character = tostring(time):sub(1, 1)
			end
		else
			character = getOffsetSymbol(ox, oy)
		end
		if not character then
			goto continue
		end
		drawIndicator(destX, destY, character, colour, "black")
	    ::continue::
	end
	local cursorEntity = self:getCursorEntity()
	if
		drawEnemyAim and
		cursorEntity and
		cursorEntity.entityType == "creature" and
		cursorEntity.actions[1] and
		cursorEntity.actions[1].type == "shoot"
	then
		local action = cursorEntity.actions[1]
		drawIndicator(action.relativeX + cursorEntity.x, action.relativeY + cursorEntity.y, "X", "red", "black")
	end

	if drawJumpableTiles then
		for viewportSpaceX = 0, self.viewportWidth - 1 do
			local visibilityColumn = visibilityMap[viewportSpaceX]
			local framebufferX = viewportSpaceX + viewportScreenX
			local column = framebuffer[framebufferX]
			for viewportSpaceY = 0, self.viewportHeight - 1 do
				if not visibilityColumn[viewportSpaceY] then
					goto continue
				end
				local framebufferY = viewportSpaceY + viewportScreenY
				local cell = column[framebufferY]

				local tileX, tileY = viewportSpaceX + topLeftX, viewportSpaceY + topLeftY

				if self:entityCanJumpToTile(state.player, tileX, tileY) then
					drawCharacterWorldToViewport(tileX, tileY, "J", "darkGreen", "black")
				end

				::continue::
			end
		end
	end

	if state.cursor then
		if drawCursor then
			-- Bad UX, too easy to move while trying to move cursor to see where you can jump to
			-- local jumpInfo = commands.checkCommand("moveAlternativeMode") and isTileVisible(state.cursor.x, state.cursor.y)
			-- local canReach =
			-- 	state.player and state.player.creatureType.maxJumpDistance and
			-- 	self:distance(state.player.x, state.player.y, state.cursor.x, state.cursor.y) <= state.player.creatureType.maxJumpDistance and
			-- 	self:hitscan(state.player.x, state.player.y, state.cursor.x, state.cursor.y, self.canEntitiesBeFlungThroughTile)
			-- local char = jumpInfo and (canReach and "J" or "N") or "X"
			local char = "X"
			drawCharacterWorldToViewport(state.cursor.x, state.cursor.y, char, (self:getCursorEntity() and state.cursor.lockedOn) and "cyan" or "yellow", "black")
		end
	end

	-- Console
	if not self.state.consoleHistoryMode then
		drawConsole(self.consoleHeight)
	end

	-- Status panel etc

	local statusX = self.viewportWidth + 2
	local statusY = 1
	local statusWidth = self.framebufferWidth - self.viewportWidth - 3
	local statusHeight = self.framebufferHeight - self.consoleHeight - 3

	-- Draw current status indicator
	local bed = state.sleepTimer or state.toCreditsTimer -- These actually cause the game to tick
	local none = not state.player
	local dead = state.player and state.player.dead
	local waiting = state.waiting or state.hadTickBecauseOfWaiting
	local acting = state.player and #state.player.actions > 0
	local ready = not none and not dead and not waiting and not acting
	local message, colour
	if bed then
		message, colour = "BED♥", "darkMagenta"
	elseif none then
		message, colour = "NONE", "darkYellow"
	elseif dead then -- TODO: Go here (instead of none) if gibbed or fallen down a pit?
		message, colour = "DEAD", "darkRed"
	elseif waiting then
		message, colour = "WAIT", "darkCyan"
	elseif ready then
		message, colour = "READ", "darkGreen"
	elseif acting then
		message, colour = "MOVE", "darkBlue"
	else
		message, colour = "????", "darkGrey"
	end
	drawStringFramebuffer(2, self.viewportHeight + 1, message, "lightGrey", "darkGrey") -- colour, "black")

	-- Draw bleeding indicator
	local noBlood = not state.player or not state.player.blood or state.player.dead
	if not noBlood then
		local message, colour = "═══════", "darkGrey"
		drawStringFramebuffer(statusX + statusWidth - utf8.len(message) - 1, 0, message, colour, "black")

		local bleeding = state.player.bleedingAmount > 0
		local bleedingOut, willLoseBlood = self:isEntityBleedingOut(state.player)
		local message, colour
		local shiftX = 0
		if bleedingOut then
			local flash = self.realTime % 1 < 0.5
			message, colour = "MORTAL!", flash and "magenta" or "darkMagenta" -- Mortal wound
		elseif willLoseBlood then
			message, colour = "BLEED", "red"
			shiftX = -1
		end
		if bleedingOut or willLoseBlood then
			drawStringFramebuffer(statusX + statusWidth - utf8.len(message) - 1 + shiftX, 0, message, colour, "black")
		end
	end

	local entityStatusHeight = 6
	local function drawEntityStatus(entity, title, yShift, noText)
		local rectangles = {
			{x = 0, y = yShift, w = statusWidth, h = 6},
			{x = 0, y = yShift, w = 3, h = 3}
		}
		local function isBorder(x, y)
			for _, rectangle in ipairs(rectangles) do
				local dx, dy = x - rectangle.x, y - rectangle.y
				if dx >= 0 and dy >= 0 and dx <= rectangle.w - 1 and dy <= rectangle.h - 1 then
					if not (dx > 0 and dy > 0 and dx < rectangle.w - 1 and dy < rectangle.h - 1) then
						return true
					end
				end
			end
			return false
		end
		local borderNum = 1
		for x = 0, statusWidth - 1 do
			for y = 0, statusHeight - 1 do
				if not isBorder(x, y) then
					goto continue
				end
				local character = util.getBoxDrawingCharacter(
					isBorder(x + 1, y) and borderNum or 0,
					isBorder(x, y - 1) and borderNum or 0,
					isBorder(x - 1, y) and borderNum or 0,
					isBorder(x, y + 1) and borderNum or 0
				)
				if character then
					drawCharacterFramebuffer(statusX + x, statusY + y, character, "white", "black")
				end
				::continue::
			end
		end
		local relation = state.player and entity and self:getTeamRelation(state.player.team, entity.team)
		local titleColour = relation and (relation == "friendly" and "green" or relation == "neutral" and "yellow" or relation == "enemy" and "red") or "lightGrey"
		if entity and entity.entityType == "item" then
			titleColour = "lightGrey"
		end
		if entity and entity.entityType == "creature" then
			drawCharacterFramebuffer(statusX + 1, statusY + 1 + yShift, entity.creatureType.tile, getCreatureColour(entity), "black")
		elseif entity and entity.entityType == "item" then
			local tile = entity.itemData.itemType.tile
			local readMaterialTileField = entity.itemData.itemType.readMaterialTileField
			if readMaterialTileField then
				tile = state.materials[entity.itemData.material][readMaterialTileField]
			end
			if entity.doorTile and entity.doorTile.doorData.open then
				tile = entity.itemData.itemType.openTile
			end
			if entity.doorTile and entity.doorTile.doorData then
				tile = getDoorDataDisplayTile(entity.doorTile.doorData) or tile
			end
			if entity.itemData.itemType.isButton and entity.itemData.pressed or entity.itemData.itemType.isLever and entity.itemData.active then
				tile = entity.itemData.itemType.activeTile
			end
			local swap = entity.itemData.itemType.swapColours and not (entity.itemData.itemType.swapColoursDoorState ~= nil and entity.itemData.itemType.swapColoursDoorState ~= not not entity.doorTile.doorData.open)
			drawCharacterFramebuffer(statusX + 1, statusY + 1 + yShift, tile, util.conditionalSwap(state.materials[entity.itemData.material].colour, entity.itemData.itemType.secondaryColour or "black", swap))
		end
		if not noText then
			drawStringFramebuffer(statusX + 3, statusY + yShift, title, titleColour, "black")
			if entity and entity.entityType == "creature" then
				drawStringFramebuffer(statusX + 3, statusY + 1 + yShift, util.capitalise(entity.creatureType.displayName, false), "lightGrey", "black")
				local healthInfo = entity.health .. "H"
				if entity.dead then
					healthInfo = "Dead"
				end
				if entity.blood then
					healthInfo = healthInfo .. "∙" .. entity.blood .. "B" .. "∙-" .. entity.bleedingAmount
				end
				drawStringFramebuffer(statusX + 3, statusY + 2 + yShift, healthInfo, "lightGrey", "black")
				local actionInfo
				local actionColour = "lightGrey"
				local action = entity.actions[1]
				if entity.flyingInfo then
					actionColour = "darkCyan"
					actionInfo = "Airborne"
					local direction = self:getNextProjectileStepDirection(entity.flyingInfo)
					local symbol = getOffsetSymbol(self:getDirectionOffset(direction))
					if symbol then
						actionInfo = actionInfo .. "∙" .. symbol
					end
				elseif not action then
					actionInfo = "No action"
				else
					if action.type == "shoot" or action.type == "melee" or action.type == "mindAttack" then
						actionColour = "red"
					else
						actionColour = "darkCyan"
					end
					local actionDisplayName = action.displayNameOverride or state.actionTypes[action.type].displayName
					actionInfo = util.capitalise(actionDisplayName)
					if action.type == "move" or action.type == "melee" then
						local symbol = getOffsetSymbol(self:getDirectionOffset(action.direction))
						if action.type == "melee" and action.charge then
							symbol = "Lunge" .. "∙" .. symbol
						end
						if symbol then
							actionInfo = actionInfo .. "∙" .. symbol
						end
					elseif action.type == "jump" then
						local targetX, targetY = action.relativeX + entity.x, action.relativeY + entity.y
						local flyingInfo = {
							startX = entity.x,
							startY = entity.y,
							targetX = targetX,
							targetY = targetY,
							range = math.min(entity.creatureType.maxJumpDistance, self:distance(entity.x, entity.y, targetX, targetY)),
							blockFunction = self.canEntitiesBeFlungThroughTile
						}
						self:initProjectileTrajectory(flyingInfo, entity.x, entity.y, targetX, targetY)

						local direction = self:getNextProjectileStepDirection(flyingInfo)
						local symbol = getOffsetSymbol(self:getDirectionOffset(direction))
						if symbol then
							actionInfo = actionInfo .. "∙" .. symbol
						end
					end
					actionInfo = actionInfo .. "∙" .. action.timer .. "T"
					if action.impedeLevel and action.impedeLevel > 0 then
						actionInfo = actionInfo .. "∙" .. action.impedeLevel .. "I"
					end
				end
				drawStringFramebuffer(statusX + 1, statusY + 3 + yShift, actionInfo, actionColour, "black")
				if self:getHeldItem(entity) then
					local itemName = util.capitalise(self:getHeldItem(entity).itemType.displayName, false)
					drawStringFramebuffer(statusX + 1, statusY + 4 + yShift, itemName, "lightGrey", "black")
				end
			elseif entity and entity.entityType == "item" then
				drawStringFramebuffer(statusX + 3, statusY + 1 + yShift, util.capitalise(entity.itemData.itemType.displayName, false), "lightGrey", "black")
				drawStringFramebuffer(statusX + 3, statusY + 2 + yShift, util.capitalise(state.materials[entity.itemData.material].displayName, false), "lightGrey", "black")
				local item = entity.itemData
				local itemType = item.itemType
				if itemType.isDoor then
					drawStringFramebuffer(statusX + 1, statusY + 3 + yShift, (entity.doorTile.doorData.open and "Open" or "Closed") .. (entity.doorTile.doorData.lockName and "∙Locked" or ""), "lightGrey", "black")
				elseif itemType.isLever and not (not item.active and itemType.inactiveHidden) then
					drawStringFramebuffer(statusX + 1, statusY + 3 + yShift, item.active and "Active" or "Inactive", "lightGrey", "black")
				elseif itemType.isButton then
					drawStringFramebuffer(statusX + 1, statusY + 3 + yShift, item.pressed and "Pressed" or "Not pressed", "lightGrey", "black")
				elseif itemType.isHealItem and not (item.itemType.healItemEndlessUse or item.itemType.healItemDeleteOnUse) then
					drawStringFramebuffer(statusX + 1, statusY + 3 + yShift, item.healingUsed and "Used" or "Unused", "lightGrey", "black")
				elseif itemType.wearable then
					local info = self:getTotalArmourInfo(item)
					local defence = info and info.defence or 0
					local durability = info and info.durability or 0
					local wear = item.armourWear or 0
					local damageMultiplier = self:getDefenceMultiplier(defence)
					if not item.itemType.noArmourDetails then
						drawStringFramebuffer(statusX + 1, statusY + 3 + yShift, defence .. " def∙" .. math.floor(damageMultiplier * 100 + 0.5) .. "% dmg", "lightGrey", "black")
						if not item.itemType.noArmourWear then
							drawStringFramebuffer(statusX + 1, statusY + 4 + yShift, "Wear: " .. wear .. "/" .. durability, "lightGrey", "black")
						end
					end
				elseif itemType.isGun then
					local gunStatus
					if itemType.energyWeapon then
						local energyStatus = item.storedEnergy >= item.itemType.energyPerShot
						local energyStatusLine =
							(item.shotCooldownTimer and "Working" or "Ready") ..
							"∙" ..
							"Energy "
						local energyStatusChar = energyStatus and "√" or "X"
						local energyStatusColour = energyStatus and "green" or "red"
						energyStatusColour = "lightGrey"
						drawCharacterFramebuffer(statusX + 1 + utf8.len(energyStatusLine), statusY + 3 + yShift, energyStatusChar, energyStatusColour, "black")
						gunStatus =
							energyStatusLine ..
							"\n" ..
							(item.storedEnergy .. "/" .. item.itemType.maxEnergy) ..
							(item.chargeState == "fromBattery" and "«" or item.chargeState == "toBattery" and "»" or "│") ..
							(item.insertedMagazine and ("C" .. item.insertedMagazine.storedEnergy .. "/" .. item.insertedMagazine.itemType.maxEnergy) or "No cell")
					elseif itemType.displayAsDoubleShotgun then
						local a, b = item.magazineData[1], item.magazineData[2]
						gunStatus =
							(a and (a.fired and "Fired" or "Live") or "Empty") .. "∙" .. (b and (b.fired and "Fired" or "Live") or "Empty") ..
							"∙" ..
							(item.actionOpen and "Open" or "Shut") ..
							"\n" ..
							(not item.cockedStates[1] and not item.cockedStates[2] and "Both uncocked" or (item.cockedStates[1] and "Cocked" or "Uncocked") .. "∙" .. (item.cockedStates[2] and "Cocked" or "Uncocked"))
					elseif itemType.displayAsRevolver then
						local current = self:getAmmoSelection()
						-- local nextRound = item.magazineData[#item.magazineData]
						local roundInfo = {}
						for i = 1, item.itemType.magazineCount do
							local round = item.magazineDataList[i][1]
							local roundChar = not round and "○" or not round.fired and "•" or "x"
							if i == current then
								roundInfo[i] = "→" .. roundChar
							else
								roundInfo[i] = roundChar
							end
						end
						gunStatus =
							-- (nextRound and (nextRound.fired and "Fired" or "Live") or "Empty") ..
							-- "∙" ..
							(item.shotCooldownTimer and "Working" or (item.itemType.noCocking and "Ready" or (item.cocked and "Cocked" or "Uncocked"))) .. "\n" ..
							(item.actionOpen and "Open" or "Shut") ..
							"∙" ..
							table.concat(roundInfo)
					else
						local magazineItem = item.magazineData and item or item.insertedMagazine or nil -- The gun itself, an inserted magazine, or nothing
						local nextRound = item.itemType.noChamber and magazineItem and magazineItem.magazineData[#magazineItem.magazineData] or item.chamberedRound
						gunStatus =
							(nextRound and (nextRound.fired and "Fired" or "Live") or "Empty") ..
							"∙" ..
							(item.shotCooldownTimer and "Working" or (item.itemType.noCocking and "Ready" or (item.cocked and "Cocked" or "Uncocked"))) ..
							"\n" ..
							(
								item.itemType.alteredMagazineUse == "selectWholeMag" and (
									"Mags: " ..
									(item.selectedMagazine == 1 and "→" or "") .. #item.magazineDataList[1] .. "/" .. item.itemType.magazineCapacity ..
									(#item.magazineDataList >= 2 and (
										" " ..
										(item.selectedMagazine == 2 and "→" or "") .. #item.magazineDataList[2] .. "/" .. item.itemType.magazineCapacity
									) or "")
								) or item.itemType.alteredMagazineUse == "ignore" and (
									item.itemType.breakAction and (item.actionOpen and "Open" or "Shut") or ""
								) or (
									magazineItem and (
										"Magazine: " .. #magazineItem.magazineData .. "/" .. magazineItem.itemType.magazineCapacity
									) or "No magazine"
								)
							)
					end
					drawStringFramebuffer(statusX + 1, statusY + 3 + yShift, gunStatus, "lightGrey", "black")
				elseif itemType.energyBattery then
					local cellStatus = "Energy: " .. item.storedEnergy .. "/" .. item.itemType.maxEnergy
					drawStringFramebuffer(statusX + 1, statusY + 3 + yShift, cellStatus, "lightGrey", "black")
				elseif itemType.magazine then -- Would have gone into the block above if it was a gun with its own magazine data
					local magazineStatus = "Magazine: " .. #item.magazineData .. "/" .. item.itemType.magazineCapacity
					drawStringFramebuffer(statusX + 1, statusY + 3 + yShift, magazineStatus, "lightGrey", "black")
				elseif itemType.isAmmo then
					local ammoStatus = item.fired and "Fired" or "Live"
					drawStringFramebuffer(statusX + 1, statusY + 3 + yShift, ammoStatus, "lightGrey", "black")
				end
			end
		end
	end

	local inventoryHeight = 7
	local function drawInventory(wornItemMode)
		local indent = wornItemMode and 5 or 2
		local rectangles = {}
		for x = 0, 2 do
			for y = 0, 2 do
				rectangles[#rectangles+1] = {x = x * 4 + indent, y = y * 2 + 2 * (entityStatusHeight + 1), w = 5, h = 3}
			end
		end
		local function isBorder(x, y)
			for _, rectangle in ipairs(rectangles) do
				local dx, dy = x - rectangle.x, y - rectangle.y
				if dx >= 0 and dy >= 0 and dx <= rectangle.w - 1 and dy <= rectangle.h - 1 then
					if not (dx > 0 and dy > 0 and dx < rectangle.w - 1 and dy < rectangle.h - 1) then
						return true
					end
				end
			end
			return false
		end
		local borderNum = 1
		for x = 0, statusWidth - 1 do
			for y = 0, statusHeight - 1 do
				if not isBorder(x, y) then
					goto continue
				end
				local character = util.getBoxDrawingCharacter(
					isBorder(x + 1, y) and borderNum or 0,
					isBorder(x, y - 1) and borderNum or 0,
					isBorder(x - 1, y) and borderNum or 0,
					isBorder(x, y + 1) and borderNum or 0
				)
				if character then
					drawCharacterFramebuffer(statusX + x, statusY + y, character, "white", "black")
				end
				::continue::
			end
		end
		drawStringFramebuffer(statusX + 2 + indent, 2 * (entityStatusHeight + 1) + 1, "INVENTORY", "lightGrey", "black")
		if state.player and state.player.inventory then
			for i, slot in ipairs(state.player.inventory) do
				local x = statusX + (i - 1) % 3 * 4 + 2 + indent
				local y = 2 * (entityStatusHeight + 1) + 2 + math.floor((i - 1) / 3) * 2
				local isSelectedSlot = i == state.player.inventory.selectedSlot
				drawCharacterFramebuffer(x - 1, y, tostring(i), isSelectedSlot and "lightGrey" or "darkGrey", "black")
				if isSelectedSlot then
					-- drawCharacterFramebuffer(x - 1, y, "►", "lightGrey", "black")

					local n = 2
					drawCharacterFramebuffer(x - 2, y, util.getBoxDrawingCharacter(n, 1, 0, 1), "white", "black")
					drawCharacterFramebuffer(x + 2, y, util.getBoxDrawingCharacter(0, 1, n, 1), "white", "black")
				end
				if slot.item then
					local tile = slot.item.itemType.tile
					local readMaterialTileField = slot.item.itemType.readMaterialTileField
					if readMaterialTileField then
						tile = state.materials[slot.item.material][readMaterialTileField]
					end
					if slot.item.itemType.isButton and slot.item.pressed or slot.item.itemType.isLever and slot.item.active then
						tile = slot.item.itemType.activeTile
					end
					drawCharacterFramebuffer(x, y, tile, util.conditionalSwap(state.materials[slot.item.material].colour, slot.item.itemType.secondaryColour or "black", slot.item.itemType.swapColours))
					if slot.item.itemType.stackable then
						local num = self:getSlotStackSize(state.player, i)
						local str
						if num > 9 then
							-- Not supposed to happen
							str = "+"
						else
							str = tostring(num)
						end
						drawCharacterFramebuffer(x + 1, y, str, "lightGrey", "black")
					end
				end
			end
		end
	end

	drawEntityStatus(state.player and not state.player.dead and state.player or nil, "YOU", 0)
	local entity = self:getCursorEntity()
	drawEntityStatus(state.player and self:getHeldItem(state.player) and {entityType = "item", itemData = self:getHeldItem(state.player)} or nil, "POSSESSION", inventoryHeight) -- HACK
	if state.player and state.player.currentWornItem then
		if commands.checkModifier("changeWornItemMode") then
			drawInventory(true) -- Gets obscured. We just wanted the box

			local x = statusX + 1
			local y = inventoryHeight * 2 + 2

			-- Clear anything that might remain in gaps
			for x = statusX, statusX + statusWidth - 1 do
				for y = y, y + 4 do
					drawCharacterFramebuffer(x, y, " ", "black", "black")
				end
			end

			if state.player.inventory then
				-- local dropString = "»" -- "Can doff to"
				local dropString = ""
				-- for slotNumber, slot in ipairs(state.player.inventory) do
				for slotNumber = 1, 9 do
					local slot = state.player.inventory[slotNumber]
					local append
					if not slot then
						append = "·"
					elseif
						not slot.item or
						(
							self:isItemStackable(slot.item, state.player.currentWornItem) and
							self:getSlotStackSize(entity, slotNumber) < self:getMaxStackSize(slot.item)
						)
					then
						append = slotNumber
					else
						append = "∙"
					end
					dropString = dropString .. append
				end

				drawStringFramebuffer(x + statusWidth - utf8.len(dropString) - 3, y + 5, dropString, "darkGrey", "black") -- Can always doff armour to slot 0 (ground); being explicit would take more room when this was intended to be subtle
			end
			drawEntityStatus({entityType = "item", itemData = state.player.currentWornItem} or nil, "ARMOUR", inventoryHeight * 2) -- HACK
		else
			drawEntityStatus({entityType = "item", itemData = state.player.currentWornItem} or nil, nil, inventoryHeight * 2, true) -- HACK
			for x = statusX + 5, statusX + statusWidth - 1 do
				for y = inventoryHeight * 2, inventoryHeight * 2 + 6 do
					drawCharacterFramebuffer(x, y, " ", "black", "black")
				end
			end
			drawInventory(true)

			local info = self:getTotalArmourInfo(state.player.currentWornItem)
			local defence = info and info.defence or 0
			local durability = info and info.durability or 0
			local wear = state.player.currentWornItem.armourWear or 0
			local damageMultiplier = self:getDefenceMultiplier(defence)
			local noWear = state.player.currentWornItem.itemType.noArmourWear

			local x = statusX + 1
			local y = inventoryHeight * 2 + 2

			-- drawStringFramebuffer(x + 2, y, tostring(wear), "lightGrey", "black")
			-- drawStringFramebuffer(x + 2, y + 1, tostring(durability), "lightGrey", "black")
			-- drawStringFramebuffer(x, y + 2, tostring(defence), "lightGrey", "black")
			-- drawStringFramebuffer(x, y + 3, math.floor(damageMultiplier * 100 + 0.5) .. "%", "lightGrey", "black")

			-- drawStringFramebuffer(x + 2, y, tostring(math.floor(damageMultiplier * 100 + 0.5)), "lightGrey", "black")
			-- drawStringFramebuffer(x + 2, y + 1, "%D", "lightGrey", "black") -- "% of incoming damage to be taken"
			-- drawStringFramebuffer(x, y + 2, wear .. "/", "lightGrey", "black")
			-- drawStringFramebuffer(x, y + 3, " " .. durability, "lightGrey", "black")

			-- drawStringFramebuffer(x + 2, y, tostring(wear), "lightGrey", "black")
			-- drawStringFramebuffer(x + 2, y + 1, tostring(durability), "lightGrey", "black")
			-- -- drawStringFramebuffer(x, y + 2, tostring(defence), "lightGrey", "black")
			-- drawStringFramebuffer(x, y + 2, math.floor(damageMultiplier * 100 + 0.5) .. "%", "lightGrey", "black")
			-- -- drawStringFramebuffer(x, y + 3, "WORN", "lightGrey", "black")

			local damageMultiplierS = string.format("%.2f", damageMultiplier)
			local damageMultiplierS1 = damageMultiplierS:sub(1, 2)
			local damageMultiplierS2 = damageMultiplierS:sub(3, 4)
			drawStringFramebuffer(x + 2, y, damageMultiplierS1, "lightGrey", "black")
			drawStringFramebuffer(x + 2, y + 1, damageMultiplierS2, "lightGrey", "black")
			if not noWear then
				drawStringFramebuffer(x, y + 2, wear .. "/", "lightGrey", "black")
				drawStringFramebuffer(x, y + 3, tostring(durability), "lightGrey", "black")
			end
		end
	else
		drawInventory(false)
	end
	drawEntityStatus(entity, "TARGET", inventoryHeight + 1 + 2 * (entityStatusHeight + 1))

	local yShift = inventoryHeight + 1 + 3 * (entityStatusHeight + 1)
	local rectangles = {
		{x = 0, y = yShift, w = statusWidth, h = 6},
		{x = 0, y = yShift, w = 3, h = 3}
	}
	local function isBorder(x, y)
		for _, rectangle in ipairs(rectangles) do
			local dx, dy = x - rectangle.x, y - rectangle.y
			if dx >= 0 and dy >= 0 and dx <= rectangle.w - 1 and dy <= rectangle.h - 1 then
				if not (dx > 0 and dy > 0 and dx < rectangle.w - 1 and dy < rectangle.h - 1) then
					return true
				end
			end
		end
		return false
	end
	local borderNum = 1
	for x = 0, statusWidth - 1 do
		for y = 0, statusHeight - 1 do
			if not isBorder(x, y) then
				goto continue
			end
			local character = util.getBoxDrawingCharacter(
				isBorder(x + 1, y) and borderNum or 0,
				isBorder(x, y - 1) and borderNum or 0,
				isBorder(x - 1, y) and borderNum or 0,
				isBorder(x, y + 1) and borderNum or 0
			)
			if character then
				drawCharacterFramebuffer(statusX + x, statusY + y, character, "white", "black")
			end
			::continue::
		end
	end
	drawStringFramebuffer(statusX + 3, statusY + yShift, "TILE", "lightGrey", "black")
	if state.cursor and state.player and self:entityCanSeeTile(state.player, state.cursor.x, state.cursor.y) then
		local tile = state.cursor and self:getTile(state.cursor.x, state.cursor.y)
		if tile then
			local material = state.materials[tile.material]
			if tile.type then
				local str = util.capitalise(state.tileTypes[tile.type].displayName, false)
				if tile.liquid then
					str = str .. " & " .. state.materials[tile.liquid.material].displayName
				end
				drawStringFramebuffer(statusX + 3, statusY + yShift + 1, str, "lightGrey", "black")
			end
			if material then
				drawStringFramebuffer(statusX + 3, statusY + yShift + 2, util.capitalise(material.displayName, false), "lightGrey", "black")
			end
			if tile.type and material then
				local foreground, background = material.colour, state.tileTypes[tile.type].secondaryColour or "black"
				local char, box = getTileCharacter(tile.x, tile.y)
				if state.tileTypes[tile.type].swapColours and not (box and state.tileTypes[tile.type].swapColoursSingleOnly) then
					foreground, background = background, foreground
				end
				drawCharacterFramebuffer(statusX + 1, yShift + statusY + 1, char, foreground, background)
			end
			local largestSpatter
			if tile.spatter then
				for _, spatter in ipairs(tile.spatter) do
					if not largestSpatter or spatter.amount >= largestSpatter.amount then
						largestSpatter = spatter
					end
				end
			end
			local entityList = self:getCursorEntitySelectionList()
			if entityList and #entityList > 0 then
				local selectedEntityIndex
				local selectedEntity = self:getCursorEntity()
				if selectedEntity then
					selectedEntityIndex = self:getSelectedEntityListIndex()
					assert(selectedEntityIndex, "Selected cursor entity is not in the list of currently selectable entities")
					drawCharacterFramebuffer(statusX + 5, statusY + yShift + 3, "►", state.cursor.lockedOn and "cyan" or "yellow", "black")
				end
				local function drawEntitySymbol(entity, x, y)
					local character, colour, swap, background
					if entity.entityType == "creature" then
						character = entity.creatureType.tile
						colour = getCreatureColour(entity)
					elseif entity.entityType == "item" then
						character = entity.itemData.itemType.tile
						local readMaterialTileField = entity.itemData.itemType.readMaterialTileField
						if readMaterialTileField then
							character = state.materials[entity.itemData.material][readMaterialTileField]
						end
						if entity.doorTile and entity.doorTile.doorData.open then
							character = entity.itemData.itemType.openTile
						end
						if entity.doorTile and entity.doorTile.doorData then
							character = getDoorDataDisplayTile(entity.doorTile.doorData) or character
						end
						if entity.itemData.itemType.isButton and entity.itemData.pressed or entity.itemData.itemType.isLever and entity.itemData.active then
							character = entity.itemData.itemType.activeTile
						end
						colour = state.materials[entity.itemData.material].colour
						background = entity.itemData.itemType.secondaryColour
						swap = entity.itemData.itemType.swapColours and not (entity.itemData.itemType.swapColoursDoorState ~= nil and entity.itemData.itemType.swapColoursDoorState ~= not not entity.doorTile.doorData.open)
					end
					drawCharacterFramebuffer(x, y, character, util.conditionalSwap(colour, background or "black", swap))
				end
				local zeroX = statusX + 6
				for i, entity in ipairs(entityList) do
					local relative = i - (selectedEntityIndex or 1)
					local separation = relative < 0 and -2 or relative > 0 and 1 or 0
					local drawX = zeroX + relative + separation
					if drawX > statusX + 1 and drawX < statusX + 10 then
						drawEntitySymbol(entity, drawX, statusY + yShift + 3)
					end
				end
				drawCharacterFramebuffer(statusX + 1, statusY + yShift + 3, "[", "darkGrey", "black")
				drawCharacterFramebuffer(statusX + 10, statusY + yShift + 3, "]", "darkGrey", "black")
				drawStringFramebuffer(statusX + 12, statusY + yShift + 3, (selectedEntityIndex and (
					string.format("%2s", selectedEntityIndex)
				) or "--"), "lightGrey", "black")
				drawStringFramebuffer(statusX + 14, statusY + yShift + 3, "/" .. #entityList, "lightGrey", "black")
			else
				drawStringFramebuffer(statusX + 1, statusY + yShift + 3, "No targets", "lightGrey", "black")
			end
			if largestSpatter then
				local material = state.materials[largestSpatter.materialName]
				local str = util.capitalise(material.displayName) .. "∙" .. largestSpatter.amount
				drawStringFramebuffer(statusX + 1, statusY + yShift + 4, str, "lightGrey", "black")
				if #tile.spatter > 1 then
					drawCharacterFramebuffer(statusX + statusWidth - 2, statusY + yShift + 4, "+", "lightGrey", "black")
				end
			else
				-- drawStringFramebuffer(statusX + 1, statusY + yShift + 4, "No spatter", "lightGrey", "black")
			end
		end
	end

	if self.drawTickTimes then
		for i, time in ipairs(self.tickTimes) do
			local x = (i - 1) * 4
			local proportion = time / consts.fixedUpdateTickLength
			local colour = proportion >= 0.5 and "red" or proportion > 0.25 and "yellow" or "green"
			if i < #self.tickTimes then
				colour = consts.darkerColours[colour]
			end
			drawStringFramebuffer(x, 0, string.format("%3s", math.floor(proportion * 100)), colour, "black")
		end
	end
end

function game:newFramebuffer()
	local framebuffer = {}
	for x = 0, self.framebufferWidth - 1 do
		local column = {}
		framebuffer[x] = column
		for y = 0, self.framebufferHeight - 1 do
			local cell = {
				character = " ",
				foregroundColour = "white",
				backgroundColour = "black"
			}
			column[y] = cell
		end
	end
	return framebuffer
end

function game:drawFramebufferText(framebuffer)
	-- Copied
	local function drawCharacterFramebuffer(framebufferX, framebufferY, character, foregroundColour, backgroundColour)
		assert(consts.cp437Map[character], "Invalid character " .. tostring(character))
		assert(consts.colourIds[foregroundColour], "Invalid foreground colour " .. tostring(foregroundColour))
		assert(consts.colourIds[backgroundColour], "Invalid background colour " .. tostring(backgroundColour))
		if
			0 <= framebufferX and framebufferX < self.framebufferWidth and
			0 <= framebufferY and framebufferY < self.framebufferHeight
		then
			local cell = framebuffer[framebufferX][framebufferY]
			cell.character = character
			cell.foregroundColour = foregroundColour
			cell.backgroundColour = backgroundColour
		end
	end
	local function drawStringFramebufferColourMapFunction(framebufferX, framebufferY, str)
		local x = 0
		local y = 0
		for _, code in utf8.codes(str) do
			local char = utf8.char(code)
			if char == "\n" then
				x = 0
				y = y + 1
				goto continue
			end
			drawCharacterFramebuffer(framebufferX + x, framebufferY + y, char, self.textInfo.getColour(framebufferX + x, framebufferY + y))
			x = x + 1
		    ::continue::
		end
	end

	drawStringFramebufferColourMapFunction(0, 0, self.textInfo.text)
end

local function getMenuNoise(x, y, time, brightness)
	local dampen = love.math.noise(x / 6, time * 1) * 0.3 + 0.6
	local noise
	do
		local time = time / 3
		noise =
			love.math.noise(x / 10, time + y / 10 / 2, time * 0.5, 0) * 0.75 +
			love.math.noise(x / 5, time * 8 + y / 5, time * 4, 10) * 0.25 +
			(love.math.noise(x / 4, time * 5 + y / 4, time * 5, 20) * 2 - 1) * 0.4
	end
	noise = math.max(0, math.min(1, noise)) * dampen
	if brightness <= 0.5 then
		noise = noise * brightness * 2
	else
		noise = 1 - (1 - noise) * (1 - brightness) * 2
	end
	return noise
end

function game:drawFramebufferTitle(framebuffer)
	-- Copied...
	local function drawCharacterFramebuffer(framebufferX, framebufferY, character, foregroundColour, backgroundColour)
		assert(consts.cp437Map[character], "Invalid character " .. tostring(character))
		assert(consts.colourIds[foregroundColour], "Invalid foreground colour " .. tostring(foregroundColour))
		assert(consts.colourIds[backgroundColour], "Invalid background colour " .. tostring(backgroundColour))
		if
			0 <= framebufferX and framebufferX < self.framebufferWidth and
			0 <= framebufferY and framebufferY < self.framebufferHeight
		then
			local cell = framebuffer[framebufferX][framebufferY]
			cell.character = character
			cell.foregroundColour = foregroundColour
			cell.backgroundColour = backgroundColour
		end
	end
	local function drawStringFramebuffer(framebufferX, framebufferY, str, foregroundColour, backgroundColour)
		local x = 0
		local y = 0
		for _, code in utf8.codes(str) do
			local char = utf8.char(code)
			if char == "\n" then
				x = 0
				y = y + 1
				goto continue
			end
			drawCharacterFramebuffer(framebufferX + x, framebufferY + y, char, foregroundColour, backgroundColour)
			x = x + 1
		    ::continue::
		end
	end

	local info = self.titleInfo
	local time = info.time
	local sine = math.sin(time / 2)
	-- local brightness = sine ^ 8 * util.sign(sine) * 0.5 + 0.5
	local brightness = 0.5
	-- local p = 1
	-- local brightness = 0.5 * (time < info.fireStartTime and (1 + (0.5 + 0.5 * math.cos(time * 0.5 * consts.tau / info.fireStartTime)) ^ p) or 1)
	local gradient = {"black", "darkRed", "red", "darkGrey", "lightGrey", "white"}
	for x = 0, self.framebufferWidth - 1 do
		for y = 0, self.framebufferHeight - 1 do
			local noise = getMenuNoise(x, y, time, brightness)

			local gradientSelector = 1 - y / self.framebufferHeight / math.max(0.01, noise * 1.5)
			gradientSelector = gradientSelector * #gradient
			gradientSelector = math.floor(gradientSelector)
			gradientSelector = math.min(#gradient - 1, math.max(0, gradientSelector))
			gradientSelector = gradientSelector + 1
			local darker = gradient[gradientSelector]
			local lighter = gradient[math.max(1, gradientSelector - 1)]
			local swap = noise > 0.5
			drawCharacterFramebuffer(x, y, swap and "░" or "▓", util.conditionalSwap(lighter, darker, swap))
		end
	end

	local titleY = self.framebufferHeight - 1 - 5
	for x = 0, self.framebufferWidth - 1 do
		for y = titleY, self.framebufferHeight - 1 do
			drawStringFramebuffer(x, y, " ", "black", "black")
		end
	end

	if time > info.drawTitleTime then
		local str = "M I S T R A U M A T I S M"
		local len = #str
		local x = (self.framebufferWidth - len) / 2
		x = math.floor(x)
		drawStringFramebuffer(x, titleY, str, "white", "black")
	end
end

local generator = love.math.newRandomGenerator()
function game:drawFramebufferLevelSelect(framebuffer)
	-- Copied...
	local function drawCharacterFramebuffer(framebufferX, framebufferY, character, foregroundColour, backgroundColour)
		assert(consts.cp437Map[character], "Invalid character " .. tostring(character))
		assert(consts.colourIds[foregroundColour], "Invalid foreground colour " .. tostring(foregroundColour))
		assert(consts.colourIds[backgroundColour], "Invalid background colour " .. tostring(backgroundColour))
		if
			0 <= framebufferX and framebufferX < self.framebufferWidth and
			0 <= framebufferY and framebufferY < self.framebufferHeight
		then
			local cell = framebuffer[framebufferX][framebufferY]
			cell.character = character
			cell.foregroundColour = foregroundColour
			cell.backgroundColour = backgroundColour
		end
	end
	local function drawStringFramebuffer(framebufferX, framebufferY, str, foregroundColour, backgroundColour)
		local x = 0
		local y = 0
		for _, code in utf8.codes(str) do
			local char = utf8.char(code)
			if char == "\n" then
				x = 0
				y = y + 1
				goto continue
			end
			drawCharacterFramebuffer(framebufferX + x, framebufferY + y, char, foregroundColour, backgroundColour)
			x = x + 1
		    ::continue::
		end
	end
	local time = self.levelSelectInfo.time
	-- local temporalBlockiness = 1
	-- local seed = math.floor(time / temporalBlockiness)
	local seed = love.math.random(0, 2 ^ 32 - 1)
	generator:setSeed(seed)
	for x = 0, self.framebufferWidth - 1 do
		for y = 0, self.framebufferHeight - 1 do
			local a = (x + y) % 4 == 0
			local b = (-x + y) % 4 == 1
			local noise = getMenuNoise(x, y, time, 0.5)
			noise = noise * 1.5
			local threshold = 0.25
			local lower = 0.05
			local rand = generator:random()
			local col = noise > 0.9 and "white" or noise > 0.8 and "lightGrey" or noise > threshold and "darkGrey" or (
				not self.levelSelectInfo.flickerIntroEnabled and "black" or (
					rand * (threshold - lower) + lower < noise and
					"darkGrey" or
					"black"
				)
			)
			if a == b then
				drawCharacterFramebuffer(x, y, "░", col, "black")
			else
				drawCharacterFramebuffer(x, y, "▓", "black", col)
			end
		end
	end

	local map = self.levelSelectInfo.tendrils
	local tendrilMapOffsetX = math.floor((self.framebufferWidth - map.width) / 2)
	local tendrilMapOffsetY = 0
	for x = 0, map.width - 1 do
		for y = 0, map.height - 1 do
			if map[x][y].walkedBy then
				local step = map[x][y].step
				local lit = step == self.levelSelectInfo.currentTendrilStep -- or step == 2 * self.levelSelectInfo.currentTendrilStep
				local colour = lit and "cyan" or "darkCyan"
				local a,b,c,d = unpack(map[x][y].edges)
				local tile = util.getBoxDrawingCharacter(a,b,c,d)
				if (a == 2 or b == 2 or c == 2 or d == 2) and not tile then
					a = a == 2 and 1 or a
					b = b == 2 and 1 or b
					c = c == 2 and 1 or c
					d = d == 2 and 1 or d
					tile = util.getBoxDrawingCharacter(a,b,c,d)
					tile = tile or "∙"
				elseif not tile then
					tile = tile or "·"
				end
				drawCharacterFramebuffer(x + tendrilMapOffsetX, y + tendrilMapOffsetY, tile, colour, "black")
			end
		end
	end

	local title = "MISTRAUMATISM"
	local line1 = "This game is not an act of nihilism."
	local line2 = "It vehemently opposes nihilism in any form."
	local colour = "darkCyan"
	if self:doAltPlayerCreatureTypeMode() then
		colour = "red"
		line1 = "You will play as a noble werewolf."
		line2 = "You are a romantic who will crush nihilism."
	end

	local len = #title
	local xt = (self.framebufferWidth - len) / 2
	xt = math.floor(xt)

	local len = #line1
	local x = (self.framebufferWidth - len) / 2
	x = math.floor(x)

	local len = #line2
	local x2 = (self.framebufferWidth - len) / 2
	x2 = math.floor(x2)

	generator:setSeed(0)
	local tlx, tly = 4, 41
	local brx, bry = 51, 46
	for x = 4, 51 do
		for y = 41, 46 do
			-- local rand = generator:random()
			local rand = 1
			drawCharacterFramebuffer(x, y, "▒", rand < 0.1 and "darkGrey" or "black", "black")
		end
	end
	for x = tlx, brx do
		for y = 0, 1 do
			drawCharacterFramebuffer(x, y == 0 and tly or bry, "=", "darkGrey", "black")
		end
	end
	drawStringFramebuffer(x, 43, line1, colour, "black")
	drawStringFramebuffer(x2, 44, line2, colour, "black")
	drawStringFramebuffer(xt, 9, title, "cyan", "black")

	local x = 12
	local y = 22
	local w = self.framebufferWidth - 2 * x - 1
	local h = 2 * #self.levelSelectInfo.levelNames + 2
	local function isBorder(x_, y_)
		if x == x_ or x+w==x_ then
			return true
		end
		if y == y_ or y+h==y_ then
			return true
		end
		return false
	end
	local borderNum = 2
	for x = x, x + w do
		for y = y, y + h do
			drawCharacterFramebuffer(x, y, " ", "black", "darkGrey")

			if not isBorder(x, y) then
				goto continue
			end
			local character = util.getBoxDrawingCharacter(
				isBorder(x + 1, y) and borderNum or 0,
				isBorder(x, y - 1) and borderNum or 0,
				isBorder(x - 1, y) and borderNum or 0,
				isBorder(x, y + 1) and borderNum or 0
			)
			if character then
				drawCharacterFramebuffer(x, y, character, "lightGrey", "black")
			end
		    ::continue::
		end
	end
	for i, levelName in ipairs(self.levelSelectInfo.levelNames) do
		local y = y + (i - 1) * 2 + 2
		local selected = i == self.levelSelectInfo.selector
		local colour = selected and "white" or "lightGrey"
		drawStringFramebuffer(x + 4, y, levelName, colour, "darkGrey")
		if selected then
			drawCharacterFramebuffer(x + 2, y, "►", colour, "darkGrey")
		end
	end
	drawStringFramebuffer(x + 9, y, "STAGE SELECT", "lightGrey", "darkGrey")
	if self.levelSelectInfo.selector == 1 then
		drawStringFramebuffer(x + 4, y + h, " Intro text flicker: " .. (self.levelSelectInfo.flickerIntroEnabled and "√" or "x") .. " ", "white", "darkGrey")
	end
end

function game:drawFramebufferMenu(framebuffer)
	-- Copied...
	local function drawCharacterFramebuffer(framebufferX, framebufferY, character, foregroundColour, backgroundColour)
		assert(consts.cp437Map[character], "Invalid character " .. tostring(character))
		assert(consts.colourIds[foregroundColour], "Invalid foreground colour " .. tostring(foregroundColour))
		assert(consts.colourIds[backgroundColour], "Invalid background colour " .. tostring(backgroundColour))
		if
			0 <= framebufferX and framebufferX < self.framebufferWidth and
			0 <= framebufferY and framebufferY < self.framebufferHeight
		then
			local cell = framebuffer[framebufferX][framebufferY]
			cell.character = character
			cell.foregroundColour = foregroundColour
			cell.backgroundColour = backgroundColour
		end
	end
	local function drawStringFramebuffer(framebufferX, framebufferY, str, foregroundColour, backgroundColour)
		local x = 0
		local y = 0
		for _, code in utf8.codes(str) do
			local char = utf8.char(code)
			if char == "\n" then
				x = 0
				y = y + 1
				goto continue
			end
			drawCharacterFramebuffer(framebufferX + x, framebufferY + y, char, foregroundColour, backgroundColour)
			x = x + 1
		    ::continue::
		end
	end

	local function box(x, y, width, height)
		local rectangles = {
			{x = x, y = y, w = width, h = height}
		}
		local function isBorder(x, y)
			for _, rectangle in ipairs(rectangles) do
				local dx, dy = x - rectangle.x, y - rectangle.y
				if dx >= 0 and dy >= 0 and dx <= rectangle.w - 1 and dy <= rectangle.h - 1 then
					if not (dx > 0 and dy > 0 and dx < rectangle.w - 1 and dy < rectangle.h - 1) then
						return true
					end
				end
			end
			return false
		end
		for x = x, x + width - 1 do
			for y = y, y + height - 1 do
				if not isBorder(x, y) then
					drawCharacterFramebuffer(x, y, " ", "lightGrey", "black")
					goto continue
				end
				local b = 2
				local borderNum = (y - y < b or y + height - 1 - y < b) and 2 or 1
				local character = util.getBoxDrawingCharacter(
					isBorder(x + 1, y) and borderNum or 0,
					isBorder(x, y - 1) and borderNum or 0,
					isBorder(x - 1, y) and borderNum or 0,
					isBorder(x, y + 1) and borderNum or 0
				) or "O"
				drawCharacterFramebuffer(x, y, character, "lightGrey", "black")
			    ::continue::
			end
		end
	end

	local submenusToDraw = {}
	for i = #self.menuInfo.submenuStack, 1, -1 do
		local curSubmenu = self.menuInfo.submenuStack[i]
		table.insert(submenusToDraw, 1, curSubmenu)
		if not curSubmenu.drawNext then
			break
		end
	end

	for _, curSubmenu in ipairs(submenusToDraw) do
		local scrollRemaining = curSubmenu.scroll
		local y = 0

		local function write(indent, text, colour, selected)
			if scrollRemaining > 0 then
				scrollRemaining = scrollRemaining - 1
				return false
			end
			if type(text) == "function" then
				text(y)
			elseif text then
				drawStringFramebuffer(indent, y, text, colour, "black")
			end
			if selected == "asPotential" then
				drawStringFramebuffer(1, y, "∙", "darkGrey", "black")
			elseif selected then
				drawStringFramebuffer(1, y, "►", "white", "black")
			end
			y = y + 1
			return true
		end

		if curSubmenu.drawType == "info" then
			local width = 0
			local lines = 0
			for line in util.iterateLines(curSubmenu.text) do
				width = math.max(width, utf8.len(line))
				lines = lines + 1
			end
			width = width + 4
			local height = lines + 4
			local x = math.floor((self.framebufferWidth - width) / 2)
			local y = math.floor((self.framebufferHeight - height) / 2)
			box(x, y, width, height)

			drawStringFramebuffer(x + 2, y + 2, curSubmenu.text, "white", "black")
		elseif curSubmenu.drawType == "bar" then
			local width = 9 + curSubmenu.barSteps
			local height = 5
			local x = math.floor((self.framebufferWidth - width) / 2)
			local y = math.floor((self.framebufferHeight - height) / 2)
			box(x, y, width, height)

			drawStringFramebuffer(math.floor((self.framebufferWidth - #curSubmenu.title) / 2), y, curSubmenu.title, "white", "black")

			local value = settings[curSubmenu.settingCategory][curSubmenu.settingName]

			drawStringFramebuffer(x + 2, y + 2, string.rep(" ", curSubmenu.barSteps), "black", "darkRed")
			local amount = math.floor(value * curSubmenu.barSteps + 0.5)
			amount = math.max(0, math.min(curSubmenu.barSteps, amount))
			drawStringFramebuffer(x + 2, y + 2, string.rep("█", amount), "green", "black")

			local display = math.floor(value * 100 + 0.5) .. "%"
			drawStringFramebuffer(x + width - 6, y + 2, display, "white", "black")
		else
			if write(0, string.rep("=", self.framebufferWidth), "darkGrey") then
				drawStringFramebuffer(math.floor((self.framebufferWidth - #curSubmenu.title) / 2), y - 1, curSubmenu.title, "white", "black")
			end
			write()

			if curSubmenu.help then
				for _, line in ipairs(curSubmenu.help) do
					write(1, line, "lightGrey")
				end
				write()
			end
			if curSubmenu.showPaletteSample then
				for sampleY = 0, 15 do
					write(nil, function(drawY)
						for sampleX = 0, 15 do
							local drawX = sampleX + 1
							local fg = consts.coloursFromId[sampleY]
							local bg = consts.coloursFromId[sampleX]
							drawCharacterFramebuffer(drawX, drawY, "•", fg, bg)
						end
					end)
				end
				write()
			end

			for i, entry in ipairs(curSubmenu) do
				write(3, entry.displayName, "white", i == curSubmenu.cursorPos or curSubmenu.showSelectionPoints and "asPotential")
				local rows = entry.rows or 1
				for _=1, rows - 1 do
					write()
				end
			end
			write()

			if curSubmenu.showControls then
				local commandBoundKeys = {}
				for _, source in ipairs({commandTypes.commands, commandTypes.commandGroups}) do
					for command in pairs(source) do
						local binding = settings.inputBindings[command]
						if binding then
							commandBoundKeys[binding] = commandBoundKeys[binding] and "conflict" or "present"
						end
					end
				end

				local modifierKeys = {}
				for modifier in pairs(commandTypes.modifiers) do
					local binding = settings.inputBindings[modifier]
					modifierKeys[binding] = "present"
				end

				local modifierGroupBoundKeys = {}
				for modifier, group in pairs(commandTypes.groupFromModifier) do
					local groupTable = modifierGroupBoundKeys[group] or {}
					modifierGroupBoundKeys[group] = groupTable
					local binding = settings.inputBindings[modifier]
					if binding then
						groupTable[binding] = groupTable[binding] and "conflict" or "present"
					end
				end

				for key in pairs(modifierKeys) do
					if commandBoundKeys[key] then
						modifierKeys[key] = "conflict"
						commandBoundKeys[key] = "conflict"
					end
				end

				local entryIndex = #curSubmenu + 1
				local indent = 3
				local keyXOffs = 30 + indent
				local dots = string.rep("." and "─", keyXOffs)
				for _, group in ipairs(self.menuInfo.controlsList) do
					write(indent, util.capitalise(group.name), "lightGrey")
					for _, entry in ipairs(group) do
						write(nil, function(y)
							drawStringFramebuffer(indent, y, dots, "darkGrey", "black")
							drawStringFramebuffer(indent, y, util.capitalise(entry.name), "white", "black")

							local boundTo = settings.inputBindings[entry.binding]
							if boundTo then
								local conflict = false
								if commandTypes.modifiers[entry.binding] then
									conflict = modifierKeys[boundTo] == "conflict"
									local group = commandTypes.groupFromModifier[entry.binding]
									if group and not conflict then
										conflict = modifierGroupBoundKeys[group][boundTo] == "conflict"
									end
								else
									conflict = commandBoundKeys[boundTo] == "conflict"
								end
								local bg = conflict and "darkRed" or "darkGrey"
								drawStringFramebuffer(keyXOffs, y, "[", "lightGrey", bg)
								drawStringFramebuffer(keyXOffs + 1, y, boundTo:upper(), "white", bg)
								drawStringFramebuffer(keyXOffs + 1 + #boundTo, y, "]", "lightGrey", bg)
								if conflict then
									drawStringFramebuffer(keyXOffs + 1 + #boundTo + 1, y, "!", "red", "black")
								end
							else
								drawStringFramebuffer(keyXOffs, y, "Unbound", "lightGrey", "darkGrey")
							end
						end, nil, entryIndex == curSubmenu.cursorPos)

						entryIndex = entryIndex + 1
					end
					write()
				end
			end

			if curSubmenu.showVersion then
				local text = "Version: " .. self.version
				drawStringFramebuffer(self.framebufferWidth - #text, self.framebufferHeight - 1, text, "darkGrey", "black")
			end
		end
	end

	if self.menuInfo.rebinding then
		local width = 32
		local height = 6
		local X = math.floor((self.framebufferWidth - width) / 2)
		local Y = math.floor((self.framebufferHeight - height) / 2)
		box(X, Y, width, height)
		for i, line in ipairs({
			"Press a key to rebind:",
			"\"" .. util.capitalise(self.menuInfo.controlToRebindDisplayName) .. "\"",
			-- "",
			-- "[BACKSPACE] to clear",
			-- "[ESCAPE] to cancel"
		}) do
			drawStringFramebuffer(X + math.floor((width - #line) / 2), Y + i + 1, line, "white", "black")
		end
	end
end

return game
