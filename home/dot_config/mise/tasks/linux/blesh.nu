#!/usr/bin/env -S nu -n
#MISE description="install or update ble.sh"
#MISE interactive=true
#MISE alias="blesh"

const BLESH_REPO = "https://github.com/akinomyoga/ble.sh.git"

def step [label: string] {
  print ""
  ^gum style --bold --foreground 212 $"→ ($label)"
}

def blesh-paths [] {
  {
    src: ($nu.home-dir | path join ".local" "src" "ble.sh")
    prefix: ($nu.home-dir | path join ".local")
    bin: ($nu.home-dir | path join ".local" "share" "blesh" "ble.sh")
  }
}

def blesh-install [] {
  let p = (blesh-paths)

  if not ($p.src | path join ".git" | path exists) {
    step "Cloning ble.sh"
    if ($p.src | path exists) {
      rm -rf $p.src
    }
    ^git clone --recursive --depth 1 --shallow-submodules $BLESH_REPO $p.src
  } else {
    ^gum log --level info $"Source repo already exists at ($p.src)"
  }

  step $"Installing ble.sh to ($p.prefix)"
  ^make -C $p.src install $"PREFIX=($p.prefix)"
  ^gum log --level info "ble.sh installed."
}

def blesh-update [] {
  let p = (blesh-paths)

  if not ($p.bin | path exists) {
    ^gum log --level warn "ble.sh is not installed yet."
    return
  }

  step "Updating ble.sh"
  ^bash $p.bin --update
  ^gum log --level info "ble.sh updated."
}

let p = (blesh-paths)
let installed = ($p.bin | path exists)

^gum style --bold --border rounded --border-foreground 212 --padding "0 1" "ble.sh"
print $"  installed : (if $installed { $p.bin } else { '(not installed)' })"
print $"  source    : ($BLESH_REPO)"
print ""

let choices = if $installed {
  [
    $"('update'    | fill -a left -w 9)  — update installed ble.sh via --update"
    $"('reinstall' | fill -a left -w 9)  — clone & reinstall ble.sh to ~/.local"
    "quit"
  ]
} else {
  [
    $"('install' | fill -a left -w 7)  — clone & install ble.sh to ~/.local"
    "quit"
  ]
}

let picked = ((try { ^gum choose --header "ble.sh — pick an action:" ...$choices } catch { "" }) | str trim)
let action = if ($picked | is-empty) { "" } else { $picked | split row " " | first }

match $action {
  "install" | "reinstall" => { blesh-install }
  "update" => { blesh-update }
  _ => {}
}