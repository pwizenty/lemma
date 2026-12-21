# The edge checks an API key; the services check it too

The shape the smell takes without an issuer: the gateway compares a key and
the services behind it accept whatever arrives. Lakeside Mutual's Customer
Core shows the service half already - a pre-authenticated filter reading
`apikey.header`, a manager comparing against `apikey.validkeys` - and the
fix is that filter in every service the gateway fronts.

## The edge keeps its check

nginx:

```nginx
location /api/ {
    auth_request /auth;                 # stays
    proxy_pass http://backend/;         # the Authorization header is forwarded as received
}
```

`proxy_pass` forwards request headers by default; do not add
`proxy_set_header Authorization ""`.

## Each service verifies the same key

```java
@Value("${apikey.header}")
private String apiKeyHeader;

@Value("${apikey.validkeys}")
private String validAPIKeys;

@Bean
public SecurityFilterChain filterChain(HttpSecurity http) throws Exception {
    final APIKeyAuthFilter filter = new APIKeyAuthFilter(apiKeyHeader);
    filter.setAuthenticationManager(new APIKeyAuthenticationManager(validAPIKeys));
    http
        .csrf(AbstractHttpConfigurer::disable)
        .sessionManagement(s -> s.sessionCreationPolicy(SessionCreationPolicy.STATELESS))
        .httpBasic(AbstractHttpConfigurer::disable)
        .addFilter(filter)
        .authorizeHttpRequests(authorize -> authorize
            .requestMatchers(AUTH_WHITELIST).permitAll()
            .anyRequest().authenticated());
    return http.build();
}
```

```properties
apikey.header=Authorization
apikey.validkeys=${APIKEY_VALIDKEYS}
```

No default on the placeholder; the Compose file passes `APIKEY_VALIDKEYS`
through from the environment to the gateway's auth service and to every
service alike, so one secret, one place.

## What this does and does not resolve

A shared API key authenticates a client application, not a user; it
carries no claims, so the services' per-operation rules cannot be finer
than *known client*. That resolves §3.10 - the edge is no longer the only
check - and leaves the paper's recommended shape, a token with claims from
an authorization server, for a system that has one (`issuer.md`,
`jwt-local-verification.md`). Say so in the notes.
