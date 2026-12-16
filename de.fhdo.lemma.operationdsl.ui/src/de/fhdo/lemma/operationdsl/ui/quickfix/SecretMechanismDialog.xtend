package de.fhdo.lemma.operationdsl.ui.quickfix

import de.fhdo.lemma.servicedsl.smells.refactoring.SecretMechanism
import java.util.List
import org.eclipse.jface.dialogs.TitleAreaDialog
import org.eclipse.swt.SWT
import org.eclipse.swt.layout.GridData
import org.eclipse.swt.layout.GridLayout
import org.eclipse.swt.widgets.Button
import org.eclipse.swt.widgets.Composite
import org.eclipse.swt.widgets.Control
import org.eclipse.swt.widgets.Group
import org.eclipse.swt.widgets.Label
import org.eclipse.swt.widgets.Shell

/**
 * Asks which credentials to move and where their values should rest.
 *
 * Two radio groups. The first lists every credential cause of the open
 * operation models with its finding count - the database passwords, the
 * API keys, the broker password - with the cause of the clicked warning
 * preselected: the line clicked need not be the store the user wants moved
 * first, and one proposal handles one store. The second lists the
 * [[SecretMechanism]]s, least infrastructure first and preselected, each
 * with the sentence that says what it buys and what it costs. These two
 * answers are the inputs of a §3.6 proposal the user supplies; everything
 * else comes from the model.
 *
 * @author <a href="mailto:philip.wizenty@fh-dortmund.de">Philip Wizenty</a>
 */
class SecretMechanismDialog extends TitleAreaDialog {
    static val WIDTH = 520

    val List<CredentialCause> causes
    var CredentialCause selectedCause
    var SecretMechanism selected = SecretMechanism.ENVIRONMENT

    /**
     * @param causes the causes to offer, at least one
     * @param preselectedId the id of the cause to preselect; the first
     *        cause when none matches
     */
    new(Shell parent, List<CredentialCause> causes, String preselectedId) {
        super(parent)
        this.causes = causes
        this.selectedCause = causes.findFirst[id == preselectedId] ?: causes.head
    }

    override create() {
        super.create
        shell.text = "Security Smell Refactoring"
        title = "Move credentials out of the repository"
        message = "Which credentials should move, and where should their values rest " +
            "afterwards? One proposal handles one store. Every mechanism satisfies the " +
            "detection; they differ in what they encrypt and what they add to the deployment."
    }

    override protected Control createDialogArea(Composite parent) {
        val area = super.createDialogArea(parent) as Composite
        val container = new Composite(area, SWT.NONE)
        container.layoutData = new GridData(SWT.FILL, SWT.FILL, true, true)
        container.layout = new GridLayout(1, false)

        val causeGroup = container.group("Credentials to move")
        for (cause : causes) {
            val button = new Button(causeGroup, SWT.RADIO)
            button.text = cause.describe
            button.selection = cause === selectedCause
            button.addListener(SWT.Selection) [
                if (button.selection) {
                    selectedCause = cause
                }
            ]
        }

        val mechanismGroup = container.group("Where the values rest afterwards")
        for (mechanism : SecretMechanism.all) {
            val button = new Button(mechanismGroup, SWT.RADIO)
            button.text = mechanism.label
            button.selection = mechanism === selected
            button.addListener(SWT.Selection) [
                if (button.selection) {
                    selected = mechanism
                }
            ]
            val description = new Label(mechanismGroup, SWT.WRAP)
            description.text = mechanism.description
            val layout = new GridData(SWT.FILL, SWT.TOP, true, false)
            layout.widthHint = WIDTH
            layout.horizontalIndent = 20
            description.layoutData = layout
        }
        return area
    }

    private def Group group(Composite parent, String text) {
        val group = new Group(parent, SWT.NONE)
        group.text = text
        group.layoutData = new GridData(SWT.FILL, SWT.TOP, true, false)
        group.layout = new GridLayout(1, false)
        return group
    }

    /**
     * The cause the user chose to move. Meaningful after open() returned OK.
     */
    def CredentialCause chosenCause() {
        return selectedCause
    }

    /**
     * The mechanism the user chose. Meaningful after open() returned OK.
     */
    def SecretMechanism chosen() {
        return selected
    }
}
