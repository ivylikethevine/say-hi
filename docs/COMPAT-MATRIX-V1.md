# Tool compatibility matrix, v1

The version of each tool hi wires that the last long-term releases of the
major Linux distributions and of macOS ship, read once, on 2026-12-19, and
the releases whose version is below one a hi feature needs. A later reading is
a new file, `COMPAT-MATRIX-V2.md`, made by [the same method](#how-it-was-made);
this one stays as read. Which targets and shells hi supports at all is
[COMPATIBILITY.md](COMPATIBILITY.md).

## Contents

- [How to read it](#how-to-read-it)
- [Shells and core tools](#shells-and-core-tools)
- [Editors](#editors)
- [Multiplexers and prompts](#multiplexers-and-prompts)
- [CLI tools and shell hooks](#cli-tools-and-shell-hooks)
- [Below a version a feature needs](#below-a-version-a-feature-needs)
- [Releases in support](#releases-in-support)
- [How it was made](#how-it-was-made)

## How to read it

- A cell is the version in that release's own repositories; `-` is none.
- RHEL is AlmaLinux 8 and 9 and CentOS Stream 10, since Repology tracks no
  AlmaLinux 10; `*` marks a version from EPEL, not the base repositories.
- Leap is openSUSE Leap 15.6, out of support since 2026-04-30; Repology
  tracks no Leap 16.0 or 16.1, its successors.
- A macOS column is Apple's own copy, `-` where macOS ships none. macOS 14 is
  out of support since macOS 27's release, whose sources Apple has not yet
  published. Every tool is also in Homebrew, at the version in the last
  column.
- Debian 11 is left out: its LTS ended on 2026-08-31.

## Shells and core tools

| Tool | Ubuntu 22.04 | Ubuntu 24.04 | Ubuntu 26.04 | Debian 12 | Debian 13 |
| ---- | ------------ | ------------ | ------------ | --------- | --------- |
| bash | 5.1          | 5.2.21       | 5.3          | 5.2.15    | 5.2.37    |
| zsh  | 5.8.1        | 5.9          | 5.9          | 5.9       | 5.9       |
| fish | 3.3.1        | 3.7.0        | 4.2.1        | 3.6.0     | 4.0.2     |
| git  | 2.34.1       | 2.43.0       | 2.53.0       | 2.39.5    | 2.47.3    |
| less | 590          | 590          | 668          | 590       | 668       |

| Tool | RHEL 8 | RHEL 9 | RHEL 10 | Leap 15.6 (EOL) | macOS 14 (EOL) | macOS 15 | macOS 26 | Homebrew |
| ---- | ------ | ------ | ------- | --------------- | -------------- | -------- | -------- | -------- |
| bash | 4.4.20 | 5.1.8  | 5.2.26  | 4.4             | 3.2            | 3.2      | 3.2      | 5.3      |
| zsh  | 5.5.1  | 5.8    | 5.9     | 5.8.1           | 5.9            | 5.9      | 5.9      | 5.9.3    |
| fish | 3.3.1* | 3.7.1* | 4.2.0*  | 3.7.0           | -              | -        | -        | 4.9.3    |
| git  | 2.43.7 | 2.52.1 | 2.52.0  | 2.51.0          | -              | -        | -        | 2.56.1   |
| less | 530    | 590    | 661     | 643             | 581.2          | 581.2    | 668      | 710      |

## Editors

| Tool    | Ubuntu 22.04 | Ubuntu 24.04 | Ubuntu 26.04 | Debian 12  | Debian 13  |
| ------- | ------------ | ------------ | ------------ | ---------- | ---------- |
| vim     | 8.2.3995     | 9.1.0016     | 9.1.2141     | 9.0.1378   | 9.1.1230   |
| neovim  | 0.6.1        | 0.9.5        | 0.11.6       | 0.7.2      | 0.10.4     |
| nano    | 6.2          | 7.2          | 8.7.1        | 7.2        | 8.4        |
| emacs   | 27.1         | 29.3         | 30.2         | 28.2       | 30.1       |
| helix   | -            | -            | 25.07.1      | -          | 25.01.1    |
| kakoune | 2020.09.01   | 2022.10.31   | 2024.05.18   | 2022.10.31 | 2024.05.18 |
| micro   | 2.0.9        | 2.0.13       | 2.0.15       | 2.0.11     | 2.0.14     |

| Tool    | RHEL 8      | RHEL 9      | RHEL 10  | Leap 15.6 (EOL) | macOS 14 (EOL) | macOS 15 | macOS 26 | Homebrew   |
| ------- | ----------- | ----------- | -------- | --------------- | -------------- | -------- | -------- | ---------- |
| vim     | 8.0.1763    | 8.2.2637    | 9.1.083  | -               | 9.0.1544       | 9.0.2136 | 9.1.0754 | 9.2.1547   |
| neovim  | 0.8.0*      | 0.8.0*      | 0.10.1*  | 0.9.5           | -              | -        | -        | 0.13.0     |
| nano    | 2.9.8       | 5.6.1       | 8.1      | 7.2             | -              | -        | -        | 9.4        |
| emacs   | 26.1        | 27.2        | 29.4     | 27.2            | -              | -        | -        | 31.1       |
| helix   | -           | 25.07.1*    | 25.07.1* | 23.03           | -              | -        | -        | 25.07.1    |
| kakoune | 2021.11.08* | 2025.06.03* | -        | 2018.04.13      | -              | -        | -        | 2026.05.21 |
| micro   | 2.0.6*      | 2.0.15*     | 2.0.15*  | 2.0.13          | -              | -        | -        | 2.0.15     |

Leap's vim was not read: its row sits past what the page fetch returned.

## Multiplexers and prompts

| Tool       | Ubuntu 22.04 | Ubuntu 24.04 | Ubuntu 26.04 | Debian 12 | Debian 13 |
| ---------- | ------------ | ------------ | ------------ | --------- | --------- |
| tmux       | 3.2a         | 3.4          | 3.6a         | 3.3a      | 3.5a      |
| screen     | 4.9.0        | 4.9.1        | 4.9.1        | 4.9.0     | 4.9.1     |
| zellij     | -            | -            | -            | -         | -         |
| starship   | -            | -            | 1.22.1       | -         | 1.22.1    |
| oh-my-posh | -            | -            | -            | -         | -         |

| Tool       | RHEL 8 | RHEL 9 | RHEL 10 | Leap 15.6 (EOL) | macOS 14 (EOL) | macOS 15 | macOS 26 | Homebrew |
| ---------- | ------ | ------ | ------- | --------------- | -------------- | -------- | -------- | -------- |
| tmux       | 2.7    | 3.2a   | 3.3a    | 3.3a            | -              | -        | -        | 3.8a     |
| screen     | 4.6.2* | 4.8.0* | 5.0.1*  | 4.6.2           | 4.0.3          | 4.0.3    | 4.0.3    | 5.0.3    |
| zellij     | -      | -      | -       | -               | -              | -        | -        | 0.46.1   |
| starship   | -      | -      | -       | 1.16.0          | -              | -        | -        | 1.28.0   |
| oh-my-posh | -      | -      | -       | -               | -              | -        | -        | 33.4.2   |

## CLI tools and shell hooks

| Tool    | Ubuntu 22.04 | Ubuntu 24.04 | Ubuntu 26.04 | Debian 12 | Debian 13 |
| ------- | ------------ | ------------ | ------------ | --------- | --------- |
| eza     | -            | 0.18.2       | 0.23.4       | -         | 0.21.0    |
| lsd     | -            | 1.0.0        | 1.2.0        | 0.23.1    | 1.1.5     |
| bat     | 0.19.0       | 0.24.0       | 0.25.0       | 0.22.1    | 0.25.0    |
| ripgrep | 13.0.0       | 14.1.0       | 15.1.0       | 13.0.0    | 14.1.1    |
| fzf     | 0.29.0       | 0.44.1       | 0.67.0       | 0.38.0    | 0.60.3    |
| lazygit | -            | -            | 0.57.0       | -         | 0.50.0    |
| htop    | 3.0.5        | 3.3.0        | 3.4.1        | 3.2.2     | 3.4.1     |
| btop    | 1.2.3        | 1.3.0        | 1.4.6        | 1.2.13    | 1.3.2     |
| zoxide  | 0.4.3        | 0.9.3        | 0.9.8        | 0.4.3     | 0.9.7     |
| atuin   | -            | -            | 18.8.0       | -         | 18.6.1    |
| direnv  | 2.25.2       | 2.32.1       | 2.37.1       | 2.32.1    | 2.32.1    |
| mise    | -            | -            | -            | -         | -         |

| Tool    | RHEL 8  | RHEL 9   | RHEL 10  | Leap 15.6 (EOL) | macOS 14 (EOL) | macOS 15 | macOS 26 | Homebrew   |
| ------- | ------- | -------- | -------- | --------------- | -------------- | -------- | -------- | ---------- |
| eza     | -       | -        | -        | 0.18.6          | -              | -        | -        | 0.23.5     |
| lsd     | -       | 1.2.0*   | 1.2.0*   | 1.0.0           | -              | -        | -        | 1.2.0      |
| bat     | 0.24.0* | 0.26.1*  | 0.26.1*  | 0.23.0          | -              | -        | -        | 0.27.0     |
| ripgrep | 14.1.1* | 15.2.0*  | 15.2.0*  | 13.0.0          | -              | -        | -        | 16.0.0     |
| fzf     | 0.58.0* | 0.58.0*  | 0.58.0*  | 0.42.0          | -              | -        | -        | 0.76.0     |
| lazygit | -       | -        | -        | 0.40.2          | -              | -        | -        | 0.68.0     |
| htop    | 3.2.1*  | 3.3.0*   | 3.3.0*   | 3.4.1           | -              | -        | -        | 3.5.3      |
| btop    | 1.2.13* | 1.4.7*   | 1.4.7*   | 1.2.5           | -              | -        | -        | 1.4.8      |
| zoxide  | 0.9.4*  | 0.9.9*   | -        | -               | -              | -        | -        | 0.11.0     |
| atuin   | -       | 18.12.1* | 18.12.1* | 16.0.0          | -              | -        | -        | 18.29.0    |
| direnv  | -       | -        | -        | 2.32.3          | -              | -        | -        | 2.38.2     |
| mise    | -       | -        | -        | -               | -              | -        | -        | 2026.12.12 |

## Below a version a feature needs

| Tool | Version needed | Feature                          | Releases below it                                      |
| ---- | -------------- | -------------------------------- | ------------------------------------------------------ |
| less | 582            | the `less` plugin's `lesskey`    | RHEL 8, macOS 15; macOS 14 (EOL)                       |
| fzf  | 0.47.0         | the `fzf` plugin's `fzfrc`       | Ubuntu 22.04, Ubuntu 24.04, Debian 12; Leap 15.6 (EOL) |
| eza  | 0.19.2         | the `eza` plugin's `theme.yml`   | Ubuntu 24.04; Leap 15.6 (EOL)                          |
| lsd  | 1.0.0          | the `lsd` plugin's `colors.yaml` | Debian 12                                              |

On these releases hi carries the file and the tool ignores it, but for fzf,
whose options hi passes in `$FZF_DEFAULT_OPTS` instead, and for RHEL 8's less,
whose own `lesskey` compiles the source; macOS ships no `lesskey`. bash's 3.2,
zsh's 5.5, fish's 3.3 and git's 2.31 are met on every release in support, as
are the versions the other plugins first take hi's wiring from: neovim 0.5.0
for `init.lua` (its v0.5.0 notes), lazygit 0.30 for `$LG_CONFIG_FILE` (its
PR 1407), micro 2.0.0 for `-backup` (its v2.0.0 notes), zoxide 0.2.0 for
`init` (its changelog), kakoune's `$KAKOUNE_CONFIG_DIR` by 2020.01.16 (Debian
bullseye's man page) and atuin's `$ATUIN_CONFIG_DIR` by 18.1.0 (its
`atuin info`). starship, direnv and mise ship nothing older than what hi
uses; their changelogs were not read.

## Releases in support

On 2026-12-19, by [endoflife.date](https://endoflife.date):

| Distribution  | Releases in support                            | Out of support    |
| ------------- | ---------------------------------------------- | ----------------- |
| Ubuntu LTS    | 22.04 (to 2027-06-01), 24.04, 26.04            | 20.04, ESM alone  |
| Debian        | 12 (LTS to 2028-06-30), 13                     | 11, ELTS alone    |
| RHEL          | 8 (maintenance to 2029-05-31), 9, 10           | 7, ELS alone      |
| Oracle Linux  | 8 (extended to 2032-07-31), 9, 10              | 7, extended alone |
| CentOS Stream | 9 (to 2027-05-31), 10                          | -                 |
| SLES          | 15 SP5 and SP6 (LTSS), 15 SP7, 16.0, 16.1      | -                 |
| openSUSE Leap | 16.0 (to 2027-10-31), 16.1                     | 15.6 (2026-04-30) |
| Amazon Linux  | 2023 (security to 2029-06-30)                  | 2 (2026-06-30)    |
| Alpine        | 3.22 (to 2027-05-01), 3.23, 3.24, 3.25         | 3.21 (2026-11-01) |
| Linux Mint    | 21.x (to 2027-04-30), 22.x, 27, LMDE 7         | -                 |
| NixOS         | 26.05 (to 2026-12-31); no release is long-term | 25.11             |
| macOS         | 15, 26, 27                                     | 14                |

AlmaLinux and Rocky Linux follow RHEL's releases; their own dates were not
read. Fedora, Arch, Gentoo and NixOS's unstable branch are not long-term
releases.

## How it was made

**The releases.** Ubuntu 22.04, 24.04 and 26.04; Debian 12 and 13; AlmaLinux 8
and 9 and CentOS Stream 10 for RHEL 8, 9 and 10, with EPEL 8, 9 and 10;
openSUSE Leap 15.6; macOS 14, 15 and 26; Homebrew. Debian 11 was read and left
out once its LTS had ended.

**The tools.** The three shells, git and less, and the tool of every plugin
in `config/plugins`.

**The Linux versions.** Each tool's [Repology](https://repology.org) page,
`https://repology.org/project/<name>/versions` (`bat-cat` for bat), read for
those repositories' rows. A page past 100,000 characters was read in parts
from an offset, and the highest version a repository lists is the one shown;
for openSUSE an `updates` version wins over `main/oss`. vim's page is too long
to read whole, so its Ubuntu versions are
[packages.ubuntu.com](https://packages.ubuntu.com/search?keywords=vim&searchon=names&exact=1&suite=all&section=all)'s
`-updates` builds, without the epoch and Debian revision. Repology's API was not
reachable from where this was made.

**The macOS versions.** Apple publishes each release's open-source projects
in [distribution-macOS](https://github.com/apple-oss-distributions/distribution-macOS):
`macos-140`, `macos-150` and `macos-260` give the project tags (`bash-140`,
`zsh-110.1.1`, `vim-163`, `less-50`, `screen-29` for macOS 26). Each tag's
project plist holds the upstream version in `OpenSourceVersion`:

```sh
gh api "repos/apple-oss-distributions/less/contents/less.plist?ref=less-50" \
  -H "Accept: application/vnd.github.raw" | grep -A1 OpenSourceVersion
```

vim's plist is `local/vim.plist`. git, nano, tmux and emacs are in no release
list: macOS ships git with the Command Line Tools and nano as a link to pico.

**The versions a feature needs.** fish, zsh and bash from
[COMPATIBILITY.md](COMPATIBILITY.md#the-shell-you-end-up-in), git from
[INTEGRATIONS.md](INTEGRATIONS.md#git), less from its man page, fzf from its
[0.47.0 release](https://github.com/junegunn/fzf/releases/tag/0.47.0), eza
from its [v0.19.2 release](https://github.com/eza-community/eza/releases/tag/v0.19.2),
and lsd from its
[v1.0.0 release notes](https://github.com/lsd-rs/lsd/releases/tag/v1.0.0),
which add the `custom` color option that reads `colors.yaml`.

**The support dates.** Each distribution's page on
[endoflife.date](https://endoflife.date), read the same day.
