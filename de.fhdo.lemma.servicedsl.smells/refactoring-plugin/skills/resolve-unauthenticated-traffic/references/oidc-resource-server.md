# OpenID Connect: the service as a resource server

The paper's refactoring for the request half, for a system that has an
issuer - an authorization server the frontends already obtain a token
from, or one the deployment runs.

```java
@Bean
public SecurityFilterChain filterChain(HttpSecurity http) throws Exception {
    http
        .csrf(AbstractHttpConfigurer::disable)
        .authorizeHttpRequests(authorize -> authorize
            .requestMatchers(AUTH_WHITELIST).permitAll()
            .anyRequest().authenticated())
        .oauth2ResourceServer(oauth2 -> oauth2.jwt(Customizer.withDefaults()));
    return http.build();
}
```

```properties
spring.security.oauth2.resourceserver.jwt.issuer-uri=${OIDC_ISSUER_URI}
```

The reconstruction reads `oauth2ResourceServer(` in the chain as
`mechanism = oidc`. A caller sends the token it obtained as
`Authorization: Bearer <token>`; for service-to-service calls that is the
client-credentials grant, the client secret from the environment.

## When not to use it

A system with no issuer. A resource server whose `issuer-uri` points at a
URL the deployment does not serve passes every gate but *the system
starts* - which is exactly why that gate exists - and the deployment does
not get an identity provider from this patch. Where there is none, the
request half this skill delivers is `api-key-filter.md`, with the
mechanism the system already uses, and the notes say that OpenID Connect
is the paper's refactoring and why it was not applied.
