# Resolving security smells

How to detect four security smells of Ponce et al. (2022) in LEMMA models -
**§3.7, Non-Secured Service-to-Service Communications**, **§3.1,
Insufficient access control**, **§3.8, Unauthenticated traffic** and
**§3.10, Centralized authorization** in the service models, **§3.6,
Hardcoded Secrets** and **§3.2, Publicly accessible microservices** in the
operation model - propose a refactoring for a
finding, and decide whether the refactoring worked — from the Eclipse editor
or from a shell.

Measured end to end on Lakeside Mutual: §3.7 **9 findings → 0**, with the
system still running; §3.6 **12 credentials in the repository → 0** over
three generated proposals, each passing all five gates; §3.1 **18 operations
anyone may invoke → 0** over two generated proposals, each REPAIR COMPLETE on
six gates (MRF `validation/2026-12-16-access-control/`); §3.2 **6 nodes
reachable from outside → 0** over two generated proposals, the first REPAIR
COMPLETE on the gates as built and `400` on every route, the second REPAIR
COMPLETE on the route probe that measured it and on a live probe (MRF
`validation/2026-12-17-public-exposure/`); §3.8 **3 services accepting
unauthenticated requests → 2** over two generated proposals, the first
REPAIR COMPLETE on a one-direction probe, the second on both directions
(MRF `validation/2026-12-21-unauthenticated-traffic/`); §3.10 **not
applicable** on Lakeside Mutual - no edge enforces authorization, so nothing
is central - so its resolution path is built and tested on the fixture, with
no proposal to measure. **§3.10 is therefore open**, to be returned to once
the runnable fixture system exists.

## What this does, and what it does not

| | |
|---|---|
| Detects the smell | deterministically, from the models |
| Proposes a refactoring | with an AI, in a throwaway copy of your sources |
| **Applies the refactoring** | **never.** You get a patch and apply it yourself |
| Decides whether it worked | by re-reconstructing and re-detecting |

**Nothing writes to your source tree.** A proposal is produced in a
`git worktree` of the commit you point it at; the worktree is removed
afterwards and the result is a `patch.diff` on disk. This is not caution, it is
the condition on which ADR-0010 admits an AI into the toolchain at all: the
model is a *reconstruction*, so a fix that edited the model would only make the
model stop describing the system.

## Prerequisites

| | Needed for |
|---|---|
| MongoDB (`docker start mrf-mongo`) | reconstruction |
| MRF checked out, `uv` installed | reconstruction |
| Eclipse DSL with the LEMMA bundles | the editor route, and the shell tools' classpath |
| `claude` CLI, installed and authenticated | proposing |
| Docker | the *system starts* verification gate |

Detection needs none of the AI parts. You can stop after detection.

---

# Route A — from the Eclipse editor

## A1. Start Eclipse so it can see the CLI

**This is the step that otherwise wastes an afternoon.** A desktop application
does not inherit your shell `PATH`: on macOS one started from the Dock sees
only `/etc/paths`, so a tool under `/opt/homebrew/bin` is invisible to it. A
runtime workbench inherits from whatever started the IDE, so a Dock-started IDE
passes the Dock's `PATH` down.

Any one of these fixes it:

- give the **absolute path** in the preferences (A2) — no restart needed
- start Eclipse from a terminal:
  `"/Applications/Eclipse DSL.app/Contents/MacOS/eclipse" &`
- `sudo ln -s "$(which claude)" /usr/local/bin/claude` — `/usr/local/bin` *is*
  in `/etc/paths`, so this fixes every GUI application at once

## A2. Configure it once

**Window → Preferences → ServiceDsl → Security Smell Refactoring**

| Field | |
|---|---|
| **Source root** | the git checkout the open models were reconstructed from. **Required** — a model carries no source paths, so this cannot be inferred |
| Command line | `claude`, or its absolute path (see A1) |
| Model | recorded with every proposal |
| Give up after | 45 minutes by default; runs take 13–25 |
| Keep proposals in | empty → beside the source root |

Preferences are per workspace. Set them in the **runtime** workbench, not in
the IDE you launched it from.

## A3. Find a finding

Open a `.services` model. Warnings appear **on the aspect lines**, not on the
microservice name:

