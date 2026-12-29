#!/usr/bin/env nu
#MISE description="windows SSH key setup / reset"
#MISE interactive=true
#MISE alias="ssh"

const WIN_SSH = 'C:\Windows\System32\OpenSSH'

def step [label: string] {
  print ""
  ^gum style --bold --foreground 212 $"→ ($label)"
}

def ssh-paths [] {
  let ssh_dir = ($nu.home-dir | path join ".ssh")
  let key = ($ssh_dir | path join "id_ed25519")
  {
    dir: $ssh_dir
    key: $key
    pub: $"($key).pub"
    ssh: ($WIN_SSH | path join "ssh.exe")
    add: ($WIN_SSH | path join "ssh-add.exe")
    keygen: ($WIN_SSH | path join "ssh-keygen.exe")
  }
}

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

def ssh-setup [] {
  let p = (ssh-paths)
  ^gum style --bold --border rounded --border-foreground 212 --padding "0 1" "SSH Key Setup (id_ed25519)"

  # 1. Generate key
  step "1/5 Generate SSH key"
  if ($p.key | path exists) {
    ^gum log --level info $"Key already exists at ($p.key) — skipping."
  } else {
    let raw_label = try {
      ^gum input --header "Label / comment for SSH key" --placeholder "e.g. windows-laptop-2026 or noreply email (Esc to cancel)"
    } catch {
      null
    }
    if $raw_label == null {
      ^gum log --level warn "Cancelled."
      exit 0
    }
    let label = ($raw_label | str trim)
    if ($label | is-empty) {
      ^gum log --level error "Label cannot be empty."
      exit 1
    }

    mkdir $p.dir
    ^$p.keygen -t ed25519 -C $label -f $p.key
  }

  # 2. Ensure ssh-agent is running & load key
  step "2/5 Start ssh-agent & load key"
  let is_running = ((^sc.exe query ssh-agent | complete).stdout | str contains "RUNNING")
  let is_auto    = ((^sc.exe qc ssh-agent    | complete).stdout | str contains "AUTO_START")

  mut cmds = []
  if not $is_auto    { $cmds = ($cmds | append "sc config ssh-agent start= auto") }
  if not $is_running { $cmds = ($cmds | append "sc start ssh-agent") }

  if not ($cmds | is-empty) {
    let joined = ($cmds | str join " && ")
    if ((^net session | complete).exit_code == 0) {
      ^cmd.exe /c $joined
    } else {
      ^gum log --level info "Requesting admin rights to enable/start ssh-agent..."
      let ps_cmd = '$p = Start-Process cmd.exe -Verb RunAs -Wait -PassThru -ArgumentList "/c", "' + $joined + '"; exit $p.ExitCode'
      ^powershell -NoProfile -Command $ps_cmd
    }
  }
  ^$p.add $p.key
  ^gum log --level info $"Loaded ($p.key) into ssh-agent."

  # 3. Copy public key & wait for upload
  step "3/5 Copy public key"
  if not ($p.pub | path exists) {
    ^gum log --level error $"Public key not found at ($p.pub)."
    exit 1
  }
  open --raw $p.pub | str trim | ^clip.exe
  ^gum log --level info "Public key copied to clipboard."

  ^gum style --border rounded --border-foreground 214 --padding "0 1" ...[
    "Add the copied public key to your Git hosts:"
    "  GitHub   : https://github.com/settings/ssh/new"
    "  Tangled  : https://tangled.org/settings/keys/new"
    "  Codeberg : https://codeberg.org/user/settings/keys"
  ]
  print ""

  if not (confirm "Have you added the key to your Git hosts?" --affirmative "Yes, continue" --negative "Stop here") {
    ^gum log --level warn "Stopped before Git config/test. Re-run 'mise run ssh' and pick setup when ready (existing key will be skipped)."
    exit 0
  }

  # 4. Configure Git to use Windows OpenSSH
  step "4/5 Configure Git core.sshCommand"
  let git_ssh = ($p.ssh | str replace --all '\' '/')
  ^git config --global core.sshCommand $git_ssh
  ^gum log --level info $"Set core.sshCommand = ($git_ssh)"

  # 5. Test GitHub SSH connection
  step "5/5 Test GitHub SSH"
  let res = (^$p.ssh -o StrictHostKeyChecking=accept-new -T git@github.com | complete)
  let output = $"($res.stdout)\n($res.stderr)" | str trim
  if ($res.exit_code in [0 1]) and ($output | str contains "successfully authenticated") {
    ^gum log --level info "GitHub SSH authentication succeeded."
  } else {
    if not ($output | is-empty) {
      print $output
    }
    let fail_code = if $res.exit_code == 0 { 1 } else { $res.exit_code }
    ^gum log --level error $"GitHub SSH test failed \(exit code ($fail_code)\)."
    exit $fail_code
  }
}

def ssh-reset [] {
  let p = (ssh-paths)
  ^gum style --bold --border rounded --border-foreground 212 --padding "0 1" "SSH Key Reset (id_ed25519)"

  let priv_status = if ($p.key | path exists) { $p.key } else { "(not found)" }
  let pub_status  = if ($p.pub | path exists) { $p.pub } else { "(not found)" }
  let git_ssh     = (^git config --global --get core.sshCommand | complete)
  let git_status  = if $git_ssh.exit_code == 0 { $git_ssh.stdout | str trim } else { "(not set)" }

  let agent_check   = (^$p.add -l | complete)
  let agent_running = ($agent_check.exit_code != 2)

  print ""
  ^gum style --bold "Current SSH state:"
  print $"  Private key : ($priv_status)"
  print $"  Public key  : ($pub_status)"
  print $"  git sshCmd  : ($git_status)"
  if $agent_running {
    print "  Loaded keys :"
    if ($agent_check.stdout | str trim | is-empty) {
      print "    (none)"
    } else {
      $agent_check.stdout | lines | each { print $"    ($in)" } | ignore
    }
  } else {
    print "  ssh-agent   : (not running)"
  }

  print ""
  let confirm_text = ((try {
    ^gum input --header "Delete id_ed25519 and unload it from ssh-agent?" --placeholder "Type RESET to confirm (Esc to cancel)"
  } catch {
    ""
  }) | str trim)
  if $confirm_text != "RESET" {
    ^gum log --level warn "Cancelled."
    exit 0
  }

  # Remove from ssh-agent BEFORE deleting the files so -d can read the key
  let agent_target = if ($p.key | path exists) {
    $p.key
  } else if ($p.pub | path exists) {
    $p.pub
  } else {
    null
  }
  if $agent_running and ($agent_target != null) {
    try { ^$p.add -d $agent_target }
  }

  for f in [$p.key $p.pub] {
    if ($f | path exists) {
      rm $f
      ^gum log --level info $"Deleted ($f)"
    }
  }

  print ""
  ^gum style --border rounded --border-foreground 214 --padding "0 1" ...[
    "Remember to delete the old public key from:"
    "  GitHub   : https://github.com/settings/keys"
    "  Tangled  : https://tangled.org/settings/keys"
    "  Codeberg : https://codeberg.org/user/settings/keys"
  ]
}

let menu = [
  $"('setup' | fill -a left -w 5)  — generate key, start ssh-agent, copy pubkey & configure git"
  $"('reset' | fill -a left -w 5)  — unload & delete id_ed25519"
  "quit"
]

let picked = ((try { ^gum choose --header "Windows SSH — pick an action:" ...$menu } catch { "" }) | str trim)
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
      if (confirm "Generate a new key now?" --affirmative "Yes, run setup" --negative "No" --default-false) {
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