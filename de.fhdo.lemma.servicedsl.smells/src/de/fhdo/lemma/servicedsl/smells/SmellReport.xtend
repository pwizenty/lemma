package de.fhdo.lemma.servicedsl.smells

import de.fhdo.lemma.servicedsl.diagram.ServiceGraph
import java.util.List

/**
 * The report a detection run writes.
 *
 * Markdown, for the same reasons the diagrams are PlantUML: it is diffable, it
 * renders where the models are read, and it needs nothing installed. A function
 * of the result and the graph, so what it says can be checked without an
 * Eclipse.
 *
 * @author <a href="mailto:philip.wizenty@fh-dortmund.de">Philip Wizenty</a>
 */
class SmellReport {
    /**
     * Write the report of one detection run.
     *
     * @param result what was found
     * @param graph the services it was found in
     * @return the Markdown of the report
     */
    def String write(DetectionResult result, ServiceGraph graph) {
        return write(result, graph, emptyList)
    }

    /**
     * Write the report of a run that judged both smells.
     *
     * @param result what the channel detection found
     * @param credentials what the credential detection found
     * @param graph the services it was found in
     * @param unmodelled deployment nodes that deploy no reconstructed
     *     microservice, from [[DeploymentCoverage]]
     * @return the Markdown of the report
     */
    def String write(DetectionResult result, CredentialResult credentials,
        ServiceGraph graph, List<String> unmodelled) {
        this.credentials = credentials
        return write(result, graph, unmodelled)
    }

    /**
     * Write the report of a run that judged all three smells.
     *
     * @param result what the channel detection found
     * @param credentials what the credential detection found
     * @param access what the access-control detection found
     * @param graph the services it was found in
     * @param unmodelled deployment nodes that deploy no reconstructed
     *     microservice, from [[DeploymentCoverage]]
     * @return the Markdown of the report
     */
    def String write(DetectionResult result, CredentialResult credentials,
        AccessResult access, ServiceGraph graph, List<String> unmodelled) {
        this.credentials = credentials
        this.access = access
        return write(result, graph, unmodelled)
    }

    /**
     * What the access-control detection found, empty for a run that did not
     * judge it. Its section is left out when it holds nothing, as the
     * credential section is.
     */
    var AccessResult access = new AccessResult

    /**
     * What the credential detection found, empty for a run that judged only
     * the channels. Its section is left out entirely when it holds nothing, so
     * a report of such a run reads as it did before the second detector
     * existed.
     */
    var CredentialResult credentials = new CredentialResult

