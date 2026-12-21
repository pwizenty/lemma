package de.fhdo.lemma.servicedsl.smells.refactoring

import de.fhdo.lemma.servicedsl.smells.AccessFinding
import de.fhdo.lemma.servicedsl.smells.AuthenticationFinding
import de.fhdo.lemma.servicedsl.smells.AuthorizationFinding
import de.fhdo.lemma.servicedsl.smells.CredentialFinding
import de.fhdo.lemma.servicedsl.smells.ExposureFinding
import de.fhdo.lemma.servicedsl.smells.Finding
import java.util.List
import org.eclipse.xtend.lib.annotations.Accessors

/**
 * One refactoring to propose: a root cause, and the findings it explains.
 *
 * A cause rather than a finding, because that is the unit a refactoring acts
 * on - mutual TLS has to be applied to both ends of every channel a cause
 * covers at once, and Lakeside Mutual's nine findings come from two causes.
 *
 * Plain data. What turns it into instructions is [[PromptBuilder]]; what acts
 * on it is a [[RefactoringProposer]]. Keeping the three apart is what lets the
 * first two be tested without an AI.
 *
 * @author <a href="mailto:philip.wizenty@fh-dortmund.de">Philip Wizenty</a>
 */
class RefactoringRequest {
    /**
     * The root cause's key, as ``RootCause`` forms it.
     */
    @Accessors
    String rootCauseId

    /**
     * How the cause reads in a sentence: "the connectors of CustomerCore".
     */
    @Accessors
    String rootCauseLabel

    /**
     * Every channel finding this cause explains, for a §3.7 request. Empty
     * for a §3.6 one, whose findings are [[credentials]]. One of the two is
     * never empty - a request without a finding has nothing to resolve.
     */
    @Accessors
    val List<Finding> findings = newLinkedList

    /**
     * Every credential finding this cause explains, for a §3.6 request.
     */
    @Accessors
    val List<CredentialFinding> credentials = newLinkedList

    /**
     * Where the values go, for a §3.6 request: the id of a
     * [[SecretMechanism]], chosen by the user. Null for a §3.7 request.
     */
    @Accessors
    String mechanism

    /**
     * Every open operation this cause explains, for a §3.1 request: the
     * filter chain of one service.
     */
    @Accessors
    val List<AccessFinding> access = newLinkedList

    /**
     * The operations of a §3.1 request that are to stay open, named as
     * ``Interface.operation``, chosen by the user. Only these may the
     * proposer declare as exceptions; every other reported operation is
     * closed. A decision the toolchain records rather than makes.
     */
    @Accessors
    val List<String> keepOpen = newLinkedList

    /**
     * Every node reachable from outside the deployment, for a §3.2 request.
     * The whole deployment's findings, not one cause's: unpublishing one
     * backend only works when whatever reached it from outside now reaches
     * it through the gateway, so the patch is one change for all of them.
     * ``rootCauseId`` names the cause the request was raised for.
     */
    @Accessors
    val List<ExposureFinding> exposure = newLinkedList

    /**
     * The nodes of a §3.2 request that are to stay reachable from the host,
     * on the loopback interface alone, chosen by the user: a development
     * convenience the detection lists rather than reports. Every other
     * reported node goes behind the gateway. A decision the toolchain
     * records rather than makes.
     */
    @Accessors
    val List<String> keepOnHost = newLinkedList

    /**
     * The §3.8 findings of this request: the services whose request
     * authentication is the cause, one per request. Empty for every other
     * smell.
     */
    @Accessors
    val List<AuthenticationFinding> authentication = newLinkedList

    /**
     * The §3.10 finding of this request: the system's, at most one.
     */
    @Accessors
    val List<AuthorizationFinding> authorization = newLinkedList

    /**
     * The checked-out system the patch is for. The proposer works in a
     * throwaway worktree of it and never writes here.
     */
    @Accessors
    String sourceRoot

    /**
     * The skill that carries the procedure, qualified as the CLI resolves it -
     * for example ``lemma-smell-refactoring:resolve-non-secured-communication``.
     */
    @Accessors
    String skill

    /**
     * What the other causes of the same system are, so the request can tell
     * the proposer what is deliberately out of its scope. A patch that also
     * fixed the broker while asked about a connector would be unreviewable.
     */
    @Accessors
    val List<String> otherCauses = newLinkedList

    /**
     * How to run the command line, as a path or a bare name.
     *
     * Configurable because a bare name is resolved against the PATH of the
     * process that spawns it, and a desktop application's PATH is not the
     * user's shell PATH - on macOS an Eclipse started from the Dock gets
     * /etc/paths only, so a tool installed under /opt/homebrew/bin is
     * invisible to it. An absolute path sidesteps the whole question.
     */
    @Accessors
    String cliCommand = "claude"

    /**
     * The commit the patch is produced against.
     *
     * Recorded rather than inferred afterwards. Reading it back from the
     * target's git state later only answers "does this still apply"; it cannot
     * say *which commit the patch was for*, which is the thing a reader needs
     * when it does not. Two proposals generated against the same commit do not
     * compose, so getting this wrong is not a detail.
     */
    @Accessors
    String base

    def boolean isValid() {
        return (!findings.empty || !credentials.empty || !access.empty || !exposure.empty
            || !authentication.empty || !authorization.empty)
            && !rootCauseId.nullOrEmpty && !sourceRoot.nullOrEmpty
    }

    /**
     * Whether this request is about credentials rather than channels, which
     * decides the constraints and the prompt it is turned into.
     */
    def boolean isForCredentials() {
        return !credentials.empty
    }

    /**
     * Whether this request is about one service's access control, §3.1.
     */
    def boolean isForAccess() {
        return !access.empty
    }

    /**
     * Whether this request is about the deployment's published ports, §3.2.
     */
    def boolean isForExposure() {
        return !exposure.empty
    }

    def boolean isForAuthentication() {
        return !authentication.empty
    }

    def boolean isForAuthorization() {
        return !authorization.empty
    }

    /**
     * How many findings it carries, whichever kind.
     */
    def int findingCount() {
        return findings.size + credentials.size + access.size + exposure.size
            + authentication.size + authorization.size
    }
}
