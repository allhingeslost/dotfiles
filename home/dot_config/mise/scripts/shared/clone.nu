#!/usr/bin/env nu
#MISE description="clone a repo (jj/git) with optional push mirrors"
#MISE interactive=true
#MISE dir="{{ cwd }}"
#MISE alias="clone"

const BUILTIN_HOSTS = ['github' 'codeberg' 'tangled' 'gitlab']

def get-git-ssh-url [host_name: string, slug: string] {
  let clean = ($slug | str trim | str trim --char '/')
  let base = ($clean | str replace -r '\.git$' '')
  match $host_name {
    'github'   => $"git@github.com:($base).git"
    'codeberg' => $"git@codeberg.org:($base).git"
    'gitlab'   => $"git@gitlab.com:($base).git"
    'tangled'  => {
      if ($clean | str starts-with 'did:') {
        $"git@tangled.org:($clean)"
      } else {
        $"git@tangled.org:($base)"
      }
    }
  }
}

def guess-repo-dir [url: string]: nothing -> string {
  $url
  | str trim
  | str trim --char '/'
  | str replace -r '\.git$' ''
  | split row -r '[:/]'
  | last
}

def guess-slug [url: string]: nothing -> string {
  let clean = ($url | str trim | str trim --char '/' | str replace -r '\.git$' '')
  let scp = ($clean | parse -r '^[^@]+@[^:]+:(?<slug>.+)$' | get -o 0.slug)
  if $scp != null {
    return ($scp | str trim --char '/')
  }
  let http = ($clean | parse -r '^[a-zA-Z]+://[^/]+/(?<slug>.+)$' | get -o 0.slug)
  if $http != null {
    return ($http | str trim --char '/')
  }
  ""
}

def guess-remote-name [url: string]: nothing -> string {
  let clean = ($url | str trim)
  let host = (
    ($clean | parse -r '^[^@]+@(?<h>[^:/]+):' | get -o 0.h)
    | default ($clean | parse -r '^[a-zA-Z]+://(?:[^@]+@)?(?<h>[^:/]+)' | get -o 0.h)
    | default "mirror"
  )
  $host | split row '.' | first | str replace -a -r '[^a-zA-Z0-9_-]' '-'
}

def confirm [
  prompt: string
  --affirmative: string = "Yes"
  --negative: string = "No"
  --default-false
]: nothing -> bool {
  try {
    if $default_false {
      ^gum confirm --default=false --affirmative $affirmative --negative $negative $prompt
    } else {
      ^gum confirm --affirmative $affirmative --negative $negative $prompt
    }
    true
  } catch {
    false
  }
}

def prompt-input [
  header: string
  --value: string = ""
  --placeholder: string = ""
]: nothing -> any {
  try {
    if ($value | is-empty) {
      ^gum input --header $header --placeholder $placeholder
    } else {
      ^gum input --header $header --value $value --placeholder $placeholder
    }
  } catch {
    null
  }
}

^gum style --bold --border rounded --border-foreground 212 --padding "0 1" "Clone + Push Mirrors"

# 1. Pick VCS
let vcs = ((try { ^gum choose --header "Select VCS:" "jj" "git" "quit" } catch { "" }) | str trim)
if ($vcs | is-empty) or ($vcs == "quit") {
  ^gum log --level warn "Cancelled."
  exit 0
}

# 2. Pick primary forge
let host_choices = [...$BUILTIN_HOSTS 'custom' 'quit']
let primary = ((try { ^gum choose --header "Select primary host to clone from:" ...$host_choices } catch { "" }) | str trim)
if ($primary | is-empty) or ($primary == "quit") {
  ^gum log --level warn "Cancelled."
  exit 0
}

# 3. Get primary URL, default mirror slug & local folder name
mut primary_url = ""
mut default_slug = ""
mut repo_dir = ""

