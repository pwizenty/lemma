package de.fhdo.lemma.servicedsl.smells

import de.fhdo.lemma.operationdsl.diagram.AspectReference
import de.fhdo.lemma.operationdsl.diagram.NodeInfo
import de.fhdo.lemma.operationdsl.diagram.OperationGraph
import de.fhdo.lemma.servicedsl.smells.validation.RootCause
import java.util.LinkedHashMap
import java.util.List
import java.util.Map
import org.eclipse.xtend.lib.annotations.Accessors

/**
 * Detector of **Hardcoded secrets**, §3.6 of
 *
 *     Ponce, Soldani, Astudillo, Brogi: Smells and refactorings for
 *     microservices security. JSS 192 (2022) 111393.
 *
 * The paper's smell is a credential - a password, a token, a key - kept in
 * plain form in the source code, the configuration or the repository instead of
 * in a secret store. The suggested refactoring is **Encrypt Secrets at Rest**.
 *
 * ## What decides it
 *
 * One field: ``valueForm`` of a ``ConfiguredCredential``.
 * ``spring.datasource.password = sa`` and
 * ``spring.datasource.password = ${DB_PASSWORD}`` are the same property under
 * the same name, and only the first one puts the credential where anyone who
 * can read the repository can use it.
 *
 * | ``valueForm`` | Outcome |
 * |---|---|
 * | ``literal`` | a finding |
 * | ``placeholder`` | judged clean - resolving it is the deployment's business |
 * | ``placeholder`` with ``hasDefault = true`` | a finding: ``${DB_PASSWORD:sa}`` is ``sa`` for whoever does not set the name |
 * | ``empty`` | **not decidable**: a password with no value is a real default on one store and injected on another |
 * | no such aspect on a node | **not looked at**, counted apart |
 *
 * The last row is the one that keeps the result honest. A node may genuinely
 * ship no credential, and a node whose configuration was never read looks
 * exactly the same in the models - so the two are counted separately rather
 * than both as clean.
 *
 * ## Where the facts are
 *
 * On the nodes of the **operation model**, not on the microservices: the
 * configuration file is what a container ships, and the secret store the
 * refactoring moves a value into is a deployment concern. So this detector
 * reads the deployment, beside [[NonSecuredCommunicationDetector]] reading
 * the services, and shares nothing with it but the report and [[RootCause]].
 * A run without an operation model judges no credential and says so.
 *
 * A function of an [[OperationGraph]] and nothing else: no file system, no
 * workspace, no Eclipse. MRF collects facts and this decides the smell
 * (ADR-0009); what the fact deliberately does not carry is the value itself.
 *
 * @author <a href="mailto:philip.wizenty@fh-dortmund.de">Philip Wizenty</a>
 */
class HardcodedSecretsDetector {
    public static val SMELL = "Hardcoded secrets"
    public static val REFERENCE = "Ponce et al. (2022), §3.6"
    public static val REFACTORING = "Encrypt Secrets at Rest"

    static val CONFIGURED_CREDENTIAL = "ConfiguredCredential"

    static val PROPERTY = "property"
    static val KIND = "kind"
    static val VALUE_FORM = "valueForm"
    static val PLACEHOLDER = "placeholder"
    static val HAS_DEFAULT = "hasDefault"
    static val PROFILE = "profile"

    public static val LITERAL = "literal"
    public static val PLACEHOLDER_FORM = "placeholder"
    public static val EMPTY = "empty"

    static val UNNAMED_PROPERTY = "an unnamed property"
    static val UNNAMED_KIND = "unclassified"

