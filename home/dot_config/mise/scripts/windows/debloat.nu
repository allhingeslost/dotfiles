#!/usr/bin/env nu
#MISE description="windows debloat tools"
#MISE interactive=true
#MISE alias="debloat"

def step [label: string] {
  print ""
  ^gum style --bold --foreground 212 $"→ ($label)"
}

def debloat-edge [] {
  step "Uninstall Microsoft Edge"
  if ((^winget list --id Microsoft.Edge --exact --source winget --accept-source-agreements | complete).exit_code != 0) {
    ^gum log --level info "Microsoft Edge is already uninstalled."
    return
  }
  ^winget uninstall --id Microsoft.Edge --exact --source winget --accept-source-agreements
}

def debloat-search [] {
  step "Disable Windows Search indexing (WSearch)"
  let qc = (^sc.exe qc WSearch | complete)
  if $qc.exit_code != 0 {
    ^gum log --level warn "WSearch service not found."
    return
  }

  let is_disabled = ($qc.stdout | str contains "DISABLED")
  let is_stopped  = ((^sc.exe query WSearch | complete).stdout | str contains "STOPPED")
  if $is_disabled and $is_stopped {
    ^gum log --level info "Windows Search indexing (WSearch) is already stopped and disabled."
    return
  }

  let cmd = "sc stop WSearch & sc config WSearch start= disabled"
  if ((^net session | complete).exit_code == 0) {
    ^cmd.exe /c $cmd
  } else {
    ^gum log --level info "Requesting admin rights to stop & disable WSearch..."
    let ps_uac = '$p = Start-Process cmd.exe -Verb RunAs -Wait -PassThru -ArgumentList "/c", "' + $cmd + '"; exit $p.ExitCode'
    ^powershell -NoProfile -Command $ps_uac
  }
  ^gum log --level info "Windows Search indexing (WSearch) stopped and disabled."
}

def debloat-winutil [] {
  step "Launching Chris Titus WinUtil (admin)"
  if ((^net session | complete).exit_code == 0) {
    ^powershell -NoProfile -Command "irm 'https://christitus.com/win' | iex"
  } else {
    ^gum log --level info "Requesting admin rights to launch WinUtil..."
    let ps = r#'$c = "irm 'https://christitus.com/win' | iex"; Start-Process powershell -Verb RunAs -ArgumentList '-NoProfile', '-Command', ([char]34 + $c + [char]34)'#
    ^powershell -NoProfile -Command $ps
  }
}

let qc = (^sc.exe qc WSearch | complete)
let wsearch_state = if $qc.exit_code != 0 {
  "(not found)"
} else {
  let dis = ($qc.stdout | str contains "DISABLED")
  let stp = ((^sc.exe query WSearch | complete).stdout | str contains "STOPPED")
  if $dis and $stp {
    "stopped & disabled"
  } else if $dis {
    "disabled (still running)"
  } else if $stp {
    "stopped (enabled)"
  } else {
    "running / enabled"
  }
}

^gum style --bold --border rounded --border-foreground 212 --padding "0 1" "Windows Debloat"
print $"  WSearch : ($wsearch_state)"
print ""

let choices = [
  $"('edge'    | fill -a left -w 7)  — uninstall Microsoft Edge \(winget\)"
  $"('search'  | fill -a left -w 7)  — stop & disable WSearch indexing"
  $"('winutil' | fill -a left -w 7)  — launch Chris Titus WinUtil \(admin\)"
  "quit"
]

let picked = ((try { ^gum choose --header "Windows Debloat — pick an action:" ...$choices } catch { "" }) | str trim)
if ($picked | is-empty) { exit 0 }

let action = ($picked | split row " " | first)

match $action {
  "edge" => { debloat-edge }
  "search" => { debloat-search }
  "winutil" => { debloat-winutil }
  _ => {}
}