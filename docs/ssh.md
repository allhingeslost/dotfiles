# SSH Key Setup (Windows + WSL2 Ubuntu)

## Windows (PowerShell)

1. Generate the SSH key:
   ```powershell
   ssh-keygen -t ed25519 -C "your_email@example.com"
   ```

2. Enable and start the SSH agent *(run as Administrator)*:
   ```powershell
   Get-Service -Name ssh-agent | Set-Service -StartupType Automatic
   Start-Service ssh-agent
   ```

3. Add your key to the agent:
   ```powershell
   C:\Windows\System32\OpenSSH\ssh-add.exe $env:USERPROFILE\.ssh\id_ed25519
   ```

4. Copy your public key and add it to GitHub (**Settings → SSH and GPG keys → New SSH key**):
   ```powershell
   Get-Content $env:USERPROFILE\.ssh\id_ed25519.pub | clip
   ```

5. Test the connection *(type `yes` once)*:
   ```powershell
   C:\Windows\System32\OpenSSH\ssh.exe -T git@github.com
   ```

6. Configure Git to use Windows OpenSSH:
   ```powershell
   git config --global core.sshCommand "C:/Windows/System32/OpenSSH/ssh.exe"
   ```

## WSL2 Ubuntu

1. Test access to the Windows key:
   ```bash
   ssh.exe -T git@github.com
   ```

2. Configure Git to use `ssh.exe`:
   ```bash
   git config --global core.sshCommand "ssh.exe"
   ```

3. Alias `ssh` and `ssh-add`:
   ```bash
   echo "alias ssh='ssh.exe'" >> ~/.bashrc
   echo "alias ssh-add='ssh-add.exe'" >> ~/.bashrc
   source ~/.bashrc
   ```

4. Verify:
   ```bash
   ssh -T git@github.com
   ```

## Fresh WSL2 (before `~/.gitconfig` exists)

Git ignores Bash aliases, so pass `GIT_SSH_COMMAND` once for the initial clone before your `.gitconfig` is applied:

```bash
GIT_SSH_COMMAND="ssh.exe" chezmoi init git@github.com:<username>/<repo>.git
```