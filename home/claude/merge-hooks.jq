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

if ($dynamic | type) != "object" then error("expected a settings object")
else
  ($dynamic | if has("hooks") then .hooks else {} end) as $hooks
  | if ($hooks | type) != "object" then error("expected a hooks object") else
    $dynamic | .hooks = (
      $hooks | with_entries(
        if (.value | type) != "array" then error("expected a hook group array") else
          (.value | remove_tuios_hooks) as $remaining
          | select(.value == [] or $remaining != []) | .value = $remaining
        end
      )
      | reduce ($static.hooks | to_entries[]) as $event (.;
          .[$event.key] = ((.[$event.key] // []) + $event.value)
        )
    )
  end
end
