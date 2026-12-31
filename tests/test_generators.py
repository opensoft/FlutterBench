"""Offline generator regression tests. No emulator or Docker daemon required."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[1]


class GeneratorTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.home = Path(temp.name)
        self.repo = self.home / "bench source"
        self.caller = self.home / "caller"
        self.caller.mkdir()
        self.log = self.home / "flutter.log"
        self.env = dict(HOME=str(self.home), PATH=f"{self.home}:{os.environ['PATH']}",
                        LOG=str(self.log), DOCKER_HOST="unix:///dev/null")
        tracked = subprocess.check_output(
            ["git", "-C", str(ROOT), "ls-files", "-z", "scripts/new-*-project.sh", "scripts/copy-flutter-template.sh",
             "template", "templates/dartwing"]).decode().split("\0")
        for name in filter(None, tracked):
            dst = self.repo / name
            dst.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(ROOT / name, dst)
        self.tool("flutter", """
echo "$* at $PWD" >> "$LOG"
if [[ $1 == create ]]; then
    [[ $2 == --project-name && $3 == "${PWD##*/}" && $4 == . ]] || exit 1
    [[ -z "$FAIL_CREATE" ]] || exit 3
    touch pubspec.yaml
elif [[ $1 == pub && -n "$FAIL_PUB" ]]; then
    exit 4
fi
""")
        self.tool("dart", "exit 0")

    def tool(self, name, script):
        exe = self.home / name
        exe.write_text("#!/bin/bash\n" + script)
        exe.chmod(0o755)

    def generate(self, *args, variant="flutter", fails=False):
        cmd = self.repo / "scripts" / f"new-{variant}-project.sh"
        proc = subprocess.run([cmd, *args], cwd=self.caller, env=self.env, input="\n",
                              text=True, capture_output=True, timeout=12)
        self.assertEqual(proc.returncode == 0, not fails, proc.stderr)
        self.assertEqual("created successfully:" in proc.stdout, not fails)
        self.assertEqual(list(self.caller.iterdir()), [])

    def render(self, project):
        config = project / ".devcontainer"
        lines = (config / "devcontainer.json").read_text().splitlines()
        spec = json.loads("\n".join(line for line in lines if not line.lstrip().startswith("//")))
        cmd = ["docker", "compose", "--env-file", ".env"]
        for filename in spec["dockerComposeFile"]:
            self.assertTrue((config / filename).is_file())
            cmd.extend(["-f", filename])
        cmd.extend(["config", "--format", "json"])
        model = json.loads(subprocess.check_output(cmd, cwd=config, env=self.env, timeout=20))
        self.assertEqual(spec["service"], "app")
        app = model["services"]["app"]
        self.assertTrue(app["init"])
        self.assertEqual(app["user"], f"{os.getuid()}:{os.getgid()}")
        return model

    def test_ordinary_project_excludes_machine_settings(self):
        for name in [".devcontainer/.env", ".devcontainer/docker-compose.override.yml",
                     ".vscode/launch.json", ".vscode/settings.json"]:
            (self.repo / "template" / name).write_text("private sentinel")
        self.generate("example")
        project = self.home / "projects/example"
        self.assertEqual(set(self.render(project)["services"]), {"app"})
        self.assertNotIn("sentinel", (project / ".devcontainer/.env").read_text())
        self.assertFalse((project / ".devcontainer/docker-compose.override.yml").exists())
        self.assertFalse((project / ".vscode/launch.json").exists())
        self.assertFalse((project / ".vscode/settings.json").exists())

    def test_dartwing_isolation_and_health(self):
        models = []
        for name in ("one", "two"):
            self.generate(name, variant="dartwing")
            project = self.home / "projects/dartwingers" / name
            model = self.render(project)
            models.append(model)
            app, api = (model["services"][key] for key in ("app", "service"))
            self.assertEqual(set(app["networks"]), {"api", "dartnet"})
            self.assertEqual(set(api["networks"]), {"api"})
            self.assertTrue(model["networks"]["api"]["internal"])
            self.assertTrue(api["init"])
            self.assertFalse(api.get("ports"))
            self.assertEqual(app["depends_on"]["service"]["condition"], "service_healthy")
            self.assertIn("/health", api["healthcheck"]["test"][-1])
            self.assertEqual(app["environment"]["SERVICE_API_URL"], "http://service:5000")
            self.assertEqual(api["command"][:2], ["dotnet", "run"])
            mount = api["volumes"][0]
            self.assertEqual((mount["type"], mount["target"]), ("bind", "/src"))
            self.assertEqual(Path(mount["source"]), project / "service")
            for src in ("Program.cs", "Dartwing.csproj"):
                self.assertTrue((project / "service" / src).is_file())
        self.assertNotEqual(models[0]["networks"]["api"]["name"], models[1]["networks"]["api"]["name"])

    def test_refresh_preserves_service_source_and_configuration(self):
        self.generate("api", variant="dartwing")
        project = self.home / "projects/dartwingers/api"
        source = project / "service/Program.cs"
        source.write_text("// user code")
        subprocess.run([self.repo / "scripts/copy-flutter-template.sh", self.repo / "template"],
                       cwd=project, env=self.env, check=True)
        self.assertIn("service", self.render(project)["services"])
        self.assertEqual(source.read_text(), "// user code")

    def test_relative_target_with_spaces(self):
        dest = self.home / "custom parent"
        dest.mkdir()
        self.generate("sample", "../custom parent", variant="dartwing")
        self.assertIn("service", self.render(dest / "sample")["services"])

    def test_occupied_and_invalid_destinations(self):
        parent = self.home / "projects"
        parent.mkdir()
        (parent / "already").mkdir()
        (parent / "dangling").symlink_to(self.home / "missing")
        for name in ("already", "dangling", "../escape", "/absolute", "bad name", "-option"):
            self.generate(name, fails=True)
        self.generate("sample", self.home / "absent", fails=True)
        self.assertFalse(self.log.exists())

    def test_blocked_default_never_invokes_flutter(self):
        (self.home / "projects").touch()
        for variant in ("flutter", "dartwing"):
            self.generate("sample", variant=variant, fails=True)
        self.assertFalse(self.log.exists())

    def test_flutter_creation_failure(self):
        self.env["FAIL_CREATE"] = "1"
        self.generate("example", fails=True)
        self.assertFalse((self.home / "projects/example/.devcontainer").exists())

    def test_required_copy_failure(self):
        (self.repo / "templates/dartwing/compose.dartwing.yaml").unlink()
        self.generate("api", variant="dartwing", fails=True)
        (self.repo / "template/.devcontainer/Dockerfile").unlink()
        self.generate("example", fails=True)

    def test_setup_with_and_without_pubspec(self):
        setup = self.repo / "template/.devcontainer/scripts/setup-flutter.sh"
        for present, failure in [(False, False), (True, False), (True, True)]:
            self.log.write_text("")
            if present:
                (self.caller / "pubspec.yaml").touch()
            result = subprocess.run(["bash", setup], env=dict(self.env, FAIL_PUB="1" if failure else ""),
                                    cwd=self.caller, capture_output=True, timeout=12)
            self.assertEqual(result.returncode != 0, failure)
            self.assertEqual(self.log.read_text().count("pub get at"), int(present))


if __name__ == "__main__":
    unittest.main()
