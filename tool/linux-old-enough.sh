#!/bin/bash
# The files of a Linux build ask for no newer system than Ubuntu 22.04 and Debian 12 have: tool/linux-old-enough.sh BUNDLE
set -euo pipefail
worst="$(find "$1" -type f \( -name '*.so' -o -perm -u+x \) -exec strings -a {} + | grep -oE '^GLIBC_2\.[0-9]+' | sort -uV | tail -1)"
echo "needs $worst"
[ -n "$worst" ] && [ "${worst#GLIBC_2.}" -le 35 ]
