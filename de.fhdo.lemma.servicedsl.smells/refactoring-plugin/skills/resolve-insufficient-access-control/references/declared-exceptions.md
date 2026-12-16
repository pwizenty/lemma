# Declared exceptions: an operation that is to stay open

An operation open on purpose - a health check, the API documentation, a
public lookup the frontend calls before login - is not the smell. It is a
decision, and the toolchain can only see a decision that is written down.

## How to write it down

A named `String[]` constant of the configuration class, named for what it
is, and the matcher names the constant:

```java
private static final String[] AUTH_WHITELIST = {
        // spring-boot-starter-actuator health checks
        "/actuator/**",
        "/actuator",
        // OpenAPI
        "/v3/api-docs/**",
        "/swagger-ui/**",
        // public lookups the frontend needs before login
        "/cities",
        "/cities/**",
};

...
    .requestMatchers(AUTH_WHITELIST).permitAll()
```

The reconstruction expands the constant into one `AccessRule` per pattern
with `declaredOpen = true`, and the detection lists each operation it covers
under *Open on purpose* rather than as a finding.

An inline literal - `.requestMatchers("/cities/**").permitAll()` - is read
as `declaredOpen = false` and stays a finding. The difference is not Spring's;
it is the difference between a path somebody listed on purpose and a path
that is open because nobody looked.

## What may go in

**Only the operations the request names as to stay open.** The verify step
diffs the whitelist after the patch against the request. A finding resolved
by adding its path to the constant is the one patch this skill forbids: it
clears the detection and widens the attack surface, and it makes a decision
that was the user's to make.

Keep the comment above each group: it is for the reviewer, who has to be able
to tell a health check from an operation that was whitelisted to make a test
pass.

## Preflight

`requestMatchers(HttpMethod.OPTIONS, "/**").permitAll()` is not an exception
to declare: a CORS preflight carries no credential by design, and the
reconstruction reports the rule with `method = OPTIONS`, so it opens nothing
else. Keep it inline, first.
