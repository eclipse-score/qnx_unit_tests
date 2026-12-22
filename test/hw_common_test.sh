#!/bin/bash

# *******************************************************************************
# Copyright (c) 2026 Contributors to the Eclipse Foundation
#
# See the NOTICE file(s) distributed with this work for additional
# information regarding copyright ownership.
#
# This program and the accompanying materials are made available under the
# terms of the Apache License Version 2.0 which is available at
# https://www.apache.org/licenses/LICENSE-2.0
#
# SPDX-License-Identifier: Apache-2.0
# *******************************************************************************

# Runs hw_run against a stub ssh that executes the remote command locally.

set -euo pipefail

COMMON_DIR="$(cd "$(dirname "$1")" && pwd)"
SRC_DIR="$(dirname "${COMMON_DIR}")"

fail() {
    echo "FAIL: $*" >&2
    cat "${scratch}/log" >&2 || true
    exit 1
}

scratch="$(mktemp -d)"
trap 'rm -rf "${scratch}"' EXIT
export scratch COMMON_DIR TMPDIR="${scratch}"

mkdir "${scratch}/bin" "${scratch}/board" "${scratch}/board/qnx_ut.other"
cat > "${scratch}/bin/ssh" <<'STUB'
#!/bin/bash
printf '%s\n' "$*" >> "${scratch}/ssh_argv"
[[ "${FAIL_SSH_ON:-}" == "" || "${!#}" != *"${FAIL_SSH_ON}"* ]] || exit 255
# Like the real one: the remote command outlives a killed client, but its stdin closes.
exec 3< <(exec cat)
relay=$!
setsid sh -c "${!#}" <&3 &
rc=0
wait $! || rc=$?
kill "${relay}" 2>/dev/null
exit "${rc}"
STUB
cat > "${scratch}/bin/sshpass" <<'STUB'
#!/bin/bash
[[ "$1" == "-e" ]] || exit 1
shift
printf '%s' "${SSHPASS}" > "${scratch}/sshpass_env"
exec "$@"
STUB
chmod +x "${scratch}/bin/ssh" "${scratch}/bin/sshpass"
export PATH="${scratch}/bin:${PATH}"

export QNX_TARGET_HOST=board QNX_TARGET_DIR="${scratch}/board" QNX_TARGET_USER=tester
export XML_OUTPUT_FILE="${scratch}/test.xml" TEST_UNDECLARED_OUTPUTS_DIR="${scratch}/outputs"
mkdir "${TEST_UNDECLARED_OUTPUTS_DIR}"

# Usage: run <test script body> [arg...]; sets rc, output goes to ${scratch}/log.
cat > "${scratch}/launch.sh" <<'LAUNCH'
set -euo pipefail
. "${COMMON_DIR}/qemu_common.sh"
. "${COMMON_DIR}/hw_common.sh"
body="$1"
shift
trap qemu_cleanup_fsdev EXIT
qemu_setup_fsdev
printf '#!/bin/sh\n%s\n' "${body}" > "${FSDEV_PATH}/cc_test_qnx"
echo "-Excluded.*" > "${FSDEV_PATH}/cc_test_qnx_filters.txt"
mkdir -p "${FSDEV_PATH}/libs" "${FSDEV_PATH}/cc_test_qnx.runfiles/_main/test"
echo "dummy data" > "${FSDEV_PATH}/cc_test_qnx.runfiles/_main/test/data.txt"
qemu_write_extra_args "${FSDEV_PATH}" "$@"
qemu_write_forwarded_env "${FSDEV_PATH}"
hw_run "${FSDEV_PATH}"
LAUNCH
run() {
    rc=0
    bash "${scratch}/launch.sh" "$@" > "${scratch}/log" 2>&1 || rc=$?
}
assert_board_clean() {
    [[ "$(ls "${scratch}/board")" == "qnx_ut.other" ]] || fail "$1: unexpected board content: $(ls "${scratch}/board")"
}

assert_stopped() {
    for _ in $(seq 20); do kill -0 "$1" 2>/dev/null || return 0; sleep 0.1; done
    kill -9 "$1"
    fail "$2 still runs"
}

