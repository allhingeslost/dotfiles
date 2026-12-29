#!/usr/bin/env nu
#MISE description="manage dotfiles with chezmoi"
#MISE interactive=true
#MISE alias="chezmoi"

const REPO = "git@github.com:allhingeslost/dotfiles.git"

def step [label: string] {
  print ""
  ^gum style --bold --foreground 212 $"→ ($label)"
}

def cz-init [] {
  let ssh = if $nu.os-info.name == 'windows' {
    'C:/Windows/System32/OpenSSH/ssh.exe'
  } else if not (which ssh.exe | is-empty) {
    'ssh.exe'
  } else {
    null
  }

  step $"Initializing chezmoi from ($REPO)"
  if $ssh != null {
    with-env { GIT_SSH_COMMAND: $ssh } { ^chezmoi init $REPO }
  } else {
    ^chezmoi init $REPO
  }
}

def cz-reinit [] {
  step "Re-initializing chezmoi (no repo)"
  ^chezmoi init
}

def cz-pull [] {
  step "Pulling dotfiles (without applying)"
  ^chezmoi update --apply=false
}

def cz-diff [] {
  step "Diffing dotfiles"
  ^chezmoi diff
}

def cz-apply [] {
  step "Applying dotfiles"
  ^chezmoi apply
}

def cz-save [] {
  step "Saving local changes (re-add)"
  ^chezmoi re-add
}

def cz-push [] {
  step "Pushing dotfiles"
  ^chezmoi push
}

def cz-sync-pull [] {
  let pulled = (try { ^gum confirm "Pull latest changes from remote?"; true } catch { false })
  let source_dir = if $pulled { ^chezmoi source-path | str trim } else { "" }
  let before_head = if $pulled {
    let r = (^git -C $source_dir rev-parse HEAD | complete)
    if $r.exit_code == 0 { $r.stdout | str trim } else { "" }
  } else {
    ""
  }

  if $pulled {
    cz-pull
  } else {
    print "Skipped pull — checking local diff."
  }

  let remote_changed = if $pulled and ($before_head | is-not-empty) {
    let r = (^git -C $source_dir rev-parse HEAD | complete)
    ($r.exit_code == 0) and (($r.stdout | str trim) != $before_head)
  } else {
    false
  }

  if $remote_changed {
    print ""
    if (try { ^gum confirm --default=false "Remote changes found — re-init chezmoi config (chezmoi init)?"; true } catch { false }) {
      cz-reinit
    } else {
      print "Skipped re-init."
    }
  }

  let status = (^chezmoi status | complete)
  if $status.exit_code == 0 and ($status.stdout | str trim | is-empty) {
    print ""
    ^gum style --foreground 42 "✓ Already in sync — nothing to apply."
    return
  }

  cz-diff

  print ""
  let next = ((try {
    ^gum choose --header "Apply these changes?" ...[
      $"('apply'       | fill -a left -w 11)  — apply all"
      $"('interactive' | fill -a left -w 11)  — prompt per file"
      "skip"
    ]
  } catch { "" }) | str trim)
  if ($next | is-empty) {
    print "Skipped apply."
    return
  }

  match ($next | split row " " | first) {
    "apply" => { cz-apply }
    "interactive" => {
      step "Applying dotfiles (interactive)"
      ^chezmoi apply --interactive
    }
    _ => { print "Skipped apply." }
  }
}

