package de.fhdo.lemma.servicedsl.smells

import de.fhdo.lemma.operationdsl.diagram.NodeInfo
import de.fhdo.lemma.operationdsl.diagram.OperationGraph
import de.fhdo.lemma.servicedsl.smells.validation.ExposureVerdict
import de.fhdo.lemma.servicedsl.smells.validation.RootCause
import java.util.LinkedHashMap
import java.util.List
import java.util.Map
import org.eclipse.xtend.lib.annotations.Accessors

/**
 * Detector of **Publicly accessible microservices**, §3.2 of
 *
 *     Ponce, Soldani, Astudillo, Brogi: Smells and refactorings for
 *     microservices security. JSS 192 (2022) 111393.
 *
 * The paper's smell is a microservice that should be reachable only from
 * inside the application and can be invoked from outside it. The suggested
 * refactoring is **Add an API Gateway**: exactly one component reachable
 * from outside, everything else only through it.
 *
 * ## What decides it
 *
 * The deployment, not the service: a Compose service with ``ports:`` is
 * bound on the host, one with ``expose:`` or neither is not. Judged per
 * node by [[ExposureVerdict]], which the editor's validator shares, from
 * three facts the reconstruction attaches to the node - ``NodeExposure``,
 * ``NodeRole`` and one ``PublishedPort`` per mapping:
 *
 * | What the facts state | Outcome |
 * |---|---|
 * | published, and the role is gateway, reverse proxy or frontend | **reachable by design**, listed |
 * | published on every interface, any other role | a **finding** |
 * | published on the loopback interface only | **reachable from the host alone**, listed |
 * | internal: ``expose:`` or no mapping at all | judged clean |
 * | unresolved: ``network_mode: host``, or a mapping the reader could not read | **not decidable** |
 * | no ``NodeExposure`` on the node | **not looked at**, counted apart |
 *
 * The role row is the one that keeps this from reporting the refactoring as
 * the smell: the NGINX of Lakeside Mutual's load-balancing demonstration
 * publishes port 80, and it is the one published node of that file that
 * should be. The last row keeps the result honest: a node written by a
 * reconstruction that did not read exposure looks like a node with nothing
 * published, and the two are counted apart.
 *
 * ## Where the facts are
 *
 * On the nodes of the **operation model**, beside the credential facts of
 * §3.6, and read from the same [[OperationGraph]]. A run without an
 * operation model judges no node and says so. A function of the graph and
 * nothing else: no file system, no workspace, no Eclipse. MRF collects the
 * facts and this decides the smell (ADR-0009).
 *
 * @author <a href="mailto:philip.wizenty@fh-dortmund.de">Philip Wizenty</a>
 */
class PubliclyAccessibleDetector {
    public static val SMELL = ExposureVerdict.SMELL
    public static val REFERENCE = ExposureVerdict.REFERENCE
    public static val REFACTORING = ExposureVerdict.REFACTORING

    static val NODE_EXPOSURE = "NodeExposure"
    static val NODE_ROLE = "NodeRole"
    static val PUBLISHED_PORT = "PublishedPort"
    static val ROLE = "role"

    /**
     * Judge every node of the deployment.
     *
     * @param deployment the nodes and their facts, or null when no operation
     *     model was read
     * @return the findings, the nodes reachable by design, the ones reachable
     *     from the host alone, the internal ones, the undecided ones, and the
     *     nodes no exposure fact was read for
     */
    def ExposureResult detect(OperationGraph deployment) {
        val result = new ExposureResult
        if (deployment === null || deployment.empty) {
            result.problems.add("No operation model was read, so no node was judged for exposure: " +
                "the facts sit on the nodes of the deployment.")
            return result
        }

        for (node : deployment.nodes.filter[resolved]) {
            val exposure = node.aspects.findFirst[name == NODE_EXPOSURE]
            if (exposure === null) {
                result.unexamined.add(describe(node))
            } else {
                judge(node, result)
            }
        }
        return result
    }

    private def String describe(NodeInfo node) {
        if (node.container && !node.artifacts.empty) {
            return '''«node.name» (deploys «node.artifacts.map[name].join(", ")»)'''.toString
        }
        if (node.container) {
            return '''«node.name» (deploys nothing the models declare)'''.toString
        }
        return '''«node.name» (infrastructure)'''.toString
    }

