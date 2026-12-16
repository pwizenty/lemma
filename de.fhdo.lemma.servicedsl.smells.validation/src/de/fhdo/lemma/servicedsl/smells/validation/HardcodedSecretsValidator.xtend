package de.fhdo.lemma.servicedsl.smells.validation

import de.fhdo.lemma.operation.ImportedOperationAspect
import de.fhdo.lemma.operation.OperationNode
import de.fhdo.lemma.operation.OperationPackage
import org.eclipse.xtext.validation.AbstractDeclarativeValidator
import org.eclipse.xtext.validation.Check
import org.eclipse.xtext.validation.EValidatorRegistrar

/**
 * Warns in the operation model editor where a node ships a credential that is
 * stated in the repository.
 *
 * The editor's half of the detection of **Hardcoded secrets**, §3.6 of Ponce
 * et al. (2022); the command line's half is ``HardcodedSecretsDetector`` in
 * ``de.fhdo.lemma.servicedsl.smells``. Both decide with [[CredentialVerdict]],
 * so the two agree by construction rather than by review.
 *
 * ## Why the operation model
 *
 * The facts sit on the nodes of the deployment: a ``ConfiguredCredential``
 * aspect per credential-shaped property of the configuration a container
 * ships. The configuration file is what the container ships, and the secret
 * store the refactoring moves a value into is a deployment concern, so this is
 * where a reader can act on the warning.
 *
 * ## Why a warning on the aspect
 *
 * The aspect line is where the model states the fact, and a node with three
 * credentials in the repository shows three warnings a quickfix can tell
 * apart. A warning rather than an error, because the model is not wrong: the
 * deployment has a risk, and Ponce et al. do not rank their smells.
 *
 * Composed into the Operation DSL's validator, which is the one line this
 * needs of that bundle, as [[NonSecuredCommunicationValidator]] is composed
 * into the Service DSL's. This bundle requires only the metamodels, so nothing
 * cycles.
 *
 * @author <a href="mailto:philip.wizenty@fh-dortmund.de">Philip Wizenty</a>
 */
class HardcodedSecretsValidator extends AbstractDeclarativeValidator {
    static val CONFIGURED_CREDENTIAL = "ConfiguredCredential"

    static val PROPERTY = "property"
    static val KIND = "kind"
    static val VALUE_FORM = "valueForm"
    static val PLACEHOLDER = "placeholder"
    static val HAS_DEFAULT = "hasDefault"
    static val PROFILE = "profile"

    /**
     * The issue code a quickfix binds to, qualified with the bundle so it
     * cannot collide with a code added elsewhere later.
     */
    public static val HARDCODED_SECRET =
        "de.fhdo.lemma.servicedsl.smells.validation.hardcodedSecret"

    /**
     * Issue data, in this order, so a quickfix can act without re-parsing the
     * aspect: the property, the root cause's key, and the cause's label.
     */
    public static val DATA_PROPERTY = 0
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
     * Warn for every credential this node ships in the repository.
     */
    @Check
    def void checkHardcodedSecrets(OperationNode node) {
        for (aspect : node.aspects) {
            if (AspectValues.nameOf(aspect) == CONFIGURED_CREDENTIAL) {
                node.checkCredential(aspect)
            }
        }
    }

    private def void checkCredential(OperationNode node, ImportedOperationAspect aspect) {
        val values = AspectValues.of(aspect)
        val kind = values.get(KIND)
        val verdict = CredentialVerdict.of(values.get(VALUE_FORM), values.get(HAS_DEFAULT),
            kind, values.get(PLACEHOLDER))
        if (!verdict.smell) {
            return
        }

        val property = values.get(PROPERTY) ?: "an unnamed property"
        val profile = values.get(PROFILE)
        val where = if (profile.nullOrEmpty) "" else ''' (profile «profile»)'''
        val cause = RootCause.ofCredential(kind)
        warning(
            '''«CredentialVerdict.SMELL» («CredentialVerdict.REFERENCE»): «property»«where» shipped by «
                node.name» - «verdict.reason». Suggested refactoring: «CredentialVerdict.REFACTORING» - «
                cause.label» need it. The value is not in this model and never will be.''',
            aspect,
            OperationPackage.Literals.IMPORTED_OPERATION_ASPECT__ASPECT,
            HARDCODED_SECRET,
            property, cause.id, cause.label
        )
    }
}
