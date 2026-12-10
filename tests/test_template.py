"""Regras de segurança conferidas no ARM gerado pelo `bicep build`.

O linter cobre estilo e erros comuns; estes testes cobrem decisões do projeto
que o linter não conhece. Rode depois de `az bicep build --file infra/main.bicep
--outfile build/main.json`.
"""

import json
import pathlib
import re
import unittest

ROOT = pathlib.Path(__file__).resolve().parent.parent
COMPILED = ROOT / "build" / "main.json"

# Papel interno "Key Vault Secrets User" (mesmo ID em todo tenant).
KV_READER_ROLE = "4633458b-17de-408a-b874-0445c86b69e6"
# Papéis amplos que a identidade do app nunca deve receber.
BROAD_ROLES = {
    "8e3af657-a8ff-443c-a75c-2fe8c4bcb635",  # Owner
    "b24988ac-6180-42a0-ab88-20f7382dd24c",  # Contributor
    "00482a5a-887f-4fb3-b363-3b7fe8e74483",  # Key Vault Administrator
}


VARIABLE_REF = re.compile(r"^\[variables\('([^']+)'\)\]$")


def walk_resources(template):
    """Percorre recursos de todos os módulos (deployments aninhados).

    Devolve pares (recurso, template dono), para resolver variáveis do módulo.
    """
    resources = template.get("resources", {})
    items = resources.values() if isinstance(resources, dict) else resources
    for resource in items:
        yield resource, template
        nested = resource.get("properties", {}).get("template")
        if resource.get("type") == "Microsoft.Resources/deployments" and nested:
            yield from walk_resources(nested)


def resolve(value, template):
    """Troca "[variables('x')]" pela expressão da variável no mesmo template."""
    match = VARIABLE_REF.match(value)
    if match:
        return template.get("variables", {}).get(match.group(1), value)
    return value


class TemplateRules(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        if not COMPILED.exists():
            raise unittest.SkipTest("rode o bicep build antes (build/main.json)")
        cls.template = json.loads(COMPILED.read_text(encoding="utf-8"))
        cls.pairs = list(walk_resources(cls.template))

    def of_type(self, resource_type, with_template=False):
        found = [(r, t) for r, t in self.pairs if r["type"] == resource_type]
        self.assertTrue(found, f"nenhum recurso {resource_type}")
        return found if with_template else [r for r, _ in found]

    def test_secret_parameter_is_secure(self):
        param = self.template["parameters"]["demoSecretValue"]
        self.assertEqual(param["type"], "securestring")
        self.assertNotIn("defaultValue", param)

    def test_key_vault_uses_rbac_and_purge_protection(self):
        for vault in self.of_type("Microsoft.KeyVault/vaults"):
            props = vault["properties"]
            self.assertIs(props["enableRbacAuthorization"], True)
            self.assertIs(props["enablePurgeProtection"], True)
            self.assertNotIn("accessPolicies", props)

    def test_container_app_uses_only_user_assigned_identity(self):
        for app in self.of_type("Microsoft.App/containerApps"):
            self.assertEqual(app["identity"]["type"], "UserAssigned")

    def test_container_app_secrets_come_from_key_vault(self):
        for app in self.of_type("Microsoft.App/containerApps"):
            secrets = app["properties"]["configuration"]["secrets"]
            self.assertTrue(secrets)
            for secret in secrets:
                self.assertIn("keyVaultUrl", secret)
                self.assertIn("identity", secret)
                self.assertNotIn("value", secret, "valor de segredo embutido no app")

    def test_ingress_refuses_plain_http(self):
        for app in self.of_type("Microsoft.App/containerApps"):
            ingress = app["properties"]["configuration"]["ingress"]
            self.assertIs(ingress["allowInsecure"], False)

    def test_app_identity_gets_only_secret_reader_role(self):
        assignments = self.of_type("Microsoft.Authorization/roleAssignments", True)
        for assignment, template in assignments:
            role = resolve(assignment["properties"]["roleDefinitionId"], template)
            self.assertIn(KV_READER_ROLE, role)
            for broad in BROAD_ROLES:
                self.assertNotIn(broad, role)

    def test_no_container_registry_password(self):
        for app in self.of_type("Microsoft.App/containerApps"):
            for registry in app["properties"]["configuration"].get("registries", []):
                self.assertNotIn("passwordSecretRef", registry)

    def test_outputs_do_not_expose_secrets(self):
        for name, output in self.template.get("outputs", {}).items():
            self.assertNotIn("secure", output["type"].lower(), name)
            self.assertNotIn("secret", name.lower())


if __name__ == "__main__":
    unittest.main()
