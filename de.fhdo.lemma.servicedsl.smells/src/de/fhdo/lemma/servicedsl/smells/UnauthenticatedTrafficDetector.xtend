package de.fhdo.lemma.servicedsl.smells

import de.fhdo.lemma.servicedsl.diagram.AspectReference
import de.fhdo.lemma.servicedsl.diagram.ServiceGraph
import de.fhdo.lemma.servicedsl.diagram.ServiceNode
import de.fhdo.lemma.servicedsl.smells.validation.AuthenticationJudgement
import de.fhdo.lemma.servicedsl.smells.validation.AuthenticationVerdict
import de.fhdo.lemma.servicedsl.smells.validation.RootCause
import java.util.LinkedHashMap
import java.util.List
import java.util.Map
import org.eclipse.xtend.lib.annotations.Accessors

/**
 * Detects **Unauthenticated traffic**, §3.8 of Ponce et al. (2022), in the
 * service models: a microservice that accepts a request without establishing
 * who sent it.
 *
 * Judged per service through [[AuthenticationVerdict]], over two facts the
 * reconstruction states: what the service's connectors demand of a client
 * (``clientAuth`` of its ``ServerEndpoint`` aspects, §3.7's fact) and what
 * the service checks on the request above the transport (its
 * ``RequestAuthentication`` aspects). The paper names two refactorings and
 * requires both, so a service is clean only with both halves, and a finding
 * says which half is missing.
 *
 * A service with no ``RequestAuthentication`` aspect is counted as not
 * looked at: its configuration was never read, which is not the same as a
 * chain that states no check - the reconstruction writes ``mechanism = none``
 * for the latter.
 *
 * Beside the findings, the detector reports a **mismatch** where a callee
 * demands a mechanism that one of its reconstructed callers does not send:
 * a reconstruction gap or a broken system, and in either case not a finding
 * of this smell, so it is listed apart rather than counted with them.
 *
 * @author <a href="mailto:philip.wizenty@fh-dortmund.de">Philip Wizenty</a>
 */
class UnauthenticatedTrafficDetector {
    public static val SMELL = AuthenticationVerdict.SMELL
    public static val REFERENCE = AuthenticationVerdict.REFERENCE
    public static val REFACTORING = AuthenticationVerdict.REFACTORING

    static val REQUEST_AUTHENTICATION = AuthenticationJudgement.REQUEST_AUTHENTICATION
    static val CALL_CREDENTIAL = AuthenticationJudgement.CALL_CREDENTIAL
    static val SERVER_ENDPOINT = AuthenticationJudgement.SERVER_ENDPOINT
    static val SERVICE_CALL = "ServiceCall"
    static val MECHANISM = AuthenticationJudgement.MECHANISM
    static val FILTER = AuthenticationJudgement.FILTER
    static val CLIENT_AUTH = AuthenticationJudgement.CLIENT_AUTH
    static val TLS_ENABLED = AuthenticationJudgement.TLS_ENABLED
    static val CREDENTIAL_KIND = "credentialKind"
    static val TARGET = "target"
    static val TARGET_KIND = "targetKind"
    static val KIND_SERVICE = "SERVICE"
    static val MECHANISM_NONE = AuthenticationVerdict.MECHANISM_NONE
    static val MECHANISM_MUTUAL_TLS = AuthenticationVerdict.MECHANISM_MUTUAL_TLS

    def AuthenticationResult detect(ServiceGraph graph) {
        val result = new AuthenticationResult
        if (graph.empty) {
            result.problems.add("No service model was read, so no request authentication was judged.")
            return result
        }
        // Who is called by another microservice: the targets of every
        // ServiceCall fact, so a service nobody calls is judged as reached
        // by the system's clients alone.
        val calledByServices = graph.services.filter[resolved]
            .map[aspects.filter[name == SERVICE_CALL]].flatten
            .filter[(valueOf(TARGET_KIND) ?: KIND_SERVICE) == KIND_SERVICE]
            .map[valueOf(TARGET)].filterNull.toSet
        for (service : graph.services.filter[resolved]) {
            val checks = service.aspects.filter[name == REQUEST_AUTHENTICATION].toList
            if (checks.empty) {
                result.unexamined.add(service.name)
            } else {
                judge(service, checks, calledByServices.contains(service.name), result)
            }
        }
        for (caller : graph.services.filter[resolved]) {
            for (call : caller.aspects.filter[name == SERVICE_CALL]) {
                mismatch(caller, call, graph, result)
            }
        }
        return result
    }

