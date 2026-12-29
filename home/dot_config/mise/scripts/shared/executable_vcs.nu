#!/usr/bin/env nu
#MISE description="configure & edit git / jj settings"
#MISE interactive=true
#MISE dir="{{ cwd }}"
#MISE alias="vcs"

def confirm [
  prompt: string
  --affirmative: string = "Yes"
  --negative: string = "No"
  --default-false
]: nothing -> bool {
  try {
    if $default_false {
      ^gum confirm --default=false --affirmative $affirmative --negative $negative $prompt
    } else {
      ^gum confirm --affirmative $affirmative --negative $negative $prompt
    }
    true
  } catch {
    false
  }
}

def prompt-input [
  header: string
  --value: string = ""
  --placeholder: string = ""
]: nothing -> any {
  try {
    if ($value | is-empty) {
      ^gum input --header $header --placeholder $placeholder
    } else {
      ^gum input --header $header --value $value --placeholder $placeholder
    }
  } catch {
    null
  }
}

def banner [title: string] {
  print ""
  ^gum style --bold --border rounded --border-foreground 212 --padding "0 1" $title
}

# --- VCS / Scope helpers ---

def in-repo [vcs: string]: nothing -> bool {
  if $vcs == "jj" {
    (^jj config path --repo | complete).exit_code == 0
  } else {
    let res = (^git rev-parse --is-inside-work-tree | complete)
    ($res.exit_code == 0) and (($res.stdout | str trim) == "true")
  }
}

def scope-flag [vcs: string, scope: string]: nothing -> string {
  if $vcs == "jj" {
    if $scope == "repo" { "--repo" } else { "--user" }
  } else {
    if $scope == "local" { "--local" } else { "--global" }
  }
}

def config-file-path [vcs: string, scope: string]: nothing -> string {
  let flag = (scope-flag $vcs $scope)
  if $vcs == "jj" {
    (^jj config path $flag | lines | first | str trim)
  } else if $scope == "local" {
    (^git rev-parse --git-path config | str trim)
  } else {
    let origin = (^git config --global --list --show-origin | complete)
    if $origin.exit_code == 0 {
      let first_file = (
        $origin.stdout
        | lines
        | each { parse -r '^file:(?<path>[^\t]+)\t' | get -o 0.path }
        | where { $in != null }
        | get -o 0
      )
      if $first_file != null {
        return ($first_file | str trim)
      }
    }
    let xdg_git = (($env.XDG_CONFIG_HOME? | default ($nu.home-dir | path join ".config")) | path join "git" "config")
    let home_git = ($nu.home-dir | path join ".gitconfig")
    if ($xdg_git | path exists) and (not ($home_git | path exists)) {
      $xdg_git
    } else {
      $home_git
    }
  }
}

# --- Read / Write / Unset helpers ---

def parse-toml-scalar [raw_toml: string]: nothing -> any {
  try {
    $"v = ($raw_toml)" | from toml | get v
  } catch {
    null
  }
}

def get-key [vcs: string, scope: string, key: string]: nothing -> string {
  let flag = (scope-flag $vcs $scope)
  if $vcs == "jj" {
    let res = (^jj config list $flag -T 'value' $key | complete)
    if $res.exit_code != 0 { return "" }
    let raw = ($res.stdout | str trim)
    if ($raw | is-empty) { return "" }
    let parsed = (parse-toml-scalar $raw)
    if ($parsed | describe) == "string" { $parsed } else { $raw }
  } else {
    let res = (^git config $flag --get $key | complete)
    if $res.exit_code == 0 { $res.stdout | str trim } else { "" }
  }
}

