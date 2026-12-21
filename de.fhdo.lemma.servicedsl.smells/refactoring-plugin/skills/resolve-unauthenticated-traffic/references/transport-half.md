# The transport half

Mutual TLS on the service's connectors is §3.7's refactoring, and the
request you were given names §3.7's cause for the same service:
`endpoint:<Service>`. Invoke the skill
`lemma-smell-refactoring:resolve-non-secured-communication` for that cause
and do not re-implement it here: the key material, the trust stores, the
callers' `https` URLs and the clean-checkout rule for generated material
are its recipes and its pitfalls, measured on five recorded proposals.

What this skill owes the transport half is one thing: the request check
and the mutual TLS must not undo each other. A filter that reads the
certificate's subject as the principal (`x509`) is a request check of
mechanism `mutualTls` and does not satisfy the request half on its own;
the request still carries its own credential.
