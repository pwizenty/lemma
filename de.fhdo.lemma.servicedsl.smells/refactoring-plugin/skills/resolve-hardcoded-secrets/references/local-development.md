# Running the system after the patch

The refactoring moves values out of the repository, so the repository alone no
longer starts the system. Three things make that acceptable, and the patch
needs all three.

## 1. `.env.example`, committed, names only

```dotenv
# Copy to .env and fill in. Never commit .env.
DB_PASSWORD=
ACTIVEMQ_PASSWORD=
CUSTOMER_CORE_API_KEYS=
CUSTOMER_CORE_API_KEY=
```

Empty values, not placeholders, not the old values. A `.env.example` that
carries `DB_PASSWORD=sa` is the smell under a new file name, and the verify
step greps the patch for the old values.

## 2. `.env`, gitignored

```gitignore
.env
```

Write one in your worktree so you can start the system and run the start
gate; it is not part of the patch, and `git diff` will not include it.

## 3. A sentence in the README, and `REFACTORING-NOTES.md`

Where the README says how to start the system, add the step:

```
cp .env.example .env   # and fill in the values
docker compose up
```

In `REFACTORING-NOTES.md` list every name introduced, which services read
each, and which tests supply their own value.

## A generator, if the values are development-only

Where every value is a development credential that any developer may
generate - a database password for an in-memory H2, a broker password for an
embedded broker - a committed script may *generate* `.env` with random
values, as the mutual-TLS refactoring commits a script that generates
certificates:

```bash
#!/usr/bin/env bash
set -euo pipefail
[[ -f .env ]] && { echo ".env exists"; exit 0; }
random() { LC_ALL=C tr -dc 'A-Za-z0-9' < /dev/urandom | head -c 32; }
cat > .env <<EOF
DB_PASSWORD=$(random)
ACTIVEMQ_PASSWORD=$(random)
CUSTOMER_CORE_API_KEY=$(random)
EOF
```

The API key is shared by a checker and its callers, so generate it once and
write it to every name that must match.

## The clean checkout

The verify step applies the patch to a fresh worktree and builds there with
**no** `.env`. Every test must pass in that state (`spring-placeholder.md`,
*Tests*). The start gate runs afterwards, in a tree where the material may be
generated - so a generator script is found and run there, as the certificate
generators are, when it is named `generate*` at the root or one level below.
