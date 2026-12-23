def tuios_hook:
  if type == "object" and (.command | type) == "string" then
    .command | test("^(tuios|/[^[:space:]]+/tuios) agent-hook claude-code --integration [0-9]+$")
  else false end;

def remove_tuios_hooks:
  map(
    if type == "object" and (.hooks | type) == "array" then
      (.hooks | map(select(tuios_hook | not))) as $remaining
      | if $remaining == .hooks then .
        elif $remaining == [] then empty
        else .hooks = $remaining end
    else . end
  );

$dynamic
| if type != "object" then error("expected a settings object")
  elif has("hooks") then
    .hooks |= with_entries(
      (.value | remove_tuios_hooks) as $remaining
      | select(.value == [] or $remaining != []) | .value = $remaining
    )
  else . end
