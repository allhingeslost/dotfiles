#!/usr/bin/env nu
#MISE description="clean dev tool caches"
#MISE interactive=true
#MISE alias="clean"

def step [label: string] {
  print ""
  ^gum style --bold --foreground 212 $"→ ($label)"
}

def fmt-bytes [b: int]: nothing -> string {
  let fs = ($b | into filesize)
  if $b >= 1_000_000_000 {
    $fs | format filesize GiB
  } else if $b >= 1_000_000 {
    $fs | format filesize MiB
  } else if $b >= 1_000 {
    $fs | format filesize KiB
  } else {
    $fs | format filesize B
  }
}

def dust-bytes [paths: list<string>]: nothing -> int {
  let existing = ($paths | where { $in | path exists })
  if ($existing | is-empty) { return 0 }
  let res = (^dust -j -o b -d 0 ...$existing | complete)
  if $res.exit_code != 0 { return 0 }
  try {
    $res.stdout | from json | get size | str replace -a 'B' '' | str trim | into int
  } catch {
    0
  }
}

def cargo-paths []: nothing -> list<string> {
  let cargo_dir = if ($env.CARGO_HOME? | is-empty) {
    $nu.home-dir | path join ".cargo"
  } else {
    $env.CARGO_HOME
  }
  [
    [$cargo_dir registry cache]
    [$cargo_dir registry src]
    [$cargo_dir git db]
    [$cargo_dir git checkouts]
  ] | each { path join }
}

def elixir-paths []: nothing -> list<string> {
  let cache_root = match $nu.os-info.name {
    'windows' => $env.LOCALAPPDATA
    'macos'   => ($nu.home-dir | path join "Library" "Caches")
    _         => (if ($env.XDG_CACHE_HOME? | is-empty) { $nu.home-dir | path join ".cache" } else { $env.XDG_CACHE_HOME })
  }
  let hex_dir = if ($env.HEX_HOME? | is-empty) {
    $nu.home-dir | path join ".hex"
  } else {
    $env.HEX_HOME
  }
  let mix_dir = if ($env.MIX_INSTALL_DIR? | is-empty) {
    if $nu.os-info.name == 'windows' {
      $cache_root | path join "mix" "Cache" "installs"
    } else {
      $cache_root | path join "mix" "installs"
    }
  } else {
    $env.MIX_INSTALL_DIR
  }
  let rebar_dir = if ($env.REBAR_CACHE_DIR? | is-empty) {
    if $nu.os-info.name == 'windows' {
      $cache_root | path join "rebar3" "Cache"
    } else {
      $cache_root | path join "rebar3"
    }
  } else {
    $env.REBAR_CACHE_DIR
  }
  [
    ($hex_dir | path join "packages")
    ($hex_dir | path join "cache.ets")
    $mix_dir
    $rebar_dir
  ]
}

def scoop-cache-dirs []: nothing -> list<string> {
  let base = if ($env.SCOOP? | is-empty) {
    $nu.home-dir | path join "scoop"
  } else {
    $env.SCOOP
  }
  [($base | path join "cache")]
}

def cmd-dirs [cmd: list<string>]: nothing -> list<string> {
  let res = (try { ^$cmd.0 ...($cmd | skip 1) | complete } catch { { exit_code: 1, stdout: "" } })
  if $res.exit_code != 0 { return [] }
  $res.stdout | lines | each { str trim } | where { not ($in | is-empty) }
}

