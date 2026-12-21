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

# run_under_qnx.sh — Bazel --run_under wrapper for QNX 8 unit test execution (x86_64).
#
# When used via --run_under, Bazel invokes this script with the cross-compiled
# QNX test binary path (and any test args) as arguments. This script:
#   1. Shares the test binary + runfiles via a virtio-9p host directory
#   2. Launches QEMU with the QNX boot IFS + shared directory
#   3. Extracts test results and returns the test exit code

set -euo pipefail

# --- begin runfiles.bash initialization v3 ---
# Copy-pasted from the Bazel Bash runfiles library v3.
set -uo pipefail; set +e; f=bazel_tools/tools/bash/runfiles/runfiles.bash
source "${RUNFILES_DIR:-/dev/null}/$f" 2>/dev/null || \
  source "$(grep -sm1 "^$f " "${RUNFILES_MANIFEST_FILE:-/dev/null}" | cut -f2- -d' ')" 2>/dev/null || \
  source "$0.runfiles/$f" 2>/dev/null || \
  source "$(grep -sm1 "^$f " "$0.runfiles_manifest" | cut -f2- -d' ')" 2>/dev/null || \
  source "$(grep -sm1 "^$f " "$0.exe.runfiles_manifest" | cut -f2- -d' ')" 2>/dev/null || \
  { echo>&2 "ERROR: cannot find $f"; exit 1; }; f=; set -e
# --- end runfiles.bash initialization v3 ---

# Locate data dependencies from the merged runfiles tree. The wrapper exports
# the runfiles repo prefix because this module may be an external dependency.
qnx_repo="${WRAPPED_SCRIPT_REPO:-_main}"
IFS_IMAGE="$(rlocation "${qnx_repo}/src/init.ifs")"
. "$(rlocation "${qnx_repo}/src/common/qemu_common.sh")"

# The test binary and optional args are passed by --run_under
TEST_BINARY="$1"
shift
TEST_ARGS=("$@")

if [[ ! -f "${TEST_BINARY}" ]]; then
    echo "ERROR: Test binary not found: ${TEST_BINARY}" >&2
    exit 1
fi

# --- Prepare host shared directory for virtio-9p ---
trap qemu_cleanup_fsdev EXIT
qemu_setup_fsdev

# Copy test binary
cp "${TEST_BINARY}" "${FSDEV_PATH}/cc_test_qnx"

# Write filter file: use GTEST_FILTER env var if set, otherwise empty filter
if [[ -n "${GTEST_FILTER:-}" ]]; then
    echo "${GTEST_FILTER}" > "${FSDEV_PATH}/cc_test_qnx_filters.txt"
else
    echo "-" > "${FSDEV_PATH}/cc_test_qnx_filters.txt"
fi

# Write test args as a fragment run_test.sh sources (see qemu_common.sh).
qemu_write_extra_args "${FSDEV_PATH}" "${TEST_ARGS[@]}"

# Forward selected environment variables into the guest VM (see qemu_common.sh).
qemu_write_forwarded_env "${FSDEV_PATH}"

# Copy test runfiles from the merged runfiles tree (PWD), excluding run_under
# infrastructure files listed in the manifest and .so shared libraries.
RUN_UNDER_MANIFEST="$(rlocation "${qnx_repo}/src/run_under_qnx_manifest.txt")"
if [[ -f "${RUN_UNDER_MANIFEST}" ]]; then
    # Build sorted exclude list from the manifest + additional infrastructure files
    EXCLUDE_FILE=$(mktemp)
    cp "${RUN_UNDER_MANIFEST}" "${EXCLUDE_FILE}"
    echo "run_under_qnx_manifest.txt" >> "${EXCLUDE_FILE}"
    # Exclude the test binary itself (already copied separately as cc_test_qnx)
    echo "${TEST_BINARY#${PWD}/}" >> "${EXCLUDE_FILE}"
    # Exclude the run_under shell scripts themselves
    echo "**/run_under_qnx.sh" >> "${EXCLUDE_FILE}"
    echo "**/run_under_qnx" >> "${EXCLUDE_FILE}"
    sort -u -o "${EXCLUDE_FILE}" "${EXCLUDE_FILE}"

    # Enumerate all regular files in the runfiles tree (following symlinks),
    # excluding .so shared libraries and run_under shell scripts by name
    ALL_FILES=$(mktemp)
    find "${PWD}" -follow -type f \
        ! -name "*.so" \
        ! -name "run_under_qnx.sh" \
        ! -name "run_under_qnx" \
        -printf '%P\n' | sort > "${ALL_FILES}"

    # Compute set difference: files present in runfiles but NOT in the exclude list
    COPY_LIST=$(mktemp)
    comm -23 "${ALL_FILES}" "${EXCLUDE_FILE}" > "${COPY_LIST}"

    # Copy only the difference, preserving directory structure and resolving symlinks
    DEST="${FSDEV_PATH}/cc_test_qnx.runfiles"
    while IFS= read -r rel_path; do
        mkdir -p "${DEST}/$(dirname "${rel_path}")"
        cp -L "${PWD}/${rel_path}" "${DEST}/${rel_path}"
    done < "${COPY_LIST}"

    rm -f "${EXCLUDE_FILE}" "${ALL_FILES}" "${COPY_LIST}"

    # Collect .so shared libraries into libs/ directory for LD_LIBRARY_PATH
    SO_DEST="${FSDEV_PATH}/libs"
    mkdir -p "${SO_DEST}"
    find "${PWD}" -follow -type f \( -name "*.so" -o -name "*.so.*" \) -print0 | while IFS= read -r -d '' so_file; do
        cp -L "${so_file}" "${SO_DEST}/$(basename "${so_file}")"
    done
else
    echo "WARNING: run_under manifest not found at ${RUN_UNDER_MANIFEST}, skipping runfiles copy" >&2
fi

# --- Launch QEMU (x86_64, QNX 8) ---
qemu_setup_accel x86_64

NETWORK="-netdev user,id=net0 -device virtio-net-pci,netdev=net0"

"${QEMU_BIN}" "${QEMU_DATA_ARGS[@]+"${QEMU_DATA_ARGS[@]}"}" \
                -smp 2 \
                -m 2G \
                ${ACCEL} \
                -nographic \
                -kernel "${IFS_IMAGE}" \
                -serial mon:stdio \
                -no-reboot \
                -object rng-random,filename=/dev/urandom,id=rng0 \
                ${NETWORK} \
                -device virtio-rng-pci,rng=rng0 \
                -fsdev local,id=fsdev0,path="${FSDEV_PATH}",security_model=none \
                -device virtio-9p-pci,fsdev=fsdev0,mount_tag=hostshare,addr=0x07 \
                2>&1 | sed -u 's/[^[:print:]]//g' | sed -u 's/\r//'

# --- Extract test results ---
qemu_extract_results "${FSDEV_PATH}"
