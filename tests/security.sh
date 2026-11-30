#!/usr/bin/env bash
# Checks for the security helpers in install/lib/secure.sh, the pinned hashes in install/checksums.txt and the
# update guards. Runs anywhere (no Linux, no network) and in CI on every push.
set -Euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

warn() { echo "  warn: $*" >&2; }
fail() { echo "  fail: $*" >&2; }
ROOT="$tmp/repo"
CHECKSUMS="$root/install/checksums.txt"
# shellcheck source=../install/lib/secure.sh
. "$root/install/lib/secure.sh"

n=0
ok() { n=$((n + 1)); printf 'ok %d - %s\n' "$n" "$1"; }
bad() { printf 'not ok %d - %s\n' "$n" "$1"; exit 1; }

# ---- the checksum list: "<64 hex>  <name>", unique names
awk 'NF && $1 !~ /^#/ { print NF, $1, $2 }' "$CHECKSUMS" >"$tmp/list"
[ -s "$tmp/list" ] && ok "checksums.txt has entries" || bad "checksums.txt is empty"
while read -r fields hash name; do
  [ "$fields" = 2 ] || bad "not two fields: $hash $name"
  case "$hash" in *[!0-9a-f]*|"") bad "not a lowercase SHA-256: $hash" ;; esac
  [ "${#hash}" = 64 ] || bad "not 64 characters: $hash"
done <"$tmp/list"
ok "every line is a SHA-256 and a file name"
[ -z "$(cut -d' ' -f3 "$tmp/list" | sort | uniq -d)" ] && ok "no duplicate names" || bad "duplicate names"

# ---- the helpers: pinned name, bad hash, no pin, archive paths
printf payload >"$tmp/f"
[ "$(sha256_of "$tmp/f")" = "$(printf payload | shasum -a 256 | cut -d' ' -f1)" ] && ok "sha256_of" || bad "sha256_of"
printf '%s  known.bin\n' "$(sha256_of "$tmp/f")" >"$tmp/own.txt"
CHECKSUMS="$tmp/own.txt"
[ "$(expected_sha known.bin)" = "$(sha256_of "$tmp/f")" ] && ok "expected_sha finds the pinned hash" || bad "expected_sha"
[ -z "$(expected_sha other.bin)" ] && ok "expected_sha is empty for an unknown file" || bad "expected_sha unknown"
printf 'not the pinned bytes' >"$tmp/bad.bin"
fetch_verified "file://$tmp/bad.bin" "$tmp/dl.bin" known.bin && bad "fetch_verified accepted a bad hash"
[ ! -e "$tmp/dl.bin" ] && ok "fetch_verified refuses a bad hash and deletes it" || bad "fetch_verified left a bad file"
fetch_verified "file://$tmp/f" "$tmp/dl2.bin" other.bin && bad "fetch_verified accepted an unpinned name"
[ ! -e "$tmp/dl2.bin" ] && ok "fetch_verified refuses an unpinned name" || bad "fetch_verified downloaded unpinned"

mkdir -p "$tmp/src/pkg" && echo hi >"$tmp/src/pkg/file"
tar -cf "$tmp/good.tar" -C "$tmp/src" pkg
mkdir -p "$tmp/dest"
extract_verified "$tmp/good.tar" "$tmp/dest" && [ -f "$tmp/dest/pkg/file" ] && ok "extract_verified unpacks a good archive" \
  || bad "extract_verified failed on a good archive"
python3 - "$tmp/evil.tar" "$tmp/abs.tar" <<'PY'
import io, sys, tarfile
for path, name in ((sys.argv[1], "../escaped"), (sys.argv[2], "/tmp/escaped")):
    with tarfile.open(path, "w") as t:
        i = tarfile.TarInfo(name)
        i.size = 1
        t.addfile(i, io.BytesIO(b"x"))
PY
mkdir -p "$tmp/out"
extract_verified "$tmp/evil.tar" "$tmp/out" && bad "extract_verified accepted ../"
[ ! -e "$tmp/escaped" ] && ok "extract_verified refuses ../ (nothing written)" || bad "extract_verified wrote outside"
extract_verified "$tmp/abs.tar" "$tmp/out" && bad "extract_verified accepted an absolute path"
[ ! -e /tmp/escaped ] && ok "extract_verified refuses absolute paths" || { rm -f /tmp/escaped; bad "wrote /tmp/escaped"; }

mkdir -p "$tmp/ln/pkg" && ln -s /etc "$tmp/ln/pkg/out" && ln -s ../../x "$tmp/ln/pkg/up"
tar -cf "$tmp/link.tar" -C "$tmp/ln" pkg/out
tar -cf "$tmp/link2.tar" -C "$tmp/ln" pkg/up
extract_verified "$tmp/link.tar" "$tmp/out" && bad "extract_verified accepted a link to /etc"
ok "extract_verified refuses a link pointing to an absolute path"
extract_verified "$tmp/link2.tar" "$tmp/out" && bad "extract_verified accepted a link to ../"
ok "extract_verified refuses a link pointing up with ../"

