#!/usr/bin/env nu

let mise_dir = if not ($env.MISE_CONFIG_DIR? | is-empty) {
    $env.MISE_CONFIG_DIR
} else if not ($env.XDG_CONFIG_HOME? | is-empty) {
    $env.XDG_CONFIG_HOME | path join "mise"
} else {
    $nu.home-dir | path join ".config" "mise"
}

let files = (glob $"($mise_dir)/scripts/{linux,shared}/**/*.nu")
if not ($files | is-empty) {
    ^chmod +x ...$files
}