# ─────────────────────────────────────────────────────────────────
# Add new cleaners here — each entry is one record:
#   name  : short id (no spaces)
#   desc  : brief label shown in the menu
#   os    : "all" | "linux" | "windows" | "macos"
#   bin   : CLI binary required on PATH, or null for path-only caches
#   paths : closure returning list<string> for dust sizing (or { [] })
#   run   : closure that performs the cleanup
# ─────────────────────────────────────────────────────────────────
def all-cleaners [] {
  [
    {
      name: "podman"
      desc: "podman system prune -af"
      os: "linux"
      bin: "podman"
      paths: { [] }
      run: { ^podman system prune -af }
    }
    {
      name: "scoop"
      desc: "scoop cache rm & cleanup"
      os: "windows"
      bin: "scoop"
      paths: { scoop-cache-dirs }
      run: {
        ^scoop cache rm '*'
        ^scoop cleanup '*'
      }
    }
    {
      name: "wslc"
      desc: "prune containers, images & networks"
      os: "windows"
      bin: "wslc"
      paths: { [] }
      run: {
        ^wslc container prune -f
        ^wslc image prune -f
        ^wslc network prune -f
      }
    }
    {
      name: "mise"
      desc: "prune old versions & clear cache"
      os: "all"
      bin: "mise"
      paths: { [] }
      run: {
        ^mise -y prune
        ^mise cache clear
      }
    }
    {
      name: "go"
      desc: "build, test, mod & fuzz caches"
      os: "all"
      bin: "go"
      paths: { cmd-dirs ["go" "env" "GOCACHE" "GOMODCACHE"] }
      run: { ^go clean -cache -testcache -modcache -fuzzcache }
    }
    {
      name: "aube"
      desc: "store & cache prune"
      os: "all"
      bin: "aube"
      paths: { [] }
      run: {
        ^aube store prune
        ^aube cache prune --age-days 0
      }
    }
    {
      name: "uv"
      desc: "uv cache clean"
      os: "all"
      bin: "uv"
      paths: { cmd-dirs ["uv" "cache" "dir"] }
      run: { ^uv cache clean }
    }
    {
      name: "dotnet"
      desc: "shutdown build-server & clear NuGet"
      os: "all"
      bin: "dotnet"
      paths: { [] }
      run: {
        ^dotnet build-server shutdown
        ^dotnet nuget locals all --clear
      }
    }
    {
      name: "npm"
      desc: "npm cache & _npx"
      os: "all"
      bin: "npm"
      paths: { cmd-dirs ["npm" "config" "get" "cache"] }
      run: {
        ^npm cache clean --force
        let npx_dir = (^npm config get cache | str trim | path join "_npx")
        if ($npx_dir | path exists) { rm -rf $npx_dir }
      }
    }
    {
      name: "pip"
      desc: "pip cache purge"
      os: "all"
      bin: "pip"
      paths: { cmd-dirs ["pip" "cache" "dir"] }
      run: { ^pip cache purge | complete | ignore }
    }
    {
      name: "cargo"
      desc: "registry & git caches"
      os: "all"
      bin: null
      paths: { cargo-paths }
      run: {
        cargo-paths | where { $in | path exists } | each { rm -rf $in } | ignore
      }
    }
    {
      name: "elixir"
      desc: "hex, mix & rebar3 caches"
      os: "all"
      bin: null
      paths: { elixir-paths }
      run: {
        elixir-paths | where { $in | path exists } | each { rm -rf $in } | ignore
      }
    }
  ]
}

^gum style --bold --border rounded --border-foreground 212 --padding "0 1" $"Dev Tools Cleaner"

let os = $nu.os-info.name
let available = (
  all-cleaners
  | where {|c| ($c.os == "all") or ($c.os == $os) }
  | where {|c|
      if $c.bin == null { true } else { not (which $c.bin | is-empty) }
    }
  | each {|c|
      let p = (do $c.paths)
      let measured = (not ($p | is-empty))
      let before = if $measured { dust-bytes $p } else { 0 }
      $c | insert paths_resolved $p | insert measured $measured | insert before $before
    }
  | where {|c|
      ($c.bin != null) or (not ($c.paths_resolved | where { $in | path exists } | is-empty))
    }
)

if ($available | is-empty) {
  ^gum log --level info "No cleaners available on this machine."
  exit 0
}

let all_line = $"('all' | fill -a left -w 8)  ('' | fill -a right -w 10)  — run all ($available | length) cleaners below"
let options = (
  $available | each {|c|
    let sz = if $c.measured { fmt-bytes $c.before } else { "—" }
    $"($c.name | fill -a left -w 8)  ($sz | fill -a right -w 10)  — ($c.desc)"
  }
)
let menu = ([$all_line] | append $options | append "quit")

let picked = (
  (try { ^gum choose --no-limit --header "Select cleaners  (Tab/x: toggle • Enter: run • Esc: quit)" ...$menu } catch { "" })
  | lines
  | where { not ($in | str trim | is-empty) }
)
if ($picked | is-empty) { exit 0 }

let chosen_names = ($picked | each { str trim | split row " " | first })
if ("quit" in $chosen_names) { exit 0 }

let selected = if ("all" in $chosen_names) {
  $available
} else {
  $available | where {|c| $c.name in $chosen_names }
}

print ""
^gum style --border rounded --border-foreground 214 --padding "0 1" ($selected | get name | str join ", ")
let ok = try {
  ^gum confirm --affirmative "Yes, clean" --negative "Cancel" $"Run ($selected | length) cleaner\(s\)?"
  true
} catch {
  false
}
if not $ok {
  ^gum log --level warn "Cancelled."
  exit 0
}

mut total_reclaimed = 0
mut ran_measured = false

for c in $selected {
  step $"Cleaning ($c.name)"
  try {
    do $c.run
    if $c.measured {
      $ran_measured = true
      let after = (dust-bytes $c.paths_resolved)
      let freed = ($c.before - $after)
      if $freed > 0 {
        $total_reclaimed = $total_reclaimed + $freed
        ^gum log --level info $"($c.name): reclaimed (fmt-bytes $freed)"
      } else {
        ^gum log --level info $"($c.name): done"
      }
    } else {
      ^gum log --level info $"($c.name): done"
    }
  } catch {|e|
    ^gum log --level error $"($c.name) failed: ($e.msg? | default 'unknown error')"
  }
}

if $ran_measured {
  print ""
  ^gum style --bold --border rounded --border-foreground 212 --padding "0 1" $"Total reclaimed \(dust-measured\): (fmt-bytes $total_reclaimed)"
}