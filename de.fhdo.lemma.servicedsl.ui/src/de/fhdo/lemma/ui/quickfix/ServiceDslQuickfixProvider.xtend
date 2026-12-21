package de.fhdo.lemma.ui.quickfix

import de.fhdo.lemma.service.ImportedServiceAspect
import de.fhdo.lemma.service.Microservice
import de.fhdo.lemma.service.Operation
import de.fhdo.lemma.servicedsl.smells.refactoring.RefactoringRequest
import de.fhdo.lemma.servicedsl.smells.validation.InsufficientAccessControlValidator
import de.fhdo.lemma.servicedsl.smells.validation.UnauthenticatedTrafficValidator
import de.fhdo.lemma.servicedsl.smells.validation.NonSecuredCommunicationValidator
import org.eclipse.jface.window.Window
import org.eclipse.xtext.ui.editor.quickfix.DefaultQuickfixProvider
import org.eclipse.xtext.ui.editor.quickfix.Fix
import org.eclipse.xtext.ui.editor.quickfix.IssueResolutionAcceptor
import org.eclipse.xtext.validation.Issue

/**
 * Custom quickfixes for service models.
 *
 * See https://www.eclipse.org/Xtext/documentation/310_eclipse_support.html#quick-fixes
 */
class ServiceDslQuickfixProvider extends DefaultQuickfixProvider {
    static val SKILL = "lemma-smell-refactoring:resolve-non-secured-communication"
    static val ACCESS_SKILL = "lemma-smell-refactoring:resolve-insufficient-access-control"
    static val AUTHENTICATION_SKILL = "lemma-smell-refactoring:resolve-unauthenticated-traffic"

    /**
     * Offer to propose a patch resolving a non-secured channel.
     *
     * **It proposes; it never applies.** The smell is in the system, not in the
     * model - so a fix that edited the model would only make the model stop
     * describing the system, and the next reconstruction would overwrite it
     * anyway (ADR-0010). What this produces is a patch against the sources, in
     * a throwaway worktree, which nothing applies and which is only evidence of
     * anything once the verification step has re-reconstructed and re-detected.
     *
     * The label says so: it names the AI and asks for review, because a
     * nondeterministic proposal presented as a fix would be a lie about what
     * happened.
     */
    @Fix(NonSecuredCommunicationValidator.NON_SECURED_COMMUNICATION)
    def void proposeMutualTls(Issue issue, IssueResolutionAcceptor acceptor) {
        val causeLabel = issue.dataAt(
            NonSecuredCommunicationValidator.DATA_ROOT_CAUSE_LABEL) ?: "this channel"
        val causeId = issue.dataAt(NonSecuredCommunicationValidator.DATA_ROOT_CAUSE_ID)
        if (causeId === null) {
            return
        }

        acceptor.accept(issue,
            '''Propose mutual TLS for «causeLabel» (AI — review required)''',
            '''Asks an AI to write a patch resolving this smell at both ends of every
channel «causeLabel» explains. Nothing is applied: the patch is produced in a
throwaway worktree and written to disk for you to review.''',
            null,
            [ element, context |
                val aspect = if (element instanceof ImportedServiceAspect) element else null
                val sourceRoot = SmellRefactoringPreferences.sourceRoot
                if (sourceRoot.nullOrEmpty) {
                    // Open the page rather than name a preference key. The
                    // thing that is missing cannot be guessed - a model
                    // carries no source paths - so the only useful response
                    // is to put the reader in front of the field.
                    askForTheSourceRoot
                    return
                }

                val request = new RefactoringRequest
                request.rootCauseId = causeId
                request.rootCauseLabel = causeLabel
                request.sourceRoot = sourceRoot
                request.skill = SKILL
                request.cliCommand = SmellRefactoringPreferences.cliCommand
                request.findings.addAll(CauseFindings.of(aspect, causeId))
                if (request.findings.empty) {
                    throw new IllegalStateException(
                        "The channel this warning marks could not be read back from the model.")
                }

                // Off the UI thread: a proposal takes minutes, and apply() is
                // called on it.
                new ProposeRefactoringJob(request,
                    SmellRefactoringPreferences.recordRoot).schedule
            ])
    }

