#!/usr/bin/env bash
# Version: 2.1.0
set -eo pipefail

fail() {
    printf 'Project creation failed. %s\n' "$*" >&2
    exit 1
}

PROJECT_NAME=${1:-}
TARGET_DIR=${2:-}
variant=${3:-flutter}
if (( $# > 3 )) || [[ -z "$PROJECT_NAME" || ( "$variant" != flutter && "$variant" != --dartwing ) ]]; then
    fail "Usage: new-flutter-project.sh <project-name> [target-directory]"
fi
[[ "$PROJECT_NAME" =~ ^[a-z][a-z0-9_]*$ ]] || fail "Use a lowercase Flutter package name."
unset CDPATH
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
TEMPLATE_DIR="$SCRIPT_DIR/../template"
DARTWING_DIR="$SCRIPT_DIR/../templates/dartwing"
METADATA_HELPER="$SCRIPT_DIR/../../../scripts/metadata-helper.sh"

command -v flutter >/dev/null || fail "Flutter is required."
if [[ -z "$TARGET_DIR" ]]; then
    TARGET_DIR="${HOME:?}/projects"
    if [[ "$variant" == --dartwing ]]; then
        TARGET_DIR+=/dartwingers
    fi
    mkdir -p -- "$TARGET_DIR" || fail "Cannot create $TARGET_DIR"
fi
cd -- "$TARGET_DIR" || fail "Cannot enter $TARGET_DIR"
TARGET_DIR=$(pwd -P)
PROJECT_PATH="$TARGET_DIR/$PROJECT_NAME"

# Reserve a new directory exclusively, including against dangling symlinks.
mkdir -- "$PROJECT_NAME" || fail "Cannot reserve $PROJECT_PATH"
cd -- "$PROJECT_NAME" || fail "Cannot enter $PROJECT_PATH"
[[ "$(pwd -P)" == "$PROJECT_PATH" ]] || fail "Unexpected project path."
flutter create --project-name "$PROJECT_NAME" . || fail "flutter create failed"
[[ -f pubspec.yaml ]] || fail "Flutter did not create pubspec.yaml."

if [[ "$variant" == --dartwing ]]; then
    mkdir .devcontainer service
    cp "$DARTWING_DIR/compose.dartwing.yaml" .devcontainer/
    cp "$DARTWING_DIR"/service/{Program.cs,Dartwing.csproj,.gitignore} service/
fi
"$SCRIPT_DIR/copy-flutter-template.sh" "$TEMPLATE_DIR"

CURRENT_UID=$(id -u)
CURRENT_GID=$(id -g)
CURRENT_USER=$(id -un)

# Prompt user for ADB infrastructure stack preference
echo ""
echo "🎯 ADB Infrastructure Stack Selection:"
echo ""
echo "  1) infrastructure - Centralized ADB infrastructure (recommended)"
echo "  2) dartwingers - Dartwingers-specific stack (if needed)"
echo "  3) shared-adb-infrastructure - Legacy fallback"
echo "  4) auto-detect - Based on project path (previous behavior)"
echo ""

# Default based on project path for auto-detect
if [[ "$TARGET_DIR" == *"/dartwingers"* ]] || [[ "$TARGET_DIR" == *"/dartwingers/"* ]]; then
    DEFAULT_STACK="dartwingers"
elif [[ "$(basename "$TARGET_DIR")" == "dartwingers" ]]; then
    DEFAULT_STACK="dartwingers"
else
    DEFAULT_STACK="flutter"
fi

while true; do
    read -r -p "Choose ADB stack (1-4, or press Enter for auto-detect): " stack_choice || stack_choice=4

    # Default to auto-detect if no choice
    if [ -z "$stack_choice" ]; then
        stack_choice=4
    fi

    case $stack_choice in
        1)
            COMPOSE_PROJECT_NAME="flutter"
            ADB_INFRASTRUCTURE_PROJECT_NAME="infrastructure"
            echo "📦 Selected: infrastructure stack (recommended)"
            break
            ;;
        2)
            COMPOSE_PROJECT_NAME="dartwingers"
            ADB_INFRASTRUCTURE_PROJECT_NAME="dartwingers"
            echo "📦 Selected: dartwingers stack"
            break
            ;;
        3)
            COMPOSE_PROJECT_NAME="flutter"
            ADB_INFRASTRUCTURE_PROJECT_NAME="shared-adb-infrastructure"
            echo "📦 Selected: shared-adb-infrastructure stack (legacy)"
            break
            ;;
        4)
            COMPOSE_PROJECT_NAME="$DEFAULT_STACK"
            ADB_INFRASTRUCTURE_PROJECT_NAME="infrastructure"
            echo "📦 Auto-detected: $DEFAULT_STACK compose / infrastructure ADB (recommended)"
            break
            ;;
        *)
            echo "❌ Invalid choice. Please enter 1, 2, 3, or 4."
            ;;
    esac
