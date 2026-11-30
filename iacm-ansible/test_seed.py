"""Offline seed tests: real Bash, jq and ssh-keygen, stubbed network commands."""

import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from urllib.parse import parse_qs, urlsplit

LAB = Path(__file__).resolve().parent
HOST = "iacm-ansible-target.ansible-lab.svc"
LEGACY_KEY_SECRET_ID = "iacm_ansible_workshop_key"
KEY_SECRET_ID = "iacm_ansible_workshop_key_file"
REPO = "iacm-ansible-workshop"
INVENTORY = "iacm_ansible_workshop_inventory"
PLAYBOOK = "iacm_ansible_workshop_playbook"
CODE = "/gateway/code/api/v1/repos"
ANSIBLE = "/gateway/iacm/api/orgs/testorg/projects/testproject/ansible"
INVENTORY_ROUTE = f"{ANSIBLE}/inventory/{INVENTORY}"
GROUP_ROUTE = f"{INVENTORY_ROUTE}/groups/workshop"
VARS_ROUTE = f"{INVENTORY_ROUTE}/vars"
SECRETS_API = "/gateway/ng/api/v2/secrets"
FILE_ROUTE = f"{SECRETS_API}/files"
KEY_FILE = KEY_SECRET_ID
LEGACY_KEY_FILE = "/harness/workshop_ssh_key"
KEY_VAR = "ansible_ssh_private_key_file"
KEY_UUID = "f164c2ae-df3d-41da-83cb-664cb3d6cc05"
OTHER_UUID = "d0674a66-8f84-4e2f-9ca5-b15728dc41e4"
OTHER_VAR = {"key": "ansible_user", "value": "workshop", "value_type": "string", "uuid": OTHER_UUID}


