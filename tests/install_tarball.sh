#!/usr/bin/env bash
# Exercises install.sh archive checks without touching the real home directory.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

make_payload() {
  local dir="$1"
  mkdir -p "$dir"
  printf '#!/bin/sh\necho dd_dotstore-test\n' > "$dir/dd_dotstore"
  chmod 0755 "$dir/dd_dotstore"
  printf 'version: 1\n' > "$dir/dd_dotstore_theme.yml"
}

add_icons() {
  local dir="$1"
  mkdir -p "$dir/icons/png/48" "$dir/icons/png/256" "$dir/icons/png/512"
  cp "$root/assets/icons/dd_dotstore.svg" "$dir/icons/dd_dotstore.svg"
  cp "$root/assets/icons/png/48/dd_dotstore.png" "$dir/icons/png/48/dd_dotstore.png"
  cp "$root/assets/icons/png/256/dd_dotstore.png" "$dir/icons/png/256/dd_dotstore.png"
  cp "$root/assets/icons/png/512/dd_dotstore.png" "$dir/icons/png/512/dd_dotstore.png"
}

expect_fail() {
  local needle="$1"
  shift
  if "$@" >"$tmp/out" 2>"$tmp/err"; then
    printf 'expected failure: %s\n' "$*" >&2
    exit 1
  fi
  if ! grep -q -- "$needle" "$tmp/err"; then
    printf 'missing %s in:\n' "$needle" >&2
    cat "$tmp/err" >&2
    exit 1
  fi
}

run_install() {
  env -u XDG_DATA_HOME XDG_CONFIG_HOME="$1" BINDIR="$2" "$root/install.sh" --tui --tarball "$3"
}

assert_launcher() {
  local desktop="$1"
  local binary="$2"
  test -f "$desktop"
  test ! -L "$desktop"
  test "$(stat -c %a "$desktop")" = "644"
  grep -q '^Type=Application$' "$desktop"
  grep -q '^Name=dd_dotstore$' "$desktop"
  grep -q '^Terminal=true$' "$desktop"
  grep -q '^StartupNotify=false$' "$desktop"
  grep -q '^Icon=dd_dotstore$' "$desktop"
  grep -F -q "Exec=\"${binary}\"" "$desktop"
  grep -F -q "TryExec=${binary}" "$desktop"
  if command -v desktop-file-validate >/dev/null 2>&1; then
    desktop-file-validate "$desktop"
  fi
}

icon_paths() {
  local share="$1"
  printf '%s\n' \
    "$share/icons/hicolor/48x48/apps/dd_dotstore.png" \
    "$share/icons/hicolor/256x256/apps/dd_dotstore.png" \
    "$share/icons/hicolor/512x512/apps/dd_dotstore.png" \
    "$share/icons/hicolor/scalable/apps/dd_dotstore.svg"
}

assert_icons() {
  local share="$1"
  local path
  while IFS= read -r path; do
    test -f "$path"
    test ! -L "$path"
    test "$(stat -c %a "$path")" = "644"
  done < <(icon_paths "$share")
  cmp -s "$root/assets/icons/png/48/dd_dotstore.png" "$share/icons/hicolor/48x48/apps/dd_dotstore.png"
  cmp -s "$root/assets/icons/png/256/dd_dotstore.png" "$share/icons/hicolor/256x256/apps/dd_dotstore.png"
  cmp -s "$root/assets/icons/png/512/dd_dotstore.png" "$share/icons/hicolor/512x512/apps/dd_dotstore.png"
  cmp -s "$root/assets/icons/dd_dotstore.svg" "$share/icons/hicolor/scalable/apps/dd_dotstore.svg"
}

assert_no_icons() {
  local share="$1"
  local path
  while IFS= read -r path; do
    test ! -e "$path"
  done < <(icon_paths "$share")
}

