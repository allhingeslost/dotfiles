# ~/.config/crush/plugins/models.sh

REFRESH_TTL=86400
CATWALK_URL="https://catwalk.charm.land/v3/providers"
MODELS_DEV_URL="https://models.dev/api.json"

if command -v jq >/dev/null 2>&1; then
  JQ=jq
elif command -v jaq >/dev/null 2>&1; then
  JQ=jaq
else
  return 0 2>/dev/null || exit 0
fi

if [[ -n "${XDG_CONFIG_HOME:-}" ]]; then
  CRUSH_CONFIG_DIR="${XDG_CONFIG_HOME//\\//}/crush"
elif [[ "${OS:-}" == "Windows_NT" ]]; then
  _win_home="${USERPROFILE:-${HOME:-}}"
  CRUSH_CONFIG_DIR="${_win_home//\\//}/.config/crush"
else
  CRUSH_CONFIG_DIR="${HOME}/.config/crush"
fi

if [[ -n "${CRUSH_GLOBAL_DATA:-}" ]]; then
  CRUSH_DATA_DIR="${CRUSH_GLOBAL_DATA//\\//}"
elif [[ "${OS:-}" == "Windows_NT" ]]; then
  _win_local="${LOCALAPPDATA:-${USERPROFILE:-}/AppData/Local}"
  CRUSH_DATA_DIR="${_win_local//\\//}/crush"
else
  CRUSH_DATA_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/crush"
fi

[[ -d "$CRUSH_CONFIG_DIR" ]] || mkdir -p "$CRUSH_CONFIG_DIR" 2>/dev/null || true
[[ -d "$CRUSH_DATA_DIR" ]]   || mkdir -p "$CRUSH_DATA_DIR" 2>/dev/null || true

cleanup_file() {
  [[ -e "$1" ]] || return 0
  if command -v rm >/dev/null 2>&1; then
    rm -f "$1" 2>/dev/null || true
  elif [[ "${OS:-}" == "Windows_NT" ]]; then
    cmd.exe /c del /f /q "${1//\//\\}" >/dev/null 2>&1 || true
  fi
}

fetch_json() {
  local url="$1" out="$2"
  if command -v curl >/dev/null 2>&1; then
    curl -fsSL --max-time 30 -o "$out" "$url" >/dev/null 2>&1
  elif command -v xh >/dev/null 2>&1; then
    xh --check-status --ignore-stdin --follow --timeout 30 \
       --body --pretty=none --output "$out" GET "$url" >/dev/null 2>&1
  else
    return 1
  fi
}

MODELS_CACHE="$CRUSH_CONFIG_DIR/models.json"
CATWALK_CACHE="$CRUSH_CONFIG_DIR/catwalk.json"
STAMP_FILE="$CRUSH_CONFIG_DIR/models.stamp"
PROVIDERS_JSON="$CRUSH_DATA_DIR/providers.json"

now=$("$JQ" -n 'now | floor' 2>/dev/null) || now=0
last_sync=0
[[ -f "$STAMP_FILE" ]] && read -r last_sync < "$STAMP_FILE" 2>/dev/null || last_sync=0
[[ "$last_sync" =~ ^[0-9]+$ ]] || last_sync=0

need_fetch=0
if [[ ! -f "$MODELS_CACHE" || ! -f "$CATWALK_CACHE" ]]; then
  need_fetch=1
elif (( now > 0 && now - last_sync >= REFRESH_TTL )); then
  need_fetch=1
fi

need_build=0
if (( need_fetch == 1 )); then
  fetched_any=0

  if fetch_json "$CATWALK_URL" "${CATWALK_CACHE}.tmp"; then
    json_type=""
    json_type=$("$JQ" -r 'type' "${CATWALK_CACHE}.tmp" 2>/dev/null) || json_type=""
    if [[ "$json_type" == "array" ]]; then
      "$JQ" -c '.' "${CATWALK_CACHE}.tmp" > "$CATWALK_CACHE"
      fetched_any=1
      need_build=1
    fi
  fi
  cleanup_file "${CATWALK_CACHE}.tmp"

  if fetch_json "$MODELS_DEV_URL" "${MODELS_CACHE}.tmp"; then
    json_type=""
    json_type=$("$JQ" -r 'type' "${MODELS_CACHE}.tmp" 2>/dev/null) || json_type=""
    if [[ "$json_type" == "object" ]]; then
      "$JQ" -c '.' "${MODELS_CACHE}.tmp" > "$MODELS_CACHE"
      fetched_any=1
      need_build=1
    fi
  fi
  cleanup_file "${MODELS_CACHE}.tmp"

  if (( fetched_any == 1 )); then
    printf '%s\n' "$now" > "$STAMP_FILE"
  fi
