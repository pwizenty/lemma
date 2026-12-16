package de.fhdo.lemma.servicedsl.smells.validation

import java.util.List
import org.eclipse.xtend.lib.annotations.Accessors

/**
 * The judgement of one operation's access control, shared by the editor's
 * validator and the command line's detector so the two cannot drift - as
 * [[ChannelVerdict]] is for a channel and [[CredentialVerdict]] for a
 * credential.
 *
 * Smell **Insufficient access control**, §3.1 of Ponce et al. (2022): a
 * microservice does not restrict who may invoke which of its operations.
 * Spring states the restriction at two levels, and both reach here as plain
 * values: the method-security annotation on the operation, and the path rules
 * of the service's filter chain, matched against the operation's address in
 * their order, the first match deciding, as Spring decides.
 *
 * | What the facts state | Outcome |
 * |---|---|
 * | a ``PreAuthorize`` on the operation, and the chain enables method security | GUARDED |
 * | the chain declares no authorization at all | FINDING: every request is permitted |
 * | the chain could not be read | UNDECIDED |
 * | the first matching rule grants ``authenticated``, ``hasRole``, ``hasAuthority`` or ``denyAll`` | GUARDED |
 * | the first matching rule is ``permitAll`` from a named constant | DECLARED_OPEN: clean, and listed |
 * | the first matching rule is ``permitAll`` written inline | FINDING: open, and nothing says that was intended |
 * | the first matching rule is ``unresolved`` | UNDECIDED |
 * | no rule matches | UNDECIDED: Spring Security 6 denies it and the legacy chain permits it, and the models do not state the version |
 * | no chain fact on the service | UNDECIDED, and the service is counted as not looked at |
 *
 * The last two rows are where this departs from the plan, which called an
 * unmatched operation a finding. Whether a request no rule matches is denied
 * or permitted changed between Spring Security 5 and 6, the models carry no
 * version, and a rule that guessed would report a Spring 6 system as open.
 * Undecided is what the facts support.
 *
 * @author <a href="mailto:philip.wizenty@fh-dortmund.de">Philip Wizenty</a>
 */
class AccessVerdict {
    public static val SMELL = "Insufficient access control"
    public static val REFERENCE = "Ponce et al. (2022), §3.1"
    public static val REFACTORING = "Use OAuth 2.0"

    public static val ACCESS_PERMIT_ALL = "permitAll"
    public static val ACCESS_AUTHENTICATED = "authenticated"
    public static val ACCESS_DENY_ALL = "denyAll"
    public static val ACCESS_HAS_ROLE = "hasRole"
    public static val ACCESS_HAS_AUTHORITY = "hasAuthority"
    public static val ACCESS_UNRESOLVED = "unresolved"

    public static val AUTHORIZATION_CONFIGURED = "configured"
    public static val AUTHORIZATION_NONE = "none"
    public static val AUTHORIZATION_UNRESOLVED = "unresolved"

    public static val ANY_REQUEST = "anyRequest"