    /**
     * Judge every credential the deployment holds.
     *
     * @param deployment the nodes and their facts, or null when no operation
     *     model was read
     * @return the findings, the credentials judged clean, the undecided ones,
     *     and the nodes no credential fact was read for
     */
    def CredentialResult detect(OperationGraph deployment) {
        val result = new CredentialResult
        if (deployment === null || deployment.empty) {
            result.problems.add("No operation model was read, so no credential was judged: " +
                "the facts sit on the nodes of the deployment.")
            return result
        }

        for (node : deployment.nodes.filter[resolved]) {
            val credentials = node.aspects.filter[name == CONFIGURED_CREDENTIAL].toList
            if (credentials.empty) {
                result.unexamined.add(describe(node))
            } else {
                credentials.forEach[judge(node, it, result)]
            }
        }
        return result
    }

    /**
     * A node as the report names it: a container with what it deploys, so a
     * reader can tell which service's configuration was not read.
     */
    private def String describe(NodeInfo node) {
        if (node.container && !node.artifacts.empty) {
            return '''«node.name» (deploys «node.artifacts.map[name].join(", ")»)'''.toString
        }
        if (node.container) {
            return '''«node.name» (deploys nothing the models declare)'''.toString
        }
        return '''«node.name» (infrastructure)'''.toString
    }

    /**
     * Judge one credential-shaped property.
     *
     * The property's name is reported and its value is not, because the fact
     * does not carry one. That is the point of the fact: a report that quoted
     * the password would publish it into one more place than the repository
     * already does.
     */
    private def void judge(NodeInfo node, AspectReference aspect,
        CredentialResult result) {
        // The operation reader keeps an aspect as the model wrote it; the
        // service reader's parser turns that text into its values.
        val values = de.fhdo.lemma.servicedsl.diagram.AspectReference.valuesOf(aspect.written)
        val property = values.get(PROPERTY) ?: UNNAMED_PROPERTY
        val kind = values.get(KIND) ?: UNNAMED_KIND
        val form = values.get(VALUE_FORM)
        val where = whereItWasFound(values)

        if (form === null) {
            result.undecided.add(
                '''«node.name»: «property»«where» - the model does not say what form its value has''')
            return
        }

        switch (form.toLowerCase) {
            case PLACEHOLDER_FORM: {
                val reference = values.get(PLACEHOLDER)
                if (values.get(HAS_DEFAULT) == "true") {
                    // A placeholder with a default is the credential in the
                    // repository under a form that reads as referenced: whoever
                    // runs the system without setting the name gets the default.
                    val cause = RootCause.ofCredential(kind)
                    val finding = new CredentialFinding(node.name, property, kind)
                    finding.profile = values.get(PROFILE)
                    finding.reason =
                        '''its placeholder carries a default stated in the repository, so whoever runs the system without setting «reference ?: "the referenced name"» holds the «kind» credential'''.toString
                    finding.rootCauseId = cause.id
                    finding.rootCauseLabel = cause.label
                    finding.evidence.add(aspect.written)
                    result.add(finding)
                } else {
                    result.referenced.add(
                        '''«node.name»: «property»«where» references «reference ?: "a name the model does not state"»''')
                }
            }
            case EMPTY:
                result.undecided.add(
                    '''«node.name»: «property»«where» has no value at all, which is either a default of the store or a value supplied elsewhere''')
            case LITERAL: {
                val cause = RootCause.ofCredential(kind)
                val finding = new CredentialFinding(node.name, property, kind)
                finding.profile = values.get(PROFILE)
                finding.reason =
                    '''its value is stated in the repository, so anyone who can read the repository holds the «kind» credential'''.toString
                finding.rootCauseId = cause.id
                finding.rootCauseLabel = cause.label
                finding.evidence.add(aspect.written)
                result.add(finding)
            }
            default:
                // A form no rule knows is not silently clean. A database
                // written by a later reconstruction may state one, and a
                // detection that ignored it would report the credential as
                // judged.
                result.undecided.add(
                    '''«node.name»: «property»«where» states the unknown value form "«form»"''')
        }
    }

