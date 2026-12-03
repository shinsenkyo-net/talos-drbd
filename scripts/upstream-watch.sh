#!/usr/bin/env bash
# Is our DRBD patch upstream yet? Run weekly by .github/workflows/upstream-watch.yml;
# runs locally too (needs `gh`, logged in).
#
#   scripts/upstream-watch.sh            report
#   scripts/upstream-watch.sh --issue    also open an issue per new finding (CI)
#
# Two findings, each opened once as an issue in this repository:
#   1. a LINBIT release (drbd-X.Y.Z tag newer than BASE) contains the fix;
#   2. a Talos release ships a DRBD that contains it: time to go back to the
#      official siderolabs/drbd extension and drop this repository's builds.
#
# "Contains the fix" is read from the release's source, not from git ancestry:
# LINBIT fixed it on drbd-9.2 and merged it into master, and the 9.3 tags are
# not descendants of either. The check: w_resync_timer() in drbd/drbd_sender.c
# calls drbd_last_resync_request(), which is what a19a3b38 adds.
set -euo pipefail

BASE=${BASE:-9.3.5}               # the DRBD we patch
FIX=${FIX:-a19a3b38}
REPO=${GITHUB_REPOSITORY:-shinsenkyo-net/talos-drbd}
issue=0; [ "${1:-}" = "--issue" ] && issue=1

raw() { gh api -H 'Accept: application/vnd.github.raw' "$1"; }

has_fix() {  # <LINBIT ref>
  local src fn
  src=$(raw "repos/LINBIT/drbd/contents/drbd/drbd_sender.c?ref=$1")
  fn=$(awk '/^int w_resync_timer\(/{f=1} f{print} f && /^}/{exit}' <<<"$src")
  [ -n "$fn" ] || { echo "w_resync_timer() not found in drbd-sender.c at $1" >&2; exit 1; }
  grep -qF 'drbd_last_resync_request(' <<<"$fn"
}

newer() { [ "$1" != "$2" ] && [ "$(printf '%s\n%s\n' "$1" "$2" | sort -V | tail -1)" = "$1" ]; }  # $1 > $2

open_issue() {  # <title> <body>
  echo "FINDING: $1"
  [ $issue = 1 ] || return 0
  if gh issue list -R "$REPO" --state all --limit 200 --json title --jq '.[].title' | grep -qxF "$1"; then
    echo "  (issue already exists)"
  else
    gh issue create -R "$REPO" --title "$1" --body "$2"
  fi
}

# sanity: the check must see the fix where we know it is, and miss it where we know it isn't
has_fix "$FIX" || { echo "check is broken: no fix found in $FIX itself" >&2; exit 1; }
! has_fix "drbd-$BASE" || { echo "check is broken: drbd-$BASE already 'has' the fix" >&2; exit 1; }

# 1. LINBIT releases
fixed=
for v in $(gh api --paginate repos/LINBIT/drbd/tags --jq '.[].name' \
             | sed -n 's/^drbd-\([0-9]*\.[0-9]*\.[0-9]*\)$/\1/p' | sort -V); do
  newer "$v" "$BASE" || continue
  if has_fix "drbd-$v"; then fixed=$v; break; fi
  echo "drbd-$v: released, without the fix"
done

if [ -z "$fixed" ]; then
  echo "no LINBIT release newer than $BASE contains $FIX yet"
  exit 0
fi
echo "drbd-$fixed: first release with the fix"
open_issue "LINBIT released drbd-$fixed with the resync-discard fix ($FIX)" \
"[drbd-$fixed](https://github.com/LINBIT/drbd/releases/tag/drbd-$fixed) contains LINBIT $FIX
(\`w_resync_timer()\` calls \`drbd_last_resync_request()\`).

Nothing to do yet: the nodes take DRBD from the Talos \`drbd\` extension, so this
matters once a Talos release ships drbd >= $fixed. This watcher opens a second
issue when that happens."

# 2. Talos releases whose pkgs pin a DRBD with the fix
for t in $(gh api 'repos/siderolabs/talos/releases?per_page=30' \
             --jq '.[] | select(.prerelease | not) | .tag_name' | sort -V); do
  pin=$(raw "repos/siderolabs/talos/contents/pkg/machinery/gendata/data/pkgs?ref=$t" 2>/dev/null | tr -d '[:space:]') || continue
  rev=${pin##*-g}; [ "$rev" != "$pin" ] || rev=$pin       # v1.13.0-83-g6558de8 -> 6558de8; a plain tag stays
  dv=$(raw "repos/siderolabs/pkgs/contents/Pkgfile?ref=$rev" 2>/dev/null | sed -n 's/^ *drbd_version: *//p' | head -1)
  [ -n "$dv" ] || { echo "$t: no drbd_version in pkgs $pin"; continue; }
  if [ "$dv" = "$fixed" ] || newer "$dv" "$fixed"; then
    echo "$t: DRBD $dv (pkgs $pin): has the fix"
    open_issue "Talos $t ships DRBD $dv with the fix: go back to the official drbd extension" \
"Talos [$t](https://github.com/siderolabs/talos/releases/tag/$t) pins pkgs \`$pin\`,
whose DRBD is $dv; LINBIT's fix $FIX is in DRBD >= $fixed.

Switch back (runbook \`talos-local-cluster/DRBD_PATCH.md\` in the talos workspace, *Going back to upstream*):

1. Upgrade the storage nodes to $t with the **factory** installers (zig, blink,
   wtr) and a tenma installer built with the official \`drbd\` extension
   (\`talos-gpu-unlock\`: put \`drbd\` back into \`TENMA_EXTENSIONS\`, drop \`DRBD_EXTENSION\`).
2. Check \`/proc/drbd\` on each: version $dv, no \`+$FIX\` after the GIT-hash.
3. Put the factory images back into the nodes' \`machine.install.image\`.
4. Archive this repository."
    break
  fi
  echo "$t: DRBD $dv"
done
