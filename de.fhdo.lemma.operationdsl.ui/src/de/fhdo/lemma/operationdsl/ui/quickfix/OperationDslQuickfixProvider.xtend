package de.fhdo.lemma.operationdsl.ui.quickfix

import de.fhdo.lemma.operation.ImportedOperationAspect
import de.fhdo.lemma.operation.OperationNode
import de.fhdo.lemma.servicedsl.smells.refactoring.RefactoringRequest
import de.fhdo.lemma.servicedsl.smells.validation.HardcodedSecretsValidator
import de.fhdo.lemma.servicedsl.smells.validation.PubliclyAccessibleValidator
import de.fhdo.lemma.servicedsl.smells.validation.CentralizedAuthorizationValidator
import de.fhdo.lemma.ui.quickfix.ProposeRefactoringJob
import de.fhdo.lemma.ui.quickfix.ServiceDslQuickfixProvider
import de.fhdo.lemma.ui.quickfix.SmellRefactoringPreferences
import org.eclipse.jface.window.Window
import org.eclipse.xtext.ui.editor.quickfix.Fix
import org.eclipse.xtext.ui.editor.quickfix.IssueResolutionAcceptor
import org.eclipse.xtext.validation.Issue

/**
 * Quickfixes of the Operation DSL.
 *
 * Extends the Service DSL's, as it always has, so the §3.7 fix is inherited;
 * the one of its own is for §3.6, whose facts sit on the nodes of the
 * operation model.
 *
 * ## The hardcoded-secrets fix
 *
 * The same shape as the mutual-TLS one: nothing is applied, an AI writes a
 * patch in a throwaway worktree and the patch is recorded for review. One
 * difference, and it is why there is a dialog: §3.6's refactoring, *Encrypt
 * Secrets at Rest*, has several mechanisms that satisfy it to different
 * degrees and add different amounts of infrastructure - a gitignored .env,
 * SOPS-encrypted files, Docker secrets read by configtree, a Vault. The
 * paper does not choose and the toolchain must not, so the user does, before
 * anything is proposed, and the choice travels in the request and into the
 * record. The same dialog asks which store to move: the warning clicked
 * preselects its cause, but every credential cause of the open models is
 * offered, because one proposal handles one store and the user decides the
 * order.
 *
 * @author <a href="mailto:philip.wizenty@fh-dortmund.de">Philip Wizenty</a>
 */
class OperationDslQuickfixProvider extends ServiceDslQuickfixProvider {
    static val SECRETS_SKILL = "lemma-smell-refactoring:resolve-hardcoded-secrets"
    static val EXPOSURE_SKILL = "lemma-smell-refactoring:resolve-publicly-accessible-microservices"
    static val AUTHORIZATION_SKILL = "lemma-smell-refactoring:resolve-centralized-authorization"

    /**
     * Propose moving every credential of the warned store out of the
     * repository.
     */
    @Fix(HardcodedSecretsValidator.HARDCODED_SECRET)
    def void proposeSecretStore(Issue issue, IssueResolutionAcceptor acceptor) {
        val causeLabel = issue.dataAt(HardcodedSecretsValidator.DATA_ROOT_CAUSE_LABEL)
            ?: "these credentials"
        val causeId = issue.dataAt(HardcodedSecretsValidator.DATA_ROOT_CAUSE_ID)
        if (causeId === null) {
            return
        }

        acceptor.accept(issue,
            '''Move «causeLabel» out of the repository (AI — review required)''',
            '''Asks which credentials to move - this store is preselected - and where
the values should rest, then asks an AI to write a patch that moves every
credential of the chosen store out of the repository on every node that ships
it. Nothing is applied: the patch is produced in a throwaway worktree and
written to disk for you to review.''',
            null,
            [ element, context |
                val aspect = if (element instanceof ImportedOperationAspect) element else null
                val sourceRoot = SmellRefactoringPreferences.sourceRoot
                if (sourceRoot.nullOrEmpty) {
                    askForTheSourceRoot
                    return
                }

                val causes = CredentialFindings.causes(aspect)
                if (causes.empty) {
                    throw new IllegalStateException(
                        "The credential this warning marks could not be read back from the model.")
                }

                // The two decisions the toolchain does not make: which store
                // moves, and where its values go. Asked before anything runs,
                // and cancel means nothing runs.
                val shell = org.eclipse.ui.PlatformUI.workbench?.activeWorkbenchWindow?.shell
                val dialog = new SecretMechanismDialog(shell, causes, causeId)
                if (dialog.open != Window.OK) {
                    return
                }
                val cause = dialog.chosenCause

                val request = new RefactoringRequest
                request.rootCauseId = cause.id
                request.rootCauseLabel = cause.label
                request.sourceRoot = sourceRoot
                request.skill = SECRETS_SKILL
                request.cliCommand = SmellRefactoringPreferences.cliCommand
                request.mechanism = dialog.chosen.id
                request.credentials.addAll(cause.findings)
                request.otherCauses.addAll(causes.filter[it !== cause].map[label])
                // Off the UI thread: a proposal takes minutes.
                new ProposeRefactoringJob(request,
                    SmellRefactoringPreferences.recordRoot).schedule
            ])
    }

