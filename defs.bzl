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
"""Public API for score_qnx_unit_tests."""

load("@score_qnx_unit_tests//src:test_qnx.bzl", "test_qnx")

def cc_test_qnx(name, cc_test, excluded_tests_filter = None, flaky = False, tags = [], args = []):
    """Compile and run a C++ QNX unit test in a QEMU microVM.

    Args:
      name: Test name
      cc_test: cc_test target
      excluded_tests_filter: list of tests to be excluded from execution.
      flaky: whether the test should be marked as flaky.
      tags: tags that are forwarded to the test target
      args: args of the test binary in the guest.
        Args from --test_arg follow them.
        The wrapper does not forward the args of the cc_test target.
    """
    test_qnx(name = name, test = cc_test, excluded_tests_filter = excluded_tests_filter, flaky = flaky, tags = tags, args = args)

def rust_test_qnx(name, rust_test, flaky = False, tags = [], args = []):
    """Compile and run a Rust QNX unit test in a QEMU microVM.

    Args:
      name: Test name
      rust_test: rust_test target
      flaky: whether the test should be marked as flaky.
      tags: tags that are forwarded to the test target
      args: args of the test binary in the guest.
        Args from --test_arg follow them.
        The wrapper does not forward the args of the rust_test target.
    """
    test_qnx(name = name, test = rust_test, flaky = flaky, tags = tags, args = args)
