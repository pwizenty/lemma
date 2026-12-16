package de.fhdo.lemma.ui.quickfix

import de.fhdo.lemma.service.Microservice
import de.fhdo.lemma.service.Operation
import de.fhdo.lemma.servicedsl.smells.AccessFinding
import de.fhdo.lemma.servicedsl.smells.validation.AccessJudgement
import de.fhdo.lemma.servicedsl.smells.validation.RootCause
import java.util.List
import org.eclipse.emf.ecore.EObject

/**
 * Every open operation of the service the clicked operation belongs to.
 *
 * A warning marks one operation, but a refactoring acts on a cause: the
 * service's filter chain, which is one piece of work however many of its
 * doors are open. So the fix collects every operation of the service that
 * [[AccessJudgement]] judges open - the same walk the validator warned
 * from - with the clicked one first.
 *
 * Unlike the channel and the credential fix, a cause here never spans
 * models: the chain and the operations it guards are declared in one
 * microservice, in one file.
 *
 * @author <a href="mailto:philip.wizenty@fh-dortmund.de">Philip Wizenty</a>
 */
class AccessCauseFindings {
    /**
     * The findings of the cause this operation belongs to, the clicked one
     * first. Empty where the operation belongs to no microservice or the
     * service carries no chain fact.
     */
    static def List<AccessFinding> of(Operation clicked) {
        val findings = <AccessFinding>newLinkedList
        val microservice = clicked?.owningMicroservice
        if (microservice === null) {
            return findings
        }
        val service = AccessJudgement.simpleName(microservice)
        val cause = RootCause.ofAccess(service)
        for (judged : AccessJudgement.of(microservice)) {
            if (judged.verdict.smell) {
                val finding = new AccessFinding(service, judged.interfaceName,
                    judged.operation.name)
                finding.path = judged.path
                finding.verb = judged.verb
                finding.reason = judged.verdict.reason
                finding.rootCauseId = cause.id
                finding.rootCauseLabel = cause.label
                finding.evidence.addAll(judged.evidence)
                if (judged.operation === clicked) {
                    findings.add(0, finding)
                } else {
                    findings.add(finding)
                }
            }
        }
        return findings
    }

    private static def Microservice owningMicroservice(EObject object) {
        var EObject container = object
        while (container !== null) {
            if (container instanceof Microservice) {
                return container
            }
            container = container.eContainer
        }
        return null
    }
}