def stub(command, args):
    mode = os.environ["STUB_MODE"]
    scratch = Path(os.environ["TMPDIR"])
    existing = mode in {"again", "legacy", "repair-not-saved", "absolute-path"}
    existing_file = mode in {"again", "repair-not-saved"}
    group_update = scratch.parent / "group-updated"
    vars_created = scratch.parent / "inventory-vars-created"
    key_var = {"key": KEY_VAR, "value": KEY_SECRET_ID, "value_type": "secret", "file_name": KEY_FILE}

    def event(name):
        with Path(os.environ["STUB_EVENTS"]).open("a") as log:
            print(name, file=log)

    if command == "curl":
        method = args[args.index("--request") + 1]
        header_file = args[args.index("--header") + 1]
        assert header_file.startswith("@") and "synthetic-token" not in " ".join(args)
        headers = Path(header_file[1:])
        assert headers.stat().st_mode & 0o077 == 0
        assert "Harness-Account: testaccount\n" in headers.read_text()
        output = Path(args[args.index("--output") + 1])
        url = urlsplit(args[-1])
        assert url.netloc == "example.invalid"
        path = url.path
        event(f"{method} {path}")
        payload = json.load(sys.stdin) if "--data-binary" in args else None
        status, response = 200, {}
        if "--data-binary" in args:
            assert 'Content-Type: application/json' in args
        if path.startswith(SECRETS_API):
            assert parse_qs(url.query) == {"accountIdentifier": ["testaccount"], "orgIdentifier": ["testorg"],
                                           "projectIdentifier": ["testproject"]}
            assert 'Content-Type:' not in headers.read_text()
            response = {"data": {"secret": {"identifier": KEY_SECRET_ID, "type": "SecretFile"}}}
            if (method, path) == ("GET", f"{SECRETS_API}/{KEY_SECRET_ID}"):
                if not existing_file:
                    status, response = 400, {"code": "RESOURCE_NOT_FOUND_EXCEPTION"}
            else:
                expected = ("PUT", f"{FILE_ROUTE}/{KEY_SECRET_ID}") if existing_file else ("POST", FILE_ROUTE)
                assert (method, path) == expected
                assert 'Content-Type: application/json' not in args and "--data-binary" not in args
                key, = scratch.glob("*/id_ed25519")
                assert key.stat().st_mode & 0o077 == 0
                assert args[args.index("--form") + 1] == f'file=@"{key}"'
                spec = args[args.index("--form-string") + 1]
                assert spec.startswith("spec=") and json.loads(spec[5:]) == {"secret": {
                    "identifier": KEY_SECRET_ID, "type": "SecretFile", "name": "Workshop Ansible SSH Key File",
                    "orgIdentifier": "testorg", "projectIdentifier": "testproject",
                    "spec": {"secretManagerIdentifier": "harnessSecretManager"},
                }}
                status = 200 if existing_file else 201
        elif path.startswith(CODE):
            query = parse_qs(url.query)
            assert query["accountIdentifier"] == ["testaccount"]
            assert query["orgIdentifier"] == ["testorg"]
            assert query["projectIdentifier"] == ["testproject"]
            if path == f"{CODE}/{REPO}":
                if existing:
                    response = {"default_branch": "workshop/main"}
                else:
                    status = 403 if mode == "forbidden" else 404
            elif (method, path) == ("POST", CODE):
                assert payload["identifier"] == REPO and payload["readme"] and not payload["is_public"]
                status, response = 201, {"default_branch": "main"}
            elif path == f"{CODE}/{REPO}/content/hello-world.yml":
                assert query["git_ref"] == ["workshop/main" if existing else "main"]
                status = 200 if existing else 404
            elif (method, path) == ("POST", f"{CODE}/{REPO}/commits"):
                assert payload["branch"] == "main"
                assert payload["actions"] == [{"action": "CREATE", "encoding": "utf8", "path": "hello-world.yml",
                                               "payload": (LAB / "hello-world.yml").read_text()}]
            else:
                raise AssertionError("Unexpected Code request")
        elif (method, path) == ("GET", INVENTORY_ROUTE):
            if existing or (scratch.parent / "inventory-created").exists():
                # IaCM returns maps on read, even though it takes arrays on write.
                group_vars = {OTHER_UUID: OTHER_VAR}
                if mode in {"legacy", "repair-not-saved"} and not group_update.exists():
                    group_vars[KEY_UUID] = dict(key_var, uuid=KEY_UUID, value=LEGACY_KEY_SECRET_ID, file_name=None)
                response = {"data": {"groups": {"workshop": {
                    "name": "workshop", "hosts": {HOST: None}, "vars": group_vars,
                }}}}
            else:
                status = 404
        elif (method, path) == ("GET", f"{INVENTORY_ROUTE}/hosts"):
            response = {"hosts": [{"host_address": HOST}]}
        elif (method, path) == ("POST", f"{ANSIBLE}/inventory"):
            assert payload["identifier"] == INVENTORY and payload["type"] == "manual"
            group, = payload["groups"]
            assert group["identifier"] == "workshop" and group["hosts"] == [HOST]
            variables = {var["key"]: var for var in group["vars"]}
            assert variables["ansible_port"]["value"] == "2222"
            assert KEY_VAR not in variables
            (scratch.parent / "inventory-created").touch()
            status = 201
        elif (method, path) == ("GET", VARS_ROUTE):
            if mode == "again" or vars_created.exists():
                response = {"vars": [dict(key_var, uuid=KEY_UUID,
                                          file_name=None if mode == "repair-not-saved" else KEY_FILE)]}
            elif mode == "absolute-path":
                response = {"vars": [dict(key_var, uuid=KEY_UUID, value=LEGACY_KEY_SECRET_ID,
                                          file_name=LEGACY_KEY_FILE), OTHER_VAR]}
        elif path == VARS_ROUTE and method in {"POST", "PUT"}:
            expected_var = dict(key_var, uuid=KEY_UUID) if mode == "absolute-path" else key_var
            assert method == ("PUT" if mode == "absolute-path" else "POST")
            assert payload == {"vars": [expected_var]}
            vars_created.touch()
            status = 200 if method == "PUT" else 201
        elif (method, path) == ("PUT", GROUP_ROUTE):
            assert vars_created.exists()
            assert payload == {"name": "workshop", "hosts": [HOST], "vars": [OTHER_VAR]}
            group_update.touch()
        elif (method, path) == ("GET", f"{ANSIBLE}/playbook/{PLAYBOOK}"):
            status = 200 if existing else 404
        elif (method, path) in {("POST", f"{ANSIBLE}/playbook"), ("PUT", f"{ANSIBLE}/playbook/{PLAYBOOK}")}:
            assert payload.get("identifier") == (PLAYBOOK if method == "POST" else None)
            assert payload["repository"] == REPO and payload["repository_path"] == "hello-world.yml"
            assert payload["repository_branch"] == ("workshop/main" if existing else "main")
            assert not payload.get("repository_connector")
        elif (method, path) == ("GET", f"{ANSIBLE}/file"):
            assert parse_qs(url.query) == {"resource_type": ["playbook"], "identifier": [PLAYBOOK]}
            status = 404 if mode == "missing-file" else 200
        else:
            raise AssertionError("Unexpected IaCM request")
        output.write_text(json.dumps(response))
        print(status, end="")
    elif command == "harness":
        verb, noun, identifier = args[:3]
        event(f"harness {verb} {noun}")
        assert args[args.index("--org") + 1] == "testorg"
        assert args[args.index("--project") + 1] == "testproject"
        if verb == "get":
            sys.exit(0 if existing else 1)
        elif noun == "pipeline":
            rendered = Path(args[args.index("-f") + 1]).read_text()
            for text in ("projectIdentifier: testproject", "orgIdentifier: testorg", "namespace: ansible-lab",
                         "connectorRef: account.workshop_k8s", "type: IACMAnsiblePlugin", PLAYBOOK, INVENTORY):
                assert text in rendered
            assert "__" not in rendered
        else:
            raise AssertionError("Unexpected CLI command")
    elif command == "kubectl":
        assert args[:4] == ["--context", "test-context", "--namespace", "ansible-lab"]
        action = args[4]
        event(f"kubectl {action}")
        if action == "apply":
            manifest = sys.stdin.read()
            public_key, = scratch.glob("*/id_ed25519.pub")
            assert public_key.read_text().strip() in manifest
            assert "PRIVATE KEY" not in manifest and "type: ClusterIP" in manifest
        elif action == "rollout":
            assert args[5:7] == ["status", "deployment/iacm-ansible-target"]
        else:
            assert args[4:7] == ["get", "namespace", "ansible-lab"]