def set-key [vcs: string, scope: string, key: string, value: string, --force-string]: nothing -> bool {
  let flag = (scope-flag $vcs $scope)
  if $vcs == "jj" {
    if $force_string {
      let res = (^jj config set $flag $key ($value | to json) | complete)
      if $res.exit_code != 0 {
        ^gum log --level error ($res.stderr | str trim)
        return false
      }
      return true
    }
    # Try as TOML expression first; fall back to TOML string quoting if needed
    let res = (^jj config set $flag $key $value | complete)
    if $res.exit_code == 0 {
      return true
    }
    let res_str = (^jj config set $flag $key ($value | to json) | complete)
    if $res_str.exit_code == 0 {
      return true
    }
    ^gum log --level error ($res_str.stderr | str trim)
    false
  } else {
    let existing = (^git config $flag --get-all $key | complete)
    let count = if $existing.exit_code == 0 { $existing.stdout | lines | length } else { 0 }
    let res = if $count > 1 {
      if not (confirm $"Key '($key)' has ($count) entries. Replace all with new value?" --default-false) {
        return false
      }
      (^git config $flag --replace-all $key $value | complete)
    } else {
      (^git config $flag $key $value | complete)
    }
    if $res.exit_code != 0 {
      ^gum log --level error ($res.stderr | str trim)
      return false
    }
    true
  }
}

def unset-key [vcs: string, scope: string, key: string]: nothing -> bool {
  let flag = (scope-flag $vcs $scope)
  let res = if $vcs == "jj" {
    (^jj config unset $flag $key | complete)
  } else {
    (^git config $flag --unset-all $key | complete)
  }
  if $res.exit_code != 0 {
    ^gum log --level error ($res.stderr | str trim)
    return false
  }
  true
}

def list-fields [vcs: string, scope: string]: nothing -> table<key: string, value: string, is_string: bool> {
  let flag = (scope-flag $vcs $scope)
  if $vcs == "jj" {
    let res = (^jj config list $flag -T 'name ++ "\n"' | complete)
    if $res.exit_code != 0 { return [] }
    $res.stdout
    | lines
    | where { not ($in | is-empty) }
    | each { |k|
      let raw = ((^jj config list $flag -T 'value' $k | complete).stdout | str trim)
      let parsed = (parse-toml-scalar $raw)
      let is_str = (($parsed | describe) == "string")
      {
        key: $k
        value: (if $is_str { $parsed } else { $raw })
        is_string: $is_str
      }
    }
  } else {
    let res = (^git config $flag --list | complete)
    if $res.exit_code != 0 { return [] }
    $res.stdout
    | lines
    | where { not ($in | is-empty) }
    | each { |line|
      let m = ($line | parse -r '^(?<key>[^=]+?)(?:=(?<val>.*))?$' | get -o 0)
      {
        key: ($m.key? | default $line)
        value: ($m.val? | default "")
        is_string: true
      }
    }
  }
}

# --- Actions ---

def action-identity [vcs: string, scope: string] {
  banner $"($vcs) ($scope) — Name & Email"
  let cur_name  = (get-key $vcs $scope "user.name")
  let cur_email = (get-key $vcs $scope "user.email")

  let raw_name = (prompt-input "user.name (Esc to cancel)" --value $cur_name --placeholder "e.g. Jane Doe")
  if $raw_name == null {
    ^gum log --level warn "Cancelled."
    return
  }
  let name = ($raw_name | str trim)
  if ($name | is-empty) {
    ^gum log --level error "user.name cannot be empty."
    return
  }

  let raw_email = (prompt-input "user.email (Esc to cancel)" --value $cur_email --placeholder "e.g. jane@example.com")
  if $raw_email == null {
    ^gum log --level warn "Cancelled."
    return
  }
  let email = ($raw_email | str trim)
  if ($email | is-empty) {
    ^gum log --level error "user.email cannot be empty."
    return
  }

  if (set-key $vcs $scope "user.name" $name --force-string) and (set-key $vcs $scope "user.email" $email --force-string) {
    ^gum log --level info $"Updated ($vcs) ($scope) identity: ($name) <($email)>"
  }
}

