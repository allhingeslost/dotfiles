#!/usr/bin/env nu
#MISE description="launch or manage neovim / lazyvim"
#MISE interactive=true
#MISE dir="{{ cwd }}"
#MISE alias="nvim"

const LAZYVIM_REPO = "https://github.com/LazyVim/starter"

def step [label: string] {
  print ""
  ^gum style --bold --foreground 212 $"→ ($label)"
}

def nvim-paths [] {
  let home = ('~' | path expand)
  if $nu.os-info.name == 'windows' {
    let local_app_data = ($env.LOCALAPPDATA? | default ($home | path join "AppData" "Local"))
    let config = ($local_app_data | path join "nvim")
    let data = ($local_app_data | path join "nvim-data")
    {
      config: $config
      data: $data
      optional: [$data]
    }
  } else {
    let config = (($env.XDG_CONFIG_HOME? | default ($home | path join ".config")) | path join "nvim")
    let data = (($env.XDG_DATA_HOME? | default ($home | path join ".local" "share")) | path join "nvim")
    let state = (($env.XDG_STATE_HOME? | default ($home | path join ".local" "state")) | path join "nvim")
    let cache = (($env.XDG_CACHE_HOME? | default ($home | path join ".cache")) | path join "nvim")
    {
      config: $config
      data: $data
      optional: [$data $state $cache]
    }
  }
}

def is-lazyvim [config_dir: path] {
  if not ($config_dir | path exists) { return false }
  if ($config_dir | path join "lua" "config" "lazy.lua" | path exists) { return true }
  if ($config_dir | path join "lazyvim.json" | path exists) { return true }

  let init_lua = ($config_dir | path join "init.lua")
  if ($init_lua | path exists) {
    let content = (try { open --raw $init_lua } catch { "" })
    return (($content | str contains "config.lazy") or ($content | str contains "LazyVim"))
  }

  false
}

def backup-path [target: path] {
  if not ($target | path exists) { return }
  let default_bak = $"($target).bak"
  let bak = if not ($default_bak | path exists) {
    $default_bak
  } else {
    $"($target).bak.(date now | format date '%Y%m%d-%H%M%S')"
  }
  print $"  ($target) → ($bak)"
  mv $target $bak
}

def remove-dir [target: path] {
  if not ($target | path exists) { return }
  try {
    rm -rf $target
  } catch {
    if $nu.os-info.name == 'windows' {
      ^powershell -NoProfile -Command $"Remove-Item -LiteralPath '($target)' -Recurse -Force"
    } else {
      error make { msg: $"Failed to remove ($target)" }
    }
  }
}

def nv-launch [] {
  if (which nvim | is-empty) {
    print ""
    ^gum style --foreground 196 "✗ nvim not found in PATH."
    return
  }
  cd ($env.MISE_ORIGINAL_CWD? | default (pwd))
  ^nvim
}

