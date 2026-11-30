# shellcheck shell=bash
# Downloads are data, not instructions: everything the installer fetches is checked against
# install/checksums.txt before it is unpacked, and nothing is unpacked outside its own folder.
# The hashes there are pinned to a release tag, so a new upload to the same URL is not used silently.

CHECKSUMS="${CHECKSUMS:-${ROOT:-.}/install/checksums.txt}"

sha256_of() {
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$1" | cut -d' ' -f1
  else
    shasum -a 256 "$1" | cut -d' ' -f1
  fi
}

expected_sha() { # expected_sha NAME: the hash pinned in install/checksums.txt (nothing when not pinned)
  [ -f "$CHECKSUMS" ] || return 0
  awk -v n="$1" '$2 == n { print $1; exit }' "$CHECKSUMS"
}

fetch_verified() { # fetch_verified URL DEST NAME: download once, and only keep it when the SHA-256 matches
  local url="$1" dst="$2" name="$3" want got
  want="$(expected_sha "$name")"
  if [ -z "$want" ]; then
    warn "no SHA-256 for $name in install/checksums.txt: not downloading it"
    return 1
  fi
  if ! curl -fsSL --max-time 300 -o "$dst" "$url"; then
    warn "could not download $name"
    return 1
  fi
  got="$(sha256_of "$dst")"
  if [ "$got" != "$want" ]; then
    rm -f "$dst"
    fail "$name does not match its SHA-256 (got $got, expected $want): the download was not used"
    return 1
  fi
  return 0
}

extract_verified() { # extract_verified ARCHIVE DEST: unpack only into DEST, and only paths that stay inside it
  local arc="$1" dst="$2" list
  list="$(tar -tf "$arc" 2>/dev/null)" || { warn "not a readable archive: $arc"; return 1; }
  # absolute paths, ../ and links pointing out of DEST write over files the archive has no business touching.
  # Names come from tar -t; link targets only show in the long listing (tar -tv)
  if printf '%s\n' "$list" | grep -qE '(^/|(^|/)\.\.(/|$))' ||
     tar -tvf "$arc" 2>/dev/null | grep -qE '( -> | link to )(/|(.*/)?\.\.(/|$))'; then
    fail "refusing $arc: it would write outside $dst"
    return 1
  fi
  mkdir -p "$dst" || return 1
  tar -xf "$arc" -C "$dst" 2>/dev/null
}
PONIE_REPO="https://github.com/Ponie25/PonieShadowShell.git"
PONIE_BRANCH=ponie-setup

update_remote_ok() {
  local u
  u="$(git -C "$ROOT" remote get-url "${1:-origin}" 2>/dev/null)" || return 1
  [[ "$u" =~ ^(https://github\.com/|git@github\.com:|ssh://git@github\.com/)Ponie25/PonieShadowShell(\.git)?/?$ ]]
}

update_precheck() {
  local old="$1" repo="${2:-$PONIE_REPO}" branch="${3:-$PONIE_BRANCH}" t
  local ref="refs/remotes/ponie-release/$branch"
  # Never pull the checked-out branch's upstream: it may be a different repository or branch.
  if [ "$(git -C "$ROOT" ls-remote --get-url "$repo")" != "$repo" ]; then
    fail "A Git URL rewrite changes the PonieShadowShell update address. Not updating."
    return 1
  fi
  if ! GIT_TERMINAL_PROMPT=0 GCM_INTERACTIVE=never git -c credential.helper= -c http.followRedirects=false -C "$ROOT" \
      fetch --no-tags "$repo" "+refs/heads/$branch:$ref" >>"${LOG:-/dev/null}" 2>&1; then
    fail "Could not fetch PonieShadowShell ($branch). Nothing was changed. Details: ${LOG:-unavailable}"
    return 1
  fi
  t="$(git -C "$ROOT" rev-parse --verify "$ref^{commit}")" || return 1
  update_guard "$old" "$t" || return 1
  # shellcheck disable=SC2034  # consumed by install.sh; apply this exact commit, not a second pull
  GUARD_CHECKED="$t"
}

# update_guard OLD NEW: an update can bring a new install.sh, or scripts it runs, and that code runs with your
# files and asks for sudo. A changed installer is never started on its own: a terminal gets the summary and a
# question, an update from Settings (no terminal) is refused and the user runs rice-update instead.
update_guard() {
  local old="$1" new="$2" a=""
  [ -n "$old" ] && [ -n "$new" ] && [ "$old" != "$new" ] || return 0
  # install/patches and bin are run by the installer it just pulled, so they are code too
  git -C "$ROOT" diff --quiet "$old" "$new" -- install.sh install/lib install/patches bin 2>/dev/null && return 0
  if [ "${RICE_TRUST_UPDATE:-0}" = 1 ]; then
    warn "new installer started because RICE_TRUST_UPDATE=1"
    return 0
  fi
  warn "This update changes install.sh or the scripts it runs, with your files and maybe sudo:"
  git -C "$ROOT" diff --stat "$old" "$new" -- install.sh install/lib install/patches bin 2>/dev/null | sed 's/^/      /'
  if [ ! -t 0 ] || [ -n "${RICE_GUI:-}" ]; then
    # from Settings > Update Center: a terminal opens with rice-update, which shows this and asks (nothing moves here)
    local mark="$HOME/.cache/rice/update-terminal" now last=0
    now="$(date +%s)"; last="$(cat "$mark" 2>/dev/null || echo 0)"
    case "$last" in '' | *[!0-9]*) last=0 ;; esac
    if [ -n "${RICE_GUI:-}" ] && [ -n "${WAYLAND_DISPLAY:-}" ] && [ -x "$HOME/.local/bin/rice-term" ] && [ $((now - last)) -ge 60 ]; then
      mkdir -p "${mark%/*}"; echo "$now" >"$mark"
      # one terminal, at most once a minute, and without RICE_GUI: the installer it runs asks there instead of
      # opening yet another terminal (an endless chain of them was possible before)
      # shellcheck disable=SC2016  # the single quotes are meant: the terminal's own shell expands $HOME
      setsid -f env -u RICE_GUI -u NO_COLOR -u GIT_TERMINAL_PROMPT -u GCM_INTERACTIVE "$HOME/.local/bin/rice-term" -e bash -c '"$HOME/.local/bin/rice-update"; echo; read -n1 -rsp "Press a key to close"' >/dev/null 2>&1
      fail "This update changes the installer: a terminal opened to show what changes and ask you. Nothing was changed yet."
    else
      fail "Not starting it on its own. Run  rice-update  in a terminal to see what changed and apply it."
    fi
    return 1
  fi
  printf '  Apply this update? [y/N] '
  read -r a || a=""
  case "$a" in
    y | Y | yes | YES) return 0 ;;
    *) fail "Nothing was changed."; return 1 ;;
  esac
}

