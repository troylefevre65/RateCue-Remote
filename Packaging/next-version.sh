#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-only
# Usage: sh Packaging/next-version.sh <the source's version> [<the newest release's tag>]
#        sh Packaging/next-version.sh --self-test
#
# Prints the version the next published helper is given. Each release has a number of its own: the
# one after the newest release, whose tag is helper-<version>-<commit>. When the version the source is
# at is greater than that, as after its first or second number was raised by hand, or when there is
# no release yet, the source's version is the one.
set -eu

# Prints the three numbers of a version, or nothing when it is not one.
parts() {
    case "$1" in
        *[!0-9.]* | '' | .* | *. | *..*) return 0 ;;
    esac
    old=$IFS
    IFS=.
    # shellcheck disable=SC2086
    set -- $1
    IFS=$old
    [ "$#" -eq 3 ] || return 0
    printf '%s %s %s\n' "$1" "$2" "$3"
}

next() {
    floor=$(parts "$1")
    [ -n "$floor" ] || { printf 'Not a version: %s\n' "$1" >&2; return 1; }
    tag=${2:-}
    last=${tag#helper-}
    last=${last%-*}
    last=$(parts "$last")
    # shellcheck disable=SC2086
    set -- $floor
    fa=$1 fb=$2 fc=$3
    if [ -z "$last" ]; then
        printf '%s.%s.%s\n' "$fa" "$fb" "$fc"
        return 0
    fi
    # shellcheck disable=SC2086
    set -- $last
    la=$1 lb=$2 lc=$3
    if [ "$fa" -gt "$la" ] || { [ "$fa" -eq "$la" ] && [ "$fb" -gt "$lb" ]; } \
        || { [ "$fa" -eq "$la" ] && [ "$fb" -eq "$lb" ] && [ "$fc" -gt "$lc" ]; }; then
        printf '%s.%s.%s\n' "$fa" "$fb" "$fc"
    else
        printf '%s.%s.%s\n' "$la" "$lb" "$((lc + 1))"
    fi
}

if [ "${1:-}" = --self-test ]; then
    failed=0
    try() {
        got=$(next "$1" "$2")
        if [ "$got" != "$3" ]; then
            printf 'next-version: %s after "%s" gave %s, and %s was expected.\n' "$1" "$2" "$got" "$3" >&2
            failed=1
        fi
    }
    try 0.3.0 '' 0.3.0
    try 0.3.0 helper-0.2.0-35641ba 0.3.0
    try 0.3.0 helper-0.3.0-498ee7b 0.3.1
    try 0.3.0 helper-0.3.9-abc1234 0.3.10
    try 0.3.0 helper-0.3.10-abc1234 0.3.11
    try 0.4.0 helper-0.3.7-abc1234 0.4.0
    try 1.0.0 helper-0.9.12-abc1234 1.0.0
    try 0.3.0 helper-1.2.3-abc1234 1.2.4
    try 0.3.0 some-other-tag 0.3.0
    try 0.3.0 helper-0.3.x-abc1234 0.3.0
    if next 0.3 '' > /dev/null 2>&1; then
        printf '%s\n' 'next-version: 0.3 was taken for a version.' >&2
        failed=1
    fi
    exit "$failed"
fi

[ "$#" -ge 1 ] || { printf '%s\n' 'Usage: sh Packaging/next-version.sh <the source version> [<the newest release tag>]' >&2; exit 1; }
next "$1" "${2:-}"