class SeedTest(unittest.TestCase):
    def run_seed(self, mode):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            scratch = root / "scratch"
            scratch.mkdir()
            for command in ("kubectl", "harness", "curl"):
                wrapper = root / command
                wrapper.write_text(f'#!/bin/sh\nexec "$TEST_PYTHON" "$TEST_SCRIPT" {command} "$@"\n')
                wrapper.chmod(0o700)
            events = root / "events"
            result = subprocess.run([str(LAB / "seed.sh")], text=True, capture_output=True, timeout=30, env={
                **os.environ, "PATH": f"{root}:{os.environ['PATH']}", "TMPDIR": str(scratch),
                "TEST_PYTHON": sys.executable, "TEST_SCRIPT": str(Path(__file__).resolve()),
                "STUB_EVENTS": str(events), "STUB_MODE": mode, "MY_HARNESS_ACCOUNT": "testaccount",
                "MY_HARNESS_ORG": "testorg", "MY_HARNESS_PROJECT": "testproject", "MY_HARNESS_SAT": "synthetic-token",
                "MY_HARNESS_BASE_URL": "https://example.invalid", "IACM_ANSIBLE_KUBE_CONTEXT": "test-context",
                "IACM_ANSIBLE_NAMESPACE": "ansible-lab", "IACM_ANSIBLE_CONNECTOR": "account.workshop_k8s",
            })
            output = result.stdout + result.stderr
            self.assertNotIn("PRIVATE KEY-----", output)
            self.assertNotIn("synthetic-token", output)
            self.assertEqual(list(scratch.iterdir()), [])
            return result, events.read_text().splitlines()

    def test_fresh_seed_connects_resources_before_creating_pipeline(self):
        result, events = self.run_seed("fresh")
        self.assertEqual(result.returncode, 0, result.stderr)
        order = [f"POST {CODE}", f"POST {CODE}/{REPO}/commits", f"POST {FILE_ROUTE}", "kubectl rollout",
                 f"POST {ANSIBLE}/inventory", f"POST {VARS_ROUTE}", f"POST {ANSIBLE}/playbook",
                 f"GET {ANSIBLE}/file", "harness create pipeline"]
        self.assertEqual([event for event in events if event in order], order)
        self.assertNotIn(f"PUT {GROUP_ROUTE}", events)
        self.assertNotIn("harness execute pipeline", events)

    def test_rerun_preserves_existing_repo_and_inventory_and_rotates_key(self):
        result, events = self.run_seed("again")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertFalse(any(event.startswith("POST ") for event in events))
        self.assertNotIn(f"PUT {GROUP_ROUTE}", events)
        self.assertIn(f"PUT {FILE_ROUTE}/{KEY_SECRET_ID}", events)
        self.assertIn(f"PUT {ANSIBLE}/playbook/{PLAYBOOK}", events)
        self.assertIn("harness update pipeline", events)

    def test_rerun_repairs_missing_key_path_without_recreating_inventory(self):
        result, events = self.run_seed("legacy")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertNotIn(f"POST {ANSIBLE}/inventory", events)
        create = events.index(f"POST {VARS_ROUTE}")
        self.assertEqual(events[create + 1:create + 4],
                         [f"GET {VARS_ROUTE}", f"PUT {GROUP_ROUTE}", f"GET {INVENTORY_ROUTE}"])
        self.assertLess(events.index(f"POST {FILE_ROUTE}"), create)
        self.assertLess(create + 3, events.index("kubectl apply"))

    def test_rerun_replaces_the_legacy_secret_reference_and_absolute_filename(self):
        result, events = self.run_seed("absolute-path")
        self.assertEqual(result.returncode, 0, result.stderr)
        update = events.index(f"PUT {VARS_ROUTE}")
        self.assertLess(events.index(f"POST {FILE_ROUTE}"), update)
        self.assertEqual(events[update + 1], f"GET {VARS_ROUTE}")
        self.assertLess(update + 1, events.index("kubectl apply"))
        self.assertNotIn(f"POST {ANSIBLE}/inventory", events)
        self.assertFalse(any(LEGACY_KEY_SECRET_ID == event.split("/")[-1] for event in events))

    def test_rerun_stops_before_rotating_key_if_path_did_not_persist(self):
        result, events = self.run_seed("repair-not-saved")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("IaCM did not return the expected workshop SSH key file variable", result.stderr)
        self.assertEqual(events[-2:], [f"POST {VARS_ROUTE}", f"GET {VARS_ROUTE}"])
        self.assertNotIn(f"PUT {GROUP_ROUTE}", events)
        self.assertNotIn(f"PUT {FILE_ROUTE}/{KEY_SECRET_ID}", events)
        self.assertNotIn("kubectl apply", events)

    def test_forbidden_repo_does_not_get_treated_as_missing(self):
        result, events = self.run_seed("forbidden")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("HTTP 403", result.stderr)
        self.assertEqual(events[-1], f"GET {CODE}/{REPO}")

    def test_unreadable_registered_playbook_blocks_pipeline_creation(self):
        result, events = self.run_seed("missing-file")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("could not read the registered playbook", result.stderr)
        self.assertEqual(events[-1], f"GET {ANSIBLE}/file")


