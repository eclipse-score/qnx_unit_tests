#!/bin/sh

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

# Runs the deployed test on a real board. Kept apart from run_test.sh, which
# ends in a shutdown of the machine.
# Usage: run_test_hw.sh <directory of this run>

QNX_UT_TESTS_DIR="$1"
QNX_UT_WORK_DIR="$1/work"

# End the watcher below and children that the test left behind: they would keep
# the SSH session open.
trap 'kill -9 0' EXIT

# Stdin closes when the launcher dies. Bazel can kill it before it cleans up, so
# this side then stops the test and removes the directory.
exec 3<&0 </dev/null
{
    trap '' TERM
    cat <&3 >/dev/null
    kill -TERM 0
    rm -rf "${QNX_UT_TESTS_DIR}"
    kill -9 0
} &
exec 3<&-

mkdir "${QNX_UT_WORK_DIR}" "${QNX_UT_TESTS_DIR}/test_results" || exit 1

. "${QNX_UT_TESTS_DIR}/prepare_test.sh"

set --
if [ -f "${QNX_UT_TESTS_DIR}/cc_test_qnx_extra_args.sh" ]; then
    . "${QNX_UT_TESTS_DIR}/cc_test_qnx_extra_args.sh"
    echo "Test args: $*"
fi

"${QNX_UT_WORK_DIR}/unit_tests/cc_test_qnx" "$@"
test_rc=$?

if [ -e "${QNX_UT_WORK_DIR}/test.xml" ]; then
    cp "${QNX_UT_WORK_DIR}/test.xml" "${QNX_UT_TESTS_DIR}/test_results/test.xml"
fi

if [ -d "${QNX_UT_WORK_DIR}/coverage" ]; then
    tar -czf "${QNX_UT_TESTS_DIR}/test_results/coverage.tar.gz" -C "${QNX_UT_WORK_DIR}/coverage" . || exit 1
fi

echo "${test_rc}" > "${QNX_UT_TESTS_DIR}/test_results/returncode.log"
