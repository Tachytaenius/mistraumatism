local util = require("util")
local consts = require("consts")
local commands = require("commands")
local settings = require("settings")

local game = {}

function game:debugOnNewState()
	-- Anything you want to set for debug purposes once the game state is created goes here
	-- self:enableArmourTesting()
end

for _, itemName in ipairs(love.filesystem.getDirectoryItems("game")) do
	if itemName == "init.lua" then
		goto continue
	end
	local module = require("game." .. itemName:gsub("%.lua$", ""))
	for k, v in pairs(module) do
		game[k] = v
	end
	::continue::
end

function game:prepareForLevel()
	local state = self.state
	state.projectiles = {}
	state.gibs = {}
	state.particles = {}
	state.entities = {}
	state.entities.creatures = {}
	state.airlockData = {}
	state.allMonstersDeadFunc = nil
end

function game:resetTileEntityLists()
	local state = self.state
	state.tileEntityLists = self:getTileEntityLists()
	state.previousTileEntityLists = nil
end

function game:newState(params)
	local state = {}
	self.state = state

	state.tick = 0

	state.nextAutotileGroup = 0

	self:loadActionTypes()
	self:loadInteractionTypes()
	self:loadTileTypes()
	self:loadMaterials()
	self:loadCreatureTypes()
	self:loadItemTypes()
	self:loadEventTypes()
	self:loadDamageSourceTypes()

	state.teams = {}
	self:newTeam("person")
	self:newTeam("monster")
	self:newTeam("critter")
	self:setTeamRelation("person", "monster", "enemy")

	self:clearAnnouncements()

	state.lastPlayerX, state.lastPlayerY, state.lastPlayerSightDistance = 0, 0, 0 -- Failsafes in case of no player

	self:prepareForLevel()
	local levelGenerationResult = self:generateLevel({levelName = params.startLevelName})
	if params.noPlayer then
		state.lastPlayerX, state.lastPlayerY, state.lastPlayerSightDistance = levelGenerationResult.spawnX, levelGenerationResult.spawnY, 10
	else
		state.player = self:newCreatureEntity({
			creatureTypeName = params.playerCreatureType or "human",
			team = "person",
			x = levelGenerationResult.spawnX, y = levelGenerationResult.spawnY
		})
	end
	if levelGenerationResult.postLevelGen then
		levelGenerationResult.postLevelGen()
	end
	self:resetTileEntityLists()

	state.incrementEntityDisplaysTimerLength = 1
	state.incrementEntityDisplaysSwitchIndicatorTime = 0.08
	state.incrementEntityDisplaysTimer = state.incrementEntityDisplaysTimerLength
	-- state.suppressIncrementEntityDisplaysIndicator = true -- For game start (disabled because it seems unnaturally out of cycle to be visible without indicator for so long)
end

function game:getCanvasSize(fontImageWidth, fontImageHeight)
	-- Can pass in font image width and height if making window for the first time (only have an image data, since images require a window)
	if not (fontImageWidth and fontImageHeight) then
		fontImageWidth, fontImageHeight = self.fontImage:getDimensions()
	end
	return self.framebufferWidth * fontImageWidth / consts.fontWidthCharacters, self.framebufferHeight * fontImageHeight / consts.fontHeightCharacters
end

