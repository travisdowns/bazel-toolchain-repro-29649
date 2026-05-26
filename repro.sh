#!/bin/bash
# Reproduces the toolchains_llvm "could not find clang" failure using the
# checked-in workspace in this directory.
#
# On Bazel 9.x with both --output_user_root and --repository_cache set,
# the first C++ compile action fails with "could not find clang" even
# though the LLVM toolchain is fully materialized on disk by the time
# the action runs.
#
# We've tested several "recovery" strategies after the failure (retry,
# bazel shutdown, bazel clean, bazel clean --expunge, bazel fetch of the
# toolchain repo, manual rm of external/) - none of them allow the next
# build to succeed in the same output_user_root.
#
# Usage:
#   ./repro.sh [extra bazel args...]   # runs the single failing build,
#                                      # forwarding any extra args to bazel
#   ./repro.sh clean                   # remove the test output_user_root +
#                                      # repository_cache
set -uo pipefail

cd "$(dirname "$0")" || exit 2

BAZEL="${BAZEL:-bazel}"
# Random suffix so concurrent invocations don't collide.
SUFFIX="${SUFFIX:-$(date +%s)-$$-$RANDOM}"
WORKROOT="${WORKROOT:-/tmp/bazel-toolchain-repro-root-$SUFFIX}"
REPOCACHE="${REPOCACHE:-/tmp/bazel-toolchain-repro-repocache-$SUFFIX}"
TARGET="${TARGET:-//:repro}"

dump_tc_state() {
  local tc
  tc=$(find -L "$WORKROOT" -mindepth 3 -maxdepth 3 \
         -name 'toolchains_llvm++llvm+*_toolchain_llvm' \
         -type d 2>/dev/null | head -1)
  if [[ -z $tc ]]; then
    echo "  toolchain repo dir: ABSENT"
    return
  fi
  printf "  toolchain repo dir: %s\n" "$tc"
  printf "  files=%-3d symlinks=%-3d size=%s\n" \
    "$(find -L "$tc" -type f 2>/dev/null | wc -l)" \
    "$(find "$tc" -type l 2>/dev/null | wc -l)" \
    "$(du -shL "$tc" 2>/dev/null | cut -f1)"
  # `clang` and whatever its symlink target is (clang-NN, varies by LLVM version)
  for f in "$tc"/bin/clang "$tc"/bin/clang-[0-9]*; do
    [[ -e $f || -L $f ]] || continue
    local rel="${f#$tc/}"
    if [[ -L $f ]]; then
      printf "  %-15s -> %s\n" "$rel" "$(readlink "$f")"
    else
      printf "  %-15s (regular file, %s bytes)\n" "$rel" "$(stat -c %s "$f")"
    fi
  done
}

clean() {
  echo "shutting down bazel server + removing $WORKROOT and $REPOCACHE"
  "$BAZEL" --output_user_root="$WORKROOT" shutdown 2>/dev/null || true
  rm -rf "$WORKROOT" "$REPOCACHE"
}

if [[ ${1:-} == "clean" ]]; then
  clean
  exit 0
fi

# Always clean up this run's WORKROOT/REPOCACHE (and shut down the bazel
# server) on exit, success or failure.
trap clean EXIT

echo "=== fresh state ==="
echo "  WORKROOT  = $WORKROOT"
echo "  REPOCACHE = $REPOCACHE"
rm -rf "$WORKROOT" "$REPOCACHE"

echo
echo "============================================================"
echo "bazel build $TARGET (expected to FAIL with 'could not find clang')"
echo "============================================================"
cmd=("$BAZEL" --output_user_root="$WORKROOT" build --repository_cache="$REPOCACHE" "$@" "$TARGET")
echo "+ ${cmd[*]}"
start_ts=$(date +%s)
"${cmd[@]}" 2>&1 | grep -E '(ERROR|FAILED|Build (completed|did NOT)|^Target|processes:)' | tail -10
rc="${PIPESTATUS[0]}"
elapsed=$(( $(date +%s) - start_ts ))

echo
echo "  exit: $rc  elapsed: ${elapsed}s"
echo "  --- on-disk toolchain state after build ---"
dump_tc_state

echo
if [[ $rc -ne 0 ]]; then
  echo "REPRODUCED — build failed."
  exit 0
else
  echo "DID NOT REPRODUCE — build unexpectedly succeeded."
  exit 1
fi
