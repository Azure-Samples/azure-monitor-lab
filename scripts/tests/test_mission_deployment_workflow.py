import contextlib
import io
import json
import subprocess
import textwrap
import unittest
import urllib.error
import urllib.request
from pathlib import Path
from unittest.mock import patch


ROOT = Path(__file__).resolve().parents[2]
WORKFLOW = ROOT / ".github/workflows/deploy-lab.yml"


class InspectionTests(unittest.TestCase):
    def test_inventory_and_identity_checks_are_read_only(self):
        workflow = WORKFLOW.read_text()
        section = workflow.split(
            "- name: Inspect lab inventory and verify configured user identities", 1
        )[1]
        code = textwrap.dedent(
            section.split("python3 - <<'PY'\n", 1)[1].split("\n          PY", 1)[0]
        )
        config = {
            "subscriptionId": "sub",
            "resourceGroup": "rg",
            "grafanaAdminObjectId": "grafana",
            "consoleOperatorObjectIds": ["operator"],
        }

        for scenario in ("user", "group", "invalid", "forbidden"):
            with self.subTest(scenario=scenario):
                calls = []

                def az(args, **kwargs):
                    calls.append(args[1:])
                    if args[1:3] == ["resource", "list"]:
                        output = (
                            ["env-id"]
                            if "--resource-type" in args
                            else [{"type": "Microsoft.App/managedEnvironments"}]
                        )
                    elif args[1:3] == ["resource", "show"]:
                        return subprocess.CompletedProcess(args, 0, "Succeeded\n", "")
                    elif args[1:3] == ["account", "get-access-token"]:
                        output = {"accessToken": "test-token"}
                    else:
                        self.fail(f"Unexpected Azure command: {args[1:]}")
                    return subprocess.CompletedProcess(args, 0, json.dumps(output), "")

                def graph(request, timeout):
                    url = request.full_url
                    if scenario == "forbidden":
                        raise urllib.error.HTTPError(url, 403, "denied", {}, None)
                    if "grafana" in url and (
                        (scenario == "group" and "/users/" in url)
                        or scenario == "invalid"
                    ):
                        raise urllib.error.HTTPError(url, 404, "not found", {}, None)
                    return contextlib.nullcontext()

                result = None
                with patch.object(Path, "read_text", return_value=json.dumps(config)), \
                     patch.object(subprocess, "run", side_effect=az), \
                     patch.object(urllib.request, "urlopen", side_effect=graph), \
                     contextlib.redirect_stdout(io.StringIO()):
                    try:
                        exec(compile(code, "<inspection workflow>", "exec"), {})
                    except SystemExit as error:
                        result = str(error)
                self.assertEqual(result is None, scenario in ("user", "group"))
                if scenario == "forbidden":
                    self.assertIn("HTTP 403", result)
                self.assertTrue(all(call[:2] in (
                    ["resource", "list"],
                    ["resource", "show"],
                    ["account", "get-access-token"],
                ) for call in calls))

    def test_inspection_cannot_select_deployment(self):
        workflow = WORKFLOW.read_text()
        self.assertIn("!inputs.check_only && !inputs.inspect_only && inputs.confirm == 'DEPLOY'", workflow)
        self.assertIn("if: inputs.check_only && inputs.inspect_only", workflow)
        self.assertIn("properties.outputs.appInsightsName.value", workflow)

    def test_bsv2_profile_matches_in_preflight_and_deployment(self):
        workflow = WORKFLOW.read_text()
        profile = (
            "@{ VmSize = 'Standard_B2s_v2'; AksNodeVmSize = "
            "'Standard_D4as_v5'; VmssSize = 'Standard_B2s_v2' }"
        )
        self.assertEqual(workflow.count(profile), 2)


if __name__ == "__main__":
    unittest.main()
