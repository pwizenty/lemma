package de.fhdo.lemma.operationdsl.ui.quickfix

import de.fhdo.lemma.servicedsl.smells.refactoring.SecretMechanism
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
 * Asks where the values of a hardcoded secret should rest.
 *
 * One radio button per [[SecretMechanism]], least infrastructure first and
 * preselected, each with the sentence that says what it buys and what it
 * costs. The answer is the one input of a §3.6 proposal the user supplies;
 * everything else comes from the model.
 *
 * @author <a href="mailto:philip.wizenty@fh-dortmund.de">Philip Wizenty</a>
 */
class SecretMechanismDialog extends TitleAreaDialog {
    static val WIDTH = 520

    val String causeLabel
    var SecretMechanism selected = SecretMechanism.ENVIRONMENT

    new(Shell parent, String causeLabel) {
        super(parent)
        this.causeLabel = causeLabel
    }

    override create() {
        super.create
        shell.text = "Security Smell Refactoring"
        title = '''Move «causeLabel» out of the repository'''.toString
        message = "Where should the values rest afterwards? Every option satisfies the " +
            "detection; they differ in what they encrypt and what they add to the deployment."
    }

    override protected Control createDialogArea(Composite parent) {
        val area = super.createDialogArea(parent) as Composite
        val container = new Composite(area, SWT.NONE)
        container.layoutData = new GridData(SWT.FILL, SWT.FILL, true, true)
        container.layout = new GridLayout(1, false)

        for (mechanism : SecretMechanism.all) {
            val button = new Button(container, SWT.RADIO)
            button.text = mechanism.label
            button.selection = mechanism === selected
            button.addListener(SWT.Selection) [
                if (button.selection) {
                    selected = mechanism
                }
            ]
            val description = new Label(container, SWT.WRAP)
            description.text = mechanism.description
            val layout = new GridData(SWT.FILL, SWT.TOP, true, false)
            layout.widthHint = WIDTH
            layout.horizontalIndent = 20
            description.layoutData = layout
        }
        return area
    }

    /**
     * The mechanism the user chose. Meaningful after open() returned OK.
     */
    def SecretMechanism chosen() {
        return selected
    }
}
