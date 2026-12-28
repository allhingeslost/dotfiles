#!/usr/bin/env nu

const hooks_dir = path self .

let scripts = [
    ($hooks_dir | path join "export-vscode-extension.nu")
    ($hooks_dir | path join "export-visualstudio-settings.nu")
]

for script in $scripts {
    if ($script | path exists) {
        run-external $nu.current-exe "--no-config-file" $script
    } else {
        print -e $"WARNING: Hook script not found: ($script)"
    }
}