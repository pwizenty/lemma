package de.fhdo.lemma.operationdsl.ui.quickfix

import de.fhdo.lemma.operation.ImportedOperationAspect
import de.fhdo.lemma.operation.OperationNode
import de.fhdo.lemma.servicedsl.smells.CredentialFinding
import de.fhdo.lemma.servicedsl.smells.validation.AspectValues
import de.fhdo.lemma.servicedsl.smells.validation.CredentialVerdict
import de.fhdo.lemma.servicedsl.smells.validation.RootCause
import java.util.List
import org.eclipse.emf.ecore.EObject
import org.eclipse.emf.ecore.util.EcoreUtil

/**
 * Every credential one root cause explains, gathered from the open operation
 * models.
 *
 * A warning marks one aspect, but a refactoring acts on a cause: every
 * database password of the system is one repair, however many nodes ship
 * one. So the fix collects the cause's siblings first, the clicked one in
 * front, exactly as the §3.7 fix collects a cause's channels.
 *
 * Gathered from the resource set the clicked model belongs to. All nodes of
 * a system sit in one operation model, so a cause is normally collected in
 * full.
 *
 * @author <a href="mailto:philip.wizenty@fh-dortmund.de">Philip Wizenty</a>
 */
class CredentialFindings {
    static val CONFIGURED_CREDENTIAL = "ConfiguredCredential"

    /**
     * The findings of the cause this aspect belongs to, the clicked one first.
     */
    static def List<CredentialFinding> of(ImportedOperationAspect clicked, String rootCauseId) {
        val findings = <CredentialFinding>newLinkedList
        if (clicked === null || rootCauseId.nullOrEmpty) {
            return findings
        }

        val mine = clicked.toFinding
        if (mine !== null && rootCauseId == mine.rootCauseId) {
            findings.add(mine)
        }
        for (aspect : clicked.siblings) {
            if (aspect !== clicked) {
                val finding = aspect.toFinding
                if (finding !== null && rootCauseId == finding.rootCauseId
                    && !findings.exists[sameAs(finding)]) {
                    findings.add(finding)
                }
            }
        }
        return findings
    }

    /**
     * The labels of the other credential causes the open models hold, so a
     * request can say what is out of its scope.
     */
    static def List<String> otherCauses(ImportedOperationAspect clicked, String rootCauseId) {
        val others = <String>newLinkedList
        if (clicked === null) {
            return others
        }
        for (aspect : clicked.siblings) {
            val finding = aspect.toFinding
            if (finding !== null && finding.rootCauseId != rootCauseId
                && !others.contains(finding.rootCauseLabel)) {
                others.add(finding.rootCauseLabel)
            }
        }
        return others
    }

    private static def Iterable<ImportedOperationAspect> siblings(ImportedOperationAspect clicked) {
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

        val aspects = <ImportedOperationAspect>newLinkedList
        for (root : roots) {
            val iterator = EcoreUtil.getAllContents(root, true)
            while (iterator.hasNext) {
                val next = iterator.next
                if (next instanceof ImportedOperationAspect) {
                    aspects.add(next)
                }
            }
        }
        return aspects
    }

    /**
     * One aspect as a finding, or null when it is no credential or no
     * finding. Decided by the shared verdict, exactly as the validator that
     * raised the warning decided.
     */
    private static def CredentialFinding toFinding(ImportedOperationAspect aspect) {
        if (CONFIGURED_CREDENTIAL != AspectValues.nameOf(aspect)) {
            return null
        }
        val values = AspectValues.of(aspect)
        val kind = values.get("kind")
        val verdict = CredentialVerdict.of(values.get("valueForm"), values.get("hasDefault"),
            kind, values.get("placeholder"))
        if (!verdict.smell) {
            return null
        }
        val node = aspect.owningNode
        val finding = new CredentialFinding(node?.name ?: "<unknown>",
            values.get("property") ?: "an unnamed property", kind ?: "unclassified")
        finding.profile = values.get("profile")
        finding.reason = verdict.reason
        val cause = RootCause.ofCredential(kind)
        finding.rootCauseId = cause.id
        finding.rootCauseLabel = cause.label
        finding.evidence.add(aspect.written)
        return finding
    }

    private static def boolean sameAs(CredentialFinding one, CredentialFinding other) {
        return one.node == other.node && one.property == other.property
            && one.profile == other.profile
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
