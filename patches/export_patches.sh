#!/bin/bash
# Regenerates patches/*.patch from the working trees of the repositories.
#
# Each patch is the difference between the upstream revision the customizations are based on
# and the current working tree (committed or not). After rebasing onto a new upstream version,
# update the *_BASE revisions below.
#
# Patches are written by git itself (UTF-8, LF line endings): never redirect git output through
# PowerShell, which would produce UTF-16 files that `git apply` rejects.
set -euo pipefail
cd "$(dirname "$0")/.."

ROOT_BASE=0a089ba83fb3ad96b5d1d8a95805153b7a570b8f # upstream v6.6.9 / nova (2026-12-02)
MEDIALIB_BASE=30d779ebffe53b3ecb7f4073ff4c2cc05a3b07ee # upstream v6.6 (2026-12-02)
VIDEO_BASE=0dadd6e0656b3f52a5d6fe1e41c42bce1a64aded # upstream v6.6 / v6.6.9 (2026-12-02)
AVOS_BASE=ae2bd49a0265a4af1bcb5d96dea9444b85ee3d62 # upstream v6.6 (2026-12-02)

# export_patch <repository> <base> <patch file> <pathspec>...
export_patch() {
    local repo=$1 base=$2 out=$3
    shift 3
    # New files must be known to the index to appear in `git diff` (intent-to-add only: the
    # content is not staged).
    git -C "$repo" ls-files -z --others --exclude-standard -- "$@" | xargs -0 -r git -c core.safecrlf=false -C "$repo" add --intent-to-add --
    git -c core.safecrlf=false -C "$repo" diff --no-color --no-ext-diff --output="$PWD/$out" "$base" -- "$@"
    echo "$out: $(grep -c '^diff --git' "$out") files"
}

export_patch MediaLib        "$MEDIALIB_BASE" patches/01_medialib.patch        build.gradle src test
export_patch Video           "$VIDEO_BASE"    patches/02_video.patch           . ':(exclude).gradle' ':(exclude)build' ':(exclude).classpath' ':(exclude).project'
export_patch .               "$ROOT_BASE"     patches/03_root_core_mk.patch    core.mk
export_patch native/avos     "$AVOS_BASE"     patches/04_native_avos.patch     Source
