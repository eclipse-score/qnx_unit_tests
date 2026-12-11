/********************************************************************************
 * Copyright (c) 2026 Contributors to the Eclipse Foundation
 *
 * See the NOTICE file(s) distributed with this work for additional
 * information regarding copyright ownership.
 *
 * This program and the accompanying materials are made available under the
 * terms of the Apache License Version 2.0 which is available at
 * https://www.apache.org/licenses/LICENSE-2.0
 *
 * SPDX-License-Identifier: Apache-2.0
 ********************************************************************************/

// Checks that the test args reach the test binary in the QNX guest.
// The cc_test sets them for the host and the run-under mode.
// The cc_test_qnx wrapper sets them for run_qemu.sh.
// The second arg has a space and a quote, to check the quoting of the fragment.

#include <cstdio>
#include <cstring>

int main(int argc, char** argv)
{
    if ((argc != 3) || (std::strcmp(argv[1], "--forwarded") != 0) ||
        (std::strcmp(argv[2], "it's forwarded") != 0))
    {
        std::fprintf(stderr, "FAIL: test args were not forwarded (argc %d)\n", argc);
        return 1;
    }
    std::printf("PASS: test args forwarded\n");
    return 0;
}