# ---- the update guards: remote allowlist, changed installer
mkdir -p "$ROOT"
git -C "$ROOT" init -q
printf 'echo old\n' >"$ROOT/install.sh"
git -C "$ROOT" add install.sh
git -C "$ROOT" -c user.name=t -c user.email=t@t commit -qm old
old="$(git -C "$ROOT" rev-parse HEAD)"
printf 'echo new\n' >"$ROOT/install.sh"
git -C "$ROOT" -c user.name=t -c user.email=t@t commit -qam new
new="$(git -C "$ROOT" rev-parse HEAD)"
printf 'readme\n' >"$ROOT/README.md"
git -C "$ROOT" add README.md
git -C "$ROOT" -c user.name=t -c user.email=t@t commit -qm other
other="$(git -C "$ROOT" rev-parse HEAD)"

remote() { git -C "$ROOT" remote remove origin 2>/dev/null; git -C "$ROOT" remote add origin "$1"; update_remote_ok; }
remote "git@github.com:Ponie25/PonieShadowShell.git" && ok "accepts the ssh remote" || bad "ssh remote"
remote "https://github.com/Ponie25/PonieShadowShell" && ok "accepts the https remote" || bad "https remote"
remote "https://github.com/another-owner/PonieShadowShell" && bad "accepted another owner" || ok "refuses another owner"
remote "https://example.com/x/PonieShadowShell" && bad "accepted a foreign host" || ok "refuses a foreign host"
remote "https://evil.example/github.com/evil/PonieShadowShell" && bad "accepted a path on a foreign host" || ok "refuses a foreign host with a github.com path"
remote "ssh://git@evil.example/github.com/evil/PonieShadowShell.git" && bad "accepted a foreign ssh host" || ok "refuses a foreign ssh host"
remote "https://gitlab.com/github.com/evil/PonieShadowShell.git" && bad "accepted another host with a github.com path" || ok "refuses another host with a github.com path"
remote "https://github.com/evil/other" && bad "accepted another repo" || ok "refuses another repo"
remote "https://github.com/shadowww-dev/DarkShadowShell" && bad "accepted the upstream repo" || ok "refuses the upstream repo"

update_guard "$old" "$old" && ok "same commit needs no confirmation" || bad "same commit"
update_guard "$new" "$other" </dev/null && ok "an update without a new installer passes" || bad "unchanged install.sh"
WAYLAND_DISPLAY= RICE_GUI=1 update_guard "$old" "$new" </dev/null && bad "started a changed installer from Settings"
ok "refuses a changed installer without a terminal"
out="$(update_guard "$old" "$new" </dev/null 2>&1 || true)"
case "$out" in *"install.sh"*) ok "says which file changed" ;; *) bad "no summary shown" ;; esac
RICE_TRUST_UPDATE=1 update_guard "$old" "$new" </dev/null && ok "RICE_TRUST_UPDATE=1 starts it" || bad "RICE_TRUST_UPDATE ignored"

mkdir -p "$ROOT/bin"
printf 'echo script\n' >"$ROOT/bin/rice-doctor"
git -C "$ROOT" add bin
git -C "$ROOT" -c user.name=t -c user.email=t@t commit -qm scripts
scripts="$(git -C "$ROOT" rev-parse HEAD)"
WAYLAND_DISPLAY= RICE_GUI=1 update_guard "$new" "$scripts" </dev/null && bad "started a changed bin script from Settings"
ok "refuses a changed bin script without a terminal"

# ---- the question comes before the pull: a refused update leaves the files as they were
git clone -q "$ROOT" "$tmp/clone"
git -C "$tmp/clone" reset -q --hard "$old"
printf 'echo newer\n' >"$ROOT/install.sh"
git -C "$ROOT" -c user.name=t -c user.email=t@t commit -qam newer
fixture="$ROOT"
fixture_branch="$(git -C "$fixture" branch --show-current)"
fixture_tip="$(git -C "$fixture" rev-parse HEAD)"
( ROOT="$tmp/clone"; LOG=/dev/null; update_precheck "$old" "$fixture" "$fixture_branch" </dev/null ) &&
  bad "update_precheck let a changed installer through"
[ "$(git -C "$tmp/clone" rev-parse "refs/remotes/ponie-release/$fixture_branch")" = "$fixture_tip" ] ||
  bad "update_precheck did not fetch the intended branch"
[ "$(git -C "$tmp/clone" rev-parse HEAD)" = "$old" ] && ok "a refused update moves nothing (asked before the pull)" \
  || bad "the files moved before the question"
# an insteadOf rewrite of the update address refuses the update
git -C "$tmp/clone" config "url.$tmp/other.insteadOf" "$fixture"
out="$(ROOT="$tmp/clone" LOG=/dev/null update_precheck "$old" "$fixture" "$fixture_branch" </dev/null 2>&1 || true)"
case "$out" in *"Git URL rewrite"*) ok "a rewritten update address is refused" ;; *) bad "rewrite was not detected" ;; esac

