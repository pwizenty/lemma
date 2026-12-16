package de.fhdo.lemma.servicedsl.smells

import de.fhdo.lemma.servicedsl.diagram.AspectReference
import de.fhdo.lemma.servicedsl.diagram.InterfaceNode
import de.fhdo.lemma.servicedsl.diagram.OperationNode
import de.fhdo.lemma.servicedsl.diagram.ServiceGraph
import de.fhdo.lemma.servicedsl.diagram.ServiceNode
import de.fhdo.lemma.servicedsl.smells.validation.AccessRule
import de.fhdo.lemma.servicedsl.smells.validation.AccessVerdict
import de.fhdo.lemma.servicedsl.smells.validation.PathPattern
import de.fhdo.lemma.servicedsl.smells.validation.RootCause
import java.util.LinkedHashMap
import java.util.List
import java.util.Map
import org.eclipse.xtend.lib.annotations.Accessors

/**
 * Detector of **Insufficient access control**, §3.1 of
 *
 *     Ponce, Soldani, Astudillo, Brogi: Smells and refactorings for
 *     microservices security. JSS 192 (2022) 111393.
 *
 * The paper's smell is a microservice that does not restrict who may invoke
 * which of its operations, so any caller that reaches it may do anything it
 * offers. The suggested refactoring is **Use OAuth 2.0**: access control
 * enacted and verifiable per request.
 *
 * ## What decides it
 *
 * Per operation, by [[AccessVerdict]], which the editor's validator shares:
 * the ``PreAuthorize`` aspect on the operation, and the ``AccessRule``
 * aspects of its microservice matched against the operation's address in
 * their order, the first match deciding, as Spring decides. The
 * ``SecurityFilterChain`` aspect says whether the chain authorizes at all
 * and whether an annotation takes effect.
 *
 * | Outcome | Counted as |
 * |---|---|
 * | FINDING | a finding, grouped by the service whose chain it is |
 * | GUARDED | judged clean |
 * | DECLARED_OPEN | judged clean, **and listed**: the sum of the declared exceptions is the attack surface a system admits to |
 * | UNDECIDED | not decidable, with the reason |
 * | a service with no chain fact | **not looked at**, counted apart, its operations unjudged |
 *
 * The last row keeps the result honest: a service that authorizes through
 * something the reconstruction does not read - a Node router, a gateway in
 * front of it - and a service that authorizes nothing look the same in the
 * models, so neither is called clean.
 *
 * ## Where the facts are
 *
 * On the microservice and its operations in the **service model**, beside
 * the channel facts [[NonSecuredCommunicationDetector]] reads. A function of
 * a [[ServiceGraph]] and nothing else: no file system, no workspace, no
 * Eclipse. MRF collects facts and this decides the smell (ADR-0009); matching
 * ``/customers/**`` against ``/customers/{id}`` is this side's judgement.
 *
 * @author <a href="mailto:philip.wizenty@fh-dortmund.de">Philip Wizenty</a>
 */
class InsufficientAccessControlDetector {
    public static val SMELL = AccessVerdict.SMELL
    public static val REFERENCE = AccessVerdict.REFERENCE
    public static val REFACTORING = AccessVerdict.REFACTORING

    static val ACCESS_RULE = "AccessRule"
    static val SECURITY_FILTER_CHAIN = "SecurityFilterChain"
    static val PRE_AUTHORIZE = "PreAuthorize"

    static val PATTERN = "pattern"
    static val ACCESS = "access"
    static val ROLE = "role"
    static val METHOD = "method"
    static val DECLARED_OPEN = "declaredOpen"
    static val AUTHORIZATION = "authorization"
    static val METHOD_SECURITY = "methodSecurity"
    static val VALUE = "value"
    static val MECHANISM = "mechanism"

