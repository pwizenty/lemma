# The filter chain: close what is open

Spring Security 6, lambda style. The chain is the bean returning
`SecurityFilterChain` in the configuration class annotated `@EnableWebSecurity`.

## A chain with no authorization at all

```java
http
    .csrf(AbstractHttpConfigurer::disable)
    .sessionManagement(s -> s.sessionCreationPolicy(STATELESS));
return http.build();
```

Every request is permitted. Add the block, and end it:

```java
http
    .csrf(AbstractHttpConfigurer::disable)
    .sessionManagement(s -> s.sessionCreationPolicy(STATELESS))
    .authorizeHttpRequests(authorize -> authorize
        .requestMatchers(HttpMethod.OPTIONS, "/**").permitAll()   // CORS preflight carries no credential
        .requestMatchers(AUTH_WHITELIST).permitAll()               // the declared exceptions, see declared-exceptions.md
        .anyRequest().authenticated()
    );
```

`authenticated()` is checked against what the service's own filter put into
the security context - an API-key filter, a token filter. If the service has
no such filter, `authenticated()` refuses everyone, which is correct for the
smell and wrong for the system: read what the callers send before you
decide, and keep the filter the service has.

## An inline `permitAll` that was not meant

```java
.requestMatchers("/policies/**").permitAll()
```

becomes `authenticated()`, or a role the system already uses:

```java
.requestMatchers("/policies/**").authenticated()
.requestMatchers(HttpMethod.DELETE, "/policies/**").hasRole("ADMIN")
```

A more specific rule goes **before** a broader one; the first match decides.
A rule after `anyRequest()` is rejected at startup.

## What the reconstruction reads, and therefore what the toolchain can verify

Matcher-terminal pairs inside the one `authorizeHttpRequests` lambda:
`requestMatchers`, `antMatchers`, `anyRequest`, followed by `permitAll`,
`authenticated`, `denyAll`, `hasRole`, `hasAnyRole`, `hasAuthority`,
`hasAnyAuthority`. Patterns as string literals, `HttpMethod.X` as the first
argument where a method is meant, or a `String[]` constant of the same
class. Anything else - a helper method returning the patterns, a
`Customizer` field, `access(...)`, `hasIpAddress(...)` - reads as
`unresolved`, and the verify step fails the patch for it.

## The legacy chain

`extends WebSecurityConfigurerAdapter`, `authorizeRequests()`, `antMatchers`:
the same rules, without the lambda. Do not migrate it as part of this patch
unless the migration is what the request asks for; the reconstruction reads
both shapes.