def cz-sync-push [] {
  let status = (^chezmoi status | complete)
  if $status.exit_code == 0 and not ($status.stdout | str trim | is-empty) {
    step "Diffing local changes (reverse)"
    ^chezmoi diff --reverse

    print ""
    let save_mode = ((try {
      ^gum choose --header "Re-add local changes to source?" ...[
        $"('re-add'      | fill -a left -w 11)  — re-add all modified files"
        $"('interactive' | fill -a left -w 11)  — prompt per file"
        "skip"
      ]
    } catch { "" }) | str trim)
    if ($save_mode | is-empty) { return }

    match ($save_mode | split row " " | first) {
      "re-add" => { cz-save }
      "interactive" => {
        step "Saving local changes (interactive re-add)"
        ^chezmoi re-add --interactive
      }
      _ => { print "Skipped re-add." }
    }
  } else {
    print "No local dotfile edits to re-add — checking source repo."
  }

  let git_st = (^chezmoi git -- status --short --branch | complete)
  if $git_st.exit_code == 0 {
    let st_out = ($git_st.stdout | str trim)
    if not ($st_out | is-empty) {
      step "Source repo status"
      print $st_out
    }
  }

  let dirty = (^chezmoi git -- status --porcelain | complete)
  let is_dirty = ($dirty.exit_code == 0) and (not ($dirty.stdout | str trim | is-empty))
  let ahead_res = (^chezmoi git -- rev-list --count '@{u}..HEAD' | complete)
  let is_ahead = if $ahead_res.exit_code == 0 {
    ((try { $ahead_res.stdout | str trim | into int } catch { 0 }) > 0)
  } else {
    true
  }

  if (not $is_dirty) and (not $is_ahead) {
    print ""
    ^gum style --foreground 42 "✓ Source repo is clean & up to date — nothing to push."
    return
  }

  print ""
  if (try { ^gum confirm "Push source repo changes to remote?"; true } catch { false }) {
    cz-push
  } else {
    print "Skipped push."
  }
}

def cz-sync [] {
  let mode_choices = [
    $"('pull' | fill -a left -w 4)  — pull → diff → apply \(interactive\)"
    $"('push' | fill -a left -w 4)  — re-add → diff → push \(interactive\)"
    "quit"
  ]
  let picked = ((try { ^gum choose --header "sync — choose flow:" ...$mode_choices } catch { "" }) | str trim)
  if ($picked | is-empty) { return }

  match ($picked | split row " " | first) {
    "pull" => { cz-sync-pull }
    "push" => { cz-sync-push }
    _ => {}
  }
}

let src_res = (^chezmoi source-path | complete)
let src_path = if $src_res.exit_code == 0 { $src_res.stdout | str trim } else { "" }

let wt_res = (^chezmoi execute-template '{{ .chezmoi.workingTree }}' | complete)
let wt_path = if $wt_res.exit_code == 0 { $wt_res.stdout | str trim } else { $src_path }

let cloned = (not ($wt_path | is-empty)) and ($wt_path | path join ".git" | path exists)
let source = if not ($src_path | is-empty) { $src_path } else { "(unknown)" }

^gum style --bold --border rounded --border-foreground 212 --padding "0 1" "Chezmoi"
print $"  source : ($source)"
if (not ($wt_path | is-empty)) and ($wt_path != $src_path) {
  print $"  root   : ($wt_path)"
}
print $"  repo   : ($REPO)"
print $"  state  : (if $cloned { 'cloned' } else { '(not initialized)' })"
print ""

let choices = if $cloned {
  [
    $"('sync'    | fill -a left -w 7)  — interactive pull or push flow"
    $"('pull'    | fill -a left -w 7)  — chezmoi update --apply=false"
    $"('diff'    | fill -a left -w 7)  — chezmoi diff"
    $"('apply'   | fill -a left -w 7)  — chezmoi apply"
    $"('save'    | fill -a left -w 7)  — chezmoi re-add"
    $"('push'    | fill -a left -w 7)  — chezmoi push"
    $"('re-init' | fill -a left -w 7)  — chezmoi init \(no repo\)"
    "quit"
  ]
} else {
  [
    $"('init' | fill -a left -w 4)  — clone & init dotfiles repo"
    "quit"
  ]
}

let picked = ((try { ^gum choose --header "chezmoi — pick an action:" ...$choices } catch { "" }) | str trim)
if ($picked | is-empty) { exit 0 }

let action = ($picked | split row " " | first)

match $action {
  "sync" => { cz-sync }
  "pull" => { cz-pull }
  "diff" => { cz-diff }
  "apply" => { cz-apply }
  "save" => { cz-save }
  "push" => { cz-push }
  "init" => { cz-init }
  "re-init" => { cz-reinit }
  _ => {}
}