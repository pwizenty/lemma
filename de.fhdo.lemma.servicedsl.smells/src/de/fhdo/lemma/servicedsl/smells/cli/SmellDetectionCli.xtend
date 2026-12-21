package de.fhdo.lemma.servicedsl.smells.cli

import de.fhdo.lemma.operationdsl.diagram.OperationGraph
import de.fhdo.lemma.operationdsl.diagram.OperationModelReader
import de.fhdo.lemma.servicedsl.diagram.ServiceModelReader
import de.fhdo.lemma.servicedsl.smells.DeploymentCoverage
import de.fhdo.lemma.servicedsl.smells.CredentialResult
import de.fhdo.lemma.servicedsl.smells.DetectionResult
import de.fhdo.lemma.servicedsl.smells.HardcodedSecretsDetector
import de.fhdo.lemma.servicedsl.smells.AccessResult
import de.fhdo.lemma.servicedsl.smells.AuthenticationResult
import de.fhdo.lemma.servicedsl.smells.AuthorizationResult
import de.fhdo.lemma.servicedsl.smells.CentralizedAuthorizationDetector
import de.fhdo.lemma.servicedsl.smells.UnauthenticatedTrafficDetector
import de.fhdo.lemma.servicedsl.smells.ExposureResult
import de.fhdo.lemma.servicedsl.smells.PubliclyAccessibleDetector
import de.fhdo.lemma.servicedsl.smells.InsufficientAccessControlDetector
import de.fhdo.lemma.servicedsl.smells.NonSecuredCommunicationDetector
import de.fhdo.lemma.servicedsl.smells.SmellReport
import java.nio.charset.StandardCharsets
import java.nio.file.Files
import java.nio.file.Path
import java.nio.file.Paths
import java.util.List

/**
 * Detect security smells in LEMMA service models, from the command line.
 *
 * The second way of running the detection, beside the warning the model editor
 * shows. This one judges whole systems at once and writes a report, which is
 * what a result to keep or to cite needs; the editor's warning is what tells
 * someone editing a model that the system it belongs to has a smell.
 *
 * Needs neither a database nor a running Eclipse.
 *
 * <pre>
 * SmellDetectionCli &lt;model-or-folder&gt;… [--report &lt;file&gt;] [--quiet]
 * </pre>
 *
 * Exits 1 when a smell was found, so a script can act on it, and 2 when
 * nothing could be read at all - the difference between a system without
 * findings and a run that judged nothing.
 *
 * @author <a href="mailto:philip.wizenty@fh-dortmund.de">Philip Wizenty</a>
 */
class SmellDetectionCli {
    static val SERVICES_EXTENSION = ".services"
    static val OPERATION_EXTENSION = ".operation"
    static val DEPLOYMENT_OPTION = "--deployment"
    static val REPORT_OPTION = "--report"
    static val QUIET_OPTION = "--quiet"
    static val HELP_OPTION = "--help"

    static val EXIT_FINDINGS = 1
    static val EXIT_NOTHING_READ = 2

