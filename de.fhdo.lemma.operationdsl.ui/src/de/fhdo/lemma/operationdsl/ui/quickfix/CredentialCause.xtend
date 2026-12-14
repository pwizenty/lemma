package de.fhdo.lemma.operationdsl.ui.quickfix

import de.fhdo.lemma.servicedsl.smells.CredentialFinding
import java.util.List

/**
 * One credential root cause of the open operation models with every finding
 * it explains: all the database passwords, or all the API keys.
 *
 * What the dialog lists and what a request is built from. A cause is one
 * store, so it is one piece of work and one proposal; the user chooses which
 * one to propose for, the clicked one preselected.
 *
 * @author <a href="mailto:philip.wizenty@fh-dortmund.de">Philip Wizenty</a>
 */
class CredentialCause {
    val String id
    val String label
    val List<CredentialFinding> findings = newLinkedList

    new(String id, String label) {
        this.id = id
        this.label = label
    }

    def String getId() {
        return id
    }

    def String getLabel() {
        return label
    }

    def List<CredentialFinding> getFindings() {
        return findings
    }

    /**
     * How many nodes ship a credential of this cause.
     */
    def int nodeCount() {
        return findings.map[node].toSet.size
    }

    /**
     * The line the dialog shows for this cause.
     */
    def String describe() {
        return '''«label» — «findings.size» finding(s) on «nodeCount» node(s)'''.toString
    }
}
