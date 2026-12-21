# The caller half: sending the credential

Every service the models reconstruct as calling the one you are resolving
has to send what it now demands, or the system is broken and the verify
step reports the mismatch. The value comes from a property, never a
literal; the property is a placeholder filled from the environment.

## RestTemplate

```java
@Component
public class HeaderRequestInterceptor implements ClientHttpRequestInterceptor {
    @Value("${apikey.header}")
    private String apiKeyHeader;

    @Value("${apikey.value}")
    private String apiKeyValue;

    @Override
    public ClientHttpResponse intercept(HttpRequest request, byte[] body,
            ClientHttpRequestExecution execution) throws IOException {
        request.getHeaders().set(apiKeyHeader, "Bearer " + apiKeyValue);
        return execution.execute(request, body);
    }
}

@Bean
public RestTemplate restTemplate(HeaderRequestInterceptor interceptor) {
    RestTemplate restTemplate = new RestTemplate();
    restTemplate.setInterceptors(List.of(interceptor));
    return restTemplate;
}
```

## Feign

```java
public class APIKeyRequestInterceptor implements RequestInterceptor {
    @Value("${apikey.value}")
    private String apiKeyValue;

    @Override
    public void apply(RequestTemplate template) {
        template.header("Authorization", "Bearer " + apiKeyValue);
    }
}
```

registered through the client's `configuration` class as a
`Collection<RequestInterceptor>` bean, as Lakeside Mutual's
`CustomerCoreClientConfiguration` does.

## WebClient

```java
WebClient.builder()
    .filter(ExchangeFilterFunction.ofRequestProcessor(request ->
        Mono.just(ClientRequest.from(request)
            .header(HttpHeaders.AUTHORIZATION, "Bearer " + apiKeyValue).build())))
```

## What the reconstruction reads

A class implementing `ClientHttpRequestInterceptor`, `RequestInterceptor`
or `ExchangeFilterFunction`, and in it a `set`, `add` or `header` call
whose header is a literal, an `HttpHeaders` constant or a `@Value` field
named for a header, and whose value references a `@Value` field. The
property's name decides the kind: `apikey.*` is `apiKey`, `token.*` or
`jwt.*` is `bearerToken`. Name the property for what it is.

## Frontends

A browser frontend that calls the service sends the key from its own
environment (`REACT_APP_*`, `VUE_APP_*`), set in the Compose file from the
shell. It is a client outside the models; say in the notes which header it
sends and from where.

## Properties

```properties
apikey.header=Authorization
apikey.value=${APIKEY_VALUE}
```

No default. A caller whose key property has a default literal is a §3.6
finding on the caller.