    def static void main(String[] args) {
        if (args.empty || args.contains(HELP_OPTION)) {
            println(usage)
            return
        }

        val models = <Path>newLinkedList
        val deploymentModels = <Path>newLinkedList
        var String reportFile = null
        var boolean quiet = false

        var int index = 0
        while (index < args.length) {
            switch (args.get(index)) {
                case REPORT_OPTION: {
                    index++
                    if (index >= args.length) {
                        System.err.println('''«REPORT_OPTION» needs a file.''')
                        System.exit(EXIT_NOTHING_READ)
                    }
                    reportFile = args.get(index)
                }
                case DEPLOYMENT_OPTION: {
                    index++
                    if (index >= args.length) {
                        System.err.println('''«DEPLOYMENT_OPTION» needs a model or folder.''')
                        System.exit(EXIT_NOTHING_READ)
                    }
                    deploymentModels.addAll(modelsAt(args.get(index), OPERATION_EXTENSION))
                }
                case QUIET_OPTION:
                    quiet = true
                default: {
                    models.addAll(modelsAt(args.get(index), SERVICES_EXTENSION))
                    // A folder given for the service models may hold the
                    // operation model beside them, as the reconstruction
                    // writes both; a file given is a service model only.
                    if (Files.isDirectory(Paths.get(args.get(index)))) {
                        deploymentModels.addAll(modelsAt(args.get(index), OPERATION_EXTENSION))
                    }
                }
            }
            index++
        }

        if (models.empty) {
            System.err.println("No .services model was found at the given paths.")
            System.exit(EXIT_NOTHING_READ)
        }

        val graph = new ServiceModelReader().read(models)
        val result = new NonSecuredCommunicationDetector().detect(graph)

        // The deployment: the input of the second smell, whose facts sit on
        // the nodes, and what says where the first smell's view ends. An
        // operation model is not always reconstructed, and a run without one
        // judges no credential and says so in the report.
        var OperationGraph deployment = null
        var List<String> unmodelled = emptyList
        if (!deploymentModels.empty) {
            deployment = new OperationModelReader().read(deploymentModels)
            unmodelled = DeploymentCoverage.potentialUnmodelledClients(deployment, graph)
        }
        val credentials = new HardcodedSecretsDetector().detect(deployment)
        val access = new InsufficientAccessControlDetector().detect(graph)
        // The exposure facts sit on the same nodes as the credential facts.
        val exposure = new PubliclyAccessibleDetector().detect(deployment)
        // The request-authentication facts sit on the services, beside the
        // connectors the channel rule read.
        val authentication = new UnauthenticatedTrafficDetector().detect(graph)
        // Where the decisions are taken, over the whole system.
        val authorization = new CentralizedAuthorizationDetector().detect(graph, deployment)

        if (reportFile !== null) {
            val report = new SmellReport().write(result, credentials, access, exposure,
                authentication, authorization, graph, unmodelled)
            Files.write(Paths.get(reportFile), report.getBytes(StandardCharsets.UTF_8))
            println('''Report written to «reportFile».''')
        }
        if (!quiet) {
            print(summary(result, credentials, access, exposure, authentication, authorization,
                models.size))
            if (!unmodelled.empty) {
                println('''
                «unmodelled.size» deployment node(s) deploy no reconstructed microservice, so no channel of theirs was judged:''')
                unmodelled.forEach[println('''    «it»''')]
            }
        }

        if (graph.empty) {
            System.exit(EXIT_NOTHING_READ)
        }
        if (!result.findings.empty || !credentials.findings.empty || !access.findings.empty
            || !exposure.findings.empty || !authentication.findings.empty
            || !authorization.findings.empty) {
            System.exit(EXIT_FINDINGS)
        }
    }

    /**
     * The models at one path: the file itself, or every model whose name ends
     * with this suffix below a folder.
     */
    private def static List<Path> modelsAt(String path, String suffix) {
        val start = Paths.get(path)
        if (!Files.exists(start)) {
            System.err.println('''No such file or folder: «path»''')
            return emptyList
        }
        if (Files.isRegularFile(start)) {
            return #[start]
        }
        val found = <Path>newLinkedList
        val stream = Files.walk(start)
        try {
            stream.filter[Files.isRegularFile(it)]
                .filter[fileName.toString.endsWith(suffix)]
                .forEach[found.add(it)]
        } finally {
            stream.close
        }
        // Sorted, so two runs over the same folder report in the same order.
        return found.sort
    }

