#!/usr/bin/env nu

if (which code | is-empty) {
    exit 0
}

let source_dir = (^chezmoi source-path | str trim)
let repo_root = (^git -C $source_dir rev-parse --show-toplevel | str trim)
let ext_file = ($repo_root | path join "configs" "windows" "vscode-extensions.txt")

let current = (
    ^code --list-extensions
    | lines
    | each { str trim | str lowercase }
    | where { $in != "" }
    | sort
    | uniq
)

if ($current | is-empty) {
    exit 0
}

let new_content = ($current | str join "\n") + "\n"
let old_content = if ($ext_file | path exists) { open --raw $ext_file } else { "" }

if $new_content != $old_content {
    mkdir ($ext_file | path dirname)
    $new_content | save --force --raw $ext_file
    print $"Updated configs/windows/vscode-extensions.txt \(($current | length) extensions\)."

    ^git -C $repo_root add -- "configs/windows/vscode-extensions.txt"
    let diff_res = (^git -C $repo_root diff --cached --quiet -- "configs/windows/vscode-extensions.txt" | complete)
    if $diff_res.exit_code != 0 {
        ^git -C $repo_root commit -m "Update VS Code extensions" -- "configs/windows/vscode-extensions.txt"
    }
}