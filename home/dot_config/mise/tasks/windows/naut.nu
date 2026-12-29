#!/usr/bin/env nu
#MISE description="install or update naut"
#MISE interactive=true
#MISE alias="naut"

const PAGE_URL = 'https://antovsky.itch.io/naut'

def step [label: string] {
  print ""
  ^gum style --bold --foreground 212 $"→ ($label)"
}

def naut-paths [] {
  let install_dir = ($env.LOCALAPPDATA | path join "Naut")
  {
    install_dir: $install_dir
    target_exe: ($install_dir | path join "Naut.exe")
    shortcut_path: ($env.APPDATA | path join "Microsoft" "Windows" "Start Menu" "Programs" "Naut.lnk")
    tmp_exe: ($env.TEMP | path join "Naut.exe")
  }
}

def get-csrf [html: string] {
  let m1 = ($html | parse -r r#'<meta[^>]+name=["']csrf_token["'][^>]+value=["'](?<tok>[^"']+)["']'#)
  let m2 = ($html | parse -r r#'<meta[^>]+value=["'](?<tok>[^"']+)["'][^>]+name=["']csrf_token["']'#)
  let tok = ([$m1 $m2] | flatten | get -o 0.tok)
  if $tok == null {
    error make { msg: $"Could not find csrf_token. Download manually from ($PAGE_URL)" }
  }
  $tok
}

def merge-cookies [current: record, headers: table] {
  $headers
  | where { ($in.name | str lowercase) == 'set-cookie' }
  | reduce --fold $current {|h, acc|
      let kv = ($h.value | split row ';' | first | str trim)
      let idx = ($kv | str index-of '=')
      if $idx > 0 {
        $acc | upsert ($kv | str substring ..<$idx | str trim) ($kv | str substring ($idx + 1)..)
      } else {
        $acc
      }
    }
}

def cookie-hdr [cookies: record] {
  $cookies | transpose k v | each { $"($in.k)=($in.v)" } | str join '; '
}

def naut-sync [mode: string] {
  let p = (naut-paths)

  if not (ps | where name =~ '(?i)^naut(\.exe)?$' | is-empty) {
    ^gum log --level error "Naut is currently running. Close it first so Naut.exe can be replaced."
    exit 1
  }

  try {
    step "1/4 Fetching game page"
    let game_resp = (http get -f $PAGE_URL)
    mut cookies   = (merge-cookies {} $game_resp.headers.response)
    let csrf1     = (get-csrf $game_resp.body)

    step "2/4 Requesting download page"
    let dl_url_resp = (
      http post -f -t application/x-www-form-urlencoded
        --headers { Cookie: (cookie-hdr $cookies) }
        $"($PAGE_URL)/download_url"
        { csrf_token: $csrf1 }
    )
    $cookies = (merge-cookies $cookies $dl_url_resp.headers.response)
    let dl_page_url = ($dl_url_resp.body.url? | default '')
    if ($dl_page_url | is-empty) {
      error make { msg: $"No download page URL returned. Download manually from ($PAGE_URL)" }
    }

    step "3/4 Finding Naut.exe upload"
    let dl_resp = (http get -f --headers { Cookie: (cookie-hdr $cookies) } $dl_page_url)
    $cookies    = (merge-cookies $cookies $dl_resp.headers.response)
    let csrf2   = (get-csrf $dl_resp.body)

    let exe = (
      $dl_resp.body
      | split row -r '(?=<div[^>]*class="[^"]*\bupload\b)'
      | each {|chunk|
          let id = ($chunk | parse -r 'data-upload_id="(?<id>\d+)"' | get -o 0.id)
          if $id == null { null } else {
            let name = (
              $chunk | parse -r 'class="name"[^>]*title="(?<n>[^"]+)"' | get -o 0.n
              | default ($chunk | parse -r '>(?<n>[^<>]*\.exe)<' | get -o 0.n | default '' | str trim)
            )
            { id: $id, name: $name }
          }
        }
      | compact
      | where name =~ '(?i)\.exe$'
      | get -o 0
    )
    if $exe == null {
      error make { msg: $"Could not find a .exe upload. Download manually from ($PAGE_URL)" }
    }

    step $"4/4 Downloading ($exe.name) \(id=($exe.id)\)"
    let file_resp = (
      http post -f -t application/x-www-form-urlencoded
        --headers { Cookie: (cookie-hdr $cookies), Referer: $dl_page_url }
        $"($PAGE_URL)/file/($exe.id)?source=game_download"
        { csrf_token: $csrf2 }
    )
    let cdn_url = ($file_resp.body.url? | default '')
    if ($cdn_url | is-empty) {
      error make { msg: $"No CDN URL returned. Download manually from ($PAGE_URL)" }
    }

    http get --raw $cdn_url | save -f $p.tmp_exe

    # Verify PE header (MZ) before replacing an existing install
    if not (open --raw $p.tmp_exe | bytes starts-with 0x[4D 5A]) {
      error make { msg: $"Downloaded file is not a valid Windows executable. Download manually from ($PAGE_URL)" }
    }

    let verb = if $mode == "update" {
      "Updated"
    } else if ($p.target_exe | path exists) {
      "Reinstalled"
    } else {
      "Installed"
    }

    mkdir $p.install_dir
    mv -f $p.tmp_exe $p.target_exe

    mkdir ($p.shortcut_path | path dirname)
    let ps_shortcut = (
      '
$wsh = New-Object -ComObject WScript.Shell
$s = $wsh.CreateShortcut("__SHORTCUT__")
$s.TargetPath = "__TARGET__"
$s.WorkingDirectory = "__DIR__"
$s.IconLocation = "__TARGET__,0"
$s.Description = "Naut Calculator"
$s.Save()
'
      | str replace --all '__SHORTCUT__' $p.shortcut_path
      | str replace --all '__TARGET__' $p.target_exe
      | str replace --all '__DIR__' $p.install_dir
    )
    ^powershell -NoProfile -Command $ps_shortcut

    let size = (ls $p.target_exe | get 0.size | format filesize MiB)
    print ""
    ^gum log --level info $"($verb) Naut \(($size)\) at ($p.target_exe)"
    ^gum log --level info $"Shortcut ready at ($p.shortcut_path)"
  } finally {
    if ($p.tmp_exe | path exists) { rm $p.tmp_exe }
  }
}

let p = (naut-paths)
let installed = ($p.target_exe | path exists)
let state = if $installed {
  let size = (ls $p.target_exe | get 0.size | format filesize MiB)
  $"($p.target_exe) \(($size)\)"
} else {
  "(not installed)"
}

^gum style --bold --border rounded --border-foreground 212 --padding "0 1" "Naut"
print $"  state  : ($state)"
print $"  source : ($PAGE_URL)"
print ""

let choices = if $installed {
  [
    $"('update'    | fill -a left -w 9)  — download latest Naut.exe"
    $"('reinstall' | fill -a left -w 9)  — reinstall Naut.exe & shortcut"
    "quit"
  ]
} else {
  [
    $"('install' | fill -a left -w 7)  — download Naut.exe & create shortcut"
    "quit"
  ]
}

let picked = ((try { ^gum choose --header "Naut — pick an action:" ...$choices } catch { "" }) | str trim)
if ($picked | is-empty) { exit 0 }

let action = ($picked | split row " " | first)

match $action {
  "install" | "reinstall" | "update" => { naut-sync $action }
  _ => {}
}