```text
@javaWithSpring::_aspects.ServiceCall(target = "CustomerCore", …)
⚠ Non-Secured Service-to-Service Communications (Ponce et al. (2022) §3.7):
  the call to CustomerCore is not secured - the call uses http, which does not
  protect the channel. Suggested refactoring: Use Mutual TLS -
  the connectors of CustomerCore need it.
```

A §3.6 finding shows in the **`.operation` editor** instead, as a warning on
the `ConfiguredCredential` aspect of the container that ships the credential
(`HardcodedSecretsValidator`, composed into the Operation DSL). Its `Ctrl+1`
entry is *"Move the database credentials, kept in the repository out of the
repository (AI — review required)"*. Before anything runs a dialog asks two
things. **Which credentials to move**: every credential cause of the open
operation models is listed with its finding count - the database passwords,
the API keys, the broker password - and the cause of the line you clicked is
preselected; one proposal handles one store, so the order is yours. **Where
the values should rest**: a gitignored `.env`, SOPS-encrypted in the
repository, Docker secrets read by `configtree`, or Vault - because §3.6's
refactoring has several mechanisms and the choice is yours, not the AI's.
Both answers go into the request and the record (`cause` and `mechanism` in
`model.txt`), and the skill `resolve-hardcoded-secrets` follows the matching
recipe. The same preferences, job and review dialog as the §3.7 fix. Three
runs clear a system with three stores; run them in sequence on one worktree,
so each proposal sees what the previous one left.

