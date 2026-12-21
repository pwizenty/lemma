package de.fhdo.lemma.operationdsl.ui.quickfix

import de.fhdo.lemma.servicedsl.smells.ExposureFinding
import java.util.List
import org.eclipse.jface.dialogs.TitleAreaDialog
import org.eclipse.swt.SWT
import org.eclipse.swt.layout.GridData
import org.eclipse.swt.layout.GridLayout
import org.eclipse.swt.widgets.Button
import org.eclipse.swt.widgets.Composite
import org.eclipse.swt.widgets.Control
import org.eclipse.swt.widgets.Label
import org.eclipse.swt.widgets.Shell

/**
 * Asks which of the deployment's reachable nodes are to stay reachable from
 * the host.
 *
 * One checkbox per node the detection reported, none checked. What is
 * checked stays published on the loopback interface - a development
 * convenience the detection lists rather than reports - and everything else
 * goes behind the gateway. The question is the user's and not the AI's,
 * because a proposer that decided which port to leave on the host would be
 * deciding what the deployment is for. The verifying toolchain diffs the
 * nodes reachable from the host against this answer.
 *
 * @author <a href="mailto:philip.wizenty@fh-dortmund.de">Philip Wizenty</a>
 */
class PublishedNodesDialog extends TitleAreaDialog {
    static val WIDTH = 560

    val List<ExposureFinding> findings
    val List<String> keepOnHost = newLinkedList

    new(Shell parent, List<ExposureFinding> findings) {
        super(parent)
        this.findings = findings
    }

    override create() {
        super.create
        shell.text = "Security Smell Refactoring"
        title = "Which nodes are to stay reachable from the host?"
        message = "Every node below is reachable from outside the deployment and is not its " +
            "entry point. Tick the ones that may stay published on 127.0.0.1 - a development " +
            "convenience - and the proposal keeps them there. Everything unticked goes behind " +
            "the gateway."
    }

    override protected Control createDialogArea(Composite parent) {
        val area = super.createDialogArea(parent) as Composite
        val container = new Composite(area, SWT.NONE)
        container.layoutData = new GridData(SWT.FILL, SWT.FILL, true, true)
        container.layout = new GridLayout(1, false)

        for (finding : findings) {
            val name = finding.node
            val button = new Button(container, SWT.CHECK)
            button.text = '''«name»   «finding.role»   «finding.ports.join(", ")»'''
            button.addListener(SWT.Selection) [
                if (button.selection) {
                    if (!keepOnHost.contains(name)) {
                        keepOnHost.add(name)
                    }
                } else {
                    keepOnHost.remove(name)
                }
            ]
            val why = new Label(container, SWT.WRAP)
            why.text = finding.reason ?: ""
            val layout = new GridData(SWT.FILL, SWT.TOP, true, false)
            layout.widthHint = WIDTH
            layout.horizontalIndent = 20
            why.layoutData = layout
        }
        return area
    }

    /**
     * The nodes to stay reachable from the host, in the order they were
     * ticked. Meaningful after open() returned OK.
     */
    def List<String> chosen() {
        return keepOnHost
    }
}