    private def void judge(NodeInfo node, ExposureResult result) {
        // The operation reader keeps an aspect as the model wrote it; the
        // service reader's parser turns that text into its values.
        val facts = node.aspects.filter[
            name == NODE_EXPOSURE || name == NODE_ROLE || name == PUBLISHED_PORT
        ].toList
        val exposure = valuesOf(node, NODE_EXPOSURE).head
        val role = valuesOf(node, NODE_ROLE).head
        val mappings = valuesOf(node, PUBLISHED_PORT)

        val verdict = ExposureVerdict.of(exposure?.get(ExposureVerdict.EXPOSURE),
            role?.get(ROLE), mappings)
        val what = role?.get(ROLE) ?: ExposureVerdict.ROLE_UNCLASSIFIED
        switch (verdict.outcome) {
            case FINDING: {
                val cause = RootCause.ofExposure(node.name)
                val finding = new ExposureFinding(node.name, what)
                finding.ports.addAll(verdict.ports)
                finding.deploys.addAll(node.artifacts.map[name])
                finding.reason = verdict.reason
                finding.rootCauseId = cause.id
                finding.rootCauseLabel = cause.label
                finding.evidence.addAll(facts.map[written])
                result.add(finding)
            }
            case BY_ROLE:
                result.byRole.add('''«node.name» («what»): «verdict.ports.join(", ")»''')
            case LOOPBACK:
                result.loopback.add('''«node.name» («what»): «verdict.ports.join(", ")»''')
            case INTERNAL:
                result.internal.add('''«node.name» («what»)''')
            case UNDECIDED:
                result.undecided.add('''«node.name» («what») - «verdict.reason»''')
        }
    }

    private def List<Map<String, String>> valuesOf(NodeInfo node, String aspect) {
        return node.aspects.filter[name == aspect].map[
            de.fhdo.lemma.servicedsl.diagram.AspectReference.valuesOf(written)
        ].toList
    }
}

/**
 * One node reachable from outside the deployment, and what it was decided
 * from. Carrying no severity, as every finding here does: the literature
 * does not rank these smells.
 */
class ExposureFinding {
    /**
     * The node of the deployment.
     */
    @Accessors
    val String node

    /**
     * What the node is for, as the fact states it: ``unclassified`` for a
     * backend, ``monitoring`` for an admin server, ``broker`` for a broker.
     */
    @Accessors
    val String role

    /**
     * The mappings that leave the deployment, as ``host->container``.
     */
    @Accessors
    val List<String> ports = newLinkedList

    /**
     * The microservices the node deploys, by simple name. Empty for an
     * infrastructure node.
     */
    @Accessors
    val List<String> deploys = newLinkedList

    @Accessors
    String reason

    @Accessors
    String rootCauseId

    @Accessors
    String rootCauseLabel

    /**
     * The facts the decision rests on, as the model states them.
     */
    @Accessors
    val List<String> evidence = newLinkedList

    new(String node, String role) {
        this.node = node
        this.role = role
    }

    override String toString() {
        return '''«node»: «ports.join(", ")»'''.toString
    }
}

/**
 * What a run of [[PubliclyAccessibleDetector]] found.
 *
 * Six lists, because "no finding" has five meanings here: every published
 * node is the entry point by role, or reachable from the host alone, or
 * nothing is published, or a node could not be judged, or no exposure fact
 * was read at all. A report that merged them would be read as the first.
 */
class ExposureResult {
    @Accessors
    val List<ExposureFinding> findings = newLinkedList

    /**
     * Nodes reachable from outside by their role - the gateway, a reverse
     * proxy, a frontend. Listed, because the list is what the paper's
     * refactoring says should be exactly one component long.
     */
    @Accessors
    val List<String> byRole = newLinkedList

    /**
     * Nodes published on the loopback interface alone: a development
     * convenience the host reaches and the network does not.
     */
    @Accessors
    val List<String> loopback = newLinkedList

    /**
     * Nodes that bind nothing on the host.
     */
    @Accessors
    val List<String> internal = newLinkedList

    /**
     * Nodes the facts do not settle, with the reason.
     */
    @Accessors
    val List<String> undecided = newLinkedList

    /**
     * Nodes carrying no exposure fact at all. Deliberately not clean: a node
     * written by a reconstruction that did not read the Compose file's
     * ``ports:`` looks exactly like one that maps nothing.
     */
    @Accessors
    val List<String> unexamined = newLinkedList

    @Accessors
    val List<String> problems = newLinkedList

    def void add(ExposureFinding finding) {
        findings.add(finding)
    }

    /**
     * How many nodes were judged either way.
     */
    def int nodesJudged() {
        return findings.size + byRole.size + loopback.size + internal.size + undecided.size
    }

    /**
     * The findings grouped by what causes them, keyed by the cause's id and
     * ordered by where each cause is first met. One cause per node, because
     * the Compose file states the mapping per node; the refactoring is
     * nevertheless one change for the deployment, which a request accounts
     * for by carrying every cause.
     */
    def Map<String, List<ExposureFinding>> byRootCause() {
        val grouped = new LinkedHashMap<String, List<ExposureFinding>>
        for (finding : findings) {
            val key = finding.rootCauseId ?: "<ungrouped>"
            grouped.computeIfAbsent(key, [newLinkedList]).add(finding)
        }
        return grouped
    }

    /**
     * Whether the deployment has an entry point at all: a node reachable
     * from outside by the role of a gateway or a reverse proxy. Without one
     * the refactoring adds a gateway; with one it routes through it.
     */
    def boolean hasGateway() {
        return byRole.exists[
            contains("(" + ExposureVerdict.ROLE_GATEWAY + ")")
                || contains("(" + ExposureVerdict.ROLE_REVERSE_PROXY + ")")
        ]
    }
}
