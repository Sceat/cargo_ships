-- checks placement of rolling stock, and returns the placed entities to the player if necessary
function processPlacementQueue()
  -- Now check placement of ships from the last tick
  --if #storage.check_placement_queue > 0 then
  --  log(tostring(game.tick)..": checking placement "..tostring(#storage.check_placement_queue).." entities")
  --end
  for _, entry in pairs(storage.check_placement_queue) do
    local entity = entry.entity
    local engine = entry.engine
    local player = entry.player
    local robot = entry.robot
    local undo_index = entry.undo_index
    
    --log("checking "..tostring(entity).." "..tostring(entity.unit_number))

    if entity and entity.valid then
      -- oil_rig part ghosts, make sure there is an oil_rig ghost attached to them
      if entity.type == "entity-ghost" then
        HandleOilRigPartGhost(entity)
      
      -- oil_rig deconstruction orders, add to previous undo item
      elseif entity.name == "oil_rig" and entity.to_be_deconstructed() then
        local undo_item = player and player.undo_redo_stack.get_undo_item_count() > 0 and player.undo_redo_stack.get_undo_item(1)
        if undo_item and undo_item[1] and undo_item[1].type == "removed-entity" and undo_item[1].target.name == "oil_rig" then
          --game.print("Marking "..tostring(entity).." subentities for deconstruction")
          local data = storage.oil_rigs and storage.oil_rigs[entity.unit_number]
          if data then
            data.pole.order_deconstruction(player and player.force or entity.force, player, 1)
            data.tank.order_deconstruction(player and player.force or entity.force, player, 1)
          end
        end
      end
    end
  end
  storage.check_placement_queue = {}
  RegisterPlacementOnTick()
end


function RegisterPlacementOnTick()
  if storage.check_placement_queue and next(storage.check_placement_queue) then
    script.on_event(defines.events.on_tick, processPlacementQueue)
  else
    script.on_event(defines.events.on_tick, nil)
  end
end