class WorkshopSeedTest(unittest.TestCase):
    LABS = ["iacm-ansible", "template-sprawl", "payment-api-deployments", "analyze-error", "flexible-templates"]

    def run_workshop_seed(self, iacm_exit_status):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            entry = root / "seed.sh"
            entry.write_bytes((LAB.parent / "seed.sh").read_bytes())
            events = root / "labs"
            for lab in self.LABS:
                script = root / lab / "seed.sh"
                script.parent.mkdir()
                check = 'test "$IACM_ANSIBLE_NAMESPACE" = workshop || exit 1\n' if lab == "iacm-ansible" else ""
                status = iacm_exit_status if lab == "iacm-ansible" else 0
                script.write_text(f'#!/bin/sh\n{check}printf "%s\\n" {lab} >> "$TEST_EVENTS"\nexit {status}\n')
                script.chmod(0o700)
            result = subprocess.run(["bash", str(entry)], text=True, capture_output=True, timeout=10,
                                    env={**os.environ, "TEST_EVENTS": str(events), "IACM_ANSIBLE_NAMESPACE": "workshop"})
            return result, events.read_text().splitlines()

    def test_root_seed_runs_all_five_labs(self):
        result, labs = self.run_workshop_seed(0)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(labs, self.LABS)

    def test_root_seed_stops_before_other_labs_if_iacm_seed_fails(self):
        result, labs = self.run_workshop_seed(7)
        self.assertEqual(result.returncode, 7)
        self.assertEqual(labs, ["iacm-ansible"])


if __name__ == "__main__":
    if len(sys.argv) > 1 and sys.argv[1] in {"curl", "harness", "kubectl"}:
        stub(sys.argv[1], sys.argv[2:])
    else:
        unittest.main()
