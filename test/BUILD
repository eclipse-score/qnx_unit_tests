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
load("@rules_cc//cc:defs.bzl", "cc_test")
load("@rules_rust//rust:defs.bzl", "rust_test")
load("@rules_shell//shell:sh_test.bzl", "sh_test")
load("@score_qnx_unit_tests//:defs.bzl", "cc_test_qnx", "rust_test_qnx")

sh_test(
    name = "qemu_common_test",
    srcs = ["qemu_common_test.sh"],
    args = ["$(location @score_qnx_unit_tests//src:common/qemu_common.sh)"],
    data = ["@score_qnx_unit_tests//src:common/qemu_common.sh"],
)

sh_test(
    name = "hw_common_test",
    size = "small",
    srcs = ["hw_common_test.sh"],
    args = ["$(location @score_qnx_unit_tests//src:common/qemu_common.sh)"],
    data = [
        "@score_qnx_unit_tests//src:common/qemu_common.sh",
        "@score_qnx_unit_tests//src:arm64_qnx8/run_qemu.sh",
        "@score_qnx_unit_tests//src:arm64_qnx8/run_under_qnx.sh",
        "@score_qnx_unit_tests//src:hw_scripts",
        "@score_qnx_unit_tests//src:x86_64_qnx8/run_qemu.sh",
        "@score_qnx_unit_tests//src:x86_64_qnx8/run_under_qnx.sh",
    ],
)

cc_test(
    name = "main_cpp",
    srcs = ["main.cpp"],
    data = ["data.txt"],
    deps = [
        "@googletest//:gtest",
        "@googletest//:gtest_main",
    ],
)

cc_test_qnx(
    name = "main_cpp_qnx",
    cc_test = ":main_cpp",
)

cc_test(
    name = "env_forward",
    srcs = ["env_forward.cpp"],
    deps = [
        "@googletest//:gtest",
        "@googletest//:gtest_main",
    ],
)

cc_test_qnx(
    name = "env_forward_qnx",
    cc_test = ":env_forward",
)

cc_test(
    name = "args_forward",
    srcs = ["args_forward.cpp"],
    args = [
        "--forwarded",
        "\"it's forwarded\"",
    ],
)

cc_test_qnx(
    name = "args_forward_qnx",
    args = [
        "--forwarded",
        "\"it's forwarded\"",
    ],
    cc_test = ":args_forward",
)

rust_test(
    name = "main_rust",
    srcs = ["main_rust.rs"],
    data = ["data.txt"],
)

rust_test_qnx(
    name = "main_rust_qnx",
    rust_test = ":main_rust",
)

rust_test(
    name = "env_forward_rust",
    srcs = ["env_forward.rs"],
)

rust_test_qnx(
    name = "env_forward_rust_qnx",
    rust_test = ":env_forward_rust",
)
