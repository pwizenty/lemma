package de.fhdo.lemma.servicedsl.smells.validation

import de.fhdo.lemma.service.Microservice
import de.fhdo.lemma.service.ServicePackage
import org.eclipse.xtext.validation.AbstractDeclarativeValidator
import org.eclipse.xtext.validation.Check
import org.eclipse.xtext.validation.EValidatorRegistrar

/**
 * The §3.8 detection as a warning in the service model editor, composed into
 * the Service DSL's validator beside [[NonSecuredCommunicationValidator]] and
 * [[InsufficientAccessControlValidator]].
 *
 * One warning per service whose request authentication is a finding, on the
 * microservice's name, so the reader lands on the service and the quickfix
 * has the cause. The judgement is [[AuthenticationJudgement]]'s, which is
 * [[AuthenticationVerdict]]'s, which is the detector's: the editor and the
 * command line cannot disagree.
 *
 * @author <a href="mailto:philip.wizenty@fh-dortmund.de">Philip Wizenty</a>
 */
class UnauthenticatedTrafficValidator extends AbstractDeclarativeValidator {
    public static val UNAUTHENTICATED_TRAFFIC =
        "de.fhdo.lemma.servicedsl.smells.validation.unauthenticatedTraffic"

    public static val DATA_MISSING_HALF = 0
    public static val DATA_ROOT_CAUSE_ID = 1
    public static val DATA_ROOT_CAUSE_LABEL = 2

    override register(EValidatorRegistrar registrar) {
        // Deliberately empty, as Xtext requires of a composed validator.
    }

    @Check
    def void checkUnauthenticatedTraffic(Microservice microservice) {
        val judged = AuthenticationJudgement.of(microservice)
        if (judged === null || !judged.verdict.smell) {
            return
        }
        val cause = RootCause.ofAuthentication(judged.service)
        warning(
            '''«AuthenticationVerdict.SMELL» («AuthenticationVerdict.REFERENCE»): «judged.service» accepts requests without establishing who sent them - «
                judged.verdict.reason». Suggested refactoring: «AuthenticationVerdict.REFACTORING» - «cause.label» needs the «
                judged.verdict.missingHalf» half.''',
            microservice,
            ServicePackage.Literals.MICROSERVICE__NAME,
            UNAUTHENTICATED_TRAFFIC,
            judged.verdict.missingHalf, cause.id, cause.label
        )
    }
}
