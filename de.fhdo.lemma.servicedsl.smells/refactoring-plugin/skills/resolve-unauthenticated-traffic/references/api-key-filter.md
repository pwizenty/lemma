# An API-key filter in the security chain

The request half for a system that already authenticates service-to-service
requests with a shared key, as Lakeside Mutual's Customer Core does: a
pre-authenticated filter that reads the key from a header, a manager that
compares it against the accepted set, both registered in the chain the
service already has.

## The filter

```java
public class APIKeyAuthFilter extends AbstractPreAuthenticatedProcessingFilter {
    private final String header;

    public APIKeyAuthFilter(String header) { this.header = header; }

    @Override
    protected Object getPreAuthenticatedPrincipal(HttpServletRequest request) {
        return request.getHeader(header);   // null without the header: the manager rejects it
    }

    @Override
    protected Object getPreAuthenticatedCredentials(HttpServletRequest request) {
        return "N/A";
    }
}
```

The class name is what the reconstruction reads the mechanism from
(`ApiKey`, `APIKey`, `ApiToken` all read as `apiKey`; `Jwt`, `Token`,
`Bearer` as `bearerToken`). Name it so the mechanism is in the name.

## The manager

```java
public class APIKeyAuthenticationManager implements AuthenticationManager {
    private final Set<String> validKeys;

    public APIKeyAuthenticationManager(String validKeys) {
        this.validKeys = Arrays.stream(validKeys.split(",")).map(String::trim)
            .filter(k -> !k.isEmpty()).collect(Collectors.toSet());
    }

    @Override
    public Authentication authenticate(Authentication authentication) {
        String principal = (String) authentication.getPrincipal();
        if (principal == null || !principal.startsWith("Bearer ")
                || !validKeys.contains(principal.substring("Bearer ".length()))) {
            throw new BadCredentialsException("Invalid API Key");
        }
        authentication.setAuthenticated(true);
        return authentication;
    }
}
```

An empty accepted set must reject everything: `filter(k -> !k.isEmpty())`
is what keeps a missing environment variable from opening the service.

## The registration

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
        .addFilter(filter)
        .authorizeHttpRequests(authorize -> authorize
            .requestMatchers(AUTH_WHITELIST).permitAll()   // the paths §3.1 already lists as declared exceptions
            .anyRequest().authenticated());
    return http.build();
}
```

`addFilter(filter)` on a local constructed in the same method is the shape
the reconstruction resolves; so is `new APIKeyAuthFilter(apiKeyHeader)`
inline, or a `@Bean` method of the same class. A filter built by a helper
class elsewhere reconstructs as `unresolved`.

## The properties

```properties
apikey.header=Authorization
apikey.validkeys=${APIKEY_VALIDKEYS}
```

No default on the placeholder: `${APIKEY_VALIDKEYS:}` is an empty set in
every environment that forgets the variable, and `${APIKEY_VALIDKEYS:abc}`
is the literal the hardcoded-secrets rule reports. The Compose file passes
the variable through:

```yaml
environment:
  - APIKEY_VALIDKEYS=${APIKEY_VALIDKEYS}
```

and an ignored `.env` or the shell supplies it. A test that needs a key
sets `apikey.validkeys` in its own `@TestPropertySource` or
`@SpringBootTest(properties = …)`; that is test configuration, not a
credential of the system.

## Pitfalls

- `.httpBasic()` left enabled beside the filter lets Spring's generated
  password through on a service that never set one. Disable it.
- A `WebSecurityConfiguration` with no `authorizeHttpRequests` permits
  everything after the filter runs on Spring Security 6 only if the filter
  itself rejects; with `anyRequest().authenticated()` the chain rejects
  what the filter did not authenticate. Use both.
- The `OPTIONS` preflight of a browser carries no credential. Where a
  frontend calls the service directly, `requestMatchers(HttpMethod.OPTIONS,
  "/**").permitAll()` stays, as the Customer Core has it.
