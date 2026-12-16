# OAuth 2.0 resource server: where the system has an issuer

The paper's refactoring by name. Recorded here because it is what §3.1
prescribes; **not used on a system that has no OpenID Connect issuer**, and
neither sample system here has one. Introducing an issuer is §3.9's and
§3.10's refactoring, not this skill's.

## When the request names an issuer

```properties
spring.security.oauth2.resourceserver.jwt.issuer-uri=https://issuer.example/realms/app
```

```xml
<dependency>
    <groupId>org.springframework.boot</groupId>
    <artifactId>spring-boot-starter-oauth2-resource-server</artifactId>
</dependency>
```

```java
http
    .authorizeHttpRequests(authorize -> authorize
        .requestMatchers(AUTH_WHITELIST).permitAll()
        .anyRequest().authenticated()
    )
    .oauth2ResourceServer(oauth2 -> oauth2.jwt(Customizer.withDefaults()));
```

The chain is the same as in `spring-filter-chain.md`; what changes is what
puts the principal into the security context - a bearer token validated
against the issuer instead of a service's own filter.

## What the toolchain can and cannot verify

The chain's rules reconstruct as before, so the smell gate reads the result.
Whether the token is validated against the right issuer, with the right
audience, is not reconstructed: the `spring.security.oauth2.*` properties
are not read, and the start gate needs an issuer to bring up. State in
`REFACTORING-NOTES.md` which issuer the system expects and how the
verification was given one.
