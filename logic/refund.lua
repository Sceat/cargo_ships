local Refund = {}

local function copy_stack(stack, quality)
  if not stack then return nil end

  return {
    name = stack.name,
    count = stack.count or 1,
    quality = quality or stack.quality,
  }
end

local function recipient_inventory(player, robot)
  if player and player.valid then
    return player.get_main_inventory()
  end
  if robot and robot.valid then
    return robot.get_inventory(defines.inventory.robot_cargo)
  end
end

local function spill_stack(surface, position, stack, mark_for_pickup)
  local spilled = surface.spill_item_stack{
    position = position,
    stack = stack,
    enable_looted = mark_for_pickup,
    allow_belts = false,
    max_radius = 2,
    use_start_position_on_failure = true,
    drop_full_stack = true,
  }

  if #spilled == 0 then
    return false
  end

  local quality = stack.quality
  local quality_name = type(quality) == "string" and quality or (quality and quality.name) or "normal"
  log(("[cargo-ships] Refund overflow: spilled %d x %s (%s) on %s at %.1f, %.1f")
    :format(stack.count, stack.name, quality_name, surface.name, position.x, position.y))
  return true
end

---Return one quality-preserving item stack to a player/robot, spilling only the
---portion that cannot fit. Nothing is inserted unless the spill remainder has
---already been accounted for.
---@param args {stack: ItemStackIdentification, surface: LuaSurface, position: MapPosition, player?: LuaPlayer, robot?: LuaEntity}
---@return boolean accounted
function Refund.return_stack(args)
  local stack = copy_stack(args.stack)
  if not stack or not stack.name or stack.count < 1 then return false end
  if not (args.surface and args.surface.valid) then return false end

  local inventory = recipient_inventory(args.player, args.robot)
  local insert_count = 0
  if inventory and inventory.valid then
    insert_count = math.min(stack.count, inventory.get_insertable_count{
      name = stack.name,
      quality = stack.quality,
    })
  end

  local spill_count = stack.count - insert_count
  if spill_count > 0 then
    local spill = copy_stack(stack)
    spill.count = spill_count
    if not spill_stack(args.surface, args.position, spill, args.robot ~= nil) then
      log("[cargo-ships] Refusing to destroy an entity because its refund could not be accounted for")
      return false
    end
  end

  if insert_count > 0 then
    local insertion = copy_stack(stack)
    insertion.count = insert_count
    local inserted = inventory.insert(insertion)
    if inserted ~= insert_count then
      local unexpected_remainder = copy_stack(stack)
      unexpected_remainder.count = insert_count - inserted
      if not spill_stack(args.surface, args.position, unexpected_remainder, args.robot ~= nil) then
        log("[cargo-ships] Refund inventory changed unexpectedly and the remaining stack could not be spilled")
        return false
      end
    end
  end

  return true
end

---@param entity LuaEntity
---@param prototype? LuaEntityPrototype
---@return ItemStackIdentification?
function Refund.stack_for_entity(entity, prototype)
  prototype = prototype or entity.prototype
  local items = prototype and prototype.items_to_place_this
  return copy_stack(items and items[1], entity.quality)
end

---Account for an entity's item before destroying it. Script-created entities
---without a player or robot did not consume an item and are simply destroyed.
---@param entity LuaEntity
---@param player? LuaPlayer
---@param robot? LuaEntity
---@param stack? ItemStackIdentification
---@return boolean destroyed
function Refund.cancel_entity(entity, player, robot, stack)
  if not (entity and entity.valid) then return false end

  if player or robot then
    local accounted = Refund.return_stack{
      stack = stack or Refund.stack_for_entity(entity),
      surface = entity.surface,
      position = entity.position,
      player = player,
      robot = robot,
    }
    if not accounted then return false end
  end

  return entity.destroy()
end

return Refund
