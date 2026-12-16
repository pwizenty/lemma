# Out of the environment: Docker secrets and Spring `configtree`

For the mechanism **"secret files, no environment variables"**. Environment
variables leak into child processes, `docker inspect` and crash logs, which
is why §3.6's sources advise against them. Spring Boot 2.4+ reads a directory
of files as properties, one file per property, which is exactly what a Docker
secret mounts under `/run/secrets`.

## The property

The placeholder references a property named after the **file**:

```properties
# customer-core/src/main/resources/application.properties
spring.config.import=optional:configtree:/run/secrets/
spring.datasource.password=${customer-core-db-password}
apikey.validkeys=${customer-core-api-keys}
```

`optional:` keeps a developer's plain `./mvnw spring-boot:run` working when
the directory is absent; the placeholder then needs the value from
elsewhere, so tests keep their test-scoped values (`spring-placeholder.md`).

Keep the property line. Removing it and relying on the file alone would
reconstruct as *no credential fact* on the node, which the detection counts
apart rather than as clean.

## The compose file

```yaml
services:
  customer-core:
    secrets:
      - customer-core-db-password
      - customer-core-api-keys

secrets:
  customer-core-db-password:
    file: ./secrets/customer-core-db-password
  customer-core-api-keys:
    file: ./secrets/customer-core-api-keys
```

The files under `secrets/` are gitignored; a generator writes them
(`local-development.md`, one file per name instead of one `.env`), or
`sops-age.md` decrypts them. A file holds the value only, no trailing
newline: `printf '%s' "$value" > secrets/customer-core-db-password`.

A shared credential is one file mounted into every service that holds it:
the Customer Core's accepted list is one file, each caller's key another,
and the generator derives the list from the keys.

## Under Docker Swarm

The same compose file, with `external: true` secrets created by
`docker secret create`, keeps the values encrypted at rest in the Raft log
and mounts them in a tmpfs. Under plain Compose they are files on the host.
Say which applies in `REFACTORING-NOTES.md`.

## What the reconstruction sees

`valueForm = placeholder`, `placeholder = customer-core-db-password`: clean,
and the referenced name is a file rather than an environment variable. The
reconstruction does not yet record that distinction.

## Pitfalls

- A file name may not contain `.`; Spring maps `customer-core-db-password`
  to the property of that name, so hyphens are fine and dots are not.
- `spring.config.import` must be in `application.properties`, not in a
  profile file that the test profile replaces.
- The start gate reads `/run/secrets` inside the container; the host path in
  `file:` must exist before `docker compose up`, which is the generator's job.