write_index_theme() {
  local root_hicolor="$1"
  mkdir -p "$root_hicolor"
  cat > "$root_hicolor/index.theme" <<'THEME'
[Icon Theme]
Name=Hicolor
Comment=Fallback icon theme
Directories=48x48/apps,256x256/apps,512x512/apps,scalable/apps
Hidden=true

[48x48/apps]
Size=48
Context=Applications
Type=Fixed

[256x256/apps]
Size=256
Context=Applications
Type=Fixed

[512x512/apps]
Size=512
Context=Applications
Type=Fixed

[scalable/apps]
Size=128
MaxSize=512
Context=Applications
Type=Scalable
THEME
}

make_payload "$tmp/stage"
tar -czf "$tmp/good.tar.gz" -C "$tmp/stage" dd_dotstore dd_dotstore_theme.yml

# Two-file tarball, run from the source tree: icons come from assets/icons.
run_install "$tmp/cfg" "$tmp/bin" "$tmp/good.tar.gz"
test -x "$tmp/bin/dd_dotstore"
test -f "$tmp/cfg/ldnddev/dd_dotstore_theme.yml"
grep -q 'version: 1' "$tmp/cfg/ldnddev/dd_dotstore_theme.yml"
"$tmp/bin/dd_dotstore" | grep -q 'dd_dotstore-test'
assert_launcher "$tmp/share/applications/dd_dotstore.desktop" "$tmp/bin/dd_dotstore"
assert_icons "$tmp/share"

env -u XDG_DATA_HOME XDG_CONFIG_HOME="$tmp/cfg" BINDIR="$tmp/bin" "$root/install.sh" --uninstall --both
test ! -e "$tmp/bin/dd_dotstore"
test -f "$tmp/cfg/ldnddev/dd_dotstore_theme.yml"
test ! -e "$tmp/share/applications/dd_dotstore.desktop"
assert_no_icons "$tmp/share"
env -u XDG_DATA_HOME XDG_CONFIG_HOME="$tmp/cfg" BINDIR="$tmp/bin" "$root/install.sh" --uninstall --both
assert_no_icons "$tmp/share"

env -u XDG_DATA_HOME -u BINDIR -u PREFIX \
  HOME="$tmp/home" \
  XDG_CONFIG_HOME="$tmp/home/.config" \
  "$root/install.sh" --tui --tarball "$tmp/good.tar.gz"
test -x "$tmp/home/.local/bin/dd_dotstore"
assert_launcher \
  "$tmp/home/.local/share/applications/dd_dotstore.desktop" \
  "$tmp/home/.local/bin/dd_dotstore"
assert_icons "$tmp/home/.local/share"
env -u XDG_DATA_HOME -u BINDIR -u PREFIX \
  HOME="$tmp/home" \
  XDG_CONFIG_HOME="$tmp/home/.config" \
  "$root/install.sh" --uninstall --both
test ! -e "$tmp/home/.local/bin/dd_dotstore"
test -f "$tmp/home/.config/ldnddev/dd_dotstore_theme.yml"
test ! -e "$tmp/home/.local/share/applications/dd_dotstore.desktop"
assert_no_icons "$tmp/home/.local/share"

env -u XDG_DATA_HOME -u BINDIR \
  HOME="$tmp/home-prefix" \
  PREFIX="$tmp/prefix" \
  XDG_CONFIG_HOME="$tmp/cfg-prefix" \
  "$root/install.sh" --tui --tarball "$tmp/good.tar.gz"
test -x "$tmp/prefix/bin/dd_dotstore"
assert_launcher \
  "$tmp/prefix/share/applications/dd_dotstore.desktop" \
  "$tmp/prefix/bin/dd_dotstore"
assert_icons "$tmp/prefix/share"
test ! -e "$tmp/home-prefix/.local/share/icons/hicolor/scalable/apps/dd_dotstore.svg"
env -u XDG_DATA_HOME -u BINDIR \
  HOME="$tmp/home-prefix" \
  PREFIX="$tmp/prefix" \
  XDG_CONFIG_HOME="$tmp/cfg-prefix" \
  "$root/install.sh" --uninstall --both