if $primary == 'custom' {
  let raw_url = (prompt-input "Custom forge Git URL (SSH or HTTPS)" --placeholder "e.g. git@forge.example.com:user/repo.git (Esc to cancel)")
  if $raw_url == null {
    ^gum log --level warn "Cancelled."
    exit 0
  }
  $primary_url = ($raw_url | str trim)
  if ($primary_url | is-empty) {
    ^gum log --level error "Repository URL cannot be empty."
    exit 1
  }

  $default_slug = (guess-slug $primary_url)
  let guessed_dir = (guess-repo-dir $primary_url)
  let dir_input = (prompt-input "Local folder name (Enter keeps default)" --value $guessed_dir --placeholder "e.g. my-repo")
  if $dir_input == null {
    ^gum log --level warn "Cancelled."
    exit 0
  }
  $repo_dir = ($dir_input | str trim)
  if ($repo_dir | is-empty) {
    ^gum log --level error "Folder name cannot be empty."
    exit 1
  }
} else {
  let placeholder = if $primary == 'tangled' {
    'e.g. handle.tngl.sh/repo or did:plc:... (Esc to cancel)'
  } else {
    'e.g. username/reponame (Esc to cancel)'
  }

  let raw_slug = (prompt-input $"Repository on ($primary)" --placeholder $placeholder)
  if $raw_slug == null {
    ^gum log --level warn "Cancelled."
    exit 0
  }

  let primary_slug = ($raw_slug | str trim | str trim --char '/')
  if ($primary_slug | is-empty) {
    ^gum log --level error "Repository cannot be empty."
    exit 1
  }
  if (not ($primary_slug | str contains '/')) and (not ($primary == 'tangled' and ($primary_slug | str starts-with 'did:'))) {
    ^gum log --level error "Expected 'username/reponame' format."
    exit 1
  }

  $primary_url = (get-git-ssh-url $primary $primary_slug)
  $default_slug = if ($primary_slug | str starts-with 'did:') { '' } else { $primary_slug | str replace -r '\.git$' '' }

  # Windows can't use ':' from did:plc:... as a folder name
  if ($primary_slug | str starts-with 'did:') {
    let dir_input = (prompt-input "Local folder name (DID contains ':', invalid on Windows)" --placeholder "e.g. my-repo")
    if ($dir_input == null) or ($dir_input | str trim | is-empty) {
      ^gum log --level warn "Cancelled."
      exit 0
    }
    $repo_dir = ($dir_input | str trim)
  } else {
    $repo_dir = ($primary_slug | str replace -r '\.git$' '' | split row '/' | last)
  }
}

if ($repo_dir | path exists) {
  ^gum log --level error $"Folder '($repo_dir)' already exists in (pwd)."
  exit 1
}

# 4. Primary remote name (Enter keeps 'origin')
let raw_remote = (prompt-input "Primary remote name (Enter keeps 'origin')" --value "origin" --placeholder "origin")
if $raw_remote == null {
  ^gum log --level warn "Cancelled."
  exit 0
}
let pr_trim = ($raw_remote | str trim)
let primary_remote = if ($pr_trim | is-empty) { "origin" } else { $pr_trim }

# 5. Optional outgoing push mirrors
mut mirrors = []
let add_mirrors = (confirm "Add outgoing push mirrors?" --affirmative "Yes" --negative "No, clone only" --default-false)

