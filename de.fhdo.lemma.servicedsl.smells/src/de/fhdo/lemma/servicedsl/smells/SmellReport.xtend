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
     * Write the report of a run that judged all four smells.
     *
     * @param result what the channel detection found
     * @param credentials what the credential detection found
     * @param access what the access-control detection found
     * @param exposure what the exposure detection found
     * @param graph the services it was found in
     * @param unmodelled deployment nodes that deploy no reconstructed
     *     microservice, from [[DeploymentCoverage]]
     * @return the Markdown of the report
     */
    def String write(DetectionResult result, CredentialResult credentials,
        AccessResult access, ExposureResult exposure, ServiceGraph graph,
        List<String> unmodelled) {
        this.credentials = credentials
        this.access = access
        this.exposure = exposure
        return write(result, graph, unmodelled)
    }

    /**
     * Write the report of a run that judged all five smells.
     *
     * @param result what the channel detection found
     * @param credentials what the credential detection found
     * @param access what the access-control detection found
     * @param exposure what the exposure detection found
     * @param authentication what the request-authentication detection found
     * @param graph the services it was found in
     * @param unmodelled deployment nodes that deploy no reconstructed
     *     microservice, from [[DeploymentCoverage]]
     * @return the Markdown of the report
     */
    def String write(DetectionResult result, CredentialResult credentials,
        AccessResult access, ExposureResult exposure, AuthenticationResult authentication,
        ServiceGraph graph, List<String> unmodelled) {
        this.credentials = credentials
        this.access = access
        this.exposure = exposure
        this.authentication = authentication
        return write(result, graph, unmodelled)
    }

    /**
     * Write the report of a run that judged all six smells.
     */
    def String write(DetectionResult result, CredentialResult credentials,
        AccessResult access, ExposureResult exposure, AuthenticationResult authentication,
        AuthorizationResult authorization, ServiceGraph graph, List<String> unmodelled) {
        this.credentials = credentials
        this.access = access
        this.exposure = exposure
        this.authentication = authentication
        this.authorization = authorization
        return write(result, graph, unmodelled)
    }

    /**
     * What the authorization detection found, empty for a run that did not
     * judge it. Its section is left out when it holds nothing, as the
     * others are.
     */
    var AuthorizationResult authorization = new AuthorizationResult

    /**
     * What the request-authentication detection found, empty for a run that
     * did not judge it. Its section is left out when it holds nothing, as
     * the others are.
     */
    var AuthenticationResult authentication = new AuthenticationResult

    /**
     * What the exposure detection found, empty for a run that did not judge
     * it. Its section is left out when it holds nothing, as the others are.
     */
    var ExposureResult exposure = new ExposureResult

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
            «IF judgedCredentials || judgedAccess || judgedExposure || judgedAuthentication || judgedAuthorization»

            «smellsJudged» smells are judged. *Findings* below counts §3.7, one per channel, from the service models«IF judgedCredentials»; the credential rows count §3.6, one per property and node, from the operation model«ENDIF»«IF judgedAccess»; the operation rows count §3.1, one per operation, from the service models«ENDIF»«IF judgedExposure»; the node rows count §3.2, one per node, from the operation model«ENDIF»«IF judgedAuthentication»; the service rows count §3.8, one per service, from the service models«ENDIF»«IF judgedAuthorization»; the authorization rows count §3.10 over the whole system, from the edge nodes of the operation model and the service models«ENDIF».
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
            «IF judgedExposure»
                | Nodes reachable from outside | «exposure.findings.size» |
                | Nodes reachable from outside by role | «exposure.byRole.size» |
                | Nodes reachable from the host alone | «exposure.loopback.size» |
                | Nodes publishing nothing | «exposure.internal.size» |
                | Nodes whose exposure could not be judged | «exposure.undecided.size» |
                | Nodes with no exposure fact | «exposure.unexamined.size» |
                | Deployment nodes judged for exposure | «exposure.nodesJudged» |
            «ENDIF»
            «IF judgedAuthentication»
                | Services accepting unauthenticated requests | «authentication.findings.size» |
                | Services with mutual TLS but no request check | «authentication.transportOnly.size» |
                | Services with a request check over an unauthenticated transport | «authentication.requestOnly.size» |
                | Services called by no other service and checking nothing | «authentication.userFacing.size» |
                | Services judged authenticated | «authentication.authenticated.size» |
                | Services whose authentication could not be judged | «authentication.undecided.size» |
                | Services with no authentication fact | «authentication.unexamined.size» |
                | Callers not sending what the callee demands | «authentication.mismatches.size» |
            «ENDIF»
            «IF judgedAuthorization»
                | Authorization of the system | «authorization.outcomeWord» |
                | Services trusting the edge alone | «authorization.findings.map[trusting.size].fold(0, [a, b | a + b])» |
                | Services checking requests themselves | «authorization.checking.size» |
                | Edge nodes enforcing authorization | «authorization.enforcingEdges.size» of «authorization.edges.size» |
                | Services with no authorization fact | «authorization.unexamined.size» |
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
            «IF judgedExposure»
                ## «PubliclyAccessibleDetector.SMELL»

                «PubliclyAccessibleDetector.REFERENCE». A microservice that should be reachable only from inside the application can be invoked from outside it. Suggested refactoring: **«PubliclyAccessibleDetector.REFACTORING»** - exactly one component reachable from outside, everything else only through it.

                Judged per node of the deployment from what its Compose service publishes and what the node is for: a port bound on every interface of the host is the smell unless the node is the entry point by role - a gateway, a reverse proxy, a frontend. The verdict is about the Compose deployment only; a Kubernetes deployment of the same system is not read.

                «IF exposure.findings.empty»
                    No finding.«IF !exposure.undecided.empty» «exposure.undecided.size» node(s) below could not be judged.«ENDIF»«IF !exposure.unexamined.empty» «exposure.unexamined.size» node(s) carry no exposure fact at all, so nothing was judged for them.«ENDIF»

                «ELSE»
                    «exposure.findings.size» node(s) are reachable from outside the deployment and are not its entry point.«IF !exposure.hasGateway» The deployment has no gateway or reverse proxy among its published nodes, so the refactoring adds one.«ELSE» The deployment already has an entry point; the refactoring routes through it.«ENDIF»

                    | Node | Role | Published | Deploys | Why |
                    |---|---|---|---|---|
                    «FOR finding : exposure.findings»
                        | «finding.node» | «finding.role» | «finding.ports.join(", ")» | «IF finding.deploys.empty»-«ELSE»«finding.deploys.join(", ")»«ENDIF» | «finding.reason» |
                    «ENDFOR»

                    ### What has to change

                    «exposure.findings.size» finding(s) come from «exposure.byRootCause.size» cause(s). A cause is one node's published ports, because that is where the Compose file states them; the refactoring is nevertheless one change for the deployment, and a proposal carries every cause.

                    «FOR cause : exposure.byRootCause.entrySet»
                        - **«cause.value.head.rootCauseLabel ?: cause.key»** (`«cause.key»`) - «cause.value.head.ports.size» mapping(s)
                    «ENDFOR»

                    ### Evidence, as the models state it

                    «FOR finding : exposure.findings»
                        - **«finding.node»**
                        «FOR item : finding.evidence»
                            «"  "»- `«item»`
                        «ENDFOR»
                    «ENDFOR»

                «ENDIF»
                «IF !exposure.byRole.empty»
                    ### Reachable from outside by design

                    Not findings: each of these is published because of what it is - the gateway, a reverse proxy, a frontend a browser loads. Listed because the paper's refactoring says this list should hold exactly one component, and whether it does is a review question.

                    «FOR entry : exposure.byRole»
                        - «entry»
                    «ENDFOR»

                «ENDIF»
                «IF !exposure.loopback.empty»
                    ### Reachable from the host alone

                    Not findings: published on the loopback interface, so the host reaches them and the network does not. A development convenience, listed.

                    «FOR entry : exposure.loopback»
                        - «entry»
                    «ENDFOR»

                «ENDIF»
                «IF !exposure.internal.empty»
                    ### Publishing nothing

                    «FOR entry : exposure.internal»
                        - «entry»
                    «ENDFOR»

                «ENDIF»
                «IF !exposure.undecided.empty»
                    ### Could not be judged

                    The facts in the models do not settle these. Reported rather than counted as internal, so a node in the host's network and a node that publishes nothing do not look alike.

                    «FOR entry : exposure.undecided»
                        - «entry»
                    «ENDFOR»

                «ENDIF»
                «IF !exposure.unexamined.empty»
                    ### No exposure fact at all

                    These nodes of the deployment carry no `NodeExposure`. That is not a statement that they publish nothing: a node written by a reconstruction that did not read the Compose file's ports looks exactly the same in the models.

                    «FOR entry : exposure.unexamined»
                        - «entry»
                    «ENDFOR»

                «ENDIF»
            «ENDIF»
            «IF judgedAuthentication»
                ## «UnauthenticatedTrafficDetector.SMELL»

                «UnauthenticatedTrafficDetector.REFERENCE». A microservice accepts a request without establishing who sent it, from outside the application or from another of its microservices. Suggested refactorings: **«UnauthenticatedTrafficDetector.REFACTORING»** - and the paper says both apply, so a service is clean only with both halves: a transport that authenticates the peer, and a check on the request itself.

                Judged per service from what its connectors demand of a client (`clientAuth`, the fact §3.7 reads), what its security chain checks on the request (`RequestAuthentication`), and whether another reconstructed microservice calls it (`ServiceCall`). The paper assigns mutual TLS to the traffic between microservices and OpenID Connect to the user context, so a service no other service calls is judged on the request half alone: its clients hold no client certificate, and their TLS is a fact the models do not carry. A service whose chain registers no check carries `mechanism = none`, which is a fact; a service with no `RequestAuthentication` at all was not looked at and is listed apart. The paths §3.1 lists as open on purpose stay open under a check and are not repeated here.

                «IF authentication.findings.empty»
                    No finding.«IF !authentication.undecided.empty» «authentication.undecided.size» service(s) below could not be judged.«ENDIF»«IF !authentication.unexamined.empty» «authentication.unexamined.size» service(s) carry no authentication fact at all, so nothing was judged for them.«ENDIF»

                «ELSE»
                    «authentication.findings.size» service(s) accept requests without establishing who sent them.

                    | Service | Called by a service | Transport | Request | Missing | Why |
                    |---|---|---|---|---|---|
                    «FOR finding : authentication.findings»
                        | «finding.service» | «IF finding.calledByServices»yes«ELSE»no«ENDIF» | clientAuth «finding.clientAuth ?: "unknown"» | «finding.mechanisms.join(", ")» | «finding.missingHalf» | «finding.reason» |
                    «ENDFOR»

                    ### What has to change

                    «authentication.findings.size» finding(s) come from «authentication.byRootCause.size» cause(s). A cause is one service's request authentication; the transport half of a cause is §3.7's cause for the same service, named beside it, because a patch that secures the channel and a patch that checks the request are two pieces of work on one door.

                    «FOR cause : authentication.byRootCause.entrySet»
                        - **«cause.value.head.rootCauseLabel ?: cause.key»** (`«cause.key»`) - missing «cause.value.head.missingHalf»«IF cause.value.head.missingHalf != "request"»; transport half `«cause.value.head.transportCauseId»`«ENDIF»«IF !cause.value.head.calledByServices»; called by no reconstructed service«ENDIF»
                    «ENDFOR»

                    ### Evidence, as the models state it

                    «FOR finding : authentication.findings»
                        - **«finding.service»**
                        «FOR item : finding.evidence»
                            «"  "»- `«item»`
                        «ENDFOR»
                    «ENDFOR»

                «ENDIF»
                «IF !authentication.mismatches.empty»
                    ### Callers not sending what the callee demands

                    Not findings of this smell: a callee that demands a credential one of its reconstructed callers does not send is a broken system or a reading gap, and either belongs in front of a reviewer rather than in the count above.

                    «FOR entry : authentication.mismatches»
                        - «entry»
                    «ENDFOR»

                «ENDIF»
                «IF !authentication.authenticated.empty»
                    ### Judged authenticated

                    «FOR entry : authentication.authenticated»
                        - «entry»
                    «ENDFOR»

                «ENDIF»
                «IF !authentication.undecided.empty»
                    ### Could not be judged

                    The facts in the models do not settle these. Reported rather than counted as authenticated, so a system that does not smell and a system whose chain or connectors the reconstruction could not read do not look alike.

                    «FOR entry : authentication.undecided»
                        - «entry»
                    «ENDFOR»

                «ENDIF»
                «IF !authentication.unexamined.empty»
                    ### No authentication fact at all

                    These services carry no `RequestAuthentication`. That is not a statement that they check nothing: a service that authenticates through something the reconstruction does not read - a Node middleware, a gateway in front of it - looks exactly the same in the models.

                    «FOR entry : authentication.unexamined»
                        - «entry»
                    «ENDFOR»

                «ENDIF»
            «ENDIF»
            «IF judgedAuthorization»
                ## «CentralizedAuthorizationDetector.SMELL»

                «CentralizedAuthorizationDetector.REFERENCE». The application handles authorization only centrally, typically at the edge, while the microservices behind it enact no authorization control of their own: they trust the gateway on its identity alone - the confused deputy - and the edge is the one point whose compromise compromises all of them. Suggested refactoring: **«CentralizedAuthorizationDetector.REFACTORING»** - token-based authorization enforced by each microservice, with a dedicated authorization server as the issuer. Central issuing is part of the cure; central-only enforcement is the smell.

                Judged once, over both models: what each gateway or reverse proxy enforces (`EdgeAuthorization`, read from the edge's own configuration) against whether each service checks requests itself (`RequestAuthentication`, the fact §3.8 reads; a service that introspects a token at an authority still checks). Where no edge enforces, nothing is central, and a service that checks nothing is §3.8's and §3.1's finding rather than this one. An edge whose configuration the repository does not hold withholds the verdict.

                «IF authorization.findings.empty»
                    No finding: the system's authorization is **«authorization.outcomeWord»**«IF authorization.verdict !== null» - «authorization.verdict.reason»«ENDIF».«IF !authorization.unexamined.empty» «authorization.unexamined.size» service(s) carry no authentication fact at all, so nothing was judged for them.«ENDIF»

                «ELSE»
                    «FOR finding : authorization.findings»
                        The system's authorization is **«authorization.outcomeWord»**: «finding.reason».

                        | Edge enforcing | Services trusting it alone | Services checking themselves |
                        |---|---|---|
                        | «finding.enforcingEdges.join(", ")» | «finding.trusting.join(", ")» | «IF finding.checking.empty»none«ELSE»«finding.checking.join(", ")»«ENDIF» |

                        ### What has to change

                        1 finding, 1 cause. The cause is the system: each service that trusts the edge alone verifies the token itself, with the same issuer the edge trusts, and the edge keeps its check as a first line rather than the only one.

                        - **«finding.rootCauseLabel ?: finding.rootCauseId»** (`«finding.rootCauseId»`) - «finding.trusting.size» service(s) trusting the edge alone

                        ### Evidence, as the models state it

                        «FOR item : finding.evidence»
                            - `«item»`
                        «ENDFOR»

                    «ENDFOR»
                «ENDIF»
                «IF !authorization.edges.empty»
                    ### The edge

                    «FOR entry : authorization.edges»
                        - «entry»
                    «ENDFOR»

                «ENDIF»
                «IF !authorization.checking.empty»
                    ### Checking requests themselves

                    «FOR entry : authorization.checking»
                        - «entry»
                    «ENDFOR»

                «ENDIF»
                «IF !authorization.trusting.empty && authorization.findings.empty»
                    ### Checking nothing themselves

                    Not counted here: no edge enforces authorization in front of these services, so nothing is central. What they do not check, §3.8 reports as unauthenticated traffic and §3.1 as operations anyone may invoke.

                    «FOR entry : authorization.trusting»
                        - «entry»
                    «ENDFOR»

                «ENDIF»
                «IF !authorization.undecided.empty»
                    ### Could not be judged

                    «FOR entry : authorization.undecided»
                        - «entry»
                    «ENDFOR»

                «ENDIF»
                «IF !authorization.unexamined.empty»
                    ### No authorization fact at all

                    «FOR entry : authorization.unexamined»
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

    /**
     * Whether the exposure detection ran at all, by the same rule.
     */
    private def boolean judgedExposure() {
        return exposure.nodesJudged > 0 || !exposure.unexamined.empty
    }

    /**
     * Whether the request-authentication detection ran at all, by the same
     * rule.
     */
    private def boolean judgedAuthentication() {
        return authentication.servicesJudged > 0 || !authentication.unexamined.empty
    }

    /**
     * Whether the authorization detection ran at all, by the same rule.
     */
    private def boolean judgedAuthorization() {
        return authorization.judged
    }

    /**
     * How many smells the run judged, as a word: the channel rule always,
     * the others where they ran.
     */
    private def String smellsJudged() {
        val count = 1 + (if (judgedCredentials) 1 else 0) + (if (judgedAccess) 1 else 0)
            + (if (judgedExposure) 1 else 0) + (if (judgedAuthentication) 1 else 0)
            + (if (judgedAuthorization) 1 else 0)
        return #["One", "Two", "Three", "Four", "Five", "Six"].get(count - 1)
    }
}
