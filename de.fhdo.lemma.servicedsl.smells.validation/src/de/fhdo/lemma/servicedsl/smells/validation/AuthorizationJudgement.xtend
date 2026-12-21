package de.fhdo.lemma.servicedsl.smells.validation

import de.fhdo.lemma.operation.ImportedOperationAspect
import de.fhdo.lemma.operation.OperationNode
import de.fhdo.lemma.service.ImportedServiceAspect
import de.fhdo.lemma.service.Microservice
import java.util.LinkedHashMap
import java.util.List
import org.eclipse.emf.ecore.EObject
import org.eclipse.xtend.lib.annotations.Accessors
import org.eclipse.xtext.nodemodel.util.NodeModelUtils

/**
 * The system's authorization, read from the models the editor holds and
 * judged by [[AuthorizationVerdict]] - the editor's side of the §3.10
 * detection.
 *
 * The facts straddle two models: the edge nodes' ``EdgeAuthorization`` in
 * the operation model, the services' ``RequestAuthentication`` in the
 * service models it imports. The judgement therefore starts from an
 * operation node and reads every node and every microservice of its
 * resource set; the editor sees what the command line sees only when the
 * operation model imports the system's service models, which the
 * reconstruction's does.
 *
 * @author <a href="mailto:philip.wizenty@fh-dortmund.de">Philip Wizenty</a>
 */
class AuthorizationJudgement {
    public static val EDGE_AUTHORIZATION = "EdgeAuthorization"
    public static val AUTHORIZATION = "authorization"
    public static val EDGE_MECHANISM = "mechanism"
    public static val REQUEST_AUTHENTICATION = "RequestAuthentication"
    public static val MECHANISM = "mechanism"

    static class Judged {
        @Accessors
        val AuthorizationVerdict verdict
        /** The services with no ``RequestAuthentication`` at all. */
        @Accessors
        val List<String> unexamined
        /** The edge aspects and the trusting services' checks, as written. */
        @Accessors
        val List<String> evidence = newLinkedList

        new(AuthorizationVerdict verdict, List<String> unexamined) {
            this.verdict = verdict
            this.unexamined = unexamined
        }
    }

    /**
     * Judge the system the given operation node belongs to, or return null
     * where the node is in no resource set.
     */
    static def Judged of(OperationNode node) {
        val resourceSet = node?.eResource?.resourceSet
        if (resourceSet === null) {
            return null
        }
        val roots = <EObject>newLinkedList
        resourceSet.resources.forEach[roots.addAll(contents)]
        val nodes = roots.map[eAllContents.filter(OperationNode).toList].flatten.toList
        val services = roots.map[eAllContents.filter(Microservice).toList].flatten.toList
        return ofModels(nodes, services)
    }

    static def Judged ofModels(List<OperationNode> nodes, List<Microservice> services) {
        val edges = new LinkedHashMap<String, String>
        val checks = new LinkedHashMap<String, List<String>>
        val unexamined = <String>newLinkedList
        val evidence = <String>newLinkedList
        for (node : nodes) {
            val edge = edgeOf(node)
            if (edge !== null) {
                edges.put(node.name, AspectValues.of(edge).get(AUTHORIZATION))
                evidence.add(edge.written)
            }
        }
        for (service : services) {
            val name = simpleName(service)
            val facts = service.aspects.filter[aspectName == REQUEST_AUTHENTICATION].toList
            if (facts.empty) {
                unexamined.add(name)
            } else {
                val mechanisms = facts.map[AspectValues.of(it).get(MECHANISM)].toList
                checks.put(name, mechanisms)
                if (!mechanisms.filterNull.exists[it != AuthorizationVerdict.MECHANISM_NONE]) {
                    facts.forEach[evidence.add(written)]
                }
            }
        }
        val judged = new Judged(AuthorizationVerdict.of(edges, checks), unexamined)
        judged.evidence.addAll(evidence)
        return judged
    }

    /**
     * The node's ``EdgeAuthorization`` aspect, or null where it carries none.
     */
    static def ImportedOperationAspect edgeOf(OperationNode node) {
        return node?.aspects?.findFirst[AspectValues.nameOf(it) == EDGE_AUTHORIZATION]
    }

    static def String simpleName(Microservice microservice) {
        val name = microservice?.name
        if (name === null) {
            return null
        }
        return name.substring(name.lastIndexOf(".") + 1)
    }

    private static def String aspectName(ImportedServiceAspect aspect) {
        return AspectValues.nameOf(aspect)
    }

    private static def String written(ImportedServiceAspect aspect) {
        val node = NodeModelUtils.findActualNodeFor(aspect)
        if (node === null) {
            return AspectValues.nameOf(aspect) ?: "<unresolved aspect>"
        }
        return node.text.trim
    }

    private static def String written(ImportedOperationAspect aspect) {
        val node = NodeModelUtils.findActualNodeFor(aspect)
        if (node === null) {
            return AspectValues.nameOf(aspect) ?: "<unresolved aspect>"
        }
        return node.text.trim
    }
}
