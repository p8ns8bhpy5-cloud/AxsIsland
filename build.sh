#!/bin/sh
set -eu
cd "$(dirname "$0")"

if [ "$#" -eq 0 ]; then
    set -- rootless
elif [ "$#" -eq 1 ] && [ "$1" = all ]; then
    set -- rootful rootless roothide
fi

# Validate every scheme before starting a build.
for scheme in "$@"; do
    case "$scheme" in
        rootful|rootless|roothide) ;;
        *) printf 'Unknown scheme: %s\n' "$scheme" >&2; exit 2 ;;
    esac
done

: "${THEOS:?Set THEOS to a compatible Theos toolchain first}"
for scheme in "$@"; do
    package_scheme="$scheme"
    if [ "$scheme" = rootful ]; then package_scheme=""; fi
    printf '\nBuilding %s\n' "$scheme"
    make clean THEOS_PACKAGE_SCHEME="$package_scheme"
    make package THEOS_PACKAGE_SCHEME="$package_scheme"
done

# Normalize deb ownership to root:root.
# On macOS CI, Theos' fakeroot.sh finds no fakeroot/fauxsu and dm.pl stamps the
# build user's uid/gid (501:20) into the tar. Jailbreak packages must be
# root:wheel; some injectors/installers may reject non-root-owned dylibs.
# We keep the original lzma/gzip compression (already proven installable on the
# target device) and only rewrite tar ownership, avoiding any format risk.
if command -v python3 >/dev/null 2>&1; then
    for deb in packages/*.deb; do
        [ -e "$deb" ] || continue
        python3 scripts/fix_deb_owner.py "$deb"
    done
else
    printf 'WARNING: python3 not found; deb ownership was NOT normalized\n' >&2
fi
