package de.fhdo.lemma.servicedsl.smells.refactoring

import de.fhdo.lemma.servicedsl.smells.AccessResult
import de.fhdo.lemma.servicedsl.smells.AuthenticationResult
import de.fhdo.lemma.servicedsl.smells.AuthorizationResult
import de.fhdo.lemma.servicedsl.smells.CredentialResult
import de.fhdo.lemma.servicedsl.smells.DetectionResult
import de.fhdo.lemma.servicedsl.smells.ExposureResult
import java.util.List

/**
 * Turns a detection result into one request per root cause.
 *
 * The step between detecting and proposing. A finding is a symptom; a cause is
 * a repair - so nine findings on Lakeside Mutual become two requests, each
 * carrying every finding it has to resolve and the names of the causes it must
 * leave alone.
 *
 * @author <a href="mailto:philip.wizenty@fh-dortmund.de">Philip Wizenty</a>
 */
class RefactoringRequests {
    /**
     * One request per cause, in the order the causes were first met.
     */
    static def List<RefactoringRequest> of(DetectionResult result, String sourceRoot,
        String skill) {
        val requests = <RefactoringRequest>newLinkedList
        val grouped = result.byRootCause

        for (group : grouped.entrySet) {
            val request = new RefactoringRequest
            request.rootCauseId = group.key
            request.rootCauseLabel = group.value.head?.rootCauseLabel ?: group.key
            request.findings.addAll(group.value)
            request.sourceRoot = sourceRoot
            request.skill = skill
            // What this request must not touch. Without it a proposer asked
            // about a connector may also "helpfully" convert the broker, and
            // the patch stops being reviewable as one change.
            for (other : grouped.entrySet) {
                if (other.key != group.key) {
                    request.otherCauses.add(other.value.head?.rootCauseLabel ?: other.key)
                }
            }
            requests.add(request)
        }
        return requests
    }

    /**
     * One request per credential cause, in the order the causes were first
     * met, each carrying the mechanism the user chose.
     *
     * The cause is the store - every database password of the system is one
     * repair - so a request holds every node that ships one, and names the
     * other stores as out of scope.
     */
    static def List<RefactoringRequest> ofCredentials(CredentialResult result,
        String sourceRoot, String skill, String mechanism) {
        val requests = <RefactoringRequest>newLinkedList
        val grouped = result.byRootCause

        for (group : grouped.entrySet) {
            val request = new RefactoringRequest
            request.rootCauseId = group.key
            request.rootCauseLabel = group.value.head?.rootCauseLabel ?: group.key
            request.credentials.addAll(group.value)
            request.sourceRoot = sourceRoot
            request.skill = skill
            request.mechanism = SecretMechanism.of(mechanism).id
            for (other : grouped.entrySet) {
                if (other.key != group.key) {
                    request.otherCauses.add(other.value.head?.rootCauseLabel ?: other.key)
                }
            }
            requests.add(request)
        }
        return requests
    }

    /**
     * One request per access cause - one per service whose chain leaves
     * operations open - in the order the causes were first met, each
     * carrying which of its operations are to stay open.
     *
     * The cause is the service's filter chain, so a request holds every open
     * operation of that service, and names the other services' chains as out
     * of scope. ``keepOpen`` is the user's list; a request built without one
     * closes everything it carries.
     */
    static def List<RefactoringRequest> ofAccess(AccessResult result, String sourceRoot,
        String skill, List<String> keepOpen) {
        val requests = <RefactoringRequest>newLinkedList
        val grouped = result.byRootCause

        for (group : grouped.entrySet) {
            val request = new RefactoringRequest
            request.rootCauseId = group.key
            request.rootCauseLabel = group.value.head?.rootCauseLabel ?: group.key
            request.access.addAll(group.value)
            request.sourceRoot = sourceRoot
            request.skill = skill
            if (keepOpen !== null) {
                request.keepOpen.addAll(keepOpen.filter[name |
                    group.value.exists[(anInterface + "." + operation) == name]
                ])
            }
            for (other : grouped.entrySet) {
                if (other.key != group.key) {
                    request.otherCauses.add(other.value.head?.rootCauseLabel ?: other.key)
                }
            }
            requests.add(request)
        }
        return requests
    }

    /**
     * One request per authentication cause - one per service that accepts
     * requests without establishing who sent them - in the order the causes
     * were first met.
     *
     * The cause is the service's request authentication, so a request holds
     * that one finding, says which half is missing, names §3.7's cause for
     * the same service as the transport half, and names the other services
     * as out of scope. There is no user decision: the paths that stay open
     * are §3.1's declared exceptions, which the facts already state.
     */
    static def List<RefactoringRequest> ofAuthentication(AuthenticationResult result,
        String sourceRoot, String skill) {
        val requests = <RefactoringRequest>newLinkedList
        val grouped = result.byRootCause

        for (group : grouped.entrySet) {
            val request = new RefactoringRequest
            request.rootCauseId = group.key
            request.rootCauseLabel = group.value.head?.rootCauseLabel ?: group.key
            request.authentication.addAll(group.value)
            request.sourceRoot = sourceRoot
            request.skill = skill
            for (other : grouped.entrySet) {
                if (other.key != group.key) {
                    request.otherCauses.add(other.value.head?.rootCauseLabel ?: other.key)
                }
            }
            requests.add(request)
        }
        return requests
    }

    /**
     * One request for the system's authorization, or none where it is not
     * centralized: the refactoring is one architectural change for every
     * delegating service and the authority together.
     */
    static def List<RefactoringRequest> ofAuthorization(AuthorizationResult result,
        String sourceRoot, String skill) {
        val requests = <RefactoringRequest>newLinkedList
        val finding = result.findings.head
        if (finding === null) {
            return requests
        }
        val request = new RefactoringRequest
        request.rootCauseId = finding.rootCauseId
        request.rootCauseLabel = finding.rootCauseLabel ?: finding.rootCauseId
        request.authorization.add(finding)
        request.sourceRoot = sourceRoot
        request.skill = skill
        requests.add(request)
        return requests
    }

    /**
     * One request for the whole deployment, or none where nothing is
     * reachable from outside.
     *
     * One rather than one per cause, because the refactoring - Add an API
     * Gateway - is one architectural change: unpublishing a backend only
     * works when whatever reached it from outside now reaches it through the
     * gateway, and a patch per node would leave the system broken between
     * proposals. The request is raised for the first cause and carries every
     * finding; ``keepOnHost`` is the user's list of nodes to stay reachable
     * from the host alone.
     */
    static def List<RefactoringRequest> ofExposure(ExposureResult result, String sourceRoot,
        String skill, List<String> keepOnHost) {
        val requests = <RefactoringRequest>newLinkedList
        val grouped = result.byRootCause
        if (grouped.empty) {
            return requests
        }

        val first = grouped.entrySet.head
        val request = new RefactoringRequest
        request.rootCauseId = first.key
        request.rootCauseLabel = first.value.head?.rootCauseLabel ?: first.key
        request.exposure.addAll(result.findings)
        request.sourceRoot = sourceRoot
        request.skill = skill
        if (keepOnHost !== null) {
            request.keepOnHost.addAll(keepOnHost.filter[name |
                result.findings.exists[node == name]
            ])
        }
        requests.add(request)
        return requests
    }
}
