# A credential in a Node service

Lakeside Mutual's `risk-management-server` configures its broker leg in a
`config.json`:

```json
{
  "activemq": {
    "host": "localhost",
    "port": 61613,
    "username": "queueuser",
    "password": "secret"
  }
}
```

The reconstruction does not read `config.json` for credentials - the service
is counted as *no credential fact* - so this file is not what the finding
names. It is nevertheless the same credential as the Java clients'
`spring.activemq.password`, and a broker password moved on the Java side and
left here is half a patch: the broker's password changes with the secret and
this consumer stops authenticating.

## The change

Read the value from the environment where the configuration is loaded, and
remove it from the file:

```json
{
  "activemq": {
    "host": "localhost",
    "port": 61613,
    "username": "queueuser"
  }
}
```

```javascript
const config = require('./config.json');
const password = process.env.ACTIVEMQ_PASSWORD;
if (!password) {
  throw new Error('ACTIVEMQ_PASSWORD is not set');
}
const connectOptions = {
  host: config.activemq.host,
  port: config.activemq.port,
  connectHeaders: {
    login: config.activemq.username,
    passcode: password,
  },
};
```

Fail loudly when the variable is absent. A silent fallback to a literal is the
`hasDefault` case in another language.

## Compose

The same name as the Java clients, forwarded without a value:

```yaml
risk-management-server:
  environment:
    - ACTIVEMQ_PASSWORD
```

## What the reconstruction will show

Nothing new for this service's container - it still carries no
`ConfiguredCredential`, and the report still counts it apart. Say in `REFACTORING-NOTES.md` that the
Node consumer was changed and why, because the toolchain cannot confirm it;
the start gate can: the consumer must still connect and consume.