test ! -e "$tmp/prefix/bin/dd_dotstore"
test ! -e "$tmp/prefix/share/applications/dd_dotstore.desktop"
test -f "$tmp/cfg-prefix/ldnddev/dd_dotstore_theme.yml"
assert_no_icons "$tmp/prefix/share"

env -u BINDIR -u PREFIX \
  HOME="$tmp/home-xdg" \
  XDG_DATA_HOME="$tmp/xdg" \
  XDG_CONFIG_HOME="$tmp/cfg-xdg" \
  "$root/install.sh" --tui --tarball "$tmp/good.tar.gz"
test -x "$tmp/home-xdg/.local/bin/dd_dotstore"
test ! -e "$tmp/home-xdg/.local/share/applications/dd_dotstore.desktop"
test ! -e "$tmp/home-xdg/.local/share/icons/hicolor/scalable/apps/dd_dotstore.svg"
assert_launcher \
  "$tmp/xdg/applications/dd_dotstore.desktop" \
  "$tmp/home-xdg/.local/bin/dd_dotstore"
assert_icons "$tmp/xdg"
env -u BINDIR -u PREFIX \
  HOME="$tmp/home-xdg" \
  XDG_DATA_HOME="$tmp/xdg" \
  XDG_CONFIG_HOME="$tmp/cfg-xdg" \
  "$root/install.sh" --uninstall --both
test ! -e "$tmp/xdg/applications/dd_dotstore.desktop"
test ! -e "$tmp/home-xdg/.local/bin/dd_dotstore"
assert_no_icons "$tmp/xdg"

env -u XDG_DATA_HOME \
  XDG_CONFIG_HOME="$tmp/cfg-space" \
  BINDIR="$tmp/bin dir" \
  "$root/install.sh" --tui --tarball "$tmp/good.tar.gz"
assert_launcher "$tmp/share/applications/dd_dotstore.desktop" "$tmp/bin dir/dd_dotstore"
assert_icons "$tmp/share"
env -u XDG_DATA_HOME \
  XDG_CONFIG_HOME="$tmp/cfg-space" \
  BINDIR="$tmp/bin dir" \
  "$root/install.sh" --uninstall --both
test ! -e "$tmp/bin dir/dd_dotstore"
test ! -e "$tmp/share/applications/dd_dotstore.desktop"
assert_no_icons "$tmp/share"

odd="${tmp}/odd %\$dir"
env -u XDG_DATA_HOME \
  XDG_CONFIG_HOME="$tmp/cfg-odd" \
  BINDIR="$odd" \
  "$root/install.sh" --tui --tarball "$tmp/good.tar.gz"
test -f "$tmp/share/applications/dd_dotstore.desktop"
test "$(stat -c %a "$tmp/share/applications/dd_dotstore.desktop")" = "644"
grep -F -q 'Exec="'"${tmp}"'/odd %%\$dir/dd_dotstore"' \
  "$tmp/share/applications/dd_dotstore.desktop"
grep -F -q "TryExec=${odd}/dd_dotstore" \
  "$tmp/share/applications/dd_dotstore.desktop"
grep -q '^Icon=dd_dotstore$' "$tmp/share/applications/dd_dotstore.desktop"
if command -v desktop-file-validate >/dev/null 2>&1; then
  desktop-file-validate "$tmp/share/applications/dd_dotstore.desktop"
fi
assert_icons "$tmp/share"
env -u XDG_DATA_HOME \
  XDG_CONFIG_HOME="$tmp/cfg-odd" \
  BINDIR="$odd" \
  "$root/install.sh" --uninstall --both
test ! -e "${odd}/dd_dotstore"
test ! -e "$tmp/share/applications/dd_dotstore.desktop"
assert_no_icons "$tmp/share"

