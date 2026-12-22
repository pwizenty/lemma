# Security smells in service models

**How to run it: [`docs/smell-resolution-guide.md`](../docs/smell-resolution-guide.md)** — the Eclipse route, the shell route, verification, and what to do when it goes wrong.

Detects six smells of Ponce et al. (2022) in LEMMA models:
**Non-Secured Service-to-Service Communications** (§3.7), from the channel
facts, **Hardcoded secrets** (§3.6), from the credential facts,
**Insufficient access control** (§3.1), from the filter-chain facts,
**Publicly accessible microservices** (§3.2), from the exposure facts of
the deployment, **Unauthenticated traffic** (§3.8), from the
request-authentication facts beside the channel facts, and **Centralized
authorization** (§3.10), from what the edge enforces against what the
services check, over the whole system. One run, one report, because all six read the same models. Select one or more `.services`
files, **Detect security smells** from the context menu, and a Markdown report
lands beside the first of them and opens.

```
Findings                            11
Channels judged protected            0
Channels that could not be judged    0
Credentials kept in the repository  12
Nodes with no credential fact        3

### CustomerManagement → CustomerCore
- Channel: call to CustomerCore
- Why: the call uses http, which does not protect the channel
- Refactoring: Use Mutual TLS
- Evidence, as the models state it:
  - @javaWithSpring::_aspects.ServiceCall(target = "CustomerCore", …, scheme = "http", …)
  - @javaWithSpring::_aspects.ServerEndpoint(connector = "server", port = "8110", …, tlsEnabled = false)
```

A report rather than editor markers: a finding is about a **pair** of
microservices declared in two different files, so there is no single line to
mark — and the evidence is worth more than a squiggle.

## Where the decision belongs

ADR-0009 of the reconstruction framework puts the split: **MRF collects facts,
LEMMA decides the smell.** So nothing MRF writes is named `insecure` and nothing
carries a severity; this bundle reads the facts a model carries and judges them.

A finding carries no severity either. The literature does not rank these smells,
and inventing a ranking would put a judgement in the tool that belongs to
whoever reads it.

## What the channel rule decides

For every interaction between two microservices **of the application**:

| Channel | Judged from |
|---|---|
| A synchronous call | the scheme the caller uses, **and** whether the callee's connector accepts plaintext |
| A channel through a queue | the transport of the broker |

Four things it deliberately does:

- **A call to a third party is not this smell.** The paper's smell is about two
  microservices of the application, so an external target is neither a finding
  nor something this rule can clear.
- **A TLS call to a callee that also accepts plaintext is still a finding.** The
  smell is about the channel: a callee with a plaintext management connector can
  be reached over plaintext however this caller calls it.
- **A queue is judged once, from the producer's end.** Both ends carry the fact
  — it is one interaction, and judging both would double every asynchronous
  finding.
- **What cannot be decided is reported as undecided, never as secure.** A system
  that does not smell and a system whose facts were never reconstructed must not
  look alike. That is the difference between a rule and a guess.

Where TLS is in place but `clientAuth` is not `need`, the finding says so: the
paper's refactoring is *mutual* TLS because it also authenticates the peers,
which is what additionally mitigates §3.8 Unauthenticated traffic.

## What the credential rule decides

§3.6 is a credential kept in plain form in the configuration or the repository
instead of in a secret store. Its facts sit on the **nodes of the operation
model** - the configuration file is what a container ships, and the secret
store the refactoring moves a value into is a deployment concern - so this rule
reads the deployment (`--deployment`, or the operation model beside the
selected service models), and a run without one judges no credential and says
so. The operation model editor warns on the same aspects, through
`HardcodedSecretsValidator` in `de.fhdo.lemma.servicedsl.smells.validation`,
composed into the Operation DSL; both halves decide with `CredentialVerdict`.
The warning's quickfix asks which store to move (every credential cause of the
open models, the clicked one preselected) and where the values should rest
(`SecretMechanism`: `environment`, `sops`, `configtree`, `vault`), then
proposes through the same job as the §3.7 fix, with the skill
`resolve-hardcoded-secrets`.
One field decides it, and it is not the property's name:

