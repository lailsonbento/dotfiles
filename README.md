# Dotfiles

Minha configuracao pessoal baseada em `elithrar/dotfiles`, organizada com GNU Stow.

## Packages

- `opencode` -> `~/.config/opencode`
- `agents` -> `~/.agents/skills`
- `mise` -> `~/.config/mise/config.toml`
- `git` -> `~/.gitconfig` and `~/.ssh/allowed_signers`

## Install

First install `mise`:

```sh
curl https://mise.run | sh
```

Then run:

```sh
./install.sh
```

Ou, manualmente:

```sh
stow --dir="$HOME/dotfiles" --target="$HOME" --adopt --restow opencode agents mise git
mise install
```

## Notes

- `opencode` usa `ORACLE_CONNECTION_STRING`, `ORACLE_USERNAME` e `ORACLE_PASSWORD` do ambiente.
- `mise` vem do instalador oficial em `https://mise.jdx.dev/`.
- `~/.bashrc` recebe `eval "$(mise activate bash)"`.
- `~/.bash_profile` recebe `eval "$(mise activate bash --shims)"`.
- `mise` instala `java`, `node`, `opencode` e `codex` na variante `latest`.
- `git` assina commits e tags via SSH usando `~/.ssh/id_ed25519.pub`.
- `install.sh` cria `~/.ssh/id_ed25519` e grava a linha real em `~/.ssh/allowed_signers`.