def nv-init-lazyvim [paths: record] {
  if (which git | is-empty) {
    print ""
    ^gum style --foreground 196 "✗ git is required to clone LazyVim starter."
    return
  }

  if ($paths.config | path exists) {
    if (ls -a $paths.config | is-empty) {
      remove-dir $paths.config
    } else {
      step $"Existing Neovim config found at ($paths.config)"
      let backup_cfg = ((try {
        ^gum choose --header "Backup existing Neovim config before replacing?" ...[
          $"('Yes' | fill -a left -w 6)  — move to .bak \(recommended\)"
          $"('No'  | fill -a left -w 6)  — remove without backup"
          "cancel"
        ]
      } catch { "" }) | str trim)

      if ($backup_cfg | is-empty) or ($backup_cfg == "cancel") {
        print "Cancelled."
        return
      }

      match ($backup_cfg | split row " " | first) {
        "Yes" => {
          step "Backing up current Neovim config"
          backup-path $paths.config
        }
        "No" => {
          step "Removing current Neovim config (no backup)"
          remove-dir $paths.config
        }
        _ => {
          print "Cancelled."
          return
        }
      }
    }
  }

  let existing_optional = ($paths.optional | where { |d| $d | path exists })
  if not ($existing_optional | is-empty) {
    print ""
    ^gum style --foreground 245 "Optional Neovim directories found:"
    for d in $existing_optional {
      print $"  - ($d)"
    }
    let backup_opt = ((try {
      ^gum choose --header "Backup optional data/state/cache directories?" ...[
        $"('Yes' | fill -a left -w 3)  — move to .bak \(recommended\)"
        $"('No'  | fill -a left -w 3)  — skip backup"
      ]
    } catch { "" }) | str trim)

    if ($backup_opt | split row " " | first) == "Yes" {
      step "Backing up optional Neovim directories"
      for d in $existing_optional {
        backup-path $d
      }
    } else {
      print "Skipped optional backups."
    }
  }

  step $"Cloning LazyVim starter into ($paths.config)"
  mkdir ($paths.config | path dirname)
  let cloned = (try {
    ^git clone $LAZYVIM_REPO $paths.config
    true
  } catch { false })
  if not $cloned {
    print ""
    ^gum style --foreground 196 "✗ Failed to clone LazyVim starter."
    return
  }

  let git_dir = ($paths.config | path join ".git")
  if ($git_dir | path exists) {
    step "Removing .git folder from starter"
    remove-dir $git_dir
  }

  print ""
  ^gum style --foreground 42 "✓ LazyVim starter installed!"
  print ""
  if (try { ^gum confirm "Start Neovim now?"; true } catch { false }) {
    nv-launch
  }
}

def nv-update-lazyvim [] {
  if (which nvim | is-empty) {
    print ""
    ^gum style --foreground 196 "✗ nvim not found in PATH."
    return
  }

  step 'Updating LazyVim & plugins (nvim --headless "+Lazy! sync" +qa)'
  let ok = (try {
    ^nvim --headless "+Lazy! sync" +qa
    true
  } catch { false })

  print ""
  if $ok {
    ^gum style --foreground 42 "✓ LazyVim plugins synced & updated!"
  } else {
    ^gum style --foreground 196 "✗ LazyVim update failed."
  }
}

let paths = (nvim-paths)
let has_nvim = not (which nvim | is-empty)
let nvim_ver = if $has_nvim {
  let ver = (^nvim --version | complete)
  if $ver.exit_code == 0 {
    $ver.stdout | lines | first | str trim
  } else {
    "installed"
  }
} else {
  "(not installed)"
}

let has_config = ($paths.config | path exists)
let config_non_empty = if $has_config { not (ls -a $paths.config | is-empty) } else { false }
let has_lazyvim = (is-lazyvim $paths.config)

let state_label = if $has_lazyvim {
  "lazyvim"
} else if $config_non_empty {
  "custom config (no LazyVim)"
} else {
  "(not configured)"
}

^gum style --bold --border rounded --border-foreground 212 --padding "0 1" "Neovim"
print $"  os     : ($nu.os-info.name)"
print $"  nvim   : ($nvim_ver)"
print $"  config : ($paths.config)"
print $"  data   : ($paths.data)"
print $"  state  : ($state_label)"
print ""

let choices = if $has_lazyvim {
  [
    $"('launch'         | fill -a left -w 14)  — start Neovim"
    $"('lazyvim update' | fill -a left -w 14)  — sync & update LazyVim plugins"
    "quit"
  ]
} else {
  [
    $"('launch'       | fill -a left -w 14)  — start Neovim"
    $"('lazyvim init' | fill -a left -w 14)  — setup LazyVim starter"
    "quit"
  ]
}

let picked = ((try { ^gum choose --header "nvim — pick an action:" ...$choices } catch { "" }) | str trim)
if ($picked | is-empty) { exit 0 }

let action = ($picked | split row "—" | first | str trim)

match $action {
  "launch" => { nv-launch }
  "lazyvim init" => { nv-init-lazyvim $paths }
  "lazyvim update" => { nv-update-lazyvim }
  _ => {}
}