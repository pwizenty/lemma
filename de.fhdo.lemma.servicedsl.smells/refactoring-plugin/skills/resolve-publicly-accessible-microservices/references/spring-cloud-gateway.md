# A Spring Cloud Gateway in front of the backends

The alternative for a system that is all Spring and prefers a Java gateway
to an NGINX. Recorded for other systems; on a corpus with an NGINX already
present, `nginx-gateway.md` is the smaller change.

## The module

A new Spring Boot module `api-gateway` with the dependency
`spring-cloud-starter-gateway`, built like the other services (its own
`Dockerfile`, its own `./mvnw`), and routes in `application.yml`:

```yaml
server:
  port: 8000
spring:
  cloud:
    gateway:
      routes:
        - id: customer-core
          uri: http://customer-core:8110
          predicates:
            - Path=/customer-core/**
          filters:
            - StripPrefix=1
        - id: policy-management
          uri: http://policy-management-backend:8090
          predicates:
            - Path=/policy-management/**
          filters:
            - StripPrefix=1
```

Upstream by Compose service name, one route per backend the outside
reaches, `StripPrefix=1` so the backends keep their paths.

## The Compose service

```yaml
  api-gateway:
    build: api-gateway
    image: example/api-gateway
    ports:
      - "8000:8000"
    depends_on:
      - customer-core
      - policy-management-backend
```

The name carries the role: `gateway` in the service name is what the
reconstruction reads. Call it `api-gateway`, not `edge` or `router`.

## What this adds that NGINX does not

A Spring gateway is a service of the system: the reconstruction's Spring
plugin reads it, it gets a service model and a container, and its own
filter chain is judged by §3.1 like any other's. That is right - a gateway
with no access control of its own is where §3.8 begins - but it is also
more surface for the verify gates: a build, a test suite, a start. The
patch owns all three.

A gateway that authorizes on behalf of everything behind it is §3.10's
central authority. This recipe adds routing only; it does not move
authorization out of the backends.

## Pitfalls

- The gateway module has to compile on a clean checkout: a wrapper and a
  `pom.xml` that match the other services' Spring Boot and Java versions.
- `spring-cloud-starter-gateway` is reactive (WebFlux). It cannot share a
  module with a servlet application.
- A route whose `uri` is `http://localhost:…` points at the gateway
  container itself. Always the service name.
