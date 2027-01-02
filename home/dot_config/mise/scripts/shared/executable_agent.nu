#!/usr/bin/env nu
#MISE description="launch an ai coding agent via fnox"
#MISE interactive=true
#MISE dir="{{ cwd }}"
#MISE alias="agent"
#USAGE arg "[agent]" help="agent to launch"

const AGENTS = {
  opencode:  ["opencode" "--standalone"]
  crush:     ["crush"]
  codewhale: ["codewhale"]
  omp:       ["omp"]
}

let requested = ($env.usage_agent? | default "" | str trim)

let chosen = if ($requested | is-empty) {
  let choices = (($AGENTS | columns) | append "quit")
  let pick = ((try { ^gum choose --header "Launch agent:" ...$choices } catch { "" }) | str trim)
  if $pick == "quit" { "" } else { $pick }
} else {
  $requested
}

if ($chosen | is-empty) { exit 0 }

let cmd = ($AGENTS | get -o $chosen)
if $cmd == null {
  let valid = ($AGENTS | columns | str join ", ")
  ^gum log --level error $"Unknown agent '($chosen)'. Available: ($valid)"
  exit 1
}

^fnox exec -- ...$cmd