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
load("@score_tooling//:defs.bzl", "copyright_checker")
load("@score_tooling//third_party/format:macros.bzl", "use_format_targets")

copyright_checker(
    name = "copyright",
    srcs = [
        "BUILD",
        "MODULE.bazel",
        "defs.bzl",
        "examples",
        "src",
        "test",
        "third_party",
    ],
    config = "@score_tooling//cr_checker/resources:config",
    template = "@score_tooling//cr_checker/resources:templates",
    visibility = ["//visibility:public"],
)

use_format_targets()
