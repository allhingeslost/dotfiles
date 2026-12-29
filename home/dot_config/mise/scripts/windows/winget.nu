#!/usr/bin/env nu
#MISE description="upgrade winget"
#MISE interactive=true
#MISE alias="winget"
#USAGE arg "[action]" help="action to run"

def step [label: string] {
  print ""
  ^gum style --bold --foreground 212 $"→ ($label)"
}

def winget-upgrade [] {
  step "Upgrading winget Microsoft.AppInstaller"
  ^winget upgrade --id Microsoft.AppInstaller --exact --accept-source-agreements --accept-package-agreements
}

let requested = ($env.usage_action? | default "" | str trim)

let action = if ($requested | is-empty) {
  let choices = [
    $"('upgrade' | fill -a left -w 7)  — upgrade Microsoft.AppInstaller"
    "quit"
  ]
  let picked = ((try { ^gum choose --header "winget — pick an action:" ...$choices } catch { "" }) | str trim)
  if ($picked | is-empty) { exit 0 }
  let pick = ($picked | split row " " | first)
  if $pick == "quit" { exit 0 } else { $pick }
} else {
  $requested
}

match $action {
  "upgrade" => { winget-upgrade }
  _ => {
    ^gum log --level error $"Unknown action '($action)'. Available: upgrade"
    exit 1
  }
}