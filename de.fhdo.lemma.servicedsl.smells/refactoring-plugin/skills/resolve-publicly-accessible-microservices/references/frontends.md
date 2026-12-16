# The frontends

A frontend is what a browser loads, so it is reachable from outside by
design: the reconstruction reads the role `frontend` from a service name
that contains it, and the detection lists the node instead of reporting it.
What the patch has to settle is not whether the frontend is published but
**how it reaches the backends**, because that is the route the smell was
about.

## What a frontend knows about the backends

Lakeside Mutual's shape, and a common one: the frontend's build is handed
the backends' URLs as environment variables, and they point at the host's
published ports.

```yaml
  customer-self-service-frontend:
    build: customer-self-service-frontend
    ports:
      - "3000:80"
    environment:
      - REACT_APP_CUSTOMER_SELF_SERVICE_BACKEND=http://localhost:8080
      - REACT_APP_POLICY_MANAGEMENT_BACKEND=http://localhost:8090
      - REACT_APP_CUSTOMER_MANAGEMENT_BACKEND=http://localhost:8100
```

Whether the variable is read at build time (`REACT_APP_*`, `VUE_APP_*`,
baked into the bundle by `npm run build` in the Dockerfile) or at run time
(an `env.js` the container writes on start) decides where the change goes;
read the Dockerfile. Either way the value becomes the gateway's route:

```yaml
      - REACT_APP_CUSTOMER_SELF_SERVICE_BACKEND=http://localhost:8000/customer-self-service
      - REACT_APP_POLICY_MANAGEMENT_BACKEND=http://localhost:8000/policy-management
```

`localhost:8000` is the gateway as the browser sees it, from the host. The
frontend container never calls the backends itself; the browser does, so
the URL is the host's, not the Compose network's.

## Two ways to leave the frontend

**Published, as before.** The frontend keeps its `ports:` and the role
keeps it out of the findings. The deployment then has one entry point per
frontend plus the gateway, which the report lists under *reachable from
outside by design* - a review question, not a finding.

**Behind the gateway too.** The frontend loses its `ports:` and the gateway
serves it under a prefix or on a second hostname; `location / { proxy_pass
http://customer-self-service-frontend/; }`. Exactly one published node,
which is what the paper's refactoring says. More to change: the frontend's
router has to know its prefix, and three frontends want three prefixes or
three hostnames.

Do the first unless the request says otherwise. The paper's "exactly one
component" is the target; a frontend behind the gateway is a second change
the request did not ask for, and it is the kind of change that breaks a
single-page application's routing silently.

## Pitfalls

- A frontend built once with the old URLs keeps them: the bundle is built
  in the image. `docker compose up --build` rebuilds it; a stale image
  passes the start gate and fails every request. The verify step builds.
- CORS: the backends now see requests whose `Origin` is still the
  frontend's (`http://localhost:3000`) arriving through the gateway. A
  backend that allows that origin keeps working; one that allowed
  `http://localhost:8080` by mistake was never reached cross-origin anyway.
- `WebSocket` and STOMP over the gateway need `proxy_http_version 1.1` and
  the `Upgrade` headers in NGINX; a frontend that subscribes to the broker
  through a backend's `/ws` endpoint needs that `location` configured.