| `valueForm` of a `ConfiguredCredential` | Outcome |
|---|---|
| `literal` | a **finding** - the value is in the repository |
| `placeholder` | judged clean; what the deployment puts behind the name is one level out |
| `placeholder` with `hasDefault = true` | a **finding** - `${DB_PASSWORD:sa}` is `sa` for whoever does not set the name, so the credential is in the repository under a form that reads as referenced |
| `empty` | **not decidable** - an empty password is a store's default on one system and injected on another |
| no such aspect on a node | **not looked at**, counted apart from the clean ones; an infrastructure node is always this |

`spring.datasource.password = sa` and
`spring.datasource.password = ${DB_PASSWORD}` are the same property under the
same name, and only the first is the smell. The last row is what keeps the
result honest: a service that holds no credential and a service whose
configuration was never read look identical in the models.

**Every entry names a property and never a value.** The fact carries none, by
design on the MRF side: a report that quoted the password would publish it into
one more place than the repository already does. A test asserts that no value of
the fixture reaches the report.

Findings group by the **store**, not by the property and not by the service:
moving every database password of a system into a secret store is one piece of
work however many services declare one. Two unrelated databases group as one
cause, because the fact names the kind of store and not the instance.

## What the access rule decides

§3.1 is a microservice that does not restrict who may invoke which of its
operations. Spring states the restriction at two levels, and the facts for
both sit in the **service model**: the `SecurityFilterChain` and `AccessRule`
aspects on the microservice - one rule per pattern of the chain, in the
chain's order - and the `PreAuthorize` aspect on an operation. The rule
judges **per operation**, matching its address against the patterns in their
order, the first match deciding as Spring decides; `/customers/**` against
`GET /customers/{id}` is this side's judgement (`PathPattern`), and the
reconstruction reports the pattern as written. The editor warns on the same
operations through `InsufficientAccessControlValidator`, and both decide with
`AccessVerdict`.

| What the facts state | Outcome |
|---|---|
| a `PreAuthorize` on the operation, and the chain enables method security | judged guarded |
| the chain declares no authorization at all (`authorization = none`) | a **finding** on every operation: every request is permitted |
| the first matching rule grants `authenticated`, `hasRole`, `hasAuthority` or `denyAll` | judged guarded |
| the first matching rule is `permitAll` from a named constant (`declaredOpen`) | **open on purpose** - clean, and listed |
| the first matching rule is `permitAll` written inline | a **finding**: open, and nothing says that was intended |
| the first matching rule is `unresolved`, or the chain could not be read | **not decidable** |
| no rule matches | **not decidable**: Spring Security 6 denies it and the chain before 5.7 permits it, and the models do not state the version |
| no `SecurityFilterChain` on the service | **not looked at**, counted apart |

The declared exceptions are listed, not reported: the sum of them is the
attack surface a system admits to, and whether that list is right is a
review question the detection cannot answer. The unmatched row is where the
rule departs from its plan, which called it a finding; a rule that guessed
the version would report a Spring 6 system as open.

Findings group by the **service** whose chain it is: closing the operations a
chain leaves open and stating the exceptions as such is one piece of work
however many doors are open.


## What the exposure rule decides

§3.2 is a microservice that should be reachable only from inside the
application and can be invoked from outside it. The facts are the
deployment's and sit in the **operation model**: on every node the
reconstruction looked at, a `NodeExposure` (`published`, `internal`,
`unresolved`), a `NodeRole` read from the Compose service and image names,
and one `PublishedPort` per `ports:` or `expose:` entry. The rule judges
**per node**, and the role is what lets it tell the refactoring from the
smell: a reverse proxy on port 80 and a backend on 8080 look alike in a
Compose file. The editor warns on the same nodes through
`PubliclyAccessibleValidator`, and both decide with `ExposureVerdict`.

