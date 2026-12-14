# A secret store: HashiCorp Vault through Spring Cloud Vault

For the mechanism **"secret store"**. The values rest in Vault, encrypted,
with access per service identity and an audit log; the services fetch them
at start. The largest of the mechanisms: it adds a container to the
deployment, a dependency to every Java service, and a bootstrap identity.

## The service

```xml
<!-- pom.xml, each Java service -->
<dependency>
    <groupId>org.springframework.cloud</groupId>
    <artifactId>spring-cloud-starter-vault-config</artifactId>
</dependency>
```

with the Spring Cloud BOM matching the Boot version (Boot 3.3 pairs with
Spring Cloud 2023.0.x).

```properties
# application.properties
spring.config.import=optional:vault://
spring.cloud.vault.uri=${VAULT_ADDR:http://vault:8200}
spring.cloud.vault.authentication=APPROLE
spring.cloud.vault.app-role.role-id=${VAULT_ROLE_ID}
spring.cloud.vault.app-role.secret-id-file=/run/secrets/vault-secret-id
spring.cloud.vault.kv.enabled=true
spring.cloud.vault.kv.default-context=customer-core
spring.datasource.password=${db.password}
apikey.validkeys=${api.keys}
```

Vault's `secret/customer-core` holds `db.password` and `api.keys`; the
properties reference those keys. `optional:` keeps tests and local runs
working without a Vault, with test-scoped values as in
`spring-placeholder.md`.

## The deployment

```yaml
services:
  vault:
    image: hashicorp/vault:1.17
    cap_add: [IPC_LOCK]
    environment:
      - VAULT_DEV_ROOT_TOKEN_ID        # development mode only, from .env
    ports: ["8200:8200"]
  customer-core:
    depends_on: [vault]
    secrets: [vault-secret-id]
    environment:
      - VAULT_ROLE_ID
secrets:
  vault-secret-id:
    file: ./secrets/vault-secret-id
```

`scripts/generate-secrets.sh` grows a second half: start Vault, write the
development secrets with `vault kv put secret/customer-core db.password=…
api.keys=…`, create the AppRole, and write its secret-id to
`secrets/vault-secret-id`. The start gate runs the script, so it has to be
idempotent and fast.

## The bootstrap identity

Every secret store leaves one credential outside itself: the identity a
service uses to reach the store. Here it is the AppRole secret-id, kept as a
Docker secret (`configtree-secrets.md`). That is one short-lived credential
per service instead of four passwords and three keys, and it is the one to
name in `REFACTORING-NOTES.md` as what remains.

## What the reconstruction sees

`valueForm = placeholder`, `placeholder = db.password`: clean. The
reconstruction cannot tell Vault from an environment variable; a `source`
fact on `ConfiguredCredential` is the addition that would. Until it exists,
the record has to say that the store is Vault, because the models do not.

## Never

- Never use Vault's dev mode root token for anything but the development
  compose file, and never commit it.
- Never fall back to a literal when Vault is unreachable: `optional:` means
  the import may be absent, and an absent value then fails the start, which
  is the right failure.
