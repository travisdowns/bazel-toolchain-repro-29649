# Bazel `toolchains_llvm` first-build "could not find clang"

Minimal reproducer for a Bazel 9 regression. A fresh `bazel build` fails with:

```
ERROR: could not find clang; PWD="/proc/self/cwd"; PATH="/bin:/usr/bin:/usr/local/bin";
toolchain_path_prefix=external/toolchains_llvm++llvm+llvm_toolchain_llvm/.
```

once `--output_user_root` and `--repository_cache` are both set.

The failure is sticky. It survives `bazel shutdown`, `bazel clean`,
`bazel clean --expunge`, `rm -rf $output_user_root/*/external`, and even
`bazel fetch @@toolchains_llvm++llvm+llvm_toolchain_llvm//...` (which
successfully populates the full toolchain on disk).

## 30-second repro

```bash
git clone <this-repo> && cd bazel-toolchain-repro
./repro.sh
```

Or directly:

```bash
bazel --output_user_root=$(mktemp -d) build --repository_cache=$(mktemp -d) //:repro
```

`--repository_cache` is required to trigger the bug. Omit it and the
same build passes.

## Run in a container

```bash
docker build -t bazel-toolchain-repro .
docker run --rm bazel-toolchain-repro
```

Base image defaults to `ubuntu:24.04`. Override with
`--build-arg BASE_IMAGE=debian:12` for a different distro.

## Triggering conditions

- Bazel **9.0.0 or later**. 8.7.0 and earlier pass.
- Both `--output_user_root` and `--repository_cache` set. Either flag
  alone passes.
- Reproduces with upstream `toolchains_llvm` 1.7.0 from BCR and the
  default LLVM 19.1.7 toolchain fetch. No third-party deps in the
  workspace.

Patching `toolchain/cc_wrapper.sh.tpl` to `sleep 10` before the
`[[ -f bin/clang ]]` check does not help: the symlink is still absent.

## Files

- `MODULE.bazel` declares `toolchains_llvm` + LLVM 19.1.7
- `BUILD.bazel` declares one `cc_binary //:repro` from `main.cc`
- `.bazelversion` pins Bazel 9.1.0
- `.bazelrc` is intentionally empty
- `repro.sh` runs the cold-build / retry sequence with on-disk diagnostics
- `Dockerfile` bundles the workspace + bazelisk and runs `repro.sh`
  (configurable base image via `BASE_IMAGE` ARG)
