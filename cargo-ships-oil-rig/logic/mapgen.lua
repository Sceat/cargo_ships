
-- Enable offshore oil generation if it has been added to a save
-- Make sure autoplace is enabled for entities before checking if offshore-oil is missing
local command_security = require("__cargo-ships-oil-rig__/logic/command_security")

function oil_generation_migration()
  local map_gen_settings = game.planets.nauvis.surface.map_gen_settings
  if (map_gen_settings.autoplace_settings.entity and map_gen_settings.autoplace_settings.entity.settings and
      map_gen_settings.autoplace_settings.entity.settings["offshore-oil"] == nil) then
    map_gen_settings.autoplace_controls["offshore-oil"] = {}
    map_gen_settings.autoplace_settings.entity.settings["offshore-oil"] = {}
    game.planets.nauvis.surface.map_gen_settings = map_gen_settings
    game.planets.nauvis.surface.regenerate_entity("offshore-oil")
  else
    log("Entity autoplace settings are disabled for Nauvis, not adding offshore-oil")
  end
  if game.planets.aquilo and game.planets.aquilo.surface then
    local aquilo_map_gen_settings = game.planets.aquilo.surface.map_gen_settings
    if (aquilo_map_gen_settings.autoplace_settings.entity and aquilo_map_gen_settings.autoplace_settings.entity.settings and
        aquilo_map_gen_settings.autoplace_settings.entity.settings["offshore-oil"] == nil) then
      aquilo_map_gen_settings.autoplace_controls["aquilo_offshore_oil"] = {}
      aquilo_map_gen_settings.autoplace_settings.entity.settings["offshore-oil"] = {}
      game.planets.aquilo.surface.map_gen_settings = aquilo_map_gen_settings
      game.planets.aquilo.surface.regenerate_entity("offshore-oil")
    else
      log("Entity autoplace settings are disabled for Aquilo, not adding offshore-oil")
    end
  end
end

local function split(inputstr, sep)
  if sep == nil then
    sep = "%s"
  end
  local t = {}
  for str in string.gmatch(inputstr, "([^"..sep.."]+)") do
    table.insert(t, str)
  end
  return t
end

local usage_string_get = "Usage: /cargo-ships-get-oil-settings <planet>"
commands.add_command("cargo-ships-get-oil-settings", "Get oil settings\n" .. usage_string_get, function(command)
  if not command_security.require_admin_or_rcon(command) then return end
  if not command.parameter or (not game.planets[command.parameter] and not game.surfaces[command.parameter]) then
    command_security.reply(command, "Invalid planet specified.")
    command_security.reply(command, usage_string_get)
    return
  end
  local surface = game.surfaces[command.parameter]
  local planet = game.planets[command.parameter]
  if not surface then
    if not planet.surface then
      command_security.reply(command, "Planet " .. planet.name .. " has not been generated yet")
      return
    end
    surface = planet.surface
  end
  local crude_control_name = "crude-oil"
  local offshore_control_name = "offshore-oil"
  if planet and planet.name == "aquilo" then
    crude_control_name = "aquilo_crude_oil"
    offshore_control_name = "aquilo_offshore_oil"
  end
  local map_gen_settings = surface.map_gen_settings
  local crude_autoplace_controls = map_gen_settings.autoplace_controls[crude_control_name]
  command_security.reply(command, command.parameter .. " crude-oil settings: " .. serpent.line(crude_autoplace_controls))
  local offshore_autoplace_controls = map_gen_settings.autoplace_controls[offshore_control_name]
  command_security.reply(command, command.parameter .. " offshore-oil settings: " .. serpent.line(offshore_autoplace_controls))
end)

local usage_string = "Usage: /cargo-ships-set-oil-settings <planet> <offshore-oil/crude-oil> <default/off/{frequency=X,richness=Y,size=Z}> confirm-regenerate"
local MIN_MAP_GEN_SIZE = 1 / 6
local MAX_MAP_GEN_SIZE = 6

