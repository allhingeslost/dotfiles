$env.config.show_banner = false
$env.config.shell_integration.osc2 = false

let autoload = ($nu.data-dir | path join "vendor/autoload")
mkdir $autoload

if not (which mise | is-empty) {
  ^mise activate nu | save -f ($autoload | path join "mise.nu")
}

if not (which zoxide | is-empty) {
  ^zoxide init nushell | save -f ($autoload | path join "zoxide.nu")
}

if not (which atuin | is-empty) {
  ^atuin init nu | save -f ($autoload | path join "atuin.nu")
}

if not (which starship | is-empty) {
  ^starship init nu | save -f ($autoload | path join "starship.nu")
}

if $nu.os-info.name == "linux" {
  let xdg_rt = ($env.XDG_RUNTIME_DIR? | default $"/run/user/(^id -u | str trim)")
  let podman_sock = ($xdg_rt | path join "podman" "podman.sock")
  if ($podman_sock | path exists) {
    $env.DOCKER_HOST = $"unix://($podman_sock)"
  }
}

def --wrapped ssh [...args] {
  if ($nu.os-info.name == "linux") and (not (which ssh.exe | is-empty)) {
    ^ssh.exe ...$args
  } else {
    ^ssh ...$args
  }
}

def --wrapped ssh-add [...args] {
  if ($nu.os-info.name == "linux") and (not (which ssh-add.exe | is-empty)) {
    ^ssh-add.exe ...$args
  } else {
    ^ssh-add ...$args
  }
}