def action-fields [vcs: string, scope: string] {
  loop {
    let fields = (list-fields $vcs $scope)
    let add_label = "+ Add / set a key"
    let unset_label = "- Unset a key"
    let back_label = "← Back"

    let display_rows = (
      $fields
      | each { |f| $"($f.key | fill -a left -w 30) = ($f.value | str replace --all "\n" ' ')" }
    )
    let choices = [$add_label ...(if ($fields | is-empty) { [] } else { [$unset_label] }) $back_label ...$display_rows]

    let picked = try {
      $choices | str join "\n" | ^gum filter --header $"($vcs) ($scope) active fields  \(type to filter • Enter to edit • Esc to back\)"
    } catch {
      ""
    } | str trim

    if ($picked | is-empty) or ($picked == $back_label) {
      break
    }

    if $picked == $add_label {
      let placeholder = if $vcs == "jj" { "e.g. ui.default-command" } else { "e.g. init.defaultBranch" }
      let raw_key = (prompt-input "Config key name (Esc to cancel)" --placeholder $placeholder)
      if $raw_key == null { continue }
      let key = ($raw_key | str trim)
      if ($key | is-empty) {
        ^gum log --level warn "Empty key — skipped."
        continue
      }

      let cur = (get-key $vcs $scope $key)
      let val_hint = if $vcs == "jj" { "Value (TOML or plain string)" } else { "Value" }
      let raw_val = (prompt-input $"($val_hint) for ($key)" --value $cur --placeholder "value")
      if $raw_val == null { continue }

      if (set-key $vcs $scope $key ($raw_val | str trim)) {
        ^gum log --level info $"Set ($key)"
      }
      continue
    }

    if $picked == $unset_label {
      let key_to_unset = try {
        $fields | each { $in.key } | str join "\n" | ^gum filter --header "Select key to unset (Esc to cancel)"
      } catch {
        ""
      } | str trim
      if ($key_to_unset | is-empty) { continue }
      if (confirm $"Unset '($key_to_unset)' from ($vcs) ($scope) config?" --default-false) {
        if (unset-key $vcs $scope $key_to_unset) {
          ^gum log --level info $"Unset ($key_to_unset)"
        }
      }
      continue
    }

    # Edit picked active field
    let idx = ($display_rows | enumerate | where { $in.item == $picked } | get -o 0.index)
    if $idx == null { continue }
    let entry = ($fields | get $idx)

    let hint = if ($vcs == "jj") and (not $entry.is_string) {
      $"Edit TOML value for ($entry.key) \(Esc to cancel\)"
    } else {
      $"Edit value for ($entry.key) \(Esc to cancel\)"
    }

    let raw_new = (prompt-input $hint --value $entry.value --placeholder "new value")
    if $raw_new == null { continue }
    let new_val = ($raw_new | str trim)

    if ($new_val == $entry.value) {
      ^gum log --level info "Unchanged."
      continue
    }

    let ok = if ($vcs == "jj") and $entry.is_string {
      set-key $vcs $scope $entry.key $new_val --force-string
    } else {
      set-key $vcs $scope $entry.key $new_val
    }
    if $ok {
      ^gum log --level info $"Updated ($entry.key)"
    }
  }
}

def validate-config [vcs: string, content: string]: nothing -> string {
  if $vcs == "jj" {
    try {
      $content | from toml | ignore
      ""
    } catch { |err|
      $"Invalid TOML: ($err.msg)"
    }
  } else {
    let tmp = (mktemp -t gitcfg-XXXXXX.ini)
    $content | save --force $tmp
    let res = (^git config --file $tmp --list | complete)
    try { rm $tmp }
    if $res.exit_code == 0 {
      ""
    } else {
      ($res.stderr | str trim)
    }
  }
}

