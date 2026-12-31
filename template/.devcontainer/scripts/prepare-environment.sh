#!/usr/bin/env bash
# Version: 1.0.0
# Run on the host before Compose reads build arguments. Keep existing user choices.
set -eo pipefail
unset CDPATH
cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.."
if [[ -f .env && ! -L .env ]]; then
    exit 0
fi
[[ ! -e .env && ! -L .env ]] || { echo "Unsafe .env destination" >&2; exit 1; }

project=$(basename "$(cd .. && pwd -P)" | tr '[:upper:]' '[:lower:]' | tr -cs 'a-z0-9_-' '-' | sed 's/^[-_]*//;s/-$//')
[[ -n "$project" ]] || { echo "Missing project name" >&2; exit 1; }
stack=${1:-flutter}
adb=${2:-infrastructure}
if [[ -f compose.dartwing.yaml ]]; then
    stack="dartwing-$project"
fi

temp=$(mktemp .env.XXXXXXXX)
trap 'rm -f -- "$temp"' EXIT
awk -v project="$project" -v stack="$stack" \
    -v adb="$adb" -v user="$(id -un)" \
    -v uid="$(id -u)" -v gid="$(id -g)" '
    /^PROJECT_NAME=/ { print "PROJECT_NAME=" project; next }
    /^COMPOSE_PROJECT_NAME=/ { print "COMPOSE_PROJECT_NAME=" stack; next }
    /^ADB_INFRASTRUCTURE_PROJECT_NAME=/ { print "ADB_INFRASTRUCTURE_PROJECT_NAME=" adb; next }
    /^USER_UID=/ { print "USER_UID=" uid; next }
    /^USER_GID=/ { print "USER_GID=" gid; next }
    { gsub(/\$\(whoami\)/, user); print }
' .env.base > "$temp"
ln "$temp" .env
