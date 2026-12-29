#!/usr/bin/env -S nu -n
#MISE description="wsl2 ssh setup / reset"
#MISE interactive=true
#MISE alias="ssh"

const BASHRC_TARGETS = [
  "alias ssh='ssh.exe'"
  "alias ssh-add='ssh-add.exe'"
]

def step [label: string] {
  print ""
  ^gum style --bold --foreground 212 $"→ ($label)"
}

def confirm [
  prompt: string
  --affirmative: string = "Yes"
  --negative: string = "No"
]: nothing -> bool {
  try {
    ^gum confirm --default=false --affirmative $affirmative --negative $negative $prompt
    true
  } catch {
    false
  }
}

def ssh-setup [] {
  ^gum style --bold --border rounded --border-foreground 212 --padding "0 1" "WSL2 SSH Setup (via Windows ssh.exe)"

  if (which ssh.exe | is-empty) {
    ^gum log --level error "ssh.exe not found — these tasks are for WSL2 Ubuntu."
    exit 1
  }

  step "1/3 Configure Git core.sshCommand"
  ^git config --global core.sshCommand "ssh.exe"
  ^gum log --level info "Set core.sshCommand = ssh.exe"

  step "2/3 Add WSL2 SSH aliases to ~/.bashrc"
  let bashrc = ($nu.home-dir | path join ".bashrc")
  if not ($bashrc | path exists) { "" | save $bashrc }

  let raw = (open --raw $bashrc)
  let existing = ($raw | lines)
  let missing = ($BASHRC_TARGETS | where {|line| not ($line in $existing) })

  if ($missing | is-empty) {
    ^gum log --level info "Aliases already present in ~/.bashrc — skipping."
  } else {
    let prefix = if ($raw | is-empty) or ($raw | str ends-with "\n") { "" } else { "\n" }
    ($prefix + ($missing | str join "\n") + "\n") | save --append $bashrc
    for line in $missing { ^gum log --level info $"Added: ($line)" }
    ^gum style --border rounded --border-foreground 214 --padding "0 1" ...[
      "Run this to activate the aliases in your current shell:"
      "  source ~/.bashrc"
    ]
  }

  step "3/3 Test GitHub SSH"
  let status = try { ^ssh.exe -T git@github.com; 0 } catch {|e| $e.exit_code? | default 1 }
  if $status in [0 1] {
    ^gum log --level info "GitHub SSH authentication succeeded."
  } else {
    ^gum log --level error $"GitHub SSH test failed \(exit code ($status)\)."
    exit $status
  }
}

def ssh-reset [] {
  ^gum style --bold --border rounded --border-foreground 212 --padding "0 1" "WSL2 SSH Reset"
  ^gum style --border rounded --border-foreground 214 --padding "0 1" ...[
    "WSL2 shares your Windows SSH key via ssh.exe."
    "To delete or replace the key itself, run 'mise run ssh' and pick reset on Windows."
  ]

  let git_res = (^git config --global --get core.sshCommand | complete)
  let git_ssh = if $git_res.exit_code == 0 { $git_res.stdout | str trim } else { "" }

  let bashrc = ($nu.home-dir | path join ".bashrc")
  let lines_in = if ($bashrc | path exists) { open --raw $bashrc | lines } else { [] }
  let has_alias = ($BASHRC_TARGETS | any {|t| $t in $lines_in })

  print ""
  ^gum style --bold "Current WSL2 SSH state:"
  print $"  git sshCmd     : (if ($git_ssh | is-empty) { '(not set)' } else { $git_ssh })"
  print $"  bashrc aliases : (if $has_alias { 'present' } else { '(not found)' })"
  print ""

  if not ($git_ssh | is-empty) {
    if (confirm "Unset global git core.sshCommand in WSL2?" --affirmative "Yes, unset" --negative "Keep") {
      ^git config --global --unset core.sshCommand | complete | ignore
      ^gum log --level info "Unset core.sshCommand."
    } else {
      ^gum log --level warn "Kept core.sshCommand."
    }
  } else {
    ^gum log --level info "core.sshCommand is not set."
  }

  if $has_alias {
    if (confirm "Remove ssh / ssh-add aliases from ~/.bashrc?" --affirmative "Yes, remove" --negative "Keep") {
      let filtered = ($lines_in | where {|l| not ($l in $BASHRC_TARGETS) })
      let out = if ($filtered | is-empty) { "" } else { ($filtered | str join "\n") + "\n" }
      $out | save -f $bashrc
      ^gum log --level info "Removed aliases from ~/.bashrc (run 'source ~/.bashrc' or reopen your terminal)."
    } else {
      ^gum log --level warn "Kept aliases in ~/.bashrc."
    }
  }
}

let menu = [
  $"('setup' | fill -a left -w 5)  — configure git ssh.exe, add ~/.bashrc aliases & test github"
  $"('reset' | fill -a left -w 5)  — unset git core.sshCommand & remove ~/.bashrc aliases"
  "quit"
]

let picked = ((try { ^gum choose --header "WSL2 SSH — pick an action:" ...$menu } catch { "" }) | str trim)
mut next = if ($picked | is-empty) { "" } else { $picked | split row " " | first }

while ($next != "" and $next != "quit") {
  match $next {
    "setup" => {
      ssh-setup
      break
    }
    "reset" => {
      ssh-reset
      print ""
      if (confirm "Re-run WSL2 SSH setup now?" --affirmative "Yes, run setup" --negative "No") {
        $next = "setup"
      } else {
        break
      }
    }
    _ => {
      break
    }
  }
}