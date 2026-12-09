local consts = require("consts")
local commands = require("commands")
local settings = require("settings")

local game = {}

function game:specialState()
	local state = self.state
	if state.playerEscaping then
		return true
	end
	if state.changeToLevelTimer or state.startLevelTimer or state.sleepTimer or state.toCreditsTimer then
		return true
	end
	return false
end

function game:isPlayerInControl()
	local state = self.state
	if self:specialState() then
		return false
	end
	local player = state.player
	if not player or state.waiting then
		return false
	end
	return self:canAct(player)
end

function game:realtimeUpdate(dt)
	local state = self.state

	self:pauseOrResumeAudioFromMenu()
	self:handleMusicFade(dt) -- Doesn't do anything if music is paused (like when in menu)
	self:applySoundVolumeMultipliers() -- Master volume is handled by love.audio.setVolume

	self:handleCursorButtonMode(dt)

	if self.mode ~= "menu" then
		if commands.checkCommand("menu") then
			self:initMenu("mainMenu")
			-- self:updateMenu(dt)
			return
		end
	else
		if self:updateMenu(dt) then
			self:exitMenu()
		else
			return
		end
	end

	if self.endingSequenceGraphics then
		self.endingSequenceGraphics.realtimeUpdate(dt)
	end

	if self.mode == "gameplay" then
		if self.state.consoleHistoryMode then
			if commands.checkCommand("jump") then
				self:jumpToUnreadConsoleHistory()
			end
			if commands.checkCommand("confirm") then
				-- if self.state.unreadAnnouncementsWarn then
				-- 	self:clearUnreadAnnouncements()
				-- else
				-- 	self:clearUnreadAnnouncementsAndInitialUnreadInfo()
				-- end
				self:clearUnreadAnnouncementsAndInitialUnreadInfo()
			end
			if commands.checkCommand("scrollListBackwards") then
				self.state.consoleHistoryScroll = self.state.consoleHistoryScroll + 1
			end
			if commands.checkCommand("scrollListForwards") then
				self.state.consoleHistoryScroll = self.state.consoleHistoryScroll - 1
			end
			self.state.consoleHistoryScroll = math.max(0, math.min(self:getMaxConsoleHistoryScroll(), self.state.consoleHistoryScroll))
			if commands.checkCommand("toggleHistory") then
				self:exitConsoleHistoryMode()
			end
			self:updateAnnouncements()
			return
		end

		local ok = not self:specialState()
		if ok and not self.state.consoleHistoryMode and commands.checkCommand("toggleHistory") then
			self:enterConsoleHistoryMode()
		end

		if self.preGameOverScreenTimer then
			self.preGameOverScreenTimer = self.preGameOverScreenTimer + dt
			if self.preGameOverScreenTimer >= consts.preGameOverScreenTimerLength then
				self.preGameOverScreenTimer = nil
				self.gameOverScreenTimer = 0
			end
		end
		if self.gameOverScreenTimer then
			self.gameOverScreenTimer = self.gameOverScreenTimer + dt
			if self.gameOverScreenTimer >= consts.gameOverScreenTimerLength + consts.gameOverScreenTimerPauseLength then
				self.gameOverScreenTimer = nil
				self:stopMusic() -- Should've already stopped
				self.mode = "text"
				self.textInfo = {
					path = "text/a-sweet-weakness.txt",
					timer = 0,
					fullRedTime = 5,
					changeToWhiteStartTime = 6.5,
					changeToWhiteTime = 2.5,
					xContribution = 0.1, -- Gradient of the red-to-white change
					releaseTime = 9.5,
					updateFunction = function(self, dt)
						if commands.checkCommand("confirm") and self.textInfo.timer >= self.textInfo.releaseTime then
							self.enterTitleFunction()
							return true
						end
						self.textInfo.timer = self.textInfo.timer + dt

						local stages = {"black", "darkRed", "red"}

						function self.textInfo.getColour(x, y)
							local proportion = math.min(1, self.textInfo.timer / self.textInfo.fullRedTime)
							if self.textInfo.timer >= self.textInfo.changeToWhiteStartTime then
								local proportion = (self.textInfo.timer - self.textInfo.changeToWhiteStartTime) / self.textInfo.changeToWhiteTime
								if (y + x * self.textInfo.xContribution) / self.framebufferHeight <= proportion then
									return "white", "black"
								end
							end
							return stages[math.floor(proportion * (#stages - 1)) + 1] or "white", "black"
						end
					end
				}
				return true
			end
		end

		local dont = false
		if state.changeToLevelTimer then
			state.changeToLevelTimer = state.changeToLevelTimer - dt
			if state.changeToLevelTimer <= 0 then
				state.changeToLevelTimer = nil
				self:changeLevel(state.changeToLevel)
				state.changeToLevel = nil

				state.startLevelTimer = consts.startLevelTimerLength
			end
			dont = true
		elseif state.startLevelTimer then
			state.startLevelTimer = state.startLevelTimer - dt
			if state.startLevelTimer <= 0 then
				state.startLevelTimer = nil
				self:announceLevelArrival()
			end
			dont = true
		end
		if state.sleepTimer then -- Not a part of update and ticks, I guess
			state.sleepTimer = state.sleepTimer - dt
			if state.sleepTimer <= 0 then
				state.sleepTimer = nil
				state.sleepTimerStart = nil
				if state.sleepFunc then
					state.sleepFunc()
				end
			end
		end
		if state.toCreditsTimer then
			state.toCreditsTimer = state.toCreditsTimer - dt
			if state.toCreditsTimer <= 0 then
				state.toCreditsTimer = nil
				self:toCredits()
				self.forceRepeatUpdate = true
				dont = true
			end
		end
		if dont then
			self:updateEntitiesToDraw(self:getIncrementEntityDisplays(dt))
			return
		end

		local hadTickBecauseOfWaiting = false
		local function inner()
			if not self.state.player or self.state.player.dead then
				self:setCursor()
			end

			if not (self.state.player or self.state.lastPlayerX) and self.state.lastPlayerY then -- NOTE: Is this supposed to be like that?
				return
			end

			self:updateAmmoSelection()

			if self:isPlayerInControl() then
				self:updateAnnouncements()

				self.state.playerWasInControl = true
				self:updateCursor()
				self.updateTimer = 0
				local result = self:getPlayerInput(dt)
				if result and result.wait then
					self.state.waiting = true
				else
					return
				end
			else
				self:getScriptedPlayerInput()
			end

			local run = false
			if settings.general.fastForward then
				run = true
			else
				self.updateTimer = self.updateTimer + dt
				run = self.updateTimer >= consts.fixedUpdateTickLength
			end
			if run then
				self.updateTimer = 0

				local startTime = love.timer.getTime()
				self.state.playerLostControlThisTick = self.state.playerWasInControl
				self.state.playerWasInControl = false
				if self.state.waiting then
					hadTickBecauseOfWaiting = true
				end
				self:update() -- Clears self.state.waiting
				local endTime = love.timer.getTime()
				local tickTime = endTime - startTime
				if #self.tickTimes >= math.floor(self.framebufferWidth / 4) then
					table.remove(self.tickTimes, 1)
				end
				self.tickTimes[#self.tickTimes+1] = tickTime

				self:autoUpdateCursorEntity()
			end
		end
		inner() -- Didn't want to refactor around the returns
		self:updateEntitiesToDraw(self:getIncrementEntityDisplays(dt))
		self.state.hadTickBecauseOfWaiting = hadTickBecauseOfWaiting
	elseif self.mode == "text" then
		if not self.textInfo.text then
			local text = love.filesystem.read(self.textInfo.path)
			-- NOTE: This might not be the right way to handle UTF-8 find/replace. Or maybe it is, depending on how UTF-8 works...?
			text = text:gsub("—", "─") -- Em dash to single-line horizontal box drawing
			self.textInfo.text = text
		end
		return self.textInfo.updateFunction(self, dt)
	elseif self.mode == "title" then
		return self:updateTitle(dt)
	elseif self.mode == "levelSelect" then
		return self:updateLevelSelect(dt)
	end
end

function game:getPlayerInput(dt)
	local state = self.state
	local player = state.player
	if not player or player.dead then
		return
	end

	-- Try waiting
	if commands.checkCommand("wait") then
		return {wait = true} -- No further actions
	end

	-- Try making an action
	self.autoOpenDoorHackTriedThisTick = nil
	for _, actionType in ipairs(state.actionTypes) do
		if not actionType.fromInput then
			goto continue
		end
		local newAction = actionType.fromInput(self, player)
		if newAction then
			player.actions[#player.actions+1] = newAction
			break -- No further actions
		end
	    ::continue::
	end
	if self.autoOpenDoorHackTriedThisTick then
		self.autoOpenDoorHackTimer = self.autoOpenDoorHackTimer or consts.autoOpenDoorHackTimerLength
		self.autoOpenDoorHackTimer = self.autoOpenDoorHackTimer - dt
		if self.autoOpenDoorHackTimer <= 0 then
			self.autoOpenDoorHackTimer = nil
		end
	else
		self.autoOpenDoorHackTimer = nil
	end
	self.autoOpenDoorHackTriedThisTick = nil
end

function game:getScriptedPlayerInput()
	local state = self.state
	local player = state.player
	if not player or player.dead then
		return
	end

	if not state.playerEscaping then
		return
	end

	self:advanceEscape()
end

function game:announceLevelArrival()
	local announcement = self.state.levelAnnouncement
	local colour = self.state.levelAnnouncementColour or "lightGrey"
	self.state.levelAnnouncement = nil
	self.state.levelAnnouncementColour = nil
	if not announcement then
		return
	end
	self:announce(announcement, colour)
end

function game:update()
	local state = self.state
	state.waiting = false -- No longer needed

	if self.endingSequenceGraphics then
		self.endingSequenceGraphics.update()
	end

	state.damagesQueue = state.damagesQueue or {}
	state.eventsQueue = state.eventsQueue or {}

	if state.player then
		state.lastPlayerX, state.lastPlayerY, state.lastPlayerSightDistance = state.player.x, state.player.y, state.player.creatureType.sightDistance
		state.playerBeforeRemoval = state.player
	end

	self:setInitialNonPersistentVariables()

	self:debugOnTick()

	self:tickGibs()
	self:tickParticles()
	self:updateEntitiesAndProjectiles() -- Resets damages queue
	self:checkHorrifiedMusic()
	self:diminishExplosions()
	self:dropSpatters() -- Should happen after any addSpatter calls
	self:handleEventsQueue() -- Resets events queue
	self:checkTileMessages()
	self:handlePlayerMessages()
	self:checkAllMonstersDead()
	self:checkForGameFinished()

	self:clearNonPersistentVariables()

	self.state.previousTileEntityLists, self.state.tileEntityLists = self.state.tileEntityLists, nil
	self.state.tileEntityLists = self:getTileEntityLists()

	state.tick = state.tick + 1
end

function game:startLevelChange(levelName)
	self:allowLevelAccess(levelName)
	local state = self.state
	state.changeToLevel = levelName
	state.changeToLevelTimer = consts.changeToLevelTimerLength
	self:setCursor()
end

function game:changeLevel(levelName, noReset, forcePlayerPos)
	local state = self.state
	self:handleEventsQueue()
	self:prepareForLevel()
	local levelGenerationResult = self:generateLevel({levelName = levelName})
	if state.player then
		local t = forcePlayerPos or levelGenerationResult
		state.player.x = t.spawnX
		state.player.y = t.spawnY
	end
	state.entities[#state.entities+1] = state.player
	state.entities.creatures[#state.entities.creatures+1] = state.player
	if not noReset then
		self:levelChangePlayerReset()
	end
	if levelGenerationResult.postLevelGen then
		levelGenerationResult.postLevelGen()
	end
	self:resetTileEntityLists()
end

return game
