#!/usr/bin/env bash

set -e
set -o pipefail

for tb in tb/tb_*.v; do
    name=$(basename "$tb" .v)

    echo "Compiling $name"

    iverilog -g2005 -I rtl/common -I tb/common \
        -s "$name" \
        -o "/tmp/$name.vvp" \
        rtl/common/*.v rtl/*.v "$tb"

    echo "Testing $name"

    timeout 120s vvp "/tmp/$name.vvp" | grep "TEST PASSED"
done

echo "ALL TESTS PASSED"
