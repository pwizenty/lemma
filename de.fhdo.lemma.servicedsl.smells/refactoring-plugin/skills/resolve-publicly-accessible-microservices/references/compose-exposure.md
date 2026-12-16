# Compose exposure: `ports:`, `expose:` and the loopback form

What the reconstruction reads, and therefore what the patch has to write.

## The three shapes

```yaml
services:
  backend:
    ports:
      - "8080:8080"            # bound on every interface of the host: the smell
  worker:
    expose:
      - "8100"                 # reachable from the other containers only: internal
  plain:
    image: example/plain       # neither key: internal too
```

The reconstruction reports each `ports:` entry as a `PublishedPort` with
`exposure = "published"`, each `expose:` entry as one with
`exposure = "internal"`, and the node's `NodeExposure` as `published` when
any mapping is, `internal` otherwise.

## Closing a port

Replace the mapping by an `expose:` entry of the container port, or remove
it. Inside the Compose network every port the container listens on is
reachable by service name regardless, so `expose:` is documentation; it
keeps the port visible to a reader and to the reconstruction as internal.

```yaml
  customer-core:
    expose:
      - "8110"
```

A backend that other backends reach by `http://customer-core:8110` needs no
other change. A backend that a frontend reaches by `http://localhost:8110`
needs the frontend's base URL changed to the gateway's route, see
`frontends.md`.

## The one published form that is not a finding

```yaml
  spring-boot-admin:
    ports:
      - "127.0.0.1:9000:9000"
```

Bound to the loopback interface: the host reaches it, the network does not.
The reconstruction reports `bindAddress = "127.0.0.1"` and the detection
lists the node as *reachable from the host alone* rather than reporting
it. **Only where the request names the node** as to stay reachable from the
host; the verify step diffs that list, because moving a backend from
`0.0.0.0` to `127.0.0.1` clears the finding and keeps the door on the host.

`0.0.0.0:` written out, `::`, or any other address is every interface and
stays a finding.

## What reads as unresolved

- `network_mode: host` - every port the process opens is published and the
  file does not say which. Never introduce it.
- A mapping the reader cannot parse: a variable, `${PORT}:8080`, or a
  malformed entry. Write literal ports.

## What the verify step reads

Every file named `docker-compose.yml` or `docker-compose.yaml` in the tree,
in any folder. A second such file that publishes a backend the main file
unpublished is a second door, and the reconstruction sees it. A file under
another name - `compose.yml`, `docker-compose.override.yml` - is **not**
read, which makes it a door the toolchain cannot see: never put a mapping
there. The gateway's `ports:` is the one published mapping the patch adds;
nothing else gains one.
