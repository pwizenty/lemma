# Encrypted in the repository: SOPS with age

For the mechanism **"encrypted in the repository"**. The values stay in the
repository as ciphertext, decrypted at run time into the gitignored `.env`
the compose file reads. Use this on top of `spring-placeholder.md` and
`compose-secrets.md`: the placeholders and the `env_file` are the same; what
changes is where the `.env` comes from.

## Files

| File | Committed | Holds |
|---|---|---|
| `.sops.yaml` | yes | the recipients: one `age` public key per developer or deployment |
| `secrets.enc.env` | yes | the names with **encrypted** values; SOPS leaves the names readable |
| `.env` | no (gitignored) | the decrypted values, written by the script below |
| `scripts/decrypt-secrets.sh` | yes | `sops --decrypt secrets.enc.env > .env` |
| `.env.example` | yes | the names only, for a reader without a key |

```yaml
# .sops.yaml
creation_rules:
  - path_regex: secrets\.enc\.env$
    age: age1examplepublickey0000000000000000000000000000000000000000000
```

```bash
#!/usr/bin/env bash
# scripts/decrypt-secrets.sh - write .env from the encrypted secrets
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
command -v sops >/dev/null || { echo "sops is not installed"; exit 1; }
sops --decrypt secrets.enc.env > .env
echo "wrote .env with $(grep -c = .env) secret(s)"
```

## Generating the initial file

You cannot encrypt for a key you do not have. In the worktree, generate a
development key pair, commit **the public key only** in `.sops.yaml`, and
write the private key's path into `REFACTORING-NOTES.md` so the user can
replace it:

```bash
age-keygen -o .sops-dev-key.txt          # gitignored; private key for development
grep -o 'age1[a-z0-9]*' .sops-dev-key.txt   # the public key for .sops.yaml
SOPS_AGE_KEY_FILE=.sops-dev-key.txt sops --encrypt secrets.env > secrets.enc.env
rm secrets.env
```

Add `.sops-dev-key.txt` to `.gitignore`. The verify step's start gate needs
`.env`: name the script `scripts/generate-secrets.sh` as well, or keep the
generator from `local-development.md` beside the decrypt script - a clean
checkout without the private key still has to start with generated values.

## What the reconstruction sees

Nothing new. `application.properties` keeps `${NAME}`, the fact stays
`placeholder`, the verdict stays clean. The gain is at rest in the
repository, which §3.6's refactoring asks for and the detection cannot
measure. Say so in `REFACTORING-NOTES.md`.

## Never

- Never commit `.env`, `secrets.env` or the private key.
- Never put a value into `.env.example`, a comment or the notes.
