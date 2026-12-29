#!/usr/bin/env nu
#MISE description="manage secrets with fnox"
#MISE interactive=true
#MISE alias="fnox"

const REPO = "git@github.com:allhingeslost/secrets.git"

def step [label: string] {
  print ""
  ^gum style --bold --foreground 212 $"→ ($label)"
}

def fnox-dir [] {
  if $nu.os-info.name == 'windows' {
    $env.LOCALAPPDATA | path join "fnox"
  } else if ($env.XDG_CONFIG_HOME? | is-empty) {
    $nu.home-dir | path join ".config" "fnox"
  } else {
    $env.XDG_CONFIG_HOME | path join "fnox"
  }
}

def fnox-init [] {
  let dir = (fnox-dir)
  step $"Cloning secrets repo to ($dir)"
  ^git clone $REPO $dir
  ^gum log --level info "Secrets repo cloned."
}

def fnox-pull [] {
  let dir = (fnox-dir)
  step "Pulling secrets (ff-only)"
  ^git -C $dir pull --ff-only
}

def fnox-push [] {
  let dir = (fnox-dir)
  step "Staging changes"
  ^git -C $dir add -A

  let dirty = (not ((^git -C $dir status --porcelain | complete).stdout | str trim | is-empty))
  if $dirty {
    let msg = (date now | format date "Sync: %b %d, %Y at %-I:%M %p")
    step $"Committing: ($msg)"
    ^git -C $dir commit -m $msg
  } else {
    ^gum log --level info "No new changes to commit."
  }

  step "Pushing secrets"
  ^git -C $dir push
}

def fnox-sync [] {
  let dir = (fnox-dir)

  if (try { ^gum confirm "Pull latest changes from remote?"; true } catch { false }) {
    fnox-pull
  } else {
    print "Skipped pull — checking local changes."
  }

  let dirty = (not ((^git -C $dir status --porcelain | complete).stdout | str trim | is-empty))
  let ahead_res = (^git -C $dir rev-list --count '@{u}..HEAD' | complete)
  let ahead_txt = ($ahead_res.stdout | str trim)
  let ahead = if $ahead_res.exit_code == 0 and not ($ahead_txt | is-empty) {
    $ahead_txt | into int
  } else {
    0
  }

  if (not $dirty) and ($ahead == 0) {
    print ""
    ^gum style --foreground 42 "✓ Already in sync — nothing to push."
    return
  }

  if $dirty {
    step "Local changes"
    ^git -C $dir status --short
    print ""
    if (try { ^gum confirm "Show diff?"; true } catch { false }) {
      ^git -C $dir diff
    }
  }

  if $ahead > 0 {
    print ""
    ^gum style --foreground 214 $"  ($ahead) local commit\(s\) ahead of remote"
  }

  print ""
  let next = ((try {
    ^gum choose --header "Push these changes?" ...[
      $"('push' | fill -a left -w 4)  — stage, commit & push"
      "skip"
    ]
  } catch { "" }) | str trim)
  if ($next | is-empty) {
    print "Skipped push."
    return
  }

  match ($next | split row " " | first) {
    "push" => { fnox-push }
    _ => { print "Skipped push." }
  }
}

let dir = (fnox-dir)
let cloned = ($dir | path join ".git" | path exists)

^gum style --bold --border rounded --border-foreground 212 --padding "0 1" "Fnox"
print $"  dir  : ($dir)"
print $"  repo : ($REPO)"
print $"  state: (if $cloned { 'cloned' } else { '(not initialized)' })"
print ""

let choices = if $cloned {
  [
    $"('sync' | fill -a left -w 4)  — pull → status/diff → push \(interactive\)"
    $"('pull' | fill -a left -w 4)  — git pull --ff-only"
    $"('push' | fill -a left -w 4)  — add, commit & push"
    "quit"
  ]
} else {
  [
    $"('init' | fill -a left -w 4)  — clone secrets repo"
    "quit"
  ]
}

let picked = ((try { ^gum choose --header "fnox — pick an action:" ...$choices } catch { "" }) | str trim)
if ($picked | is-empty) { exit 0 }

let action = ($picked | split row " " | first)

match $action {
  "sync" => { fnox-sync }
  "pull" => { fnox-pull }
  "push" => { fnox-push }
  "init" => { fnox-init }
  _ => {}
}