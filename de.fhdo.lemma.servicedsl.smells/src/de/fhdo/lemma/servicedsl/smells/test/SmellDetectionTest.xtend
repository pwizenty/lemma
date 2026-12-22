package de.fhdo.lemma.servicedsl.smells.test

import de.fhdo.lemma.operationdsl.diagram.ArtifactInfo
import de.fhdo.lemma.operationdsl.diagram.NodeInfo
import de.fhdo.lemma.operationdsl.diagram.NodeKind
import de.fhdo.lemma.operationdsl.diagram.OperationGraph
import de.fhdo.lemma.operationdsl.diagram.OperationModelReader
import de.fhdo.lemma.servicedsl.diagram.AspectReference
import de.fhdo.lemma.servicedsl.diagram.ServiceModelReader
import de.fhdo.lemma.servicedsl.smells.AccessResult
import de.fhdo.lemma.servicedsl.smells.AuthenticationResult
import de.fhdo.lemma.servicedsl.smells.AuthorizationResult
import de.fhdo.lemma.servicedsl.smells.CentralizedAuthorizationDetector
import de.fhdo.lemma.servicedsl.smells.UnauthenticatedTrafficDetector
import de.fhdo.lemma.servicedsl.smells.CredentialResult
import de.fhdo.lemma.servicedsl.smells.DeploymentCoverage
import de.fhdo.lemma.servicedsl.smells.DetectionResult
import de.fhdo.lemma.servicedsl.smells.ExposureResult
import de.fhdo.lemma.servicedsl.smells.Finding
import de.fhdo.lemma.servicedsl.smells.HardcodedSecretsDetector
import de.fhdo.lemma.servicedsl.smells.InsufficientAccessControlDetector
import de.fhdo.lemma.servicedsl.smells.NonSecuredCommunicationDetector
import de.fhdo.lemma.servicedsl.smells.PubliclyAccessibleDetector
import de.fhdo.lemma.servicedsl.smells.SmellReport
import de.fhdo.lemma.servicedsl.smells.validation.AccessRule
import de.fhdo.lemma.servicedsl.smells.validation.AccessVerdict
import de.fhdo.lemma.servicedsl.smells.validation.AuthenticationJudgement
import de.fhdo.lemma.servicedsl.smells.validation.AuthenticationVerdict
import de.fhdo.lemma.servicedsl.smells.validation.AuthorizationVerdict
import de.fhdo.lemma.servicedsl.smells.validation.ChannelVerdict
import de.fhdo.lemma.servicedsl.smells.validation.CredentialVerdict
import de.fhdo.lemma.servicedsl.smells.validation.ExposureVerdict
import de.fhdo.lemma.servicedsl.smells.validation.Outcome
import de.fhdo.lemma.servicedsl.smells.validation.PathPattern
import de.fhdo.lemma.servicedsl.smells.validation.RootCause
import de.fhdo.lemma.servicedsl.smells.refactoring.PatchGuard
import de.fhdo.lemma.servicedsl.smells.refactoring.ProposalApplication
import de.fhdo.lemma.servicedsl.smells.refactoring.RecordedProposal
import de.fhdo.lemma.servicedsl.smells.refactoring.PromptBuilder
import de.fhdo.lemma.servicedsl.smells.refactoring.ProposalRecord
import de.fhdo.lemma.servicedsl.smells.refactoring.RecordedProposer
import de.fhdo.lemma.servicedsl.smells.refactoring.RefactoringRequest
import de.fhdo.lemma.servicedsl.smells.refactoring.RefactoringRequests
import de.fhdo.lemma.servicedsl.smells.refactoring.SecretMechanism
import java.nio.file.Files
import java.nio.file.Path
import java.nio.file.Paths

/**
 * Checks the detection of the three smells this bundle judges:
 * Non-Secured Service-to-Service Communications (§3.7), Hardcoded secrets
 * (§3.6) and Insufficient access control (§3.1).
 *
 * Run it from the IDE with "Run As -> Java Application", with this bundle as
 * the working directory. No database and no running Eclipse are needed.
 *
 * Each check states what it would catch. The fixtures carry the cases no
 * sample system has: TLS anywhere, a TLS broker, a mixed callee.
 *
 * @author <a href="mailto:philip.wizenty@fh-dortmund.de">Philip Wizenty</a>
 */
class SmellDetectionTest {
    static val FIXTURES = "test/fixtures"

    static var failures = 0
    static var checks = 0

    def static void main(String[] args) {
        aPlaintextCallIsTheSmell
        tlsOnBothEndsIsNotTheSmell
        aCalleeWithAPlaintextConnectorIsStillTheSmell
        aThirdPartyIsNotThisSmell
        whatCannotBeDecidedIsNotCalledSecure
        aPlaintextQueueIsTheSmell
        aChannelIsJudgedOnceNotTwice
        aPlaintextListenerIsTheSmell
        aListenerIsMutualOnlyWithAClientCertificate
        aPlaintextLegToTheBrokerIsItsOwnFinding
        aServiceWithNoFactIsReportedAsNotJudged
        aDeploymentNodeWithNoModelledServiceIsReported
        theNodeChannelsBecomeRequests
        aFindingCarriesItsEvidenceAndRefactoring
        anAspectsValuesAreRead
        tlsIsNotTheSameAsMutualTls
        credentialVerdictsAreSharedWithTheEditor
        credentialFindingsBecomeOneRequestPerStore
        theCredentialPromptCarriesTheChosenMechanism
        findingsGroupByTheirCause
        findingsBecomeOneRequestPerCause
        thePromptSaysWhatWasLearned
        aPatchIsCheckedNotTrusted
        aProposalIsRecorded
        aSecuredSystemYieldsNothingToResolve
        aProposalBelongsToOneCommit
        aDeclaredLossIsAPartialRepair
        applyingRefusesRatherThanGuesses
        anApplyIsPlannedBeforeItRuns
        applyingStagesOnlyThePatchsFiles
        aLiteralCredentialIsTheSmell
        aReferencedCredentialIsNotTheSmell
        aReferencedCredentialWithADefaultIsTheSmell
        anEmptyCredentialIsNotDecidable
        aCredentialUnderAProfileIsReportedWithIt
        aServiceWithNoCredentialFactIsCountedApart
        credentialFindingsGroupByTheirStore
        theReportNamesTheCredentialAndNotItsValue
        bothSmellsAreJudgedFromOneGraph
        aPathPatternCoversWhatSpringCovers
        aChainWithoutAuthorizationIsTheSmell
        anInlinePermitAllIsTheSmell
        aDeclaredExceptionIsListedNotReported
        aGuardedOperationIsNotTheSmell
        anAnnotationGuardsOnlyWhereMethodSecurityIsEnabled
        whatTheChainReaderCouldNotReadIsNotDecided
        anUnmatchedOperationIsNotDecided
        aServiceWithNoChainFactIsCountedApart
        accessFindingsGroupByTheirService
        accessVerdictsAreSharedWithTheEditor
        theReportHasAnAccessSection
        accessFindingsBecomeOneRequestPerService
        theAccessPromptNamesWhatStaysOpen
        anAccessProposalIsRecordedAsItsOwnSmell
        aPublishedPortIsTheSmell
        theEntryPointIsNotTheSmell
        aLoopbackPortIsListedNotReported
        anInternalNodeIsClean
        theHostNetworkIsNotDecided
        aNodeWithNoExposureFactIsCountedApart
        exposureFindingsGroupByTheirNode
        exposureVerdictsAreSharedWithTheEditor
        theReportHasAnExposureSection
        exposureFindingsBecomeOneRequestForTheDeployment
        theExposurePromptNamesWhatStaysOnTheHost
        anExposureProposalIsRecordedAsItsOwnSmell
        aServiceWithNeitherHalfIsTheSmell
        mutualTlsAloneIsStillTheSmell
        aRequestCheckOverPlaintextIsStillTheSmell
        bothHalvesAreClean
        whatTheFactsDoNotSettleIsUndecided
        aServiceWithNoAuthenticationFactIsCountedApart
        aCallerSendingNothingTheCalleeDemandsIsAMismatch
        authenticationVerdictsAreSharedWithTheEditor
        theReportHasAnAuthenticationSection
        authenticationFindingsBecomeOneRequestPerService
        theAuthenticationPromptNamesTheMissingHalf
        anAuthenticationProposalIsRecordedAsItsOwnSmell
        anEdgeEnforcingAloneIsTheSmell
        anEdgeAndEveryServiceEnforcingIsClean
        noEdgeEnforcingIsNotThisSmell
        whatTheAuthorizationFactsDoNotSettleIsUndecided
        authorizationVerdictsAreSharedWithTheEditor
        theReportHasAnAuthorizationSection
        theAuthorizationFindingBecomesOneRequestForTheSystem
        theAuthorizationPromptNamesTheEdgeAndTheServices
        anAuthorizationProposalIsRecordedAsItsOwnSmell
        bothNodeSmellsAreJudgedFromOneGraph

        println('''
        ---
        «checks» check(s), «failures» failed''')
        if (failures > 0) {
            System.exit(1)
        }
    }

    /**
     * A gRPC endpoint bound without TLS.
     *
     * Catches a detector that judges only what a caller states. This endpoint
     * has no reconstructed caller at all - Lakeside Mutual's is addressed by a
     * command line tool that nothing deploys - and the smell holds "even if
     * within the same network", so a plaintext listener is a finding. Until
     * this case existed, the one in Lakeside Mutual was invisible, and the
     * proposal that secured it and the one that did not looked alike.
     */
    private def static void aPlaintextListenerIsTheSmell() {
        val result = judge("/node-channels.services")
        val finding = result.findings.findFirst[callee == "PlaintextListener"]

        check("a gRPC endpoint bound without TLS is a finding", finding !== null, true)
        check("the channel names the address", finding?.channel?.contains("0.0.0.0:50051"),
            true)
        check("and the reason says no caller of it was identified",
            finding?.reason?.contains("no reconstructed microservice calls it"), true)
        check("its cause is the connectors of the service that serves it",
            finding?.rootCauseId, "endpoint:PlaintextListener")
    }

    /**
     * The same endpoint with TLS, with and without a client certificate.
     *
     * Catches a listener rule that stops at encryption. §3.7 is resolved by
     * TLS, so the encrypted endpoint is no finding - and the refactoring the
     * paper prescribes is *mutual* TLS, so it is not secured either.
     */
    private def static void aListenerIsMutualOnlyWithAClientCertificate() {
        val result = judge("/node-channels.services")

        check("a TLS endpoint that requires a client certificate is secured",
            result.secured.exists[contains("MutualListener")], true)
        check("a TLS endpoint without one is not a finding",
            result.findings.exists[callee == "EncryptedListener"], false)
        check("it is reported as encrypted but not mutually authenticated",
            result.notMutual.exists[contains("EncryptedListener")], true)
        check("an endpoint whose binding the sources do not state is undecided",
            result.undecided.exists[contains("UnknownListener")], true)
        check("and it is not called secure",
            result.secured.exists[contains("UnknownListener")], false)
    }

    /**
     * The leg between a service and its broker, over a scheme of its own.
     *
     * Catches a rule that treats the consumer's leg as the producer's channel
     * seen twice. A broker offers one connector per transport: Lakeside
     * Mutual's producers reach it over TCP and its Node consumer over STOMP, so
     * securing the producers leaves this leg plaintext and the queue readable
     * there. Two legs, two causes, two patches.
     */
    private def static void aPlaintextLegToTheBrokerIsItsOwnFinding() {
        val result = judge("/node-channels.services")
        val finding = result.findings.findFirst[caller == "PlaintextConsumer"]

        check("a plaintext leg to the broker is a finding", finding !== null, true)
        check("the peer is the broker, not the service at the other end",
            finding?.callee, "the activemq broker")
        check("the channel names the queue and the scheme",
            finding?.channel, "queue orders over stomp")
        check("its cause is keyed by the broker and the scheme",
            finding?.rootCauseId, "broker:activemq:stomp")
        check("a protected leg is secured instead",
            result.secured.exists[contains("SecuredConsumer")], true)
    }

    /**
     * A service that carries no fact about any channel of its own.
     *
     * Catches a report that cannot tell "nothing to report" from "nothing was
     * read". This is the state Lakeside Mutual's Risk Management server was in
     * while its two channels went unjudged, and nothing in the report said so.
     */
    private def static void aServiceWithNoFactIsReportedAsNotJudged() {
        val result = judge("/node-channels.services")

        check("a service with no communication fact is named as not judged",
            result.unjudged.contains("Silent"), true)
        check("it is not a finding", result.findings.exists[callee == "Silent"], false)
        check("and not called secure", result.secured.exists[contains("Silent")], false)
        check("a service that does carry one is not named",
            result.unjudged.contains("PlaintextListener"), false)
    }

    /**
     * The case the paper defines, and the one Lakeside Mutual is in.
     *
     * Catches a detector that requires the callee to be unreachable or the
     * network to be public: the smell holds "even if they are within the same
     * network".
     */
    /**
     * A deployment node that deploys nothing the models declare.
     *
     * Catches a coverage report that only counts services with no fact: the two
     * clients Lakeside Mutual's refactoring found in the sources have no service
     * model to miss a fact in - the monitoring server is skipped as
     * infrastructure, the NGINX demonstration is not read at all - so counting
     * facts says nothing about them. Built by hand rather than from an operation
     * model, because the question is what the comparison does with a node, not
     * whether the reader parses one.
     */
    private def static void aDeploymentNodeWithNoModelledServiceIsReported() {
        val services = new ServiceModelReader().read(#[
            Paths.get(FIXTURES + "/node-channels.services") as Path
        ])

        val deployment = new OperationGraph
        val deployed = new NodeInfo("ListenerContainer", NodeKind.CONTAINER)
        deployed.technology = "Docker"
        deployed.artifacts.add(new ArtifactInfo("PlaintextListener",
            "Channels::com.example.PlaintextListener"))
        deployment.add(deployed)

        val monitoring = new NodeInfo("SpringBootAdmin", NodeKind.INFRASTRUCTURE)
        monitoring.technology = "SpringBootAdmin"
        monitoring.operationEnvironment = "eclipse-temurin:21-jre"
        deployment.add(monitoring)

        val proxy = new NodeInfo("Proxy", NodeKind.CONTAINER)
        proxy.technology = "Docker"
        proxy.operationEnvironment = "nginx"
        deployment.add(proxy)

        val unmodelled = DeploymentCoverage.potentialUnmodelledClients(deployment, services)

