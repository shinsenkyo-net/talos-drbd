#!/usr/bin/env bash
# Adds our patches to Sidero's drbd-pkg in a checkout of siderolabs/pkgs.
#
#   scripts/patch-pkgs.sh <pkgs checkout>
#
# drbd-pkg unpacks LINBIT's release tarball in its first `prepare` step. We add a
# step right after the unpack that applies patches/*.patch (no fuzz: a patch that
# does not apply exactly fails the build) and appends the applied upstream commits
# to the build tag, so /proc/drbd and `modinfo` show what the module carries:
#
#   GIT-hash: b85d6fd4… +a19a3b38
#
# The version stays the release's (9.3.5): LINSTOR reads it.
set -euo pipefail

pkgs=${1:?usage: $0 <pkgs checkout>}
here=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
yaml=$pkgs/drbd/pkg.yaml
anchor='tar -xzf drbd.tar.gz --strip-components=1'

[ -f "$yaml" ] || { echo "no $yaml" >&2; exit 1; }
[ "$(grep -cF "$anchor" "$yaml")" = 1 ] || { echo "anchor not found exactly once in $yaml: $anchor" >&2; exit 1; }

mkdir -p "$pkgs/drbd/patches"
cp "$here"/patches/*.patch "$pkgs/drbd/patches/"

# upstream commit ids, from the "From <sha>" line of each patch
tags=$(for p in "$here"/patches/*.patch; do sed -n '1s/^From \([0-9a-f]\{8\}\).*/+\1/p' "$p"; done | tr '\n' ' ' | sed 's/ $//')
[ -n "$tags" ] || { echo "no upstream commit ids in patches/" >&2; exit 1; }

awk -v anchor="$anchor" -v tags="$tags" '
  { print }
  index($0, anchor) {
    ind = $0; sub(/[^ ].*$/, "", ind)          # indentation of the script body
    step = substr(ind, 1, length(ind) - 2)     # the "- |" of the list item
    print step "- |"
    print ind "for p in /pkg/patches/*.patch; do"
    print ind "  echo \"applying $(basename \"$p\")\""
    print ind "  patch -p1 --forward --fuzz=0 < \"$p\""
    print ind "done"
    print ind "echo \"$(cat drbd/.drbd_git_revision) " tags "\" > drbd/.drbd_git_revision"
    print ind "cat drbd/.drbd_git_revision"
  }' "$yaml" > "$yaml.new"
mv "$yaml.new" "$yaml"

echo "patched $yaml:"
grep -n -A7 -F "$anchor" "$yaml"
