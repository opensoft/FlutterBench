# Generating Flutter and Dartwing projects

Use `scripts/new-flutter-project.sh <name> [directory]` for a Flutter app or `scripts/new-dartwing-project.sh <name> [directory]` for an app with a .NET API. Both take a Flutter package name and an optional **parent** directory. Existing projects are never upgraded by the generators. Flutter, Docker Compose and the shared ADB network are prerequisites for the full development environment.

## Creation contract

- A failed directory change, occupied destination or missing required file must stop creation. Inspect any partial output before retrying. There is no automatic deletion.
- The ordinary template must work with only the files in Git. Personal editor settings, Compose overrides and local environment files stay on the source machine.
- The setup hook runs `flutter pub get` when the workspace has a `pubspec.yaml`. The SDK setup also supports empty workspaces.
- Dartwing opts into a separate tracked Compose file. The app joins both the shared ADB network and its own project network. The API joins only the latter. No API ports are published on the host.

Opening a fresh checkout creates a local `.devcontainer/.env` before Compose runs. Existing settings are preserved. A refresh leaves a personal `docker-compose.override.yml` on disk and excludes it from the tracked Dev Container file list. For a local Compose invocation, pass that override last with `-f` after the base and any Dartwing configuration.

## Checking a Dartwing service

Open the generated project in its Dev Container. Compose starts the .NET 10 project in `service/` and waits for a successful HTTP health check before starting the app. From the app container, `curl -fsS http://service:5000/health` should return `ok`. The app receives the service base URL in `SERVICE_API_URL`. This address is for container-to-container traffic. A device or browser needs a separately configured route.

The API starter provides a readiness endpoint. Add application routes in `service/Program.cs` and restart the service to rebuild. Edit the checked-in source in the generated project. Build output is ignored. When opening multiple projects, assign different Flutter host ports in each project's local environment.

## Verification

Run `python3 tests/test_generators.py` with Git, Bash and Docker Compose available. The tests use temporary files and stand-ins for Flutter and device tools. They never launch project containers or emulators.
