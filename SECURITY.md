# Security

DarkShadow's Shell is a desktop shell: the installer copies scripts into `~/.local/bin`, they run at login, and a
few steps ask for sudo (packages, the input group, SDDM). This file says what is checked, what is a choice, and
what it does not protect against.

## Reporting a problem

Open a private security advisory on this repository (Security > Report a vulnerability). Please do not open a
public issue for something that runs code or exposes data.

## What the code checks

- **Downloads are verified before use.** Every archive and file the installer downloads itself is pinned to a release tag and
  its SHA-256 is in `install/checksums.txt` (`install/lib/secure.sh`). A file with an unpinned name is not
  downloaded at all, a hash mismatch is deleted and reported. The same list is the only place hashes live: it is
  installed as `~/.local/share/rice/checksums.txt`, and `rice-cursor` reads it too. Adding a line is all it takes
  to allow a new download.
- **Archives cannot write outside their folder.** `extract_verified` refuses absolute paths, `../` and links
  pointing out of the destination.
- **Updates only come from this project.** The checkout must be on the `ponie-setup` branch of `github.com/Ponie25/PonieShadowShell`, and the update applies the exact commit that was reviewed.
- **A changed installer is not started on its own.** An update that brings a new `install.sh` shows the diffstat
  and asks in a terminal before anything is pulled; an update started from Settings opens a terminal with
  `rice-update` for that question instead of going on. `RICE_TRUST_UPDATE=1` is the explicit opt-out.
- **The input group is opt-in.** The push at the edge of Infinite Desktop (and its whole mouse on Hyprland 0.55)
  reads `/dev/input`, so it needs it, but that permission lets every program you run read every keyboard on the
  machine. On 0.56+ the mouse needs nothing. `./install.sh --input-group` (or Settings > Desktop > Infinite
  Desktop > Allow) enables it after saying so.

## What is a choice, not a default

All three are in Settings > Language & region > Online lookups.

- **Weather**: a place is required before any request (`rice-weather place "Warsaw"`); otherwise wttr.in would
  geolocate your IP. Until then the widgets show the cached answer or nothing. An install that already showed the
  weather keeps the place wttr.in had named.
- **Lyrics**: asking lrclib.net about the current song (artist and title) is off for new installs (`rice-lyrics on`).
  An install that already had lyrics keeps them on. Cached lyrics are used either way.
- **Update checks**: on by default, once a day (`every_minutes` in `~/.config/rice/update.json`), off with
  `rice-update watch off`.

## Known limits

- **The upstream repository is not GPG-signed.** The guards above stop a foreign remote and a silent installer
  swap, but whoever controls the account you pull from can still change the code. If that matters to you, run from
  your own fork and review what the update changes before answering "y".
- **`rice-security` integrity baseline is tamper-evident, not tamper-proof.** It is a hash list in your own
  `~/.config`, so it notices accidental or casual changes; a process running as you can rewrite it.
- **The AUR helper is built, not pinned.** When Arch has neither paru nor yay, the installer clones the helper's
  package from the AUR at its current HEAD and builds it. The hashes above cover the downloads the installer makes
  itself, not AUR packages.
- **Other downloads are data, not code.** `rice-cursor` pins Bibata to a release and checks its SHA-256, and every
  archive it opens is path-checked; the other cursor packs and the fonts `rice-fonts` downloads come over HTTPS
  from GitHub but are not hash-pinned here.
- **Local code is trusted.** The shell runs what is in `~/.config/quickshell` and `~/.config/hypr` at login. The
  checks above cover the path *into* your machine, not someone who can already write there.

## Checks

`tests/security.sh` runs on any machine (no Linux needed) and in CI on every push.