if $add_mirrors {
  let mirror_choices = ([...($BUILTIN_HOSTS | where { $in != $primary }) 'custom' 'quit'])
  let picked = try {
    ^gum choose --no-limit --header "Select push mirrors  (Tab/x: toggle • Enter: continue • Esc: cancel)" ...$mirror_choices
    | lines
    | each { str trim }
    | where { not ($in | is-empty) }
  } catch {
    null
  }
  if ($picked == null) or ('quit' in $picked) {
    ^gum log --level warn "Cancelled."
    exit 0
  }

  let builtin_mirrors = ($picked | where { $in != 'custom' })
  let wants_custom = ('custom' in $picked)

  # Fast default: reuse primary username/repo across all selected built-in mirrors
  let reuse_slug = if (not ($builtin_mirrors | is-empty)) and (not ($default_slug | is-empty)) {
    confirm $"Use '($default_slug)' for all selected built-in mirrors?" --affirmative "Yes, use same" --negative "Customize each"
  } else {
    false
  }

  for m in $builtin_mirrors {
    mut m_slug = $default_slug
    if not $reuse_slug {
      let m_placeholder = if $m == 'tangled' { 'handle.tngl.sh/repo or did:plc:...' } else { 'username/reponame' }
      let m_raw = (prompt-input $"Mirror repo on ($m) \(Enter keeps default, Esc skips\)" --value $default_slug --placeholder $m_placeholder)
      if $m_raw == null {
        ^gum log --level warn $"Skipped mirror: ($m)"
        continue
      }
      $m_slug = ($m_raw | str trim | str trim --char '/')
      if ($m_slug | is-empty) {
        ^gum log --level warn $"Empty slug — skipped mirror: ($m)"
        continue
      }
    }

    mut m_remote = $m
    if ($vcs == 'jj') and (not $reuse_slug) {
      let r_raw = (prompt-input $"Remote name for ($m) \(Enter keeps '($m)'\)" --value $m --placeholder $m)
      if $r_raw == null {
        ^gum log --level warn $"Skipped mirror: ($m)"
        continue
      }
      let r_trim = ($r_raw | str trim)
      if not ($r_trim | is-empty) { $m_remote = $r_trim }
    }

    let existing_names = [$primary_remote ...($mirrors | each { $in.remote })]
    if ($vcs == 'jj') and ($m_remote in $existing_names) {
      ^gum log --level warn $"Remote '($m_remote)' already used — skipped mirror: ($m)"
      continue
    }

    $mirrors = ($mirrors | append { remote: $m_remote, url: (get-git-ssh-url $m $m_slug) })
  }

  # Custom mirror URL loop
  mut add_custom = $wants_custom
  while $add_custom {
    let c_raw = (prompt-input "Custom mirror Git URL (Esc skips)" --placeholder "e.g. git@forge.example.com:user/repo.git")
    if $c_raw == null {
      ^gum log --level warn "Skipped custom mirror."
      break
    }
    let c_url = ($c_raw | str trim)
    if ($c_url | is-empty) {
      ^gum log --level warn "Empty URL — skipped custom mirror."
      break
    }

    let default_name = (guess-remote-name $c_url)
    mut c_remote = $default_name
    if $vcs == 'jj' {
      let rn_raw = (prompt-input $"Remote name for custom mirror \(Enter keeps '($default_name)'\)" --value $default_name --placeholder "e.g. forgejo")
      if $rn_raw == null {
        ^gum log --level warn "Skipped custom mirror."
        break
      }
      let rn_trim = ($rn_raw | str trim)
      if not ($rn_trim | is-empty) { $c_remote = $rn_trim }

      let existing_names = [$primary_remote ...($mirrors | each { $in.remote })]
      if $c_remote in $existing_names {
        ^gum log --level warn $"Remote '($c_remote)' already used — skipped custom mirror."
        $add_custom = (confirm "Add another custom mirror?" --default-false)
        continue
      }
    }

    $mirrors = ($mirrors | append { remote: $c_remote, url: $c_url })
    $add_custom = (confirm "Add another custom mirror?" --default-false)
  }
}

# 6. Summary & confirm
let push_names = [$primary_remote ...($mirrors | each { $in.remote })]
let summary = if $vcs == 'jj' {
  [
    $"VCS     : jj"
    $"Folder  : ((pwd) | path join $repo_dir)"
    $"($primary_remote) : ($primary_url)"
    ...($mirrors | each { $"($in.remote) : ($in.url)" })
    ...(if ($mirrors | is-empty) { [] } else { [$"push    : [($push_names | str join ', ')]"] })
  ]
} else {
  [
    $"VCS     : git"
    $"Folder  : ((pwd) | path join $repo_dir)"
    $"Fetch   : \(($primary_remote)\) ($primary_url)"
    $"Push    : ($primary_url)"
    ...($mirrors | each { $"Push    : ($in.url)" })
  ]
}

print ""
^gum style --border rounded --border-foreground 214 --padding "0 1" ...$summary
print ""

if not (confirm "Proceed?" --affirmative "Clone now" --negative "Cancel") {
  ^gum log --level warn "Cancelled."
  exit 0
}

# 7. Clone & configure remotes
if $vcs == 'jj' {
  ^jj git clone --remote $primary_remote $primary_url $repo_dir
  cd $repo_dir
  if not ($mirrors | is-empty) {
    for m in $mirrors {
      ^jj git remote add $m.remote $m.url
    }
    let push_array = $"[($push_names | each { $"'($in)'" } | str join ', ')]"
    ^jj config set --repo git.push $push_array
  }

  print ""
  ^gum log --level info $"Cloned into '($repo_dir)'. Configured remotes:"
  ^jj git remote list
  if not ($mirrors | is-empty) {
    ^gum log --level info $"git.push = (^jj config get --repo git.push | str trim)"
    ^gum log --level info "Create empty mirror repo(s) before pushing (first push: 'jj git push --bookmark main' or '--all')."
  }
} else {
  ^git clone --origin $primary_remote $primary_url $repo_dir
  if not ($mirrors | is-empty) {
    ^git -C $repo_dir remote set-url --add --push $primary_remote $primary_url
    for m in $mirrors {
      ^git -C $repo_dir remote set-url --add --push $primary_remote $m.url
    }
  }

  print ""
  ^gum log --level info $"Cloned into '($repo_dir)'. Configured remotes:"
  ^git -C $repo_dir remote -v
  if not ($mirrors | is-empty) {
    ^gum log --level info "Create the empty mirror repo(s) before running 'git push'."
  }
}