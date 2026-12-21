package de.fhdo.lemma.ui.quickfix

import de.fhdo.lemma.service.Microservice
import de.fhdo.lemma.servicedsl.smells.AuthenticationFinding
import de.fhdo.lemma.servicedsl.smells.validation.AuthenticationJudgement
import de.fhdo.lemma.servicedsl.smells.validation.RootCause
import java.util.List

/**
 * The §3.8 finding behind a warning in the editor, read back from the model
 * the editor holds, so the quickfix sends the proposer what the command line
 * would: one service, its mechanisms, what its connectors demand, and the
 * evidence as written - the counterpart of [[AccessCauseFindings]].
 *
 * @author <a href="mailto:philip.wizenty@fh-dortmund.de">Philip Wizenty</a>
 */
class AuthenticationCauseFindings {
    static def List<AuthenticationFinding> of(Microservice microservice) {
        val findings = <AuthenticationFinding>newLinkedList
        val judged = AuthenticationJudgement.of(microservice)
        if (judged === null || !judged.verdict.smell) {
            return findings
        }
        val cause = RootCause.ofAuthentication(judged.service)
        val finding = new AuthenticationFinding(judged.service)
        finding.mechanisms.addAll(judged.mechanisms.filterNull)
        finding.clientAuth = judged.clientAuth
        finding.calledByServices = AuthenticationJudgement.calledByServices(microservice, judged.service)
        finding.missingHalf = judged.verdict.missingHalf
        finding.reason = judged.verdict.reason
        finding.rootCauseId = cause.id
        finding.rootCauseLabel = cause.label
        finding.transportCauseId = RootCause.ofCall(judged.service).id
        finding.evidence.addAll(judged.evidence)
        findings.add(finding)
        return findings
    }
}