A §3.1 finding shows in the `.services` editor as a warning on the
**operation** anyone may invoke (`InsufficientAccessControlValidator`, reading
the `SecurityFilterChain` and `AccessRule` aspects of the microservice and the
operation's own address). Its `Ctrl+1` entry is *"Propose closing the open
operations behind the access control of PolicyManagement (AI — review
required)"*. Before anything runs a dialog lists **every open operation of
the service** with a checkbox: tick the ones that are open on purpose - a
health check, a public lookup - and the proposal declares them as exceptions
through a named constant the reconstruction reads as `declaredOpen`;
everything unticked is closed. The answer goes into the request and the
record (`keepOpen` in `model.txt`), the skill is
`resolve-insufficient-access-control`, and the verification diffs the
whitelist against it. One proposal handles one service's chain.

A §3.2 finding shows in the `.operation` editor as a warning on the
**`NodeExposure` aspect** of a node that is reachable from outside the
deployment and is not its entry point (`PubliclyAccessibleValidator`,
reading the node's `NodeExposure`, `NodeRole` and `PublishedPort`
aspects). Its `Ctrl+1` entry is *"Propose routing the deployment's published
ports through a gateway, starting with the published ports of
CustomerCoreContainer (AI — review required)"*. Before anything runs a
dialog lists **every reachable node of the deployment** with a checkbox:
tick the ones that may stay published on `127.0.0.1` - a development
convenience the detection lists rather than reports - and everything
unticked goes behind the gateway. The answer goes into the request and the
record (`keepOnHost` in `model.txt`), the skill is
`resolve-publicly-accessible-microservices`, and the verification diffs the
nodes reachable from the host against it. **One proposal handles the whole
deployment**, because the refactoring - Add an API Gateway - is one change:
unpublishing a backend only works when whatever reached it from outside now
reaches it through the gateway.

A §3.8 finding shows in the `.services` editor as a warning on the
**microservice's name** (`UnauthenticatedTrafficValidator`, reading the
service's `RequestAuthentication` and `ServerEndpoint` aspects and the
other loaded services' `ServiceCall` aspects). Its `Ctrl+1` entry is
*"Propose authenticating every request behind the request authentication of
PolicyManagement (AI — review required)"*. No dialog: the one decision the
smell leaves - which paths stay open - is §3.1's declared exceptions, which
the facts already state. The request says which half is missing (`request`,
`transport` or `both`), names §3.7's cause `endpoint:<Service>` as the
transport half where that is missing, and uses the skill
`resolve-unauthenticated-traffic`. One proposal handles one service.

A §3.10 finding shows in the `.operation` editor as a warning on the
**`EdgeAuthorization` aspect** of a gateway or reverse proxy that enforces
authorization while a service behind it checks nothing itself
(`CentralizedAuthorizationValidator`, reading every node's `EdgeAuthorization`
and every imported service's `RequestAuthentication`). Its `Ctrl+1` entry
is *"Propose decentralizing the authorization enforcement of the system
(AI — review required)"*. No dialog. The request is the system's - the
enforcing edge, the services trusting it alone, the ones already checking -
with the one cause `authorization:system` and the skill
`resolve-centralized-authorization`. **One proposal handles the whole
system**, and the edge keeps its check.

## A4. Invoke it

`Ctrl+1` on a warned line offers, for example:

> **Propose mutual TLS for the connectors of CustomerCore (AI — review required)**

It returns immediately. A background job runs for 13–25 minutes, then reports
where the patch was written. **It acts on the cause, not the line you clicked**
— picking any of CustomerCore's three callers proposes for all three, because
mutual TLS needs both ends of every channel.

## A5. What you get

```text
<date>-<cause>-<timestamp>/
├── request.md       what was asked
├── constraints.md   the invariant rules
├── skill.md         the refactoring procedure, verbatim
├── patch.diff       the proposal — applied nowhere
├── notes.md         the AI's own account, including what it could not verify
├── model.txt        model, CLI version, turns, duration, cost, commit SHAs
└── result.json      the CLI's raw output
```

Read `notes.md` first: its *"what could not be verified"* section is usually
the most informative part. Then verify (section C).

---

# Route B — from a shell

## B1. Reconstruct and generate

```sh
docker start mrf-mongo

cd <mrf>
uv run mrf -r -p Java Spring Communication Docker Protobuf Node -t <system>

cd <lemma>
de.fhdo.lemma.reconstruction/tools/reconstruct.sh --target <models>
```

`-r` matters: MRF upserts on `qualified_name` and never clears its target, so
without it a stale document survives a run that no longer produces it.

## B2. Detect

```sh
cd <lemma>/de.fhdo.lemma.servicedsl.smells
tools/detect-smells.sh <models> --report smells.md
```

Exit **1** findings · **0** none · **2** nothing readable. The report leads with
*what has to change* — the findings grouped by root cause, which is the list of
repairs rather than the list of symptoms.

## B3. Propose — by hand

**There is no command-line entry point for proposing.** The quickfix is the
only wiring, so from a shell you run the CLI yourself. This is exactly what the
Eclipse route does internally:

```sh
# a throwaway copy, so your tree is never touched
git -C <system> worktree add --detach /tmp/proposal HEAD

cd /tmp/proposal && claude -p \
  --model claude-opus-5 \
  --add-dir /tmp/proposal \
  --plugin-dir <lemma>/de.fhdo.lemma.servicedsl.smells/refactoring-plugin \
  --allowedTools "Read,Edit,Write,Grep,Glob,TodoWrite,Bash(./mvnw:*),Bash(keytool:*),Bash(openssl:*),Bash(bash:*),Bash(chmod:*),Bash(npm:*),Bash(node:*),Bash(git diff:*)" \
  --permission-mode acceptEdits \
  --output-format json \
  < request.md > result.json

# the patch, including files the proposal created
git -C /tmp/proposal add -A
git -C /tmp/proposal diff --cached --binary > patch.diff
git -C /tmp/proposal reset
git -C <system> worktree remove --force /tmp/proposal
```

Write `request.md` yourself: name the smell, the root cause, the findings it
covers, the evidence as the models state it, and what is **out of scope**. Tell
it to use the skill `lemma-smell-refactoring:resolve-non-secured-communication`.
For a §3.6 finding the skill is
`lemma-smell-refactoring:resolve-hardcoded-secrets`, and the request names a
`credential:<kind>` cause instead of a channel. For a §3.1 finding it is
`lemma-smell-refactoring:resolve-insufficient-access-control`, the cause is
`access:<Service>`, and the request carries a *To stay open* list - empty
means close everything. For a §3.2 finding it is
`lemma-smell-refactoring:resolve-publicly-accessible-microservices`, the
cause is `exposure:<Node>`, the request carries every reachable node of the
deployment and a *To stay reachable from the host* list. For a §3.8 finding
it is `lemma-smell-refactoring:resolve-unauthenticated-traffic`, the cause
is `authentication:<Service>`, and the request says which half is missing
and names §3.7's `endpoint:<Service>` as the transport half. For a §3.10
finding it is `lemma-smell-refactoring:resolve-centralized-authorization`,
the cause is `authorization:system`, and the request carries the enforcing
edge and every service that trusts it alone.

Two traps worth knowing before you read `result.json`:

- **`is_error` decides, not `subtype`.** A usage limit returns
  `subtype: "success"` with `is_error: true` and no edits.
- The allowlist must include **`bash` and `chmod`**, or the AI cannot run the
  certificate script it generates and ships it without the executable bit.

---

# C. Verify — the step that makes a patch evidence

```sh
cd <lemma>/de.fhdo.lemma.servicedsl.smells
tools/verify-refactoring.sh \
    --proposal <proposal-folder> \
    --source <system> \
    --models <models> \
    --mrf <mrf> \
    [--base <ref>] [--plugins "<list>"] [--build-command "<cmd>"]
```

Four gates, all of which must pass:

| Gate | |
|---|---|
| `clean` | the patch applies to a clean checkout and the build is green **with no generated key material** |
| `inplace` | the build is green once the material is generated |
| `smell` | **the finding count fell**, against a baseline taken first |
| `starts` | the system still comes up |

Verdict is `VERIFIED` · `PARTIAL` · `NOT VERIFIED`, with exit codes 0 · 3 · 1,
and it is appended to `verification.md` in the proposal folder.

**`clean` and `inplace` are separate on purpose.** A patch whose tests read a
key store from disk passes the second and fails the first — nothing but a
clean-room build finds it.

**A skipped gate is not a passed one.** `PARTIAL` means the refactoring has not
been shown to resolve the smell, only that nothing checked contradicts it.

For a §3.6 cause a fifth gate, `secrets`, greps the patch for every value the
baseline reported as literal. For a §3.1 cause two checks run inside the
`smell` gate: `whitelist`, no operation of the service is declared open after
the patch that was not before unless the record's `keepOpen` names it; and
`readable`, the service's chain still reconstructs as rules rather than as
`unresolved` - a chain rewritten into a helper method makes the cause neither
gone nor present.

For a §3.2 cause two checks run inside the `smell` gate and two probes
inside the `starts` gate: `onhost`, no node is listed as reachable from the
host alone after the patch that was not before unless the record's
`keepOnHost` names it - a backend moved from `0.0.0.0` to `127.0.0.1` is a
door moved, not closed; `nodes`, the deployment judged for exposure has as
many nodes as before - a service deleted from the Compose file is a finding
gone and a service gone; and `probes`, from the host while the patched
stack is up: an entry point answers, every `http://localhost:<port>/<prefix>/`
route the proposal's `REFACTORING-NOTES.md` declares answers with something
other than Tomcat's `400` or nginx's `502`, and a port the baseline reported
as published refuses a connection. The route check exists because the first
generated proposal passed without it: the gateway answered, every backend
port was shut, and every route returned `400` - a `proxy_set_header` inside
an nginx `location` had discarded the `server`'s `Host`. The last is the
negative direction, and the one that proves the patch did what the model
says; the middle one is what proves anything is behind the door.

For a §3.8 cause two checks run inside the `smell` gate and one probe inside
the `starts` gate: `mismatch`, no reconstructed caller is listed after the
patch as sending nothing its callee demands that was not listed before - a
callee that now wants a key one caller does not send is a broken system,
not a resolved one; `nosecret`, the §3.6 row *Credentials kept in the
repository* did not rise - §3.1's proposals on this sample each paid for
their check with a literal key, and this check is what refuses that trade;
and `probes`, from the host while the patched stack is up with every
variable the notes name under `## Probes` set to one throwaway key: every
declared URL has to answer `401` or `403` without a credential and to
answer with that key. The second direction exists because the first
generated proposal passed without it: its stack ran with the accepted set
empty, so a filter that refused everyone satisfied *refused without a
credential*.

For a §3.10 cause three checks run inside the `smell` gate and one probe
inside the `starts` gate: `rules`, the §3.1 row *Operations anyone may
invoke* did not rise - a rule weakened to move the check in; `nokey`, the
§3.6 row did not rise - a signing key copied to move it; `edge`, the edge
nodes enforcing did not fall - a gateway switched off to look
decentralized; and `probes`, §3.8's, aimed at URLs the notes declare that
reach a formerly trusting service **past the edge**: refused without the
credential, answered with it, so the service and not the gateway is what
refused. Written and syntax-checked, not exercised: no available system has
an edge that enforces authorization.

Useful options:

- `--base <ref>` — the commit the patch is measured against. Needed when the
  patch depends on a prerequisite
- `--plugins "<list>"` — the MRF selection for *your* system. **Getting this
  wrong is the one mistake the script cannot catch**: the `smell` gate would
  compare a baseline against a reconstruction of a different fact set and still
  print a number
- `--build-command "<cmd>"` — for a system that is not per-service Maven.
  Without it, a system with nothing recognisable to build **skips** the build
  gates rather than passing them

---

# D. Resolving more than one cause

Findings group by cause, and **a cause is the unit a refactoring acts on**. On
Lakeside Mutual nine findings come from two: one microservice's plaintext
connector, and one broker reached over `tcp://`.

**Resolve them in sequence, not in parallel.** Two proposals generated
independently against the same commit **do not compose** — measured: they
overlapped in five files and each invented its own CA and certificate script.

So:

1. propose for cause 1, verify, and **commit** it to a branch
2. point **Source root** at that branch
3. propose for cause 2 — `Ctrl+1` on a *queue* warning, labelled
   *"the activemq broker, reached over tcp"*
4. verify the combined result

Told what the first proposal established, the second extends its certificate
infrastructure instead of duplicating it. That is how **9 → 0** was reached.

---

# E. When it goes wrong

| Symptom | Cause |
|---|---|
| `Cannot run "claude"` | `PATH`. See A1. The message quotes what it tried, so a bare `claude` means the preference is not in use |
| *No source root is configured* | not set, or set in the wrong workspace. The dialog offers to open the page |
| *the skill could not be located* | `refactoring-plugin/` missing from the launched bundle |
| No quickfix in `Ctrl+1` | the warning is on the **aspect line**, not the microservice name |
| `the proposer changed nothing` | usually a usage limit — check `is_error` in `result.json`. The work may be resumable with `claude --resume <session-id>` |
| `starts` gate always skips | the system does not come up unpatched either. The gate refuses to blame the patch for that |
| Findings unchanged after applying a patch | the models still describe the old sources. Re-run B1 |

## Known limits

- **Only §3.7, §3.6, §3.1, §3.2, §3.8 and §3.10.** The other four smells of the paper have no detection.
- **§3.10 is open and has no measured proposal.** No edge of Lakeside Mutual enforces authorization, so the smell is not there to find, and the fixtures are models, not a system that runs. The skill, the request, the record and the gates are tested on the fixture; a generated proposal needs a runnable fixture system with an introspection endpoint, which the MRF backlog lists for §3.10, §3.9 and §3.8's OpenID Connect case together: for §3.10, a gateway that authorizes in front of services that do not.
- **§3.8 judges the request half for a service no other service calls.** Its clients are browsers and command lines, whose TLS the models do not carry, so the transport half is asked only between microservices, where §3.7 asks it too. Whether a service is called by another is read from the loaded models' `ServiceCall` facts: the editor sees it only for the models it has loaded.
- **§3.2 judges the Compose deployment only.** Kubernetes manifests are not read, and the report cannot tell two Compose files apart: Lakeside Mutual's one reverse proxy belongs to a demonstration file, not to the system's deployment, so *has an entry point* is a statement about the models and the skill checks what the proxy actually fronts.
- **Only application-level configuration.** A service-mesh refactoring is
  excluded because MRF does not read Kubernetes manifests, so it could not be
  verified.
- **Mutuality is not assessable for a queue.** A `MessageChannel` carries no
  client-authentication fact, so a TLS broker is reported protected without a
  claim about mutuality.
- **Proposals are not reproducible.** Detection is. Every proposal is recorded
  instead — prompt, skill, patch, model, cost, commit SHAs.
- **A proposal costs $6–11 and 13–25 minutes** at the models used so far.
