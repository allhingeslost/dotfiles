#!/usr/bin/env nu

let local_app_data = ($env.LOCALAPPDATA? | default "")
if ($local_app_data | is-empty) {
    exit 0
}

let vs_root = ($local_app_data | path join "Microsoft" "VisualStudio")
if not ($vs_root | path exists) {
    exit 0
}

let candidates = (
    ls $vs_root
    | where type == "dir"
    | where { ($in.name | path basename) =~ '^(?i)\d+\.0_[0-9a-f]{8}$' }
    | each { $in.name | path join "settings.json" }
    | where { $in | path exists }
    | each { |p| { path: $p, modified: (ls $p | first | get modified) } }
    | sort-by modified --reverse
)

if ($candidates | is-empty) {
    exit 0
}

let vs_settings = ($candidates | first | get path)

let raw = (open --raw $vs_settings | str trim --left --char "\u{feff}")
if ($raw | str trim | is-empty) {
    exit 0
}

let json = ($raw | from json)
if $json == null {
    exit 0
}

let cleaned = ($json | reject --optional "environment.security.trust.locations")
let new_content = ($cleaned | to json --indent 2 | str trim --right) + "\n"

let source_dir = (^chezmoi source-path | str trim)
let repo_root = (^git -C $source_dir rev-parse --show-toplevel | str trim)
let dest_file = ($repo_root | path join "configs" "windows" "visualstudio-settings.json")
let old_content = if ($dest_file | path exists) { open --raw $dest_file } else { "" }

if $new_content != $old_content {
    mkdir ($dest_file | path dirname)
    $new_content | save --force --raw $dest_file
    print "Updated configs/windows/visualstudio-settings.json."

    ^git -C $repo_root add -- "configs/windows/visualstudio-settings.json"
    let diff_res = (^git -C $repo_root diff --cached --quiet -- "configs/windows/visualstudio-settings.json" | complete)
    if $diff_res.exit_code != 0 {
        ^git -C $repo_root commit -m "Update Visual Studio settings" -- "configs/windows/visualstudio-settings.json"
    }
}