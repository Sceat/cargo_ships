local CommandSecurity = {}

local MAX_STORAGE_KEYS = 64
local MAX_CHILD_KEYS = 128

local function command_player(command)
  if not command.player_index then return nil end
  local player = game.get_player(command.player_index)
  if player and player.valid then return player end
end

function CommandSecurity.reply(command, message)
  local player = command_player(command)
  if player then
    player.print(message)
  else
    rcon.print(message)
  end
end

function CommandSecurity.require_admin_or_rcon(command)
  if not command.player_index then return true end

  local player = command_player(command)
  if player and player.admin then return true end
  if player then player.print("This command is restricted to administrators and RCON.") end
  return false
end

local function bounded_child_count(value)
  if type(value) ~= "table" then return nil end

  local count = 0
  for _ in pairs(value) do
    count = count + 1
    if count > MAX_CHILD_KEYS then return tostring(MAX_CHILD_KEYS) .. "+" end
  end
  return tostring(count)
end

local function bounded_storage_summary(label, values)
  local entries = {}
  local scanned = 0
  local truncated = false

  for key, value in pairs(values) do
    scanned = scanned + 1
    if scanned > MAX_STORAGE_KEYS then
      truncated = true
      break
    end

    local key_text = tostring(key):sub(1, 80)
    local child_count = bounded_child_count(value)
    entries[#entries + 1] = child_count
      and (key_text .. "=table[" .. child_count .. "]")
      or (key_text .. "=" .. type(value))
  end

  table.sort(entries)
  local suffix = truncated and "; ... truncated" or ""
  return ("[%s] bounded storage summary: %s%s"):format(label, table.concat(entries, "; "), suffix)
end

function CommandSecurity.dump_storage(command, label, values)
  if not CommandSecurity.require_admin_or_rcon(command) then return end

  local summary = bounded_storage_summary(label, values)
  log(summary)
  if command.player_index then
    CommandSecurity.reply(command, "A bounded storage summary was written to the server log.")
  else
    CommandSecurity.reply(command, summary)
  end
end

return CommandSecurity
