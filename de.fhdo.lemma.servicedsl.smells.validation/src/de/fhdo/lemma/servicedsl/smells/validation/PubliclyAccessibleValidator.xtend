package de.fhdo.lemma.servicedsl.smells.validation

import de.fhdo.lemma.operation.ImportedOperationAspect
import de.fhdo.lemma.operation.OperationNode
import de.fhdo.lemma.operation.OperationPackage
import java.util.List
import java.util.Map
import org.eclipse.xtext.validation.AbstractDeclarativeValidator
import org.eclipse.xtext.validation.Check
import org.eclipse.xtext.validation.EValidatorRegistrar

/**
 * Warns in the operation model editor where a node is reachable from outside
 * the deployment and is not its entry point.
 *
 * The editor's half of the detection of **Publicly accessible
 * microservices**, §3.2 of Ponce et al. (2022); the command line's half is
 * ``PubliclyAccessibleDetector`` in ``de.fhdo.lemma.servicedsl.smells``.
 * Both decide with [[ExposureVerdict]], so the two agree by construction.
 *
 * ## Why the operation model
 *
 * The facts are the deployment's: which ports a Compose service binds on
 * the host and what the service is for. They sit on the nodes as
 * ``NodeExposure``, ``NodeRole`` and ``PublishedPort`` aspects, and the
 * patch that resolves the smell edits the Compose file and the gateway's
 * configuration, so the operation model is where a reader can act on it.
 *
 * ## Why one warning per node, on the exposure aspect
 *
 * A node is reachable or it is not, however many ports it maps, and the
 * refactoring unpublishes the node rather than one port of it. The
 * ``NodeExposure`` line is where the model states the fact, and it exists
 * once per node the reconstruction looked at.
 *
 * @author <a href="mailto:philip.wizenty@fh-dortmund.de">Philip Wizenty</a>
 */
class PubliclyAccessibleValidator extends AbstractDeclarativeValidator {
    static val NODE_EXPOSURE = "NodeExposure"
    static val NODE_ROLE = "NodeRole"
    static val PUBLISHED_PORT = "PublishedPort"
    static val ROLE = "role"

    /**
     * The issue code a quickfix binds to.
     */
    public static val PUBLICLY_ACCESSIBLE =
        "de.fhdo.lemma.servicedsl.smells.validation.publiclyAccessible"

    /**
     * Issue data, in this order: the node, the root cause's key, and the
     * cause's label.
     */
    public static val DATA_NODE = 0
    public static val DATA_ROOT_CAUSE_ID = 1
    public static val DATA_ROOT_CAUSE_LABEL = 2

    override register(EValidatorRegistrar registrar) {
        // Deliberately empty, as Xtext requires of a composed validator.
    }

    /**
     * Warn where this node publishes a port it should not.
     */
    @Check
    def void checkPubliclyAccessible(OperationNode node) {
        val exposure = node.aspects.findFirst[AspectValues.nameOf(it) == NODE_EXPOSURE]
        if (exposure === null) {
            return
        }
        val verdict = verdictOf(node, exposure)
        if (!verdict.smell) {
            return
        }

        val cause = RootCause.ofExposure(node.name)
        warning(
            '''«ExposureVerdict.SMELL» («ExposureVerdict.REFERENCE»): «node.name» «
                verdict.reason». Suggested refactoring: «ExposureVerdict.REFACTORING» - «
                cause.label» are the ports to route through it.''',
            exposure,
            OperationPackage.Literals.IMPORTED_OPERATION_ASPECT__ASPECT,
            PUBLICLY_ACCESSIBLE,
            node.name, cause.id, cause.label
        )
    }

    /**
     * The verdict of a node, from its three facts as the model states them.
     * Public so the quickfix judges exactly as the warning did.
     */
    static def ExposureVerdict verdictOf(OperationNode node, ImportedOperationAspect exposure) {
        val role = node.aspects.findFirst[AspectValues.nameOf(it) == NODE_ROLE]
        val mappings = <Map<String, String>>newLinkedList
        for (aspect : node.aspects) {
            if (AspectValues.nameOf(aspect) == PUBLISHED_PORT) {
                mappings.add(AspectValues.of(aspect))
            }
        }
        return ExposureVerdict.of(AspectValues.of(exposure).get(ExposureVerdict.EXPOSURE),
            if (role === null) null else AspectValues.of(role).get(ROLE), mappings)
    }

    /**
     * The ``NodeExposure`` aspect of a node, or null.
     */
    static def ImportedOperationAspect exposureOf(OperationNode node) {
        return node?.aspects?.findFirst[AspectValues.nameOf(it) == NODE_EXPOSURE]
    }

    /**
     * What the node's exposure facts state, written as the model wrote
     * them, for evidence.
     */
    static def List<ImportedOperationAspect> exposureAspects(OperationNode node) {
        return node.aspects.filter[
            val name = AspectValues.nameOf(it)
            name == NODE_EXPOSURE || name == NODE_ROLE || name == PUBLISHED_PORT
        ].toList
    }
}
