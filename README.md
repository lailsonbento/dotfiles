# Dotfiles

Minha configuracao pessoal baseada em `elithrar/dotfiles`, organizada com GNU Stow.

## Packages

- `opencode` -> `~/.config/opencode`
- `agents` -> `~/.agents/skills`
- `mise` -> `~/.config/mise/config.toml`
- `git` -> `~/.gitconfig` and `~/.ssh/allowed_signers`

## Install

Run:

```sh
./install.sh
```

## Notes

- `opencode` usa `ORACLE_CONNECTION_STRING`, `ORACLE_USERNAME` e `ORACLE_PASSWORD` do ambiente.
- `mise` vem do instalador oficial em `https://mise.jdx.dev/`.
- `~/.bashrc` recebe `eval "$(mise activate bash)"`.
- `~/.bash_profile` recebe `eval "$(mise activate bash --shims)"`.
- `mise` instala os tools de `mise/.config/mise/config.toml` na variante `latest`: `java`, `maven`, `node`, `ast-grep`, `rtk`, `codex`, `claude` e `opencode`.
- `git` assina commits e tags via SSH usando `~/.ssh/id_ed25519.pub`.
- `install.sh` cria `~/.ssh/id_ed25519` e grava a linha real em `~/.ssh/allowed_signers`.
- `install.sh` também garante `stow`, `curl` e `git` quando faltam, roda `rtk init -g --opencode`, `rtk init -g --codex` e instala caveman.