# ---- rice-cursor reads the same list (installed copy) and refuses unpinned files
mkdir -p "$tmp/home/.local/bin" "$tmp/home/.local/share/rice"
cp "$root/bin/rice-cursor" "$tmp/home/.local/bin/"
cp "$root/install/checksums.txt" "$tmp/home/.local/share/rice/checksums.txt"
printf '%s  local.bin\nnot-a-hash  broken.bin\n' "$(sha256_of "$tmp/f")" >>"$tmp/home/.local/share/rice/checksums.txt"
HOME="$tmp/home" python3 - "$tmp/home" <<'PY' && ok "rice-cursor uses the list, ignores a bad line, refuses unpinned" || bad "rice-cursor checksums"
import importlib.machinery, importlib.util, os, sys
home = sys.argv[1]
loader = importlib.machinery.SourceFileLoader("rc_test", home + "/.local/bin/rice-cursor")
spec = importlib.util.spec_from_loader("rc_test", loader)
m = importlib.util.module_from_spec(spec)
loader.exec_module(m)
assert m.checksum_file() == home + "/.local/share/rice/checksums.txt"
assert m.expected_sha("local.bin")
assert m.expected_sha("Bibata-Modern-Ice.tar.xz")
assert m.expected_sha("nothing-here.bin") == ""
assert m.expected_sha("broken.bin") == ""
assert m.get_bibata("Bibata-Modern-Amber") is False
PY

# ---- border-sync: the color file is read as Lua by hyprctl eval, so it may not carry code
mkdir -p "$tmp/bs/home/.config/hypr" "$tmp/bs/bin"
cat >"$tmp/bs/bin/hyprctl" <<'EOF'
#!/usr/bin/env bash
touch "$HYPR_MARK"
EOF
chmod +x "$tmp/bs/bin/hyprctl"
run_border() { HOME="$tmp/bs/home" PATH="$tmp/bs/bin:$PATH" HYPR_MARK="$tmp/bs/ran" bash "$root/bin/border-sync"; }
printf '%s\n%s\n' '0)ff)") } }) os.execute("id") --' '#ffffff' >"$tmp/bs/home/.config/hypr/border-colors.txt"
rm -f "$tmp/bs/ran"; run_border
[ ! -e "$tmp/bs/ran" ] && ok "border-sync refuses a line that is not a hex color" || bad "border-sync passed Lua through"
printf '%s\n%s\n' '#aabbcc' '#ddeeff' >"$tmp/bs/home/.config/hypr/border-colors.txt"
rm -f "$tmp/bs/ran"; run_border
[ -e "$tmp/bs/ran" ] && ok "border-sync still applies plain colors" || bad "border-sync refused a plain color"

# ---- rice-apps-helper: opening an archive does not write outside the folder it is opened in
python3 - "$root/bin/rice-apps-helper" "$tmp/evil.tar" "$tmp/good.tar" "$tmp/evil.zip" <<'PYA' && ok "an archive member with .. is refused" || bad "rice-apps-helper would unpack .."
import importlib.machinery, importlib.util, sys, zipfile
loader = importlib.machinery.SourceFileLoader("ah", sys.argv[1])
spec = importlib.util.spec_from_loader("ah", loader)
m = importlib.util.module_from_spec(spec)
loader.exec_module(m)
assert m.safe_names(sys.argv[2]) is False, "accepted ../ in tar"
assert m.safe_names(sys.argv[3]) is True, "refused a plain archive"
with zipfile.ZipFile(sys.argv[4], "w") as z:
    z.writestr("../escaped", "x")
assert m.safe_names(sys.argv[4]) is False, "accepted ../ in zip"
PYA

# ---- hypr-set: a command with an accent reaches the Lua config as UTF-8, not as an escape Lua cannot read
mkdir -p "$tmp/hs/home/.config/hypr" "$tmp/hs/bin"
printf '#!/usr/bin/env bash\necho ok\n' >"$tmp/hs/bin/hyprctl"
chmod +x "$tmp/hs/bin/hyprctl"
HOME="$tmp/hs/home" PATH="$tmp/hs/bin:$PATH" NIRI_SOCKET= HYPRLAND_INSTANCE_SIGNATURE= XDG_CURRENT_DESKTOP= \
  python3 "$root/bin/hypr-set" bind-add "SUPER + X" "notify-send café" >/dev/null 2>&1
hs="$tmp/hs/home/.config/hypr/rice-settings.lua"
grep -q 'café' "$hs" && ok "a bind command keeps its accent" || bad "the accent was escaped or lost"
grep -q '\\u00e9' "$hs" && bad "the Lua file has a \u escape" || ok "no \u escape in the Lua file"

bash -n "$root/install.sh" && ok "install.sh parses" || bad "install.sh syntax"
echo "# $n checks passed"
