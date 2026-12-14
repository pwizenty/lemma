package de.fhdo.lemma.operationdsl.ui.quickfix

import de.fhdo.lemma.operation.ImportedOperationAspect
import de.fhdo.lemma.servicedsl.smells.refactoring.RefactoringRequest
import de.fhdo.lemma.servicedsl.smells.validation.HardcodedSecretsValidator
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
 * record.
 *
 * @author <a href="mailto:philip.wizenty@fh-dortmund.de">Philip Wizenty</a>
 */
class OperationDslQuickfixProvider extends ServiceDslQuickfixProvider {
    static val SECRETS_SKILL = "lemma-smell-refactoring:resolve-hardcoded-secrets"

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
            '''Asks where the values should rest, then asks an AI to write a patch
that moves every credential of this store out of the repository on every node
that ships it. Nothing is applied: the patch is produced in a throwaway
worktree and written to disk for you to review.''',
            null,
            [ element, context |
                val aspect = if (element instanceof ImportedOperationAspect) element else null
                val sourceRoot = SmellRefactoringPreferences.sourceRoot
                if (sourceRoot.nullOrEmpty) {
                    askForTheSourceRoot
                    return
                }

                // The one decision the toolchain does not make: where the
                // values go. Asked before anything runs, and cancel means
                // nothing runs.
                val shell = org.eclipse.ui.PlatformUI.workbench?.activeWorkbenchWindow?.shell
                val dialog = new SecretMechanismDialog(shell, causeLabel)
                if (dialog.open != Window.OK) {
                    return
                }

                val request = new RefactoringRequest
                request.rootCauseId = causeId
                request.rootCauseLabel = causeLabel
                request.sourceRoot = sourceRoot
                request.skill = SECRETS_SKILL
                request.cliCommand = SmellRefactoringPreferences.cliCommand
                request.mechanism = dialog.chosen.id
                request.credentials.addAll(CredentialFindings.of(aspect, causeId))
                request.otherCauses.addAll(CredentialFindings.otherCauses(aspect, causeId))
                if (request.credentials.empty) {
                    throw new IllegalStateException(
                        "The credential this warning marks could not be read back from the model.")
                }
                // Off the UI thread: a proposal takes minutes.
                new ProposeRefactoringJob(request,
                    SmellRefactoringPreferences.recordRoot).schedule
            ])
    }
}