| What the facts state | Outcome |
|---|---|
| published, and the role is `gateway`, `reverseProxy` or `frontend` | **reachable by design** - clean, and listed |
| published on every interface (no `bindAddress`, or `0.0.0.0`), any other role | a **finding** |
| published on the loopback interface only (`127.0.0.1`) | **reachable from the host alone** - clean, and listed |
| internal: `expose:` only, or no mapping at all | judged clean |
| unresolved: `network_mode: host`, or a mapping the reader could not read | **not decidable** |
| no `NodeExposure` on the node | **not looked at**, counted apart |

One cause per node, `exposure:<Node>`, because the Compose file states the
mapping per node; the refactoring - Add an API Gateway - is nevertheless one
change for the deployment, so one proposal carries every cause. The verdict
is about the Compose deployment only, and it cannot tell two Compose files
apart: a reverse proxy in a demonstration's own file reads as the
deployment's entry point, which the skill checks before routing through it.
A container the generator leaves out of the model - a frontend, which
deploys no reconstructed microservice - is not judged; its published port
is the remainder MRF's `exposure.md` states.

## What the authentication rule decides

§3.8 is a microservice that accepts a request without establishing who sent
it. The paper prescribes two refactorings and requires both - *Use Mutual
TLS* for the traffic between microservices, *Use OpenID Connect* for the
user context a request carries - so the smell has two halves. The facts
sit on the service in the **service model**: `RequestAuthentication`, one
per check the security chain registers or per mechanism it enables, with
`mechanism = none` for a chain that registers nothing; the `clientAuth` of
its `ServerEndpoint` connectors, §3.7's fact; and whether another
reconstructed microservice calls it, from the others' `ServiceCall` facts.
The editor warns on the same services through `UnauthenticatedTrafficValidator`,
and both decide with `AuthenticationVerdict`.

| Called by another service | Transport authenticates the caller | Request is checked | Outcome |
|---|---|---|---|
| yes | every connector `clientAuth = need` | a mechanism | judged authenticated |
| yes | every connector `clientAuth = need` | `none` | a **finding**: mutual TLS without a request check, its own row |
| yes | not every connector | a mechanism | a **finding**: a request check over an unauthenticated transport, which §3.7 reports too |
| yes | not every connector | `none` | a **finding**: nothing establishes who is asking |
| no | anything | a mechanism | judged authenticated: the transport half is the clients' TLS, which the models do not carry |
| no | anything | `none` | a **finding**: called by no service and checking nothing |
| any | anything | a mechanism `unresolved` | **not decidable** |
| yes | no connector fact | anything | **not decidable** |
| | | no `RequestAuthentication` | **not looked at**, counted apart |

The first column is where the rule departs from the plan, which required
both halves of every service: a service no other service calls is reached
by browsers and command lines, which hold no client certificate, so for it
the request half is the whole smell. One cause per service,
`authentication:<Service>`, and deliberately not §3.7's `endpoint:<Service>`
although the two share the door: a §3.7 patch secures the transport, a
§3.8 patch adds the check, and the verify step classifies a record by the
id's prefix; the request names the §3.7 cause as the transport half. Beside
the findings the rule lists **mismatches** - a callee demanding a mechanism
a reconstructed caller does not send - apart, because that is a broken
system or a reading gap and not this smell.

## What the authorization rule decides

