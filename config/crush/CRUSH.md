# Tooling Rules

## 1. Built-in Tools First (Strict)
Never use `bash` for anything a built-in tool can do:
- **Never read files** with `cat`, `head`, `tail`, `less`, `nl`, `bat`, or `Get-Content` (`gc`) — use `view`.
- **Never list directories** with `ls`, `tree`, `dir`, or `Get-ChildItem` (`gci`) — use `ls`.
- **Never edit files** with `sed`, `awk`, `perl`, `python -c`, `ruby -e`, `tee`, `ed`, or PowerShell `-replace` / `Set-Content` — use `edit` or `multiedit`.
- **Never create or overwrite files** with `touch`, `echo >`, `printf >`, `cat <<EOF`, `Set-Content`, `Out-File`, or `New-Item` — use `write`.
- **Never search for files** with `find`, `ls -R`, `where`, or `Get-ChildItem -Recurse` — use `glob`.
- **Never search inside files** with `grep`, `egrep`, `fgrep`, `findstr`, or `Select-String` (`sls`) — use `grep`.
- **Never fetch web pages** with `curl`, `wget`, `Invoke-WebRequest` (`iwr`), or `Invoke-RestMethod` (`irm`) — use `fetch`.

Only call `bash` when no built-in tool can do the job (AST queries/codemods, builds, tests, JSON pipelines, archives, VCS, daemons, API calls, deterministic counts/stats).
When working in another directory, pass the tool's path/directory flag (e.g., `path` on `ls`/`grep`/`glob`, or `mise -C dir`, `jj -R dir`, `cargo --manifest-path ...`) instead of chaining `cd ... && ...` (and avoid pipelines/redirections when a single command works).

---

## 2. Modern CLI Tools (Use in `bash` with Examples)

### Code Search, AST & Diffs
- **`ast-grep`** - Syntax-aware AST outline, search, and multi-file codemods (use `edit`/`multiedit` for single-file edits, `ast-grep` for structural queries & bulk AST refactors; always pass `-l <lang>` and narrow paths/`--globs` so it skips unrelated files):
  - Outline file/folder symbols: `ast-grep outline src/parser.ts`
  - Test a pattern fast before scanning the repo: `echo 'code' | ast-grep run -p '<pattern>' -l ts --stdin` (add `--debug-query=ast` if 0 matches)
  - Structural search: `ast-grep run -p 'console.log($$$ARGS)' -l ts --globs '!**/*.test.ts' src/`
  - Preview & apply single-pattern rewrite: `ast-grep run -p 'logger.warn($M)' -r 'logger.warning($M)' -l py src/` then add `-U` (`--update-all`)
  - Multi-rule / conditional bulk rewrite in one AST pass: `ast-grep scan -r rules.yml -U src/` (write `rules.yml` with `write`, or use `--inline-rules '...'` for ad-hoc rules)
  - Lint/scan with JSON output: `ast-grep scan --json`
- **`rg`** - Ripgrep for counts, file lists, or stats built-in `grep` cannot do — `rg --count-matches "TODO" src/`
- **`fd`** - Fast file finder for metadata filters (age, size, type) — `fd -e rs --changed-within 2d src/`
- **`difft`** - Structural AST diff between two files/directories (`difft old.rs new.rs`), or via VCS (`jj diff --tool difft` / `git -c diff.external=difft diff`)

### Files, Disk, Archives & Text Pipelines
- **`eza`** - Directory metadata or tree view when `ls` isn't enough — `eza --tree --level=2 --git-ignore`
- **`dust`** - Directory disk usage breakdown — `dust -d 2`
- **`ouch`** - Compress and decompress archives (replaces `tar`/`unzip`/`7z`) — `ouch decompress bundle.tar.zst` / `ouch compress dist/ out.zip`
- **`jaq`** - Fast `jq`-compatible JSON query/transform — `jaq -r '.items[] | "\(.id): \(.name)"' data.json`
- **`choose`** - Slice columns/fields (replaces `cut`/`awk`) — `procs node | choose 0 1 3` or `choose -f ':' 0 -1`
- **`sd`** - Clean regex replacement in **stdout pipes only** (never to edit files) — `procs node | sd '\s+' ' '`

