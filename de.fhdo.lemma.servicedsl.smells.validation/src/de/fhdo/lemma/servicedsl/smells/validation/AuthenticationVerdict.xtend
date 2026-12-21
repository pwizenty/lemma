package de.fhdo.lemma.servicedsl.smells.validation

import java.util.List
import org.eclipse.xtend.lib.annotations.Accessors

/**
 * The judgement of one service's request authentication, shared by the
 * editor's validator and the command line's detector so the two cannot
 * drift - as [[ChannelVerdict]] is for a channel and [[AccessVerdict]] for
 * an operation.
 *
 * Smell **Unauthenticated traffic**, §3.8 of Ponce et al. (2022): a
 * microservice accepts a request without establishing who sent it. The
 * paper prescribes two refactorings and §3 says both apply - *Use Mutual
 * TLS* for the transport and *Use OpenID Connect* for the request - so the
 * smell has two halves and a service is clean only with both. Both reach
 * here as plain values: what the service's connectors demand of a client
 * (``clientAuth`` of its ``ServerEndpoint`` facts, as §3.7 reads it) and
 * what the service checks on the request above the transport (the
 * ``mechanism`` of its ``RequestAuthentication`` facts).
 *
 * | Called by another service | Transport authenticates the caller | Request is checked | Outcome |
 * |---|---|---|---|
 * | yes | every connector ``clientAuth = need`` | a mechanism other than ``none`` | AUTHENTICATED |
 * | yes | every connector ``clientAuth = need`` | ``none`` | FINDING_TRANSPORT_ONLY: mutual TLS without a request check |
 * | yes | not every connector | a mechanism | FINDING_REQUEST_ONLY: a request check over an unauthenticated transport, which §3.7 reports too |
 * | yes | not every connector | ``none`` | FINDING: nothing establishes who is asking |
 * | no | anything | a mechanism | AUTHENTICATED: the request is checked, and the transport half is the clients' TLS, which the models do not carry |
 * | no | anything | ``none`` | FINDING_USER_FACING: nothing checks the request, and no service-to-service transport could stand in |
 * | any | anything | any mechanism ``unresolved`` | UNDECIDED |
 * | yes | no connector fact | anything | UNDECIDED: the models say nothing about the transport |
 * | | | no ``RequestAuthentication`` fact | not judged, and the service is counted as not looked at |
 *
 * The first column is where this departs from the plan, which required
 * both halves of every service. The paper assigns the two refactorings to
 * two kinds of traffic: mutual TLS to the interactions between
 * microservices, OpenID Connect to the user context a request carries. A
 * service no reconstructed microservice calls is reached by the system's
 * clients - browsers, a command line - which hold no client certificate,
 * so for it the request half is the whole smell and the transport half is
 * §3.7's question about channels the models carry. Whether a service is
 * called by another is read from the ``ServiceCall`` facts of the other
 * services, so the editor sees it only for the models it has loaded.
 *
 * The second row is the one the plan's §11 asked about: a system where the
 * certificate *is* the identity is a defensible design, and the rule
 * reports it under its own reason so a reader can tell it from a plaintext
 * endpoint that checks nothing - and never suppresses it, because the paper
 * requires both halves between microservices.
 *
 * @author <a href="mailto:philip.wizenty@fh-dortmund.de">Philip Wizenty</a>
 */
class AuthenticationVerdict {
    public static val SMELL = "Unauthenticated traffic"
    public static val REFERENCE = "Ponce et al. (2022), §3.8"
    public static val REFACTORING = "Use Mutual TLS and Use OpenID Connect"

    public static val MECHANISM_NONE = "none"
    public static val MECHANISM_UNRESOLVED = "unresolved"
    public static val MECHANISM_MUTUAL_TLS = "mutualTls"
    public static val CLIENT_AUTH_NEED = "need"

