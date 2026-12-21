package de.fhdo.lemma.servicedsl.smells.validation

import org.eclipse.xtend.lib.annotations.Accessors

/**
 * What one finding is actually caused by.
 *
 * A finding names a channel, but a channel is rarely the thing to fix. On
 * Lakeside Mutual nine findings reduce to two causes: one microservice answers
 * on a single plaintext connector, which explains all three synchronous
 * findings, and one broker is reached over a plaintext transport, which
 * explains all six asynchronous ones. Grouping by cause is therefore what turns
 * a list of symptoms into a list of repairs - and it is also the right unit for
 * a refactoring, because mutual TLS has to be applied to both ends of every
 * channel a cause covers at once.
 *
 * Here beside [[ChannelVerdict]] rather than in either consumer, so that the
 * editor and the command line group a system identically. Plain values in, a
 * key out: no model, no EMF, no Xtext.
 *
 * @author <a href="mailto:philip.wizenty@fh-dortmund.de">Philip Wizenty</a>
 */
class RootCause {
    public static val KIND_ENDPOINT = "endpoint"
    public static val KIND_BROKER = "broker"
    public static val KIND_CREDENTIAL = "credential"
    public static val KIND_ACCESS = "access"
    public static val KIND_EXPOSURE = "exposure"
    public static val KIND_AUTHENTICATION = "authentication"
    public static val KIND_AUTHORIZATION = "authorization"

    static val UNKNOWN = "<unknown>"

    /**
     * ``endpoint`` or ``broker``: what has to change.
     */
    @Accessors
    val String kind

    /**
     * What groups findings together. Two findings with one id have one cause
     * and want one patch.
     */
    @Accessors
    val String id

    /**
     * How the cause reads in a report or a quickfix label.
     */
    @Accessors
    val String label

    private new(String kind, String id, String label) {
        this.kind = kind
        this.id = id
        this.label = label
    }

    /**
     * The cause behind an unprotected call: the callee's connectors.
     *
     * The callee rather than the caller, because that is where the change
     * belongs. Three services calling one plaintext connector is one cause, and
     * enabling TLS on that connector without touching its callers would break
     * all three - so the callers come along with it.
     *
     * @param target name of the callee, or null where the model does not say
     * @return the cause
     */
    static def RootCause ofCall(String target) {
        val name = if (target.nullOrEmpty) UNKNOWN else target
        return new RootCause(KIND_ENDPOINT, '''«KIND_ENDPOINT»:«name»'''.toString,
            '''the connectors of «name»'''.toString)
    }

    /**
     * The cause behind an unprotected queue: the broker.
     *
     * Keyed by the broker and the scheme it is reached over, which is all a
     * ``MessageChannel`` carries. **A model names the broker's technology, not
     * the instance**, so two distinct brokers of the same technology reached
     * over the same scheme group as one cause. Lakeside Mutual has a single
     * broker, so the limit does not bite there; a system with two would need
     * the broker's address reconstructed into the model to tell them apart.
     *
     * @param broker the broker technology, or null where the model does not say
     * @param scheme the scheme its address uses, or null
     * @return the cause
     */
    static def RootCause ofQueue(String broker, String scheme) {
        val name = if (broker.nullOrEmpty) UNKNOWN else broker
        val over = if (scheme.nullOrEmpty) UNKNOWN else scheme
        return new RootCause(KIND_BROKER, '''«KIND_BROKER»:«name»:«over»'''.toString,
            '''the «name» broker, reached over «over»'''.toString)
    }

    /**
     * The cause behind a credential that is in the repository: the store it
     * belongs to.
     *
     * Keyed by the kind rather than by the property or by the service, because
     * the refactoring acts per store: moving every spring.datasource.password
     * of a system into a secret store is one piece of work however many
     * services declare one, and doing it for the database says nothing about
     * the broker.
     *
     * A limit worth stating, as [[ofQueue]] states its own: two unrelated
     * databases group as one cause, because a ``ConfiguredCredential`` names
     * the kind of store and not the instance.
     *
     * @param kind the kind of credential, as the fact reports it, or null
     * @return the cause
     */
    static def RootCause ofCredential(String kind) {
        val store = if (kind.nullOrEmpty) UNKNOWN else kind
        return new RootCause(KIND_CREDENTIAL, '''«KIND_CREDENTIAL»:«store»'''.toString,
            '''the «store» credentials, kept in the repository'''.toString)
    }

    /**
     * The cause behind an operation anyone may invoke: the filter chain of
     * the service that offers it.
     *
     * Keyed by the service, because the refactoring is one chain per
     * service: closing the operations that fell through it and stating the
     * deliberate exceptions as such is one piece of work however many
     * operations the detection reported, and doing it for one service says
     * nothing about another's chain.
     *
     * @param service the simple name of the service, or null where the model
     *     does not say
     * @return the cause
     */
    static def RootCause ofAccess(String service) {
        val name = if (service.nullOrEmpty) UNKNOWN else service
        return new RootCause(KIND_ACCESS, '''«KIND_ACCESS»:«name»'''.toString,
            '''the access control of «name»'''.toString)
    }

    /**
     * The cause behind a node reachable from outside the deployment: what
     * that node publishes.
     *
     * Keyed by the node, because that is where the Compose file states the
     * mapping and where a patch unpublishes it. The refactoring - Add an API
     * Gateway - is nevertheless one architectural change for the whole
     * deployment, which is why a request for one of these causes carries
     * every published node: unpublishing one backend only works when whatever
     * reached it from outside now reaches it through the gateway.
     *
     * @param node the node's name, or null where the model does not say
     * @return the cause
     */
    static def RootCause ofExposure(String node) {
        val name = if (node.nullOrEmpty) UNKNOWN else node
        return new RootCause(KIND_EXPOSURE, '''«KIND_EXPOSURE»:«name»'''.toString,
            '''the published ports of «name»'''.toString)
    }

    /**
     * The cause behind a service that accepts requests without establishing
     * who sent them: that service's request authentication.
     *
     * Keyed by the service, as §3.7's ``endpoint:<service>`` is, and
     * deliberately not the same id: the two smells share the channel and not
     * the work. A §3.7 patch secures the transport, a §3.8 patch adds the
     * check on the request, and the verify step classifies a record by the
     * id's prefix. A §3.8 request names the §3.7 cause of the same service
     * as the transport half, so a reader sees the pair.
     *
     * @param service the simple name of the service, or null where the model
     *     does not say
     * @return the cause
     */
    static def RootCause ofAuthentication(String service) {
        val name = if (service.nullOrEmpty) UNKNOWN else service
        return new RootCause(KIND_AUTHENTICATION, '''«KIND_AUTHENTICATION»:«name»'''.toString,
            '''the request authentication of «name»'''.toString)
    }

    /**
     * The one cause behind a system that enforces authorization at the edge
     * alone: ``authorization:system``.
     *
     * Not keyed by a service, because the refactoring - Use Decentralized
     * Authorization - is one architectural change: eleven services trusting
     * one gateway are one problem, and reporting it eleven times would make
     * it look eleven times worse than §3.7's eleven channels, which really
     * are eleven pieces of work.
     *
     * @return the cause
     */
    static def RootCause ofAuthorization() {
        return new RootCause(KIND_AUTHORIZATION, '''«KIND_AUTHORIZATION»:system'''.toString,
            "the authorization enforcement of the system")
    }

    override equals(Object other) {
        if (other instanceof RootCause) {
            return id == other.id
        }
        return false
    }

    override hashCode() {
        return id.hashCode
    }

    override toString() {
        return id
    }
}
