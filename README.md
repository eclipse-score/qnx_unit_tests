## QNX Unit Tests

Standalone Bazel module for running C++ and Rust unit tests on QNX 8 (x86_64 and aarch64), inside QEMU micro-virtual machines or on a real board.

### Directory Structure

```
qnx_unit_tests/
├── .bazelrc                # Bazel config (host + qnx-x86_64/aarch64 cross-compilation)
├── .bazelversion           # Pinned Bazel version (8.8.2)
├── MODULE.bazel            # Bzlmod dependencies (QCC, Ferrocene, IFS, googletest)
├── BUILD                   # Copyright checker and formatting targets
├── defs.bzl                # Public API (cc_test_qnx, rust_test_qnx)
├── src/
│   ├── test_qnx.bzl            # Core macro wrapping cc_test/rust_test for QNX microvm execution
│   ├── runfiles_manifest.bzl   # Bazel rule to list runfiles (for --run_under mode)
│   ├── x86_64_qnx8/            # x86_64 QNX 8 specific files
│   │   ├── init.build.template
│   │   ├── run_qemu.sh
│   │   ├── run_qemu_shell.sh
│   │   ├── run_under_qnx.sh
│   │   ├── startup.sh
│   │   └── tools.build
│   ├── arm64_qnx8/             # aarch64 QNX 8 specific files
│   │   ├── init.build.template
│   │   ├── run_qemu.sh
│   │   ├── run_qemu_shell.sh
│   │   ├── run_under_qnx.sh
│   │   ├── startup.sh
│   │   └── tools.build
│   └── common/                 # Shared scripts and drivers
│       ├── hw_common.sh
│       ├── prepare_test.sh
│       ├── qemu_common.sh
│       ├── run_test.sh
│       ├── run_test_hw.sh
│       └── virtio9p/           # 9P2000.L resource manager for host-guest file sharing
├── third_party/
│   └── BUILD               # Stubs for QNX system libraries (libslog2, libpci)
├── examples/               # Standalone Bazel module demonstrating external usage
│   └── MODULE.bazel
└── test/                   # Example tests
    ├── BUILD
    ├── data.txt
    ├── main.cpp             # C++ (GTest) example
    └── main_rust.rs         # Rust example
```

### Prerequisites