done

if [[ "$variant" == --dartwing ]]; then
    # A separate Compose project also isolates the service DNS name.
    COMPOSE_PROJECT_NAME="dartwing-$PROJECT_NAME"
fi

# Compose does not execute shell substitutions in env files.
awk -v project="$PROJECT_NAME" -v stack="$COMPOSE_PROJECT_NAME" \
    -v adb="$ADB_INFRASTRUCTURE_PROJECT_NAME" -v user="$CURRENT_USER" \
    -v uid="$CURRENT_UID" -v gid="$CURRENT_GID" '
    /^PROJECT_NAME=/ { print "PROJECT_NAME=" project; next }
    /^COMPOSE_PROJECT_NAME=/ { print "COMPOSE_PROJECT_NAME=" stack; next }
    /^ADB_INFRASTRUCTURE_PROJECT_NAME=/ { print "ADB_INFRASTRUCTURE_PROJECT_NAME=" adb; next }
    /^USER_UID=/ { print "USER_UID=" uid; next }
    /^USER_GID=/ { print "USER_GID=" gid; next }
    { gsub(/\$\(whoami\)/, user); print }
' .devcontainer/.env.base > .devcontainer/.env

# Keep optional shared tooling, without copying repository metadata.
SPECKIT_SOURCE="$SCRIPT_DIR/../../../../specKit"
if [[ -d "$SPECKIT_SOURCE" ]]; then
    shopt -s dotglob nullglob
    for path in "$SPECKIT_SOURCE"/*; do
        case "${path##*/}" in
            .git|.devcontainer|.env|.vscode|.gitignore|service) continue ;;
        esac
        cp -R "$path" .
    done
    shopt -u dotglob nullglob
fi

if [[ -f "$METADATA_HELPER" ]]; then
    # shellcheck source=/dev/null
    source "$METADATA_HELPER"
fi
if command -v initialize_project_metadata >/dev/null; then
    initialize_project_metadata "$PROJECT_PATH" "flutterBench" "devBenches" || fail "Metadata initialization failed."
else
    printf 'bench_category=devBenches\nbench_type=flutterBench\ncreated_date=%s\ncreated_by_user=%s\n' \
        "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$CURRENT_USER" > .workbench
fi
if [[ "$variant" == --dartwing ]]; then
    if [[ -f .workbench-metadata.json ]]; then
        jq '.project_info += {project_variant:"dartwing", multi_service:true, services:["app","service"]}
            | .dartwing_config = {has_dotnet_service:true, docker_compose_override:true,
              service_communication:"http://service:5000", exposed_ports:["8080"]}' \
            .workbench-metadata.json > .workbench-metadata.json.new
        mv .workbench-metadata.json.new .workbench-metadata.json
    else
        printf 'project_variant=dartwing\nmulti_service=true\nhas_dotnet_service=true\n' >> .workbench
    fi
    echo "Dartwing API health check from the app container: http://service:5000/health"
fi

printf 'Project created successfully: %s\nCompose project: %s\n' "$PROJECT_PATH" "$COMPOSE_PROJECT_NAME"
echo "Review .devcontainer/.env, ensure the shared ADB network is available, then reopen in the Dev Container."