    enum Outcome {
        /** Nothing establishes who is asking: neither the transport nor the request. */
        FINDING,
        /** No service calls it and nothing checks the request: the request half is the whole smell. */
        FINDING_USER_FACING,
        /** The transport authenticates the peer and the request is not checked. */
        FINDING_TRANSPORT_ONLY,
        /** The request is checked and the transport authenticates nobody. */
        FINDING_REQUEST_ONLY,
        /** Both halves are in place. */
        AUTHENTICATED,
        /** The facts do not settle it. */
        UNDECIDED
    }

    @Accessors(PUBLIC_GETTER)
    val Outcome outcome

    /**
     * Why, in the words both halves of the detection print.
     */
    @Accessors(PUBLIC_GETTER)
    val String reason

    private new(Outcome outcome, String reason) {
        this.outcome = outcome
        this.reason = reason
    }

    def boolean isSmell() {
        return outcome === Outcome.FINDING || outcome === Outcome.FINDING_USER_FACING
            || outcome === Outcome.FINDING_TRANSPORT_ONLY || outcome === Outcome.FINDING_REQUEST_ONLY
    }

    /**
     * Which half the finding is missing, for a request to a proposer:
     * ``transport``, ``request`` or ``both``; null where there is no finding.
     */
    def String missingHalf() {
        switch (outcome) {
            case FINDING: "both"
            case FINDING_USER_FACING: "request"
            case FINDING_TRANSPORT_ONLY: "request"
            case FINDING_REQUEST_ONLY: "transport"
            default: null
        }
    }

    /**
     * Judge one service from the facts it carries.
     *
     * @param clientAuth what the service's connectors demand of a client,
     *     as §3.7 derives it: ``need`` where every connector does, the first
     *     weaker value where one does not, null where the service carries no
     *     connector fact or one carries no value
     * @param mechanisms the ``mechanism`` of every ``RequestAuthentication``
     *     fact of the service, in the model's order; empty is not judged
     *     here and the caller counts the service as not looked at
     * @param calledByServices whether another reconstructed microservice
     *     calls this one, from the ``ServiceCall`` facts of the others
     */
    static def AuthenticationVerdict of(String clientAuth, List<String> mechanisms,
        boolean calledByServices) {
        val checks = mechanisms.filter[it !== null && it != MECHANISM_NONE].toList
        if (checks.exists[it == MECHANISM_UNRESOLVED]) {
            return new AuthenticationVerdict(Outcome.UNDECIDED,
                "the chain registers a check the reconstruction could not name")
        }
        if (!calledByServices) {
            if (checks.empty) {
                return new AuthenticationVerdict(Outcome.FINDING_USER_FACING,
                    "nothing checks the request, and no reconstructed microservice calls the service, so its clients are the system's users and no service-to-service transport stands in")
            }
            return new AuthenticationVerdict(Outcome.AUTHENTICATED,
                '''the request is checked by «checks.join(", ")»; no reconstructed microservice calls the service, so the transport half is its clients' TLS, which the models do not carry''')
        }
        if (clientAuth === null) {
            return new AuthenticationVerdict(Outcome.UNDECIDED,
                '''the models carry no connector fact for the service, so whether the transport authenticates its callers is unknown«
                    IF checks.empty»; the request itself is not checked«ELSE»; the request is checked by «checks.join(", ")»«ENDIF»''')
        }
        val transport = CLIENT_AUTH_NEED.equalsIgnoreCase(clientAuth)
        if (transport && !checks.empty) {
            return new AuthenticationVerdict(Outcome.AUTHENTICATED,
                '''every connector demands a client certificate and the request is checked by «checks.join(", ")»''')
        }
        if (transport) {
            return new AuthenticationVerdict(Outcome.FINDING_TRANSPORT_ONLY,
                "every connector demands a client certificate, but nothing checks the request itself - the paper requires both between microservices")
        }
        if (!checks.empty) {
            return new AuthenticationVerdict(Outcome.FINDING_REQUEST_ONLY,
                '''the request is checked by «checks.join(", ")», but a connector does not authenticate the calling service (clientAuth = «clientAuth») - the paper requires both between microservices''')
        }
        return new AuthenticationVerdict(Outcome.FINDING,
            '''nothing establishes who is asking: no connector authenticates the calling service (clientAuth = «clientAuth») and the chain checks nothing on the request''')
    }
}
