#!/usr/bin/env bash
# Version: 2.1.0
set -e
if (( $# < 1 || $# > 2 )); then
    echo "Usage: new-dartwing-project.sh <project-name> [target-directory]" >&2
    exit 1
fi
unset CDPATH
script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
exec "$script_dir/new-flutter-project.sh" "$1" "${2:-}" --dartwing