    /**
     * The mapping aspects, and the HTTP method each stands for.
     */
    static val VERBS = #{
        "GetMapping" -> "GET", "PostMapping" -> "POST", "PutMapping" -> "PUT",
        "DeleteMapping" -> "DELETE", "PatchMapping" -> "PATCH"
    }

    /**
     * Judge every operation of every service the graph holds.
     *
     * @param graph the services and their facts
     * @return the findings, the operations judged guarded, the declared
     *     exceptions, the undecided ones, and the services no chain fact was
     *     read for
     */
    def AccessResult detect(ServiceGraph graph) {
        val result = new AccessResult
        if (graph.empty) {
            result.problems.add("No service model was read, so no access control was judged.")
            return result
        }

        for (service : graph.services.filter[resolved]) {
            val chain = service.aspects.findFirst[name == SECURITY_FILTER_CHAIN]
            if (chain === null) {
                result.unexamined.add(service.name)
            } else {
                val rules = service.aspects.filter[name == ACCESS_RULE].map[toRule].toList
                for (anInterface : service.interfaces) {
                    for (operation : anInterface.operations) {
                        judge(service, anInterface, operation, chain, rules, result)
                    }
                }
            }
        }
        return result
    }

    private def AccessRule toRule(AspectReference aspect) {
        val rule = new AccessRule(aspect.valueOf(PATTERN), aspect.valueOf(ACCESS))
        rule.role = aspect.valueOf(ROLE)
        rule.method = aspect.valueOf(METHOD)
        rule.declaredOpen = "true".equalsIgnoreCase(aspect.valueOf(DECLARED_OPEN))
        rule.written = aspect.written
        return rule
    }

    private def void judge(ServiceNode service, InterfaceNode anInterface,
        OperationNode operation, AspectReference chain, List<AccessRule> rules,
        AccessResult result) {
        val path = pathOf(anInterface, operation)
        val verb = verbOf(operation)
        val annotation = operation.aspects.findFirst[name == PRE_AUTHORIZE]
        val verdict = AccessVerdict.of(chain.valueOf(AUTHORIZATION),
            "true".equalsIgnoreCase(chain.valueOf(METHOD_SECURITY)),
            annotation?.valueOf(VALUE), annotation?.valueOf(MECHANISM), rules, path, verb)

        val where = '''«service.name».«anInterface.name».«operation.name» («verb ?: "any"» «path ?: "<no address>"»)'''
        switch (verdict.outcome) {
            case FINDING: {
                val cause = RootCause.ofAccess(service.name)
                val finding = new AccessFinding(service.name, anInterface.name, operation.name)
                finding.path = path
                finding.verb = verb
                finding.reason = verdict.reason
                finding.rootCauseId = cause.id
                finding.rootCauseLabel = cause.label
                finding.evidence.add(chain.written)
                if (verdict.rule?.written !== null) {
                    finding.evidence.add(verdict.rule.written)
                }
                if (annotation !== null) {
                    finding.evidence.add(annotation.written)
                }
                result.add(finding)
            }
            case GUARDED:
                result.guarded.add('''«where»: «verdict.reason»''')
            case DECLARED_OPEN:
                result.declaredOpen.add('''«where»: «verdict.reason»''')
            case UNDECIDED:
                result.undecided.add('''«where» - «verdict.reason»''')
        }
    }

    /**
     * The operation's full address, relative as the model states it: the
     * interface's first REST address and the operation's own. Null where
     * neither states one, in which case no rule can be matched.
     */
    private def String pathOf(InterfaceNode anInterface, OperationNode operation) {
        val interfaceAddress = anInterface.endpoints.map[addresses].flatten.head
        val operationAddress = operation.endpoints.map[addresses].flatten.head
        if (interfaceAddress === null && operationAddress === null) {
            return null
        }
        return PathPattern.join(interfaceAddress, operationAddress)
    }

    private def String verbOf(OperationNode operation) {
        return operation.aspects.map[VERBS.get(name)].filterNull.head
    }
}

/**
 * One operation anyone who reaches the port may invoke, and what it was
 * decided from.
 *
 * Not a [[Finding]]: that one is about a channel between two microservices,
 * and this smell is about one microservice's own door. No severity, for the
 * same reason as [[Finding]] - the literature does not rank these smells.
 */
class AccessFinding {
    @Accessors
    val String service

    @Accessors
    val String anInterface

    @Accessors
    val String operation

    /**
     * The operation's full address, as the models state it.
     */
    @Accessors
    String path

    /**
     * The HTTP method, or null where the model does not say.
     */
    @Accessors
    String verb

    @Accessors
    String reason

    @Accessors
    String rootCauseId

    @Accessors
    String rootCauseLabel

    /**
     * The facts the decision rests on, as the model states them: the chain,
     * the rule that matched, the annotation that had no effect.
     */
    @Accessors
    val List<String> evidence = newLinkedList

    new(String service, String anInterface, String operation) {
        this.service = service
        this.anInterface = anInterface
        this.operation = operation
    }

    override String toString() {
        return '''«service».«anInterface».«operation»'''.toString
    }
}

/**
 * What a run of [[InsufficientAccessControlDetector]] found.
 *
 * Five lists rather than two, because "no finding" has four meanings here
 * and a report that merged them would be read as the first: every operation
 * is guarded, some are open on purpose, some could not be judged, or no
 * chain fact was read for the service at all.
 */
class AccessResult {
    @Accessors
    val List<AccessFinding> findings = newLinkedList

    /**
     * Operations a rule or an annotation restricts.
     */
    @Accessors
    val List<String> guarded = newLinkedList

    /**
     * Operations open on purpose: their pattern comes from a named constant
     * of the configuration. Clean for this smell, and listed, because a
     * deliberate exception belongs in the report - the sum of the exceptions
     * is the actual attack surface.
     */
    @Accessors
    val List<String> declaredOpen = newLinkedList

    /**
     * Operations the facts do not settle, with the reason.
     */
    @Accessors
    val List<String> undecided = newLinkedList

    /**
     * Services carrying no chain fact at all.
     *
     * Deliberately not clean: a service that authorizes through something
     * the reconstruction does not read and a service that authorizes nothing
     * look the same in the models. The Risk Management server of Lakeside
     * Mutual is the first kind - a Node service whose router this reader does
     * not open.
     */
    @Accessors
    val List<String> unexamined = newLinkedList

    @Accessors
    val List<String> problems = newLinkedList

    def void add(AccessFinding finding) {
        findings.add(finding)
    }

    /**
     * How many operations were judged either way.
     */
    def int operationsJudged() {
        return findings.size + guarded.size + declaredOpen.size
    }

    /**
     * The findings grouped by what causes them, keyed by the cause's id and
     * ordered by where each cause is first met.
     *
     * The cause is the service whose chain it is: the refactoring is one
     * filter chain per service, and every operation of that service the
     * detection reported is one piece of work.
     */
    def Map<String, List<AccessFinding>> byRootCause() {
        val grouped = new LinkedHashMap<String, List<AccessFinding>>
        for (finding : findings) {
            val key = finding.rootCauseId ?: "<ungrouped>"
            grouped.computeIfAbsent(key, [newLinkedList]).add(finding)
        }
        return grouped
    }

    /**
     * The services with at least one operation anyone may invoke.
     */
    def int servicesAffected() {
        return findings.map[service].toSet.size
    }
}