§3.10 is, in the paper's words, an application that *"only handles
authorization centrally, typically at the edge, while it does not enact any
fine-grained authorization control at the microservices-level"*: the
services trust the gateway on its identity alone, the confused deputy. Two
facts straddle two models: what each gateway or reverse proxy enforces
(`EdgeAuthorization` on the edge node of the **operation model**, read from
the edge's own configuration) and whether each service checks requests
itself (`RequestAuthentication`, §3.8's fact in the **service models**; a
service introspecting a token at an authority still checks). The rule
judges **once, over the system**. The editor warns on the edge node's
`EdgeAuthorization` aspect through `CentralizedAuthorizationValidator`, and
both decide with `AuthorizationVerdict`.

| The edge | The services behind it | Outcome |
|---|---|---|
| enforces | some check nothing | a **finding**: centralized at the edge, naming the services that trust it alone |
| enforces | every one checks | clean: enforced at the edge and in every service |
| none, or no edge node | every one checks | clean: decentralized |
| none, or no edge node | some check nothing | **not applicable**: nothing is central, and what those services do not check is §3.8's and §3.1's finding |
| `unresolved`, none enforcing | | **not decidable**: the edge's configuration is not in the repository |
| | no service carries a `RequestAuthentication` | **not decidable** |

One cause for the system, `authorization:system`, because the refactoring -
token-based authorization enforced by each microservice, the issuer kept -
is one architectural change however many services trust the edge. The
smell is the inverse of the others: the edge checking is not the problem,
the edge checking *alone* is, and a patch that switches the edge off makes
the system look decentralized and removes the first line - the verify step
counts the enforcing edges before and after.

## What it found in Lakeside Mutual

```
3 synchronous calls   CustomerManagement, CustomerSelfService, PolicyManagement → CustomerCore
6 queue channels      CustomerSelfService ↔ PolicyManagement (5), PolicyManagement → RiskManagement
1 gRPC endpoint       RiskManagement serves 0.0.0.0:50051 bound with createInsecure
1 leg to the broker   RiskManagement consumes newpolicies over STOMP
                      ─────
                      11 findings, 0 protected, 0 undecided, 0 services unjudged
2 deployment nodes    SpringBootAdmin and Proxy deploy no reconstructed
                      microservice, so no channel of theirs was judged
```

Every one plaintext, over 4 root causes: the connectors of CustomerCore (3), the
broker over TCP (6), the connectors of RiskManagement (1), the broker over STOMP
(1).

The queue channel to RiskManagement is cross-technology: a Java producer and a
Node consumer, paired by queue name. The last two findings are the Node
consumer's own facts, and they were invisible until the technology model
declared an aspect for them — the service appeared in the models with no
communication fact at all, so **the count was 9 and nothing said that two
channels had not been looked at**. The gRPC endpoint is the sharper of the two:
the proposal guided by the models never touched it, and the unguided run
secured it, which is a difference no gate could see while the detector could
not either.

```
12 credentials on 5 nodes, every one stated in the repository, over 3 causes
   database   spring.datasource.password   AppContainer, CustomerCoreContainer,
                                           CustomerManagementBackendContainer,
                                           CustomerSelfServiceBackendContainer,
                                           PolicyManagementBackendContainer
   apiKey     apikey.validkeys             AppContainer, CustomerCoreContainer
              apikey.value                 the three other backends
   broker     spring.activemq.password     CustomerSelfServiceBackendContainer,
                                           PolicyManagementBackendContainer
                                           ─────
   0 referenced from the environment, 0 undecided, 3 nodes with no credential fact
```

Twelve rather than ten, because the compose file builds the Customer Core
twice - `customer-core` and the NGINX demonstration's `app` - and each
container ships the configuration. A credential is counted once per node that
ships it; the causes stay three. The three nodes with no fact are the Risk
Management server's container, whose `config.json` the reader does not open,
and the two infrastructure nodes, whose configuration is their own.

The service with no credential fact is **RiskManagement**, and it is the
clearest case for why that is counted apart rather than called clean: it *is*
configured for an authenticated broker - its `MessageQueue` aspect says
`credentialsConfigured = "true"` - and the credential sits in a `config.json`
that the configuration reader does not read. Reported as not looked at, which
is what it is.

Five of the system's properties match a substring pattern over `key`, `token` or
`user` and are **not** credentials: `apikey.header`, `token.header`,
`token.expiration`, `spring.datasource.username` and `spring.activemq.user`. A
classifier keyed on substrings would report more false positives than findings
on the one system whose positive case is real, which is why the name table keys
on the segments of a property name.

The negative case - a credential referenced rather than stated - exists nowhere
in either sample system, so it is fixture-only, exactly as every TLS case is.

```
18 operations anyone may invoke, on 2 services, over 2 causes
   CustomerManagement    6 operations   its filter chain declares no authorization
   PolicyManagement     12 operations   its filter chain declares no authorization
15 operations judged guarded            CustomerCore 7 behind anyRequest().authenticated(),
                                        CustomerSelfService 8 by @PreAuthorize("isAuthenticated()")
 4 operations open on purpose           CustomerSelfService's whitelist: /customers, /cities,
                                        /insurance-quote-requests, /auth
 0 not decidable
 1 service with no access-control fact  RiskManagement, Node, whose router the reader does not open
```

Both chains that authorize nothing say so in their own comment: *"In this
case, the API is accessible without authentication."* `POST /policies` is one
of the eighteen, and it is the operation §3.8's probe measured live as
reachable without a credential. The four declared exceptions include
`GET /cities/{postalCode}`, measured live as `200` without one - which is what
the list is for. The annotation path alone would have reported twenty-nine
operations of a system that authorizes through its chains; the chain facts are
what make the two services the finding and the other two clean.

Resolved end to end on 2026-12-16: two generated proposals, one per cause,
18 → 6 → 0, both REPAIR COMPLETE on six gates - each closing the chain with
the API key the system already uses, and each adding a §3.6 finding by doing
so, which the same report shows. MRF `validation/2026-12-16-access-control/`
holds the protocol and every artefact.

§3.8, from the same models at `622632f`:

```text
 3 services accepting unauthenticated requests
     CustomerCore         called by three services, checks an API key, every connector plaintext: the transport half, §3.7's cause
     CustomerManagement   called by no service, checks nothing: the request half
     PolicyManagement     called by no service, checks nothing: the request half
 1 judged authenticated  CustomerSelfService, a user token on a service no service calls
 0 not decidable
 1 with no authentication fact  RiskManagement, Node
 0 callers not sending what the callee demands  the three callers of the Core all send its key
```

The two backends whose chains §3.1 reports as authorizing nothing are the
two that check nothing on the request; `POST /policies`, measured live as
`200` without a credential, is on one of them. The Customer Core's finding
is the transport half of a door §3.7 already names, and the two reports say
so side by side.

§3.10, from the same models at `622632f`:

```text
 Authorization of the system       not applicable, no edge enforces
 1 edge node                       Proxy, the NGINX load-balancing demonstration: EdgeAuthorization none, it forwards everything
 2 services checking themselves    CustomerCore (an API key), CustomerSelfService (a user token)
 2 services checking nothing       CustomerManagement, PolicyManagement - §3.8's and §3.1's findings, listed apart
 1 with no authorization fact      RiskManagement, Node
```

Nothing is enforced at the edge, so nothing is central: the two backends
that check nothing are open, not trusting a gateway. The system on which
this smell would appear is one step away - §3.2's generated nginx gateway
with an `auth_request` in front of these two services - and the report
would then name them. The positive case is fixture-only,
`test/fixtures/authorization.operation` over `authorization.services`.

**§3.10 is open, to be returned to.** The rule has judged only a system
that does not have the smell, and no generated proposal has been measured.
It is done when the positive path has run end to end on the runnable
fixture system MRF's backlog lists (a gateway that authorizes in front of
services that do not) and a measured proposal is recorded.