    /**
     * What a reader needs on the terminal: the findings, and how much was not
     * decided.
     */
    private def static String summary(DetectionResult result,
        CredentialResult credentials, AccessResult access, ExposureResult exposure,
        AuthenticationResult authentication, AuthorizationResult authorization, int models) {
        return '''
        «models» model(s) read.

        «NonSecuredCommunicationDetector.SMELL»
        «NonSecuredCommunicationDetector.REFERENCE»

        «result.findings.size» finding(s), «result.secured.size» channel(s) judged protected, «
            result.notMutual.size» encrypted but not mutually authenticated, «
            result.undecided.size» not decidable from the models.
        «FOR finding : result.findings»
            «finding.caller» -> «finding.callee» («finding.channel»)
                «finding.reason»
        «ENDFOR»

        «HardcodedSecretsDetector.SMELL»
        «HardcodedSecretsDetector.REFERENCE»

        «credentials.findings.size» finding(s) on «credentials.nodesAffected» node(s), «
            credentials.referenced.size» referenced from the environment, «
            credentials.undecided.size» not decidable, «
            credentials.unexamined.size» node(s) with no credential fact.
        «FOR finding : credentials.findings»
            «finding.node»: «finding.property» («finding.kind»)
        «ENDFOR»
        «IF !credentials.problems.empty»
            «FOR problem : credentials.problems»
                «problem»
            «ENDFOR»
        «ENDIF»

        «InsufficientAccessControlDetector.SMELL»
        «InsufficientAccessControlDetector.REFERENCE»

        «access.findings.size» finding(s) on «access.servicesAffected» service(s), «
            access.guarded.size» operation(s) judged guarded, «
            access.declaredOpen.size» open on purpose, «
            access.undecided.size» not decidable, «
            access.unexamined.size» service(s) with no access-control fact.
        «FOR finding : access.findings»
            «finding.service».«finding.anInterface».«finding.operation» («finding.verb ?: "any"» «finding.path ?: "-"»)
                «finding.reason»
        «ENDFOR»

        «PubliclyAccessibleDetector.SMELL»
        «PubliclyAccessibleDetector.REFERENCE»

        «exposure.findings.size» finding(s), «
            exposure.byRole.size» node(s) reachable from outside by role, «
            exposure.loopback.size» from the host alone, «
            exposure.internal.size» publishing nothing, «
            exposure.undecided.size» not decidable, «
            exposure.unexamined.size» node(s) with no exposure fact.
        «FOR finding : exposure.findings»
            «finding.node» («finding.role»): «finding.ports.join(", ")»
                «finding.reason»
        «ENDFOR»
        «IF !exposure.problems.empty»
            «FOR problem : exposure.problems»
                «problem»
            «ENDFOR»
        «ENDIF»

        «UnauthenticatedTrafficDetector.SMELL»
        «UnauthenticatedTrafficDetector.REFERENCE»

        «authentication.findings.size» finding(s): «
            authentication.neither.size» with neither half, «
            authentication.transportOnly.size» mutual TLS without a request check, «
            authentication.requestOnly.size» a request check over an unauthenticated transport, «
            authentication.userFacing.size» called by no service and checking nothing; «
            authentication.authenticated.size» service(s) judged authenticated, «
            authentication.undecided.size» not decidable, «
            authentication.unexamined.size» with no authentication fact, «
            authentication.mismatches.size» caller(s) not sending what the callee demands.
        «FOR finding : authentication.findings»
            «finding.service» (missing: «finding.missingHalf»)
                «finding.reason»
        «ENDFOR»

        «CentralizedAuthorizationDetector.SMELL»
        «CentralizedAuthorizationDetector.REFERENCE»

        The system's authorization is «authorization.outcomeWord»: «
            authorization.enforcingEdges.size» of «authorization.edges.size» edge node(s) enforcing, «
            authorization.checking.size» service(s) checking themselves, «
            authorization.trusting.size» checking nothing, «
            authorization.unexamined.size» with no authorization fact.
        «FOR finding : authorization.findings»
            «finding.rootCauseId»: «finding.trusting.join(", ")» trust «finding.enforcingEdges.join(", ")» alone
                «finding.reason»
        «ENDFOR»
        «IF !result.undecided.empty»

            Not decidable:
            «FOR entry : result.undecided»
                «entry»
            «ENDFOR»
        «ENDIF»
        «IF !result.problems.empty»

            Problems:
            «FOR problem : result.problems»
                «problem»
            «ENDFOR»
        «ENDIF»
        '''.toString
    }

    private def static String usage() {
        return '''
        Detect security smells in LEMMA service and operation models.

        Four smells of Ponce et al. (2022) are judged in one run:
        §3.7 Non-Secured Service-to-Service Communications and §3.1
        Insufficient access control, from the service models, and §3.6
        Hardcoded secrets and §3.2 Publicly accessible microservices, from
        the nodes of the operation model. All read the same models.

        Usage:
          SmellDetectionCli <model-or-folder>… [options]

        Arguments:
          <model-or-folder>   A .services model, or a folder to search for them.
                              Every model the given ones import is read as well,
                              because a finding is about a pair of services.

        Options:
          «DEPLOYMENT_OPTION» <path> An operation model, or a folder of them. Their
                              nodes are compared against the service models,
                              and a node deploying no reconstructed
                              microservice is reported as a potential
                              unmodelled client - not as a finding
          «REPORT_OPTION» <file>     Write the full report, with the evidence of
                              each finding, as Markdown
          «QUIET_OPTION»             Write nothing to the terminal
          «HELP_OPTION»              Print this text

        Exit status:
          0   nothing found
          «EXIT_FINDINGS»   at least one finding
          «EXIT_NOTHING_READ»   no model could be read, which is not the same as
              nothing found
        '''.toString
    }
}
