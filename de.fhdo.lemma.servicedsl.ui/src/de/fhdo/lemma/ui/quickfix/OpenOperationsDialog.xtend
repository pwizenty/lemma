package de.fhdo.lemma.ui.quickfix

import de.fhdo.lemma.servicedsl.smells.AccessFinding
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
 * Asks which of a service's open operations are to stay open.
 *
 * One checkbox per operation the detection reported, none checked. What is
 * checked becomes a declared exception in the proposal - a named constant
 * of the configuration class the reconstruction reads as ``declaredOpen`` -
 * and everything else is closed. The question is the user's and not the
 * AI's, because a proposer that decided which door to leave open would be
 * making the one decision ``declaredOpen`` exists to record: whether a
 * person meant it. The verifying toolchain diffs the whitelist against this
 * answer.
 *
 * @author <a href="mailto:philip.wizenty@fh-dortmund.de">Philip Wizenty</a>
 */
class OpenOperationsDialog extends TitleAreaDialog {
    static val WIDTH = 560

    val List<AccessFinding> findings
    val List<String> keepOpen = newLinkedList

    new(Shell parent, List<AccessFinding> findings) {
        super(parent)
        this.findings = findings
    }

    override create() {
        super.create
        shell.text = "Security Smell Refactoring"
        title = "Which operations are to stay open?"
        message = "Every operation below may be invoked by anyone who reaches the service. " +
            "Tick the ones that are open on purpose - a health check, a public lookup - " +
            "and the proposal declares them as exceptions. Everything unticked is closed."
    }

    override protected Control createDialogArea(Composite parent) {
        val area = super.createDialogArea(parent) as Composite
        val container = new Composite(area, SWT.NONE)
        container.layoutData = new GridData(SWT.FILL, SWT.FILL, true, true)
        container.layout = new GridLayout(1, false)

        for (finding : findings) {
            val name = '''«finding.anInterface».«finding.operation»'''.toString
            val button = new Button(container, SWT.CHECK)
            button.text = '''«name»   «finding.verb ?: "any"» «finding.path ?: "<no address>"»'''
            button.addListener(SWT.Selection) [
                if (button.selection) {
                    if (!keepOpen.contains(name)) {
                        keepOpen.add(name)
                    }
                } else {
                    keepOpen.remove(name)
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
     * The operations to stay open, as ``Interface.operation``, in the order
     * they were ticked. Meaningful after open() returned OK.
     */
    def List<String> chosen() {
        return keepOpen
    }
}