    /**
     * Write the report, with what the deployment holds beside the judged
     * services.
     *
     * @param result what was found
     * @param graph the services it was found in
     * @param unmodelled deployment nodes that deploy no reconstructed
     *     microservice, from [[DeploymentCoverage]]
     * @return the Markdown of the report
     */
    def String write(DetectionResult result, ServiceGraph graph, List<String> unmodelled) {
        return '''
            # Security smells

            Detected in «graph.services.filter[resolved].size» microservice(s) of the selected service models and the models they import.
            «IF judgedCredentials || judgedAccess»

            «IF judgedCredentials && judgedAccess»Three«ELSE»Two«ENDIF» smells are judged. *Findings* below counts §3.7, one per channel, from the service models«IF judgedCredentials»; the credential rows count §3.6, one per property and node, from the operation model«ENDIF»«IF judgedAccess»; the operation rows count §3.1, one per operation, from the service models«ENDIF».
            «ENDIF»

            | | |
            |---|---|
            | Findings | «result.findings.size» |
            | Root causes behind them | «result.byRootCause.size» |
            | Channels judged protected | «result.secured.size» |
            | Channels encrypted but not mutually authenticated | «result.notMutual.size» |
            | Channels that could not be judged | «result.undecided.size» |
            | Services with no fact about a channel | «result.unjudged.size» |
            «IF judgedCredentials»
                | Credentials kept in the repository | «credentials.findings.size» |
                | Credentials referenced from the environment | «credentials.referenced.size» |
                | Credentials that could not be judged | «credentials.undecided.size» |
                | Nodes with no credential fact | «credentials.unexamined.size» |
            «ENDIF»
            «IF judgedAccess»
                | Operations anyone may invoke | «access.findings.size» |
                | Operations judged guarded | «access.guarded.size» |
                | Operations open on purpose | «access.declaredOpen.size» |
                | Operations that could not be judged | «access.undecided.size» |
                | Services with no access-control fact | «access.unexamined.size» |
            «ENDIF»
            «IF !unmodelled.empty»
                | Deployment nodes deploying no reconstructed microservice | «unmodelled.size» |
            «ENDIF»

            ## «NonSecuredCommunicationDetector.SMELL»

            «NonSecuredCommunicationDetector.REFERENCE». The smell holds whenever two microservices interact without a secure channel, *even if they are within the same network*. Suggested refactoring: **«NonSecuredCommunicationDetector.REFACTORING»** — mutual rather than plain TLS, because it also authenticates the peers.

            «IF result.findings.empty»
                No finding.«IF !result.undecided.empty» That is not the same as a system without the smell: «result.undecided.size» channel(s) below could not be judged.«ENDIF»«IF !result.unjudged.empty» «result.unjudged.size» service(s) carry no fact about any channel of theirs, so they were not judged at all.«ENDIF»

            «ELSE»
                «FOR finding : result.findings»
                    ### «finding.caller» → «finding.callee»

                    - **Channel:** «finding.channel»
                    - **Why:** «finding.reason»
                    - **Refactoring:** «finding.refactoring»
                    «IF !finding.evidence.empty»
                        - **Evidence, as the models state it:**
                        «FOR item : finding.evidence»
                            «"  "»- `«item»`
                        «ENDFOR»
                    «ENDIF»

                «ENDFOR»
            «ENDIF»
            «IF !result.byRootCause.empty»
                ### What has to change

                «result.findings.size» finding(s) come from «result.byRootCause.size» cause(s). A cause is the unit a refactoring acts on, because mutual TLS has to be applied to both ends of every channel it covers at once.

                The cause's id is quoted so that a verification can ask whether
                *this* cause still has findings, rather than only whether the
                total fell.

                «FOR cause : result.byRootCause.entrySet»
                    - **«cause.value.head.rootCauseLabel ?: cause.key»** (`«cause.key»`) — «cause.value.size» finding(s)
                «ENDFOR»

            «ENDIF»
            «IF !result.notMutual.empty»
                ### Encrypted, but not mutually authenticated

                Not findings: §3.7 is resolved by TLS. But the refactoring the paper prescribes
                for it is *mutual* TLS, so these channels were secured by a weaker means than the
                one cited, and this is where §3.8 Unauthenticated traffic begins.

                «FOR entry : result.notMutual»
                    - «entry»
                «ENDFOR»

            «ENDIF»
            «IF !result.secured.empty»
                ## Judged protected

                «FOR entry : result.secured»
                    - «entry»
                «ENDFOR»

            «ENDIF»
            «IF !result.undecided.empty»
                ## Could not be judged

                The facts in the models do not settle these. Reported rather than counted as protected, so a system that does not smell and a system whose facts were not reconstructed do not look alike.

                «FOR entry : result.undecided»
                    - «entry»
                «ENDFOR»

            «ENDIF»
            «IF !result.unjudged.empty»
                ## Not judged at all

                These services carry no fact about any channel of theirs, so nothing above is about them. That is a gap in what was reconstructed, not a statement that they communicate securely or that they communicate at all — and a channel nobody can see is a channel no verification can measure.

                «FOR entry : result.unjudged»
                    - «entry»
                «ENDFOR»

            «ENDIF»
            «IF judgedCredentials»
                ## «HardcodedSecretsDetector.SMELL»

                «HardcodedSecretsDetector.REFERENCE». A credential kept in plain form in the configuration or the repository rather than in a secret store. Suggested refactoring: **«HardcodedSecretsDetector.REFACTORING»**.

                Every entry below names a property and never its value. The reconstruction carries no value: a report that quoted the password would publish it into one more place than the repository already does.

                «IF credentials.findings.empty»
                    No finding.«IF !credentials.undecided.empty» «credentials.undecided.size» credential(s) below could not be judged.«ENDIF»«IF !credentials.unexamined.empty» «credentials.unexamined.size» node(s) carry no credential fact at all, so nothing was judged for them.«ENDIF»

                «ELSE»
                    «credentials.findings.size» credential(s) shipped by «credentials.nodesAffected» node(s) are stated in the repository. A credential is counted once per node that ships it: two containers built from one service carry it twice.

                    | Node | Property | Kind | Profile |
                    |---|---|---|---|
                    «FOR finding : credentials.findings»
                        | «finding.node» | `«finding.property»` | «finding.kind» | «finding.profile ?: "-"» |
                    «ENDFOR»

                    ### What has to change

                    «credentials.findings.size» finding(s) come from «credentials.byRootCause.size» cause(s). A cause is one store: moving every database password of a system into a secret store is one piece of work however many services declare one.

                    «FOR cause : credentials.byRootCause.entrySet»
                        - **«cause.value.head.rootCauseLabel ?: cause.key»** (`«cause.key»`) - «cause.value.size» finding(s) on «cause.value.map[node].toSet.size» node(s)
                    «ENDFOR»

                    ### Evidence, as the models state it

                    «FOR finding : credentials.findings»
                        «FOR item : finding.evidence»
                            - **«finding.node»** — `«item»`
                        «ENDFOR»
                    «ENDFOR»

                «ENDIF»
                «IF !credentials.referenced.empty»
                    ### Referenced from the environment

                    Judged clean for this smell: the repository states a name, not a credential. What the deployment then puts behind that name is the smell one level out, and following it needs the deployment's environment, which the reconstruction does not read.

                    «FOR entry : credentials.referenced»
                        - «entry»
                    «ENDFOR»

                «ENDIF»
                «IF !credentials.undecided.empty»
                    ### Could not be judged

                    «FOR entry : credentials.undecided»
                        - «entry»
                    «ENDFOR»

                «ENDIF»
                «IF !credentials.unexamined.empty»
                    ### No credential fact at all

                    These nodes of the deployment carry no `ConfiguredCredential`. That is not a statement that they ship no credential: a node whose configuration was never read looks exactly the same in the models, and an infrastructure node's configuration is never read.

                    «FOR entry : credentials.unexamined»
                        - «entry»
                    «ENDFOR»

                «ENDIF»
            «ENDIF»
            «IF judgedAccess»
                ## «InsufficientAccessControlDetector.SMELL»

                «InsufficientAccessControlDetector.REFERENCE». A microservice that does not restrict who may invoke which of its operations, so any caller that reaches it may do anything it offers. Suggested refactoring: **«InsufficientAccessControlDetector.REFACTORING»** - access control enacted and verifiable per request.

                Judged per operation from the service's filter chain and the operation's own annotation, the first matching rule deciding as Spring decides. An operation a named constant opens is listed as a declared exception, not as a finding: that is a decision someone wrote down, and the sum of the exceptions is the attack surface the system admits to.

                «IF access.findings.empty»
                    No finding.«IF !access.undecided.empty» «access.undecided.size» operation(s) below could not be judged.«ENDIF»«IF !access.unexamined.empty» «access.unexamined.size» service(s) carry no access-control fact at all, so nothing was judged for them.«ENDIF»

                «ELSE»
                    «access.findings.size» operation(s) of «access.servicesAffected» service(s) may be invoked by anyone who reaches the service.

                    | Service | Operation | Method | Path | Why |
                    |---|---|---|---|---|
                    «FOR finding : access.findings»
                        | «finding.service» | «finding.anInterface».«finding.operation» | «finding.verb ?: "any"» | `«finding.path ?: "-"»` | «finding.reason» |
                    «ENDFOR»

                    ### What has to change

                    «access.findings.size» finding(s) come from «access.byRootCause.size» cause(s). A cause is one service's filter chain: closing the operations that fell through it and stating the deliberate exceptions as such is one piece of work however many operations are open.

                    «FOR cause : access.byRootCause.entrySet»
                        - **«cause.value.head.rootCauseLabel ?: cause.key»** (`«cause.key»`) - «cause.value.size» operation(s)
                    «ENDFOR»

                    ### Evidence, as the models state it

                    «FOR finding : access.findings»
                        - **«finding.service».«finding.anInterface».«finding.operation»**
                        «FOR item : finding.evidence»
                            «"  "»- `«item»`
                        «ENDFOR»
                    «ENDFOR»

                «ENDIF»
                «IF !access.declaredOpen.empty»
                    ### Open on purpose

                    Not findings: each of these is opened by a rule whose pattern comes from a named constant of the service's configuration - a decision somebody wrote down. Listed because the list is the attack surface the system admits to, and whether it is the right list is a review question the detection cannot answer.

                    «FOR entry : access.declaredOpen»
                        - «entry»
                    «ENDFOR»

                «ENDIF»
                «IF !access.guarded.empty»
                    ### Judged guarded

                    «FOR entry : access.guarded»
                        - «entry»
                    «ENDFOR»

                «ENDIF»
                «IF !access.undecided.empty»
                    ### Could not be judged

                    The facts in the models do not settle these. Reported rather than counted as guarded, so a system that does not smell and a system whose chain the reconstruction could not read do not look alike.

                    «FOR entry : access.undecided»
                        - «entry»
                    «ENDFOR»

                «ENDIF»
                «IF !access.unexamined.empty»
                    ### No access-control fact at all

                    These services carry no `SecurityFilterChain`. That is not a statement that they authorize nothing: a service that authorizes through something the reconstruction does not read - a Node router, a gateway in front of it - looks exactly the same in the models.

                    «FOR entry : access.unexamined»
                        - «entry»
                    «ENDFOR»

                «ENDIF»
            «ENDIF»
            «IF !unmodelled.empty»
                ## Potential unmodelled clients

                These nodes are brought up by the same deployment as the judged services, and no service model declares what they deploy. Nothing above is about them, and nothing here says they communicate at all, let alone insecurely: it says the detection cannot see whether they do. Counting services with no fact does not catch them, because they have no service model to miss a fact in.

                Measured, and it is why this section exists: both of Lakeside Mutual's are real clients of a connector the detection judged, and a refactoring given the sources secured them where one given only the models did not.

                «FOR entry : unmodelled»
                    - «entry»
                «ENDFOR»

            «ENDIF»
            «IF !result.problems.empty»
                ## Problems

                «FOR problem : result.problems»
                    - «problem»
                «ENDFOR»
            «ENDIF»
        '''.toString
    }

    /**
     * Whether the credential detection ran at all.
     *
     * Its section is left out where it did not, so the report of a run that
     * judged only the channels reads as it did before the second detector
     * existed. A run that judged credentials and found none still gets the
     * section, because "none found" is itself the result.
     */
    private def boolean judgedCredentials() {
        return !credentials.findings.empty || !credentials.referenced.empty
            || !credentials.undecided.empty || !credentials.unexamined.empty
    }

    /**
     * Whether the access-control detection ran at all, by the same rule.
     */
    private def boolean judgedAccess() {
        return !access.findings.empty || !access.guarded.empty || !access.declaredOpen.empty
            || !access.undecided.empty || !access.unexamined.empty
    }
}
