#!/bin/sh
set -eu

repo_dir=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
cd "$repo_dir"

fail() {
  echo "hardening_spec: $*" >&2
  exit 1
}

assert_contains() {
  grep -F "$2" "$1" >/dev/null || fail "$1 is missing: $2"
}

assert_not_contains() {
  if grep -E "$2" "$1" >/dev/null; then
    fail "$1 still contains unsafe pattern: $2"
  fi
}

# Preserve the portal identities/dependency manifests this patch is intended to
# harden in place.
[ "$(jq -r .name info.json)" = "cargo-ships" ] || fail "main mod identity changed"
[ "$(jq -r .version info.json)" = "2.1.6" ] || fail "main baseline changed"
[ "$(jq -r .name cargo-ships-oil-rig/info.json)" = "cargo-ships-oil-rig" ] || fail "oil-rig identity changed"
[ "$(jq -r .version cargo-ships-oil-rig/info.json)" = "2.1.2" ] || fail "oil-rig baseline changed"

# World-changing oil commands require an administrator/RCON, bounded engine
# values, and a deliberate regeneration acknowledgement.
assert_contains cargo-ships-oil-rig/logic/mapgen.lua "require_admin_or_rcon(command)"
assert_contains cargo-ships-oil-rig/logic/mapgen.lua "confirm-regenerate"
assert_contains cargo-ships-oil-rig/logic/mapgen.lua "local MIN_MAP_GEN_SIZE = 1 / 6"
assert_contains cargo-ships-oil-rig/logic/mapgen.lua "local MAX_MAP_GEN_SIZE = 6"
assert_contains cargo-ships-oil-rig/logic/mapgen.lua 'type(value) == "number"'
assert_contains cargo-ships-oil-rig/logic/mapgen.lua "value == value"

# Factorio retains only one callback per mod/event. The oil-rig control stage
# must register one combined on_entity_died dispatcher.
death_handlers=$(grep -c 'script.on_event(defines.events.on_entity_died' cargo-ships-oil-rig/control.lua)
[ "$death_handlers" -eq 1 ] || fail "expected one oil-rig on_entity_died registration, got $death_handlers"
assert_contains cargo-ships-oil-rig/control.lua "OnEntityDiedDispatch"
assert_contains cargo-ships-oil-rig/control.lua 'mode="or"'

# Audited placement paths must go through the quality-aware refund modules;
# direct unchecked player/robot inserts are forbidden there.
for source in \
  logic/ship_placement.lua \
  logic/rail_placement.lua \
  logic/bridge_logic.lua \
  cargo-ships-oil-rig/logic/entity_placement.lua \
  cargo-ships-oil-rig/logic/oil_rig_logic.lua
do
  assert_not_contains "$source" 'player\.insert|robot\.get_inventory\([^)]*\)\.insert'
done
assert_contains logic/refund.lua "inventory.get_insertable_count{"
assert_contains logic/refund.lua "surface.spill_item_stack"
assert_contains logic/refund.lua "use_start_position_on_failure = true"
assert_contains logic/refund.lua "drop_full_stack = true"
assert_contains cargo-ships-oil-rig/logic/refund.lua "inventory.get_insertable_count{"
assert_contains cargo-ships-oil-rig/logic/refund.lua "surface.spill_item_stack"

# A permanently blocked bridge set gets a durable cursor and a fixed amount of
# work per 72-tick callback.
assert_contains logic/bridge_logic.lua "local BRIDGE_RETRY_BUDGET = 8"
assert_contains logic/bridge_logic.lua "storage.bridge_destroyed_cursor"
assert_contains logic/bridge_logic.lua "for _ = 1, BRIDGE_RETRY_BUDGET do"

# Diagnostic commands are gated and summarize only bounded table structure.
assert_not_contains control.lua 'serpent\.block\(storage\)'
assert_not_contains cargo-ships-oil-rig/control.lua 'serpent\.block\(storage\)'
assert_contains logic/command_security.lua "local MAX_STORAGE_KEYS = 64"
assert_contains logic/command_security.lua "local MAX_CHILD_KEYS = 128"
assert_contains cargo-ships-oil-rig/logic/command_security.lua "local MAX_STORAGE_KEYS = 64"

echo "hardening_spec: PASS"
