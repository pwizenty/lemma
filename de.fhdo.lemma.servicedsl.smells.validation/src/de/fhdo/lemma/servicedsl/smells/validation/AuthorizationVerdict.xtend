package de.fhdo.lemma.servicedsl.smells.validation

import java.util.List
import java.util.Map
import org.eclipse.xtend.lib.annotations.Accessors

/**
 * The judgement of where a system enforces authorization, shared by the
 * editor's validator and the command line's detector so the two cannot
 * drift - as [[AuthenticationVerdict]] is for a service's request
 * authentication.
 *
 * Smell **Centralized authorization**, §3.10 of Ponce et al. (2022): *"the
 * microservice-based application only handles authorization centrally,
 * typically at the edge, while it does not enact any fine-grained
 * authorization control at the microservices-level."* The services behind
 * the gateway trust it on its identity alone - the confused deputy - and
 * the edge becomes the one point whose compromise compromises all of them.
 * The refactoring is token-based authorization **enforced by each
 * microservice**, with a dedicated authorization server as the issuer:
 * central issuing is part of the cure, central-only enforcement the smell.
 *
 * Two facts reach here as plain values. Per edge node - a gateway or reverse
 * proxy of the operation model - what it enforces (``EdgeAuthorization``:
 * ``enforced``, ``none``, ``unresolved``). Per service, whether it checks
 * requests itself (§3.8's ``RequestAuthentication``: a mechanism, or
 * ``none``); a service that introspects a token at an authority still
 * enforces at the service level and counts as checking.
 *
 * | The edge | The services behind it | Outcome |
 * |---|---|---|
 * | enforces | some check nothing | CENTRALIZED: a **finding**, naming the services that trust the edge alone |
 * | enforces | every one checks | DEFENCE_IN_DEPTH: clean |
 * | none, or no edge node | every one checks | DECENTRALIZED: clean |
 * | none, or no edge node | some check nothing | NOT_APPLICABLE: nothing is central, and what those services do not check is §3.8's and §3.1's finding |
 * | any edge ``unresolved``, none enforcing | | UNDECIDED: the edge's configuration is not in the repository, so the verdict is withheld |
 * | | no service carries a ``RequestAuthentication`` | UNDECIDED: the services were not read |
 *
 * One cause for the system, ``authorization:system``, because the
 * refactoring is one architectural change however many services trust the
 * edge.
 *
 * @author <a href="mailto:philip.wizenty@fh-dortmund.de">Philip Wizenty</a>
 */
class AuthorizationVerdict {
    public static val SMELL = "Centralized authorization"
    public static val REFERENCE = "Ponce et al. (2022), §3.10"
    public static val REFACTORING = "Use Decentralized Authorization"

    public static val EDGE_ENFORCED = "enforced"
    public static val EDGE_NONE = "none"
    public static val EDGE_UNRESOLVED = "unresolved"
    public static val MECHANISM_NONE = "none"

    enum Outcome {
        /** The edge enforces and some service behind it checks nothing itself. */
        CENTRALIZED,
        /** The edge enforces and every service checks too. */
        DEFENCE_IN_DEPTH,
        /** No edge enforces and every service checks itself. */
        DECENTRALIZED,
        /** No edge enforces; the services that check nothing are §3.8's finding, not this one. */
        NOT_APPLICABLE,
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
     * The edge nodes that enforce, in the order given.
     */
    @Accessors(PUBLIC_GETTER)
    val List<String> enforcingEdges

    /**
     * The services that check requests themselves, in the order given.
     */
    @Accessors(PUBLIC_GETTER)
    val List<String> checking

    /**
     * The services that check nothing themselves, in the order given.
     */
    @Accessors(PUBLIC_GETTER)
    val List<String> trusting

    private new(Outcome outcome, String reason, List<String> enforcingEdges,
        List<String> checking, List<String> trusting) {
        this.outcome = outcome
        this.reason = reason
        this.enforcingEdges = enforcingEdges
        this.checking = checking
        this.trusting = trusting
    }

    def boolean isSmell() {
        return outcome === Outcome.CENTRALIZED
    }

    /**
     * Judge the system from the edge nodes' and the services' facts.
     *
     * @param edges per edge node of the deployment, its ``EdgeAuthorization``
     *     ``authorization``: ``enforced``, ``none`` or ``unresolved``; empty
     *     where the deployment has no gateway or reverse proxy, or no
     *     operation model was read
     * @param services per service that carries a ``RequestAuthentication``,
     *     the ``mechanism`` of its checks; a service checks itself when any
     *     mechanism is not ``none``
     */
    static def AuthorizationVerdict of(Map<String, String> edges, Map<String, List<String>> services) {
        val enforcing = edges.entrySet.filter[EDGE_ENFORCED == value].map[key].toList
        val unresolved = edges.entrySet.filter[EDGE_UNRESOLVED == value].map[key].toList
        val checking = services.entrySet
            .filter[value.filterNull.exists[it != MECHANISM_NONE]].map[key].toList
        val trusting = services.entrySet
            .filter[!value.filterNull.exists[it != MECHANISM_NONE]].map[key].toList

        if (services.empty) {
            return new AuthorizationVerdict(Outcome.UNDECIDED,
                "no service carries a request-authentication fact, so whether the services check anything themselves is unknown",
                enforcing, checking, trusting)
        }
        if (!unresolved.empty && enforcing.empty) {
            return new AuthorizationVerdict(Outcome.UNDECIDED,
                '''the configuration of «unresolved.join(", ")» is not in the repository, so whether the edge enforces authorization is unknown''',
                enforcing, checking, trusting)
        }
        if (!enforcing.empty) {
            if (trusting.empty) {
                return new AuthorizationVerdict(Outcome.DEFENCE_IN_DEPTH,
                    '''«enforcing.join(", ")» enforce«IF enforcing.size == 1»s«ENDIF» authorization at the edge and every service behind it checks requests itself''',
                    enforcing, checking, trusting)
            }
            return new AuthorizationVerdict(Outcome.CENTRALIZED,
                '''authorization is enforced at the edge alone: «enforcing.join(", ")» check«IF enforcing.size == 1»s«ENDIF» the requests and «trusting.join(", ")» check«IF trusting.size == 1»s«ENDIF» nothing «IF trusting.size == 1»itself«ELSE»themselves«ENDIF», trusting the edge on its identity''',
                enforcing, checking, trusting)
        }
        if (trusting.empty) {
            return new AuthorizationVerdict(Outcome.DECENTRALIZED,
                '''no edge enforces authorization and every service - «checking.join(", ")» - checks requests itself''',
                enforcing, checking, trusting)
        }
        return new AuthorizationVerdict(Outcome.NOT_APPLICABLE,
            '''no edge enforces authorization, so nothing is central; «trusting.join(", ")» check«IF trusting.size == 1»s«ENDIF» nothing, which §3.8 and §3.1 report''',
            enforcing, checking, trusting)
    }
}