# Args, env, filter, data files, writable tmp dir, XML and coverage.
export FWD="a 'quoted' value" QNX_FORWARD_ENV=FWD
run '
[ $# -eq 2 ] && [ "$1" = "--forwarded" ] && [ "$2" = "it'"'"'s forwarded" ] || exit 11
[ "$FWD" = "a '"'"'quoted'"'"' value" ] || exit 12
[ "$GTEST_FILTER" = "-Excluded.*" ] || exit 13
[ "$(cat test/data.txt)" = "dummy data" ] || exit 14
echo x > "$TEST_TMPDIR/file" || exit 15
echo "<testsuite/>" > "${GTEST_OUTPUT#xml:}"
mkdir "$GCOV_PREFIX" && echo cov > "$GCOV_PREFIX/a.gcda"
echo "output of the test"' --forwarded "it's forwarded"
[[ "${rc}" == 0 ]] || fail "passing test returned ${rc}"
grep -q "output of the test" "${scratch}/log" || fail "test output is missing"
[[ "$(<"${XML_OUTPUT_FILE}")" == "<testsuite/>" ]] || fail "test.xml was not fetched"
[[ "$(<"${scratch}/outputs/a.gcda")" == "cov" ]] || fail "coverage was not fetched"
assert_board_clean "pass"
[[ ! -e "${scratch}/sshpass_env" ]] || fail "sshpass was used without a password"
grep -q -- "-l tester board" "${scratch}/ssh_argv" || fail "user or host did not reach ssh"

run 'exit 7'
[[ "${rc}" == 7 ]] || fail "exit code 7 became ${rc}"
assert_board_clean "failing test"

# A child that the test leaves behind would keep a real SSH session open.
run 'sleep 300 & echo $! > "${scratch}/child_pid"'
[[ "${rc}" == 0 ]] || fail "test with a leftover child returned ${rc}"
assert_stopped "$(<"${scratch}/child_pid")" "leftover child"

# The password reaches sshpass through the environment only.
: > "${scratch}/ssh_argv"
QNX_TARGET_PASSWORD='s3cret $x' run 'exit 0'
[[ "${rc}" == 0 ]] || fail "run with a password returned ${rc}"
[[ "$(<"${scratch}/sshpass_env")" == 's3cret $x' ]] || fail "sshpass got a wrong password"
if grep -q s3cret "${scratch}/ssh_argv" "${scratch}/log"; then fail "password leaked"; fi

# A lost connection at any step is a failure, never a pass.
for step in "tar -xzf" "sh ${scratch}/board" "tar -czf"; do
    FAIL_SSH_ON="${step}" run 'exit 0'
    [[ "${rc}" == 1 ]] || fail "connection lost at '${step}' returned ${rc}"
    assert_board_clean "connection lost at '${step}'"
done

# Bad configuration is rejected before any connection.
: > "${scratch}/ssh_argv"
QNX_TARGET_HOST="" run 'exit 0'
[[ "${rc}" == 1 ]] && grep -q "QNX_TARGET_HOST must" "${scratch}/log" || fail "missing host accepted"
QNX_TARGET_HOST="-oProxyCommand=x" run 'exit 0'
[[ "${rc}" == 1 ]] || fail "option as host accepted"
for dir in "" "relative" "/" '/data;x'; do
    QNX_TARGET_DIR="${dir}" run 'exit 0'
    [[ "${rc}" == 1 ]] && grep -q "QNX_TARGET_DIR must" "${scratch}/log" || fail "directory '${dir}' accepted"
done
[[ ! -s "${scratch}/ssh_argv" ]] || fail "ssh was called with a bad configuration"

# A failed copy must not leave an empty binary: a shell runs it as a passing script.
mkdir "${scratch}/copy" "${scratch}/copy/work" "${scratch}/copy/libs"
echo "-" > "${scratch}/copy/cc_test_qnx_filters.txt"
rc=0
QNX_UT_TESTS_DIR="${scratch}/copy" QNX_UT_WORK_DIR="${scratch}/copy/work" sh -c '
cp() { if [ "$1" = "-f" ]; then : > "$3"; return 1; else command cp "$@"; fi; }
. "${COMMON_DIR}/prepare_test.sh"
"${QNX_UT_WORK_DIR}/unit_tests/cc_test_qnx"' > "${scratch}/log" 2>&1 || rc=$?
[[ "${rc}" != 0 ]] || fail "failed copy of the test binary passed"

# Every launcher takes the hardware branch.
mkdir "${scratch}/pkg" "${scratch}/pkg/libs"
printf '#!/bin/sh\n[ "$1" = "--forwarded" ] && exit 7\n' > "${scratch}/pkg/cc_test_qnx"
chmod +x "${scratch}/pkg/cc_test_qnx"
echo "-" > "${scratch}/pkg/cc_test_qnx_filters.txt"
tar -cf "${scratch}/pkg.tar" -C "${scratch}/pkg" .
assert_launcher() {
    rc=0
    (cd "${scratch}/pkg" && QNX_TARGET=hw "$@" --forwarded) > "${scratch}/log" 2>&1 || rc=$?
    [[ "${rc}" == 7 ]] || fail "$1 returned ${rc}"
    grep -q "Running on board" "${scratch}/log" || fail "$1 did not run on the board"
    assert_board_clean "$1"
}
for arch in x86_64_qnx8 arm64_qnx8; do
    assert_launcher "${SRC_DIR}/${arch}/run_qemu.sh" unused.ifs "${scratch}/pkg.tar"
    # Bazel places the run_under launcher beside common/ and the manifest.
    mkdir "${scratch}/${arch}"
    cp -RL "${COMMON_DIR}" "${scratch}/${arch}/common"
    cp -L "${SRC_DIR}/${arch}/run_under_qnx.sh" "${scratch}/${arch}/"
    : > "${scratch}/${arch}/run_under_qnx_manifest.txt"
    assert_launcher "${scratch}/${arch}/run_under_qnx.sh" "${scratch}/pkg/cc_test_qnx"
done

# A Bazel timeout sends SIGTERM to the process group of the launcher. Ctrl-C and a
# timeout under bazel coverage send SIGKILL before the launcher can clean up.
for signal in TERM KILL; do
    rm -f "${scratch}/test_pid"
    setsid bash "${scratch}/launch.sh" 'sleep 300 & echo $! > "${scratch}/child_pid"; echo $$ > "${scratch}/test_pid"; wait' > "${scratch}/log" 2>&1 &
    launcher=$!
    for _ in $(seq 100); do [[ -s "${scratch}/test_pid" ]] && break; sleep 0.1; done
    [[ -s "${scratch}/test_pid" ]] || fail "test for the timeout case did not start"
    kill "-${signal}" -- "-${launcher}"
    rc=0
    wait "${launcher}" || rc=$?
    [[ "${rc}" != 0 ]] || fail "terminated run returned 0"
    assert_stopped "$(<"${scratch}/test_pid")" "test after SIG${signal}"
    assert_stopped "$(<"${scratch}/child_pid")" "child after SIG${signal}"
    for _ in $(seq 20); do [[ "$(ls "${scratch}/board")" == "qnx_ut.other" ]] && break; sleep 0.1; done
    assert_board_clean "SIG${signal}"
done

echo "PASS: hw_common helpers"
