package de.fhdo.lemma.servicedsl.smells.validation

import de.fhdo.lemma.service.ImportedServiceAspect
import de.fhdo.lemma.service.Interface
import de.fhdo.lemma.service.Microservice
import de.fhdo.lemma.service.Operation
import java.util.List
import org.eclipse.xtend.lib.annotations.Accessors
import org.eclipse.xtext.nodemodel.util.NodeModelUtils

/**
 * Every operation of a microservice of the open model, judged for
 * **Insufficient access control** (§3.1) from the model's resolved
 * cross-references.
 *
 * The one walk over the EMF model that both the editor's validator and the
 * quickfix need: the validator warns on the operations judged open, and the
 * quickfix gathers the same operations as the findings of one cause. Kept
 * here so the two cannot read the model differently - and beside
 * [[AccessVerdict]], which is the decision itself over plain values.
 *
 * @author <a href="mailto:philip.wizenty@fh-dortmund.de">Philip Wizenty</a>
 */
class AccessJudgement {
    static val ACCESS_RULE = "AccessRule"
    static val SECURITY_FILTER_CHAIN = "SecurityFilterChain"
    static val PRE_AUTHORIZE = "PreAuthorize"

    static val PATTERN = "pattern"
    static val ACCESS = "access"
    static val ROLE = "role"
    static val METHOD = "method"
    static val DECLARED_OPEN = "declaredOpen"
    static val AUTHORIZATION = "authorization"
    static val METHOD_SECURITY = "methodSecurity"
    static val VALUE = "value"
    static val MECHANISM = "mechanism"

    static val VERBS = #{
        "GetMapping" -> "GET", "PostMapping" -> "POST", "PutMapping" -> "PUT",
        "DeleteMapping" -> "DELETE", "PatchMapping" -> "PATCH"
    }

    /**
     * The operation, what it was judged, and what from.
     */
    static class Judged {
        @Accessors
        val Operation operation

        @Accessors
        val String interfaceName

        @Accessors
        val String path

        @Accessors
        val String verb

        @Accessors
        val AccessVerdict verdict

        /**
         * The facts the decision rests on, as the model wrote them: the
         * chain, the rule that matched, the annotation.
         */
        @Accessors
        val List<String> evidence = newLinkedList

        new(Operation operation, String interfaceName, String path, String verb,
            AccessVerdict verdict) {
            this.operation = operation
            this.interfaceName = interfaceName
            this.path = path
            this.verb = verb
            this.verdict = verdict
        }
    }

    /**
     * Judge every operation of the microservice. Empty where it carries no
     * chain fact: not looked at, and nothing to warn about.
     */
    static def List<Judged> of(Microservice microservice) {
        val judged = <Judged>newLinkedList
        if (microservice === null) {
            return judged
        }
        val chain = microservice.aspects.findFirst[aspectName == SECURITY_FILTER_CHAIN]
        if (chain === null) {
            return judged
        }
        val chainValues = AspectValues.of(chain)
        val authorization = chainValues.get(AUTHORIZATION)
        val methodSecurity = "true".equalsIgnoreCase(chainValues.get(METHOD_SECURITY))
        val ruleAspects = microservice.aspects.filter[aspectName == ACCESS_RULE].toList
        val rules = ruleAspects.map[toRule].toList

        for (anInterface : microservice.interfaces) {
            for (operation : anInterface.operations) {
                val path = pathOf(anInterface, operation)
                val verb = verbOf(operation)
                val annotation = operation.aspects.findFirst[aspectName == PRE_AUTHORIZE]
                val annotationValues = if (annotation === null) null else AspectValues.of(annotation)
                val verdict = AccessVerdict.of(authorization, methodSecurity,
                    annotationValues?.get(VALUE), annotationValues?.get(MECHANISM), rules, path, verb)
                val entry = new Judged(operation, anInterface.name, path, verb, verdict)
                entry.evidence.add(chain.written)
                if (verdict.rule !== null) {
                    val index = rules.indexOf(verdict.rule)
                    if (index >= 0) {
                        entry.evidence.add(ruleAspects.get(index).written)
                    }
                }
                if (annotation !== null) {
                    entry.evidence.add(annotation.written)
                }
                judged.add(entry)
            }
        }
        return judged
    }

    /**
     * The service's own name without its qualifying parts, so a cause's id
     * reads the same here and on the command line.
     */
    static def String simpleName(Microservice microservice) {
        val name = microservice?.name
        if (name === null) {
            return null
        }
        return name.substring(name.lastIndexOf(".") + 1)
    }

    private static def AccessRule toRule(ImportedServiceAspect aspect) {
        val values = AspectValues.of(aspect)
        val rule = new AccessRule(values.get(PATTERN), values.get(ACCESS))
        rule.role = values.get(ROLE)
        rule.method = values.get(METHOD)
        rule.declaredOpen = "true".equalsIgnoreCase(values.get(DECLARED_OPEN))
        rule.written = aspect.written
        return rule
    }

    private static def String pathOf(Interface anInterface, Operation operation) {
        val interfaceAddress = anInterface.endpoints.map[addresses].flatten.head
        val operationAddress = operation.endpoints.map[addresses].flatten.head
        if (interfaceAddress === null && operationAddress === null) {
            return null
        }
        return PathPattern.join(interfaceAddress, operationAddress)
    }

    private static def String verbOf(Operation operation) {
        return operation.aspects.map[VERBS.get(aspectName)].filterNull.head
    }

    private static def String aspectName(ImportedServiceAspect aspect) {
        return AspectValues.nameOf(aspect)
    }

    /**
     * What the model wrote for this aspect, so a finding carries the
     * evidence as the model states it rather than a paraphrase.
     */
    private static def String written(ImportedServiceAspect aspect) {
        val node = NodeModelUtils.findActualNodeFor(aspect)
        if (node === null) {
            return AspectValues.nameOf(aspect) ?: "<unresolved aspect>"
        }
        return NodeModelUtils.getTokenText(node)?.trim
    }
}