# Tarball that itself ships the icons, and a dest that already has index.theme.
# PREFIX puts launchers and icons under prefix-icons/share, not the shared $tmp/share.
make_payload "$tmp/stage-icons"
add_icons "$tmp/stage-icons"
tar -czf "$tmp/icons.tar.gz" -C "$tmp/stage-icons" dd_dotstore dd_dotstore_theme.yml icons
write_index_theme "$tmp/prefix-icons/share/icons/hicolor"
env -u XDG_DATA_HOME -u BINDIR HOME="$tmp/home-icons" PREFIX="$tmp/prefix-icons" \
  XDG_CONFIG_HOME="$tmp/cfg-icons" \
  "$root/install.sh" --tui --tarball "$tmp/icons.tar.gz"
assert_launcher "$tmp/prefix-icons/share/applications/dd_dotstore.desktop" "$tmp/prefix-icons/bin/dd_dotstore"
assert_icons "$tmp/prefix-icons/share"
test -f "$tmp/prefix-icons/share/icons/hicolor/index.theme"
# gtk-update-icon-cache should have been offered a valid index.theme.
if command -v gtk-update-icon-cache >/dev/null 2>&1; then
  test -f "$tmp/prefix-icons/share/icons/hicolor/icon-theme.cache"
fi
env -u XDG_DATA_HOME -u BINDIR HOME="$tmp/home-icons" PREFIX="$tmp/prefix-icons" \
  XDG_CONFIG_HOME="$tmp/cfg-icons" \
  "$root/install.sh" --uninstall --both
assert_no_icons "$tmp/prefix-icons/share"
test -f "$tmp/prefix-icons/share/icons/hicolor/index.theme"

# Uninstall of only the terminal keeps the shared icon when the GUI launcher remains.
run_install "$tmp/cfg-partial" "$tmp/bin-partial" "$tmp/good.tar.gz"
assert_icons "$tmp/share"
printf '%s\n' "[Desktop Entry]" > "$tmp/share/applications/dd_dotstore-gui.desktop"
printf '#!/bin/sh\n' > "$tmp/bin-partial/dd_dotstore-gui"
chmod 0755 "$tmp/bin-partial/dd_dotstore-gui"
env -u XDG_DATA_HOME XDG_CONFIG_HOME="$tmp/cfg-partial" BINDIR="$tmp/bin-partial" \
  "$root/install.sh" --uninstall --tui
test ! -e "$tmp/bin-partial/dd_dotstore"
test ! -e "$tmp/share/applications/dd_dotstore.desktop"
test -f "$tmp/share/applications/dd_dotstore-gui.desktop"
assert_icons "$tmp/share"
env -u XDG_DATA_HOME XDG_CONFIG_HOME="$tmp/cfg-partial" BINDIR="$tmp/bin-partial" \
  "$root/install.sh" --uninstall --gui
test ! -e "$tmp/share/applications/dd_dotstore-gui.desktop"
assert_no_icons "$tmp/share"

# curl-style: install.sh is not next to the assets, and the archive has no icons.
mkdir -p "$tmp/orphan"
cp "$root/install.sh" "$tmp/orphan/install.sh"
make_payload "$tmp/stage-orphan"
tar -czf "$tmp/orphan.tar.gz" -C "$tmp/stage-orphan" dd_dotstore dd_dotstore_theme.yml
if env -u XDG_DATA_HOME XDG_CONFIG_HOME="$tmp/cfg-orphan" BINDIR="$tmp/bin-orphan" \
  "$tmp/orphan/install.sh" --tui --tarball "$tmp/orphan.tar.gz" \
  >"$tmp/orphan-out" 2>"$tmp/orphan-err"; then
  :
else
  printf 'orphan install failed:\n' >&2
  cat "$tmp/orphan-err" >&2
  exit 1
fi
grep -q 'desktop icon files were not in this package' "$tmp/orphan-err"
assert_launcher "$tmp/share/applications/dd_dotstore.desktop" "$tmp/bin-orphan/dd_dotstore"
assert_no_icons "$tmp/share"
env -u XDG_DATA_HOME XDG_CONFIG_HOME="$tmp/cfg-orphan" BINDIR="$tmp/bin-orphan" \
  "$tmp/orphan/install.sh" --uninstall --both
test ! -e "$tmp/share/applications/dd_dotstore.desktop"

