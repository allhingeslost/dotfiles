#!/usr/bin/env nu
#MISE description="inspect or initialize mise shims PATH for bash on Linux"
#MISE interactive=true
#MISE alias="mise-path"

const START_MARKER = "# >>> mise shims init >>>"
const END_MARKER = "# <<< mise shims init <<<"

def step [label: string] {
  print ""
  ^gum style --bold --foreground 212 $"→ ($label)"
}

def mise-shims-dir [] {
  let from_doctor = (try {
    let out = (^mise doctor --json | complete)
    if $out.exit_code == 0 {
      $out.stdout | from json | get -o dirs.shims
    } else { null }
  } catch { null })

  if not ($from_doctor | is-empty) {
    return $from_doctor
  }

  let home = ('~' | path expand)
  let data_dir = ($env.MISE_DATA_DIR? | default (
    ($env.XDG_DATA_HOME? | default ($home | path join ".local" "share")) | path join "mise"
  ))
  $data_dir | path join "shims"
}

def bash-profile-file [] {
  let home = ('~' | path expand)
  let bash_profile = ($home | path join ".bash_profile")
  if ($bash_profile | path exists) {
    $bash_profile
  } else {
    $home | path join ".profile"
  }
}

def systemd-env-file [] {
  let home = ('~' | path expand)
  let cfg = ($env.XDG_CONFIG_HOME? | default ($home | path join ".config"))
  $cfg | path join "environment.d" "999-mise-shims.conf"
}

def has-systemd [] {
  ("/run/systemd/system" | path exists) and (not (which systemctl | is-empty))
}

def file-has-shims [file: path, shims: string] {
  if not ($file | path exists) { return false }
  let content = (try { open --raw $file } catch { "" })
  (
    ($content | str contains $START_MARKER)
    or ($content | str contains $shims)
    or ($content | str contains "mise/shims")
    or (($content | str contains "mise activate") and ($content | str contains "--shims"))
  )
}

def remove-marked-block [content: string] {
  let state = ($content | lines | reduce --fold { skip: false, out: [] } { |line, acc|
    let t = ($line | str trim)
    if $t == $START_MARKER {
      { skip: true, out: $acc.out }
    } else if $t == $END_MARKER {
      { skip: false, out: $acc.out }
    } else if $acc.skip {
      $acc
    } else {
      { skip: false, out: ($acc.out | append $line) }
    }
  })
  let joined = ($state.out | str join (char nl) | str trim --right)
  if ($joined | is-empty) { "" } else { $"($joined)(char nl)" }
}

def run-reshim [] {
  step "Refreshing shims (mise reshim)"
  let res = (^mise reshim | complete)
  if $res.exit_code == 0 {
    ^gum style --foreground 42 "✓ Shims refreshed."
  } else {
    print $res.stderr
    ^gum style --foreground 196 "✗ mise reshim failed."
  }
}

def init-shims [shims: string, profile: path, env_file: path, use_systemd: bool] {
  if not ($shims | path exists) {
    if (try { ^gum confirm $"Shims directory ($shims) does not exist yet. Run `mise reshim` first?"; true } catch { false }) {
      run-reshim
    }
  }

  if not (file-has-shims $profile $shims) {
    step $"Adding mise shims to ($profile)"
    mkdir ($profile | path dirname)
    let block = ([
      $START_MARKER
      $'case ":$PATH:" in'
      $'  *":($shims):"*) ;;'
      $'  *) export PATH="($shims):$PATH" ;;'
      "esac"
      $END_MARKER
    ] | str join (char nl))

    let existing = if ($profile | path exists) {
      (try { open --raw $profile } catch { "" }) | str trim --right
    } else { "" }

    let next = if ($existing | is-empty) {
      $"($block)(char nl)"
    } else {
      $"($existing)(char nl)(char nl)($block)(char nl)"
    }
    $next | save --force --raw $profile
    ^gum style --foreground 42 $"✓ Updated ($profile)"
  }

  if $use_systemd and (not (file-has-shims $env_file $shims)) {
    step $"Writing systemd user env file ($env_file)"
    mkdir ($env_file | path dirname)
    ([
      $START_MARKER
      $"PATH=($shims):$PATH"
      $END_MARKER
      ""
    ] | str join (char nl)) | save --force --raw $env_file
    ^gum style --foreground 42 $"✓ Created ($env_file)"
  }

  print ""
  ^gum style --foreground 245 "  Log out and back in for GUI apps (like Sublime Text) to pick up the updated PATH."
}

def remove-shims [profile: path, env_file: path, use_systemd: bool] {
  if ($profile | path exists) {
    let content = (try { open --raw $profile } catch { "" })
    if ($content | str contains $START_MARKER) {
      step $"Removing managed block from ($profile)"
      (remove-marked-block $content) | save --force --raw $profile
      ^gum style --foreground 42 $"✓ Cleaned ($profile)"
    }
  }

  if $use_systemd and ($env_file | path exists) {
    step $"Removing ($env_file)"
    rm -f $env_file
    ^gum style --foreground 42 $"✓ Removed ($env_file)"
  }
}

# --- Status & Menu ---

if (which mise | is-empty) {
  ^gum style --foreground 196 "✗ mise not found in PATH."
  exit 1
}

let mise_ver = (try { ^mise --version | str trim } catch { "installed" })
let shims = (mise-shims-dir)
let shims_clean = ($shims | str trim --right --char '/')
let shims_state = if ($shims | path exists) { "exists" } else { "missing" }
let in_path = ($env.PATH | any { |p| ($p | str trim --right --char '/') == $shims_clean })

let profile = (bash-profile-file)
let profile_ok = (file-has-shims $profile $shims)
let use_systemd = (has-systemd)
let env_file = (systemd-env-file)
let systemd_ok = if $use_systemd { file-has-shims $env_file $shims } else { true }
let is_init = ($profile_ok and $systemd_ok)

^gum style --bold --border rounded --border-foreground 212 --padding "0 1" "mise PATH"
print $"  mise       : ($mise_ver)"
print $"  shims      : ($shims) [($shims_state)]"
print $"  shell PATH : (if $in_path { 'present' } else { 'missing' })"
print $"  profile    : ($profile) — (if $profile_ok { 'initialized' } else { 'NOT initialized' })"
if $use_systemd {
  print $"  systemd    : ($env_file) — (if $systemd_ok { 'initialized' } else { 'NOT initialized' })"
}
print ""

let choices = if not $is_init {
  [
    $"('init'   | fill -a left -w 8)  — add mise shims to bash profile & GUI env"
    $"('reshim' | fill -a left -w 8)  — rebuild shims \(mise reshim\)"
    $"('doctor' | fill -a left -w 8)  — inspect setup \(mise doctor\)"
    "quit"
  ]
} else {
  [
    $"('reshim' | fill -a left -w 8)  — rebuild shims \(mise reshim\)"
    $"('doctor' | fill -a left -w 8)  — inspect setup \(mise doctor\)"
    $"('remove' | fill -a left -w 8)  — remove mise shims from profile & GUI env"
    "quit"
  ]
}

let picked = ((try { ^gum choose --header "mise path — pick an action:" ...$choices } catch { "" }) | str trim)
if ($picked | is-empty) { exit 0 }

let action = ($picked | split row "—" | first | str trim)

match $action {
  "init" => { init-shims $shims $profile $env_file $use_systemd }
  "reshim" => { run-reshim }
  "doctor" => { step "Running mise doctor"; try { ^mise doctor } catch { } }
  "remove" => { remove-shims $profile $env_file $use_systemd }
  _ => {}
}