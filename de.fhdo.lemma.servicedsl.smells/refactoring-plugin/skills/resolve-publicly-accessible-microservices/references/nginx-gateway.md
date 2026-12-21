# An NGINX gateway in front of the backends

The recipe for a deployment that has no gateway of its own, or one whose
NGINX fronts a single service in a demonstration file and not the
deployment. One Compose service, one published port, one `location` per
backend the outside reaches.

## The service

```yaml
services:
  gateway:
    image: nginx:stable-alpine
    ports:
      - "8000:80"
    volumes:
      - ./gateway/nginx.conf:/etc/nginx/nginx.conf:ro
    depends_on:
      - customer-core
      - customer-management-backend
      - policy-management-backend
      - customer-self-service-backend
```

The service name `gateway` is what the reconstruction reads the role from
(`gateway`, `reverseProxy`, `nginx` and `proxy` all read as the entry
point); the image name counts too. A node called `edge` with the image
`nginx` is still a reverse proxy; a node called `router` with a custom
image is `unclassified` and its published port a finding. Name it so the
role is in the name.

## The configuration

```nginx
events {}
http {
    upstream customer_core { server customer-core:8110; }
    upstream customer_management { server customer-management-backend:8100; }
    upstream policy_management { server policy-management-backend:8090; }
    upstream customer_self_service { server customer-self-service-backend:8080; }

    server {
        listen 80;

        location /customer-core/ {
            proxy_pass http://customer_core/;
            proxy_set_header Host $host;
            proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
            proxy_set_header X-Forwarded-Proto $scheme;
        }
        location /customer-management/ { proxy_pass http://customer_management/; }
        location /policy-management/   { proxy_pass http://policy_management/; }
        location /customer-self-service/ { proxy_pass http://customer_self_service/; }
    }
}
```

Upstream by Compose service name and container port: the backends are on
the Compose network and need no published port for this. The trailing
slash on both the `location` and the `proxy_pass` strips the prefix, so a
backend that serves `/customers` serves it under `/customer-core/customers`
without knowing.

## What stays out of the gateway

- **A gRPC server** (`risk-management-server`, 50051): NGINX proxies gRPC
  with `grpc_pass` on an `http2` listener, or the port stays internal when
  its only client is inside the deployment. Say which in the notes.
- **A broker's connectors** (STOMP 61613, OpenWire 61616): not HTTP; they
  stay internal, the consumers inside the deployment reach the broker by
  service name. A consumer outside the deployment is a client to declare.
- **An admin server** (Spring Boot Admin, 9000): route it like a backend,
  or keep it on the host alone where the request allows.

## Pitfalls

- **A `proxy_set_header` inside a `location` discards every
  `proxy_set_header` of the `server` above it.** nginx does not merge
  them. A location that sets only `X-Forwarded-Prefix` then sends
  `Host: customer_core` - the upstream's name, underscore included - and
  Tomcat answers `400 Bad Request` to every request on that route while the
  gateway itself looks healthy. Measured on the first proposal of this
  work: every API route broken, every gate green. Either repeat the whole
  header set in each location, or set none in the locations and use
  `proxy_pass http://customer_core/;` with an upstream name that is a valid
  host name (hyphens, no underscores) so the default `Host` is accepted.
- **Test every route from the host and read the body.** `curl -i
  http://localhost:8000/customer-core/customers` has to come back from the
  service - JSON, a `401`, a `403` - not as Tomcat's HTML *HTTP Status 400*
  page or nginx's `502`. The verify step probes every route your notes
  declare; a route that answers 400 fails it.
- `proxy_pass` to `localhost` points at the gateway container itself.
  Always the service name.
- One `location` with a regex that forwards every port is the smell with
  an extra hop. Route by path prefix, one per backend.
- A CORS policy the backends enforce by origin now sees the gateway's
  origin from the frontends; a backend that allowed `http://localhost:3000`
  keeps working because the browser's origin is still the frontend's, but
  check `Access-Control-Allow-Origin` in the backend's configuration before
  blaming the gateway.
- Spring Boot's `server.forward-headers-strategy=framework` (or `native`)
  makes the backend build links with the gateway's host; without it a
  redirect points at the container.
