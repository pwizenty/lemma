---
name: resolve-centralized-authorization
description: Apply the refactoring "Use Decentralized Authorization" - make every microservice behind the gateway verify the request itself instead of trusting the gateway on its identity - for security smell §3.10 of Ponce et al. (2022). Use when LEMMA's smell detection reports Centralized authorization and a patch resolving it is wanted.
---

# Resolve centralized authorization

## What you are resolving

The application handles authorization only centrally, at the edge, while
the microservices behind it enact no authorization control of their own.
Ponce et al. (2022), *Smells and refactorings for microservices security*,
JSS 192:111393, §3.10: the services trust the gateway on its mere identity
- the confused deputy - and the edge is the one point whose compromise, or
whose bypass, compromises all of them. The refactoring the paper prescribes
is **Use Decentralized Authorization**: token-based authorization enforced
**by each microservice**, with a dedicated authorization server as the
issuer. The paper recommends the authorization server; what moves is the
*enforcement*, into every service. The edge keeps its check as a first
line.

In a Spring service that is one thing: the service's `SecurityFilterChain`
verifies the credential the edge already validated - the JWT the gateway
checked, propagated to the service; the API key the gateway accepted - and
refuses the request without it. The reconstruction reads that as
`RequestAuthentication` with a `mechanism` other than `none`, and the
edge's own check as `EdgeAuthorization(authorization = "enforced")` on the
gateway node.

## What you are given

The one finding for the **system**: the edge node(s) that enforce, the
services that trust them alone - the ones to change - the services that
already check, and the facts as the reconstructed LEMMA models state them.
They deliberately carry **no file paths**: locate the edge's configuration
(an `nginx.conf` with `auth_request`, a Spring Cloud Gateway's security
chain), each trusting service's security configuration, and the issuer or
key the edge validates against yourself.

**One proposal covers the whole system**, because the refactoring is one
architectural change: the services verify what the edge validates, so the
edge's configuration says what to verify, and a service done alone while
the rest still trust the edge leaves the confused deputy in place for them.

## Procedure

1. **Read what the edge checks.** `auth_request` to an auth service, a
   JWT validated by the gateway, an API key compared at the gateway. That
   is the credential the services will verify, and its issuer or key set
   is what they verify against.
2. **Propagate the credential.** The edge forwards the request with the
   original `Authorization` header intact, or re-issues an internal token
   it signs; never strips it. With nginx that is the default; with
   `auth_request` the subrequest result does not replace the header.
3. **Make each trusting service verify it**, `references/jwt-local-verification.md`
   for a token, `references/edge-and-service.md` for an API key: a
   `SecurityFilterChain` with `oauth2ResourceServer(jwt)` and the issuer or
   JWK-set URI from a property, or the API-key filter the system's other
   services already use, followed by `anyRequest().authenticated()` and the
   paths §3.1 lists as declared exceptions.
4. **Keep the per-operation rules**, `references/claims-to-roles.md`: the
   `hasRole` and `hasAuthority` rules §3.1 reconstructs survive only if the
   token's claims map onto the same authorities. A patch that replaces
   `hasRole("CUSTOMER")` with `authenticated()` moves the check in and
   weakens it, and §3.1's rule runs on the result.
5. **Keep the keys out of the repository.** The verifying key is public and
   fetched; the signing key stays with the issuer, from its environment; an
   API key's accepted set is a placeholder with no default. The verify step
   runs the §3.6 rule on the result.
6. **Leave the edge's check in place**, `references/issuer.md` where the
   edge needs to become an issuer that publishes keys. Switching the
   gateway's check off makes the system *look* decentralized and removes
   the first line; the verify step counts the enforcing edges before and
   after.
7. **Build and start.** The test suites of every affected service pass on a
   clean checkout with no `.env` and no key material; `docker compose up
   --build`; a request that reaches a formerly trusting service **directly,
   past the edge**, is refused without the credential and answered with it.
8. **Declare the probes.** In `REFACTORING-NOTES.md`, under a heading
   `## Probes`, first `- env: VAR1, VAR2` naming every environment variable
   that has to hold the credential for the stack to work, then one line per
   URL that reaches a formerly trusting service directly - its own port on
   the host, published on `127.0.0.1` for the probe if it is not published
   - as `- http://localhost:<port>/<path>`. The verify step sets every named
   variable to one throwaway credential, starts the stack, and expects each
   URL to answer `401` or `403` without it and to answer with it: the
   service, not the gateway, is what refused.

## Recipes

| What the system looks like | Recipe |
|---|---|
| The edge validates a JWT, the services trust it | `references/jwt-local-verification.md` |
| The edge checks an API key, the services trust it | `references/edge-and-service.md` |
| The edge asks an auth service that issues no verifiable token | `references/issuer.md` |
| `hasRole` / `hasAuthority` rules on the services | `references/claims-to-roles.md` |

## Definition of done

Stated in the recognition rules of the Microservice Reconstruction Framework,
because the patch is verified by re-reconstructing the system and re-running
detection. If MRF cannot read the change, the refactoring cannot be shown to
have worked - however correct it is.

**For the system you were given:**
- every service that trusted the edge alone reconstructs with a
  `RequestAuthentication` whose `mechanism` is not `none` and not
  `unresolved`, `scope = allRequests`: `oauth2ResourceServer` with `jwt`,
  or a named filter class registered in the chain bean
- the edge still reconstructs with `EdgeAuthorization(authorization =
  "enforced")`
- §3.1 reports no more operations anyone may invoke than before, and §3.6
  no more credentials kept in the repository

**And, not negotiable:**
- the test suite of every affected service passes on a **clean checkout of
  the patch**, with no `.env` and no generated key material
- the system starts, and every URL declared under `## Probes` - past the
  edge - refuses a request without the credential and answers one with it

## Pitfalls

Each one produces a patch that clears the finding and resolves nothing, or
that the toolchain cannot read.

- **Switching the edge off.** No enforcing edge, no finding - and no first
  line. The verify step fails a patch whose enforcing edges fell.
- **Weakening the rules to move the check in.** `authenticated()` in place
  of `hasRole(...)` checks who, not what. Map the claims; §3.1 counts.
- **Copying the signing key.** Every service with the issuer's private key
  is every service able to issue. The verifying key is the public half.
- **Trusting a header the edge adds.** `X-User-Id` set by the gateway is the
  gateway's identity again, with extra steps; a service that trusts it
  without verifying a signature checks nothing. Verify the token.
- **Stripping the credential at the edge.** A gateway that validates and
  then forwards without the header leaves the services nothing to verify.
- **A filter the reader cannot name.** `addFilterBefore(filters.build(), …)`
  from a helper reconstructs as `unresolved`: not done. Register the class
  itself in the chain bean.

## Never

- Never remove or weaken the edge's own check.
- Never put a private key, a key store or a client secret in a committed
  file.
- Never widen a `permitAll`, or replace a role rule with `authenticated()`.
- Never edit a `.services`, `.data` or `.operation` file. They are
  reconstructed output, not input.
- Never touch the transport (§3.7) or the credentials' storage (§3.6)
  beyond what moving the check in needs.