- Bazel 8.8.2 (via Bazelisk)
- QEMU (`qemu-system-x86_64` and/or `qemu-system-aarch64`)
- KVM access (optional, but strongly recommended for performance)
- QNX SDP: see the [QNX toolchain setup guide](https://github.com/eclipse-score/bazel_cpp_toolchains/blob/main/docs/integration.md#configure-qnx-toolchains) and [Building with a Local QNX SDP](#building-with-a-local-qnx-sdp)

#### Building with a Local QNX SDP

The prebuilt QNX SDP archive is stored in the private [`eclipse-score/qnx_sdp_pkg`](https://github.com/eclipse-score/qnx_sdp_pkg) repository.
If you do not have read access to that repository, build the SDP locally with [`eclipse-score/qnx_sdp`](https://github.com/eclipse-score/qnx_sdp) and redirect Bazel with `--override_repository`.

Before you begin, set up your myQNX credentials and activate a QNX license by following the [`score_qnx_sdp` configuration guide](https://github.com/eclipse-score/qnx_sdp/blob/main/docs/configure.md).
Make sure the activated license file is available at `/opt/score_qnx/license/licenses` (copy or symlink it from `~/.qnx/license/licenses` if QNX Software Center stored it there).

To build and configure a local QNX SDP matching the version declared in `MODULE.bazel`:

1. Clone [`eclipse-score/qnx_sdp`](https://github.com/eclipse-score/qnx_sdp) and build and copy the SDP to a directory outside that workspace:

   ```bash
   git clone https://github.com/eclipse-score/qnx_sdp.git
   cd qnx_sdp
   bazel run //:copy_qnx_sdp_<XYZ> -- <SDP_DIRECTORY>
   ```

   Replace `<XYZ>` with the `sdp_version` declared in `MODULE.bazel` without dots, and `<SDP_DIRECTORY>` with an absolute path to a new or empty directory (for example, `/opt/qnx_sdp` or `$HOME/qnx_sdp`).
   Pass `--force` before `<SDP_DIRECTORY>` to overwrite an existing directory.
   If you are behind an HTTP/HTTPS proxy, see [Build behind an HTTP/HTTPS proxy](https://github.com/eclipse-score/qnx_sdp/blob/main/docs/build.md#build-behind-an-httphttps-proxy).

2. Add the override to `user.bazelrc` in the root of your `qnx_unit_tests` checkout (or to `~/.bazelrc` to apply it across repositories):

   ```text
   common --override_repository=score_bazel_cpp_toolchains++gcc+<SDP_PKG_REPO>=<SDP_DIRECTORY>
   ```

   Replace `<SDP_PKG_REPO>` with the `qnx_sdp_*_pkg` repository imported in `MODULE.bazel`, and `<SDP_DIRECTORY>` with the absolute path from step 1.
   This override applies to both x86_64 and AArch64 QNX builds and tests.

For more details on local SDP overrides, see [Use a locally built SDP](https://github.com/eclipse-score/bazel_cpp_toolchains/blob/main/docs/integration.md#use-a-locally-built-sdp).

### How It Works

The `test_qnx` macro (and its aliases `cc_test_qnx` / `rust_test_qnx`) wraps a standard `cc_test` or `rust_test` target for execution inside a QEMU microvm running QNX:

1. The test binary and its runfiles are packaged into a tar archive
2. An IFS boot image is built containing the QNX kernel, startup scripts, and the virtio-9p driver
3. QEMU boots the IFS image, mounts the test archive via virtio-9p, and executes the test
4. Test results (XML, coverage) are extracted from the shared directory after execution

### Bazel Configuration

The `.bazelrc` file includes QNX-specific configs (`qnx-x86_64`, `qnx-aarch64`) that enable the necessary toolchains and flags. Of particular importance is the `--experimental_retain_test_configuration_across_testonly` flag, which is required for proper test extraction:

**Why this flag is needed:**

The `test_qnx` macro uses helper rules (`_get_test_and_data`, `_get_so_libs`) that are marked as `testonly` and depend on `cc_test` targets. Without this flag, Bazel's `trim_test_configuration` automatically strips test configuration options from these dependencies, causing the same test target to be analyzed in multiple configurations:

- One configuration with full test options (for the main test suite)
- Another configuration with test options stripped (for the helper rules)

Both configurations try to produce identical output files (e.g., `.pic.o` object files), creating a conflict and failing the build.

By setting `--experimental_retain_test_configuration_across_testonly`, we preserve the test configuration across `testonly` rule boundaries, ensuring all analyses of the same test target use the same configuration. This is a targeted fix that only affects testonly targets and has no correctness impact.

### Usage

Add a test target and wrap it with the corresponding QNX macro (see `test/BUILD`):

**C++ (GTest)**

```python
load("@rules_cc//cc:defs.bzl", "cc_test")
load("@score_qnx_unit_tests//:defs.bzl", "cc_test_qnx")

cc_test(
    name = "main_cpp",
    srcs = ["main.cpp"],
    deps = [
        "@googletest//:gtest",
        "@googletest//:gtest_main",
    ],
)

cc_test_qnx(
    name = "main_cpp_qnx",
    cc_test = ":main_cpp",
)
```

**Rust**

```python
load("@rules_rust//rust:defs.bzl", "rust_test")
load("@score_qnx_unit_tests//:defs.bzl", "rust_test_qnx")

rust_test(
    name = "main_rust",
    srcs = ["main_rust.rs"],
)

rust_test_qnx(
    name = "main_rust_qnx",
    rust_test = ":main_rust",
)
```

Run the test:

```shell
# x86_64
bazel test --config=qnx-x86_64 //test:main_cpp_qnx

# aarch64
bazel test --config=qnx-aarch64 //test:main_cpp_qnx
```

Stream test output (useful for debugging):

```shell
bazel test --config=qnx-x86_64 //test:main_cpp_qnx --test_output=streamed
```

### Run-Under Mode

As an alternative to the `cc_test_qnx` / `rust_test_qnx` wrappers, you can run
existing `cc_test` or `rust_test` targets directly on QNX using the `--run_under`
configs. This packages and boots the test on-the-fly without requiring a wrapper
target:

```shell
# x86_64
bazel test --config=run-under-qnx-x86_64 //test:main_cpp

# aarch64
bazel test --config=run-under-qnx-aarch64 //test:main_cpp
```

This mode runs all C++ and Rust test targets (no tag filter).

### Running on Real Hardware

Add `--config=qnx-hw` to run the same targets on a board over SSH instead of in QEMU.
It works with the `*_qnx` targets and with run-under mode:

```shell
bazel test --config=qnx-aarch64 --config=qnx-hw //test:main_cpp_qnx
bazel test --config=run-under-qnx-aarch64 --config=qnx-hw //test:main_cpp
```

Describe the target with these variables:

| Variable | Required | Description |
| --- | --- | --- |
| `QNX_TARGET_HOST` | yes | Address of the board, or a `Host` alias from `~/.ssh/config` |
| `QNX_TARGET_DIR` | yes | Absolute path of an existing, writable directory on the board. It must be on a real filesystem: `/tmp` is often a link to `/dev/shmem`, which has no directories |
| `QNX_TARGET_USER` | no | Login user. Default: the one from the SSH config |
| `QNX_TARGET_PASSWORD` | no | Login password. Needs `sshpass` on the host. Leave it unset for key-based or passwordless login |

Export them in the shell, or keep them in the git-ignored `user.bazelrc`:

```text
test:qnx-hw --test_env=QNX_TARGET_HOST=192.168.2.1
test:qnx-hw --test_env=QNX_TARGET_USER=root
test:qnx-hw --test_env=QNX_TARGET_DIR=/data/tmp
```

For another SSH port, a key file or a board behind a jump host, define an alias in `~/.ssh/config` and use it as `QNX_TARGET_HOST`:

```text
Host my-board
  HostName 192.168.2.1
  User root
  ProxyJump lab-pc
```

If your key is only in an SSH agent, add `--test_env=SSH_AUTH_SOCK`.

Each test gets its own directory `qnx_ut.<uuid>` below `QNX_TARGET_DIR`.
The launcher deploys the test there, runs it, fetches `test.xml` and coverage, and removes the directory.
It also stops the test and removes the directory after a timeout or Ctrl-C.

Mind these differences from QEMU:

- The board keeps its state between tests, for example shared memory, message queues and daemons that a test starts in their own session. Other child processes are killed when the test ends.
- Tests of one Bazel invocation run one at a time. Nothing stops a second invocation from using the same board.
- A board can be slower than the default test timeout allows. Raise it with `--test_timeout`.

Other repositories need the `qnx-hw` config from this repository's `.bazelrc` in their own.

### Shell Mode

Launch an interactive QNX shell inside the microvm:

```shell
# x86_64
bazel run --config=qnx-x86_64 //test:main_cpp_qnx_shell

# aarch64
bazel run --config=qnx-aarch64 //test:main_cpp_qnx_shell
```

The test binary is available at `/opt/tests/cc_test_qnx`. Before running it,
execute the preparation script to set up the environment (runfiles, libraries,
gtest filters):

```shell
. /proc/boot/prepare_test.sh
/persistent/unit_tests/cc_test_qnx
```

### Debugging

The shell mode supports remote debugging via GDB. Specify a debug port:

```shell
bazel run -c dbg --config=qnx-x86_64 //test:main_cpp_qnx_shell -- --debug-port 38080
```

Inside the QNX shell, run the prepare script before starting the debugger to set up
runfiles, libraries, and environment variables:

```shell
. /proc/boot/prepare_test.sh
```

Then connect from the host. Note that the CWD must be set to `/persistent/unit_tests`
since the prepare script copies the binary and its runfiles there:

```shell
ntox86_64-gdb \
    -ex "target qnx 127.0.0.1:38080" \
    -ex "set nto-cwd /persistent/unit_tests" \
    -ex "set nto-executable /persistent/unit_tests/cc_test_qnx" \
    <path-to-debug-binary-in-bazel-bin>
```

### Excluding Tests

The `cc_test_qnx` and `test_qnx` macros support filtering out specific test cases (gtest only):

```python
cc_test_qnx(
    name = "main_cpp_qnx",
    cc_test = ":main_cpp",
    excluded_tests_filter = [
        "FooTest.Test1",     # Skip a single test
        "BarTest.*",         # Skip an entire suite
    ],
)
```

### Passing Test Args

The `cc_test_qnx`, `rust_test_qnx` and `test_qnx` macros take `args`.
The test binary in the guest gets them, followed by any `--test_arg`.
The wrapper does not forward the args of the wrapped test target.
Set them on the wrapper too:

```python
rust_test_qnx(
    name = "main_rust_qnx",
    args = ["--test-threads=1"],
    rust_test = ":main_rust",
)
```

```shell
bazel test --config=qnx-x86_64 //test:main_cpp_qnx --test_arg=--gtest_repeat=2
```

The `--config=run-under-qnx-*` mode forwards the target args and `--test_arg`.

### Environment Variables

| Variable | Default | Description |
|---|---|---|
| `DISABLE_KVM` | `0` | Set to `1` to disable KVM acceleration |
| `QEMU_CPU` | aarch64: `max`. x86_64 with KVM: vendor-detected (`Icelake-Server` on Intel hosts, `EPYC-Milan` on AMD, `host` otherwise). x86_64 without KVM (`DISABLE_KVM=1` or no `/dev/kvm`), and cross-arch emulation (e.g. an aarch64 host running x86_64-qnx): always `max`, since KVM and host-vendor matching don't apply | QEMU CPU model (e.g. `Cascadelake-Server-v5`) |
| `QEMU_BUFFER_OUTPUT` | `0` | Set to `1` to redirect test output to the guest RAM disk for speed (logs still visible via host cat). Default streams live over serial. Must be forwarded via `QNX_FORWARD_ENV`. |
| `FSDEV_PATH` | (auto) | Override the virtio-9p shared directory path |

For tests, pass via `--test_env`:

```shell
bazel test --config=qnx-x86_64 //test:main_cpp_qnx --test_env=DISABLE_KVM=1
bazel test --config=qnx-x86_64 //test:main_cpp_qnx --test_env=QEMU_CPU=Cascadelake-Server-v5
```

For shell runs, set directly:

```shell
DISABLE_KVM=1 bazel run --config=qnx-x86_64 //test:main_cpp_qnx_shell
```

### Forwarding Host Environment Variables

By default the guest VM does not inherit the host environment. To make specific
host variables visible to the test process inside the guest, list their names
(comma-separated) in `QNX_FORWARD_ENV`. The launcher writes the named
variables to `cc_test_qnx_env.sh`, a fragment of shell-escaped `export`
assignments that `prepare_test.sh` sources inside the guest. Values, including
spaces, shell metacharacters, and trailing newlines, are preserved. Names listed in
`QNX_FORWARD_ENV` that are unset on the host are skipped. This works in both
the normal `cc_test_qnx` path and the `--config=run-under-qnx-*` mode.

```shell
bazel test --config=run-under-qnx-x86_64 //test:main_cpp \
    --test_env=QNX_FORWARD_ENV=MY_VAR,OTHER_VAR \
    --test_env=MY_VAR=hello \
    --test_env=OTHER_VAR=world
```

### Dependencies

This project uses the [Eclipse SCORE](https://github.com/eclipse-score) Bazel ecosystem:

| Module | Purpose |
|---|---|
| `score_bazel_cpp_toolchains` | QCC cross-compiler for QNX SDP |
| `score_toolchains_rust` | Ferrocene Rust toolchain for QNX |
| `score_rules_imagefs` | QNX IFS image generation (`qnx_ifs` rule) |
| `score_bazel_platforms` | Platform definitions and config_settings for QNX |
| `googletest` | Google Test framework |
| `rules_rust` | Rust build rules |
