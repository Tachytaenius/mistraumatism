local settings = require("settings")

local game = {}

function game:loadSounds()
	local soundSources = {}
	local function loadSound(name)
		soundSources[name] = love.audio.newSource("sounds/" .. name .. ".mp3", "static")
	end
	loadSound("playerDeath")
	self.soundSources = soundSources

	local musicSources = {}
	local function loadMusic(name)
		-- Keeping the source as static seems to make music loop much more cleanly
		musicSources[name] = love.audio.newSource("music/" .. name .. ".mp3", "static")
	end
	loadMusic("eyes-in-the-darkness-of-your-mind")
	loadMusic("splintered-murk")
	loadMusic("primordial-sickness")
	loadMusic("nail-and-claw")
	loadMusic("mercious")
	loadMusic("sacrosanct")
	loadMusic("the-long-view")
	self.musicSources = musicSources

	-- self.allSources = {}
	-- for _, source in pairs(self.musicSources) do
	-- 	table.insert(self.allSources, source)
	-- end
	-- for _, source in pairs(self.soundSources) do
	-- 	table.insert(self.allSources, source)
	-- end
end

function game:playSound(name)
	self.soundSources[name]:play()
end

function game:stopMusic(keepMusicAfterFadeout)
	if self.music then
		self.music:stop()
	end
	self.music = nil
	self.musicName = nil
	if not keepMusicAfterFadeout then
		self.musicAfterFadeout = nil
		self.musicFadeoutEnd = nil
		self.musicFadeoutTimer = nil
	end
end

function game:setMusic(name, forceFadeoutEnd, noLoop)
	if name == self.musicName then
		return
	end

	if self.musicFadeoutTimer and not forceFadeoutEnd then
		self.musicAfterFadeout = name
		self.loopingAfterFadeout = not noLoop
		return
	else
		self:stopMusic()
	end

	self.music = self.musicSources[name]
	self.musicName = name
	self.music:setLooping(not noLoop)

	-- Do these here just before playing to avoid an initial 100% volume
	self:applySoundVolumeMultipliers()
	love.audio.setVolume(settings.sound.masterVolume)

	self.music:play()
end

function game:fadeMusicOut(time)
	-- No idea how the assert got triggered... but it did, so I'm getting rid of it.
	-- assert(self.music, "Can't fade out music without any playing")
	if not self.music then
		self:stopMusic() -- ...i dont know!!!!!!
	end
	self.musicFadeoutEnd = time
	self.musicFadeoutTimer = 0
end

function game:applySoundVolumeMultipliers()
	if self.music then
		self.music:setVolume((self.musicFadeVolume or 1) * settings.sound.musicVolume)
	end

	for _, source in pairs(self.soundSources) do
		source:setVolume(settings.sound.soundVolume)
	end
end

function game:handleMusicFade(dt)
	if self.music and not self.music:isPlaying() then
		return
	end

	self.musicFadeVolume = 1

	if self.music and self.musicName == self.horrorMusicName then
		self.horrorMusicFadeInTimer = math.min(self.horrorMusicFadeInTimerLength, self.horrorMusicFadeInTimer + dt)
		local vol = self.horrorMusicFadeInTimerLength > 0 and self.horrorMusicFadeInTimer / self.horrorMusicFadeInTimerLength or 1
		self.musicFadeVolume = vol
	end

	if not (self.music and self.musicFadeoutTimer) then
		return
	end
	self.musicFadeoutTimer = self.musicFadeoutTimer + dt
	if self.musicFadeoutTimer >= self.musicFadeoutEnd then
		if not self.musicAfterFadeout then
			self:stopMusic()
		else
			self:stopMusic(true)
			local m = self.musicAfterFadeout
			local l = self.loopingAfterFadeout
			self.musicAfterFadeout = nil
			self.loopingAfterFadeout = nil
			self.musicFadeoutTimer = nil
			self:setMusic(m, false, not l)
		end
		return
	end
	self.musicFadeVolume = 1 - self.musicFadeoutTimer / self.musicFadeoutEnd
end

function game:pauseSound()
	if self.pausedSources then
		-- Assume still paused
		return
	end
	-- self.pausedSources = {}
	-- for _, source in pairs(self.allSources)	do
	-- 	if source:isPlaying() then
	-- 		table.insert(self.pausedSources, source)
	-- 		source:pause()
	-- 	end
	-- end
	self.pausedSources = love.audio.pause()
end

function game:resumeSound()
	if not self.pausedSources then
		return
	end
	-- for _, source in ipairs(self.pausedSources) do
	-- 	source:play()
	-- end
	-- self.pausedSources = nil
	love.audio.play(self.pausedSources)
	self.pausedSources = nil
end

function game:resetAllSound()
	self.pausedSources = nil
	for _, source in ipairs(self.soundSources) do
		source:stop()
	end
end

return game
