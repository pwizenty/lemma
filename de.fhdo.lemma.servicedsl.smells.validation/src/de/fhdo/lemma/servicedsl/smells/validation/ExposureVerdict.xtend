package de.fhdo.lemma.servicedsl.smells.validation

import java.util.List
import java.util.Map
import org.eclipse.xtend.lib.annotations.Accessors

/**
 * The judgement of one node of the deployment: whether it is reachable from
 * outside the deployment, and whether that is the smell. Shared by the
 * editor's validator and the command line's detector so the two cannot
 * drift - as [[CredentialVerdict]] is for a credential.
 *
 * Smell **Publicly accessible microservices**, §3.2 of Ponce et al. (2022):
 * a microservice that should be reachable only from inside the application
 * can be invoked from outside it. The refactoring the paper prescribes is
 * **Add an API Gateway**, so that exactly one component is reachable from
 * outside and everything else only through it. The decision therefore
 * rests on two facts of the operation model: what the node publishes
 * (``NodeExposure`` and its ``PublishedPort`` mappings) and what it is for
 * (``NodeRole``), because a reverse proxy on port 80 is the refactoring and
 * a backend on 8080 is the smell, and the two look alike in a Compose file.
 *
 * | ``exposure`` | ``role`` | the published mappings | Outcome |
 * |---|---|---|---|
 * | ``published`` | ``gateway``, ``reverseProxy``, ``frontend`` | - | BY_ROLE: reachable from outside by design, listed |
 * | ``published`` | anything else | one bound to every interface | FINDING |
 * | ``published`` | anything else | every one bound to the loopback interface | LOOPBACK: reachable from the host alone, listed |
 * | ``internal`` | - | - | INTERNAL: nothing is bound on the host |
 * | ``unresolved`` | - | - | UNDECIDED: ``network_mode: host``, or a mapping the reader could not read |
 * | absent, or unknown | - | - | UNDECIDED |
 *
 * A mapping without a ``bindAddress`` is bound to every interface: the fact
 * leaves the address out where the file writes none, and Docker's default
 * is ``0.0.0.0``. A frontend counts as reachable by design because it is
 * what a browser loads; whether it belongs behind the gateway too is the
 * user's choice, which the resolution asks.
 *
 * @author <a href="mailto:philip.wizenty@fh-dortmund.de">Philip Wizenty</a>
 */
class ExposureVerdict {
    public static val SMELL = "Publicly accessible microservices"
    public static val REFERENCE = "Ponce et al. (2022), §3.2"
    public static val REFACTORING = "Add an API Gateway"

    public static val PUBLISHED = "published"
    public static val INTERNAL = "internal"
    public static val UNRESOLVED = "unresolved"

    public static val ROLE_GATEWAY = "gateway"
    public static val ROLE_REVERSE_PROXY = "reverseProxy"
    public static val ROLE_FRONTEND = "frontend"
    public static val ROLE_UNCLASSIFIED = "unclassified"

    /**
     * The roles a published port is the design rather than the smell for.
     */
    public static val ENTRY_ROLES = #[ROLE_GATEWAY, ROLE_REVERSE_PROXY, ROLE_FRONTEND]

    /**
     * The interfaces a published port is reachable from the host alone on.
     */
    static val LOOPBACK_ADDRESSES = #["127.0.0.1", "::1", "localhost"]

    public static val CONTAINER_PORT = "containerPort"
    public static val PUBLISHED_PORT = "publishedPort"
    public static val BIND_ADDRESS = "bindAddress"
    public static val EXPOSURE = "exposure"

    enum Outcome {
        /** Reachable from outside the deployment, and not meant to be. */
        FINDING,
        /** Reachable from outside by its role: the gateway, a proxy, a frontend. */
        BY_ROLE,
        /** Published on the loopback interface: the host alone reaches it. */
        LOOPBACK,
        /** Nothing bound on the host. */
        INTERNAL,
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

    /**
     * The mappings that leave the deployment, as ``host->container``, in
     * the order of the file. Empty unless the outcome is FINDING or BY_ROLE.
     */
    @Accessors(PUBLIC_GETTER)
    val List<String> ports

    private new(Outcome outcome, String reason, List<String> ports) {
        this.outcome = outcome
        this.reason = reason
        this.ports = ports
    }

    def boolean isSmell() {
        return outcome === Outcome.FINDING
    }

    /**
     * Judge a node from its exposure, its role and its mappings.
     *
     * @param exposure what the node's ``NodeExposure`` states, or null
     * @param role what its ``NodeRole`` states, or null
     * @param mappings the values of each ``PublishedPort``, in model order
     */
    static def ExposureVerdict of(String exposure, String role,
        List<Map<String, String>> mappings) {
        val what = role ?: ROLE_UNCLASSIFIED
        if (exposure === null) {
            return new ExposureVerdict(Outcome.UNDECIDED,
                "the model does not say whether the node publishes a port", emptyList)
        }
        switch (exposure.toLowerCase) {
            case INTERNAL:
                return new ExposureVerdict(Outcome.INTERNAL,
                    "publishes no port on the host, so it is reachable from the other containers only",
                    emptyList)
            case UNRESOLVED:
                return new ExposureVerdict(Outcome.UNDECIDED,
                    "the Compose file does not say which ports are published - the node runs in the host's network, or a mapping could not be read",
                    emptyList)
            case PUBLISHED: {
                val published = mappings.filter[PUBLISHED.equalsIgnoreCase(get(EXPOSURE))].toList
                val ports = published.map[written].toList
                if (ENTRY_ROLES.exists[equalsIgnoreCase(what)]) {
                    return new ExposureVerdict(Outcome.BY_ROLE,
                        '''is reachable from outside by design: its role is «what»''', ports)
                }
                val everyInterface = published.filter[!loopback].map[written].toList
                if (everyInterface.empty && !ports.empty) {
                    return new ExposureVerdict(Outcome.LOOPBACK,
                        '''publishes «ports.join(", ")» on the loopback interface, so the host alone reaches it''',
                        ports)
                }
                return new ExposureVerdict(Outcome.FINDING,
                    '''publishes «IF everyInterface.empty»a port«ELSE»«everyInterface.join(", ")»«ENDIF» on every interface of the host, and its role («what») is not the deployment's entry point''',
                    if (everyInterface.empty) ports else everyInterface)
            }
            default:
                // An exposure no rule knows is not silently clean, as an
                // unknown value form is not for a credential.
                return new ExposureVerdict(Outcome.UNDECIDED,
                    '''states the unknown exposure "«exposure»"''', emptyList)
        }
    }

    /**
     * Whether a mapping binds the loopback interface alone.
     */
    private static def boolean isLoopback(Map<String, String> mapping) {
        val address = mapping.get(BIND_ADDRESS)
        return address !== null && LOOPBACK_ADDRESSES.exists[equalsIgnoreCase(address)]
    }

    /**
     * A mapping as the report writes it: ``8110->8110``, ``127.0.0.1:8090->8090``,
     * ``*->8080`` where the host port is Docker's to choose.
     */
    static def String written(Map<String, String> mapping) {
        val address = mapping.get(BIND_ADDRESS)
        val host = mapping.get(PUBLISHED_PORT) ?: "*"
        val container = mapping.get(CONTAINER_PORT) ?: "?"
        return '''«IF address !== null»«address»:«ENDIF»«host»->«container»'''.toString
    }
}