    /**
     * Offer to propose a patch closing the operations a service leaves open.
     *
     * Proposes, never applies, as [[proposeMutualTls]] does. Before anything
     * runs a dialog asks which of the service's open operations are to stay
     * open - a decision the toolchain records rather than makes - and the
     * request carries the answer, every open operation of the service, and
     * the skill ``resolve-insufficient-access-control``.
     */
    @Fix(InsufficientAccessControlValidator.INSUFFICIENT_ACCESS_CONTROL)
    def void proposeAccessControl(Issue issue, IssueResolutionAcceptor acceptor) {
        val causeLabel = issue.dataAt(
            InsufficientAccessControlValidator.DATA_ROOT_CAUSE_LABEL) ?: "this service"
        val causeId = issue.dataAt(InsufficientAccessControlValidator.DATA_ROOT_CAUSE_ID)
        if (causeId === null) {
            return
        }

        acceptor.accept(issue,
            '''Propose closing the open operations behind «causeLabel» (AI — review required)''',
            '''Asks an AI to write a patch that makes the service's filter chain restrict every
operation the detection reported as open, except the ones you declare as open on
purpose. Nothing is applied: the patch is produced in a throwaway worktree and
written to disk for you to review.''',
            null,
            [ element, context |
                val operation = if (element instanceof Operation) element else null
                val sourceRoot = SmellRefactoringPreferences.sourceRoot
                if (sourceRoot.nullOrEmpty) {
                    askForTheSourceRoot
                    return
                }

                val findings = AccessCauseFindings.of(operation)
                if (findings.empty) {
                    throw new IllegalStateException(
                        "The operation this warning marks could not be read back from the model.")
                }
                val shell = org.eclipse.ui.PlatformUI.workbench?.activeWorkbenchWindow?.shell
                val dialog = new OpenOperationsDialog(shell, findings)
                if (dialog.open != Window.OK) {
                    return
                }

                val request = new RefactoringRequest
                request.rootCauseId = causeId
                request.rootCauseLabel = causeLabel
                request.sourceRoot = sourceRoot
                request.skill = ACCESS_SKILL
                request.cliCommand = SmellRefactoringPreferences.cliCommand
                request.access.addAll(findings)
                request.keepOpen.addAll(dialog.chosen)

                new ProposeRefactoringJob(request,
                    SmellRefactoringPreferences.recordRoot).schedule
            ])
    }

    /**
     * Offer to propose a patch that makes a service establish who is asking.
     *
     * Proposes, never applies, as [[proposeMutualTls]] does. No dialog: the
     * one decision the smell leaves - which paths stay open - is §3.1's
     * declared exceptions, which the facts already state. The request names
     * which half is missing and §3.7's cause for the transport half.
     */
    @Fix(UnauthenticatedTrafficValidator.UNAUTHENTICATED_TRAFFIC)
    def void proposeRequestAuthentication(Issue issue, IssueResolutionAcceptor acceptor) {
        val causeLabel = issue.dataAt(
            UnauthenticatedTrafficValidator.DATA_ROOT_CAUSE_LABEL) ?: "this service"
        val causeId = issue.dataAt(UnauthenticatedTrafficValidator.DATA_ROOT_CAUSE_ID)
        val half = issue.dataAt(UnauthenticatedTrafficValidator.DATA_MISSING_HALF) ?: "both"
        if (causeId === null) {
            return
        }

        acceptor.accept(issue,
            '''Propose authenticating every request behind «causeLabel» (AI — review required)''',
            '''Asks an AI to write a patch that makes the service establish who sent each request«
                IF half == "request"» - a check on the request, since its connectors already demand a client certificate«
                ELSEIF half == "transport"» - mutual TLS on its connectors, since the request is already checked«
                ELSE» - a check on the request and mutual TLS on its connectors«ENDIF». Nothing is applied: the
patch is produced in a throwaway worktree and written to disk for you to review.''',
            null,
            [ element, context |
                val microservice = if (element instanceof Microservice) element else null
                val sourceRoot = SmellRefactoringPreferences.sourceRoot
                if (sourceRoot.nullOrEmpty) {
                    askForTheSourceRoot
                    return
                }

                val findings = AuthenticationCauseFindings.of(microservice)
                if (findings.empty) {
                    throw new IllegalStateException(
                        "The service this warning marks could not be read back from the model.")
                }

                val request = new RefactoringRequest
                request.rootCauseId = causeId
                request.rootCauseLabel = causeLabel
                request.sourceRoot = sourceRoot
                request.skill = AUTHENTICATION_SKILL
                request.cliCommand = SmellRefactoringPreferences.cliCommand
                request.authentication.addAll(findings)

                new ProposeRefactoringJob(request,
                    SmellRefactoringPreferences.recordRoot).schedule
            ])
    }

    /**
     * Say what is missing, and offer to go and set it.
     *
     * A quickfix that throws here shows the reader a stack trace in an error
     * log they did not ask for. This explains the one thing the toolchain
     * genuinely cannot work out for itself and opens the page that fixes it.
     */
    protected def void askForTheSourceRoot() {
        val shell = org.eclipse.ui.PlatformUI.workbench?.activeWorkbenchWindow?.shell
        val open = org.eclipse.jface.dialogs.MessageDialog.openQuestion(shell,
            "Security Smell Refactoring",
            '''No source root is configured, so there is nowhere to propose a patch.

A reconstructed model carries no source paths - they are absolute, and a
generated model has to be identical on every machine - so the toolchain cannot
tell which checkout these models came from.

Set it now?''')
        if (open && shell !== null) {
            org.eclipse.ui.dialogs.PreferencesUtil.createPreferenceDialogOn(shell,
                SmellRefactoringPreferencePage.ID, null, null).open
        }
    }

    protected def String dataAt(Issue issue, int index) {
        val data = issue.data
        return if (data !== null && data.length > index) data.get(index) else null
    }
}
