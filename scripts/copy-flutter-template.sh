#!/usr/bin/env bash
# Version: 1.0.0
# Copy the shared files into the current project. Leave local settings alone.
set -eo pipefail
src=${1:?Expected the Flutter template directory}
mkdir -p .devcontainer .vscode
cp "$src/.gitignore" .
cp "$src"/.vscode/{extensions,tasks}.json .vscode/
for item in .env.base .env.example Dockerfile android-sdk-option-a.dockerfile \
    devcontainer.json docker-compose.yml docker-compose-with-adb.yml README.md \
    adb-service assets docs scripts; do
    cp -R "$src/.devcontainer/$item" .devcontainer/
done

# Keep an existing project's override active when refreshing the template.
config=.devcontainer/devcontainer.json
if [[ -f .devcontainer/compose.dartwing.yaml ]]; then
    overlay=compose.dartwing.yaml
elif [[ -f .devcontainer/docker-compose.override.yml ]]; then
    overlay=docker-compose.override.yml
else
    exit 0
fi
temp=$(mktemp "$config.XXXXXXXX")
trap 'rm -f -- "$temp"' EXIT
sed "s/\\[\"docker-compose.yml\"\\]/[\"docker-compose.yml\", \"$overlay\"]/" \
    "$config" > "$temp"
grep -Fq "\"$overlay\"" "$temp"
cat "$temp" > "$config"