local function valid_map_gen_size(value)
  return type(value) == "number"
    and value == value
    and (value == 0 or (value >= MIN_MAP_GEN_SIZE and value <= MAX_MAP_GEN_SIZE))
end

local function validate_custom_settings(value)
  if type(value) ~= "table" then return false end

  local expected = {frequency=true, richness=true, size=true}
  local count = 0
  for key in pairs(value) do
    if not expected[key] then return false end
    count = count + 1
  end
  if count ~= 3 then return false end

  return valid_map_gen_size(value.frequency)
    and valid_map_gen_size(value.richness)
    and valid_map_gen_size(value.size)
end

commands.add_command("cargo-ships-set-oil-settings", "Set oil configuration\n" .. usage_string, function(command)
  if not command_security.require_admin_or_rcon(command) then return end
  if not command.parameter then
    command_security.reply(command, usage_string)
    return
  end
  local params = split(command.parameter, " ")
  if #params ~= 4 then
    command_security.reply(command, "Wrong number of parameters; no changes were made.")
    command_security.reply(command, usage_string)
    return
  end
  if params[4] ~= "confirm-regenerate" then
    command_security.reply(command, "No changes were made. Regeneration can stall a large save; append confirm-regenerate to confirm.")
    return
  end
  local planet_name = params[1]
  local resource_name = params[2]
  local settings_string = params[3]
  local surface = game.surfaces[planet_name]
  local planet = game.planets[planet_name]
  
  if not surface then
    if not planet then
      command_security.reply(command, "Planet " .. planet_name .. " does not exist")
      return
    end
    if not planet.surface then
      command_security.reply(command, "Planet " .. planet_name .. " has not been generated yet")
      return
    end
    surface = planet.surface
  end

  local control_name
  if resource_name == "crude-oil" then
    control_name = "crude-oil"
    if planet_name == "aquilo" then
      control_name = "aquilo_crude_oil"
    end
  elseif resource_name == "offshore-oil" then
    control_name = "offshore-oil"
    if planet_name == "aquilo" then
      control_name = "aquilo_offshore_oil"
    end
  else
    command_security.reply(command, "Unknown resource name: " .. resource_name)
    return
  end
  local map_gen_settings = surface.map_gen_settings
  local entity_settings = map_gen_settings.autoplace_settings
    and map_gen_settings.autoplace_settings.entity
    and map_gen_settings.autoplace_settings.entity.settings
  if not (map_gen_settings.autoplace_controls and entity_settings) then
    command_security.reply(command, "Entity autoplace settings are disabled on " .. surface.name .. "; no changes were made.")
    return
  end

  if settings_string == "default" then
    map_gen_settings.autoplace_controls[control_name] = {}
    entity_settings[resource_name] = {}
  elseif settings_string == "off" then
    map_gen_settings.autoplace_controls[control_name] = {frequency = 1, size = 0, richness = 1}
    entity_settings[resource_name] = {}
  else
    if not settings_string:match("^{.*}$") then
      command_security.reply(command, "Error parsing settings: " .. settings_string)
      command_security.reply(command, usage_string)
      return
    end
    local ok, res = serpent.load(settings_string)
    if not ok or not validate_custom_settings(res) then
      command_security.reply(command, "Settings must contain only finite numeric frequency, richness, and size values; each must be 0 or between 1/6 and 6.")
      command_security.reply(command, usage_string)
      return
    end

    map_gen_settings.autoplace_controls[control_name] = res
    entity_settings[resource_name] = {}
  end
  surface.map_gen_settings = map_gen_settings
  --[[local entities = planet.surface.find_entities_filtered{type="resource", name=resource_name}
  for _, entity in pairs(entities) do
    entity.destroy()
  end]]

  -- Doesn't delete entities, doesn't create entities if they've already been autoplaced
  surface.regenerate_entity(resource_name)
  command_security.reply(command, "Set " .. planet_name .. " " .. resource_name .. " settings to " .. settings_string .. " and requested regeneration.")
end)