fi

[[ -f "$CATWALK_CACHE" || -f "$MODELS_CACHE" ]] || { return 0 2>/dev/null || exit 0; }

if (( need_build == 1 )) \
  || [[ ! -f "$PROVIDERS_JSON" ]] \
  || [[ -f "$MODELS_CACHE" && "$MODELS_CACHE" -nt "$PROVIDERS_JSON" ]] \
  || [[ -f "$CATWALK_CACHE" && "$CATWALK_CACHE" -nt "$PROVIDERS_JSON" ]]; then

  catwalk_src="$CATWALK_CACHE"
  models_src="$MODELS_CACHE"

  if [[ ! -f "$catwalk_src" ]]; then
    catwalk_src="${CATWALK_CACHE}.empty"
    printf '[]\n' > "$catwalk_src"
  fi
  if [[ ! -f "$models_src" ]]; then
    models_src="${MODELS_CACHE}.empty"
    printf '{}\n' > "$models_src"
  fi

  "$JQ" -n --slurpfile catwalk_file "$catwalk_src" --slurpfile mdev_file "$models_src" '
    def as_obj:
      if type == "object" then . else {} end;

    def as_arr:
      if type == "array" then . else [] end;

    def has_val($arr; $v):
      (([ ($arr | as_arr)[] | select(. == $v) ] | length) > 0);

    def first_non_off($arr):
      (([ ($arr | as_arr)[] | select(. != "none" and . != "off") ][0]) // ($arr | as_arr)[0]);

    def default_url($id):
      if   $id == "openai"    then "https://api.openai.com/v1"
      elif $id == "anthropic" then "https://api.anthropic.com/v1"
      else null
      end;

    def crush_type($npm):
      if   $npm == "@ai-sdk/anthropic" then "messages"
      elif $npm == "@ai-sdk/openai"    then "responses"
      else "completions"
      end;

    def is_unsupported_sdk($id; $npm):
      ($id == "amazon-bedrock" or $id == "google-vertex" or $id == "google-vertex-anthropic"
       or $id == "google" or $id == "azure" or $id == "github-copilot"
       or $npm == "@ai-sdk/amazon-bedrock" or $npm == "@ai-sdk/google-vertex"
       or $npm == "@ai-sdk/google" or $npm == "@ai-sdk/azure");

    def effort_display($v):
      if   $v == "none"    then "None"
      elif $v == "off"     then "Off"
      elif $v == "minimal" then "Minimal"
      elif $v == "low"     then "Low"
      elif $v == "medium"  then "Medium"
      elif $v == "high"    then "High"
      elif $v == "xhigh"   then "X-High"
      elif $v == "max"     then "Max"
      else $v
      end;

    def build_reasoning($m):
      ($m | as_obj) as $mo |
      if ($mo.reasoning != true) then
        { thinking: "never" }
      else
        ($mo.reasoning_options | as_arr) as $opts |
        (([ $opts[] | select(type == "object" and .type == "toggle") ] | length) > 0) as $has_toggle |
        ([ $opts[] | select(type == "object" and .type == "effort") | (.values | as_arr)[] ]) as $efforts |
        (
          if ($has_toggle or has_val($efforts; "none") or has_val($efforts; "off"))
          then "toggleable"
          else "always"
          end
        ) as $thinking |
        if ($efforts | length) > 0 then
          (
            if   has_val($efforts; "medium") then "medium"
            elif has_val($efforts; "high")   then "high"
            else first_non_off($efforts)
            end
          ) as $def_effort |
          {
            thinking: $thinking,
            effort_levels: [ $efforts[] | { value: ., display: effort_display(.) } ],
            default_effort_level: $def_effort
          }
        else
          { thinking: $thinking }
        end
      end;

    def mdev_models($p):
      [
        (($p | as_obj).models | as_obj) | to_entries[] |
        .key as $mid | .value as $m |
        select(($m | type) == "object") |
        ($m.limit | as_obj) as $limit |
        ($m.cost | as_obj) as $cost |
        ($m.modalities | as_obj) as $mod |
        (($limit.context // 0) | if type == "number" then . else 0 end) as $ctx |
        select($ctx > 0) |
        (if ($mod.output | type) == "array" then $mod.output else ["text"] end) as $out_mods |
        select(has_val($out_mods; "text")) |
        (($limit.output // 0) | if type == "number" then . else 0 end) as $out_lim |
        {
          id: $mid,
          name: ($m.name // $mid),
          pricing: {
            input: ($cost.input // 0),
            output: ($cost.output // 0),
            cache_create: ($cost.cache_write // 0),
            cache_hit: ($cost.cache_read // 0)
          },
          context_window: ($ctx | floor),
          default_max_tokens: (if $out_lim > 0 then ($out_lim | floor) else 8192 end),
          reasoning: build_reasoning($m),
          capabilities: {
            vision: has_val($mod.input; "image"),
            audio: has_val($mod.input; "audio")
          }
        }
      ];

    ($catwalk_file[0] | as_arr) as $raw_catwalk |
    ($raw_catwalk | map(select(type == "object" and .id != null) | .id)) as $catwalk_ids |
    ($mdev_file[0]    | as_obj) as $mdev |

    [
      $raw_catwalk[] | . as $cp |
      (if ($cp | type) == "object" and ($cp.id | type) == "string" then ($mdev[$cp.id] // null) else null end) as $mp |
      if (($mp | type) == "object" and (is_unsupported_sdk($cp.id; ($mp.npm // "")) | not)) then
        ($cp.models | as_arr) as $existing_models |
        ($existing_models | map(select(type == "object" and .id != null) | .id)) as $existing_mids |
        [ mdev_models($mp)[] | select(has_val($existing_mids; .id) | not) ] as $extra_models |
        $cp + { models: ($existing_models + $extra_models) }
      else
        $cp
      end
    ] as $catwalk |

    [
      $mdev | to_entries[] | .key as $pid | .value as $p |
      select(($p | type) == "object") |
      select(has_val($catwalk_ids; $pid) | not) |
      select(is_unsupported_sdk($pid; ($p.npm // "")) | not) |
      (($p.api // "") | if type == "string" and length > 0 then . else default_url($pid) end) as $base_url |
      select(($base_url | type) == "string" and ($base_url | length) > 0) |
      mdev_models($p) as $models |
      select(($models | length) > 0) |
      (($p.env | as_arr)[0] // "") as $env_var |
      {
        name: ($p.name // $pid),
        id: $pid,
        api_key: (if ($env_var | type) == "string" and ($env_var | test("^[A-Za-z_][A-Za-z0-9_]*$")) then "$" + $env_var else "" end),
        api_endpoint: $base_url,
        type: crush_type($p.npm // ""),
        default_large_model_id: $models[0].id,
        default_small_model_id: $models[0].id,
        models: $models
      }
    ] as $mdev_providers |

    $catwalk + $mdev_providers
  ' > "${PROVIDERS_JSON}.tmp" 2>/dev/null || true

  cleanup_file "${CATWALK_CACHE}.empty"
  cleanup_file "${MODELS_CACHE}.empty"

  valid_out=""
  valid_out=$("$JQ" -r 'if type == "array" and length > 0 then "ok" else "bad" end' "${PROVIDERS_JSON}.tmp" 2>/dev/null) || valid_out=""
  if [[ "$valid_out" == "ok" ]]; then
    "$JQ" '.' "${PROVIDERS_JSON}.tmp" > "$PROVIDERS_JSON"
  fi
  cleanup_file "${PROVIDERS_JSON}.tmp"
fi