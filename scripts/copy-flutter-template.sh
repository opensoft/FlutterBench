#!/usr/bin/env bash
# Version: 1.0.0
# Copy the shared files into the current project. Leave local settings alone.
set -eo pipefail
src=${1:?Expected the Flutter template directory}
# Only distribute known template files, even from an unpacked source archive.
files=(
    .devcontainer/.env.base
    .devcontainer/.env.example
    .devcontainer/Dockerfile
    .devcontainer/README.md
    .devcontainer/adb-service/Dockerfile
    .devcontainer/adb-service/adb-service-start.sh
    .devcontainer/android-sdk-option-a.dockerfile
    .devcontainer/assets/claude-logo.svg
    .devcontainer/devcontainer.json
    .devcontainer/docker-compose-with-adb.yml
    .devcontainer/docker-compose.yml
    .devcontainer/docs/ADB-SERVICE-UPDATE.md
    .devcontainer/docs/ANDROID-DEVELOPMENT.md
    .devcontainer/docs/ANDROID-SDK-HYBRID-SETUP.md
    .devcontainer/docs/AZURE_DEVOPS_SETUP.md
    .devcontainer/docs/CHECK-OR-ATTACH.md
    .devcontainer/docs/CI_SETUP.md
    .devcontainer/docs/CONTAINER-LIFECYCLE-TESTING.md
    .devcontainer/docs/DEVCONTAINER_README.md
    .devcontainer/docs/EMULATOR-SETUP.md
    .devcontainer/docs/EMULATOR-TESTING-GUIDE.md
    .devcontainer/docs/HYBRID-ANDROID-SETUP.md
    .devcontainer/docs/IMAGEMAGICK_NOTES.md
    .devcontainer/docs/INTEGRATION_TESTING.md
    .devcontainer/docs/NETWORKING.md
    .devcontainer/docs/OPENAI-AUTH-SETUP.md
    .devcontainer/docs/QUICK-START.md
    .devcontainer/docs/README-ADB-Service.md
    .devcontainer/docs/README-Emulator.md
    .devcontainer/docs/README-OLD.md
    .devcontainer/docs/README.devcontainer.md
    .devcontainer/docs/README.md
    .devcontainer/docs/SMART-ATTACH.md
    .devcontainer/docs/flutter-devcontainer-networking-guide.md
    .devcontainer/scripts/DEVCONTAINER_SCRIPTS.md
    .devcontainer/scripts/README.md
    .devcontainer/scripts/emulator-helper.sh
    .devcontainer/scripts/emulator-server.ps1
    .devcontainer/scripts/export-env.sh
    .devcontainer/scripts/flutter-status.sh
    .devcontainer/scripts/manual-setup-project.sh
    .devcontainer/scripts/prepare-environment.sh
    .devcontainer/scripts/ready-check.sh
    .devcontainer/scripts/setup-flutter-project.sh
    .devcontainer/scripts/setup-flutter.sh
    .devcontainer/scripts/start-host-emulator.sh
    .devcontainer/scripts/startup.sh
    .devcontainer/scripts/verify-emulator-connection.sh
    .devcontainer/scripts/version-check.sh
    .devcontainer/scripts/wsl2-emulator-connect.sh
    .gitignore
    .vscode/extensions.json
    .vscode/tasks.json
)
dirs=(.devcontainer .vscode .devcontainer/{adb-service,assets,docs,scripts})
refuse() {
    echo "Unsafe or missing template path: $1" >&2
    exit 1
}

# Check the entire copy set before touching an existing project.
[[ -d "$src" && ! -L "$src" ]] || refuse "$src"
for dir in "${dirs[@]}"; do
    [[ -d "$src/$dir" && ! -L "$src/$dir" ]] || refuse "$src/$dir"
    [[ ! -L "$dir" && ( ! -e "$dir" || -d "$dir" ) ]] || refuse "$dir"
done
for file in "${files[@]}"; do
    [[ -f "$src/$file" && ! -L "$src/$file" ]] || refuse "$src/$file"
done
for file in "${files[@]}" .devcontainer/{.env,compose.dartwing.yaml,docker-compose.override.yml}; do
    [[ ! -L "$file" && ( ! -e "$file" || -f "$file" ) ]] || refuse "$file"
done
mkdir -p "${dirs[@]}"
for file in "${files[@]}"; do
    cp "$src/$file" "$file"
done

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