def action-window [vcs: string, scope: string] {
  let path = (config-file-path $vcs $scope)
  let current = if ($path | path exists) {
    open --raw $path | str replace --all "\r\n" "\n"
  } else if $vcs == "jj" {
    "[user]\nname = \"\"\nemail = \"\"\n"
  } else {
    "[user]\n\tname = \n\temail = \n"
  }

  mut draft = $current
  loop {
    let edited = try {
      $draft
      | ^gum write --char-limit 0 --show-line-numbers --width 0 --height 20 --header $"($path)  •  Ctrl+D: save  •  Esc: cancel"
    } catch {
      null
    }

    if $edited == null {
      ^gum log --level warn "Edit cancelled — no changes saved."
      return
    }

    let normalized = $"($edited | str replace --all "\r\n" "\n" | str trim --right)\n"
    if ($path | path exists) and ($normalized == $"($current | str trim --right)\n") {
      ^gum log --level info "No changes made."
      return
    }

    let err = (validate-config $vcs $normalized)
    if not ($err | is-empty) {
      ^gum log --level error $err
      if (confirm "Syntax error detected. Re-open edit window to fix?" --affirmative "Re-edit" --negative "Discard") {
        $draft = $normalized
        continue
      } else {
        ^gum log --level warn "Discarded invalid edits."
        return
      }
    }

    mkdir ($path | path dirname)
    $normalized | save --force $path
    ^gum log --level info $"Saved ($path)"
    break
  }
}

def action-editor [vcs: string, scope: string] {
  let flag = (scope-flag $vcs $scope)
  if $vcs == "jj" {
    ^jj config edit $flag
  } else {
    ^git config $flag --edit
  }
}

def action-show [vcs: string, scope: string] {
  let path = (config-file-path $vcs $scope)
  let exists_note = if ($path | path exists) { "" } else { " (not created yet)" }
  let fields = (list-fields $vcs $scope)

  let lines = [
    $"Tool  : ($vcs)"
    $"Scope : ($scope)"
    $"File  : ($path)($exists_note)"
    ""
    ...(if ($fields | is-empty) {
      ["(no settings configured in this scope)"]
    } else {
      $fields | each { $"($in.key) = ($in.value)" }
    })
  ]

  print ""
  ^gum style --border rounded --border-foreground 214 --padding "0 1" ...$lines
}

# --- Main flow ---

def pick-vcs-and-scope []: nothing -> record<vcs: string, scope: string> {
  let vcs = ((try { ^gum choose --header "VCS Config — select tool:" "jj" "git" "quit" } catch { "" }) | str trim)
  if ($vcs | is-empty) or ($vcs == "quit") {
    ^gum log --level warn "Cancelled."
    exit 0
  }

  if (which $vcs | is-empty) {
    ^gum log --level error $"'($vcs)' not found in PATH."
    exit 1
  }

  let scope = if (in-repo $vcs) {
    let choices = if $vcs == "jj" { ["user" "repo" "quit"] } else { ["global" "local" "quit"] }
    let picked = ((try { ^gum choose --header $"($vcs) scope:" ...$choices } catch { "" }) | str trim)
    if ($picked | is-empty) or ($picked == "quit") {
      ^gum log --level warn "Cancelled."
      exit 0
    }
    $picked
  } else {
    if $vcs == "jj" { "user" } else { "global" }
  }

  { vcs: $vcs, scope: $scope }
}

banner "VCS Config (git / jj)"
mut target = (pick-vcs-and-scope)

loop {
  let menu = [
    $"('identity' | fill -a left -w 8)  — set user.name & user.email"
    $"('fields'   | fill -a left -w 8)  — edit active fields / add / unset"
    $"('window'   | fill -a left -w 8)  — open inline TUI edit window"
    $"('editor'   | fill -a left -w 8)  — open config file in $EDITOR"
    $"('show'     | fill -a left -w 8)  — view current config & file path"
    $"('switch'   | fill -a left -w 8)  — switch git/jj or scope"
    "quit"
  ]

  print ""
  let picked = ((try {
    ^gum choose --header $"($target.vcs) [($target.scope)] — pick an action:" ...$menu
  } catch {
    ""
  }) | str trim)
  let action = if ($picked | is-empty) { "" } else { $picked | split row " " | first }

  match $action {
    "identity" => { action-identity $target.vcs $target.scope }
    "fields"   => { action-fields $target.vcs $target.scope }
    "window"   => { action-window $target.vcs $target.scope }
    "editor"   => { action-editor $target.vcs $target.scope }
    "show"     => { action-show $target.vcs $target.scope }
    "switch"   => { $target = (pick-vcs-and-scope) }
    _          => { break }
  }
}