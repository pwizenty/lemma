# A credential in Spring configuration

## The property

Replace the literal by a placeholder that references an environment variable,
with **no default**:

```properties
# before
spring.datasource.password=sa
apikey.value=9b93ebe19e16bbbd

# after
spring.datasource.password=${DB_PASSWORD}
apikey.value=${CUSTOMER_CORE_API_KEY}
```

Spring Boot reads environment variables into the `Environment` directly, so
`${DB_PASSWORD}` resolves from `DB_PASSWORD` with nothing else configured.
Relaxed binding also lets `SPRING_DATASOURCE_PASSWORD` set
`spring.datasource.password` without any placeholder - but the reconstruction
reads the placeholder and does not follow relaxed binding, so use the
placeholder form: it is what makes the refactoring visible.

`${DB_PASSWORD:sa}` is not a resolution. The reconstruction reports it as
`hasDefault = true` and the detection judges it a finding.

## A value shared by several services

An API key is checked by one service and sent by others, and a broker password
is set on the broker and used by every client. Reference **one** name in every
place, so one secret serves all of them:

```properties
# customer-core, the checker
apikey.validkeys=${CUSTOMER_CORE_API_KEYS}

# customer-management-backend, a caller
apikey.value=${CUSTOMER_CORE_API_KEY}
```

Where the checker accepts a list and a caller sends one of its entries, two
names are fine; what matters is that no service states the value.

## Several keys in one property

`apikey.validkeys=a;b;c` is one property and one finding. It becomes one
placeholder; the list stays a list in the environment variable's value.

## Profiles

`application-test.properties` is in the repository too. A credential there is
reported with `profile = test` and is a finding like any other. Either
reference the same name, or give the test its value through its own means
(below) and delete the property from the profile.

## Tests

A Spring Boot test that loads the context fails on an unresolved placeholder.
Three ways that keep the application's placeholder free of a default:

```java
// the test states what it needs, as a test property - not the application
@SpringBootTest(properties = "spring.datasource.password=test-only")

// or a test-scoped source
@TestPropertySource(properties = "apikey.value=test-only")

// or the environment of the build, in the Maven Surefire configuration
<environmentVariables><DB_PASSWORD>test-only</DB_PASSWORD></environmentVariables>
```

A test value in test code is still a value in the repository, but it is not
the one the system runs with and the reconstruction does not read test
sources. Say in `REFACTORING-NOTES.md` which tests carry one.

What a test must **not** do: read a `.env` or a secret file from disk. It is
present in your worktree and absent on a clean checkout, and the verify step
builds on a clean checkout.

## What stays

- `spring.datasource.username=sa` is a user name, not a credential; the
  reconstruction does not report it and it does not have to move.
- `apikey.header=Authorization` and `token.header=X-Auth-Token` are header
  names.
- Key-store **locations** stay; key-store **passwords**
  (`server.ssl.key-store-password`) are `kind = keyStore` and move like any
  other credential.