### Processes, HTTP & Daemons
- **`procs`** - Process inspector (replaces `ps`/`tasklist`) — `procs node` or `procs --tree`
- **`xh`** - HTTP client for local APIs, POST/PUT/DELETE, auth headers — `xh POST http://localhost:3000/items name=test count:=3`
- **`hurl`** - Run `.hurl` HTTP test suites — `hurl --test tests/api.hurl`
- **`pitchfork`** - Start/inspect/stop background dev daemons so commands don't hang — `pitchfork run api --port 3000 -- uv run uvicorn app:app`, `pitchfork status`, `pitchfork logs api`, `pitchfork stop api`
- **`watchexec`** - File-watch runner (only run inside `pitchfork` or bounded; never leave blocking in `bash`) — `pitchfork run watch -- watchexec -e rs cargo test`
- **`cloudflared`** - Expose a local port via tunnel (only when explicitly requested) — `cloudflared tunnel --url http://localhost:3000`

### VCS, Tasks & Language Toolchains
- **`jj`** - Prefer over `git` when `.jj` exists; never run mutating `git` commands (`add`, `commit`, `checkout`, `reset`) — `jj status`, `jj log -n 10`, `jj diff`
- **`just`** - Run project recipes when a `justfile` exists — `just --list` / `just test`
- **`mise`** - Run tasks defined in `mise.toml` or `mise-tasks/` (inspect `mise.toml` / `mise-tasks/` with `view`/`glob`; always use `mise run ...`, never `mise r` or bare `mise <task>`; put `mise` flags *before* the task name, and quote wildcards so the shell doesn't expand them):
  - Run a task (with optional task args after it): `mise run build --release`, `mise run test -- --nocapture`
  - Wildcard task groups (`*` matches one `:`-separated group, `**` matches across nested `:` groups, `{a,b}` matches alternatives): `mise run 'clean:*'` (runs `clean:cache`, `clean:dist`, etc.), `mise run 'test:**'`, `mise run 'clean:{cache,dist}'`
  - Monorepo wildcard paths (`//...`): `mise run '//...:test'`, `mise run '//apps/...:build'`
  - Multiple tasks (parallel by default; separate tasks and their own args with `:::`): `mise run lint ::: test --verbose ::: 'clean:*'`
  - Execution control & tags (flags before task): `mise run -n 'clean:*'` (dry-run), `mise run -j 1 lint ::: test` (sequential), `mise run -f build` (force rerun ignoring cached outputs), `mise run -c 'test:*'` (continue on error), `mise run --tag lint`
- **`uv`** - Python env, scripts, and packages (replaces `pip`/`venv`) — `uv run pytest`, `uv sync`, `uv add httpx`
- **`python`** - Run Python scripts/modules — `python -m unittest`
- **`aube` / `aubr` / `aubx`** - Fast Node.js package manager & binary runner (preserves existing lockfiles) — `aube install`, `aubr test`, `aube exec tsc -- --noEmit` (or `aubx` for one-off `dlx` tools)
- **`node`** - Run JS/TS scripts and built-in test runner — `node --test`
- **`cargo` / `rustc`** - Rust build, check, test, lint — `cargo test`, `cargo clippy`
- **`go`** - Go build & test — `go test ./...`
- **`zig`** - Zig build & test — `zig build test`
- **`odin`** - Odin build & test — `odin test .`
- **`dotnet`** - .NET build & test — `dotnet test`
- **`mix` / `elixir` / `erl`** - Elixir/Erlang headless tasks — `mix test`, `erl -noshell -eval ... -s init stop`