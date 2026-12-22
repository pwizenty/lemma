package de.fhdo.lemma.operationdsl.ui.quickfix

import de.fhdo.lemma.operation.ImportedOperationAspect
import de.fhdo.lemma.operation.OperationNode
import de.fhdo.lemma.servicedsl.smells.AuthorizationFinding
import de.fhdo.lemma.servicedsl.smells.validation.AuthorizationJudgement
import de.fhdo.lemma.servicedsl.smells.validation.RootCause
import java.util.List
import org.eclipse.emf.ecore.EObject

/**
 * The §3.10 finding behind a warning on an edge node's ``EdgeAuthorization``
 * aspect, read back from the models the editor holds: the edges that
 * enforce, the services that trust them alone, the ones that check
 * themselves, and the evidence as written - the counterpart of
 * [[ExposureFindings]], over the whole system.
 *
 * @author <a href="mailto:philip.wizenty@fh-dortmund.de">Philip Wizenty</a>
 */
class AuthorizationCauseFindings {
    static def List<AuthorizationFinding> of(ImportedOperationAspect clicked) {
        val findings = <AuthorizationFinding>newLinkedList
        val node = clicked?.owningNode
        val judged = AuthorizationJudgement.of(node)
        if (judged === null || !judged.verdict.smell) {
            return findings
        }
        val cause = RootCause.ofAuthorization
        val finding = new AuthorizationFinding
        finding.enforcingEdges.addAll(judged.verdict.enforcingEdges)
        finding.trusting.addAll(judged.verdict.trusting)
        finding.checking.addAll(judged.verdict.checking)
        finding.reason = judged.verdict.reason
        finding.rootCauseId = cause.id
        finding.rootCauseLabel = cause.label
        finding.evidence.addAll(judged.evidence)
        findings.add(finding)
        return findings
    }

    private static def OperationNode owningNode(EObject object) {
        var EObject container = object
        while (container !== null) {
            if (container instanceof OperationNode) {
                return container
            }
            container = container.eContainer
        }
        return null
    }
}