        check("a node deploying no reconstructed microservice is reported",
            unmodelled.exists[contains("SpringBootAdmin")], true)
        check("so is a container that deploys nothing at all",
            unmodelled.exists[contains("Proxy")], true)
        check("a node deploying a service the models declare is not",
            unmodelled.exists[contains("ListenerContainer")], false)
        check("and that is all of them", unmodelled.size, 2)
        check("the line says what kind of node it is",
            unmodelled.exists[contains("infrastructure node")], true)

        val report = new SmellReport().write(
            new NonSecuredCommunicationDetector().detect(services), services, unmodelled)
        check("the report names them as potential unmodelled clients, not findings",
            report.contains("## Potential unmodelled clients"), true)
        check("and counts them in its table",
            report.contains("| Deployment nodes deploying no reconstructed microservice | 2 |"),
            true)
    }

    private def static void aPlaintextCallIsTheSmell() {
        val result = judge("/judged.services")

        check("a plaintext call to a service of the system is a finding",
            result.findings.exists[caller == "PlaintextCaller" && callee == "Callee"], true)
        check("and the reason names the scheme",
            result.findings.findFirst[caller == "PlaintextCaller"]?.reason?.contains("http"),
            true)
    }

    /**
     * TLS on both ends.
     *
     * Catches a detector that reports every call: a channel the model shows to
     * be protected is not a finding, and a rule that cannot clear anything
     * says nothing.
     */
    private def static void tlsOnBothEndsIsNotTheSmell() {
        val result = judge("/judged.services")

        check("a TLS call to a TLS-only callee is not a finding",
            result.findings.exists[caller == "TlsCaller"], false)
        check("it is reported as secured instead",
            result.secured.exists[contains("TlsCaller")], true)
    }

    /**
     * The callee answers on TLS *and* on a plaintext management connector.
     *
     * Catches judging the caller's scheme alone. The smell is about the
     * channel, and a callee that accepts plaintext can be reached over
     * plaintext however this caller happens to call it.
     */
    private def static void aCalleeWithAPlaintextConnectorIsStillTheSmell() {
        val result = judge("/judged.services")
        val finding = result.findings.findFirst[caller == "TlsCallerToMixed"]

        check("a TLS call to a callee that also accepts plaintext is a finding",
            finding !== null, true)
        check("and the reason says why",
            finding?.reason?.contains("plaintext connector"), true)
    }

    /**
     * A call to something outside the application.
     *
     * Catches reporting a third party: the paper's smell is about two
     * microservices *of the application*, so an external call is neither a
     * finding nor something this rule can clear.
     */
    private def static void aThirdPartyIsNotThisSmell() {
        val result = judge("/judged.services")

        check("an external target is not a finding",
            result.findings.exists[caller == "ExternalCaller"], false)
        check("and not reported as secured either",
            result.secured.exists[contains("ExternalCaller")], false)
        check("nor as undecided",
            result.undecided.exists[contains("ExternalCaller")], false)
    }

    /**
     * Facts that do not settle the question.
     *
     * Catches an unresolved scheme or transport being read as safe. A system
     * that does not smell and a system whose facts were never reconstructed
     * must not look alike - which is the difference between a rule and a
     * guess.
     */
    private def static void whatCannotBeDecidedIsNotCalledSecure() {
        val calls = judge("/judged.services")
        val channels = judge("/channels.services")

        check("an unresolved scheme is undecided",
            calls.undecided.exists[contains("UnknownSchemeCaller")], true)
        check("and not secured", calls.secured.exists[contains("UnknownSchemeCaller")], false)
        check("and not a finding",
            calls.findings.exists[caller == "UnknownSchemeCaller"], false)
        check("an unresolved broker transport is undecided",
            channels.undecided.exists[contains("UnknownProducer")], true)
        check("a consumer with nothing at the other end is undecided",
            channels.undecided.exists[contains("reports")], true)
    }

    /**
     * A queue over a plaintext broker.
     *
     * Catches a detector that judges only synchronous calls, which would miss
     * six of the nine interactions of Lakeside Mutual.
     */
    private def static void aPlaintextQueueIsTheSmell() {
        val result = judge("/channels.services")
        val finding = result.findings.findFirst[caller == "Producer"]

        check("a plaintext queue is a finding", finding !== null, true)
        check("the channel names the queue", finding?.channel?.contains("orders"), true)
        check("a TLS broker is secured instead",
            result.secured.exists[contains("SecureProducer")], true)
    }

    /**
     * Both ends of a queue carry the fact, and it is one interaction.
     *
     * Catches judging the consumer's end as well, which reports the same
     * channel twice - once from each side - and doubles every asynchronous
     * finding.
     */
    private def static void aChannelIsJudgedOnceNotTwice() {
        val result = judge("/channels.services")

        check("the orders queue yields one finding",
            result.findings.filter[channel !== null && channel.contains("orders")].size, 1)
        check("from the producer's end", result.findings.findFirst[
            channel !== null && channel.contains("orders")]?.caller, "Producer")
    }

    /**
     * What a finding has to carry to be worth reading.
     *
     * Catches a finding that states a verdict without the facts behind it, and
     * one that does not say what to do about it.
     */
    private def static void aFindingCarriesItsEvidenceAndRefactoring() {
        val finding = judge("/judged.services").findings.findFirst[caller == "PlaintextCaller"]

        check("it names the smell", finding?.smell,
            NonSecuredCommunicationDetector.SMELL)
        check("and where the smell is defined", finding?.reference,
            NonSecuredCommunicationDetector.REFERENCE)
        check("it suggests the literature's refactoring", finding?.refactoring,
            NonSecuredCommunicationDetector.REFACTORING)
        check("it carries the call it was decided from",
            finding?.evidence?.exists[contains("ServiceCall")], true)
        check("and the callee's connector",
            finding?.evidence?.exists[contains("ServerEndpoint")], true)
    }

    /**
     * An aspect's property values, read from what the model wrote.
     *
     * Catches a parser that splits on every comma: a value may hold one, and
     * splitting inside a quoted value loses the rest of it.
     */
    private def static void anAspectsValuesAreRead() {
        val values = AspectReference.valuesOf(
            '''@t::_aspects.MessageChannel(role = "producer", queue = "a,b", transport = "plaintext")''')

        check("every property is read", values.size, 3)
        check("a value holding a comma survives", values.get("queue"), "a,b")
        check("and the quotes are gone", values.get("role"), "producer")
        check("an aspect with no values yields none",
            AspectReference.valuesOf("@t::_aspects.Autowired").size, 0)
    }

    private def static DetectionResult judge(String fixture) {
        val graph = new ServiceModelReader().read(#[
            Paths.get(FIXTURES + fixture) as Path
        ])
        return new NonSecuredCommunicationDetector().detect(graph)
    }

    /**
     * A credential whose value is stated in the configuration.
     *
     * The finding of §3.6, and the only form of the four that is one. Catches
     * a rule keyed on the property's name rather than on the value's form:
     * ``spring.datasource.password`` is the same property whether its value is
     * ``sa`` or ``${DB_PASSWORD}``, and only the first is the smell.
     */
    private def static void aLiteralCredentialIsTheSmell() {
        val result = judgeCredentials("/credentials.operation")
        val finding = result.findings.findFirst[
            node == "LiteralContainer" && property == "spring.datasource.password"]

        check("a credential stated in the repository is a finding", finding !== null, true)
        check("the finding names the kind of store", finding?.kind, "database")
        check("and says why it is one",
            finding?.reason?.contains("stated in the repository"), true)
        check("two kinds on one service are two findings",
            result.findings.filter[node == "LiteralContainer"].size, 2)
    }

    /**
     * The same property, referenced from the environment.
     *
     * Catches a rule that reports every credential-shaped property. The
     * repository states a name here, not a credential, so this is the negative
     * case - and no sample system available here provides one, which is why it
     * is a fixture.
     */
    private def static void aReferencedCredentialIsNotTheSmell() {
        val result = judgeCredentials("/credentials.operation")

        check("a referenced credential is no finding",
            result.findings.exists[node == "InjectedContainer"], false)
        check("it is reported as referenced instead",
            result.referenced.exists[contains("InjectedContainer")], true)
        check("and the report names what it references",
            result.referenced.exists[contains("DB_PASSWORD")], true)
    }

    /**
     * A placeholder that states a default.
     *
     * ``${ACTIVEMQ_PASSWORD:secret}`` reads as referenced and is ``secret``
     * for whoever runs the system without setting the name, so the credential
     * is in the repository after all. Catches a rule that judges every
     * placeholder clean - and the fact carries no default, so the check can
     * only ask that one exists.
     */
    private def static void aReferencedCredentialWithADefaultIsTheSmell() {
        val result = judgeCredentials("/credentials.operation")
        val finding = result.findings.findFirst[node == "DefaultedContainer"]

        check("a placeholder with a default is a finding", finding !== null, true)
        check("the reason says why", finding?.reason?.contains("carries a default"), true)
        check("and names what the placeholder references",
            finding?.reason?.contains("ACTIVEMQ_PASSWORD"), true)
        check("it is not reported as referenced as well",
            result.referenced.exists[contains("DefaultedContainer")], false)
        check("its cause is the store, as for a literal",
            finding?.rootCauseId, "credential:broker")
    }

    /**
     * A credential-shaped property with no value at all.
     *
     * Neither a finding nor clean: an empty password is a real default on some
     * stores and a value supplied elsewhere on others. Catches a rule with two
     * outcomes, which would have to call this one of them.
     */
    private def static void anEmptyCredentialIsNotDecidable() {
        val result = judgeCredentials("/credentials.operation")

        check("an empty credential is no finding",
            result.findings.exists[node == "EmptyContainer"], false)
        check("and not clean either",
            result.referenced.exists[contains("EmptyContainer")], false)
        check("it is undecided, with the reason",
            result.undecided.exists[contains("EmptyContainer") && contains("no value at all")],
            true)
    }

    /**
     * A credential declared only under a profile.
     *
     * Catches a rule that drops it. A credential in
     * ``application-test.properties`` is in the repository too; whether it
     * guards anything is the reader's judgement, so the profile is named.
     */
    private def static void aCredentialUnderAProfileIsReportedWithIt() {
        val result = judgeCredentials("/credentials.operation")
        val finding = result.findings.findFirst[node == "ProfiledContainer"]

        check("a credential under a profile is still a finding", finding !== null, true)
        check("and the finding names the profile", finding?.profile, "test")
    }

    /**
     * A service carrying no credential fact.
     *
     * Counted apart from the clean ones, and this is the check that keeps the
     * result honest: a service that holds no credential and a service whose
     * configuration was never read are indistinguishable in the models. The
     * Risk Management server of Lakeside Mutual is the second kind.
     */
    private def static void aServiceWithNoCredentialFactIsCountedApart() {
        val result = judgeCredentials("/credentials.operation")

        check("a service with no credential fact is not judged",
            result.unexamined.exists[startsWith("UnexaminedContainer")], true)
        check("it is not counted as clean",
            result.referenced.exists[contains("UnexaminedContainer")], false)
        check("and not as a finding",
            result.findings.exists[node == "UnexaminedContainer"], false)
        check("the infrastructure node is the other one, its configuration being its own",
            result.unexamined.exists[startsWith("Broker") && contains("infrastructure")], true)
        check("and those are all of them", result.unexamined.size, 2)

        val nothing = new HardcodedSecretsDetector().detect(null)
        check("a run without an operation model judges no credential",
            nothing.findings.size + nothing.referenced.size + nothing.undecided.size, 0)
        check("and says so rather than reading as clean",
            nothing.problems.exists[contains("No operation model")], true)
    }

    /**
     * Four findings over two services reduce to two causes.
     *
     * The cause is the store, not the property and not the service: moving
     * every database password of a system into a secret store is one piece of
     * work however many services declare one. Catches grouping by service,
     * which would make every service its own repair.
     */
    private def static void credentialFindingsGroupByTheirStore() {
        val result = judgeCredentials("/credentials.operation")

        check("five findings over the fixture", result.findings.size, 5)
        check("from three causes", result.byRootCause.size, 3)
        check("the database credentials are one cause",
            result.byRootCause.get("credential:database")?.size, 3)
        check("the API key is the other",
            result.byRootCause.get("credential:apiKey")?.size, 1)
        check("the defaulted broker credential is the third",
            result.byRootCause.get("credential:broker")?.size, 1)
        check("four nodes ship a credential stated in the repository",
            result.nodesAffected, 4)
    }

    /**
     * The report quotes the property and never a value.
     *
     * The hard rule of this fact, checked where it would be broken: the fact
     * carries no value, so a report cannot print one - and a later field that
     * did would be caught here rather than after the report was published.
     */
    private def static void theReportNamesTheCredentialAndNotItsValue() {
        val graph = new ServiceModelReader().read(#[
            Paths.get(FIXTURES + "/credentials.services") as Path
        ])
        val deployment = new OperationModelReader().read(#[
            Paths.get(FIXTURES + "/credentials.operation") as Path
        ])
        val report = new SmellReport().write(
            new NonSecuredCommunicationDetector().detect(graph),
            new HardcodedSecretsDetector().detect(deployment), graph, emptyList)

        check("the report has a section for the smell",
            report.contains("## " + HardcodedSecretsDetector.SMELL), true)
        check("it names the refactoring the paper suggests",
            report.contains("Encrypt Secrets at Rest"), true)
        check("it names the property", report.contains("spring.datasource.password"), true)
        check("it says what has to change", report.contains("credential:database"), true)
        check("and it states that no value is reported",
            report.contains("names a property and never its value"), true)
    }

    /**
     * The two detectors read the two models of one system, and neither
     * disturbs the other.
     *
     * Catches a report that drops one smell's section when the other has
     * nothing, and a detector that reports a service as unjudged because the
     * facts it reads are the other one's - the channel facts sit on the
     * services, the credential facts on the nodes that deploy them.
     */
    private def static void bothSmellsAreJudgedFromOneGraph() {
        val graph = new ServiceModelReader().read(#[
            Paths.get(FIXTURES + "/credentials.services") as Path
        ])
        val deployment = new OperationModelReader().read(#[
            Paths.get(FIXTURES + "/credentials.operation") as Path
        ])
        val channels = new NonSecuredCommunicationDetector().detect(graph)
        val credentials = new HardcodedSecretsDetector().detect(deployment)

        check("no channel of the credential fixture is a §3.7 finding",
            channels.findings.size, 0)
        check("every one of its services carries no channel fact",
            channels.unjudged.size, 7)
        check("while the credential detection judges every fact of the six nodes that carry one",
            credentials.findings.size + credentials.referenced.size
                + credentials.undecided.size, 7)
        check("and counts the seventh container and the infrastructure node as unexamined",
            credentials.unexamined.size, 2)
        check("a report of a channel-only run still omits the credential section",
            new SmellReport().write(channels, graph)
                .contains(HardcodedSecretsDetector.SMELL), false)
    }

    /**
     * The verdict the operation model editor and the command line share.
     *
     * Tested against the rule directly, plain values in and verdict out, which
     * is the property that lets the two halves share it. Catches a rule that
     * judges every placeholder clean, or an unknown form as clean.
     */
    private def static void credentialVerdictsAreSharedWithTheEditor() {
        val literal = CredentialVerdict.of("literal", null, "database", null)
        check("a literal is the smell", literal.smell, true)
        check("and the reason names the store", literal.reason.contains("database"), true)

        val referenced = CredentialVerdict.of("placeholder", null, "database", "DB_PASSWORD")
        check("a placeholder is not", referenced.smell, false)
        check("it is referenced", referenced.outcome, CredentialVerdict.Outcome.REFERENCED)
        check("and the reason names what it references",
            referenced.reason.contains("DB_PASSWORD"), true)

        val defaulted = CredentialVerdict.of("placeholder", "true", "broker", "ACTIVEMQ_PASSWORD")
        check("a placeholder with a default is the smell", defaulted.smell, true)
        check("and the reason says so", defaulted.reason.contains("carries a default"), true)

        check("an empty value is undecided",
            CredentialVerdict.of("empty", null, "database", null).outcome,
            CredentialVerdict.Outcome.UNDECIDED)
        check("so is a form no rule knows",
            CredentialVerdict.of("encrypted", null, "database", null).outcome,
            CredentialVerdict.Outcome.UNDECIDED)
        check("and so is no form at all",
            CredentialVerdict.of(null, null, "database", null).outcome,
            CredentialVerdict.Outcome.UNDECIDED)
    }

    /**
     * The §3.6 findings become one request per store, as the §3.7 ones
     * become one per cause.
     *
     * Catches a request builder that groups by node, which would make every
     * container its own repair, and one that drops the mechanism the user
     * chose.
     */
    private def static void credentialFindingsBecomeOneRequestPerStore() {
        val result = judgeCredentials("/credentials.operation")
        val requests = RefactoringRequests.ofCredentials(result, "/tmp/system",
            "lemma-smell-refactoring:resolve-hardcoded-secrets", "configtree")

        check("one request per store, not per node or property", requests.size, 3)
        check("every finding lands in a request",
            requests.map[credentials.size].reduce[a, b | a + b], 5)
        check("the database store's request carries its three nodes",
            requests.findFirst[rootCauseId == "credential:database"].credentials.size, 3)
        check("a request is valid without a channel finding", requests.forall[valid], true)
        check("and knows it is about credentials", requests.forall[forCredentials], true)
        check("it carries the mechanism the user chose",
            requests.forall[mechanism == "configtree"], true)
        check("a mechanism nobody knows falls back to the environment",
            RefactoringRequests.ofCredentials(result, "/tmp/system", "a-skill", "carrier-pigeon")
                .head.mechanism, SecretMechanism.ENVIRONMENT.id)
        check("a request names the other stores as out of scope",
            requests.forall[otherCauses.size == 2], true)
        check("and the record names the cause",
            ProposalRecord.folderName(requests.head).contains("credential"), true)
    }

    /**
     * The §3.6 prompt names the smell, the nodes, the mechanism and the
     * recipe, and gets the §3.6 constraints rather than the TLS ones.
     */
    private def static void theCredentialPromptCarriesTheChosenMechanism() {
        val result = judgeCredentials("/credentials.operation")
        val request = RefactoringRequests.ofCredentials(result, "/tmp/system",
            "lemma-smell-refactoring:resolve-hardcoded-secrets", "sops")
            .findFirst[rootCauseId == "credential:database"]
        val prompt = PromptBuilder.request(request)

        check("the prompt is deterministic", prompt, PromptBuilder.request(request))
        check("it names the skill", prompt.contains("resolve-hardcoded-secrets"), true)
        check("it names the smell", prompt.contains(CredentialVerdict.SMELL), true)
        check("and cites the paper", prompt.contains(CredentialVerdict.REFERENCE), true)
        check("it names a node that ships the credential", prompt.contains("LiteralContainer"), true)
        check("and the property, never a value", prompt.contains("spring.datasource.password"), true)
        check("it names the mechanism", prompt.contains(SecretMechanism.SOPS.label), true)
        check("and its recipe", prompt.contains("sops-age.md"), true)
        check("it says the models carry no values", prompt.contains("no values"), true)
        check("it forbids a default on the placeholder", prompt.contains("without hasDefault"), true)
        check("it names the other stores as out of scope", prompt.contains("apiKey"), true)

        val constraints = PromptBuilder.constraints(request)
        check("the constraints are the credential ones", constraints.contains("committed file"), true)
        check("they forbid a default", constraints.contains("DB_PASSWORD:sa"), true)
        check("they demand both ends of a shared key", constraints.contains("BOTH ends"), true)
        check("and bind the proposer to the chosen mechanism",
            constraints.contains("mechanism the request names"), true)
        check("a channel request still gets the TLS constraints",
            PromptBuilder.constraints(new RefactoringRequest).contains("NoopHostnameVerifier"), true)
    }

    private def static CredentialResult judgeCredentials(String fixture) {
        val deployment = new OperationModelReader().read(#[
            Paths.get(FIXTURES + fixture) as Path
        ])
        return new HardcodedSecretsDetector().detect(deployment)
    }

    private def static void check(String what, Object actual, Object expected) {
        checks++
        if (expected == actual) {
            println('''  ok    «what»''')
        } else {
            failures++
            println('''  FAIL  «what»: expected «expected», got «actual»''')
        }
    }

    /**
     * Mutual TLS is the refactoring §3.7 prescribes, so plain TLS and mutual
     * TLS must not read alike.
     *
     * Catches a rule that treats any TLS as the refactoring applied, which
     * would let the verifier certify something weaker than the paper cites.
     * Tested against the rule directly: plain values in, verdict out, no model
     * needed - which is the property that lets the editor and the command line
     * share it.
     */
    private def static void tlsIsNotTheSameAsMutualTls() {
        val mutual = ChannelVerdict.ofCall("https", "SERVICE", false, "need")
        check("a TLS call to a callee requiring a client certificate is protected",
            mutual.outcome, Outcome.PROTECTED)
        check("and is not a finding", mutual.smell, false)
        check("and the reason says it is mutual",
            mutual.reason.contains("mutual TLS"), true)

        val notMutual = ChannelVerdict.ofCall("https", "SERVICE", false, "none")
        check("a TLS call to a callee requiring nothing is not mutual",
            notMutual.outcome, Outcome.PROTECTED_NOT_MUTUAL)
        check("which is still not a §3.7 finding", notMutual.smell, false)
        check("but is reported as protected", notMutual.protected, true)
        check("and flagged as not mutual", notMutual.protectedButNotMutual, true)

        // "want" asks for a certificate and then serves the request without
        // one, so it authenticates nobody. The trap this exists for.
        val want = ChannelVerdict.ofCall("https", "SERVICE", false, "want")
        check("clientAuth=want is not mutual either",
            want.outcome, Outcome.PROTECTED_NOT_MUTUAL)
        check("and the reason says why",
            want.reason.contains("serves the request without one"), true)

        // Absent is Spring's "none", and the reconstruction records absence
        // rather than defaulting it.
        check("an absent clientAuth is not mutual",
            ChannelVerdict.ofCall("https", "SERVICE", false, null).outcome,
            Outcome.PROTECTED_NOT_MUTUAL)

        // Mutuality must not rescue a callee that also answers on plaintext.
        check("a plaintext connector still wins over clientAuth=need",
            ChannelVerdict.ofCall("https", "SERVICE", true, "need").outcome,
            Outcome.SMELL)

        // A queue carries no client-authentication fact, so it must never be
        // guessed at in either direction.
        check("a TLS queue is protected, not judged on mutuality",
            ChannelVerdict.ofQueue("producer", "tls", "ssl", true).outcome,
            Outcome.PROTECTED)
    }

    /**
     * Findings group by what causes them, because a cause is what gets fixed.
     *
     * Catches a grouping keyed by the caller, which would make three services
     * calling one plaintext connector look like three separate repairs.
     */
    private def static void findingsGroupByTheirCause() {
        val callee = RootCause.ofCall("CustomerCore")
        check("two callers of one callee share a cause",
            RootCause.ofCall("CustomerCore").id, callee.id)
        check("a different callee is a different cause",
            RootCause.ofCall("PolicyManagement").id == callee.id, false)
        check("the cause names what has to change",
            callee.label.contains("connectors of CustomerCore"), true)
        check("and says which kind it is", callee.kind, RootCause.KIND_ENDPOINT)

        val broker = RootCause.ofQueue("activemq", "tcp")
        check("two queues of one broker share a cause",
            RootCause.ofQueue("activemq", "tcp").id, broker.id)
        check("a broker reached over another scheme is another cause",
            RootCause.ofQueue("activemq", "ssl").id == broker.id, false)
        check("a call and a queue never share a cause",
            broker.id == callee.id, false)

        // Equality is by id, so a cause can key a map.
        check("a cause equals another with the same id",
            broker == RootCause.ofQueue("activemq", "tcp"), true)
    }


    /**
     * Nine findings become two requests, each knowing what it must not touch.
     *
     * Catches a machinery that proposes per finding, which would ask for the
     * same repair three times, and one that forgets the other causes, which
     * lets a proposal quietly widen into a second one.
     */
    private def static void findingsBecomeOneRequestPerCause() {
        // Built by hand rather than taken from a fixture: every finding in
        // channels.services shares one cause, so a fixture-based check of what
        // a request knows about the OTHER causes cannot fail. Two causes here,
        // asserted to be two, so the checks below bite.
        val result = new DetectionResult
        result.add(finding("CustomerManagement", "CustomerCore", "call to CustomerCore",
            RootCause.ofCall("CustomerCore")))
        result.add(finding("CustomerSelfService", "CustomerCore", "call to CustomerCore",
            RootCause.ofCall("CustomerCore")))
        result.add(finding("PolicyManagement", "RiskManagement", "queue newpolicies",
            RootCause.ofQueue("activemq", "tcp")))

        check("the fixture for this check really has two causes",
            result.byRootCause.size, 2)

        val requests = RefactoringRequests.of(result, "/tmp/system", "a-skill")
        check("a request per cause, not per finding", requests.size, 2)
        check("every finding lands in a request",
            requests.map[findings.size].reduce[a, b | a + b], 3)
        check("the two callers of one callee share a request",
            requests.findFirst[rootCauseId.contains("CustomerCore")].findings.size, 2)
        check("a request carries its cause's label",
            requests.forall[!rootCauseLabel.nullOrEmpty], true)
        check("and the source root and skill it was built with",
            requests.forall[sourceRoot == "/tmp/system" && skill == "a-skill"], true)
        check("a request names the other cause as out of scope",
            requests.forall[otherCauses.size == 1], true)
        check("and never names its own cause among them",
            requests.forall[!otherCauses.contains(rootCauseLabel)], true)
        check("a request with a finding is valid", requests.forall[valid], true)
        check("one without is not", new RefactoringRequest().valid, false)

        // The fixture still has to group, which is a different claim.
        val fromFixture = RefactoringRequests.of(judge("/channels.services"),
            "/tmp/system", "a-skill")
        check("a fixture whose findings share one cause yields one request",
            fromFixture.size, 1)
        check("with no other cause to avoid", fromFixture.head.otherCauses.empty, true)
    }

    /**
     * The two Node channels reach the request stage, not only the report.
     *
     * A finding nobody can ask for is a finding nobody fixes: the gRPC endpoint
     * of Lakeside Mutual went unresolved through three proposals because it
     * reached no model, hence no cause, hence no request. This check closes
     * that chain for both Node facts - one request per cause, the listener's
     * cause among them, carrying the evidence a proposal has to act on.
     */
    private def static void theNodeChannelsBecomeRequests() {
        val result = judge("/node-channels.services")
        val requests = RefactoringRequests.of(result, "/tmp/system", "a-skill")

        check("every cause of the Node fixture yields a request",
            requests.size, result.byRootCause.size)
        val listener = requests.findFirst[rootCauseId == "endpoint:PlaintextListener"]
        check("the plaintext gRPC endpoint has a request of its own",
            listener !== null, true)
        check("it carries the finding", listener?.findings?.size, 1)
        check("and is valid", listener?.valid, true)

        val leg = requests.findFirst[rootCauseId == "broker:activemq:stomp"]
        check("the plaintext leg to the broker has one too", leg !== null, true)

        val prompt = PromptBuilder.request(listener)
        check("the prompt names the endpoint's address",
            prompt.contains("0.0.0.0:50051"), true)
        check("it carries the aspect as evidence",
            prompt.contains("GrpcServer"), true)
        check("and it states the cause the patch must resolve",
            prompt.contains(listener.rootCauseLabel), true)
    }

    /**
     * A finding as the detector would build it, for a check that needs a shape
     * no fixture provides.
     */
    private def static Finding finding(String caller, String callee, String channel,
        RootCause cause) {
        val finding = new Finding(ChannelVerdict.SMELL, ChannelVerdict.REFERENCE, caller, callee)
        finding.channel = channel
        finding.refactoring = ChannelVerdict.REFACTORING
        finding.reason = "test"
        finding.rootCauseId = cause.id
        finding.rootCauseLabel = cause.label
        return finding
    }

    /**
     * The prompt is deterministic and says the things that must be said.
     *
     * Catches a builder that leaves out the scope fence or the clean-checkout
     * criterion - both of which were learned from a proposal that got them
     * wrong.
     */
    private def static void thePromptSaysWhatWasLearned() {
        val result = judge("/channels.services")
        val request = RefactoringRequests.of(result, "/tmp/system",
            "lemma-smell-refactoring:resolve-non-secured-communication").head

        val prompt = PromptBuilder.request(request)
        check("the prompt is deterministic", prompt, PromptBuilder.request(request))
        check("it names the skill to use",
            prompt.contains("lemma-smell-refactoring:resolve-non-secured-communication"), true)
        check("it names the smell", prompt.contains(ChannelVerdict.SMELL), true)
        check("and cites the paper", prompt.contains(ChannelVerdict.REFERENCE), true)
        check("it carries the cause's label", prompt.contains(request.rootCauseLabel), true)
        check("it says the models carry no paths",
            prompt.contains("no file paths"), true)
        check("it demands the clean-checkout criterion",
            prompt.contains("clean checkout"), true)
        check("it carries the evidence from the model",
            prompt.contains("MessageChannel") || prompt.contains("ServiceCall"), true)

        val constraints = PromptBuilder.constraints
        check("the constraints forbid editing a model",
            constraints.contains(".services"), true)
        check("they forbid a mesh, which cannot be verified",
            constraints.contains("service mesh"), true)
        check("they forbid weakening verification",
            constraints.contains("NoopHostnameVerifier"), true)
        check("they demand both ends", constraints.contains("BOTH ends"), true)
        check("and they say the clean-checkout trap is invisible from inside",
            constraints.contains("already here"), true)
    }

    /**
     * A patch is checked, not trusted, because the prompt is only instruction.
     *
     * Catches a guard that looks at context lines rather than added ones,
     * which would reject a patch that *removes* a weakening - the very patch
     * worth having.
     */
    private def static void aPatchIsCheckedNotTrusted() {
        check("an empty patch is a violation",
            PatchGuard.violations("").size, 1)

        val clean = '''
        --- a/customer-core/src/main/resources/application.properties
        +++ b/customer-core/src/main/resources/application.properties
        +server.ssl.enabled=true
        +server.ssl.client-auth=need
        '''.toString
        check("a patch that only changes configuration passes",
            PatchGuard.violations(clean).empty, true)
        check("and its changed paths are read",
            PatchGuard.changedPaths(clean).head,
            "customer-core/src/main/resources/application.properties")

        val editsModel = '''
        --- a/service/CustomerCore.services
        +++ b/service/CustomerCore.services
        +@javaWithSpring::_aspects.ServerEndpoint(tlsEnabled = true)
        '''.toString
        check("a patch editing a model is rejected",
            PatchGuard.violations(editsModel).exists[contains("reconstructed output")], true)

        val weakens = '''
        --- a/Client.java
        +++ b/Client.java
        +    .setSSLHostnameVerifier(NoopHostnameVerifier.INSTANCE)
        '''.toString
        check("a patch adding NoopHostnameVerifier is rejected",
            PatchGuard.violations(weakens).exists[contains("NoopHostnameVerifier")], true)

        val weakensJs = '''
        --- a/index.js
        +++ b/index.js
        +  rejectUnauthorized: false,
        '''.toString
        check("rejectUnauthorized:false is rejected whatever the spacing",
            PatchGuard.violations(weakensJs).exists[contains("rejectUnauthorized")], true)

        // Found by a real proposal: it documented the constraints it had
        // honoured, naming the very things it must not add. A guard that reads
        // prose rejects a patch for being honest.
        val documentsIt = '''
        --- a/REFACTORING-NOTES.md
        +++ b/REFACTORING-NOTES.md
        +Nothing disables verification: there is no `NoopHostnameVerifier` and no
        +`rejectUnauthorized: false`.
        '''.toString
        check("a patch whose NOTES mention a weakening is not rejected",
            PatchGuard.violations(documentsIt).empty, true)
        check("but the same text in code still is",
            PatchGuard.violations('''
            --- a/index.js
            +++ b/index.js
            +  rejectUnauthorized: false,
            '''.toString).empty, false)

        // The case a naive guard gets backwards.
        val removesWeakening = '''
        --- a/Client.java
        +++ b/Client.java
        -    .setSSLHostnameVerifier(NoopHostnameVerifier.INSTANCE)
        +    .setSSLHostnameVerifier(defaultVerifier)
        '''.toString
        check("a patch that REMOVES a weakening is not rejected",
            PatchGuard.violations(removesWeakening).empty, true)
    }

    /**
     * A proposal is recorded so that what cannot be reproduced can be audited.
     *
     * Catches a record that references the skill instead of carrying it, which
     * would need two repositories at the right revisions to be read.
     */
    private def static void aProposalIsRecorded() {
        val result = judge("/channels.services")
        val request = RefactoringRequests.of(result, "/tmp/system", "a-skill").head
        val proposer = new RecordedProposer("--- a/x\n+++ b/x\n+changed\n")
        val proposal = proposer.propose(request)

        check("the fake proposer hands back its patch", proposal.success, true)
        check("and keeps what it was asked", proposer.lastRequest, request)

        val root = Files.createTempDirectory("lemma-record-test")
        val folder = ProposalRecord.write(root, request, proposal, "THE SKILL TEXT")
        check("the record holds the request", Files.exists(folder.resolve("request.md")), true)
        check("the constraints", Files.exists(folder.resolve("constraints.md")), true)
        check("the patch", Files.exists(folder.resolve("patch.diff")), true)
        check("and the skill verbatim, not by reference",
            new String(Files.readAllBytes(folder.resolve("skill.md"))), "THE SKILL TEXT")
        check("the summary names the cause",
            new String(Files.readAllBytes(folder.resolve("model.txt")))
                .contains(request.rootCauseId), true)
        check("and says a patch is not evidence the smell is resolved",
            new String(Files.readAllBytes(folder.resolve("model.txt")))
                .contains("not evidence"), true)
        check("the folder name carries the cause",
            ProposalRecord.folderName(request).contains("endpoint")
                || ProposalRecord.folderName(request).contains("broker"), true)

        val failing = new RecordedProposer(null, "the proposer changed nothing")
            .propose(request)
        check("a failed proposal is not a success", failing.success, false)
        check("and says why", failing.failure, "the proposer changed nothing")
    }


    /**
     * A system with nothing to resolve, which no sample system can show.
     *
     * Every system available here is plaintext throughout, so "the detector
     * found nothing" and "the detector is broken" are indistinguishable
     * without this. Catches a rule that cannot reach a clean verdict at all,
     * a report that announces causes it does not have, and a quickfix that
     * would offer itself where there is nothing to fix.
     */
    private def static void aSecuredSystemYieldsNothingToResolve() {
        val graph = new ServiceModelReader().read(#[
            Paths.get(FIXTURES + "/secured.services") as Path
        ])
        val result = new NonSecuredCommunicationDetector().detect(graph)

        check("a secured system has no findings", result.findings.size, 0)
        check("and therefore no causes", result.byRootCause.size, 0)
        check("and nothing is undecided", result.undecided.size, 0)
        check("every channel was actually judged", result.channelsJudged, 3)

        // The middle channel is the point: §3.7 resolved, §3.8 begun.
        check("the one-way TLS channel is reported as not mutual",
            result.notMutual.size, 1)
        // Guarded rather than dereferenced: when a mutation empties this list
        // the check has to FAIL, not throw, or every later check is lost with
        // it and the suite reports a crash instead of a result.
        check("and names the service it reached",
            result.notMutual.exists[contains("OneWayTlsService")], true)
        check("and says a client certificate is not required",
            result.notMutual.exists[contains("client certificate")], true)
        check("it is not counted as a finding",
            result.findings.exists[callee == "OneWayTlsService"], false)
        check("nor as fully secured",
            result.secured.exists[contains("OneWayTlsService")], false)

        check("the mutual call is secured", result.secured.exists[
            contains("MutualTlsService") && contains("mutual TLS")], true)
        check("the TLS queue is secured too",
            result.secured.exists[contains("secure-orders")], true)

        // What the quickfix would offer here: nothing.
        check("no refactoring is proposed for a secured system",
            RefactoringRequests.of(result, "/tmp/system", "a-skill").size, 0)

        val report = new SmellReport().write(result, graph)
        check("the report says there is no finding", report.contains("No finding"), true)
        check("and does not announce causes it has none of",
            report.contains("What has to change"), false)
        check("but it does report the channel that is not mutual",
            report.contains("not mutually authenticated"), true)
    }


    /**
     * A proposal may only be applied to the commit it was produced against.
     *
     * Catches a check that compares commit identifiers as strings - a record
     * keeps a short hash and rev-parse gives a full one, so that rejects every
     * legitimate match - and one that lets a mismatch through, which is how two
     * incompatible proposals came to overlap in five files.
     */
    private def static void aProposalBelongsToOneCommit() {
        check("an abbreviated hash matches the full one",
            ProposalApplication.sameCommit("622632f",
                "622632f0a1b2c3d4e5f60718293a4b5c6d7e8f90"), true)
        check("and the other way round",
            ProposalApplication.sameCommit("622632f0a1b2c3d4e5f60718293a4b5c6d7e8f90",
                "622632f"), true)
        check("a different commit does not match",
            ProposalApplication.sameCommit("622632f", "8a73096"), false)
        // Seven characters is git's own abbreviation floor; shorter is not an
        // identifier and must not be treated as a prefix match.
        check("too short to be an identifier does not match",
            ProposalApplication.sameCommit("62", "622632f"), false)
        check("nothing matches nothing", ProposalApplication.sameCommit(null, "622632f"), false)
    }

    /**
     * A declared loss makes a repair partial, not complete - and not a failure.
     *
     * Catches the state the declared-loss rule used to produce: a patch that
     * breaks the monitoring scrape and says so read exactly like a patch that
     * broke nothing, because both printed one verdict. Two of the five
     * proposals of this work are in that state.
     */
    private def static void aDeclaredLossIsAPartialRepair() {
        check("a complete repair is verified", verdictReads("REPAIR COMPLETE", true), true)
        check("and is not partial", verdictReads("REPAIR COMPLETE", false), false)
        check("a partial repair is verified too, because every gate passed",
            verdictReads("REPAIR PARTIAL", true), true)
        check("and it says so", verdictReads("REPAIR PARTIAL", false), true)
        check("a failed gate is neither", verdictReads("GATE FAILED", true), false)
        check("a skipped gate is neither", verdictReads("NOT MEASURED", true), false)
        check("the old spelling still reads as verified",
            verdictReads("GATES PASSED", true), true)
        check("but not as partial", verdictReads("GATES PASSED", false), false)
    }

    /**
     * @param verdict the word a verification.md carries
     * @param verified true to ask whether it is verified, false for partial
     */
    private def static boolean verdictReads(String verdict, boolean verified) {
        val folder = Files.createTempDirectory("lemma-verdict-test")
        Files.write(folder.resolve("patch.diff"), "--- a/x\n+++ b/x\n+changed\n".bytes)
        Files.write(folder.resolve("verification.md"),
            '''**«verdict»** — 4 passed, 0 failed, 0 skipped.'''.toString.bytes)
        val proposal = RecordedProposal.at(folder)
        return if (verified) proposal.verified else proposal.partialRepair
    }

    /**
     * What applying refuses, and why it says so.
     *
     * Catches a refusal that reports "it does not apply" when it knows which
     * commit the patch was for, and one that proceeds with no idea what the
     * target is on.
     */
    private def static void applyingRefusesRatherThanGuesses() {
        val folder = Files.createTempDirectory("lemma-proposal-test")
        Files.write(folder.resolve("patch.diff"),
            "--- a/x\n+++ b/x\n+changed\n".bytes)
        Files.write(folder.resolve("model.txt"), '''
        cause         endpoint:CustomerCore
        label         the connectors of CustomerCore
        base          622632f
        target        /tmp/system
        '''.toString.bytes)
        val proposal = RecordedProposal.at(folder)

        check("a folder with a patch reads back", proposal !== null, true)
        check("and its base is the recorded one", proposal.base, "622632f")
        check("and its cause is the label", proposal.cause, "the connectors of CustomerCore")
        check("a record without a smell line is a §3.7 one", proposal.forCredentials, false)
        check("and its commit names that smell",
            proposal.commitMessage.contains(
                "§3.7, Non-Secured Service-to-Service Communications"), true)
        check("and its subject carries a verb",
            proposal.commitMessage.startsWith("Secure the connectors of CustomerCore\n"), true)
        check("and it is not verified without a verdict", proposal.verified, false)
        check("nor is it a partial repair without one", proposal.partialRepair, false)

        check("a matching commit that applies is allowed",
            ProposalApplication.refusal(proposal, "622632f0a1b2c3", true), null)

        val mismatch = ProposalApplication.refusal(proposal, "8a73096", true)
        check("a different commit is refused", mismatch !== null, true)
        check("and the refusal names BOTH commits",
            mismatch !== null && mismatch.contains("622632f")
                && mismatch.contains("8a73096"), true)
        check("and says what to do instead",
            mismatch !== null && mismatch.contains("Generate a new proposal"), true)

        val credentials = Files.createTempDirectory("lemma-credential-proposal-test")
        Files.write(credentials.resolve("patch.diff"),
            "--- a/x\n+++ b/x\n+changed\n".bytes)
        Files.write(credentials.resolve("model.txt"), '''
        cause         credential:broker
        label         the broker credentials, kept in the repository
        findings      2
        smell         Hardcoded secrets
        mechanism     configtree (chosen by the user)
        base          622632f
        '''.toString.bytes)
        val credential = RecordedProposal.at(credentials)
        check("a record with a smell line reads it back", credential.smell, "Hardcoded secrets")
        check("and is for credentials", credential.forCredentials, true)
        check("and its commit names §3.6, not the §3.7 the template once hardcoded",
            credential.commitMessage.contains("§3.6, Hardcoded secrets")
                && !credential.commitMessage.contains("§3.7"), true)
        check("and its subject says what moved where",
            credential.commitMessage.startsWith(
                "Move the broker credentials out of the repository\n"), true)

        val unknown = ProposalApplication.refusal(proposal, null, true)
        check("an unreadable target commit is refused",
            unknown !== null && unknown.contains("not a git checkout"), true)

        val moved = ProposalApplication.refusal(proposal, "622632f", false)
        check("a matching commit that does not apply blames the working tree",
            moved !== null && moved.contains("working") && moved.contains("tree"), true)

        check("a folder with no patch is not a proposal",
            RecordedProposal.at(Files.createTempDirectory("lemma-empty")), null)
        check("and is refused with that reason",
            ProposalApplication.refusal(null, "622632f", true).contains("no proposal"), true)
    }

    /**
     * What an apply will do, before it does it.
     *
     * Catches a plan that forgets the certificate script: the patch configures
     * mutual TLS but commits no key material, so a system applied without it
     * cannot start.
     */
    private def static void anApplyIsPlannedBeforeItRuns() {
        val folder = Files.createTempDirectory("lemma-plan-test")
        Files.write(folder.resolve("patch.diff"), '''
        --- a/customer-core/src/main/resources/application.properties
        +++ b/customer-core/src/main/resources/application.properties
        +server.ssl.enabled=true
        --- /dev/null
        +++ b/generate-certificates.sh
        +#!/usr/bin/env bash
        '''.toString.bytes)
        Files.write(folder.resolve("model.txt"), "base          622632f\n".bytes)

        val plan = ProposalApplication.planFor(RecordedProposal.at(folder), "/tmp/system")
        check("the plan counts the files", plan.files, 2)
        check("it names the base", plan.base, "622632f")
        check("it finds the certificate script the patch ships",
            plan.hasCertificateScript, true)
        check("and names it", plan.certificateScript, "generate-certificates.sh")

        // A patch with no script needs no offer, and claiming otherwise would
        // send the reader to run something that is not there.
        val plain = Files.createTempDirectory("lemma-plan-plain")
        Files.write(plain.resolve("patch.diff"), "--- a/x\n+++ b/x\n+y\n".bytes)
        check("a patch shipping no script offers none",
            ProposalApplication.planFor(RecordedProposal.at(plain), "/tmp/s")
                .hasCertificateScript, false)

        check("the branch is named after the cause, not the date",
            ProposalApplication.branchFor(RecordedProposal.at(
                Files.createDirectories(folder.resolveSibling(
                    "2026-10-15-endpoint-customercore-1792046440612")
                ).resolve("..").normalize.resolve(folder.fileName))) !== null, true)
    }


    /**
     * Applying stages the patch's files and nothing else.
     *
     * Found the hard way: "git add -A" swept three unrelated uncommitted
     * files into a commit whose message named only the refactoring, because
     * git cannot tell a patch's work from the user's. The paths come from the
     * patch, so this checks the list that is handed to git rather than the
     * commit that results - the decision is which paths, not how to stage.
     */
    private def static void applyingStagesOnlyThePatchsFiles() {
        val folder = Files.createTempDirectory("lemma-stage-test")
        Files.write(folder.resolve("patch.diff"), '''
        --- a/customer-core/src/main/resources/application.properties
        +++ b/customer-core/src/main/resources/application.properties
        +server.ssl.enabled=true
        --- /dev/null
        +++ b/generate-certificates.sh
        +#!/usr/bin/env bash
        '''.toString.bytes)
        Files.write(folder.resolve("model.txt"), "base          622632f\n".bytes)
        val proposal = RecordedProposal.at(folder)

        val paths = proposal.changedPaths
        check("the patch's paths are what gets staged", paths.size, 2)
        check("and they are the patch's, not the directory's",
            paths.contains("customer-core/src/main/resources/application.properties")
                && paths.contains("generate-certificates.sh"), true)
        // The three files that were swept in last time are the shape of what
        // must never appear here: anything the patch does not mention.
        check("nothing the patch does not mention is included",
            paths.exists[contains("DataLoader") || contains("SECURITY_REVIEW")], false)
    }

    // ------------------------------------------------------------------
    // §3.1 Insufficient access control

    private def static AccessResult judgeAccess(String fixture) {
        val graph = new ServiceModelReader().read(#[
            Paths.get(FIXTURES + fixture) as Path
        ])
        return new InsufficientAccessControlDetector().detect(graph)
    }

    /**
     * The one piece of Spring's semantics the decision needs: whether a
     * pattern covers an address. Catches a matcher that treats ``**`` as one
     * segment, or ``{id}`` as a literal, either of which reports an operation
     * under ``/customers/**`` as unmatched.
     */
    private def static void aPathPatternCoversWhatSpringCovers() {
        check("** spans several segments", PathPattern.matches("/customers/**", "/customers/1/address"), true)
        check("and none", PathPattern.matches("/customers/**", "/customers"), true)
        check("a variable in the address is one segment",
            PathPattern.matches("/customers/**", "/customers/{id}"), true)
        check("a literal segment has to match",
            PathPattern.matches("/customers/**", "/cities/{postalCode}"), false)
        check("* stays inside a segment", PathPattern.matches("/customers*", "/customers"), true)
        check("so it does not cross a slash", PathPattern.matches("/customers*", "/customers/1"), false)
        check("an exact pattern matches itself", PathPattern.matches("/actuator", "/actuator"), true)
        check("and nothing below it", PathPattern.matches("/actuator", "/actuator/health"), false)
        check("a trailing slash is no segment", PathPattern.matches("/ws", "/ws/"), true)
        check("the address joins interface and operation",
            PathPattern.join("/customers", "/{id}"), "/customers/{id}")
        check("with nothing on the operation", PathPattern.join("/customers", null), "/customers")
    }

    /**
     * A chain that declares no authorization: the shape of two of Lakeside
     * Mutual's backends, whose own comment says the API is accessible
     * without authentication. Catches a rule that reads "no rule" as
     * "nothing to report".
     */
    private def static void aChainWithoutAuthorizationIsTheSmell() {
        val result = judgeAccess("/access.services")
        val finding = result.findings.findFirst[service == "Open" && operation == "create"]

        check("an operation behind a chain that authorizes nothing is a finding",
            finding !== null, true)
        check("the reason says why", finding?.reason?.contains("declares no authorization"), true)
        check("the finding carries the operation's address", finding?.path, "/policies")
        check("and its method", finding?.verb, "POST")
        check("its cause is the service's chain", finding?.rootCauseId, "access:Open")
        check("the evidence is the chain fact",
            finding?.evidence?.exists[contains("SecurityFilterChain")], true)
    }

    /**
     * ``permitAll`` written inline, as opposed to from a constant. Catches a
     * rule that treats every ``permitAll`` as a declared exception.
     */
    private def static void anInlinePermitAllIsTheSmell() {
        val result = judgeAccess("/access.services")
        val finding = result.findings.findFirst[service == "Guarded" && operation == "status"]

        check("an operation an inline permitAll opens is a finding", finding !== null, true)
        check("the reason names the rule", finding?.reason?.contains("/public/**"), true)
        check("and says nothing declared it open",
            finding?.reason?.contains("nothing says that was intended"), true)
        check("the evidence carries the rule",
            finding?.evidence?.exists[contains("/public/**")], true)
    }

    /**
     * ``/cities/**`` from the whitelist constant: open on purpose. Catches a
     * rule that reports a deliberate exception as an oversight, and one that
     * drops it from the report altogether.
     */
    private def static void aDeclaredExceptionIsListedNotReported() {
        val result = judgeAccess("/access.services")

        check("an operation a named constant opens is no finding",
            result.findings.exists[service == "Guarded" && operation == "forPostalCode"], false)
        check("it is listed as open on purpose",
            result.declaredOpen.exists[contains("forPostalCode")], true)
        check("with the reason", result.declaredOpen.exists[contains("named constant")], true)
        check("and not as guarded", result.guarded.exists[contains("forPostalCode")], false)
    }

    /**
     * The guarded cases: anyRequest().authenticated(), a role on a path, and
     * an annotation where method security is enabled. Catches a rule that
     * judges from the annotation alone - which would report list and get -
     * and one that ignores the order of the rules.
     */
    private def static void aGuardedOperationIsNotTheSmell() {
        val result = judgeAccess("/access.services")

        check("anyRequest().authenticated() guards what no earlier rule took",
            result.guarded.exists[contains("Customers.list") && contains("any other request")], true)
        check("a path rule with a role guards its operation",
            result.guarded.exists[contains("Admin.reset") && contains("ADMIN")], true)
        check("an annotation guards its operation where method security is on",
            result.guarded.exists[contains("Customers.remove") && contains("@preAuthorize")], true)
        check("none of them is a finding",
            result.findings.exists[service == "Guarded" && operation != "status"], false)
        check("the OPTIONS rule for /** opens nothing else",
            result.findings.exists[service == "Guarded" && reason.contains("/** for OPTIONS")], false)
    }

    /**
     * ``@PreAuthorize`` on a service whose chain does not enable method
     * security is a comment. Catches a rule that counts the annotation
     * without the ``methodSecurity`` fact.
     */
    private def static void anAnnotationGuardsOnlyWhereMethodSecurityIsEnabled() {
        val result = judgeAccess("/access.services")
        val ignored = result.findings.findFirst[service == "Open" && operation == "get"]
        val honoured = result.findings.findFirst[service == "Annotated" && operation == "get"]

        check("an annotation without method security does not guard", ignored !== null, true)
        check("and the reason says so", ignored?.reason?.contains("no effect"), true)
        check("the same annotation with method security does", honoured === null, true)
        check("while the unannotated operation beside it is a finding",
            result.findings.exists[service == "Annotated" && operation == "create"], true)
    }

    /**
     * What the reader could not read: an unresolved rule, a chain whose
     * block it could not open. Catches a rule that reads ``unresolved`` as
     * open, or as guarded.
     */
    private def static void whatTheChainReaderCouldNotReadIsNotDecided() {
        val result = judgeAccess("/access.services")

        check("an operation an unresolved rule matches is undecided",
            result.undecided.exists[contains("Orders.list")], true)
        check("not a finding", result.findings.exists[service == "Helper"], false)
        check("and not guarded, although anyRequest().authenticated() follows",
            result.guarded.exists[contains("Orders.list")], false)
        check("an unreadable chain leaves its operations undecided",
            result.undecided.exists[contains("Items.list")], true)
        check("with the reason", result.undecided.exists[contains("could not read")], true)
    }

    /**
     * An operation no rule matches. Spring Security 6 denies it, the chain
     * before 5.7 permits it, and the models do not state the version - so
     * this is undecided, where the plan said finding. Catches a rule that
     * guesses either way.
     */
    private def static void anUnmatchedOperationIsNotDecided() {
        val result = judgeAccess("/access.services")

        check("an unmatched operation is undecided",
            result.undecided.exists[contains("Reports.list")], true)
        check("the reason names the version question",
            result.undecided.exists[contains("Reports.list") && contains("version")], true)
        check("it is not a finding", result.findings.exists[service == "FallThrough"], false)
        check("and not guarded", result.guarded.exists[contains("Reports.list")], false)
    }

    /**
     * A service with no chain fact at all. Catches a rule that calls it
     * clean: a Node service whose router this reader does not open looks
     * exactly like a service that authorizes nothing.
     */
    private def static void aServiceWithNoChainFactIsCountedApart() {
        val result = judgeAccess("/access.services")

        check("a service with no chain fact is not judged",
            result.unexamined.contains("Unexamined"), true)
        check("its operations are not findings",
            result.findings.exists[service == "Unexamined"], false)
        check("and not guarded", result.guarded.exists[contains("Risk.assess")], false)
        check("and that is the only one", result.unexamined.size, 1)
    }

    /**
     * Findings group by the service whose chain it is, because the
     * refactoring is one chain per service. Catches grouping by operation,
     * which would make every door its own repair.
     */
    private def static void accessFindingsGroupByTheirService() {
        val result = judgeAccess("/access.services")

        check("four findings over the fixture", result.findings.size, 4)
        check("from three causes", result.byRootCause.size, 3)
        check("the open service's two operations are one cause",
            result.byRootCause.get("access:Open")?.size, 2)
        check("the inline permitAll is the guarded service's own cause",
            result.byRootCause.get("access:Guarded")?.size, 1)
        check("and the cause reads as the service's access control",
            result.byRootCause.get("access:Open")?.head?.rootCauseLabel, "the access control of Open")
        check("three services are affected", result.servicesAffected, 3)
    }

    /**
     * The verdict is one function of plain values, which is why the editor
     * and the command line cannot disagree. Catches a change to the detector
     * that the validator does not see.
     */
    private def static void accessVerdictsAreSharedWithTheEditor() {
        val open = new AccessRule("/public/**", "permitAll")
        val declared = new AccessRule("/cities/**", "permitAll")
        declared.declaredOpen = true
        val guard = new AccessRule("anyRequest", "authenticated")
        val options = new AccessRule("/**", "permitAll")
        options.method = "OPTIONS"
        val rules = #[options, declared, open, guard]

        check("an inline permitAll is the smell",
            AccessVerdict.of("configured", true, null, null, rules, "/public/status", "GET").smell, true)
        check("a declared one is not",
            AccessVerdict.of("configured", true, null, null, rules, "/cities/8000", "GET").outcome,
            AccessVerdict.Outcome.DECLARED_OPEN)
        check("anyRequest guards the rest",
            AccessVerdict.of("configured", true, null, null, rules, "/customers", "GET").outcome,
            AccessVerdict.Outcome.GUARDED)
        check("a method-limited rule does not open another method",
            AccessVerdict.of("configured", true, null, null, rules, "/customers", "GET").smell, false)
        check("but opens its own",
            AccessVerdict.of("configured", true, null, null, rules, "/customers", "OPTIONS").smell, true)
        check("an operation with no verb does not take a method-limited rule",
            AccessVerdict.of("configured", true, null, null, rules, "/customers", null).outcome,
            AccessVerdict.Outcome.GUARDED)
        check("no chain at all is undecided",
            AccessVerdict.of(null, false, null, null, rules, "/customers", "GET").outcome,
            AccessVerdict.Outcome.UNDECIDED)
        check("a chain with no authorization is the smell",
            AccessVerdict.of("none", false, null, null, emptyList, "/x", "GET").smell, true)
        check("unless the annotation is honoured",
            AccessVerdict.of("none", true, "isAuthenticated()", "preAuthorize", emptyList, "/x", "GET").outcome,
            AccessVerdict.Outcome.GUARDED)
        check("an address the rules do not cover is undecided",
            AccessVerdict.of("configured", true, null, null, #[open], "/orders", "GET").outcome,
            AccessVerdict.Outcome.UNDECIDED)
    }

    /**
     * The report has a section for the smell, and the two others keep
     * theirs. Catches a report that drops a section when another smell has
     * nothing.
     */
    private def static void theReportHasAnAccessSection() {
        val graph = new ServiceModelReader().read(#[
            Paths.get(FIXTURES + "/access.services") as Path
        ])
        val report = new SmellReport().write(
            new NonSecuredCommunicationDetector().detect(graph),
            new CredentialResult, new InsufficientAccessControlDetector().detect(graph),
            graph, emptyList)

        check("the report has a section for the smell",
            report.contains("## " + InsufficientAccessControlDetector.SMELL), true)
        check("it names the refactoring the paper suggests", report.contains("Use OAuth 2.0"), true)
        check("it counts the operations", report.contains("| Operations anyone may invoke | 4 |"), true)
        check("it names an open operation", report.contains("Policies.create"), true)
        check("it says what has to change", report.contains("access:Open"), true)
        check("it lists the declared exception apart",
            report.contains("### Open on purpose") && report.contains("forPostalCode"), true)
        check("it names the service with no fact", report.contains("Unexamined"), true)
        check("a run without the credential detection still omits that section",
            report.contains("## " + HardcodedSecretsDetector.SMELL), false)
    }

    /**
     * One request per service whose chain leaves operations open, carrying
     * which of them the user keeps open. Catches grouping by operation, and
     * a keepOpen list that leaks into the wrong service's request.
     */
    private def static void accessFindingsBecomeOneRequestPerService() {
        val result = judgeAccess("/access.services")
        val requests = RefactoringRequests.ofAccess(result, "/tmp/system",
            "lemma-smell-refactoring:resolve-insufficient-access-control",
            #["Public.status", "Policies.create", "Nowhere.nothing"])

        check("one request per service, not per operation", requests.size, 3)
        check("every finding lands in a request",
            requests.map[access.size].reduce[a, b | a + b], result.findings.size)
        check("a request is valid without a channel or credential finding",
            requests.forall[valid], true)
        check("and knows it is about access control", requests.forall[forAccess], true)
        val open = requests.findFirst[rootCauseId == "access:Open"]
        check("a request keeps only its own operations open",
            open?.keepOpen, #["Policies.create"])
        check("the guarded service's request keeps its own",
            requests.findFirst[rootCauseId == "access:Guarded"]?.keepOpen, #["Public.status"])
        check("a request names the other services' chains as out of scope",
            open?.otherCauses?.exists[contains("Guarded")], true)
        check("and the record names the cause",
            ProposalRecord.folderName(open).contains("access-open"), true)
    }

    /**
     * The §3.1 prompt: the skill, the operations, what stays open, and the
     * constraint that forbids resolving a finding by whitelisting it.
     * Catches a prompt that falls back to the §3.7 text.
     */
    private def static void theAccessPromptNamesWhatStaysOpen() {
        val result = judgeAccess("/access.services")
        val request = RefactoringRequests.ofAccess(result, "/tmp/system",
            "lemma-smell-refactoring:resolve-insufficient-access-control",
            #["Policies.create"]).findFirst[rootCauseId == "access:Open"]
        val prompt = PromptBuilder.request(request)
        val constraints = PromptBuilder.constraints(request)

        check("the prompt is deterministic", prompt, PromptBuilder.request(request))
        check("it names the skill", prompt.contains("resolve-insufficient-access-control"), true)
        check("it names the smell", prompt.contains(AccessVerdict.SMELL), true)
        check("and cites the paper", prompt.contains(AccessVerdict.REFERENCE), true)
        check("it names an open operation with its method and address",
            prompt.contains("Policies.create") && prompt.contains("POST") && prompt.contains("/policies"), true)
        check("it says which operation stays open",
            prompt.contains("## To stay open") && prompt.contains("- Policies.create"), true)
        check("and that the other is closed", prompt.contains("every other operation above is closed"), true)
        check("it carries the evidence as the model wrote it",
            prompt.contains("SecurityFilterChain(authorization = \"none\""), true)
        check("the constraints are the §3.1 ones",
            constraints.contains("whitelist constant"), true)
        check("and forbid an unreadable chain", constraints.contains("unresolved"), true)
        val closeAll = RefactoringRequests.ofAccess(result, "/tmp/system", "s", emptyList)
            .findFirst[rootCauseId == "access:Open"]
        check("a request with nothing to keep open says so",
            PromptBuilder.request(closeAll).contains("None. Close every operation above."), true)
    }

    /**
     * A recorded §3.1 proposal names its smell, so the apply commit does.
     * Catches a record that reads as §3.7 for want of a smell line.
     */
    private def static void anAccessProposalIsRecordedAsItsOwnSmell() {
        val result = judgeAccess("/access.services")
        val request = RefactoringRequests.ofAccess(result, "/tmp/system",
            "lemma-smell-refactoring:resolve-insufficient-access-control",
            #["Policies.create"]).findFirst[rootCauseId == "access:Open"]
        val folder = Files.createTempDirectory("lemma-access-record")
        val proposal = new de.fhdo.lemma.servicedsl.smells.refactoring.Proposal
        proposal.patch = "diff --git a/x b/x\n"
        val written = ProposalRecord.write(folder, request, proposal, "skill text")
        val recorded = RecordedProposal.at(written)

        check("the record names the smell", recorded.smell, AccessVerdict.SMELL)
        check("and knows it is about access", recorded.forAccess, true)
        check("not about credentials", recorded.forCredentials, false)
        check("the commit message cites §3.1",
            recorded.commitMessage.contains("§3.1, " + AccessVerdict.SMELL), true)
        check("and its subject carries a verb",
            recorded.commitMessage.startsWith("Enforce the access control of Open\n"), true)
        check("the record states what stays open",
            Files.readString(written.resolve("model.txt")).contains("keepOpen      Policies.create"), true)
    }

    // ------------------------------------------------------------------
    // §3.2 Publicly accessible microservices

    private def static ExposureResult judgeExposure(String fixture) {
        val deployment = new OperationModelReader().read(#[
            Paths.get(FIXTURES + fixture) as Path
        ])
        return new PubliclyAccessibleDetector().detect(deployment)
    }

    /**
     * A backend bound on every interface of the host.
     *
     * Catches a rule that reads only the summary: the two mappings have to
     * be in the finding, because the patch closes ports and the probe dials
     * them.
     */
    private def static void aPublishedPortIsTheSmell() {
        val result = judgeExposure("/exposure.operation")
        val finding = result.findings.findFirst[node == "BackendContainer"]

        check("a node published on every interface is a finding", finding !== null, true)
        check("the finding carries every published mapping",
            finding?.ports, #["8080->8080", "61616->61616"])
        check("and what the node deploys", finding?.deploys, #["BackendService"])
        check("and says why", finding?.reason?.contains("every interface"), true)
        check("an admin server published on every interface is a finding too",
            result.findings.exists[node == "Admin"], true)
        check("so the fixture has two findings", result.findings.size, 2)
    }

    /**
     * The gateway publishes port 80 and is meant to.
     *
     * Catches a rule that reports the refactoring as the smell: Lakeside
     * Mutual's NGINX demonstration publishes 80 and is the one node of that
     * file that should.
     */
    private def static void theEntryPointIsNotTheSmell() {
        val result = judgeExposure("/exposure.operation")

        check("the reverse proxy is no finding", result.findings.exists[node == "Gateway"], false)
        check("it is listed as reachable by role",
            result.byRole.exists[startsWith("Gateway (reverseProxy)")], true)
        check("with its port", result.byRole.exists[contains("80->80")], true)
        check("and the deployment is known to have a gateway", result.hasGateway, true)
    }

    /**
     * Published on 127.0.0.1 alone: the host reaches it, the network does
     * not. Listed, so a development convenience is not reported as an
     * exposed service - and not clean-and-silent either, because the port
     * is bound.
     */
    private def static void aLoopbackPortIsListedNotReported() {
        val result = judgeExposure("/exposure.operation")

        check("a loopback-bound node is no finding",
            result.findings.exists[node == "LocalContainer"], false)
        check("it is listed as reachable from the host alone",
            result.loopback.exists[startsWith("LocalContainer")], true)
        check("with the address", result.loopback.exists[contains("127.0.0.1:8090->8090")], true)
    }

    /**
     * expose: only, and no mapping at all: both internal, both clean.
     */
    private def static void anInternalNodeIsClean() {
        val result = judgeExposure("/exposure.operation")

        check("an exposed-only node is internal",
            result.internal.exists[startsWith("WorkerContainer")], true)
        check("a node with no mapping is internal",
            result.internal.exists[startsWith("PlainContainer")], true)
        check("neither is a finding",
            result.findings.exists[node == "WorkerContainer" || node == "PlainContainer"], false)
    }

    /**
     * network_mode: host publishes every port the process opens, and the
     * file does not say which. Catches a rule that reads the absence of a
     * PublishedPort as internal.
     */
    private def static void theHostNetworkIsNotDecided() {
        val result = judgeExposure("/exposure.operation")

        check("a node in the host's network is not decidable",
            result.undecided.exists[startsWith("HostNetContainer")], true)
        check("and not a finding", result.findings.exists[node == "HostNetContainer"], false)
        check("and not internal", result.internal.exists[startsWith("HostNetContainer")], false)
    }

    /**
     * A node without a NodeExposure fact is not judged, and the report says
     * so rather than counting it as internal.
     */
    private def static void aNodeWithNoExposureFactIsCountedApart() {
        val result = judgeExposure("/exposure.operation")

        check("a node with no exposure fact is counted apart",
            result.unexamined.exists[startsWith("UnexaminedContainer")], true)
        check("it is not internal",
            result.internal.exists[startsWith("UnexaminedContainer")], false)
        check("the judged count leaves it out", result.nodesJudged, 7)
    }

    /**
     * One cause per node, keyed by the node: the Compose file states the
     * mapping per node, and that is where a patch unpublishes it.
     */
    private def static void exposureFindingsGroupByTheirNode() {
        val result = judgeExposure("/exposure.operation")
        val grouped = result.byRootCause

        check("two findings, two causes", grouped.size, 2)
        check("keyed by the node", grouped.containsKey("exposure:BackendContainer"), true)
        check("with a label a reader can act on",
            result.findings.head.rootCauseLabel, "the published ports of BackendContainer")
    }

    /**
     * The editor and the command line decide with one class. Tested against
     * the rule directly: plain values in, verdict out.
     */
    private def static void exposureVerdictsAreSharedWithTheEditor() {
        val everyInterface = #[#{"containerPort" -> "8080", "publishedPort" -> "8080", "exposure" -> "published"}]
        val loopback = #[#{"containerPort" -> "8080", "publishedPort" -> "8080", "bindAddress" -> "127.0.0.1", "exposure" -> "published"}]
        val mixed = (loopback + everyInterface).toList

        check("published on every interface is the smell",
            ExposureVerdict.of("published", "unclassified", everyInterface).smell, true)
        check("absence of a bind address reads as every interface",
            ExposureVerdict.of("published", "unclassified", everyInterface).ports, #["8080->8080"])
        check("a gateway is reachable by role",
            ExposureVerdict.of("published", "gateway", everyInterface).outcome,
            ExposureVerdict.Outcome.BY_ROLE)
        check("a frontend too",
            ExposureVerdict.of("published", "frontend", everyInterface).outcome,
            ExposureVerdict.Outcome.BY_ROLE)
        check("monitoring is not",
            ExposureVerdict.of("published", "monitoring", everyInterface).smell, true)
        check("loopback alone is listed",
            ExposureVerdict.of("published", "unclassified", loopback).outcome,
            ExposureVerdict.Outcome.LOOPBACK)
        check("one open mapping beside a loopback one is the smell",
            ExposureVerdict.of("published", "unclassified", mixed).smell, true)
        check("and only the open one is reported",
            ExposureVerdict.of("published", "unclassified", mixed).ports, #["8080->8080"])
        check("internal is clean",
            ExposureVerdict.of("internal", "unclassified", emptyList).outcome,
            ExposureVerdict.Outcome.INTERNAL)
        check("unresolved is not decided",
            ExposureVerdict.of("unresolved", "unclassified", emptyList).outcome,
            ExposureVerdict.Outcome.UNDECIDED)
        check("no exposure at all is not decided",
            ExposureVerdict.of(null, "unclassified", emptyList).outcome,
            ExposureVerdict.Outcome.UNDECIDED)
        check("an unknown exposure is not silently clean",
            ExposureVerdict.of("open", "unclassified", emptyList).outcome,
            ExposureVerdict.Outcome.UNDECIDED)
        check("an ephemeral host port is still published",
            ExposureVerdict.written(#{"containerPort" -> "8080", "exposure" -> "published"}), "*->8080")
    }

    /**
     * The report has a section for this smell with the rows the verify step
     * reads: the count row, the cause id in backticks, the table of ports,
     * and the by-role list it takes the gateway's port from.
     */
    private def static void theReportHasAnExposureSection() {
        val graph = new ServiceModelReader().read(#[
            Paths.get(FIXTURES + "/exposure.services") as Path
        ])
        val channels = new NonSecuredCommunicationDetector().detect(graph)
        val exposure = judgeExposure("/exposure.operation")
        val report = new SmellReport().write(channels, new CredentialResult, new AccessResult,
            exposure, graph, emptyList)

        check("the report has a section for the smell",
            report.contains("## " + PubliclyAccessibleDetector.SMELL), true)
        check("with the count row the verify step reads",
            report.contains("| Nodes reachable from outside | 2 |"), true)
        check("and the node count it compares",
            report.contains("| Deployment nodes judged for exposure | 7 |"), true)
        check("the cause id is quoted", report.contains("(`exposure:BackendContainer`)"), true)
        check("the table names the ports",
            report.contains("| BackendContainer | unclassified | 8080->8080, 61616->61616 | BackendService |"), true)
        check("the entry point is listed with its port",
            report.contains("- Gateway (reverseProxy): 80->80"), true)
        check("the loopback node is listed apart",
            report.contains("### Reachable from the host alone"), true)
        check("two smells are announced, the channel rule and this one",
            report.contains("Two smells are judged"), true)
    }

    /**
     * One request for the deployment, not one per node: the refactoring is
     * one architectural change, and a patch per node leaves the system
     * broken between proposals.
     */
    private def static void exposureFindingsBecomeOneRequestForTheDeployment() {
        val result = judgeExposure("/exposure.operation")
        val requests = RefactoringRequests.ofExposure(result, "/tmp/system",
            "lemma-smell-refactoring:resolve-publicly-accessible-microservices", #["Admin", "Nobody"])

        check("one request for the whole deployment", requests.size, 1)
        val request = requests.head
        check("raised for the first cause", request.rootCauseId, "exposure:BackendContainer")
        check("carrying every finding", request.exposure.size, 2)
        check("it is an exposure request", request.forExposure, true)
        check("and valid", request.valid, true)
        check("keepOnHost keeps only reported nodes", request.keepOnHost, #["Admin"])
        check("and names no other cause as out of scope", request.otherCauses.empty, true)
        check("a clean deployment yields no request",
            RefactoringRequests.ofExposure(new ExposureResult, "/tmp/system", "skill", emptyList).empty,
            true)
    }

    /**
     * The prompt carries the user's answer and the §3.2 constraints, and
     * nothing of another smell's.
     */
    private def static void theExposurePromptNamesWhatStaysOnTheHost() {
        val result = judgeExposure("/exposure.operation")
        val request = RefactoringRequests.ofExposure(result, "/tmp/system", "skill", #["Admin"]).head
        val prompt = PromptBuilder.request(request)
        val constraints = PromptBuilder.constraints(request)

        check("the prompt names the smell", prompt.contains(ExposureVerdict.SMELL), true)
        check("and every reachable node",
            prompt.contains("**BackendContainer**") && prompt.contains("**Admin**"), true)
        check("and the ports", prompt.contains("8080->8080, 61616->61616"), true)
        check("and what stays on the host", prompt.contains("- Admin"), true)
        check("and the evidence as the model wrote it",
            prompt.contains("NodeExposure(exposure = \"published\""), true)
        check("the constraints are the §3.2 ones", constraints.contains("no network_mode: host"), true)
        check("and not the §3.7 ones", constraints.contains("BOTH ends"), false)
        val closeAll = PromptBuilder.request(
            RefactoringRequests.ofExposure(result, "/tmp/system", "skill", emptyList).head)
        check("an empty list closes everything",
            closeAll.contains("None. Every node above goes behind the gateway."), true)
    }

    /**
     * The record names the smell and the user's answer, so verification
     * reads them from model.txt as it reads keepOpen for §3.1.
     */
    private def static void anExposureProposalIsRecordedAsItsOwnSmell() {
        val result = judgeExposure("/exposure.operation")
        val request = RefactoringRequests.ofExposure(result, "/tmp/system", "skill", #["Admin"]).head
        request.base = "abc123"
        val proposal = new de.fhdo.lemma.servicedsl.smells.refactoring.Proposal
        proposal.patch = "diff --git a/docker-compose.yml b/docker-compose.yml\n"
        val root = Files.createTempDirectory("lemma-exposure-record")
        val folder = ProposalRecord.write(root, request, proposal, "the skill")
        val model = new String(Files.readAllBytes(folder.resolve("model.txt")))

        check("the record names the cause",
            model.contains("cause         exposure:BackendContainer"), true)
        check("and the smell", model.contains("smell         " + ExposureVerdict.SMELL), true)
        check("and what stays on the host",
            model.contains("keepOnHost    Admin (chosen by the user)"), true)
        check("and counts every finding", model.contains("findings      2"), true)
    }

    /**
     * One operation graph feeds the credential rule and the exposure rule;
     * neither reads the other's facts.
     */
    private def static void bothNodeSmellsAreJudgedFromOneGraph() {
        val deployment = new OperationModelReader().read(#[
            Paths.get(FIXTURES + "/exposure.operation") as Path
        ])
        val credentials = new HardcodedSecretsDetector().detect(deployment)
        val exposure = new PubliclyAccessibleDetector().detect(deployment)

        check("the credential rule sees no credential here", credentials.findings.empty, true)
        check("and counts every node as unexamined", credentials.unexamined.size, 8)
        check("the exposure rule judges the same nodes",
            exposure.nodesJudged + exposure.unexamined.size, 8)
        check("a run without a deployment judges nothing and says so",
            new PubliclyAccessibleDetector().detect(null).problems.empty, false)
    }

    // ------------------------------------------------------------------
    // §3.8 Unauthenticated traffic

    private def static AuthenticationResult judgeAuthentication(String fixture) {
        val graph = new ServiceModelReader().read(#[
            Paths.get(FIXTURES + fixture) as Path
        ])
        return new UnauthenticatedTrafficDetector().detect(graph)
    }

    /**
     * A chain that checks nothing on a service no other service calls: the
     * shape of two of Lakeside Mutual's backends, whose clients are the
     * frontends. Catches a rule that reads ``mechanism = none`` as nothing
     * to report, and one that demands mutual TLS of a browser.
     */
    private def static void aServiceWithNeitherHalfIsTheSmell() {
        val result = judgeAuthentication("/authentication.services")
        val finding = result.findings.findFirst[service == "Open"]
        check("the service is a finding", finding !== null, true)
        check("missing the request half only, being called by no service", finding?.missingHalf, "request")
        check("and known as user-facing", finding?.calledByServices, false)
        check("counted under its own row", result.userFacing.map[service], #["Open"])
        check("its cause is the service's request authentication", finding?.rootCauseId, "authentication:Open")
        check("and names §3.7's cause for the transport", finding?.transportCauseId, "endpoint:Open")
        check("the reason says no service calls it",
            finding?.reason?.contains("no reconstructed microservice calls the service"), true)
        check("the evidence is the chain's check and the connector",
            finding?.evidence?.exists[contains("RequestAuthentication")]
                && finding.evidence.exists[contains("ServerEndpoint")], true)
        val half = result.findings.findFirst[service == "HalfCertified"]
        check("a service another one calls over a plaintext connector misses both",
            half?.missingHalf, "both")
        check("the reason says nothing establishes who is asking",
            half?.reason?.contains("nothing establishes who is asking"), true)
    }

    /**
     * Every connector demands a certificate and nothing checks the request.
     * The paper requires both, so this is a finding with its own reason,
     * and the plan's §11 asked that it never be suppressed.
     */
    private def static void mutualTlsAloneIsStillTheSmell() {
        val result = judgeAuthentication("/authentication.services")
        val finding = result.findings.findFirst[service == "Certified"]
        check("mutual TLS alone is a finding", finding !== null, true)
        check("missing the request half", finding?.missingHalf, "request")
        check("counted under its own row", result.transportOnly.map[service], #["Certified"])
        check("and the reason says the paper requires both",
            finding?.reason?.contains("the paper requires both"), true)
        val half = result.findings.findFirst[service == "HalfCertified"]
        check("one connector without a certificate is not the transport half",
            half?.missingHalf, "both")
        check("and is not counted as mutual TLS alone", result.transportOnly.exists[service == "HalfCertified"], false)
    }

    /**
     * An API-key filter over a plaintext connector: the shape of Lakeside
     * Mutual's Customer Core, which §3.7 reports too.
     */
    private def static void aRequestCheckOverPlaintextIsStillTheSmell() {
        val result = judgeAuthentication("/authentication.services")
        val finding = result.findings.findFirst[service == "Keyed"]
        check("a request check over plaintext is a finding", finding !== null, true)
        check("missing the transport half", finding?.missingHalf, "transport")
        check("counted under its own row", result.requestOnly.map[service], #["Keyed"])
        check("the mechanisms are carried", finding?.mechanisms, #["apiKey"])
        check("the plain case is counted apart from both", result.neither.map[service],
            #["HalfCertified"])
    }

    private def static void bothHalvesAreClean() {
        val result = judgeAuthentication("/authentication.services")
        check("both halves are clean", result.findings.exists[service == "Authenticated"], false)
        check("called by Keyed, so judged on both halves",
            result.authenticated.findFirst[startsWith("Authenticated")]?.contains("every connector demands"), true)
        check("and listed as authenticated",
            result.authenticated.exists[startsWith("Authenticated")], true)
        check("the clean entry names both halves",
            result.authenticated.findFirst[startsWith("Authenticated")]?.contains("bearerToken"), true)
    }

    private def static void whatTheFactsDoNotSettleIsUndecided() {
        val result = judgeAuthentication("/authentication.services")
        check("a check the reader could not name is undecided",
            result.undecided.exists[startsWith("Odd")], true)
        check("and not a finding", result.findings.exists[service == "Odd"], false)
        check("a service with no connector fact is undecided",
            result.undecided.exists[startsWith("Portless")], true)
        check("so seven services were judged", result.servicesJudged, 7)
    }

    private def static void aServiceWithNoAuthenticationFactIsCountedApart() {
        val result = judgeAuthentication("/authentication.services")
        check("a service with no RequestAuthentication is not looked at", result.unexamined, #["Silent"])
        check("and not undecided", result.undecided.exists[startsWith("Silent")], false)
    }

    /**
     * Silent calls Keyed and sends nothing; Open calls Keyed and sends the
     * key. Catches a check that flags every caller, or none.
     */
    private def static void aCallerSendingNothingTheCalleeDemandsIsAMismatch() {
        val result = judgeAuthentication("/authentication.services")
        check("two mismatches", result.mismatches.size, 2)
        val silent = result.mismatches.findFirst[startsWith("Silent -> Keyed")]
        check("the silent caller", silent !== null, true)
        check("saying what the callee demands", silent?.contains("demands apiKey"), true)
        check("and that nothing is sent", silent?.contains("no credential"), true)
        check("a caller that sends nothing to a basic-authenticated callee",
            result.mismatches.exists[startsWith("Authenticated -> Portless") && contains("demands basic")], true)
        check("a caller that sends what is demanded is no mismatch",
            result.mismatches.exists[startsWith("Open ->") || startsWith("Keyed ->")], false)
    }

    /**
     * The one rule, called with plain values as the editor calls it.
     */
    private def static void authenticationVerdictsAreSharedWithTheEditor() {
        check("neither half is the smell",
            AuthenticationVerdict.of("none", #["none"], true).outcome, AuthenticationVerdict.Outcome.FINDING)
        check("the transport alone is the smell",
            AuthenticationVerdict.of("need", #["none"], true).outcome,
            AuthenticationVerdict.Outcome.FINDING_TRANSPORT_ONLY)
        check("the request alone is the smell between services",
            AuthenticationVerdict.of("want", #["apiKey"], true).outcome,
            AuthenticationVerdict.Outcome.FINDING_REQUEST_ONLY)
        check("both halves are clean",
            AuthenticationVerdict.of("need", #["apiKey"], true).outcome, AuthenticationVerdict.Outcome.AUTHENTICATED)
        check("a check beside none counts", AuthenticationVerdict.of("need", #["none", "basic"], true).smell, false)
        check("unresolved is undecided",
            AuthenticationVerdict.of("need", #["unresolved"], true).outcome, AuthenticationVerdict.Outcome.UNDECIDED)
        check("no connector fact is undecided",
            AuthenticationVerdict.of(null, #["apiKey"], true).outcome, AuthenticationVerdict.Outcome.UNDECIDED)
        check("a service no service calls is judged on the request alone",
            AuthenticationVerdict.of("none", #["apiKey"], false).outcome, AuthenticationVerdict.Outcome.AUTHENTICATED)
        check("and checking nothing is the smell for it",
            AuthenticationVerdict.of("none", #["none"], false).outcome, AuthenticationVerdict.Outcome.FINDING_USER_FACING)
        check("even with no connector fact",
            AuthenticationVerdict.of(null, #["none"], false).outcome, AuthenticationVerdict.Outcome.FINDING_USER_FACING)
        check("the missing half is named", AuthenticationVerdict.of("need", #["none"], true).missingHalf, "request")
        check("for a user-facing service too", AuthenticationVerdict.of("none", #["none"], false).missingHalf, "request")
        check("and null where nothing is missing", AuthenticationVerdict.of("need", #["oidc"], true).missingHalf, null)
        check("every connector has to demand it",
            AuthenticationJudgement.clientAuthOf(#["need", "none"]), "none")
        check("one value missing is unknown", AuthenticationJudgement.clientAuthOf(#["need", null]), null)
        check("a plaintext connector without the value demands nothing",
            AuthenticationJudgement.demandOf("false", null), "none")
        check("a TLS connector without the value is unknown", AuthenticationJudgement.demandOf("true", null), null)
        check("a stated value wins", AuthenticationJudgement.demandOf("true", "need"), "need")
        check("the cause id has its own prefix",
            RootCause.ofAuthentication("Open").id, "authentication:Open")
    }

    private def static void theReportHasAnAuthenticationSection() {
        val graph = new ServiceModelReader().read(#[
            Paths.get(FIXTURES + "/authentication.services") as Path
        ])
        val report = new SmellReport().write(
            new NonSecuredCommunicationDetector().detect(graph),
            new CredentialResult, new InsufficientAccessControlDetector().detect(graph),
            new ExposureResult, new UnauthenticatedTrafficDetector().detect(graph),
            graph, emptyList)

        check("the report has a section for the smell",
            report.contains("## " + UnauthenticatedTrafficDetector.SMELL), true)
        check("it names both refactorings", report.contains("Use Mutual TLS and Use OpenID Connect"), true)
        check("it counts the services", report.contains("| Services accepting unauthenticated requests | 4 |"), true)
        check("it counts mutual TLS alone apart",
            report.contains("| Services with mutual TLS but no request check | 1 |"), true)
        check("it counts a request check over plaintext apart",
            report.contains("| Services with a request check over an unauthenticated transport | 1 |"), true)
        check("and the user-facing service apart",
            report.contains("| Services called by no other service and checking nothing | 1 |"), true)
        check("it says what has to change", report.contains("`authentication:Open`"), true)
        check("naming the transport half beside it", report.contains("transport half `endpoint:HalfCertified`"), true)
        check("and saying which service no service calls", report.contains("`authentication:Open`) - missing request; called by no reconstructed service"), true)
        check("it lists the mismatch apart",
            report.contains("### Callers not sending what the callee demands") && report.contains("Silent -> Keyed"), true)
        check("it names the service with no fact", report.contains("### No authentication fact at all"), true)
        check("and says how many smells it judged", report.contains("Three smells are judged"), true)
    }

    private def static void authenticationFindingsBecomeOneRequestPerService() {
        val result = judgeAuthentication("/authentication.services")
        val requests = RefactoringRequests.ofAuthentication(result, "/tmp/system",
            "lemma-smell-refactoring:resolve-unauthenticated-traffic")

        check("one request per service", requests.size, 4)
        check("every finding lands in a request",
            requests.map[authentication.size].reduce[a, b | a + b], result.findings.size)
        check("a request is valid on its own", requests.forall[valid], true)
        check("and knows it is about authentication", requests.forall[forAuthentication], true)
        val open = requests.findFirst[rootCauseId == "authentication:Open"]
        check("a request names the other services as out of scope",
            open?.otherCauses?.exists[contains("Keyed")], true)
        check("and the record names the cause",
            ProposalRecord.folderName(open).contains("authentication-open"), true)
    }

    private def static void theAuthenticationPromptNamesTheMissingHalf() {
        val result = judgeAuthentication("/authentication.services")
        val requests = RefactoringRequests.ofAuthentication(result, "/tmp/system",
            "lemma-smell-refactoring:resolve-unauthenticated-traffic")
        val both = PromptBuilder.request(requests.findFirst[rootCauseId == "authentication:HalfCertified"])
        val userFacing = PromptBuilder.request(requests.findFirst[rootCauseId == "authentication:Open"])
        val requestHalf = PromptBuilder.request(requests.findFirst[rootCauseId == "authentication:Certified"])
        val transportHalf = PromptBuilder.request(requests.findFirst[rootCauseId == "authentication:Keyed"])
        val constraints = PromptBuilder.constraints(requests.head)

        check("the prompt names the skill", both.contains("resolve-unauthenticated-traffic"), true)
        check("and the smell", both.contains(AuthenticationVerdict.SMELL), true)
        check("both halves where both are missing", both.contains("**both halves**"), true)
        check("delegating the transport to §3.7's cause", both.contains("`endpoint:HalfCertified`"), true)
        check("the request half where the transport is done", requestHalf.contains("its connectors already demand a client certificate"), true)
        check("and no transport delegation then", requestHalf.contains("resolve-non-secured-communication"), false)
        check("the request half alone for a user-facing service",
            userFacing.contains("no reconstructed microservice calls it"), true)
        check("without demanding mutual TLS of its clients", userFacing.contains("resolve-non-secured-communication"), false)
        check("the transport half where the request is done", transportHalf.contains("**the transport half**"), true)
        check("the constraints forbid a literal credential", constraints.contains("Never introduce the credential as a literal"), true)
        check("and demand the probes", constraints.contains("## Probes"), true)
        check("they are not the §3.7 constraints", constraints == PromptBuilder.constraints, false)
    }

    private def static void anAuthenticationProposalIsRecordedAsItsOwnSmell() {
        val result = judgeAuthentication("/authentication.services")
        val request = RefactoringRequests.ofAuthentication(result, "/tmp/system",
            "lemma-smell-refactoring:resolve-unauthenticated-traffic")
            .findFirst[rootCauseId == "authentication:Open"]
        val folder = Files.createTempDirectory("lemma-authentication-record")
        val proposal = new de.fhdo.lemma.servicedsl.smells.refactoring.Proposal
        proposal.patch = "diff --git a/x b/x\n"
        val written = ProposalRecord.write(folder, request, proposal, "skill text")
        val recorded = RecordedProposal.at(written)

        check("the record names the smell", recorded.smell, AuthenticationVerdict.SMELL)
        check("and knows it is about authentication", recorded.forAuthentication, true)
        check("not about access", recorded.forAccess, false)
        check("the commit message cites §3.8",
            recorded.commitMessage.contains("§3.8, " + AuthenticationVerdict.SMELL), true)
        check("and its subject carries a verb",
            recorded.commitMessage.startsWith("Authenticate every request to Open\n"), true)
        val model = Files.readString(written.resolve("model.txt"))
        check("the record states the missing half", model.contains("missingHalf   request"), true)
        check("and the transport cause", model.contains("transport     endpoint:Open"), true)
    }

    // ------------------------------------------------------------------
    // §3.10 Centralized authorization

    private def static AuthorizationResult judgeAuthorization(String services, String operation) {
        val graph = new ServiceModelReader().read(#[
            Paths.get(FIXTURES + services) as Path
        ])
        val deployment = if (operation === null) null else new OperationModelReader().read(#[
            Paths.get(FIXTURES + operation) as Path
        ])
        return new CentralizedAuthorizationDetector().detect(graph, deployment)
    }

    /**
     * The paper's definition: the edge enforces, a service behind it checks
     * nothing itself. One finding for the system, naming the trusting
     * service; the introspecting service counts as checking. Catches a rule
     * that counts introspection as the smell, or that reports per service.
     */
    private def static void anEdgeEnforcingAloneIsTheSmell() {
        val result = judgeAuthorization("/authorization.services", "/authorization.operation")
        check("one finding for the system", result.findings.size, 1)
        val finding = result.findings.head
        check("its cause is the system's", finding?.rootCauseId, "authorization:system")
        check("centralized", result.verdict?.outcome, AuthorizationVerdict.Outcome.CENTRALIZED)
        check("the enforcing edge is named", finding?.enforcingEdges, #["Gateway"])
        check("the service trusting it alone is the one to change", finding?.trusting, #["Trusting"])
        check("a service introspecting at an authority still checks", finding?.checking?.sort,
            #["Checking", "Introspecting"])
        check("a service with no fact is counted apart", result.unexamined, #["Silent"])
        check("the evidence is the edge's aspect and the trusting service's check",
            finding?.evidence?.exists[contains("EdgeAuthorization")]
                && finding.evidence.exists[contains("mechanism = \"none\"")], true)
        check("the edge list says what it enforces", result.edges, #["Gateway: enforced (authRequest)"])
        check("the outcome word is for the report", result.outcomeWord, "centralized at the edge")
    }

    private def static void anEdgeAndEveryServiceEnforcingIsClean() {
        val result = judgeAuthorization("/authorization-local.services", "/authorization-local.operation")
        check("no finding", result.findings.empty, true)
        check("defence in depth", result.verdict?.outcome, AuthorizationVerdict.Outcome.DEFENCE_IN_DEPTH)
        check("both services check", result.checking.sort, #["Keyed", "Tokened"])
        check("and the edge enforces", result.enforcingEdges, #["Gateway"])
    }

    /**
     * No edge enforces: nothing is central, and the service that checks
     * nothing is §3.8's finding. Lakeside Mutual's shape, and the one the
     * plan misread as "decentralized" being clean for the wrong reason.
     */
    private def static void noEdgeEnforcingIsNotThisSmell() {
        val none = judgeAuthorization("/authorization.services", "/authorization-none.operation")
        check("an edge that forwards everything makes nothing central", none.verdict?.outcome,
            AuthorizationVerdict.Outcome.NOT_APPLICABLE)
        check("and no finding", none.findings.empty, true)
        check("the trusting service is listed, not counted", none.trusting, #["Trusting"])
        check("the reason points at §3.8", none.verdict?.reason?.contains("§3.8"), true)
        val local = judgeAuthorization("/authorization-local.services", null)
        check("no operation model and every service checking is decentralized", local.verdict?.outcome,
            AuthorizationVerdict.Outcome.DECENTRALIZED)
        check("with a problem saying no edge was judged",
            local.problems.exists[contains("No operation model")], true)
    }

    private def static void whatTheAuthorizationFactsDoNotSettleIsUndecided() {
        val result = judgeAuthorization("/authorization.services", "/authorization-unresolved.operation")
        check("an edge with no configuration in the repository withholds the verdict",
            result.verdict?.outcome, AuthorizationVerdict.Outcome.UNDECIDED)
        check("and is not a finding", result.findings.empty, true)
        check("the reason names the edge", result.undecided.head?.contains("Gateway"), true)
    }

    /**
     * The one rule, called with plain values as the editor calls it.
     */
    private def static void authorizationVerdictsAreSharedWithTheEditor() {
        val trusting = #{"A" -> #["none"], "B" -> #["apiKey"]}
        val checking = #{"A" -> #["apiKey"], "B" -> #["oidc"]}
        check("edge enforcing and a service trusting is centralized",
            AuthorizationVerdict.of(#{"G" -> "enforced"}, trusting).outcome, AuthorizationVerdict.Outcome.CENTRALIZED)
        check("and is the smell", AuthorizationVerdict.of(#{"G" -> "enforced"}, trusting).smell, true)
        check("edge enforcing and every service checking is defence in depth",
            AuthorizationVerdict.of(#{"G" -> "enforced"}, checking).outcome, AuthorizationVerdict.Outcome.DEFENCE_IN_DEPTH)
        check("no edge and every service checking is decentralized",
            AuthorizationVerdict.of(newLinkedHashMap, checking).outcome, AuthorizationVerdict.Outcome.DECENTRALIZED)
        check("an edge forwarding everything is no edge",
            AuthorizationVerdict.of(#{"G" -> "none"}, checking).outcome, AuthorizationVerdict.Outcome.DECENTRALIZED)
        check("no edge and a service trusting is not this smell",
            AuthorizationVerdict.of(newLinkedHashMap, trusting).outcome, AuthorizationVerdict.Outcome.NOT_APPLICABLE)
        check("an unresolved edge withholds the verdict",
            AuthorizationVerdict.of(#{"G" -> "unresolved"}, trusting).outcome, AuthorizationVerdict.Outcome.UNDECIDED)
        check("unless another edge is known to enforce",
            AuthorizationVerdict.of(#{"G" -> "unresolved", "H" -> "enforced"}, trusting).outcome,
            AuthorizationVerdict.Outcome.CENTRALIZED)
        check("no service fact is undecided",
            AuthorizationVerdict.of(#{"G" -> "enforced"}, newLinkedHashMap).outcome, AuthorizationVerdict.Outcome.UNDECIDED)
        check("a service with a none and a real check checks",
            AuthorizationVerdict.of(#{"G" -> "enforced"}, #{"A" -> #["none", "basic"]}).outcome,
            AuthorizationVerdict.Outcome.DEFENCE_IN_DEPTH)
        check("the trusting services are named",
            AuthorizationVerdict.of(#{"G" -> "enforced"}, trusting).trusting, #["A"])
        check("the cause id is the system's", RootCause.ofAuthorization.id, "authorization:system")
    }

    private def static void theReportHasAnAuthorizationSection() {
        val graph = new ServiceModelReader().read(#[
            Paths.get(FIXTURES + "/authorization.services") as Path
        ])
        val deployment = new OperationModelReader().read(#[
            Paths.get(FIXTURES + "/authorization.operation") as Path
        ])
        val report = new SmellReport().write(
            new NonSecuredCommunicationDetector().detect(graph),
            new CredentialResult, new InsufficientAccessControlDetector().detect(graph),
            new ExposureResult, new UnauthenticatedTrafficDetector().detect(graph),
            new CentralizedAuthorizationDetector().detect(graph, deployment), graph, emptyList)

        check("the report has a section for the smell",
            report.contains("## " + CentralizedAuthorizationDetector.SMELL), true)
        check("it names the refactoring", report.contains("Use Decentralized Authorization"), true)
        check("it states the system's verdict",
            report.contains("| Authorization of the system | centralized at the edge |"), true)
        check("it counts the trusting services", report.contains("| Services trusting the edge alone | 1 |"), true)
        check("and the checking ones", report.contains("| Services checking requests themselves | 2 |"), true)
        check("and the edges", report.contains("| Edge nodes enforcing authorization | 1 of 1 |"), true)
        check("it says what has to change", report.contains("`authorization:system`"), true)
        check("it names the trusting service", report.contains("| Gateway | Trusting |"), true)
        check("and says how many smells it judged", report.contains("Four smells are judged"), true)
        val clean = new SmellReport().write(
            new NonSecuredCommunicationDetector().detect(graph),
            new CredentialResult, new AccessResult, new ExposureResult, new AuthenticationResult,
            judgeAuthorization("/authorization.services", "/authorization-none.operation"), graph, emptyList)
        check("a system with no enforcing edge says so",
            clean.contains("| Authorization of the system | not applicable, no edge enforces |"), true)
        check("and lists the trusting service apart", clean.contains("### Checking nothing themselves"), true)
        check("and has no cause", clean.contains("`authorization:system`"), false)
    }

    private def static void theAuthorizationFindingBecomesOneRequestForTheSystem() {
        val requests = RefactoringRequests.ofAuthorization(
            judgeAuthorization("/authorization.services", "/authorization.operation"),
            "/tmp/system", "lemma-smell-refactoring:resolve-centralized-authorization")
        check("one request for the system", requests.size, 1)
        check("for the one cause", requests.head.rootCauseId, "authorization:system")
        check("valid on its own", requests.head.valid, true)
        check("and knows it is about authorization", requests.head.forAuthorization, true)
        check("a system with no enforcing edge yields none",
            RefactoringRequests.ofAuthorization(
                judgeAuthorization("/authorization.services", "/authorization-none.operation"),
                "/tmp/system", "x").empty, true)
        check("and the record names the cause",
            ProposalRecord.folderName(requests.head).contains("authorization-system"), true)
    }

    private def static void theAuthorizationPromptNamesTheEdgeAndTheServices() {
        val request = RefactoringRequests.ofAuthorization(
            judgeAuthorization("/authorization.services", "/authorization.operation"),
            "/tmp/system", "lemma-smell-refactoring:resolve-centralized-authorization").head
        val prompt = PromptBuilder.request(request)
        val constraints = PromptBuilder.constraints(request)
        check("the prompt names the skill", prompt.contains("resolve-centralized-authorization"), true)
        check("and the smell", prompt.contains(AuthorizationVerdict.SMELL), true)
        check("and the edge", prompt.contains("- Gateway"), true)
        check("and the trusting service", prompt.contains("- Trusting"), true)
        check("and the services that stay", prompt.contains("- Checking") && prompt.contains("- Introspecting"), true)
        check("the constraints keep the edge's check", constraints.contains("Never remove the edge's check"), true)
        check("and forbid weakening a rule", constraints.contains("Never weaken a per-operation rule"), true)
        check("and copying a key", constraints.contains("Never copy a private key"), true)
        check("and demand probes past the edge", constraints.contains("past the edge"), true)
        check("they are not the §3.7 constraints", constraints == PromptBuilder.constraints, false)
    }

    private def static void anAuthorizationProposalIsRecordedAsItsOwnSmell() {
        val request = RefactoringRequests.ofAuthorization(
            judgeAuthorization("/authorization.services", "/authorization.operation"),
            "/tmp/system", "lemma-smell-refactoring:resolve-centralized-authorization").head
        val folder = Files.createTempDirectory("lemma-authorization-record")
        val proposal = new de.fhdo.lemma.servicedsl.smells.refactoring.Proposal
        proposal.patch = "diff --git a/x b/x\n"
        val written = ProposalRecord.write(folder, request, proposal, "skill text")
        val recorded = RecordedProposal.at(written)

        check("the record names the smell", recorded.smell, AuthorizationVerdict.SMELL)
        check("and knows it is about authorization", recorded.forAuthorization, true)
        check("not about authentication", recorded.forAuthentication, false)
        check("the commit message cites §3.10",
            recorded.commitMessage.contains("§3.10, " + AuthorizationVerdict.SMELL), true)
        check("and its subject carries a verb",
            recorded.commitMessage.startsWith("Decentralize the authorization enforcement of the system\n"), true)
        val model = Files.readString(written.resolve("model.txt"))
        check("the record states who trusts the edge", model.contains("trusting      Trusting"), true)
        check("and the edge", model.contains("edge          Gateway"), true)
    }
}
