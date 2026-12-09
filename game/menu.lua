local commandTypes = require("commandTypes")
local util = require("util")
local commands = require("commands")
local settings = require("settings")
local consts = require("consts")

local game = {}

function game:popSubmenuAllowed()
	local cur = self.menuInfo.submenuStack[#self.menuInfo.submenuStack]
	if cur and cur.noPop then
		return false
	end
	return true
end

function game:popSubmenu()
	table.remove(self.menuInfo.submenuStack)

	if #self.menuInfo.submenuStack == 0 then
		return true
	end
	return false
end

function game:pushSubmenu(name)
	local new = {}
	new.cursorPos = 1
	new.scroll = 0
	if name == "mainMenu" then
		new.title = "Main Menu"
		new.showVersion = true
		table.insert(new, {
			displayName = "Exit Menu",
			onSelect = function()
				if self.menuInfo.exitToStackEntry then
					self.menuInfo.submenuStack = {self.menuInfo.exitToStackEntry}
				else
					self:exitMenu()
				end
			end
		})
		if self.debugTools then
			table.insert(new, {
				displayName = "Debug Tools",
				onSelect = function()
					self:pushSubmenu("debug")
				end
			})
		end
		table.insert(new, {
			displayName = "Settings",
			onSelect = function()
				self:pushSubmenu("settings")
			end
		})
		table.insert(new, {
			displayName = "Help",
			onSelect = function()
				self:pushSubmenu("help")
			end
		})
		if self.menuInfo.oldMode ~= "title" then
			table.insert(new, {
				displayName = "Quit to Title",
				onSelect = function()
					self:pushSubmenu("quitTitle")
				end
			})
		end
		table.insert(new, {
			displayName = "Close Game",
			onSelect = function()
				self:pushSubmenu("quit")
			end
		})
	elseif name == "quitTitle" then
		new.title = "Quit to Title?"
		table.insert(new, {
			displayName = "No, keep playing",
			onSelect = function()
				self:popSubmenu()
			end
		})
		table.insert(new, {
			displayName = "Yes, quit to title",
			onSelect = function()
				self.menuInfo = nil
				self.enterTitleFunction()
			end
		})
	elseif name == "quit" then
		new.title = "Close Game?"
		table.insert(new, {
			displayName = "No, keep playing",
			onSelect = function()
				self:popSubmenu()
			end
		})
		table.insert(new, {
			displayName = "Yes, close game now",
			onSelect = function()
				self.quitting = true
				love.event.quit()
			end
		})
	elseif name == "keybindings" then
		new.title = "Keybindings"
		new.showControls = true
		new.needsScroll = true
		new.help = {
			"Press [BACKSPACE] to unbind or reset an input.",
			"Press [ESCAPE] to cancel rebinding."
		}
		table.insert(new, {
			displayName = "Back",
			onSelect = function()
				self:popSubmenu()
			end
		})
		table.insert(new, {
			displayName = "Reset all to defaults",
			onSelect = function()
				settings("resetSection", "inputBindings")
				settings("save")
			end
		})
	elseif name == "help" then
		new.title = "Help"
		table.insert(new, {
			displayName = "Back",
			onSelect = function()
				self:popSubmenu()
			end
		})
		table.insert(new, {displayName = "TODO"})
	elseif name == "general" then
		new.title = "General"
		table.insert(new, {
			displayName = "Back",
			onSelect = function()
				self:popSubmenu()
			end
		})
		table.insert(new, {displayName = "TODO"})
	elseif name == "graphics" then
		new.title = "Graphics"
		table.insert(new, {
			displayName = "Back",
			onSelect = function()
				self:popSubmenu()
			end
		})
		table.insert(new, {
			displayName = "Font",
			onSelect = function()
				self:pushSubmenu("font")
			end
		})
		table.insert(new, {
			displayName = "Palette",
			onSelect = function()
				self:pushSubmenu("palette")
			end
		})
		table.insert(new, {displayName = "TODO"})
	elseif name == "audio" then
		new.title = "Audio"
		table.insert(new, {
			displayName = "Back",
			onSelect = function()
				self:popSubmenu()
			end
		})
		table.insert(new, {
			displayName = "Master Volume",
			onSelect = function()
				local bar = self:pushSubmenu("bar")
				bar.barSteps = 16
				bar.settingCategory = "sound"
				bar.settingName = "masterVolume"
				bar.title = "Master Volume"
			end
		})
		table.insert(new, {
			displayName = "Music Volume",
			onSelect = function()
				local bar = self:pushSubmenu("bar")
				bar.barSteps = 16
				bar.settingCategory = "sound"
				bar.settingName = "musicVolume"
				bar.title = "Music Volume"
			end
		})
		table.insert(new, {
			displayName = "Sound Effects Volume",
			onSelect = function()
				local bar = self:pushSubmenu("bar")
				bar.barSteps = 16
				bar.settingCategory = "sound"
				bar.settingName = "soundVolume"
				bar.title = "Sound Effects Volume"
			end
		})
	elseif name == "settings" then
		new.title = "Settings"
		table.insert(new, {
			displayName = "Back",
			onSelect = function()
				self:popSubmenu()
			end
		})
		table.insert(new, {
			displayName = "Keybindings",
			onSelect = function()
				self:pushSubmenu("keybindings")
			end
		})
		table.insert(new, {
			displayName = "General",
			onSelect = function()
				self:pushSubmenu("general")
			end
		})
		table.insert(new, {
			displayName = "Graphics",
			onSelect = function()
				self:pushSubmenu("graphics")
			end
		})
		table.insert(new, {
			displayName = "Audio",
			onSelect = function()
				self:pushSubmenu("audio")
			end
		})
	elseif name == "bar" then
		new.drawType = "bar"
		new.isBar = true
		new.drawNext = true
		new.popOnConfirmWithoutEntry = true
	elseif name == "info" then
		new.drawType = "info"
		new.drawNext = true
		new.popOnConfirmWithoutEntry = true
	elseif name == "font" then
		new.title = "Font"
		new.needsScroll = true
		new.help = {
			"New CP437 font image files can be placed in \"fonts\" in",
			"the save directory.",
			""
		}
		for _, line in ipairs(consts.cp437Lines) do
			table.insert(new.help, line)
		end
		table.insert(new, {
			displayName = "Back",
			onSelect = function()
				self:popSubmenu()
			end
		})
		local files = love.filesystem.getDirectoryItems("fonts")
		table.sort(files)
		for _, filename in ipairs(files) do
			table.insert(new, {
				displayName = filename,
				onSelect = function()
					self:tryChangeFont(filename)
				end
			})
		end
	elseif name == "palette" then
		new.title = "Palette"
		new.needsScroll = true
		new.help = {
			"New palette image files can be placed in \"palettes\"",
			"in the save directory."
		}
		new.showPaletteSample = true
		table.insert(new, {
			displayName = "Back",
			onSelect = function()
				self:popSubmenu()
			end
		})
		local files = love.filesystem.getDirectoryItems("palettes")
		table.sort(files)
		for _, filename in ipairs(files) do
			table.insert(new, {
				displayName = filename,
				onSelect = function()
					self:tryChangePalette(filename)
				end
			})
		end
	elseif name == "debug" then
		new.title = "Debug Tools"
		table.insert(new, {
			displayName = "Back",
			onSelect = function()
				self:popSubmenu()
			end
		})
		table.insert(new, {
			displayName = "Reload level (keep player pos)",
			onSelect = function()
				local state = self.state
				if not state then
					return
				end
				local forcePos = state.player and {spawnX = state.player.x, spawnY = state.player.y}
				self:forceDeselectCursorEntity()
				self:changeLevel(state.levelName, false, forcePos)
			end
		})
	elseif name == "credits" then
		new.help = {"", " Select any option to open as a link.", ""}
		new.noPop = true
		new.makeMainMenuOnCommand = true
		new.allowMusic = true
		new.showSelectionPoints = true
		new.title = "Credits"
		self:initCreditsSubmenu(new)
	else
		error("Unknown submenu name " .. tostring(name))
	end
	table.insert(self.menuInfo.submenuStack, new)
	return new
end

function game:initCreditsSubmenu(new)
	local lastOption
	for line in love.filesystem.lines("credits-menu-info.txt") do
		if #line == 0 then
			goto continue
		elseif line:sub(1, 1) == "#" then
			goto continue
		elseif line:sub(1, 1) == "\"" then
			local text = line:match("^\" ?(.*)")
			lastOption.displayName = lastOption.displayName .. "\n" .. text
			lastOption.rows = (lastOption.rows or 1) + 1
		elseif line:sub(1, 1) == ">" then
			local text = line:match("^> ?(.*)")
			lastOption = {
				displayName = text
			}
			table.insert(new, lastOption)
		elseif line:sub(1, 1) == "@" then
			local text = line:match("^@ ?(.*)")
			function lastOption.onSelect()
				love.system.openURL(text)
			end
		elseif line:sub(1, 1) == "-" then
			local text = line:match("^- ?(.*)")
			lastOption.displayName = lastOption.displayName .. "\n" .. text
			lastOption.rows = (lastOption.rows or 1) + 1
		elseif line:sub(1, 1) == "?" then
			local text = line:match("^%? ?(.*)")
			lastOption.infoText = (lastOption.infoText and lastOption.infoText .. "\n" or "") .. text
			local option = lastOption
			function lastOption.onSelect()
				local info = self:pushSubmenu("info")
				info.allowMusic = true
				info.text = option.infoText
			end
		end
	    ::continue::
	end
end

function game:initMenu(firstMenu)
	self.menuInfo = {
		oldMode = self.mode,
		submenuStack = {}
	}
	self.mode = "menu"

	self:pushSubmenu(firstMenu)

	local controlsList = {}
	local group
	self.menuInfo.controlsListLen = 0
	for line in love.filesystem.lines("rebindList.txt") do
		if line:sub(1, 1) == "\"" then
			group = {name = line:sub(2, -2)}
			table.insert(controlsList, group)
		else
			local binding, name = line:match("([^ ]*) (.*)")
			table.insert(group, {binding = binding, name = name})
			self.menuInfo.controlsListLen = self.menuInfo.controlsListLen + 1
		end
	end
	self.menuInfo.controlsList = controlsList
end

function game:exitMenu()
	self.mode = self.menuInfo.oldMode
	self.menuInfo = nil
end

function game:updateMenuScroll()
	local curSubmenu = self.menuInfo.submenuStack[#self.menuInfo.submenuStack]
	if curSubmenu.needsScroll then
		local cur = self:getMenuCursorY()
		local max = self:getMaxMenuCursorY()
		local height = self.framebufferHeight
		local margin = 6
		local screenY = cur - curSubmenu.scroll
		if screenY <= margin then
			curSubmenu.scroll = cur - margin
		elseif screenY >= height - margin then
			curSubmenu.scroll = cur - (height - margin) + 1
		end
		curSubmenu.scroll = math.max(0, math.min(max - height + 2, curSubmenu.scroll))

		if curSubmenu.cursorPos == 1 then
			-- Special case for large help texts etc (help is unselectable)
			curSubmenu.scroll = 0
		end
	end
end

function game:pauseOrResumeAudioFromMenu()
	local allow = not self.menuInfo or self.menuInfo and self.menuInfo.submenuStack[#self.menuInfo.submenuStack].allowMusic
	if allow then
		self:resumeSound()
	else
		self:pauseSound()
	end
end

function game:updateMenu(dt)
	if self.menuInfo.rebinding and self.menuInfo.rebindDone then
		self.menuInfo.rebinding = false
		self.menuInfo.controlToRebind = nil
		self.menuInfo.controlToRebindDisplayName = nil
		self.menuInfo.rebindDone = nil
		return
	end

	if commands.checkCommand("menu") then
		local cur = self.menuInfo.submenuStack[#self.menuInfo.submenuStack]
		if cur and cur.makeMainMenuOnCommand then
			self:pushSubmenu("mainMenu")
			return
		elseif self:popSubmenuAllowed() then
			return self:popSubmenu()
		end
	end

	local curSubmenu = self.menuInfo.submenuStack[#self.menuInfo.submenuStack]

	if curSubmenu.isBar then
		local change = 0
		if commands.checkCommand("scrollListBackwards") then
			change = change - 1
		end
		if commands.checkCommand("scrollListForwards") then
			change = change + 1
		end
		if change ~= 0 then
			local steps = curSubmenu.barSteps
			local value = settings[curSubmenu.settingCategory][curSubmenu.settingName]
			value = math.floor(value * steps + 0.5) / steps
			value = math.max(0, math.min(1, value + change / steps))
			settings[curSubmenu.settingCategory][curSubmenu.settingName] = value
			settings("save")
		end
	else
		local cursorPosZero = curSubmenu.cursorPos - 1
		local len = #curSubmenu
		if curSubmenu.showControls then
			len = len + self.menuInfo.controlsListLen
		end
		if commands.checkCommand("scrollListBackwards") then
			cursorPosZero = (cursorPosZero - 1) % len
		end
		if commands.checkCommand("scrollListForwards") then
			cursorPosZero = (cursorPosZero + 1) % len
		end
		curSubmenu.cursorPos = cursorPosZero + 1
	end

	self:updateMenuScroll()

	if commands.checkCommand("confirm") then
		local entry = curSubmenu[curSubmenu.cursorPos]
		if not entry and curSubmenu.showControls then
			local binding, name = self:getSelectedKeybinding()
			self.menuInfo.controlToRebind = binding
			self.menuInfo.controlToRebindDisplayName = name
			self.menuInfo.rebinding = true
		elseif not entry and curSubmenu.popOnConfirmWithoutEntry then
			if self:popSubmenuAllowed() then
				self:popSubmenu()
			end
		elseif entry and entry.onSelect then
			entry:onSelect()
		end
	end
end

function game:getSelectedKeybinding()
	if not self.menuInfo then
		return nil
	end
	local curSubmenu = self.menuInfo.submenuStack[#self.menuInfo.submenuStack]
	if not curSubmenu.showControls then
		return nil
	end

	local controlIndex = curSubmenu.cursorPos - #curSubmenu
	local i = 1
	local binding
	for _, group in ipairs(self.menuInfo.controlsList) do
		for _, b in ipairs(group) do
			if i == controlIndex then
				binding = b
				break
			end
			i = i + 1
		end
		if binding then
			break
		end
	end
	if not binding then
		-- ???
		return nil
	end
	return binding.binding, binding.name
end

function game:rebindToKey(binding, key)
	if consts.fixedControlsUsedKeys[key] then
		return false
	end
	settings.inputBindings[binding] = key
	settings("save")
	return true
end

function game:keyUnbinderPressed()
	local binding = self:getSelectedKeybinding()
	if not binding then
		return
	end
	if settings.inputBindings[binding] == false then
		settings("resetSingle", "inputBindings", binding)
		settings("save")
		return
	end
	self:rebindToKey(binding, false) -- nil would be reset to default
end

function game:getMaxMenuCursorY()
	return self:getMenuCursorY(math.huge)
end

function game:getMenuCursorY(override) -- Should match graphics
	local curSubmenu = self.menuInfo.submenuStack[#self.menuInfo.submenuStack]
	local remaining = override or curSubmenu.cursorPos
	local y = 2

	if curSubmenu.help then
		y = y + #curSubmenu.help + 1
	end
	if curSubmenu.showPaletteSample then
		y = y + 16 + 1
	end

	local lastReturnableY = y

	for _, entry in ipairs(curSubmenu) do
		remaining = remaining - 1
		lastReturnableY = y
		if remaining == 0 then
			return y
		end
		y = y + (entry.rows or 1)
	end
	y = y + 1

	if curSubmenu.showControls then
		for _, group in ipairs(self.menuInfo.controlsList) do
			y = y + 1

			for _ in ipairs(group) do
				remaining = remaining - 1
				lastReturnableY = y
				if remaining == 0 then
					return y
				end
				y = y + 1
			end

			y = y + 1
		end
	end

	-- ???
	return lastReturnableY
end

function game:tryChangeFont(filename, init)
	local prevWidth, prevHeight
	if not init then
		prevWidth, prevHeight = self.fontImage:getDimensions()
	end

	local success, fontImageData = pcall(function() return love.image.newImageData("fonts/" .. filename) end)
	if not success then
		-- Assume this is OK since the default should be in the game's own files
		settings("resetSingle", "graphics", "fontName")
		fontImageData = love.image.newImageData("fonts/" .. settings.graphics.fontName)
		settings("save")
	else
		if not init then
			settings.graphics.fontName = filename
			settings("save")
		end
	end

	if init then
		local canvasWidth, canvasHeight = self:getCanvasSize(fontImageData:getDimensions())
		self:remakeWindow(canvasWidth, canvasHeight)
		self.fontImage = love.graphics.newImage(fontImageData)
	else
		self.fontImage = love.graphics.newImage(fontImageData)
		if not (prevWidth == self.fontImage:getWidth() and prevHeight == self.fontImage:getHeight()) then
			settings.graphics.canvasScale = math.min(settings.graphics.canvasScale, util.getLargestAllowableCanvasScale(self:getCanvasSize(self.fontImage:getDimensions())))
			if not settings.graphics.fullscreen then
				self:remakeWindow()
			end
			self:handleResize()
		end
	end
end

function game:tryChangePalette(filename, settingsAlreadySavedToThis)
	local success, paletteImage = pcall(function() return love.graphics.newImage("palettes/" .. filename) end)
	if not success then
		-- Assume this is OK since the default should be in the game's own files
		settings("resetSingle", "graphics", "paletteName")
		self.paletteImage = love.graphics.newImage("palettes/" .. settings.graphics.paletteName)
		settings("save")
	else
		self.paletteImage = paletteImage
		if settingsAlreadySavedToThis then
			-- Avoid unnecessary write
			return
		end
		settings.graphics.paletteName = filename
		settings("save")
	end
end

return game