mkdir -p "$tmp/nest/subdir"
make_payload "$tmp/nest/subdir"
tar -czf "$tmp/nest.tar.gz" -C "$tmp/nest" subdir
expect_fail "not allowed" run_install "$tmp/cfg-nest" "$tmp/bin-nest" "$tmp/nest.tar.gz"
test ! -e "$tmp/bin-nest/dd_dotstore"

# Incomplete icon set is rejected.
make_payload "$tmp/stage-incomplete"
mkdir -p "$tmp/stage-incomplete/icons/png/48"
cp "$root/assets/icons/dd_dotstore.svg" "$tmp/stage-incomplete/icons/dd_dotstore.svg"
cp "$root/assets/icons/png/48/dd_dotstore.png" "$tmp/stage-incomplete/icons/png/48/dd_dotstore.png"
tar -czf "$tmp/incomplete.tar.gz" -C "$tmp/stage-incomplete" dd_dotstore dd_dotstore_theme.yml icons
expect_fail "incomplete icon set" run_install "$tmp/cfg-incomplete" "$tmp/bin-incomplete" "$tmp/incomplete.tar.gz"
test ! -e "$tmp/bin-incomplete/dd_dotstore"

# An unexpected file under icons/ is rejected.
make_payload "$tmp/stage-extra"
add_icons "$tmp/stage-extra"
printf 'nope\n' > "$tmp/stage-extra/icons/extra.txt"
tar -czf "$tmp/extra.tar.gz" -C "$tmp/stage-extra" dd_dotstore dd_dotstore_theme.yml icons
expect_fail "not allowed" run_install "$tmp/cfg-extra" "$tmp/bin-extra" "$tmp/extra.tar.gz"
test ! -e "$tmp/bin-extra/dd_dotstore"

python3 - "$tmp/slip.tar.gz" "$tmp/stage/dd_dotstore" "$tmp/stage/dd_dotstore_theme.yml" <<'PY'
import io, sys, tarfile
dest, binary, theme = sys.argv[1:]
with tarfile.open(dest, "w:gz") as tar:
    for name in ("../../escaped", "dd_dotstore", "dd_dotstore_theme.yml"):
        src = binary if name.endswith("dd_dotstore") else theme
        data = open(src, "rb").read()
        info = tarfile.TarInfo(name)
        info.size = len(data)
        tar.addfile(info, io.BytesIO(data))
PY
mkdir -p "$tmp/install-tmp"
expect_fail "not allowed" \
  env -u XDG_DATA_HOME TMPDIR="$tmp/install-tmp" XDG_CONFIG_HOME="$tmp/cfg-slip" BINDIR="$tmp/bin-slip" \
  "$root/install.sh" --tui --tarball "$tmp/slip.tar.gz"
test ! -e "$tmp/install-tmp/escaped"
test ! -e "$tmp/bin-slip/dd_dotstore"

# Path traversal under the icons/ prefix is also rejected.
python3 - "$tmp/slip-icon.tar.gz" "$tmp/stage/dd_dotstore" "$tmp/stage/dd_dotstore_theme.yml" <<'PY'
import io, sys, tarfile
dest, binary, theme = sys.argv[1:]
with tarfile.open(dest, "w:gz") as tar:
    for name, src in (
        ("dd_dotstore", binary),
        ("dd_dotstore_theme.yml", theme),
        ("icons/png/48/../../../../escaped", theme),
    ):
        data = open(src, "rb").read()
        info = tarfile.TarInfo(name)
        info.size = len(data)
        tar.addfile(info, io.BytesIO(data))
PY
expect_fail "not allowed" \
  env -u XDG_DATA_HOME TMPDIR="$tmp/install-tmp" XDG_CONFIG_HOME="$tmp/cfg-slip-icon" BINDIR="$tmp/bin-slip-icon" \
  "$root/install.sh" --tui --tarball "$tmp/slip-icon.tar.gz"
test ! -e "$tmp/install-tmp/escaped"
test ! -e "$tmp/bin-slip-icon/dd_dotstore"

