package de.fhdo.lemma.servicedsl.smells.validation

import de.fhdo.lemma.service.ImportedServiceAspect
import de.fhdo.lemma.service.Microservice
import java.util.List
import org.eclipse.xtend.lib.annotations.Accessors
import org.eclipse.xtext.nodemodel.util.NodeModelUtils

/**
 * One service's request authentication, read from the model the editor
 * holds and judged by [[AuthenticationVerdict]] - the editor's side of the
 * §3.8 detection, as [[AccessJudgement]] is of §3.1's.
 *
 * The facts are the service's ``RequestAuthentication`` aspects, one per
 * check its chain registers, and the ``clientAuth`` of its ``ServerEndpoint``
 * aspects, combined as §3.7's detector combines them: ``need`` only where
 * every connector demands a certificate. A service with no
 * ``RequestAuthentication`` aspect is not judged: its configuration was
 * never read, which is not the same as a chain that states no check.
 *
 * @author <a href="mailto:philip.wizenty@fh-dortmund.de">Philip Wizenty</a>
 */
class AuthenticationJudgement {
    public static val REQUEST_AUTHENTICATION = "RequestAuthentication"
    public static val CALL_CREDENTIAL = "CallCredential"
    public static val SERVER_ENDPOINT = "ServerEndpoint"
    public static val MECHANISM = "mechanism"
    public static val FILTER = "filter"
    public static val CLIENT_AUTH = "clientAuth"
    public static val TLS_ENABLED = "tlsEnabled"
    public static val SERVICE_CALL = "ServiceCall"
    public static val TARGET = "target"
    public static val TARGET_KIND = "targetKind"
    public static val KIND_SERVICE = "SERVICE"

    static class Judged {
        @Accessors
        val String service
        @Accessors
        val AuthenticationVerdict verdict
        @Accessors
        val List<String> mechanisms
        @Accessors
        val String clientAuth
        @Accessors
        val List<String> evidence = newLinkedList

        new(String service, AuthenticationVerdict verdict, List<String> mechanisms,
            String clientAuth) {
            this.service = service
            this.verdict = verdict
            this.mechanisms = mechanisms
            this.clientAuth = clientAuth
        }
    }

    /**
     * Judge a service, or return null where it carries no
     * ``RequestAuthentication`` aspect and is not looked at.
     */
    static def Judged of(Microservice microservice) {
        if (microservice === null) {
            return null
        }
        val checks = microservice.aspects.filter[aspectName == REQUEST_AUTHENTICATION].toList
        if (checks.empty) {
            return null
        }
        val mechanisms = checks.map[AspectValues.of(it).get(MECHANISM)].toList
        val endpoints = microservice.aspects.filter[aspectName == SERVER_ENDPOINT].toList
        val clientAuth = clientAuthOf(endpoints.map[
            val values = AspectValues.of(it)
            demandOf(values.get(TLS_ENABLED), values.get(CLIENT_AUTH))
        ].toList)
        val service = simpleName(microservice)
        val verdict = AuthenticationVerdict.of(clientAuth, mechanisms,
            calledByServices(microservice, service))
        val judged = new Judged(service, verdict, mechanisms, clientAuth)
        checks.forEach[judged.evidence.add(written)]
        endpoints.forEach[judged.evidence.add(written)]
        return judged
    }

    /**
     * What one connector demands of a client. A connector without TLS
     * cannot authenticate a client, so a missing ``clientAuth`` on a
     * plaintext connector is ``none`` and not unknown; on a TLS connector
     * it is unknown.
     */
    static def String demandOf(String tlsEnabled, String clientAuth) {
        if (clientAuth !== null) {
            return clientAuth
        }
        if ("false" == (tlsEnabled ?: "false").toLowerCase) {
            return "none"
        }
        return null
    }

    /**
     * What the connectors demand of a client, across all of them: ``need``
     * where every one does, the first weaker value where one does not, null
     * where there is no connector fact or one carries no value. The same
     * rule the §3.7 detector applies to a callee.
     */
    static def String clientAuthOf(List<String> values) {
        if (values.empty || values.exists[it === null]) {
            return null
        }
        if (values.forall[AuthenticationVerdict.CLIENT_AUTH_NEED.equalsIgnoreCase(it)]) {
            return AuthenticationVerdict.CLIENT_AUTH_NEED
        }
        return values.findFirst[!AuthenticationVerdict.CLIENT_AUTH_NEED.equalsIgnoreCase(it)]
    }

    /**
     * Whether another microservice of the loaded models calls this one: a
     * ``ServiceCall`` aspect on another service whose ``target`` is this
     * service's simple name. The editor sees the models the open one
     * imports and the others in its resource set; the command line sees
     * every model it was given.
     */
    static def boolean calledByServices(Microservice microservice, String service) {
        val resourceSet = microservice.eResource?.resourceSet
        if (resourceSet === null || service === null) {
            return false
        }
        return resourceSet.resources.exists[resource |
            resource.allContents.filter(Microservice).exists[other |
                other !== microservice && other.aspects.exists[
                    aspectName == SERVICE_CALL && AspectValues.of(it).get(TARGET) == service
                        && (AspectValues.of(it).get(TARGET_KIND) ?: KIND_SERVICE) == KIND_SERVICE
                ]
            ]
        ]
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
}
