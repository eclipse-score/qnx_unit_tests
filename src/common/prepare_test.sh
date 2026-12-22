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

# run_test_hw.sh sets both directories; the defaults are the mounts of the QEMU guest.
QNX_UT_TESTS_DIR="${QNX_UT_TESTS_DIR:-/opt/tests}"
QNX_UT_WORK_DIR="${QNX_UT_WORK_DIR:-/persistent}"

# GCOV_PREFIX_STRIP=3 strips the /proc/self/cwd/ prefix that QCC embeds as the
# working directory in cross-compiled binaries. This leaves the relative path
# (e.g. bazel-out/k8-fastbuild/bin/test/_objs/...) which matches what Bazel's
# collect_cc_coverage.sh expects in $COVERAGE_DIR.
export GCOV_PREFIX=${QNX_UT_WORK_DIR}/coverage
export GCOV_PREFIX_STRIP=3

mkdir ${QNX_UT_WORK_DIR}/tmp
mkdir ${QNX_UT_WORK_DIR}/unit_tests

# TEST_TMPDIR must point to a filesystem that supports the full set of POSIX
# operations (see Bazel Test Encyclopedia, "Initial conditions").
export TEST_TMPDIR=${QNX_UT_WORK_DIR}/tmp

ROOT_DIR="${QNX_UT_TESTS_DIR}/cc_test_qnx.runfiles/"

if [ -d "$ROOT_DIR" ]; then
    if [ -d "${QNX_UT_TESTS_DIR}/cc_test_qnx.runfiles/_main" ]; then
        ROOT_DIR=${QNX_UT_TESTS_DIR}/cc_test_qnx.runfiles/_main
    fi
    find ${ROOT_DIR} -maxdepth 1 -mindepth 1 -type d -exec cp -R '{}' ${QNX_UT_WORK_DIR}/unit_tests/ \;
fi

export GTEST_FILTER="$(cat ${QNX_UT_TESTS_DIR}/cc_test_qnx_filters.txt)"
export GTEST_OUTPUT="xml:${QNX_UT_WORK_DIR}/test.xml"

cp -R ${QNX_UT_TESTS_DIR}/libs ${QNX_UT_WORK_DIR}/unit_tests/
export LD_LIBRARY_PATH="${QNX_UT_WORK_DIR}/unit_tests/libs:${LD_LIBRARY_PATH}"

# Re-export environment variables forwarded from the host. run_under_qnx.sh
# writes them as shell-escaped export assignments. The shell in the IFS cannot
# iterate a file line by line (its read builtin consumes the whole file on the
# first call), so a read loop would only export the first variable.
if [ -f ${QNX_UT_TESTS_DIR}/cc_test_qnx_env.sh ]; then
    . ${QNX_UT_TESTS_DIR}/cc_test_qnx_env.sh
fi

# On a full disk cp leaves an empty file, which the shell would run as a passing script.
cd ${QNX_UT_WORK_DIR}/unit_tests && cp -f ${QNX_UT_TESTS_DIR}/cc_test_qnx cc_test_qnx && chmod +x cc_test_qnx ||
    rm -f ${QNX_UT_WORK_DIR}/unit_tests/cc_test_qnx
