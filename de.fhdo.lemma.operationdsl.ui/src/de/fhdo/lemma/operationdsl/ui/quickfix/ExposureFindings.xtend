package de.fhdo.lemma.operationdsl.ui.quickfix

import de.fhdo.lemma.operation.ImportedOperationAspect
import de.fhdo.lemma.operation.OperationNode
import de.fhdo.lemma.servicedsl.smells.ExposureFinding
import de.fhdo.lemma.servicedsl.smells.validation.AspectValues
import de.fhdo.lemma.servicedsl.smells.validation.PubliclyAccessibleValidator
import de.fhdo.lemma.servicedsl.smells.validation.RootCause
import java.util.List
import org.eclipse.emf.ecore.EObject
import org.eclipse.emf.ecore.util.EcoreUtil

/**
 * Every node of the open operation models that is reachable from outside
 * the deployment, the clicked one first.
 *
 * A warning marks one node, but the refactoring acts on the deployment:
 * exactly one component reachable from outside, everything else only
 * through it. So the fix collects every reachable node of the open models,
 * judged exactly as the validator judged them, and hands all of them to one
 * proposal. All nodes of a system sit in one operation model, so the
 * deployment is normally collected in full.
 *
 * @author <a href="mailto:philip.wizenty@fh-dortmund.de">Philip Wizenty</a>
 */
class ExposureFindings {
    /**
     * The findings of the open models, the clicked node's first. Empty when
     * the clicked aspect belongs to no node or the models hold none.
     */
    static def List<ExposureFinding> of(ImportedOperationAspect clicked) {
        val findings = <ExposureFinding>newLinkedList
        val mine = clicked?.owningNode
        if (mine === null) {
            return findings
        }

        val first = mine.toFinding
        if (first !== null) {
            findings.add(first)
        }
        for (node : mine.siblings) {
            if (node !== mine) {
                val finding = node.toFinding
                if (finding !== null && !findings.exists[it.node == finding.node]) {
                    findings.add(finding)
                }
            }
        }
        return findings
    }

    private static def Iterable<OperationNode> siblings(OperationNode clicked) {
        val resource = clicked.eResource
        val resourceSet = resource?.resourceSet
        val roots = <EObject>newLinkedList
        if (resourceSet !== null) {
            for (candidate : resourceSet.resources.toList) {
                roots.addAll(candidate.contents)
            }
        } else if (resource !== null) {
            roots.addAll(resource.contents)
        }

        val nodes = <OperationNode>newLinkedList
        for (root : roots) {
            val iterator = EcoreUtil.getAllContents(root, true)
            while (iterator.hasNext) {
                val next = iterator.next
                if (next instanceof OperationNode) {
                    nodes.add(next)
                }
            }
        }
        return nodes
    }

    /**
     * One node as a finding, or null when it carries no exposure fact or is
     * no finding. Decided by the shared verdict, exactly as the validator
     * that raised the warning decided.
     */
    private static def ExposureFinding toFinding(OperationNode node) {
        val exposure = PubliclyAccessibleValidator.exposureOf(node)
        if (exposure === null) {
            return null
        }
        val verdict = PubliclyAccessibleValidator.verdictOf(node, exposure)
        if (!verdict.smell) {
            return null
        }
        val role = node.aspects.findFirst[AspectValues.nameOf(it) == "NodeRole"]
        val finding = new ExposureFinding(node.name ?: "<unknown>",
            if (role === null) "unclassified" else AspectValues.of(role).get("role") ?: "unclassified")
        finding.ports.addAll(verdict.ports)
        finding.reason = verdict.reason
        val cause = RootCause.ofExposure(node.name)
        finding.rootCauseId = cause.id
        finding.rootCauseLabel = cause.label
        for (aspect : PubliclyAccessibleValidator.exposureAspects(node)) {
            finding.evidence.add(aspect.written)
        }
        if (node instanceof de.fhdo.lemma.operation.Container) {
            finding.deploys.addAll(node.deployedServices.map[microservice?.name].filterNull)
        }
        return finding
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

    /**
     * What the model wrote for this aspect, so the proposal carries the
     * evidence as the model states it rather than a paraphrase.
     */
    private static def String written(ImportedOperationAspect aspect) {
        val node = org.eclipse.xtext.nodemodel.util.NodeModelUtils.findActualNodeFor(aspect)
        if (node === null) {
            return AspectValues.nameOf(aspect) ?: "<unresolved aspect>"
        }
        return org.eclipse.xtext.nodemodel.util.NodeModelUtils.getTokenText(node)?.trim
    }
}