    static val GUARDING = #[ACCESS_AUTHENTICATED, ACCESS_DENY_ALL, ACCESS_HAS_ROLE,
        ACCESS_HAS_AUTHORITY]

    enum Outcome {
        /** Anyone who reaches the port may invoke the operation. */
        FINDING,
        /** A rule or an annotation restricts who may invoke it. */
        GUARDED,
        /** Open on purpose: the pattern comes from a named constant. */
        DECLARED_OPEN,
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

    /**
     * The rule that decided it, or null where the annotation or the chain
     * as a whole did.
     */
    @Accessors(PUBLIC_GETTER)
    val AccessRule rule

    private new(Outcome outcome, String reason, AccessRule rule) {
        this.outcome = outcome
        this.reason = reason
        this.rule = rule
    }

    def boolean isSmell() {
        return outcome === Outcome.FINDING
    }

    /**
     * Judge one operation from the facts its service and it carry.
     *
     * @param chain the chain fact's ``authorization``, or null where the
     *     service carries no chain fact
     * @param methodSecurity whether the chain fact says method security is
     *     enabled
     * @param annotation the ``PreAuthorize`` aspect's value on the
     *     operation, or null where it carries none
     * @param mechanism the annotation's mechanism, for the reason text
     * @param rules the service's rules, in the order the model states them
     * @param path the operation's full address, from [[PathPattern.join]]
     * @param verb the operation's HTTP method, or null where the model does
     *     not say
     */
    static def AccessVerdict of(String chain, boolean methodSecurity, String annotation,
        String mechanism, List<AccessRule> rules, String path, String verb) {
        if (annotation !== null && methodSecurity) {
            return new AccessVerdict(Outcome.GUARDED,
                '''guarded on the operation by @«mechanism ?: "PreAuthorize"»(«annotation»)''', null)
        }
        val ignored = if (annotation !== null)
            ''' - its @«mechanism ?: "PreAuthorize"» has no effect, because the chain does not enable method security'''
            else ""

        if (chain === null) {
            return new AccessVerdict(Outcome.UNDECIDED,
                "no security configuration was read for the service", null)
        }
        switch (chain.toLowerCase) {
            case AUTHORIZATION_NONE:
                return new AccessVerdict(Outcome.FINDING,
                    '''the service's filter chain declares no authorization, so every request is permitted«ignored»''', null)
            case AUTHORIZATION_UNRESOLVED:
                return new AccessVerdict(Outcome.UNDECIDED,
                    "the service's filter chain opens an authorization block the reconstruction could not read", null)
            case AUTHORIZATION_CONFIGURED: {}
            default:
                return new AccessVerdict(Outcome.UNDECIDED,
                    '''the service's filter chain states the unknown authorization "«chain»"''', null)
        }

        if (path === null) {
            return new AccessVerdict(Outcome.UNDECIDED,
                "the operation has no address to match a rule against", null)
        }
        val rule = rules.findFirst[covers(path, verb)]
        if (rule === null) {
            return new AccessVerdict(Outcome.UNDECIDED,
                '''no rule of the filter chain matches «path»; Spring Security 6 denies such a request and the chain before 5.7 permits it, and the models do not state the version«ignored»''',
                null)
        }
        val access = rule.access ?: ""
        if (GUARDING.exists[equalsIgnoreCase(access)]) {
            val who = if (rule.role.nullOrEmpty) "" else ''' «rule.role»'''
            return new AccessVerdict(Outcome.GUARDED,
                '''«rule.describe» grants «access»«who»''', rule)
        }
        if (ACCESS_PERMIT_ALL.equalsIgnoreCase(access)) {
            if (rule.declaredOpen) {
                return new AccessVerdict(Outcome.DECLARED_OPEN,
                    '''«rule.describe» opens it on purpose: the pattern comes from a named constant of the configuration''',
                    rule)
            }
            return new AccessVerdict(Outcome.FINDING,
                '''«rule.describe» permits every caller, and nothing says that was intended«ignored»''',
                rule)
        }
        if (ACCESS_UNRESOLVED.equalsIgnoreCase(access)) {
            return new AccessVerdict(Outcome.UNDECIDED,
                '''«rule.describe» is a rule the reconstruction could not read''', rule)
        }
        return new AccessVerdict(Outcome.UNDECIDED,
            '''«rule.describe» grants the unknown access "«access»"''', rule)
    }
}

/**
 * One path rule of a filter chain, as plain values - what an ``AccessRule``
 * aspect states, read by either half of the detection.
 */
class AccessRule {
    @Accessors
    val String pattern

    @Accessors
    val String access

    @Accessors
    String role

    /**
     * The HTTP method the matcher is limited to, or null for any.
     */
    @Accessors
    String method

    @Accessors
    boolean declaredOpen

    /**
     * The aspect as the model wrote it, for the evidence.
     */
    @Accessors
    String written

    new(String pattern, String access) {
        this.pattern = pattern
        this.access = access
    }

    /**
     * Whether this rule applies to a request to the path with the verb.
     *
     * ``anyRequest`` covers everything. A rule limited to one method covers
     * only that method, and nothing where the model does not say which
     * method the operation answers: a rule opening OPTIONS must not open a
     * GET.
     */
    def boolean covers(String path, String verb) {
        if (!method.nullOrEmpty && !method.equalsIgnoreCase(verb)) {
            return false
        }
        if (ANY_REQUEST == pattern) {
            return true
        }
        if (!isPath) {
            // The pattern is what the reader could not read - a method call,
            // a constant initialised elsewhere - so it may cover anything,
            // and every operation that reaches this rule is undecided rather
            // than decided by whatever rule follows.
            return true
        }
        return PathPattern.matches(pattern, path)
    }

    /**
     * Whether the pattern is a path at all. ``publicPaths()`` is reported
     * as written, and is not one.
     */
    def boolean isPath() {
        return pattern !== null && pattern.startsWith("/")
    }

    static val ANY_REQUEST = AccessVerdict.ANY_REQUEST

    /**
     * The rule as a reason names it.
     */
    def String describe() {
        val limited = if (method.nullOrEmpty) "" else ''' for «method»'''
        if (ANY_REQUEST == pattern) {
            return '''the rule for any other request«limited»'''.toString
        }
        return '''the rule for «pattern»«limited»'''.toString
    }
}
