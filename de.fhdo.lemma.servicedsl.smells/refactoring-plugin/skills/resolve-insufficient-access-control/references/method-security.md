# Method security: one operation under a path the chain guards too broadly

The chain decides by path. Where two operations share a path and only one
may be open - `GET /customers/{id}` for the customer, `DELETE` for an
administrator - a path rule with a method is the first choice:

```java
.requestMatchers(HttpMethod.DELETE, "/customers/**").hasRole("ADMIN")
.requestMatchers("/customers/**").authenticated()
```

Where the rule depends on more than path and method - the caller may only
read *their own* customer - the annotation on the operation is the place:

```java
@PreAuthorize("isAuthenticated()")
@GetMapping("/{customerId}")
public CustomerDto getCustomer(@PathVariable CustomerId customerId) { ... }
```

## It takes effect only with method security enabled

```java
@Configuration
@EnableWebSecurity
@EnableMethodSecurity
public class WebSecurityConfiguration { ... }
```

Without `@EnableMethodSecurity` (Spring Security 6) or
`@EnableGlobalMethodSecurity(prePostEnabled = true)` (before 5.7) the
annotation is a comment. The reconstruction reports the class's annotation as
`methodSecurity` on the `SecurityFilterChain` fact, and the detection counts
a `@PreAuthorize` only where that is `true`.

## What the reconstruction reads

`@PreAuthorize("...")`, `@Secured({"ROLE_A"})` and `@RolesAllowed("A")`,
each as a `PreAuthorize` aspect on the operation with `mechanism` naming the
annotation. The expression is carried as text and not evaluated: a
`@PreAuthorize("permitAll()")` reads as guarded to the detection and is not
to the system. Do not write one.

## Do not resolve a service this way

Annotating every controller method is the same work as one chain, done
twenty times, and the next controller added to the service is open until
somebody remembers. The chain's `anyRequest().authenticated()` is what makes
the default safe; the annotation is for the exception to the path rule.
