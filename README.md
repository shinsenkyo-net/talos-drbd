# talos-drbd

[DRBD](https://github.com/LINBIT/drbd) for [Talos Linux](https://www.talos.dev/) with
upstream fixes that are not in a LINBIT release yet, as a Talos system extension
and node installers. **Temporary by design**: once Talos ships a DRBD that
contains the fixes, the nodes go back to the official `siderolabs/drbd` extension
and this repository is archived.

## What it carries

| Patch | Upstream | Fixes |
|---|---|---|
| [`0001`](patches/0001-drbd-submit-collected-resync-discards-when-a-sync-target-pauses.patch) | LINBIT [`a19a3b38`](https://github.com/LINBIT/drbd/commit/a19a3b38a3c1abd4ac18e6e244e457b8b5113aac) (2026-11-24, on `drbd-9.2` and `master`) | A sync target with several sync sources stalls for good when thin resync (`rs-discard-granularity`) has collected discards on a source that then pauses: one leg SyncTarget at rate 0, the other PausedSyncT (`resync-suspended:dependency`). |

The patch is upstream's commit, backported to drbd-9.3.5: the code change is the
same, only the hunk context differs.

## Build

[`build`](.github/workflows/build.yml) (run by hand) produces, for Talos v1.13.13 amd64:

| Image | What it is |
|---|---|
| `ghcr.io/shinsenkyo-net/drbd:<ver>` | System extension named `drbd`, a drop-in for `siderolabs/drbd` |
| `ghcr.io/shinsenkyo-net/{zig,blink,wtr,xe,sli,xcy01}-installer:<tag>` | Installers: each node's official extensions with this `drbd` in place of Sidero's; UKI without `module.sig_enforce` |

- The modules are built by bldr inside Sidero's `pkgs`, at the commit Talos
  v1.13.13 pins, from Sidero's own `drbd-pkg`. [`scripts/patch-pkgs.sh`](scripts/patch-pkgs.sh)
  adds one step to it: apply `patches/` with no fuzz, and append the upstream
  commit ids to the build tag. `/proc/drbd` then reads
  `GIT-hash: b85d6fd4… +a19a3b38`; the version stays `9.3.5`.
- The build compares the result with Sidero's `drbd` extension for that Talos
  release: the same files, vermagic, module versions and modversion CRCs, and a
  `drbd.ko` that differs.
- The modules are signed with the build's throwaway key, which the node does not
  trust, hence the installers drop `module.sig_enforce`.
- tenma's installer is built by
  [talos-gpu-unlock](https://github.com/shinsenkyo-net/talos-gpu-unlock), with this
  extension (`DRBD_EXTENSION`).

## Going back to upstream

[`upstream-watch`](.github/workflows/upstream-watch.yml) runs every Monday
([`scripts/upstream-watch.sh`](scripts/upstream-watch.sh)) and opens an issue:

1. when a LINBIT release contains the fix (read from the release's source:
   LINBIT's 9.3 tags do not descend from the branches the fix landed on);
2. when a Talos release ships a DRBD that contains it. The issue lists the steps
   back to the official extension.

## For a new Talos version

Before upgrading the nodes, check the watcher (`scripts/upstream-watch.sh`
locally): if the new Talos ships the fix, use the official installers instead.
Otherwise bump `TALOS`, `PKGS_REF` and `DRBD` in `build.yml` and the
compatibility in `extension/manifest.yaml.in`, check that `patches/` still
applies, and rebuild.

## License

GPL-2.0, as DRBD.