## Where its view ends

Counting services with no communication fact catches a service the
reconstruction read and left without one. It does not catch a client that has no
service model at all, and Lakeside Mutual has two: the monitoring server, which
MRF skips as infrastructure, and an NGINX load-balancing demonstration, which it
does not read. Both are real clients of the Customer Core's connector — a
refactoring given the sources secured them, one given only the models did not.

So the detection answers the coverage question from the deployment instead:

```sh
tools/detect-smells.sh <models> --deployment <models>/operation
```

Every operation node that deploys no microservice a read service model declares
is reported as a **potential unmodelled client** — not as a finding. Nothing
there says such a node communicates, let alone insecurely; it says the detection
cannot see whether it does, which is what a report has to admit rather than
imply by silence.

## Checking it

```sh
# in this bundle, "Run As -> Java Application" on SmellDetectionTest, or:
java de.fhdo.lemma.servicedsl.smells.test.SmellDetectionTest

python3 ../de.fhdo.lemma.diagram.common/tools/check-bundle-requires.py .
```

354 checks, no database and no running Eclipse. The fixtures under `test/` carry
what no sample system has — TLS anywhere, a TLS broker, a callee with both kinds
of connector — because **neither Lakeside Mutual nor park-and-charge configures
TLS at all**. So the rule's *negative* case is fixture-only.

