# Supplying the value through Docker Compose

The compose file is committed, so a value in it is the smell one file out.
Two mechanisms keep the value out of the repository; use the first unless the
service already reads a secret file.

## `env_file`, gitignored

```yaml
services:
  customer-core:
    env_file:
      - .env            # gitignored; .env.example is committed with names only
    environment:
      - DB_PASSWORD     # the name alone: taken from the shell or .env, never a value
```

`environment:` with a bare name forwards the variable from the environment
compose runs in, which is where `.env` lands. Never write `DB_PASSWORD=sa`
under `environment:`.

Compose also reads a `.env` beside the compose file for `${…}` substitution
inside the compose file itself. Both uses are fine as long as `.env` is in
`.gitignore`.

## `secrets:`, file-based

For a service that can read a file - or where the value should not be in a
process environment at all:

```yaml
services:
  policy-management-backend:
    secrets:
      - activemq_password
    environment:
      - SPRING_ACTIVEMQ_PASSWORD_FILE=/run/secrets/activemq_password

secrets:
  activemq_password:
    file: ./secrets/activemq_password   # gitignored
```

Spring does not read `*_FILE` variables on its own. Either resolve the file in
a small `EnvironmentPostProcessor`, or keep to the `env_file` mechanism, which
needs no code. Prefer the latter for this refactoring: it is smaller, and the
reconstruction sees the placeholder either way.

## The broker

The embedded ActiveMQ of Lakeside Mutual takes its credentials from Spring
properties, so `spring.activemq.user`/`password` on the clients and the
broker's own configuration reference the same name:

```yaml
environment:
  - ACTIVEMQ_PASSWORD
```

on every service that touches the broker, including the Node consumer
(`node-config.md`).

## Relaxed binding

`SPRING_DATASOURCE_PASSWORD` in the environment sets
`spring.datasource.password` with no placeholder in the properties file. It
works, and the reconstruction cannot see it: the property would still read as
a literal (or be absent) and the finding would not clear. Keep the placeholder
in the properties file and name the variable as the placeholder does.

## `.gitignore`

Add, and check that the patch does not add the ignored files themselves:

```gitignore
.env
secrets/
```
