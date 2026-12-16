# Bash Setup

## Install Ble.Sh

### 1. Download

From [akinomyoga/ble.sh](https://github.com/akinomyoga/ble.sh), choose **one** method:

**Option A — Nightly tarball (recommended):**

```bash
curl -L https://github.com/akinomyoga/ble.sh/releases/download/nightly/ble-nightly.tar.xz | tar xJf -
```

**Option B — Clone source with `git`:**

```bash
git clone --recursive --depth 1 --shallow-submodules https://github.com/akinomyoga/ble.sh.git
```

### 2. Install ble.sh

Install to `~/.local/share/blesh` and remove the temporary folder:

```bash
# Option A (nightly tarball)
bash ble-nightly/ble.sh --install ~/.local/share
rm -rf ble-nightly

# Option B (git source — use gmake on BSD)
make -C ble.sh install PREFIX=~/.local
rm -rf ble.sh
```

### 3. Configure `~/.bashrc`

Add these lines to `~/.bashrc` (keeps `stdin`/`stdout`/`stderr` attached to the TTY and avoids conflicts with other `~/.bashrc` settings):

```bash
# Add near the TOP of ~/.bashrc
[[ $- == *i* ]] && source -- ~/.local/share/blesh/ble.sh --attach=none

# ... your existing ~/.bashrc settings ...

# Add at the END of ~/.bashrc
[[ ! ${BLE_VERSION-} ]] || ble-attach
```

### 4. Verify

Open a **new** Bash terminal and run:

```bash
echo "$BLE_VERSION"
ble/widget/display-shell-version
```

### 5. Update

Run the built-in updater:

```bash
ble-update
```