Every decision is defended by a mutation that turns it red:

| Decision | Reversed to | Checks that go red |
|---|---|---|
| a protected channel is cleared | report every call | 2 |
| the callee's connectors count | judge the caller's scheme alone | 2 |
| undecided is not secure | assume secure | 1 |
| a queue is judged once | judge both ends | 1 |
| a third party is not this smell | report it too | 1 |

## Structure

`NonSecuredCommunicationDetector`, `HardcodedSecretsDetector`,
`InsufficientAccessControlDetector`, `UnauthenticatedTrafficDetector` and
`CentralizedAuthorizationDetector` are each a function of a graph and
nothing else: no file system, no workspace, no Eclipse; the last takes the
operation graph as well and judges the system once rather than per service
or channel. They share nothing but the
report and `RootCause`, because the three smells have nothing in common - one
is about who talks to whom, one about what the repository holds, one about
who may walk through a service's door, so a service that calls nobody can have
either of the other two. `SmellReport` is a function of both results, and leaves the credential
section out entirely where that detection did not run. `DetectSmellsHandler` is
the shell that finds the selection, writes the report and opens it.

The `ServiceGraph` and its reader come from `de.fhdo.lemma.servicedsl.diagram`,
which this bundle requires. That makes a diagram bundle the host of the service
model reader, which is the shape of coupling `PlantUmlRenderer` had before it
moved to `de.fhdo.lemma.diagram.common` — two consumers do not justify
extracting it, a third would.

## What only Eclipse can confirm

Whether the menu entry appears on a `.services` selection and whether the
handler resolves in a running workbench. Both detectors and the report were
exercised headlessly against the models generated from the real database, and
produced the eleven channel findings, the twelve credential findings and the
eighteen open operations above.

## The second way: a warning in the model editor

`de.fhdo.lemma.servicedsl.smells.validation` warns in the editor where a
microservice interacts with another over an unprotected channel:

```
Non-Secured Service-to-Service Communications (Ponce et al. (2022) §3.7):
the call to CustomerCore is not secured - the call uses http, which does not
protect the channel. Suggested refactoring: Use Mutual TLS.
```

It is composed into the Service DSL's own validator, which is the **one line**
it needs of that bundle:

```xtend
@ComposedChecks(validators = #[NonSecuredCommunicationValidator])
class ServiceDslValidator extends AbstractServiceDslValidator {
```

The validation bundle requires only the metamodels, so nothing cycles — had the
rule lived here instead, the Service DSL would have had to require this bundle,
which requires it.

### Why the two ways cannot drift apart

Both decide with `ChannelVerdict`, a function of plain values with no model, no
EMF and no Xtext in it. The editor arrives there with facts read from resolved
cross-references; the command line arrives with facts read from parse trees. The
verdict is the same code.

### Why the editor judges better, not merely sooner

Inside a running Xtext a cross-reference resolves. So the validator follows
`required microservices` to the callee itself and reads its `ServerEndpoint`
aspects, where the command line has to match the target by name against what
the models wrote.

### Why a warning and not an error

The model is not wrong; the architecture has a risk. Ponce et al. do not rank
their smells, so the severity is a presentation choice rather than a finding —
which is also why a `Finding` from the command line carries none.
