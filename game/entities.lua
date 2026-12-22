local util = require("util")

local consts = require("consts")

local game = {}

function game:getMovementAction(entity)
	for _, listAction in ipairs(entity.actions) do
		if listAction.type == "move" then
			return listAction
		end
	end
	return nil
end

local uncopiedParameters = util.arrayToSet({
	"creatureTypeName"
})
function game:newCreatureEntity(parameters)
	local state = self.state

	local new = {}
	for k, v in pairs(parameters) do
		if not uncopiedParameters[k] then
			new[k] = v
		end
	end

	new.entityType = "creature"
	local creatureType = state.creatureTypes[parameters.creatureTypeName]
	new.creatureType = creatureType

	new.health = creatureType.maxHealth
	if creatureType.maxBlood then
		new.blood = creatureType.maxBlood
		new.bleedingAmount = 0
		new.bleedTimer = 0
		new.bleedHealTimer = 0
	end
	new.drownTimer = 0
	new.dead = false
	new.actions = {}

	if creatureType.summonAbilities then
		new.summonedEntities = {}
		for i, ability in ipairs(creatureType.summonAbilities) do
			new.summonedEntities[i] = {ability = ability}
		end
	end

	if creatureType.inventorySize then
		new.inventory = {}
		for i = 1, creatureType.inventorySize do
			new.inventory[i] = {
				item = nil,
				otherItems = {} -- For stacking
				-- item is the top of a stack (as in FIFO data structure, as well as group of items), with the contents of otherItems being beneath it
			}
		end
	end

	state.entities[#state.entities+1] = new
	table.insert(state.entities.creatures, new)

	if self.state.nonPersistentVariablesOn then
		self:setCreatureInitNonPersistentVariables(new)
	end

	return new
end

function game:newItemEntity(x, y, itemData, extras)
	local state = self.state

	local new = {}
	new.entityType = "item"
	new.itemData = itemData
	new.x = x
	new.y = y

	if extras then
		for k, v in pairs(extras) do
			new[k] = v
		end
	end

	state.entities[#state.entities+1] = new
	return new
end

function game:flushEntityRemoval()
	local state = self.state
	if not state.entitiesToRemove then
		state.entitiesToRemove = {} -- New list
		return
	end
	local i = 1
	while i <= #state.entities do
		local entity = state.entities[i]
		if state.entitiesToRemove[entity] then
			local selectedEntityIndex = self:getSelectedEntityListIndex(self.state.cursor and self.state.cursor.selectedEntity or nil)

			entity.removed = true
			table.remove(state.entities, i)
			for creaturesI, creaturesEntity in ipairs(state.entities.creatures) do
				if creaturesEntity == entity then
					table.remove(state.entities.creatures, creaturesI)
					break
				end
			end

			-- Remove links
			-- Flee info links are pruned when handled
			for _, entity2 in ipairs(state.entities) do
				if entity2.targetEntity == entity then
					entity2.targetEntity = nil
				end
				if entity2.attachedTo == entity then
					entity2.attachedTo = nil
				end
			end
			if entity == state.player then
				state.player = nil
			end
			if state.cursor and state.cursor.selectedEntity == entity then
				self:forceDeselectCursorEntity(selectedEntityIndex)
			end
		else
			i = i + 1
		end
	end
	state.entitiesToRemove = {} -- New list
end

function game:tickItems(tickFunction) -- NOTE: Good to flush entity removal if removing items
	local state = self.state
	for _, entity in ipairs(state.entities) do
		if entity.entityType == "creature" then
			if entity.inventory then
				for slotNumber, slot in ipairs(entity.inventory) do
					local i = 1
					while i <= #slot.otherItems do
						local item = slot.otherItems[i]
						local remove = tickFunction(item, entity.x, entity.y, "inventory", entity)
						if remove then
							table.remove(slot.otherItems, i)
						else
							i = i + 1
						end
					end

					if slot.item then
						local remove = tickFunction(slot.item, entity.x, entity.y, "inventory", entity)
						if remove then
							self:takeItemFromSlot(entity, slotNumber)
						end
					end
				end
			end
			if entity.currentWornItem then
				local remove = tickFunction(entity.currentWornItem, entity.x, entity.y, "worn", entity)
				if remove then
					entity.currentWornItem = nil
				end
			end
		elseif entity.entityType == "item" then
			local remove = tickFunction(entity.itemData, entity.x, entity.y, "ground", entity)
			if remove then
				state.entitiesToRemove[entity] = true
			end
		end
	end
end

function game:checkHorrifiedMusic()
	if not self.state.player or self.state.player.dead then
		return
	end
	if self.state.reachedSafety then
		return
	end
	if self.state.horrifiedMusicDone then
		return
	end
	if not self.state.player then
		return
	end
	local horrified = false
	for _, entity in ipairs(self.state.entities.creatures) do
		if entity == self.state.player then
			goto continue
		end
		if entity.seePlayerMusic then
			goto continue
		end
		if not self:entityCanSeeEntity(self.state.player, entity) then
			goto continue
		end
		local relation = self:getTeamRelation(self.state.player.team, entity.team)
		if entity.dead and relation == "friendly" then
			horrified = true
			break
		elseif not entity.dead and relation == "enemy" then
			horrified = true
			break
		end
	    ::continue::
	end
	if not horrified then
		return
	end
	self.state.horrifiedMusicDone = true
	if self.state.seePlayerMusicEntity then
		return
	end
	if self.music and self.music:isPlaying() and not self.musicFadeoutTimer then
		return
	end
	self.horrorMusicName = self.state.horrifiedMusicName or "splintered-murk"
	self:setMusic(self.horrorMusicName)
	if self.music then
		self.music:setVolume(0)
	end
	self.horrorMusicFadeInTimer = 0
	self.horrorMusicFadeInTimerLength = self.horrorMusicFadeInTimerLength or 5
end

function game:playerDied()
	if self.state.reachedSafety then
		self:fadeMusicOut(consts.gameOverScreenTimerLength * 0.75)
	else
		self:stopMusic()
		self:playSound("playerDeath")
		self.preGameOverScreenTimer = 0
	end
end

function game:updateEntitiesAndProjectiles()
	local state = self.state

	state.entitiesToRemove = state.entitiesToRemove or {}
	local function kill(entity, forceRemove, cause, broadcastEventNow)
		assert(not entity.dead, "Entity is already dead")
		assert(entity.entityType == "creature", "Can't kill non-creatures")
		entity.dead = true
		entity.deathTick = state.tick
		if entity == self.state.player then
			self:playerDied()
		end
		if entity == state.seePlayerMusicEntity then
			self:fadeMusicOut(state.seePlayerMusicEntity.seePlayerMusicFadeOutLength or 0)
			state.seePlayerMusicEntity = nil
		end
		if entity.onKill then
			entity.onKill(self, entity)
		end
		entity.actions = {}
		if entity.inventory then
			for i = 1, #entity.inventory do
				self:dropAllItemsFromSlot(entity, i, entity.x, entity.y)
			end
		end
		local armourItem = entity.currentWornItem
		entity.currentWornItem = nil
		if armourItem then
			self:newItemEntity(entity.x, entity.y, armourItem)
		end
		if forceRemove then
			state.entitiesToRemove[entity] = true
		end

		local eventData

		if not entity.creatureType.vanishOnNonGibDeath then
			eventData = {
				sourceEntity = entity,
				x = entity.x,
				y = entity.y,
				type = "death",
				deathCause = cause,
				wasPlayer = entity == state.player
			}
		else
			eventData = {
				sourceEntity = entity,
				x = entity.x,
				y = entity.y,
				type = "vanishment"
			}
			state.entitiesToRemove[entity] = true
		end
		if broadcastEventNow then
			self:broadcastEvent(eventData)
		else
			return eventData
		end
	end

	local processedActions = {}
	local function processActions(actionTypeName)
		if processedActions[actionTypeName] then
			error("Duplicate processing of action type " .. actionTypeName)
		end
		processedActions[actionTypeName] = true
		local processFunction = state.actionTypes[actionTypeName].process
		for _, entity in ipairs(state.entities) do
			if entity.entityType ~= "creature" or entity.dead then
				goto continue
			end
			local i = 1
			while i <= #entity.actions do
				local action = entity.actions[i]
				local removed = false
				if action.type == actionTypeName then
					if self.state.fastActions then -- Debug
						action.timer = 1
					end
					local resultInfo = processFunction(self, entity, action)
					if resultInfo then
						if actionTypeName == "interact" then -- or actionTypeName == "useHeldItem" then -- useHeldItem removes interactee by itself
							if resultInfo.deleteInteractee then
								if actionTypeName == "interact" then
									state.entitiesToRemove[action.targetEntity] = true
								end
							end
						end
					end
					if action.replaceAction then
						if action.replaceAction then
							entity.actions[i] = action.replaceAction
						else
							removed = true
						end
					else
						if action.doneType then
							table.remove(entity.actions, i)
							removed = true
						end
					end
				end
				if not removed then
					i = i + 1
				end
			end
		    ::continue::
		end
	end

	-- Reset buttons and tick levers
	self:tickItems(function(item, x, y)
		if item.itemType.isButton and item.pressed and not item.frozenState then
			item.pressed = false
			self:broadcastButtonStateChangedEvent(item, nil, false, x, y)
			if item.onUnpress then
				item.onUnpress(self, item, x, y)
			end
		elseif item.itemType.isLever then
			if item.active and item.onTickActive then
				item.onTickActive(self, item, x, y)
			elseif not item.active and item.onTickInactive then
				item.onTickInactive(self, item, x, y)
			end
		end
	end)

	for _, entity in ipairs(state.entities.creatures) do
		if entity.creatureType.passiveMindAttackRange then
			for _, otherEntity in ipairs(state.entities.creatures) do
				if entity == otherEntity then
					goto continue
				end
				if not self:entityCanSeeEntity(entity, otherEntity) then
					goto continue
				end
				local teamRelation = self:getTeamRelation(entity.team, otherEntity.team)
				local teamRelationNumber =
					teamRelation == "friendly" and 1 or
					teamRelation == "neutral" and 0 or
					teamRelation == "enemy" and -1
				local relationThreshold = entity.creatureType.passiveMindAttackTeamThreshold or "enemy"
				local thresholdNumber =
					relationThreshold == "friendly" and 1 or
					relationThreshold == "neutral" and 0 or
					relationThreshold == "enemy" and -1
				if teamRelationNumber > thresholdNumber then
					goto continue
				end
				self:mindAttackOtherEntity(entity, otherEntity, entity.creatureType.passiveMindAttackDamageRate or 0)
				::continue::
			end
		end
	end

	-- AI visibility etc
	for _, entity in ipairs(state.entities) do
		assert(not (entity.targetEntity and entity.targetEntity.removed), "An entity is targetting a removed entity")

		if entity == state.player or entity.noAI or entity.dead or entity.entityType ~= "creature" then
			-- TODO: Clear AI state?
			goto continue
		end

		-- Maintain investigation info
		if entity.investigateLocation then
			-- Clear if irrelevant

			local eventData = entity.investigateLocation.eventData
			if not eventData then
				entity.investigateLocation = nil
			else
				local wasFromCreature = eventData.sourceEntity and eventData.sourceEntity.entityType == "creature"

				local wasFromNonFriendly = wasFromCreature and self:getTeamRelation(entity.team, eventData.sourceEntity.team) ~= "friendly"
				local wasFromDeadNonFriendly = wasFromNonFriendly and eventData.sourceEntity.dead

				local wasFromFriendly = wasFromCreature and self:getTeamRelation(entity.team, eventData.sourceEntity.team) == "friendly"
				local wasAlert = eventData.type == "enemyAlert"
				local wasAlertFromFriendlyAboutDeadNonFriendly = wasAlert and wasFromFriendly and eventData.spottedEntity.dead

				local canSeeCheckedForEntity = entity.investigateLocation.checkingFor and self:entityCanSeeEntity(entity, entity.investigateLocation.checkingFor) -- Prevent groups going back to where the player was first seen when the player goes out of view

				if wasFromDeadNonFriendly or wasAlertFromFriendlyAboutDeadNonFriendly or canSeeCheckedForEntity then
					entity.investigateLocation = nil
				end
			end

			if entity.investigateLocation then -- Check that we still have it
				entity.investigateLocation.timeoutTimer = entity.investigateLocation.timeoutTimer + 1
				if entity.investigateLocation.timeoutTimer >= consts.investigationTimeoutThreshold then
					entity.investigateLocation = nil
				else
					-- Any other maintenance to do
				end
			end
		end

		-- Fleeing behaviour
		-- Maintain current list and save its entries
		local fleeEntities = {}
		if entity.fleeFromEntities then
			for _, fleeInfo in ipairs(entity.fleeFromEntities) do
				if not fleeInfo.entity.removed and self:shouldEntityFlee(entity, fleeInfo.entity) then
					fleeEntities[fleeInfo.entity] = true
					if self:entityCanSeeEntity(entity, fleeInfo.entity) then
						fleeInfo.lastKnownX, fleeInfo.lastKnownY = fleeInfo.entity.x, fleeInfo.entity.y
					end
				else
					fleeInfo.remove = true
				end
			end
		end
		-- Look for new entries not in the current list
		for _, fleeEntity in ipairs(state.entities.creatures) do
			if fleeEntities[fleeEntity] or not self:shouldEntityFlee(entity, fleeEntity) then
				goto continue
			end
			if self:entityCanSeeEntity(entity, fleeEntity) then
				if self:entityFleePathCheck(entity, fleeEntity) then
					entity.fleeFromEntities = entity.fleeFromEntities or {}
					entity.fleeFromEntities[#entity.fleeFromEntities+1] = {lastKnownX = fleeEntity.x, lastKnownY = fleeEntity.y, entity = fleeEntity}
				end
			end
		    ::continue::
		end
		-- Delete flee infos marked for removal
		if entity.fleeFromEntities then
			local fleeI = 1
			while fleeI <= #entity.fleeFromEntities do
				local fleeInfo = entity.fleeFromEntities[fleeI]
				if fleeInfo.remove then
					table.remove(entity.fleeFromEntities, fleeI)
				else
					fleeI = fleeI + 1
				end
			end
		end

		if entity.targetEntity and (entity.targetEntity.dead and not entity.creatureType.attackDeadTargets) then
			entity.targetEntity = nil
			entity.lastKnownTargetLocation = nil
		end

		if entity.targetEntity then
			local dist = self:distance(entity.x, entity.y, entity.targetEntity.x, entity.targetEntity.y)
			local sensed = entity.creatureType.targetLocationSenseRange and dist <= entity.creatureType.targetLocationSenseRange
			if sensed or self:entityCanSeeEntity(entity, entity.targetEntity) then
				entity.lastKnownTargetLocation = {
					x = entity.targetEntity.x,
					y = entity.targetEntity.y
				}
			end
			if self:getTeamRelation(entity.team, entity.targetEntity.team) ~= "enemy" then
				entity.targetEntity = nil
				entity.lastKnownTargetLocation = nil
			end
			goto continue
		end

		-- No target
		-- Targetting system would (probably) need a bit of work if it wasn't all many-on-one (monsters vs player). I'll say "TODO" (for searching the code for such comments)
		for _, potentialTarget in ipairs(state.entities.creatures) do
			if
				potentialTarget.dead or
				potentialTarget == entity or
				not (
					self:getTeamRelation(entity.team, potentialTarget.team) == "enemy" and
					self:entityCanSeeEntity(entity, potentialTarget)
				)
			then
				goto continue
			end

			if entity.creatureType.alertAction then
				self:broadcastEvent({
					x = entity.x,
					y = entity.y,
					sourceEntity = entity,
					type = "enemyAlert",
					alertType = entity.creatureType.alertAction,
					soundRange = entity.creatureType.alertActionUsesVocalisation and entity.creatureType.vocalisationRange or nil,
					spottedEntity = potentialTarget,
					spottedEntityLocation = {x = potentialTarget.x, y = potentialTarget.y}
				})
			end
			entity.targetEntity = potentialTarget
			if state.player and potentialTarget == state.player and entity.seePlayerMusic and not state.seePlayerMusicEntity then
				state.seePlayerMusicEntity = entity
				self:setMusic(entity.seePlayerMusic, entity.seePlayerMusicForceFadeStop)
			end
			entity.lastKnownTargetLocation = {
				x = entity.targetEntity.x,
				y = entity.targetEntity.y
			}

			do break end -- Don't check for any more potential targets

			::continue::
		end

	    ::continue::
	end
	-- For entities that can't see their targets, look for other creatures on a friendly team with the same target entity within sight range that can see the target entity to get the target entity's location from
	for _, entity in ipairs(state.entities) do
		if not (entity.entityType == "creature" and not entity.dead and entity.targetEntity) then
			goto continue
		end
		for _, otherEntity in ipairs(state.entities.creatures) do
			if
				otherEntity.entityType == "creature" and
				not otherEntity.dead and
				entity.targetEntity == otherEntity.targetEntity and -- Won't be nil == nil because we already know entity has a target entity
				self:getTeamRelation(entity.team, otherEntity.team) == "friendly" and
				self:entityCanSeeEntity(entity, otherEntity) and
				self:entityCanSeeEntity(otherEntity, entity.targetEntity)
			then
				entity.lastKnownTargetLocation = {
					x = entity.targetEntity.x,
					y = entity.targetEntity.y
				}
				break
			end
		end
	    ::continue::
	end
	for _, entity in ipairs(state.entities) do
		if entity.lastKnownTargetLocation then
			entity.lastKnownTargetLocation.infoAge = (entity.lastKnownTargetLocation.infoAge or 0) + 1
		end
	end
	state.preMoveImpedingEntityLocations = self:getImpedingEntityLocations() -- Cleared after move is processed
	-- AI actions (player input already happened)
	local globalAIInfo = {}
	globalAIInfo.pathfindingSeparation = self:getPathfindingSeparation()
	for _, entity in ipairs(state.entities) do
		if entity.entityType ~= "creature" then
			goto continue
		end
		if entity == state.player or entity.noAI then
			goto continue
		end
		if not self:canAct(entity) then
			goto continue
		end
		self:getAIActions(entity, globalAIInfo)
	    ::continue::
	end

	-- Actions (and other things)
	processActions("useHeldItem")
	processActions("shoot")
	processActions("mindAttack")
	state.chargeMoveDestinations = {}
	processActions("melee")
	for entity, newPos in pairs(state.chargeMoveDestinations) do
		entity.x, entity.y = newPos.x, newPos.y
	end
	state.chargeMoveDestinations = nil
	processActions("summon")
	self:updateProjectiles()
	local function moveFlyingEntities()
		local flyingInfosToStop = {}
		for _, entity in ipairs(state.entities) do
			if not entity.flyingInfo then
				goto continue
			end
			self:moveObjectAsProjectile(entity.flyingInfo, nil, nil, flyingInfosToStop) -- No checkForEntityHit
		    ::continue::
		end
		for _, entity in ipairs(state.entities) do
			if not entity.flyingInfo then
				goto continue
			end
			entity.x = entity.flyingInfo.currentX
			entity.y = entity.flyingInfo.currentY
			if flyingInfosToStop[entity.flyingInfo] then
				if entity.flyingInfo.doneFunction then
					entity.flyingInfo.doneFunction(self, entity)
				end
				entity.flyingInfo = nil
			end
		    ::continue::
		end
	end
	local function actionsProcessSecondPart()
		-- Moved to this function (called after death checks) to change some things
		processActions("steady")
		processActions("move")
		processActions("jump")
		moveFlyingEntities()
		state.preMoveImpedingEntityLocations = nil
		processActions("swapInventorySlot")
		processActions("reload")
		processActions("unload")
		processActions("drop")
		processActions("doffItem")
		processActions("donItem")
		state.entityPickUps = {}
		processActions("pickUp")
		processActions("interact")
		for _, itemPickup in ipairs(state.entityPickUps) do
			if #itemPickup > 1 then
				-- TODO: If one of the entities is the player, announce pickup clash
				-- Only really needed if other entities can pick up items.
			else
				local entity = itemPickup[1]
				if entity then
					local slot = self:getBestFreeInventorySlotForItem(entity, itemPickup.item.itemData)
					if slot and self:addItemToSlot(entity, slot, itemPickup.item.itemData) then
						itemPickup.item.pickedUp = true
						state.entitiesToRemove[itemPickup.item] = true
					end
				end
			end
		end
		self:flushEntityRemoval()
	end

	self:tickItems(function(item, x, y, locationType, locationEntity)
		if item.itemType.psychicDamageIfInInventory then
			if locationType == "worn" or locationType == "inventory" then
				self:mindAttackOtherEntity(nil, locationEntity, item.itemType.psychicDamageIfInInventory)
			end
		end
	end)

	-- Damage, drowning, bleeding, explosions, gibbing, falling down pits, and screaming
	for _, entity in ipairs(state.entities) do
		local deathEventData

		if entity.attachedTo then
			if not (entity.attachedTo.x == entity.x and entity.attachedTo.y == entity.y) then
				entity.attachedTo = nil
			end
		end
		if self:checkWillFall(entity) then
			if entity.entityType == "creature" and not entity.dead then
				local tile = self:getTile(entity.x, entity.y)
				-- if tile and tile.fallLevelChange then
					-- self:sendEntityToLevel(entity, tile.fallLevelChange)
					-- if entity == state.player then
				if tile and tile.fallLevelChange and entity == state.player then
					self:startLevelChange(tile.fallLevelChange)
				else
					deathEventData = kill(entity, true, "fell")
				end
			else
				state.entitiesToRemove[entity] = true
			end
		end

		if entity.entityType ~= "creature" then
			goto continue
		end
		if not entity.dead and entity.drownTimer and entity.creatureType.breathingTimerLength then
			if self:isDrowning(entity) then
				-- Mismatch; not breathing
				entity.drownTimer = math.min(entity.creatureType.breathingTimerLength, entity.drownTimer + 1)
				-- Drowning kill code is with health and blood based kills
			else
				-- Breathing. Recover drownTimer
				entity.drownTimer = math.max(0, entity.drownTimer - consts.drownTimerRecoveryRate)
			end

			if entity == state.player then
				-- NOTE: For announcement purposes, we assume the player is a human either drowning in a liquid or breathing in air, because that's the intended use of this code. Drowning still works if the player controls a fish, but the announcements will be wrong. We also assume that entering/exiting fluid is the player in an airlock.

				local newFluidMaterial = self:getCurrentLiquid(entity) and state.materials[self:getCurrentLiquid(entity)].displayName
				local oldFluidMaterial = entity.initialSubmergedFluid and state.materials[entity.initialSubmergedFluid].displayName

				-- Entering/exiting fluid
				if self:isDrowning(entity) and not entity.initialDrowning then
					self:announce("You breathe in before the " .. newFluidMaterial .. " fully consumes you.", "darkBlue")
				elseif not self:isDrowning(entity) and entity.initialDrowning then
					-- TODO: Announce based on how much time you had left
					-- self:announce("The " .. oldFluidMaterial .. " drains around you.", "blue")
					self:announce("You emerge from the " .. oldFluidMaterial .. ".", "blue")
				end

				-- Escalating drowning
				if self:isDrowning(entity) then
					local init = entity.initialDrownTimerThisTick
					local cur = entity.drownTimer
					local len = entity.creatureType.breathingTimerLength
					if init < len * 0.35 and cur >= len * 0.35 then
						self:announce("You begin to feel uncomfortable without air.", "darkBlue")
					end
					if init < len * 0.6 and cur >= len * 0.6 then
						self:announce("You feel sick. Your vision feels off.", "darkBlue")
					end
					if init < len * 0.8 and cur >= len * 0.8 then
						self:announce("You begin to panic, desperate for air.\nYou are suffering.", "darkCyan")
					end
					if init < len * 0.9 and cur >= len * 0.9 then
						self:announce("Your lungs refuse to hold.\nYou blurt out air and swallow " .. newFluidMaterial .. ".", "red")
					end
				end

				-- De-escalating drownTimer
				if not self:isDrowning(entity) then
					local init = entity.initialDrownTimerThisTick
					local cur = entity.drownTimer
					local len = entity.creatureType.breathingTimerLength
					if cur == 0 and init > 0 then
						self:announce("You are fully breathing again.", "lightGrey")
					end
					if init > len * 1/3 and cur <= len * 1/3 then
						self:announce("You can breathe less desperately.", "blue")
					end
					if init > len * 2/3 and cur <= len * 2/3 then
						self:announce("Relief washes over you as you receive air.", "darkBlue")
					end
				end
			end
		end

		if not entity.dead and entity.psychicDamage and entity.creatureType.psychicDamageDeathPoint then
			local noPsychicDamageTimerJustFinished
			if entity.psychicDamageTakenThisTick and entity.psychicDamageTakenThisTick > 0 then
				entity.noPsychicDamageTimer = consts.noPsychicDamageTimerLength
			else
				local was = entity.noPsychicDamageTimer and entity.noPsychicDamageTimer > 0
				entity.noPsychicDamageTimer = math.max(0, (entity.noPsychicDamageTimer or 0) - 1)
				local is = entity.noPsychicDamageTimer == 0 or not entity.noPsychicDamageTimer
				if was and not is then
					noPsychicDamageTimerJustFinished = true
				end
			end

			-- Damage should have been dealt at by this point in the tick
			local before = entity.psychicDamage
			if not entity.noPsychicDamageTimer or entity.noPsychicDamageTimer <= 0 then
				entity.psychicDamage = math.max(0, entity.psychicDamage - consts.telepathicMindAttackRecoveryRate)
			end
			local damageJustHitZero
			if before > 0 and entity.psychicDamage <= 0 then
				damageJustHitZero = true
			end
			-- Death occurs later in the code

			if entity == state.player then
				local init = (entity.initialPsychicDamageThisTick or 0)
				local cur = entity.psychicDamage
				local max = entity.creatureType.psychicDamageDeathPoint

				-- Escalating damage
				-- if init < max * 0.05 and cur >= max * 0.05 then
				if init <= 0 and cur > 0 then
					self:announce("You feel a gnawing anxiety...", "darkYellow")
				end
				if init < max * 0.3 and cur >= max * 0.3 then
					self:announce("You begin to hallucinate and can't think straight.", "darkYellow")
				end
				if init < max * 0.6 and cur >= max * 0.6 then
					self:announce("You slip into abject depression.", "yellow")
				end
				if init < max * 0.9 and cur >= max * 0.9 then
					-- Canon fact: the player is *never* "severed from love and the divine"; they merely are made to feel so by psychic attacks
					self:announce("You feel severed from love and the divine.\nYou surrender yourself to meaninglessness.", "red")
				end

				-- De-escalating
				-- if (entity.noPsychicDamageTimer or 0) <= 0 then
				-- 	if cur == 0 and (init > 0 or noPsychicDamageTimerJustFinished) then
				-- 		self:announce("Your perception returns to normal.", "lightGrey")
				-- 	end
				-- 	if init > max * 1/3 and cur <= max * 1/3 then
				-- 		self:announce("You remember yourself.", "darkYellow")
				-- 	end
				-- 	if init > max * 2/3 and cur <= max * 2/3 then
				-- 		self:announce("Your confusion begins to ease, ever so slightly.", "yellow")
				-- 	end
				-- end

				local noPsychicDamageTimerAlreadyFinished = not noPsychicDamageTimerJustFinished and (entity.noPsychicDamageTimer or 0) <= 0
				if
					noPsychicDamageTimerJustFinished and cur == 0 or
					(noPsychicDamageTimerAlreadyFinished and damageJustHitZero)
				then
					-- TODO: Will this always be announced?
					self:announce("Your perception is yours again.", "lightGrey")
				end
			end
		end

		local tile = self:getTile(entity.x, entity.y)
		if tile and tile.explosionInfo then
			for _, damageInfo in ipairs(tile.explosionInfo.damagesThisTick) do
				self:damageEntity(entity, damageInfo.damage, damageInfo.sourceEntity, damageInfo.bleedRateAdd, damageInfo.instantBloodLoss)
			end
		end

		-- Must match isEntityBleedingOut
		if entity.blood then -- Bleed even if dead
			-- Lose blood to bleeding
			local bled = math.floor((entity.bleedTimer + entity.bleedingAmount) / consts.bleedTimerLength)
			entity.bleedTimer = (entity.bleedTimer + entity.bleedingAmount) % consts.bleedTimerLength
			entity.blood = math.max(0, entity.blood - bled)
			if not entity.dead then
				local healRate = (entity.creatureType.bleedHealRate or 0) -- The effect of bandages etc could go here
				local healed
				if healRate > 0 then
					healed = math.floor((entity.bleedHealTimer + healRate) / consts.bleedHealTimerLength)
					entity.bleedHealTimer = (entity.bleedHealTimer + healRate) % consts.bleedHealTimerLength
				end
				entity.bleedingAmount = math.max(0, entity.bleedingAmount - (healed or 0))

				if entity.bleedingAmount <= 0 then
					entity.bleedTimer = 0
				end
			end

			-- Spatter blood lost this tick to the floor
			local lossPerSpatter = 4
			local sameTileSpatterThreshold = 3

			local bloodLoss = math.max(0, entity.initialBloodThisTick - entity.blood)
			if bloodLoss > 0 then
				local bloodRemaining = bloodLoss
				while bloodRemaining > 0 do
					local lossThisSpatter
					local forceSameTile = false
					if bloodRemaining == bloodLoss then
						-- First lot, make it lose 1 and be on the same tile
						lossThisSpatter = 1
						forceSameTile = true
					else
						lossThisSpatter = math.min(bloodRemaining, lossPerSpatter)
					end
					bloodRemaining = bloodRemaining - lossThisSpatter
					local x, y
					if forceSameTile or lossThisSpatter < sameTileSpatterThreshold then
						x, y = entity.x, entity.y
					else
						local minX = math.max(0, entity.x - 1)
						local maxX = math.min(state.map.width - 1, entity.x + 1)

						local minY = math.max(0, entity.y - 1)
						local maxY = math.min(state.map.height - 1, entity.y + 1)

						x = love.math.random(minX, maxX)
						y = love.math.random(minY, maxY)
					end
					self:addSpatterWithSpread(x, y, entity.creatureType.bloodMaterialName, lossThisSpatter, consts.bleedSpreadThreshold)
				end
			end
		end

		for _, sourceInfo in ipairs(state.damagesQueue) do
			for _, destination in ipairs(sourceInfo) do
				if entity ~= destination.entity then
					goto continue
				end

				local sourceEntityOrTypeName = sourceInfo.source
				local damage = destination.total
				self:broadcastEvent({
					-- sourceEntity means "entity associated with the event" in broadcastEvent, and in damageEntity it means "entity which is the source of damage". They're not the same here!
					sourceEntity = entity,
					damageDealer = sourceEntityOrTypeName,
					x = entity.x,
					y = entity.y,
					type = "damageReceived",
					damageDealt = damage,
				})
				do break end -- We loop over to find more sources in case lots of other entities damaged this entity this tick

			    ::continue::
			end
		end
		-- state.damagesQueue is set to a new table after all entities are handled by this loop

		local killedThisTick = false
		if not entity.dead then
			local cause
			if entity.health <= 0 then
				cause = "struckDown"
			elseif entity.blood and entity.blood <= 0 then
				cause = "bledOut"
			elseif entity.drownTimer and entity.creatureType.breathingTimerLength and entity.drownTimer >= entity.creatureType.breathingTimerLength then
				cause = entity.creatureType.aquatic and "airDrowned" or "drowned"
			elseif entity.psychicDamage and entity.creatureType.psychicDamageDeathPoint and entity.psychicDamage >= entity.creatureType.psychicDamageDeathPoint then
				cause = "psychicDamage"
			end
			if cause then
				deathEventData = kill(entity, false, cause)
				killedThisTick = true
			end
		end

		local gibbed = false
		local gibThreshold = -entity.creatureType.maxHealth * 3.2
		local gibForceMeasure = -entity.creatureType.maxHealth * 3
		if entity.health <= gibThreshold or entity.creatureType.gibOnDeath and killedThisTick then
			gibbed = true
			state.entitiesToRemove[entity] = true

			if not entity.creatureType.noFlesh then
				local entityFleshMaterial = entity.creatureType.fleshMaterialName or "fleshRed"

				self:broadcastEvent({
					sourceEntity = entity,
					x = entity.x,
					y = entity.y,
					type = "gibbing",
					gibMaterial = entityFleshMaterial,
					soundRange = 2
				})

				local gibForce = (gibForceMeasure - entity.health) / entity.creatureType.maxHealth ^ 0.7 -- Non-integer
				if entity.creatureType.minGibForce then
					gibForce = math.max(gibForce, entity.creatureType.minGibForce)
				end
				-- local sum = 0
				-- local count = 0
				-- for k, v in pairs(state.creatureTypes) do
				-- 	if v.size > 0 then
				-- 		local val = v.size / v.maxHealth
				-- 		sum = sum + val
				-- 		count = count + 1
				-- 	end
				-- end
				-- print(sum / count)
				local fleshAmount = math.floor((entity.creatureType.size / 4.84) ^ 0.85 * 3.2) -- 4.84 is (was) around the average of size/maxHealth for all creature types with positive size. Flesh amount should be based on size but I didn't want to retune it, so I did this!
				local extraBlood = entity.creatureType.gibBloodRelease or entity.creatureType.maxBlood and math.floor(entity.creatureType.maxBlood * 0.5) or 0
				local bloodAmount = (entity.blood or 0) + extraBlood
				local bloodSaveAmount = math.ceil(bloodAmount * 0.6)
				bloodAmount = bloodAmount - bloodSaveAmount -- For more blood-only gibs
				local gibs = {}
				local gibCount = math.max(1, math.min(fleshAmount, math.floor(gibForce * 1/3) + 2))
				local function newGib(forceMovement)
					local gibForceHalfPoint = 24
					local rangeNotForceFactor = 2

					local gibForce = gibForce / rangeNotForceFactor
					local speed = (love.math.random() * 0.25 + 1) * (gibForce < gibForceHalfPoint and gibForce or (gibForceHalfPoint + (gibForce - gibForceHalfPoint) * 0.5))
					local range = math.min(6, math.ceil(speed / 16)) * rangeNotForceFactor
					if forceMovement then
						speed = math.max(3, speed)
						range = math.min(1, range)
					end
					local angle = love.math.random() * consts.tau
					local subtickMoveTimerLength = math.ceil(25 * consts.projectileSubticks / speed)
					local r = consts.spreadRetargetDistance
					local startX, startY = entity.x, entity.y
					local endX = math.floor(math.cos(angle) * r + 0.5) + startX -- Round
					local endY = math.floor(math.sin(angle) * r + 0.5) + startY
					local new = {
						startDropped = not forceMovement and speed < 4,
						x = startX,
						y = startY,
						startX = startX,
						startY = startY,
						range = range,
						aimX = endX,
						aimY = endY,
						subtickMoveTimerLength = subtickMoveTimerLength,
						subtickMoveTimerLengthChange = 24,
						subtickMoveTimerLengthMax = subtickMoveTimerLength * 2,
						fleshMaterial = entityFleshMaterial,
						fleshAmount = 0,
						bloodMaterial = entity.creatureType.bloodMaterialName,
						bloodAmount = 0,
						fleshTile = consts.gibFleshTiles[love.math.random(#consts.gibFleshTiles)]
					}
					-- For blood trails
					if entity.creatureType.bloodMaterialName then
						local bloodAmountMoved = math.min(bloodAmount, love.math.random(1, 3))
						bloodAmount = bloodAmount - bloodAmountMoved
						new.bloodAmount = new.bloodAmount + bloodAmountMoved
					end
					return new
				end
				for i = 1, gibCount do
					gibs[i] = newGib(i == 1)
				end
				local fleshDistributionChunkSize = 2
				while fleshAmount > 0 do
					local gib = gibs[love.math.random(#gibs)]
					local fleshAmountMoved = math.min(fleshAmount, fleshDistributionChunkSize)
					fleshAmount = fleshAmount - fleshAmountMoved
					gib.fleshAmount = gib.fleshAmount + fleshAmountMoved
				end
				local bloodDistributionChunkSize = 1
				if entity.creatureType.bloodMaterialName then
					while bloodAmount > 0 do
						local gib = gibs[love.math.random(#gibs)]
						local bloodAmountMoved = math.min(bloodAmount, bloodDistributionChunkSize)
						bloodAmount = bloodAmount - bloodAmountMoved
						if gib then
							gib.bloodAmount = gib.bloodAmount + bloodAmountMoved
						else
							newGib().bloodAmount = bloodAmountMoved
						end
					end
				end
				local placedFirst = false
				while bloodSaveAmount > 0 do
					local bloodTaken = math.min(bloodSaveAmount, love.math.random(1, 3))
					bloodSaveAmount = bloodSaveAmount - bloodTaken
					local newBloodOnlyGib = newGib(not placedFirst)
					placedFirst = true
					newBloodOnlyGib.bloodAmount = bloodTaken
					gibs[#gibs+1] = newBloodOnlyGib
				end
				local i = 1
				while i <= #gibs do
					local gib = gibs[i]
					if gib.fleshAmount <= 0 and gib.bloodAmount <= 0 then
						table.remove(gibs, i)
					else
						i = i +1
					end
				end
				gibs = util.shuffle(gibs)
				for _, gib in ipairs(gibs) do
					if not gib.startDropped then -- or gib.startX == gib.aimX and gib.startY == gib.aimY then
						self:initProjectileTrajectory(gib, gib.startX, gib.startY, gib.aimX, gib.aimY)
						state.gibs[#state.gibs+1] = gib
					else
						gib.currentX = gib.startX
						gib.currentY = gib.startY
						self:dropGib(gib)
					end
				end
			end
		end

		if
			not gibbed and entity.damageTakenThisTick and
			(
				entity.dead or
				entity.creatureType.painDamageThreshold and entity.damageTakenThisTick >= entity.creatureType.painDamageThreshold
			)
		then
			if not entity.dead or entity.deathTick == state.tick then
				self:broadcastEvent({
					sourceEntity = entity,
					x = entity.x,
					y = entity.y,
					type = "pain",
					soundRange = entity.creatureType.vocalisationRange,
					painSound = entity.creatureType.vocalisationRange and "scream",
					isDeath = entity.dead
				})
			end
		end

		if deathEventData then
			self:broadcastEvent(deathEventData)
		end

		::continue::
	end
	state.damagesQueue = {} -- Accumulate anything for next tick
	self:flushEntityRemoval()

	for _, entity in ipairs(state.entities.creatures) do
		-- self:unsetCurrentSwimInfo(entity)
		self:setCurrentSwimInfo(entity)
	end
	actionsProcessSecondPart()

	self:entitiesDeselectEmptyInventorySlots()

	self:tickItems(function(item, x, y)
		if item.shotCooldownTimer then
			item.shotCooldownTimer = item.shotCooldownTimer - 1
			if item.shotCooldownTimer <= 0 then
				item.shotCooldownTimer = nil
				if not item.itemType.manual then
					self:cycleGun(item, x, y)
				end
				if item.itemType.rotateForwardsWhenCooldownFinished then
					self:rotateMagazineDataList(item, "forwards")
				end
			end
		end
		if item.itemType.energyWeapon then
			if not item.insertedMagazine then
				item.chargeState = "hold"
			else
				if item.chargeState == "fromBattery" then
					local rate = math.min(item.itemType.energyChargeRate, item.insertedMagazine.itemType.energyDischargeRate)
					local spaceInWeapon = math.max(0, item.itemType.maxEnergy - item.storedEnergy)
					local give = math.min(rate, item.insertedMagazine.storedEnergy)
					local finalGive = math.min(spaceInWeapon, give)
					item.storedEnergy = item.storedEnergy + finalGive
					item.insertedMagazine.storedEnergy = item.insertedMagazine.storedEnergy - finalGive
				elseif item.chargeState == "toBattery" then
					local rate = math.min(item.itemType.energyDischargeRate, item.insertedMagazine.itemType.energyChargeRate)
					local spaceInBattery = math.max(0, item.insertedMagazine.itemType.maxEnergy - item.insertedMagazine.storedEnergy)
					local give = math.min(rate, item.storedEnergy)
					local finalGive = math.min(spaceInBattery, give)
					item.insertedMagazine.storedEnergy = item.insertedMagazine.storedEnergy + finalGive
					item.storedEnergy = item.storedEnergy - finalGive
				end
			end
		end
	end)

	self:tickItems(function(item, x, y, locationType, locationEntity)
		if item.armourWearToAdd then
			local armourInfo = self:getTotalArmourInfo(item)
			if item.itemType.noArmourWear then
				item.armourWear = 0
			else
				item.armourWear = math.min(armourInfo.durability, (item.armourWear or 0) + item.armourWearToAdd)
			end
			item.armourWearToAdd = nil
			if item.armourWear >= armourInfo.durability and not item.itemType.noArmourWear then
				self:broadcastEvent({
					sourceEntity = locationEntity,
					type = "armourBroke",
					armourItem = item,
					sourceEntityItemHoldType = locationType,
					soundRange = 3,
					x = x,
					y = y
				})
				return true -- Destroy
			end
			return false
		end
	end)
	self:flushEntityRemoval()

	for _, actionType in ipairs(state.actionTypes) do
		assert(processedActions[actionType.name], "Did not process action type " .. actionType.name)
	end
end

function game:entityCanSeeTile(entity, x, y)
	if not entity.creatureType.sightDistance then
		return false
	end

	local distance = self:distance(entity.x, entity.y, x, y)
	if distance <= entity.creatureType.sightDistance then -- Uses <= like in visibility.lua's rangeLimit check
		return self:hitscan(entity.x, entity.y, x, y)
	end
	return false
end

function game:entityCanSeeEntity(seer, seen)
	return self:entityCanSeeTile(seer, seen.x, seen.y)
end

function game:projectileCanPathFromEntityToEntity(source, destination)
	return self:hitscan(source.x, source.y, destination.x, destination.y, self.tileBlocksAirMotion)
end

function game:getEntityDisplayName(entity)
	if entity.entityType == "creature" then
		return entity.creatureType.displayName
	else
		return "???"
	end
end

function game:getDefenceMultiplier(defence)
	-- Makes a reasonable-looking curve...
	-- The quantities here have no set meaning, I just made something over a process in Desmos
	-- local m = 0.5
	-- local i = 0.063
	-- local j = 0 -- This being zero cancels out b to 1
	-- local k = 0.53
	-- local x = defence ^ (1 + m)
	-- local a = 1 / (1 + i * x)
	-- local b = 1 / (1 + j * x)
	-- local l = 1 / (1 + k * x)
	-- local defenceMultiplier = a + l * (b - a) -- Linear interpolation
	-- defenceMultiplier = math.max(0, math.min(1, defenceMultiplier)) -- Just in case
	-- return defenceMultiplier

	return math.max(0, math.min(1, 1 - defence / consts.defenceMax))
end

function game:damageEntity(entity, damage, source, bleedRateAdd, instantBloodLoss, ignoreArmour)
	-- Check
	if entity.creatureType.immuneToOwnAttacks and entity == source then
		return
	end

	-- Deal

	local effectiveDamage = damage or 0
	local effectiveBleedRateAdd = bleedRateAdd or 0
	local effectiveInstantBloodLoss = instantBloodLoss or 0
	if not ignoreArmour and entity.currentWornItem then
		local armourInfo = self:getTotalArmourInfo(entity.currentWornItem)
		entity.currentWornItem.armourWearToAdd = (entity.currentWornItem.armourWearToAdd or 0) + damage -- damage is not multiplied down by defenceMultiplier here

		local defenceMultiplier = self:getDefenceMultiplier(armourInfo.defence)

		effectiveDamage = math.floor(effectiveDamage * defenceMultiplier)
		effectiveBleedRateAdd = math.floor(effectiveBleedRateAdd * defenceMultiplier)
		effectiveInstantBloodLoss = math.floor(effectiveInstantBloodLoss * defenceMultiplier)
	end

	local state = self.state
	entity.health = entity.health - effectiveDamage
	if entity.blood then
		entity.blood = math.max(0, entity.blood - (effectiveInstantBloodLoss or 0))
		entity.bleedingAmount = math.min(consts.maxBleedingAmount, entity.bleedingAmount + (effectiveBleedRateAdd or 0))
	end

	-- Record

	local dealtDamageList
	for _, sourceList in ipairs(state.damagesQueue) do
		if sourceList.source == source then
			dealtDamageList = sourceList
			break
		end
	end
	if not dealtDamageList then
		dealtDamageList = {source = source}
		state.damagesQueue[#state.damagesQueue+1] = dealtDamageList
	end

	local damageReceiverInfo
	for _, damageReceiver in ipairs(dealtDamageList) do
		if damageReceiver.entity == entity then
			damageReceiverInfo = damageReceiver
			break
		end
	end
	if not damageReceiverInfo then
		damageReceiverInfo = {entity = entity, total = 0}
		dealtDamageList[#dealtDamageList+1] = damageReceiverInfo
	end
	damageReceiverInfo.total = damageReceiverInfo.total + effectiveDamage

	-- Only damages paired with sources are recorded above, so we also need to aggregate all damage that a creature receives each tick

	entity.damageTakenThisTick = (entity.damageTakenThisTick or 0) + effectiveDamage
end

function game:getEntitySize(entity)
	return entity.creatureType.size or consts.defaultCreatureSize
end

function game:getImpedingEntityLocations()
	local state = self.state

	local relevantEntities = {}
	for _, entity in ipairs(state.entities) do
		if entity.entityType ~= "creature" or entity.dead then
			goto continue
		end
		table.insert(relevantEntities, entity)
		::continue::
	end

	relevantEntities = util.shuffle(relevantEntities) -- For making entity separation fairer

	local movingLocations = {}
	local locations = {
		relevantTiles = {},
		relevantEntities = relevantEntities,
		movingLocations = movingLocations
	}
	for _, entity in ipairs(relevantEntities) do
		local x, y = entity.x, entity.y

		locations[x] = locations[x] or {}
		if not locations[x][y] then
			local new = {totalSize = 0, x = x, y = y}
			locations[x][y] = new
			table.insert(locations.relevantTiles, new)
		end
		table.insert(locations[x][y], entity)
		locations[x][y].totalSize = locations[x][y].totalSize + self:getEntitySize(entity)

		local action = entity.actions[1]
		if action and (action.type == "move" or action.type == "melee" and action.charge) then
			local ox, oy = self:getDirectionOffset(action.direction)
			local x2, y2 = x + ox, y + oy

			movingLocations[x2] = movingLocations[x2] or {}
			if not movingLocations[x2][y2] then
				local new = {totalSize = 0, x = x2, y = y2}
				movingLocations[x2][y2] = new
			end
			table.insert(movingLocations[x2][y2], entity)
			movingLocations[x2][y2].totalSize = movingLocations[x2][y2].totalSize + self:getEntitySize(entity)
		end
	end
	return locations
end

function game:getTileEntityLists()
	local lists = {}
	for _, entity in ipairs(self.state.entities) do
		local x, y = entity.x, entity.y
		if not lists[x] then
			lists[x] = {}
		end
		if not lists[x][y] then
			lists[x][y] = {
				selectable = {},
				all = {}
			}
		end
		local tileList = lists[x][y]
		if self:cursorCanSelectEntity(entity, false) then
			tileList.selectable[#tileList.selectable+1] = entity
		end
		tileList.all[#tileList.all+1] = entity
	end
	return lists
end

function game:entityListChanged(x, y, listType)
	local previous
	if self.state.previousTileEntityLists then
		if self.state.previousTileEntityLists[x] then
			previous = self.state.previousTileEntityLists[x][y]
		end
	end

	local current
	if self.state.tileEntityLists then
		if self.state.tileEntityLists[x] then
			current = self.state.tileEntityLists[x][y]
		end
	end

	current = current and current[listType] or {}
	previous = previous and previous[listType] or {}
	return not util.arraysEqual(current, previous)
end

function game:getIncrementEntityDisplays(dt)
	local state = self.state
	local incrementEntityDisplays = false
	state.incrementEntityDisplaysTimer = state.incrementEntityDisplaysTimer - dt
	if state.incrementEntityDisplaysTimer <= 0 then
		state.incrementEntityDisplaysTimer = state.incrementEntityDisplaysTimerLength
		state.suppressIncrementEntityDisplaysIndicator = false
		incrementEntityDisplays = true
	end
	state.incrementingEntityDisplays = incrementEntityDisplays -- Just so that we can guarantee at least one frame of switching indicator
	return incrementEntityDisplays
end

function game:updateEntitiesToDraw(incrementEntityDisplays)
	local state = self.state

	local previousEntityListDrawsByTile = state.entityListDrawsByTile or {}
	state.entityListDrawsByTile = nil
	local entityListDrawsByTile = {}
	local entitiesToDraw = {}

	for x, column in pairs(state.tileEntityLists) do
		for y, listSet in pairs(column) do
			local list = listSet.all
			local prevEntity = previousEntityListDrawsByTile[x] and previousEntityListDrawsByTile[x][y]
			if #list > 0 then
				local prevEntityIndex
				for i, entity in ipairs(list) do
					if entity == prevEntity then
						prevEntityIndex = i
						break
					end
				end

				local currentIndex
				if prevEntityIndex then
					if incrementEntityDisplays then
						currentIndex = prevEntityIndex + 1
						currentIndex = (currentIndex - 1) % #list + 1
					else
						currentIndex = prevEntityIndex
					end
				else
					currentIndex = 1
				end
				local entityToDraw = list[currentIndex]

				entityListDrawsByTile[x] = entityListDrawsByTile[x] or {}
				entityListDrawsByTile[x][y] = entityToDraw
				entitiesToDraw[#entitiesToDraw+1] = entityToDraw
			end
		end
	end

	state.entitiesToDraw = entitiesToDraw
	state.entityListDrawsByTile = entityListDrawsByTile
end

function game:abilityShoot(entity, action, ability, targetEntity)
	local aimX, aimY = entity.x + action.relativeX, entity.y + action.relativeY
	local entityHitRandomSeed = love.math.random(0, 2 ^ 32 - 1) -- So that you can't shoot every entity on a single tile with a single spread
	local count = ability.shotCount or 1
	for i = 1, count do
		local spread = ability.spread or 0
		spread = spread ~= 0 and spread or nil
		self:newProjectile({
			shooter = entity,
			startX = entity.x,
			startY = entity.y,
			tile = ability.projectileTile,
			colour = ability.projectileColour,
			subtickMoveTimerLength = ability.projectileSubtickMoveTimerLength,
			subtickMoveTimerLengthChange = ability.projectileSubtickMoveTimerLengthChange,
			subtickMoveTimerLengthMin = ability.projectileSubtickMoveTimerLengthMin,
			subtickMoveTimerLengthMax = ability.projectileSubtickMoveTimerLengthMax,
			damage = ability.damage,
			bleedRateAdd = ability.bleedRateAdd,
			instantBloodLoss = ability.instantBloodLoss,
			range = ability.projectileRangeStopsAtTargetPos and math.min(ability.range, self:length(action.relativeX, action.relativeY)) or ability.range,
			entityHitRandomSeed = entityHitRandomSeed,
			projectileExplosionProjectiles = ability.projectileExplosionProjectiles,
			maxPierces = ability.maxPierces,
			explosionRadius = ability.projectileExplosionRadius,
			explosionDamage = ability.projectileExplosionDamage,
			stopOnHitButDontDisappear = ability.projectileStopOnHitButDontDisappear,
			disappearTimer = ability.projectileInitialDisappearTimer,

			aimX = aimX,
			aimY = aimY,
			bulletSpread = spread,
			evenSpread = ability.evenSpread,
			bulletIndex = i,
			bulletCount = count,

			trailParticleInfo = ability.trailParticleInfo,

			targetEntity = targetEntity -- Can be nil
		})
	end
end

function game:getAttackStrengths(entity)
	local heldItem = self:getHeldItem(entity)
	local mul = entity.roseRage and entity.creatureType.roseRageDamageMultiplier or 1
	local dam, rate, instant
	if heldItem and heldItem.itemType.isMeleeWeapon then
		dam, rate, instant = heldItem.itemType.meleeDamage, heldItem.itemType.meleeBleedRateAdd, heldItem.itemType.meleeInstantBloodLoss
	else
		dam, rate, instant = entity.creatureType.meleeDamage, entity.creatureType.meleeBleedRateAdd, entity.creatureType.meleeInstantBloodLoss
	end
	return
		dam and math.floor(dam * mul),
		rate and math.floor(rate * mul),
		instant and math.floor(instant * mul)
end

function game:isEntitySwimming(entity)
	local tile = self:getTile(entity.x, entity.y)
	if not tile then
		return
	end
	return not not tile.liquid
end

function game:getMoveTimerLength(entity, specialType)
	return
		self:isEntitySwimming(entity) and (
			entity.creatureType.swimMoveTimerLength or
			entity.creatureType.moveTimerLength and entity.creatureType.moveTimerLength * 2
		) or (
			(
				-- specialType == "jump" and entity.creatureType.jumpTimerLength or
				specialType == "dodge" and entity.creatureType.dodgeTimerLength or
				specialType == "stopCharge" and entity.creatureType.stopChargeTimerLength
			) or
			entity.creatureType.moveTimerLength
		)
end

function game:isDrowning(entity) -- Returns whether drowning as a boolean, and also the cause as a string. Causes: "noAir", "airDrowning"
	return
		self:isEntitySwimming(entity) ~= not not entity.creatureType.aquatic,
		entity.creatureType.aquatic and "airDrowning" or "noAir"
end

function game:getCurrentLiquid(entity)
	local tile = self:getTile(entity.x, entity.y)
	if not tile then
		return
	end
	local liquid = tile.liquid
	if not liquid then
		return
	end
	return liquid.material
end

function game:shouldEntityFlee(entity, potentialFleeFromEntity)
	-- Monsters that flee when sufficiently wounded?
	if potentialFleeFromEntity.entityType ~= "creature" then
		return false
	end
	if potentialFleeFromEntity.dead then
		return false
	end
	if entity.team == "critter" and potentialFleeFromEntity.team ~= "critter" then
		return true
	end
	return false
end

function game:checkWouldFall(entity, x, y)
	local state = self.state
	local tile = self:getTile(x, y)
	local anchored
	if entity.entityType == "item" and entity.itemData.itemType.anchorsOverPits then
		local anchorableNeighbours = self:getCheckedNeighbourTiles(x, y, function(x, y)
			local tile = self:getTile(x, y)
			return not tile or state.tileTypes[tile.type].solidity ~= "fall"
		end)
		anchored = #anchorableNeighbours > 0
	end
	return
		tile and
		state.tileTypes[tile.type].solidity == "fall" and
		(entity.entityType ~= "creature" or not (
			entity.creatureType.flying and not entity.dead or
			entity.actions[1] and entity.actions[1].jumpAirborne
		)) and
		not entity.attachedTo and
		not anchored and
		not entity.flyingInfo
end

function game:checkWillFall(entity)
	return self:checkWouldFall(entity, entity.x, entity.y)
end

-- I didn't want to bother with ticking entities outside of the level so I'm only letting the player move through
-- function game:sendEntityToLevel(entity, levelName) -- Must flush entity removal after
-- 	local queue = self.state.entityLevelSendQueue[levelName]
-- 	if not queue then
-- 		queue = {}
-- 		self.state.entityLevelSendQueue[levelName] = queue
-- 	end
-- 	queue[#queue+1] = entity
-- 	self.state.entitiesToRemove[entity] = true

-- 	if entity == self.state.player then
-- 		self.state.changeToLevel = levelName
-- 	end
-- end

function game:getPathfindingSeparation()
	local state = self.state
	local locations = state.preMoveImpedingEntityLocations
	local movingLocations = locations.movingLocations
	local relevantTiles = locations.relevantTiles
	local crowdedTiles = {}
	for _, relevantTile in ipairs(relevantTiles) do
		if #relevantTile > 1 then
			table.insert(crowdedTiles, relevantTile)
		end
	end
	local relevantEntities = locations.relevantEntities

	-- local targetTiles = {}
	local entityTargetTiles = {}

	for _, crowdedTile in ipairs(crowdedTiles) do
		-- for i = 2, #crowdedTile do -- Skip first entity (order is shuffled) to let it stay on the tile
			-- local entity = crowdedTile[i]
		-- The above approach makes crowds of monsters impede each other more.
		for _, entity in ipairs(crowdedTile) do
			local function checkFunction(tileX, tileY)
				return self:tilePathCheckFunction(tileX, tileY, entity)
			end
			local potentialNextSteps = self:getCheckedNeighbourTiles(entity.x, entity.y, checkFunction, true)
			if #entity.actions == 0 and #potentialNextSteps > 0 then -- Skip entities that have actions
				local choices = {}
				local size = self:getEntitySize(entity)
				for _, choice in ipairs(potentialNextSteps) do
					local sizeOnTile =
						locations[choice.x] and
						locations[choice.x][choice.y] and
						locations[choice.x][choice.y].totalSize or 0 -- May include own size, as the entity could be in its centre tile, which is included in the choices
					local totalSizeOnTileWithEntity = entity.x==choice.x and entity.y==choice.y and sizeOnTile or (sizeOnTile + size) -- Total size if the entity chooses that tile
					local weight = 1
					if totalSizeOnTileWithEntity > 0 then -- If not then the entity definitely has 0 size because otherwise it would've contributed some
						weight = size / totalSizeOnTileWithEntity
					end

					local movingInSizeOnTile =
						movingLocations[choice.x] and
						movingLocations[choice.x][choice.y] and
						movingLocations[choice.x][choice.y].totalSize or 0 -- Should not include own size, as the entity is not moving to any tile
					local moveTotalSizeOnTileWithEntity = movingInSizeOnTile + size -- Assume entity is not contributing to movingInSizeOnTile already, so add
					local movingWeight = 1
					if moveTotalSizeOnTileWithEntity > 0 then
						movingWeight = size / moveTotalSizeOnTileWithEntity
					end

					local totalWeight = ((weight + movingWeight) / 2) ^ 50 -- Really bias against tiles that are occupied
					table.insert(choices, {
						value = choice,
						weight = totalWeight
					})
				end
				-- table.insert(choices, {
				-- 	value = "doNothing",
				-- 	weight = 0.25
				-- })

				local tileToMoveTo = util.weightedRandomChoice(choices)
				entityTargetTiles[entity] = tileToMoveTo
				if tileToMoveTo and tileToMoveTo ~= "doNothing" then
					-- Add to movingLocations as in getImpedingEntityLocations
					local x, y = tileToMoveTo.x, tileToMoveTo.y
					movingLocations[x] = movingLocations[x] or {}
					if not movingLocations[x][y] then
						local new = {totalSize = 0, x = x, y = y}
						movingLocations[x][y] = new
					end
					table.insert(movingLocations[x][y], entity)
					movingLocations[x][y].totalSize = movingLocations[x][y].totalSize + self:getEntitySize(entity)
				end
			end
		end
	end
	return entityTargetTiles
end

function game:entitiesDeselectEmptyInventorySlots()
	for _, entity in ipairs(self.state.entities) do
		if not entity.inventory then
			goto continue
		end
		if not entity.inventory.selectedSlot then
			goto continue
		end
		if not entity.inventory[entity.inventory.selectedSlot].item then
			entity.inventory.selectedSlot = nil
		end
	    ::continue::
	end
end

function game:isEntityBleedingOut(entity)
	if not entity.blood then
		return
	end
	if entity.dead then
		return
	end
	local healRate = entity.creatureType.bleedHealRate or 0
	local bleedingAmount = entity.bleedingAmount
	local bleedTimer = entity.bleedTimer
	local blood = entity.blood
	local bleedHealTimer = entity.bleedHealTimer

	local lostAnyBlood = false
	-- Must match the bleeding code in updateEntitiesAndProjectiles
	while true do
		local bled = math.floor((bleedTimer + bleedingAmount) / consts.bleedTimerLength)
		if bled > 0 then
			lostAnyBlood = true
		end
		bleedTimer = (bleedTimer + bleedingAmount) % consts.bleedTimerLength
		blood = math.max(0, blood - bled)

		if blood <= 0 then
			return true, lostAnyBlood, "bleedingAmount", bleedingAmount
		end

		local healed
		if healRate > 0 then
			healed = math.floor((bleedHealTimer + healRate) / consts.bleedHealTimerLength)
			bleedHealTimer = (bleedHealTimer + healRate) % consts.bleedHealTimerLength
		end
		bleedingAmount = math.max(0, bleedingAmount - (healed or 0))

		if bleedingAmount <= 0 then
			return false, lostAnyBlood, "blood", blood
		end
	end
end

function game:fastForwardEntityBleedingAndPsychicDamage(entity)
	-- NOTE: Doesn't place spatter
	local _, _, varName, value = self:isEntityBleedingOut(entity)
	if varName and value then
		entity[varName] = value
	end

	entity.psychicDamage = 0
	entity.psychicDamageTakenThisTick = 0
	entity.noPsychicDamageTimer = 0
end

function game:mindAttackOtherEntity(source, target, amount)
	-- Source needn't be defined. In fact, it's unused.
	if target.creatureType.psychicDamageDeathPoint then
		target.psychicDamage = (target.psychicDamage or 0) + amount
		target.psychicDamageTakenThisTick = (target.psychicDamageTakenThisTick or 0) + amount
	end
end

function game:getSummonableCreatureCount(entity, ability)
	local abilityList
	for _, list in ipairs(entity.summonedEntities) do
		if list.ability == ability then
			abilityList = list
			break
		end
	end
	local count = 0
	for _, summoned in ipairs(abilityList) do
		if not summoned.dead and not summoned.removed then
			count = count + 1
		end
	end
	return math.min(ability.creaturesPerSummon, math.max(0, ability.maxAliveCreatures - count))
end

function game:doSummonAbility(entity, ability)
	local lastKnownTargetLocation
	if entity.lastKnownTargetLocation then
		lastKnownTargetLocation = {
			entity.lastKnownTargetLocation.x,
			entity.lastKnownTargetLocation.y
		}
	end
	local choices = {}
	local x, y, radius = entity.x, entity.y, ability.radius
	local checkFunction = function(self, x, y)
		return self:getWalkable(x, y, true, self.state.creatureTypes[ability.creatureTypeName].flying)
	end
	for tileX = x - radius, x + radius do
		for tileY = y - radius, y + radius do
			local tile = self:getTile(tileX, tileY)

			-- if tileX == x and tileY == y then
			-- 	choices[#choices+1] = tile
			-- 	goto continue
			-- end

			if not tile then
				goto continue
			end
			if not checkFunction(self, tileX, tileY) then
				goto continue
			end
			local dist = self:distance(x, y, tileX, tileY)
			if dist > radius then
				goto continue
			end
			if not self:hitscan(x, y, tileX, tileY, self.tileBlocksAirMotion) then
				goto continue
			end
			choices[#choices+1] = tile
			::continue::
		end
	end
	if #choices == 0 then
		return
	end
	local abilityList
	for _, list in ipairs(entity.summonedEntities) do
		if list.ability == ability then
			abilityList = list
			break
		end
	end
	local creaturesToSummon = self:getSummonableCreatureCount(entity, ability)
	for _=1, creaturesToSummon do
		local choice = choices[love.math.random(#choices)]
		local new = self:newCreatureEntity({
			x = choice.x, y = choice.y,
			team = entity.team,
			creatureTypeName = ability.creatureTypeName,
			targetEntity = entity.targetEntity,
			lastKnownTargetLocation = lastKnownTargetLocation
		})
		table.insert(abilityList, new)
	end
end

function game:canAct(entity)
	return not (#entity.actions > 0 or entity.dead or self:checkWillFall(entity) or entity.flyingInfo)
end

function game:canEntitiesBeFlungThroughTile(x, y)
	return not self:getWalkable(x, y, false, true)
end

function game:getFlingSteadyDoneFunction(entity, steadyTime)
	return function(self, entity)
		if #entity.actions == 0 and not entity.dead then
			entity.actions[#entity.actions+1] = self.state.actionTypes.steady.construct(self, entity, steadyTime)
		end
	end
end

function game:flingEntity(entity, toX, toY, subtickMoveTimerLength, range, doneFunction, dontClearActions)
	entity.flyingInfo = nil

	if not dontClearActions then
		while #entity.actions > 0 do
			table.remove(entity.actions)
		end
	end

	entity.flyingInfo = {
		startX = entity.x,
		startY = entity.y,
		targetX = toX,
		targetY = toY,
		subtickMoveTimerLength = subtickMoveTimerLength,
		doneFunction = doneFunction,
		range = math.min(range, self:distance(entity.x, entity.y, toX, toY)),
		blockFunction = self.canEntitiesBeFlungThroughTile
	}
	local info = entity.flyingInfo
	self:initProjectileTrajectory(info, entity.x, entity.y, toX, toY)
end

function game:entityCanJumpToTile(entity, x, y)
	return
		entity and entity.creatureType.maxJumpDistance and
		self:distance(entity.x, entity.y, x, y) <= entity.creatureType.maxJumpDistance and
		self:hitscan(entity.x, entity.y, x, y, self.canEntitiesBeFlungThroughTile) and
		not self:canEntitiesBeFlungThroughTile(x, y)
end

function game:checkAllMonstersDead()
	if not self.state.allMonstersDeadFunc then
		return -- No need to check
	end
	for _, entity in ipairs(self.state.entities.creatures) do
		if entity.team == "monster" and not (entity.dead or entity.removed) then
			return
		end
	end
	self.state.allMonstersDeadFunc()
	self.state.allMonstersDeadFunc = nil
end

return game
