package de.fhdo.lemma.servicedsl.smells

import de.fhdo.lemma.operationdsl.diagram.OperationGraph
import de.fhdo.lemma.servicedsl.diagram.ServiceGraph
import de.fhdo.lemma.servicedsl.smells.validation.AuthorizationJudgement
import de.fhdo.lemma.servicedsl.smells.validation.AuthorizationVerdict
import de.fhdo.lemma.servicedsl.smells.validation.RootCause
import java.util.LinkedHashMap
import java.util.List
import org.eclipse.xtend.lib.annotations.Accessors

/**
 * Detects **Centralized authorization**, §3.10 of Ponce et al. (2022):
 * authorization enforced only at the edge, with the microservices behind
 * it checking nothing themselves and trusting the gateway on its identity.
 *
 * The subject is the system, and the facts straddle two models: the edge
 * nodes' ``EdgeAuthorization`` in the operation model, read from the
 * gateway's own configuration, and the services' ``RequestAuthentication``
 * in the service models, §3.8's fact. The detector judges once, through
 * [[AuthorizationVerdict]]. A service that introspects a token at an
 * authority still checks at the service level and counts as checking. The
 * result holds at most one finding, with the one cause
 * ``authorization:system``.
 *
 * Without an operation model the edge is unknown and the verdict depends
 * on the services alone: every one checking is decentralized, any one not
 * checking is not this smell but §3.8's. A gateway whose configuration the
 * repository does not hold withholds the verdict.
 *
 * @author <a href="mailto:philip.wizenty@fh-dortmund.de">Philip Wizenty</a>
 */
class CentralizedAuthorizationDetector {
    public static val SMELL = AuthorizationVerdict.SMELL
    public static val REFERENCE = AuthorizationVerdict.REFERENCE
    public static val REFACTORING = AuthorizationVerdict.REFACTORING

    static val EDGE_AUTHORIZATION = AuthorizationJudgement.EDGE_AUTHORIZATION
    static val AUTHORIZATION = AuthorizationJudgement.AUTHORIZATION
    static val EDGE_MECHANISM = AuthorizationJudgement.EDGE_MECHANISM
    static val REQUEST_AUTHENTICATION = AuthorizationJudgement.REQUEST_AUTHENTICATION
    static val MECHANISM = AuthorizationJudgement.MECHANISM

    def AuthorizationResult detect(ServiceGraph graph, OperationGraph deployment) {
        val result = new AuthorizationResult
        if (graph === null || graph.empty) {
            result.problems.add("No service model was read, so no authorization was judged.")
            return result
        }
        val edges = new LinkedHashMap<String, String>
        val edgeEvidence = <String>newLinkedList
        if (deployment !== null && !deployment.empty) {
            for (node : deployment.nodes.filter[resolved]) {
                val edge = node.aspects.findFirst[name == EDGE_AUTHORIZATION]
                if (edge !== null) {
                    val values = de.fhdo.lemma.servicedsl.diagram.AspectReference.valuesOf(edge.written)
                    val state = values.get(AUTHORIZATION)
                    edges.put(node.name, state)
                    result.edges.add('''«node.name»: «state ?: "unknown"»«IF values.get(EDGE_MECHANISM) !== null» («values.get(EDGE_MECHANISM)»)«ENDIF»''')
                    edgeEvidence.add(edge.written)
                }
            }
        } else {
            result.problems.add(
                "No operation model was read, so no edge was judged: the verdict rests on the services alone.")
        }
        val services = new LinkedHashMap<String, List<String>>
        val trustingEvidence = <String>newLinkedList
        for (service : graph.services.filter[resolved]) {
            val facts = service.aspects.filter[name == REQUEST_AUTHENTICATION].toList
            if (facts.empty) {
                result.unexamined.add(service.name)
            } else {
                val mechanisms = facts.map[valueOf(MECHANISM)].toList
                services.put(service.name, mechanisms)
                if (!mechanisms.filterNull.exists[it != AuthorizationVerdict.MECHANISM_NONE]) {
                    facts.forEach[trustingEvidence.add(written)]
                }
            }
        }
        val verdict = AuthorizationVerdict.of(edges, services)
        result.verdict = verdict
        result.checking.addAll(verdict.checking)
        result.trusting.addAll(verdict.trusting)
        result.enforcingEdges.addAll(verdict.enforcingEdges)
        if (verdict.outcome === AuthorizationVerdict.Outcome.UNDECIDED) {
            result.undecided.add(verdict.reason)
        }
        if (verdict.smell) {
            val cause = RootCause.ofAuthorization
            val finding = new AuthorizationFinding
            finding.enforcingEdges.addAll(verdict.enforcingEdges)
            finding.trusting.addAll(verdict.trusting)
            finding.checking.addAll(verdict.checking)
            finding.reason = verdict.reason
            finding.rootCauseId = cause.id
            finding.rootCauseLabel = cause.label
            finding.evidence.addAll(edgeEvidence)
            finding.evidence.addAll(trustingEvidence)
            result.add(finding)
        }
        return result
    }
}

/**
 * The one finding of §3.10: the edges that enforce, the services that trust
 * them alone, and the services that check themselves.
 */
class AuthorizationFinding {
    @Accessors
    val List<String> enforcingEdges = newLinkedList
    /** The services that check nothing themselves: the ones to change. */
    @Accessors
    val List<String> trusting = newLinkedList
    @Accessors
    val List<String> checking = newLinkedList
    @Accessors
    String reason
    @Accessors
    String rootCauseId
    @Accessors
    String rootCauseLabel
    @Accessors
    val List<String> evidence = newLinkedList

    override String toString() {
        return '''«rootCauseId»: «trusting.join(", ")» behind «enforcingEdges.join(", ")»'''.toString
    }
}

/**
 * What the §3.10 detection found: at most one finding, and the lists the
 * verdict was counted from.
 */
class AuthorizationResult {
    @Accessors
    AuthorizationVerdict verdict
    @Accessors
    val List<AuthorizationFinding> findings = newLinkedList
    /** Every edge node and what it enforces, as "Node: state (mechanism)". */
    @Accessors
    val List<String> edges = newLinkedList
    /** The edge nodes that enforce authorization. */
    @Accessors
    val List<String> enforcingEdges = newLinkedList
    /** Services that check requests themselves. */
    @Accessors
    val List<String> checking = newLinkedList
    /** Services that check nothing themselves. */
    @Accessors
    val List<String> trusting = newLinkedList
    /** Why the verdict was withheld, where it was. */
    @Accessors
    val List<String> undecided = newLinkedList
    /** Services with no ``RequestAuthentication`` at all. */
    @Accessors
    val List<String> unexamined = newLinkedList
    @Accessors
    val List<String> problems = newLinkedList

    def void add(AuthorizationFinding finding) {
        findings.add(finding)
    }

    /** Whether the detection looked at anything. */
    def boolean judged() {
        return verdict !== null
            && (!checking.empty || !trusting.empty || !unexamined.empty || !edges.empty)
    }

    /** The verdict as the report prints it. */
    def String outcomeWord() {
        return switch (verdict?.outcome) {
            case CENTRALIZED: "centralized at the edge"
            case DEFENCE_IN_DEPTH: "enforced at the edge and in every service"
            case DECENTRALIZED: "decentralized"
            case NOT_APPLICABLE: "not applicable, no edge enforces"
            case UNDECIDED: "not decidable"
            default: "not judged"
        }
    }
}
