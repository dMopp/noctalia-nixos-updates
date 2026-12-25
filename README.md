# noctalia-nixos-updates

[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
[![Noctalia plugin](https://img.shields.io/badge/Noctalia-plugin-8E7CC3)](https://github.com/noctalia-dev/community-plugins)
[![Version](https://img.shields.io/badge/dynamic/toml?url=https%3A%2F%2Fraw.githubusercontent.com%2FdMopp%2Fnoctalia-nixos-updates%2Fmain%2Fnixos-updates%2Fplugin.toml&query=%24.version&label=version&prefix=v&color=orange)](nixos-updates/plugin.toml)
[![Luau](https://img.shields.io/badge/Luau-00A2FF?logo=luau&logoColor=white)](https://luau.org)
[![Discord](https://img.shields.io/badge/Discord-Join-5865F2?logo=discord&logoColor=white)](https://discord.gg/zHqg7uDzJZ)

Development repo for the Noctalia plugin [`dmopp/nixos-updates`](nixos-updates/README.md):
what an update of a NixOS system would bring, like `apt list --upgradable`.

The plugin shows:

- flake inputs with new commits, and inputs pinned with
  [tack](https://github.com/manic-systems/tack) (`.tack/pins.lock.json`);
- the package versions that change with them: `environment.systemPackages`, the
  kernel and Home Manager packages;
- pending Flatpak updates;
- on request, the download size of the update, plus a restart hint, the free
  space of the Nix store and a **Clean up** button.

Checking changes nothing: the updated locks go to the plugin's data directory,
and nothing is built or installed. The details are in the
[plugin README](nixos-updates/README.md).

## Layout

- `nixos-updates/` - the plugin, laid out for
  [noctalia-dev/community-plugins](https://github.com/noctalia-dev/community-plugins)
  (submit that directory as is).
- `i18n/de.json` - German strings. Community plugins ship `translations/en.json`
  only; other languages go through [Noctalia Translate](https://i18n.noctalia.dev),
  so enter these there.
- `tests/` - tests, not part of the plugin directory.

## Versions

| Version | PR | What |
| --- | --- | --- |
| 1.4.2 | [![#1862](https://img.shields.io/github/pulls/detail/state/noctalia-dev/community-plugins/1862?label=%231862)](https://github.com/noctalia-dev/community-plugins/pull/1862) | less load: the store is measured at most once a day, repeated failures are retried at growing intervals, nothing is evaluated without a newer lock; fix: unreachable Git inputs no longer count as up to date, a download that worked on retry no longer counts as an error, an update during a check or a changed setting triggers a new check |
| 1.4.1 | [![#1862](https://img.shields.io/github/pulls/detail/state/noctalia-dev/community-plugins/1862?label=%231862)](https://github.com/noctalia-dev/community-plugins/pull/1862) | fix: the panel no longer cuts off the facts and buttons; one section is open at a time and lists fewer rows ([#4](https://github.com/dMopp/noctalia-nixos-updates/issues/4)) |
| 1.4.0 | [![#1851](https://img.shields.io/github/pulls/detail/state/noctalia-dev/community-plugins/1851?label=%231851)](https://github.com/noctalia-dev/community-plugins/pull/1851) | Nix facts below the lists: generations of the system and Home Manager, store size, closure size of the running system, free space (store size can be turned off with `store_size`) |
| 1.3.2 | [![#1851](https://img.shields.io/github/pulls/detail/state/noctalia-dev/community-plugins/1851?label=%231851)](https://github.com/noctalia-dev/community-plugins/pull/1851) | the panel always shows a button to the details window while an update is pending, also when every row fits |
| 1.3.1 | [![#1683](https://img.shields.io/github/pulls/detail/state/noctalia-dev/community-plugins/1683?label=%231683)](https://github.com/noctalia-dev/community-plugins/pull/1683) | the widget colors glyph and count instead of drawing a badge inside the capsule; option to fill the capsule where Noctalia supports it |
| 1.3.0 | [![#1683](https://img.shields.io/github/pulls/detail/state/noctalia-dev/community-plugins/1683?label=%231683)](https://github.com/noctalia-dev/community-plugins/pull/1683) | tack pins: checked like flake inputs, the **Update** button runs in the flake directory |
| 1.2.3 | [![#1574](https://img.shields.io/github/pulls/detail/state/noctalia-dev/community-plugins/1574?label=%231574)](https://github.com/noctalia-dev/community-plugins/pull/1574) | optional `path:` flake, symlinked flake directory (`/etc/nixos`) |
| 1.2.0 | [![#1358](https://img.shields.io/github/pulls/detail/state/noctalia-dev/community-plugins/1358?label=%231358)](https://github.com/noctalia-dev/community-plugins/pull/1358) | **Clean up**, restart hint, download estimate, Home Manager |

## Local use

```sh
noctalia msg plugins source add nixos-updates-local path ~/coding-projects/noctalia-nixos-updates
noctalia msg plugins enable dmopp/nixos-updates
```

## Tests

Comparisons and the update command (Luau unit tests):

```sh
nix shell nixpkgs#luau -c luau tests/diff.luau
nix shell nixpkgs#luau -c luau tests/service.luau
nix shell nixpkgs#luau -c sh tests/scheduler.sh
sh tests/check.sh
```

`scheduler.sh` runs the service with a stand-in for Noctalia and its clock,
`check.sh` the check script with a fake `nix`; both work offline.

tack support end to end, in a throwaway `nixos/nix` container, so the host's
Nix store and configuration stay untouched: a flake whose nixpkgs is a tack
pin, checked with and without `tack`, in Git and `path:` mode, with the
download estimate and the update command.

```sh
podman run --rm -v "$PWD":/plugin:ro,Z -v "$PWD"/tests/tack-container.sh:/run.sh:ro,Z docker.io/nixos/nix:latest bash /run.sh
```

Written with help from Claude Code.
