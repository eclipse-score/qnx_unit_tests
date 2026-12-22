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

# Hardware launch helpers, the SSH counterpart of qemu_common.sh.
# Requires qemu_common.sh to be sourced too, for result extraction.

HW_COMMON_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# A non-interactive SSH session does not read /etc/profile, which sets PATH.
# Its output must not mix with the archives that travel over stdin/stdout.
HW_PROFILE='[ ! -f /etc/profile ] || . /etc/profile </dev/null >/dev/null 2>&1;'

hw_check_config() {
    if [[ ! "${QNX_TARGET_HOST:-}" =~ ^[a-zA-Z0-9_][a-zA-Z0-9_.:%-]*$ ]]; then
        echo "ERROR: QNX_TARGET_HOST must be an address or an SSH config alias, got '${QNX_TARGET_HOST:-}'" >&2
        return 1
    fi
    if [[ ! "${QNX_TARGET_DIR:-}" =~ ^/[a-zA-Z0-9._/-]+$ ]]; then
        echo "ERROR: QNX_TARGET_DIR must be an absolute path without special characters, got '${QNX_TARGET_DIR:-}'" >&2
        return 1
    fi
    if [[ -n "${QNX_TARGET_PASSWORD:-}" ]] && ! command -v sshpass >/dev/null 2>&1; then
        echo "ERROR: QNX_TARGET_PASSWORD needs sshpass. Install: sudo apt-get install -y sshpass" >&2
        return 1
    fi
}

# Run a command on the target. The password stays out of argv.
# Usage: hw_ssh <command>
hw_ssh() {
    local -a cmd=(ssh -o StrictHostKeyChecking=accept-new -o ConnectTimeout=10
        -o ServerAliveInterval=15 -o ServerAliveCountMax=4)
    if [[ -n "${QNX_TARGET_USER:-}" ]]; then
        cmd+=(-l "${QNX_TARGET_USER}")
    fi
    cmd+=("${QNX_TARGET_HOST}" "${HW_PROFILE} $1")
    if [[ -n "${QNX_TARGET_PASSWORD:-}" ]]; then
        SSHPASS="${QNX_TARGET_PASSWORD}" sshpass -e "${cmd[@]}"
    else
        "${cmd[@]}"
    fi
}

# Stop the test and its children if they still run (a Bazel timeout ends only the
# local ssh) and remove the directory of this run.
hw_cleanup() {
    trap '' TERM INT
    hw_ssh "[ ! -f ${HW_RUN_DIR}/test.pid ] || kill -9 -\$(cat ${HW_RUN_DIR}/test.pid) 2>/dev/null; rm -rf ${HW_RUN_DIR}" </dev/null ||
        echo "WARNING: could not clean up ${HW_RUN_DIR} on ${QNX_TARGET_HOST}" >&2
}

# Deploy the staged test directory to the target, run the test there and exit
# with its code.
# Usage: hw_run <staged_dir>
hw_run() {
    local staged_dir="$1"
    hw_check_config || exit 1

    HW_RUN_DIR="${QNX_TARGET_DIR%/}/qnx_ut.$(</proc/sys/kernel/random/uuid)"
    cp -L "${HW_COMMON_DIR}/prepare_test.sh" "${HW_COMMON_DIR}/run_test_hw.sh" "${staged_dir}/"

    echo "Running on ${QNX_TARGET_HOST} in ${HW_RUN_DIR}"
    trap 'hw_cleanup; qemu_cleanup_fsdev' EXIT
    tar -czf - --owner=0 --group=0 -C "${staged_dir}" . |
        hw_ssh "mkdir ${HW_RUN_DIR} && tar -xzf - -C ${HW_RUN_DIR} || { rm -rf ${HW_RUN_DIR}; exit 1; }" || {
        echo "ERROR: could not deploy the test to ${QNX_TARGET_HOST}:${HW_RUN_DIR}" >&2
        exit 1
    }

    # sshd starts each command in its own process group, so $$ is the group to kill.
    # The run ends by killing that group, so only returncode.log tells the result.
    # The pipe stays open until this process ends; run_test_hw.sh watches it.
    local stdin_pipe
    exec {stdin_pipe}<> <(:)
    hw_ssh "echo \$\$ > ${HW_RUN_DIR}/test.pid; sh ${HW_RUN_DIR}/run_test_hw.sh ${HW_RUN_DIR}" <&"${stdin_pipe}" || true

    mkdir -p "${staged_dir}/test_results"
    hw_ssh "tar -czf - -C ${HW_RUN_DIR}/test_results ." </dev/null |
        tar -xzf - --no-same-owner -C "${staged_dir}/test_results" || {
        echo "ERROR: could not fetch the test results from ${QNX_TARGET_HOST}" >&2
        exit 1
    }
    qemu_extract_results "${staged_dir}"
}
