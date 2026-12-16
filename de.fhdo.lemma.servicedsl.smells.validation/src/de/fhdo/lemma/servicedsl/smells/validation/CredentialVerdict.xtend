package de.fhdo.lemma.servicedsl.smells.validation

import org.eclipse.xtend.lib.annotations.Accessors

/**
 * The judgement of one credential-shaped configuration property, shared by
 * the editor's validator and the command line's detector so the two cannot
 * drift - as [[ChannelVerdict]] is for a channel.
 *
 * Smell **Hardcoded secrets**, §3.6 of Ponce et al. (2022). One field decides
 * it, the form of the value, and a second qualifies a placeholder:
 *
 * | ``valueForm`` | ``hasDefault`` | Outcome |
 * |---|---|---|
 * | ``literal`` | - | FINDING: the value is in the repository |
 * | ``placeholder`` | not ``true`` | REFERENCED: the repository states a name |
 * | ``placeholder`` | ``true`` | FINDING: the default is the value for whoever does not set the name |
 * | ``empty`` | - | UNDECIDED: a store's default on one system, injected on another |
 * | anything else, or absent | - | UNDECIDED, named as unknown |
 *
 * The value itself never reaches a model, so no verdict here is about it.
 *
 * @author <a href="mailto:philip.wizenty@fh-dortmund.de">Philip Wizenty</a>
 */
class CredentialVerdict {
    public static val SMELL = "Hardcoded secrets"
    public static val REFERENCE = "Ponce et al. (2022), §3.6"
    public static val REFACTORING = "Encrypt Secrets at Rest"

    public static val LITERAL = "literal"
    public static val PLACEHOLDER = "placeholder"
    public static val EMPTY = "empty"

    enum Outcome {
        /** The credential is in the repository. */
        FINDING,
        /** The repository states a name; the value comes from elsewhere. */
        REFERENCED,
        /** The facts do not settle it. */
        UNDECIDED
    }

    @Accessors(PUBLIC_GETTER)
    val Outcome outcome

    /**
     * Why, in the words both halves of the detection print.
     */
    @Accessors(PUBLIC_GETTER)
    val String reason

    private new(Outcome outcome, String reason) {
        this.outcome = outcome
        this.reason = reason
    }

    def boolean isSmell() {
        return outcome === Outcome.FINDING
    }

    /**
     * Judge a credential from the two fields that decide it.
     *
     * @param valueForm what the fact states, or null
     * @param hasDefault the fact's hasDefault, or null
     * @param kind the kind of store, for the reason text
     * @param reference the name a placeholder references, for the reason text
     */
    static def CredentialVerdict of(String valueForm, String hasDefault, String kind,
        String reference) {
        val store = kind ?: "unclassified"
        if (valueForm === null) {
            return new CredentialVerdict(Outcome.UNDECIDED,
                "the model does not say what form its value has")
        }
        switch (valueForm.toLowerCase) {
            case LITERAL:
                return new CredentialVerdict(Outcome.FINDING,
                    '''its value is stated in the repository, so anyone who can read the repository holds the «store» credential''')
            case PLACEHOLDER: {
                if ("true".equalsIgnoreCase(hasDefault)) {
                    return new CredentialVerdict(Outcome.FINDING,
                        '''its placeholder carries a default stated in the repository, so whoever runs the system without setting «reference ?: "the referenced name"» holds the «store» credential''')
                }
                return new CredentialVerdict(Outcome.REFERENCED,
                    '''references «reference ?: "a name the model does not state"»''')
            }
            case EMPTY:
                return new CredentialVerdict(Outcome.UNDECIDED,
                    "has no value at all, which is either a default of the store or a value supplied elsewhere")
            default:
                // A form no rule knows is not silently clean. A database
                // written by a later reconstruction may state one, and a
                // detection that ignored it would report the credential as
                // judged.
                return new CredentialVerdict(Outcome.UNDECIDED,
                    '''states the unknown value form "«valueForm»"''')
        }
    }
}
