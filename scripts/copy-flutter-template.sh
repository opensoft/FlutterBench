#!/usr/bin/env bash
# Version: 1.0.0
# Copy the shared files into the current project. Leave local settings alone.
set -eo pipefail
src=${1:?Expected the Flutter template directory}
mkdir -p .devcontainer .vscode
cp "$src/.gitignore" .
cp "$src"/.vscode/{extensions,tasks}.json .vscode/
base="$src/.devcontainer"
mkdir -p .devcontainer/{adb-service,assets,docs,scripts}
cp "$base"/{.env.base,.env.example,Dockerfile,android-sdk-option-a.dockerfile} .devcontainer/
cp "$base"/{devcontainer.json,docker-compose.yml,docker-compose-with-adb.yml,README.md} .devcontainer/
cp "$base"/adb-service/{Dockerfile,adb-service-start.sh} .devcontainer/adb-service/
cp "$base"/assets/claude-logo.svg .devcontainer/assets/
cp "$base"/docs/*.md .devcontainer/docs/
cp "$base"/scripts/*.{sh,ps1,md} .devcontainer/scripts/

# Never make a committed config depend on a personal, ignored file.
if [[ -f .devcontainer/docker-compose.override.yml ]]; then
    echo "Kept your local override. Supply it explicitly with docker compose -f when needed." >&2
fi
[[ -f .devcontainer/compose.dartwing.yaml ]] || exit 0
config=.devcontainer/devcontainer.json
overlay=compose.dartwing.yaml
temp=$(mktemp "$config.XXXXXXXX")
trap 'rm -f -- "$temp"' EXIT
sed "s/\\[\"docker-compose.yml\"\\]/[\"docker-compose.yml\", \"$overlay\"]/" \
    "$config" > "$temp"
grep -Fq "\"$overlay\"" "$temp"
cat "$temp" > "$config"