    private def void judge(ServiceNode service, List<AspectReference> checks,
        boolean calledByServices, AuthenticationResult result) {
        val mechanisms = checks.map[valueOf(MECHANISM)].toList
        val endpoints = service.aspects.filter[name == SERVER_ENDPOINT].toList
        val clientAuth = AuthenticationJudgement.clientAuthOf(endpoints.map[
            AuthenticationJudgement.demandOf(valueOf(TLS_ENABLED), valueOf(CLIENT_AUTH))
        ].toList)
        val verdict = AuthenticationVerdict.of(clientAuth, mechanisms, calledByServices)
        val where = '''«service.name» (request: «describe(checks)»; transport: clientAuth «clientAuth ?: "unknown"»; «
            IF calledByServices»called by another service«ELSE»called by no reconstructed service«ENDIF»)'''

        if (verdict.smell) {
            val cause = RootCause.ofAuthentication(service.name)
            val finding = new AuthenticationFinding(service.name)
            finding.mechanisms.addAll(mechanisms.filterNull)
            finding.clientAuth = clientAuth
            finding.calledByServices = calledByServices
            finding.missingHalf = verdict.missingHalf
            finding.reason = verdict.reason
            finding.rootCauseId = cause.id
            finding.rootCauseLabel = cause.label
            finding.transportCauseId = RootCause.ofCall(service.name).id
            checks.forEach[finding.evidence.add(written)]
            endpoints.forEach[finding.evidence.add(written)]
            result.add(finding)
        } else if (verdict.outcome === AuthenticationVerdict.Outcome.AUTHENTICATED) {
            result.authenticated.add('''«where»: «verdict.reason»''')
        } else {
            result.undecided.add('''«where» - «verdict.reason»''')
        }
    }

    /**
     * A caller that sends nothing a callee demands. ``mutualTls`` as a
     * mechanism is the transport's and needs no header, so it is left out
     * of what the caller has to send.
     */
    private def void mismatch(ServiceNode caller, AspectReference call, ServiceGraph graph,
        AuthenticationResult result) {
        val target = call.valueOf(TARGET)
        val kind = call.valueOf(TARGET_KIND)
        if (target === null || (kind !== null && KIND_SERVICE != kind)) {
            return
        }
        val callee = graph.services.findFirst[name == target && resolved]
        if (callee === null) {
            return
        }
        val demanded = callee.aspects.filter[name == REQUEST_AUTHENTICATION]
            .map[valueOf(MECHANISM)].filterNull
            .filter[it != MECHANISM_NONE && it != MECHANISM_MUTUAL_TLS
                && it != AuthenticationVerdict.MECHANISM_UNRESOLVED].toSet
        if (demanded.empty) {
            return
        }
        val sent = caller.aspects.filter[name == CALL_CREDENTIAL]
            .map[valueOf(CREDENTIAL_KIND)].filterNull.toSet
        if (demanded.exists[sent.contains(it)]) {
            return
        }
        result.mismatches.add(
            '''«caller.name» -> «target»: the callee demands «demanded.join(", ")» and the caller is reconstructed sending «
                IF sent.empty»no credential«ELSE»«sent.join(", ")»«ENDIF»''')
    }

    private def String describe(List<AspectReference> checks) {
        return checks.map[
            val filter = valueOf(FILTER)
            '''«valueOf(MECHANISM)»«IF filter !== null» (`«filter»`)«ENDIF»'''.toString
        ].join(", ")
    }
}

/**
 * One service that accepts requests without establishing who sent them.
 */
class AuthenticationFinding {
    @Accessors
    val String service
    /** The mechanisms the service's chain states, ``none`` included. */
    @Accessors
    val List<String> mechanisms = newLinkedList
    @Accessors
    String clientAuth
    /** Whether another reconstructed microservice calls it. */
    @Accessors
    boolean calledByServices
    /** ``transport``, ``request`` or ``both``. */
    @Accessors
    String missingHalf
    @Accessors
    String reason
    @Accessors
    String rootCauseId
    @Accessors
    String rootCauseLabel
    /** §3.7's cause for the same service, ``endpoint:<service>``. */
    @Accessors
    String transportCauseId
    @Accessors
    val List<String> evidence = newLinkedList

    new(String service) {
        this.service = service
    }

    override String toString() {
        return service
    }
}

/**
 * What the §3.8 detection found, in six lists: findings, judged
 * authenticated, undecided, not looked at, mismatches, problems.
 */
class AuthenticationResult {
    @Accessors
    val List<AuthenticationFinding> findings = newLinkedList
    @Accessors
    val List<String> authenticated = newLinkedList
    @Accessors
    val List<String> undecided = newLinkedList
    @Accessors
    val List<String> unexamined = newLinkedList
    @Accessors
    val List<String> mismatches = newLinkedList
    @Accessors
    val List<String> problems = newLinkedList

    def void add(AuthenticationFinding finding) {
        findings.add(finding)
    }

    def int servicesJudged() {
        return findings.size + authenticated.size + undecided.size
    }

    /** Called by another service, mutual TLS in place, nothing checks the request. */
    def List<AuthenticationFinding> transportOnly() {
        return findings.filter[missingHalf == "request" && calledByServices].toList
    }

    /** Called by no reconstructed service, nothing checks the request. */
    def List<AuthenticationFinding> userFacing() {
        return findings.filter[missingHalf == "request" && !calledByServices].toList
    }

    def List<AuthenticationFinding> requestOnly() {
        return findings.filter[missingHalf == "transport"].toList
    }

    def List<AuthenticationFinding> neither() {
        return findings.filter[missingHalf == "both"].toList
    }

    def Map<String, List<AuthenticationFinding>> byRootCause() {
        val grouped = new LinkedHashMap<String, List<AuthenticationFinding>>
        for (finding : findings) {
            val key = finding.rootCauseId ?: "<ungrouped>"
            grouped.computeIfAbsent(key, [newLinkedList]).add(finding)
        }
        return grouped
    }
}