    /**
     * Which profile the property was found under, as a reader needs it.
     *
     * A credential in ``application-test.properties`` is in the repository too,
     * and whether it guards anything is the reader's judgement - so the profile
     * is named rather than the fact dropped.
     */
    private def String whereItWasFound(Map<String, String> values) {
        val profile = values.get(PROFILE)
        if (profile.nullOrEmpty) {
            return ""
        }
        return ''' (profile «profile»)'''.toString
    }
}

/**
 * One credential that is in the repository, and what it was decided from.
 *
 * Not a [[Finding]]: that one names the two microservices whose channel it is
 * about, and this smell has no channel and no pair. Carrying no severity for
 * the same reason as [[Finding]] - the literature does not rank these smells.
 */
class CredentialFinding {
    /**
     * The node of the deployment that ships the configuration.
     */
    @Accessors
    val String node

    /**
     * Name of the configuration property, never its value.
     */
    @Accessors
    val String property

    /**
     * What the credential is for: ``database``, ``broker``, ``apiKey``,
     * ``token``, ``keyStore`` or ``unclassified``.
     */
    @Accessors
    val String kind

    /**
     * Profile the property was found under, ``null`` for the default
     * configuration.
     */
    @Accessors
    String profile

    @Accessors
    String reason

    @Accessors
    String rootCauseId

    @Accessors
    String rootCauseLabel

    /**
     * The fact the decision rests on, as the model states it.
     */
    @Accessors
    val List<String> evidence = newLinkedList

    new(String node, String property, String kind) {
        this.node = node
        this.property = property
        this.kind = kind
    }

    override String toString() {
        return '''«node»: «property» («kind»)'''.toString
    }
}

/**
 * What a run of [[HardcodedSecretsDetector]] found.
 *
 * Four lists rather than two, because "no finding" has three different
 * meanings here and a report that merged them would be read as the first one:
 * every credential is referenced rather than stated, some could not be judged,
 * or no credential fact was read at all.
 */
class CredentialResult {
    @Accessors
    val List<CredentialFinding> findings = newLinkedList

    /**
     * Credentials whose value is referenced from the environment, and which
     * are therefore judged clean.
     *
     * Clean for this smell only. Whether what the deployment then puts behind
     * the reference is itself a literal in the repository is the smell one
     * level out, and resolving it needs the deployment's environment, which the
     * reconstruction does not follow.
     */
    @Accessors
    val List<String> referenced = newLinkedList

    /**
     * Credentials the facts do not settle, with the reason.
     */
    @Accessors
    val List<String> undecided = newLinkedList

    /**
     * Nodes carrying no credential fact at all.
     *
     * Deliberately not clean: a node that ships no credential and a node whose
     * configuration was never read are indistinguishable in the models. The
     * container of Lakeside Mutual's Risk Management server is the second kind
     * - the service is configured for an authenticated broker, which
     * ``MessageQueue`` reports, and its ``config.json`` is not a file the
     * credential reader reads. An infrastructure node is always the second
     * kind: its credentials live in its own configuration, which the
     * reconstruction does not open.
     */
    @Accessors
    val List<String> unexamined = newLinkedList

    @Accessors
    val List<String> problems = newLinkedList

    def void add(CredentialFinding finding) {
        findings.add(finding)
    }

    /**
     * How many credentials were judged either way.
     */
    def int credentialsJudged() {
        return findings.size + referenced.size
    }

    /**
     * The findings grouped by what causes them, keyed by the cause's id and
     * ordered by where each cause is first met.
     *
     * The cause is the store, not the property and not the service: moving
     * every database password of a system into a secret store is one piece of
     * work however many services declare one.
     */
    def Map<String, List<CredentialFinding>> byRootCause() {
        val grouped = new LinkedHashMap<String, List<CredentialFinding>>
        for (finding : findings) {
            val key = finding.rootCauseId ?: "<ungrouped>"
            grouped.computeIfAbsent(key, [newLinkedList]).add(finding)
        }
        return grouped
    }

    /**
     * The nodes that ship at least one credential stated in the repository.
     */
    def int nodesAffected() {
        return findings.map[node].toSet.size
    }
}