python3 - "$tmp/link.tar.gz" "$tmp/sentinel" "$tmp/stage/dd_dotstore_theme.yml" <<'PY'
import io, sys, tarfile
dest, sentinel, theme = sys.argv[1:]
with tarfile.open(dest, "w:gz") as tar:
    info = tarfile.TarInfo("dd_dotstore")
    info.type = tarfile.SYMTYPE
    info.linkname = sentinel
    tar.addfile(info)
    data = open(theme, "rb").read()
    theme_info = tarfile.TarInfo("dd_dotstore_theme.yml")
    theme_info.size = len(data)
    tar.addfile(theme_info, io.BytesIO(data))
PY
printf 'ORIGINAL\n' > "$tmp/sentinel"
expect_fail "symlink" run_install "$tmp/cfg-link" "$tmp/bin-link" "$tmp/link.tar.gz"
test "$(cat "$tmp/sentinel")" = "ORIGINAL"
test ! -e "$tmp/bin-link/dd_dotstore"

python3 - "$tmp/hard.tar.gz" "$tmp/stage/dd_dotstore_theme.yml" <<'PY'
import io, sys, tarfile
dest, theme = sys.argv[1:]
with tarfile.open(dest, "w:gz") as tar:
    data = open(theme, "rb").read()
    info = tarfile.TarInfo("dd_dotstore_theme.yml")
    info.size = len(data)
    tar.addfile(info, io.BytesIO(data))
    link = tarfile.TarInfo("dd_dotstore")
    link.type = tarfile.LNKTYPE
    link.linkname = "dd_dotstore_theme.yml"
    tar.addfile(link)
PY
expect_fail "hard link" run_install "$tmp/cfg-hard" "$tmp/bin-hard" "$tmp/hard.tar.gz"

# An icon symlink in the archive is refused.
python3 - "$tmp/icon-link.tar.gz" "$tmp/stage/dd_dotstore" "$tmp/stage/dd_dotstore_theme.yml" "$tmp/sentinel" \
  "$root/assets/icons" <<'PY'
import io, os, sys, tarfile
dest, binary, theme, sentinel, icons = sys.argv[1:]
with tarfile.open(dest, "w:gz") as tar:
    for name, src in (("dd_dotstore", binary), ("dd_dotstore_theme.yml", theme)):
        data = open(src, "rb").read()
        info = tarfile.TarInfo(name)
        info.size = len(data)
        info.mode = 0o644 if name.endswith(".yml") else 0o755
        tar.addfile(info, io.BytesIO(data))
    # Parents are created on extract; skip directory members (mode 0 would block writes).
    link = tarfile.TarInfo("icons/dd_dotstore.svg")
    link.type = tarfile.SYMTYPE
    link.linkname = sentinel
    tar.addfile(link)
    for sz in ("48", "256", "512"):
        src = os.path.join(icons, "png", sz, "dd_dotstore.png")
        data = open(src, "rb").read()
        info = tarfile.TarInfo(f"icons/png/{sz}/dd_dotstore.png")
        info.size = len(data)
        info.mode = 0o644
        tar.addfile(info, io.BytesIO(data))
PY
printf 'ORIGINAL\n' > "$tmp/sentinel"
expect_fail "symlink" run_install "$tmp/cfg-icon-link" "$tmp/bin-icon-link" "$tmp/icon-link.tar.gz"
test "$(cat "$tmp/sentinel")" = "ORIGINAL"
test ! -e "$tmp/bin-icon-link/dd_dotstore"

target="$("$root/install.sh" --print-target)"
url="$("$root/install.sh" --print-url --tag v1.2.3)"
test "$url" = "https://github.com/ldnddev/dd_dotstore/releases/download/v1.2.3/dd_dotstore-v1.2.3-${target}.tar.gz"

expect_fail "invalid release tag" "$root/install.sh" --print-url --tag '../evil'
expect_fail "REPO must look like owner/name" env REPO='owner/name/extra' "$root/install.sh" --print-url --tag v1.2.3

printf 'install.sh tarball checks passed\n'