    /**
     * Propose routing every node reachable from outside through a gateway.
     *
     * One proposal for the whole deployment rather than one per node: the
     * refactoring is one architectural change, and unpublishing a backend
     * only works when whatever reached it from outside now reaches it
     * through the gateway. The one decision the toolchain does not make is
     * asked first: which of the reported nodes are to stay reachable from
     * the host, on the loopback interface alone.
     */
    @Fix(PubliclyAccessibleValidator.PUBLICLY_ACCESSIBLE)
    def void proposeGateway(Issue issue, IssueResolutionAcceptor acceptor) {
        val causeLabel = issue.dataAt(PubliclyAccessibleValidator.DATA_ROOT_CAUSE_LABEL)
            ?: "the published ports of this node"
        val causeId = issue.dataAt(PubliclyAccessibleValidator.DATA_ROOT_CAUSE_ID)
        if (causeId === null) {
            return
        }

        acceptor.accept(issue,
            '''Propose routing the deployment's published ports through a gateway, starting with «causeLabel» (AI — review required)''',
            '''Lists every node of the deployment that is reachable from outside and
asks which are to stay reachable from the host, then asks an AI to write a
patch that routes everything else through the deployment's gateway - adding
one where there is none - and unpublishes the rest. Nothing is applied: the
patch is produced in a throwaway worktree and written to disk for you to
review.''',
            null,
            [ element, context |
                val aspect = if (element instanceof ImportedOperationAspect) element else null
                val sourceRoot = SmellRefactoringPreferences.sourceRoot
                if (sourceRoot.nullOrEmpty) {
                    askForTheSourceRoot
                    return
                }

                val findings = ExposureFindings.of(aspect)
                if (findings.empty) {
                    throw new IllegalStateException(
                        "The node this warning marks could not be read back from the model.")
                }

                val shell = org.eclipse.ui.PlatformUI.workbench?.activeWorkbenchWindow?.shell
                val dialog = new PublishedNodesDialog(shell, findings)
                if (dialog.open != Window.OK) {
                    return
                }

                val request = new RefactoringRequest
                request.rootCauseId = findings.head.rootCauseId ?: causeId
                request.rootCauseLabel = findings.head.rootCauseLabel ?: causeLabel
                request.sourceRoot = sourceRoot
                request.skill = EXPOSURE_SKILL
                request.cliCommand = SmellRefactoringPreferences.cliCommand
                request.exposure.addAll(findings)
                request.keepOnHost.addAll(dialog.chosen)
                new ProposeRefactoringJob(request,
                    SmellRefactoringPreferences.recordRoot).schedule
            ])
    }

    /**
     * Propose putting the check the edge performs into every service that
     * trusts it alone.
     *
     * One proposal for the whole system: the services have to verify what
     * the edge already validates, and the edge keeps its check as a first
     * line. No dialog: the facts say which services trust the edge.
     */
    @Fix(CentralizedAuthorizationValidator.CENTRALIZED_AUTHORIZATION)
    def void proposeDecentralizedAuthorization(Issue issue, IssueResolutionAcceptor acceptor) {
        val causeLabel = issue.dataAt(CentralizedAuthorizationValidator.DATA_ROOT_CAUSE_LABEL)
            ?: "the authorization enforcement of the system"
        val causeId = issue.dataAt(CentralizedAuthorizationValidator.DATA_ROOT_CAUSE_ID)
        if (causeId === null) {
            return
        }

        acceptor.accept(issue,
            '''Propose decentralizing «causeLabel» (AI — review required)''',
            '''Asks an AI to write a patch that makes every service behind this edge verify the
request itself - the token or key the edge already validates - instead of trusting the
edge on its identity. One patch for the whole system; the edge keeps its check. Nothing
is applied: the patch is produced in a throwaway worktree and written to disk for you to
review.''',
            null,
            [ element, context |
                val aspect = if (element instanceof ImportedOperationAspect) element else null
                val sourceRoot = SmellRefactoringPreferences.sourceRoot
                if (sourceRoot.nullOrEmpty) {
                    askForTheSourceRoot
                    return
                }

                val findings = AuthorizationCauseFindings.of(aspect)
                if (findings.empty) {
                    throw new IllegalStateException(
                        "The system this warning is about could not be read back from the loaded models.")
                }

                val request = new RefactoringRequest
                request.rootCauseId = causeId
                request.rootCauseLabel = causeLabel
                request.sourceRoot = sourceRoot
                request.skill = AUTHORIZATION_SKILL
                request.cliCommand = SmellRefactoringPreferences.cliCommand
                request.authorization.addAll(findings)

                new ProposeRefactoringJob(request,
                    SmellRefactoringPreferences.recordRoot).schedule
            ])
    }
}
