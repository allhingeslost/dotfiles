# Tooling Rules

## 1. Built-in Tools First (Strict)
Never use `shell` for anything a built-in tool can do. Pass `workdir` to `shell` instead of chaining `cd ... && ...`.

- `read` - Read files or list directories (never `cat`, `head`, `tail`, `less`, `nl`, `bat`, `ls`, `tree`, `dir`, `Get-Content`, `Get-ChildItem`)
- `edit` / `apply_patch` - Edit files (never `sed`, `awk`, `perl`, `python -c`, `ruby -e`, `tee`, `ed`, `-replace`, `Set-Content`)
- `write` / `apply_patch` - Create or overwrite files (never `touch`, `echo >`, `printf >`, `cat <<EOF`, `Set-Content`, `Out-File`, `New-Item`)
- `glob` - Find files (never `find`, `ls -R`, `where`, `Get-ChildItem -Recurse`)
- `grep` - Search file contents (never `grep`, `egrep`, `fgrep`, `findstr`, `Select-String`)
- `webfetch` / `websearch` - Fetch web pages (never `curl`, `wget`, `Invoke-WebRequest`, `Invoke-RestMethod`)

## 2. `shell` CLI Tools
Use `shell` only when no built-in tool can do the job.

### Code, Search & Diffs
- `ast-grep` - AST outlines, structural search, and multi-file codemods
- `rg` - Ripgrep for counts, stats, or file lists
- `fd` - Find files by metadata (age, size, type)
- `difft` - Structural AST diff

### Files, Disk & Text Pipes
- `eza` - Directory metadata or tree view
- `dust` - Disk usage breakdown
- `ouch` - Compress/decompress archives (`tar`/`unzip`/`7z` replacement)
- `jaq` - JSON queries and transforms (`jq`-compatible)
- `choose` - Slice stdout columns/fields (`cut`/`awk` replacement)
- `sd` - Regex replacement in stdout pipes only (never edit files)

### Processes, HTTP & Daemons
- `procs` - Inspect processes (`ps`/`tasklist` replacement)
- `xh` - HTTP client for local APIs
- `hurl` - Run `.hurl` HTTP test suites
- `pitchfork` - Start, inspect, and stop background dev daemons
- `watchexec` - File-watch runner (run inside `pitchfork` or bounded)
- `cloudflared` - Expose local port via tunnel (only when requested)

### VCS, Tasks & Toolchains
- `jj` - Preferred over `git` when `.jj` exists (never run mutating `git` commands)
- `just` - Run `justfile` recipes
- `mise` - Run tasks via `mise run ...`
- `uv` - Python environments and packages (`pip`/`venv` replacement)
- `python` - Run Python scripts and modules
- `aube` / `aubr` / `aubx` - Node.js package manager and binary runner
- `node` - Run JS/TS scripts and tests
- `cargo` / `rustc` - Rust build, check, test, lint
- `go` - Go build and test
- `zig` - Zig build and test
- `odin` - Odin build and test
- `dotnet` - .NET build and test
- `mix` / `elixir` / `erl` - Elixir/Erlang build, test, and headless tasks