function game:init(args)
	self.framebufferWidth, self.framebufferHeight = 56, 48

	self.viewportWidth, self.viewportHeight = 35, 35

	self.consoleWidth = self.framebufferWidth - 2
	self.consoleHeight = self.framebufferHeight - self.viewportHeight - 3

	self.framebuffer = self:newFramebuffer()
	self.framebufferData = love.image.newImageData(self.framebufferWidth, self.framebufferHeight)

	self.updateTimer = 0 -- Used when player is not in control, "spent" on fixed updates
	self.realTime = 0
	self.tickTimes = {}

	settings("load")
	settings("save")

	self:setIcon("icons/main.png")
	self:tryChangeFont(settings.graphics.fontName, true)
	self:tryChangePalette(settings.graphics.paletteName, true)
	self.framebufferImage = love.graphics.newImage(self.framebufferData, {
		linear = true
	})
	self.terminalShader = love.graphics.newShader("shaders/terminal.glsl")
	commands.compileControls()
	self:loadSounds()

	-- TEMP, change as needed
	local skipIntro, startLevelName, noPlayer, skipTitle, playerCreatureType, jumpToEnd, credits, ret
	local playerCreatureTypeFromArg, playerCreatureTypeFromAltMode = false, true
	for _, arg in ipairs(args) do
		if arg == "--skipIntro" then
			skipIntro = true
		elseif arg == "--drawTickTimes" then
			self.drawTickTimes = true
		elseif arg == "--noPlayer" then
			noPlayer = true
		elseif arg == "--jumpToEnd" then
			jumpToEnd = true
		elseif arg == "--credits" then
			self:toCredits()
			ret = true
		elseif arg == "--debugTools" then
			self.debugTools = true
		end
		local startLevelArg = "^--startLevel="
		if arg:match(startLevelArg) then
			startLevelName = arg:gsub(startLevelArg, "")
		end
		if arg == "--skipTitle" then
			skipTitle = true
		end
		local playerCreatureTypeArg = "^--playerCreatureType="
		if arg:match(playerCreatureTypeArg) then
			playerCreatureType = arg:gsub(playerCreatureTypeArg, "")
			playerCreatureTypeFromArg = true
		end
	end

	local makeTitle

	local function exitIntro(levelOverride, haveFadein)
		self:newState({
			startLevelName = levelOverride or startLevelName,
			noPlayer = noPlayer,
			playerCreatureType = playerCreatureType
		})
		startLevelName = nil
		if haveFadein then
			self.state.startLevelTimer = consts.startLevelTimerLength
		end
		self:debugOnNewState()
		self.mode = "gameplay"
		if jumpToEnd then
			self:setReachedSafety()
			self:setMusic("mercious", true, true)
			self:setUpEndingSequenceGraphics()
			self:endStage2()
			self:jumpToEndingScene()
		end
	end

	local function makeIntro(level, flickerIntro)
		self:setMusic("eyes-in-the-darkness-of-your-mind")
		self.mode = "text"
		self.textInfo = {
			path = "text/and-in-mistraumatism.txt",
			timer = 0,
			fullTime = 5,
			releaseTime = 5,
			updateFunction = function(self, dt)
				if commands.checkCommand("confirm") and self.textInfo.timer >= self.textInfo.releaseTime then
					self:fadeMusicOut(8)
					exitIntro(level)
					return true -- To allow initial realtimeUpdate to fully set up new state
				end
				self.textInfo.timer = self.textInfo.timer + dt

				local stages = {"black", "darkGrey", "lightGrey", "white"}

				-- Too flickery for some
				if flickerIntro then
					function self.textInfo.getColour(x, y)
						local proportion = math.min(1, self.textInfo.timer / self.textInfo.fullTime)
						local proportionMaxBackAmount = 2.5 * (1 - math.max(0, proportion - (1 - proportion) * 0.5 * love.math.noise(x / 10, y / 10, self.textInfo.timer * 0.25))) ^ 2
						local proportionModified = math.max(0, proportion - love.math.random() * proportionMaxBackAmount)
						local stage = proportionModified * (#stages - 1)
						local incrementChance = stage % 1
						local stageInt = math.floor(stage) + (love.math.random() < incrementChance and 1 or 0)
						return stages[stageInt + 1] or "white", "black"
					end
				else
					function self.textInfo.getColour(x, y)
						local proportion = math.min(1, self.textInfo.timer / self.textInfo.fullTime)
						return stages[math.floor(proportion * (#stages - 1)) + 1] or "white", "black"
					end
				end
			end
		}
	end

	local function levelSelect()
		self.mode = "levelSelect"
		local levels = {
			"facility",
			"hellCastle",
			"patriarchalCesspool",
			"underwaterMaze",
			"exit",
			consts.secretLevelName
		}
		local accessibleLevels = {}
		for i = 1, #levels do
			accessibleLevels[i] = i == 1 and levels[1] or false
		end
		local levelNames = {
			"The Ward and Facility",
			"The Castle into Hell",
			"The Patriarchal Cesspool",
			"The Watery Grave",
			"The Home Stretch",
			consts.secretLevelDisplayName
		}
		util.makeBidirectional(levels)
		local progress = love.filesystem.read("progress.txt") or ""
		for level in progress:gmatch("[^\n]+") do
			for i, l in ipairs(levels) do
				if level == l then
					accessibleLevels[i] = l
				end
			end
		end
		for i, accessible in ipairs(accessibleLevels) do
			if not accessible then
				levelNames[i] = i == #levelNames and "?????" or "???"
			end
		end
		local tendrils, tendrilSteps = self:initLevelSelectTendrils()
		self.levelSelectInfo = {
			levels = accessibleLevels,
			levelNames = levelNames,
			time = self.titleInfo and self.titleInfo.time or 0,
			selector = 1,
			flickerIntroEnabled = true,
			tendrils = tendrils,
			tendrilSteps = tendrilSteps,
			currentTendrilStep = 0,
			changeTendrilsTimer = 0,
			tendrilStepTime = 0.05,
			tendrilStepExtra = 5,
			selectFunction = function()
				local levelName = self.levelSelectInfo.levels[self.levelSelectInfo.selector]
				if not levelName then
					return
				end
				local firstLevel = self.levelSelectInfo.selector == 1
				if self:doAltPlayerCreatureTypeMode() then
					-- Super secret sexy mode! :D
					playerCreatureType = "werewolf"
					playerCreatureTypeFromAltMode = true
				elseif not playerCreatureTypeFromArg or not playerCreatureTypeFromAltMode then
					playerCreatureType = nil
				end
				if not firstLevel or skipIntro then
					exitIntro(levelName, not skipIntro)
				else
					makeIntro(levelName, self.levelSelectInfo.flickerIntroEnabled)
				end
				return true
			end
		}
	end

	local function exitTitle()
		if startLevelName then
			exitIntro(startLevelName, not skipIntro)
			self.forceRepeatUpdate = true
		else
			levelSelect()
		end
	end

	function makeTitle()
		-- To get variables put after "self.":
		-- grep -Phro "(?<=self\.)[a-zA-Z0-9_]+" | awk '!x[$0]++' | sort
		self.afterEndingSequence = nil
		self.autoOpenDoorHackTimer = nil
		self.autoOpenDoorHackTriedThisTick = nil
		self.cursorButtonResult = nil
		self.cursorButtonTimer = nil
		self.endingSequenceGraphics = nil
		self.gameOverScreenTimer = nil
		self.horrorMusicFadeInTimer = nil
		self.horrorMusicFadeInTimerLength = nil
		self.horrorMusicName = nil
		self.levelSelectInfo = nil
		self.loopingAfterFadeout = nil
		self.menuInfo = nil
		self.music = nil
		self.musicAfterFadeout = nil
		self.musicFadeoutEnd = nil
		self.musicFadeoutTimer = nil
		self.musicFadeVolume = nil
		self.musicName = nil
		self.preGameOverScreenTimer = nil
		self.state = nil
		self.textInfo = nil
		self.updateTimer = nil
		self.wasCursorHeld = nil

		self:stopMusic()
		self:resetAllSound()
		self.mode = "title"
		self:initTitle(exitTitle)
	end
	self.enterTitleFunction = makeTitle

	if ret then
		return
	end

	if skipTitle then
		exitTitle()
		return true
	else
		makeTitle()
	end
end

function game:doAltPlayerCreatureTypeMode()
	return love.keyboard.isDown("lalt") -- and love.keyboard.isDown("w")
end

return game
