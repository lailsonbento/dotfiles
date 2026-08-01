# Dotfiles

Minha configuracao pessoal baseada em `elithrar/dotfiles`, organizada com GNU Stow.

## Packages

- `opencode` -> `~/.config/opencode`
- `agents` -> `~/.agents/skills`
- `mise` -> `~/.config/mise/config.toml`
- `git` -> `~/.gitconfig`
- `bash` -> `~/.bashrc`
- `ssh` -> `~/.ssh/config`

## Install

Run:

```sh
./install.sh
```

Add signing key to commits:
```
# Allowed SSH signers for git commit verification
# Format: <email> <key-type> <public-key>
# After running install.sh, add your key with:
#   echo "lailsonalves95@gmail.com $(cat ~/.ssh/id_ed25519.pub)" >> ~/.ssh/allowed_signers
```
