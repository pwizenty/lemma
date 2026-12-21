package de.fhdo.lemma.servicedsl.smells.validation

import de.fhdo.lemma.operation.OperationNode
import de.fhdo.lemma.operation.OperationPackage
import org.eclipse.xtext.validation.AbstractDeclarativeValidator
import org.eclipse.xtext.validation.Check
import org.eclipse.xtext.validation.EValidatorRegistrar

/**
 * The §3.10 detection as a warning in the operation model editor, composed
 * into the Operation DSL's validator beside [[HardcodedSecretsValidator]]
 * and [[PubliclyAccessibleValidator]].
 *
 * The warning goes on the ``EdgeAuthorization`` aspect of each edge node
 * that enforces authorization while a service behind it checks nothing:
 * the edge is where the smell is visible, and the operation model is the
 * one that imports the service models the judgement needs.
 *
 * @author <a href="mailto:philip.wizenty@fh-dortmund.de">Philip Wizenty</a>
 */
class CentralizedAuthorizationValidator extends AbstractDeclarativeValidator {
    public static val CENTRALIZED_AUTHORIZATION =
        "de.fhdo.lemma.servicedsl.smells.validation.centralizedAuthorization"

    public static val DATA_NODE = 0
    public static val DATA_ROOT_CAUSE_ID = 1
    public static val DATA_ROOT_CAUSE_LABEL = 2

    override register(EValidatorRegistrar registrar) {
        // Deliberately empty, as Xtext requires of a composed validator.
    }

    @Check
    def void checkCentralizedAuthorization(OperationNode node) {
        val edge = AuthorizationJudgement.edgeOf(node)
        if (edge === null
            || AuthorizationVerdict.EDGE_ENFORCED != AspectValues.of(edge).get(AuthorizationJudgement.AUTHORIZATION)) {
            return
        }
        val judged = AuthorizationJudgement.of(node)
        if (judged === null || !judged.verdict.smell) {
            return
        }
        val cause = RootCause.ofAuthorization
        warning(
            '''«AuthorizationVerdict.SMELL» («AuthorizationVerdict.REFERENCE»): «judged.verdict.reason». Suggested refactoring: «
                AuthorizationVerdict.REFACTORING» - «cause.label» needs it, so that «
                judged.verdict.trusting.join(", ")» check«IF judged.verdict.trusting.size == 1»s«ENDIF» the token «
                IF judged.verdict.trusting.size == 1»itself«ELSE»themselves«ENDIF».''',
            edge,
            OperationPackage.Literals.IMPORTED_OPERATION_ASPECT__ASPECT,
            CENTRALIZED_AUTHORIZATION,
            node.name, cause.id, cause.label
        )
    }
}
