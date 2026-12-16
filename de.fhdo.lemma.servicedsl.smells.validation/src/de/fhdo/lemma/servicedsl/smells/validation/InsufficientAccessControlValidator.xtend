package de.fhdo.lemma.servicedsl.smells.validation

import de.fhdo.lemma.service.Microservice
import de.fhdo.lemma.service.ServicePackage
import org.eclipse.xtext.validation.AbstractDeclarativeValidator
import org.eclipse.xtext.validation.Check
import org.eclipse.xtext.validation.EValidatorRegistrar

/**
 * Warns in the service model editor on every operation anyone who reaches
 * the service may invoke.
 *
 * The editor's half of the detection of **Insufficient access control**,
 * §3.1 of Ponce et al. (2022); the command line's half is
 * ``InsufficientAccessControlDetector`` in ``de.fhdo.lemma.servicedsl.smells``.
 * Both decide with [[AccessVerdict]], so the two agree by construction rather
 * than by review; the walk over the model is [[AccessJudgement]], which the
 * quickfix shares.
 *
 * ## Why a warning on the operation
 *
 * The smell is about one operation's door, and the facts that decide it sit
 * in two places of the same file: the ``AccessRule`` and
 * ``SecurityFilterChain`` aspects on the microservice, and the
 * ``PreAuthorize`` aspect and the endpoint on the operation. The operation is
 * where a reader can act, and a service with twelve open operations shows
 * twelve warnings a quickfix can tell apart - all of one cause, the service's
 * chain. A warning rather than an error, because the model is not wrong: the
 * architecture has a risk, and Ponce et al. do not rank their smells.
 *
 * Composed into the Service DSL's validator beside
 * [[NonSecuredCommunicationValidator]], which is the one line this needs of
 * that bundle. This bundle requires only the metamodels, so nothing cycles.
 *
 * @author <a href="mailto:philip.wizenty@fh-dortmund.de">Philip Wizenty</a>
 */
class InsufficientAccessControlValidator extends AbstractDeclarativeValidator {
    /**
     * The issue code a quickfix binds to, qualified with the bundle so it
     * cannot collide with a code added elsewhere later.
     */
    public static val INSUFFICIENT_ACCESS_CONTROL =
        "de.fhdo.lemma.servicedsl.smells.validation.insufficientAccessControl"

    /**
     * Issue data, in this order, so a quickfix can act without re-parsing
     * the model: the operation's address, the root cause's key, and the
     * cause's label.
     */
    public static val DATA_PATH = 0
    public static val DATA_ROOT_CAUSE_ID = 1
    public static val DATA_ROOT_CAUSE_LABEL = 2

    /**
     * A composed validator registers no EPackage of its own: the validator it
     * is composed into has done that.
     */
    override register(EValidatorRegistrar registrar) {
        // Deliberately empty, as Xtext requires of a composed validator.
    }

    /**
     * Warn on every operation of this microservice that anyone may invoke.
     *
     * Checked from the microservice rather than from each operation, because
     * the rules sit on the microservice and are read once. A microservice
     * with no chain fact yields nothing: not looked at, and the editor stays
     * silent where the command line counts the service apart.
     */
    @Check
    def void checkInsufficientAccessControl(Microservice microservice) {
        val service = AccessJudgement.simpleName(microservice)
        val cause = RootCause.ofAccess(service)
        for (judged : AccessJudgement.of(microservice)) {
            if (judged.verdict.smell) {
                warning(
                    '''«AccessVerdict.SMELL» («AccessVerdict.REFERENCE»): «judged.operation.name» («judged.verb ?: "any method"» «
                        judged.path ?: "without an address"») may be invoked by anyone who reaches «service» - «
                        judged.verdict.reason». Suggested refactoring: «AccessVerdict.REFACTORING» - «cause.label» needs it.''',
                    judged.operation,
                    ServicePackage.Literals.OPERATION__NAME,
                    INSUFFICIENT_ACCESS_CONTROL,
                    judged.path ?: "", cause.id, cause.label
                )
            }
        }
    }
}
