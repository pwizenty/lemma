# Local verification of a signed token

The recipe for a service that trusts the gateway today: the standard Spring
resource server with a JWT - the same token the gateway validated,
forwarded to the service - verified against the issuer's public keys,
fetched once.

## The chain

```java
@Bean
public SecurityFilterChain filterChain(HttpSecurity http) throws Exception {
    http
        .csrf(AbstractHttpConfigurer::disable)
        .sessionManagement(s -> s.sessionCreationPolicy(SessionCreationPolicy.STATELESS))
        .authorizeHttpRequests(authorize -> authorize
            .requestMatchers(AUTH_WHITELIST).permitAll()       // §3.1's declared exceptions, unchanged
            .requestMatchers("/admin/**").hasRole("ADMIN")      // the rules, unchanged
            .anyRequest().authenticated())
        .oauth2ResourceServer(oauth2 -> oauth2.jwt(jwt -> jwt
            .jwtAuthenticationConverter(claimsToAuthorities())));
    return http.build();
}
```

`oauth2.jwt(...)` is what the reconstruction reads as `enforcement = local`.
`oauth2.opaqueToken(...)` anywhere in the same chain is read as
`delegated`, so it goes, including a fallback.

## The properties

```properties
spring.security.oauth2.resourceserver.jwt.issuer-uri=${OAUTH2_ISSUER_URI}
```

or, where the issuer does not serve OpenID discovery,

```properties
spring.security.oauth2.resourceserver.jwt.jwk-set-uri=${OAUTH2_JWK_SET_URI}
```

The reconstruction reports the property's name as `authorityProperty`;
its value is a URL and never reconstructed. With `issuer-uri` the decoder
validates the `iss` claim; add the audience:

```java
@Bean
JwtDecoder jwtDecoder(OAuth2ResourceServerProperties properties) {
    NimbusJwtDecoder decoder = JwtDecoders.fromIssuerLocation(properties.getJwt().getIssuerUri());
    decoder.setJwtValidator(new DelegatingOAuth2TokenValidator<>(
        JwtValidators.createDefaultWithIssuer(properties.getJwt().getIssuerUri()),
        new JwtClaimValidator<List<String>>("aud", aud -> aud != null && aud.contains("policy-management"))));
    return decoder;
}
```

A `decoder(...)` call in the builder reads as `local` too.

## What the probe measures

A request that reaches the service directly, past the gateway, is refused
without the token and answered with it: the service, not the edge, decided.
The edge's check stays and is counted before and after.

## Pitfalls

- `spring.security.oauth2.resourceserver.jwt.public-key-location` with the
  key file committed is `local` and fine: it is the public half. The
  private half in the same folder is a §3.6 finding.
- A hand-written filter that calls `Jwts.parser().verifyWith(key)` reads as
  `local` only if the class holds no HTTP client; it also verifies less
  than the resource server does. Replace it.
- The `OPTIONS` preflight carries no token; keep the method-limited
  `permitAll` the service already has for it.
