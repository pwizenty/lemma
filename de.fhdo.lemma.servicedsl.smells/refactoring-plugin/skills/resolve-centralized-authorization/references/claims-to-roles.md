# Mapping claims onto the rules the services already have

§3.1's `AccessRule` facts - `hasRole("ADMIN")`, `hasAuthority("REPORT_READ")`
- and its `PreAuthorize` annotations keep working only if the token's
claims become the same authorities. Spring's default maps `scope` claims to
`SCOPE_<value>`; a rule that says `ROLE_ADMIN` sees nothing.

```java
@Bean
public JwtAuthenticationConverter claimsToAuthorities() {
    JwtGrantedAuthoritiesConverter scopes = new JwtGrantedAuthoritiesConverter();   // SCOPE_*
    JwtAuthenticationConverter converter = new JwtAuthenticationConverter();
    converter.setJwtGrantedAuthoritiesConverter(jwt -> {
        Collection<GrantedAuthority> authorities = new ArrayList<>(scopes.convert(jwt));
        List<String> roles = jwt.getClaimAsStringList("roles");
        if (roles != null) {
            roles.forEach(role -> authorities.add(new SimpleGrantedAuthority("ROLE_" + role)));
        }
        return authorities;
    });
    return converter;
}
```

The issuer puts the roles in the token:

```java
@Bean
public OAuth2TokenCustomizer<JwtEncodingContext> rolesClaim() {
    return context -> context.getClaims().claim("roles",
        context.getPrincipal().getAuthorities().stream()
            .map(GrantedAuthority::getAuthority)
            .map(a -> a.replaceFirst("^ROLE_", ""))
            .toList());
}
```

## What the verify step counts

§3.1's row *Operations anyone may invoke* must not rise. A patch that
replaces `hasRole("ADMIN")` with `authenticated()` to make the probe pass
is read as a rule that guards less, and a patch that drops the rule is
read as an operation that fell through. Keep every rule as it is; change
only where the authorities come from.
