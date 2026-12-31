$env.config.show_banner = false

let autoload = ($nu.data-dir | path join "vendor/autoload")
mkdir $autoload

if not (which mise | is-empty) {
  ^mise activate nu | save -f ($autoload | path join "mise.nu")
}

if not (which starship | is-empty) {
  ^starship init nu | save -f ($autoload | path join "starship.nu")
}

if not (which zoxide | is-empty) {
  ^zoxide init nushell | save -f ($autoload | path join "zoxide.nu")
}

if not (which atuin | is-empty) {
  ^atuin init nu | save -f ($autoload | path join "atuin.nu")
}