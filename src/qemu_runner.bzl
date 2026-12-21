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
"""Helper for running QNX QEMU scripts with hermetic rules_qemu prebuilts."""

def _runfiles_repo(file):
    # External files are keyed by canonical repo name; main-repo files by _main.
    sp = file.short_path
    if sp.startswith("../"):
        return sp[3:].split("/", 1)[0]
    return "_main"

def _rlocation_path(file):
    # Files from external repos have short_path ../repo/path; rlocation wants repo/path.
    # Main-repo files are keyed under _main/ in Bazel's runfiles manifest.
    sp = file.short_path
    if sp.startswith("../"):
        return sp[3:]
    return "_main/" + sp

def _qemu_system_runner_impl(ctx):
    script = ctx.executable.script
    qemu_system = ctx.file.qemu_system
    qemu_data = ctx.file.qemu_system_data

    out = ctx.actions.declare_file(ctx.label.name)
    ctx.actions.write(
        output = out,
        is_executable = True,
        content = """#!/usr/bin/env bash
set -euo pipefail

# --- begin runfiles.bash initialization v3 ---
# Copy-pasted from the Bazel Bash runfiles library v3.
set -uo pipefail; set +e; f=bazel_tools/tools/bash/runfiles/runfiles.bash
source "${{RUNFILES_DIR:-/dev/null}}/$f" 2>/dev/null || \\
  source "$(grep -sm1 "^$f " "${{RUNFILES_MANIFEST_FILE:-/dev/null}}" | cut -f2- -d' ')" 2>/dev/null || \\
  source "$0.runfiles/$f" 2>/dev/null || \\
  source "$(grep -sm1 "^$f " "$0.runfiles_manifest" | cut -f2- -d' ')" 2>/dev/null || \\
  source "$(grep -sm1 "^$f " "$0.exe.runfiles_manifest" | cut -f2- -d' ')" 2>/dev/null || \\
  {{ echo>&2 "ERROR: cannot find $f"; exit 1; }}; f=; set -e
# --- end runfiles.bash initialization v3 ---

script="$(rlocation '{script}')"
qemu_bin="$(rlocation '{qemu_bin}')"
qemu_data="$(rlocation '{qemu_data}')"

# qemu-system-data is the share/qemu directory; QEMU needs it via -L.
export QEMU_SYSTEM_BIN="${{qemu_bin}}"
export QEMU_SYSTEM_DATA_DIR="${{qemu_data}}"
export WRAPPED_SCRIPT_REPO='{script_repo}'

exec "${{script}}" "$@"
""".format(
            script = _rlocation_path(script),
            script_repo = _runfiles_repo(script),
            qemu_bin = _rlocation_path(qemu_system),
            qemu_data = _rlocation_path(qemu_data),
        ),
    )

    runfiles = ctx.runfiles(files = [
        script,
        qemu_system,
        qemu_data,
    ] + ctx.files._bash_runfiles)
    runfiles = runfiles.merge(ctx.attr.script[DefaultInfo].default_runfiles)
    return [DefaultInfo(executable = out, runfiles = runfiles)]

qemu_system_runner = rule(
    implementation = _qemu_system_runner_impl,
    attrs = {
        "script": attr.label(
            mandatory = True,
            allow_single_file = True,
            executable = True,
            cfg = "target",
        ),
        # Resolve the emulator for the host (exec) while the QNX scripts/tests
        # remain in the target configuration.
        "qemu_system": attr.label(
            mandatory = True,
            allow_single_file = True,
            executable = True,
            cfg = "exec",
        ),
        "qemu_system_data": attr.label(
            mandatory = True,
            allow_single_file = True,
            cfg = "exec",
        ),
        "_bash_runfiles": attr.label(
            default = Label("@bazel_tools//tools/bash/runfiles"),
        ),
    },
    executable = True,
)
