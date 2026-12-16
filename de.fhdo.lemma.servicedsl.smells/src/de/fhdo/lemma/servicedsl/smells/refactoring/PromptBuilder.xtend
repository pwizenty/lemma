package de.fhdo.lemma.servicedsl.smells.refactoring

import de.fhdo.lemma.servicedsl.smells.validation.AccessVerdict
import de.fhdo.lemma.servicedsl.smells.validation.ChannelVerdict
import de.fhdo.lemma.servicedsl.smells.validation.CredentialVerdict

/**
 * Turns a [[RefactoringRequest]] into the two texts a proposer is given.
 *
 * Three layers instruct the proposer, and only one of them is built here:
 *
 * | Layer | Where it lives | Varies |
 * |---|---|---|
 * | Invariant constraints | ``constraints`` below, a system-prompt appendix | never |
 * | The refactoring procedure | the skill, versioned in this bundle | per smell |
 * | The finding | ``request`` below | every call |
 *
 * The split matters because a skill is instruction and not enforcement: a
 * proposer may ignore it. So nothing load-bearing is stated only in the skill -
 * the constraints repeat what must hold, and the verification step settles it.
 *
 * Deterministic: the same request yields the same text, byte for byte. That is
 * what makes the prompt recordable and this class testable.
 *
 * @author <a href="mailto:philip.wizenty@fh-dortmund.de">Philip Wizenty</a>
 */
class PromptBuilder {
    /**
     * The invariant constraints, as a system-prompt appendix.
     *
     * Every one of these was earned. Application-level only, because the
     * verifying toolchain does not read manifests and a mesh change could not
     * be shown to work. Both ends, because a server with TLS and clients
     * without is a broken system. No model edits, because a model is
     * reconstructed output. And no weakened verification, because that trades
     * one smell for another.
     */
    static def String constraints() {
        return '''
        You are resolving a security smell in a microservice system, inside a
        throwaway git worktree. Hard constraints, which override anything else:

        - Change application-level configuration and code only. Never Kubernetes
          manifests, never a service mesh: the verifying toolchain does not read
          manifests, so a mesh change cannot be shown to work.
        - Change BOTH ends of every channel. A server with TLS and clients still
          on plaintext is a broken system, not a refactored one.
        - Never edit a .services, .data or .operation file. They are
          reconstructed output, not input.
        - Never weaken verification to make a connection succeed. No
          TrustAllStrategy, no NoopHostnameVerifier, no
          InsecureTrustManagerFactory, no rejectUnauthorized:false.
        - Never disable a test or weaken an assertion. Updating a test's
          configuration so it addresses the new transport is allowed and
          expected. If you change what transport a test exercises, say so in
          REFACTORING-NOTES.md and say what coverage is lost: a fixture moved
          off the network still builds and still asserts, so no gate can see
          the difference.
        - The test suite must still pass on a CLEAN CHECKOUT of your patch, with
          no generated key material present. You cannot see this from inside
          this worktree, because the material is already here.
        - Commit no generated key material. Commit the script that generates it
          and add the output to .gitignore.
        - Stay inside this worktree.

        Work autonomously. Do not ask questions; make the reasonable choice and
        record it in REFACTORING-NOTES.md at the repository root, listing what
        you changed, what you assumed, and anything you could not verify.
        '''.toString
    }

    /**
     * The constraints that fit a request: a credential request gets the §3.6
     * ones, every other the §3.7 ones.
     */
    static def String constraints(RefactoringRequest request) {
        if (request !== null && request.forCredentials) {
            return credentialConstraints
        }
        if (request !== null && request.forAccess) {
            return accessConstraints
        }
        return constraints
    }

    /**
     * The invariant constraints of a §3.1 proposal.
     *
     * The one this smell adds is about the whitelist: a finding resolved by
     * moving its path into the named constant clears the detection and widens
     * the attack surface, so the constant may only grow by what the request
     * names as to stay open, and the verifying toolchain diffs it. The rest
     * is what keeps the chain readable to the reconstruction, because a chain
     * it cannot read makes the service not decidable and the cause neither
     * gone nor present.
     */
    static def String accessConstraints() {
        return '''
        You are resolving a security smell in a microservice system, inside a
        throwaway git worktree. Hard constraints, which override anything else:

        - Change application-level configuration and code only. Never
          Kubernetes manifests, never a service mesh, never a gateway in front
          of the system: the verifying toolchain reads the service's own
          Spring Security configuration and nothing else.
        - Never open an operation the request does not name as one to stay
          open. Adding a reported path to the whitelist constant clears the
          finding and widens the attack surface; the verifying toolchain diffs
          the constant against the request.
        - Never resolve a finding with permitAll, a removed filter, a disabled
          credential check or a disabled CSRF protection.
        - Keep the chain readable: matcher-terminal pairs inside the one
          authorizeHttpRequests lambda, patterns as string literals or a
          String[] constant of the same class, terminals from permitAll,
          authenticated, denyAll, hasRole, hasAnyRole, hasAuthority,
          hasAnyAuthority. A pattern from a method call, a Customizer built
          elsewhere or an access(...) expression reconstructs as unresolved,
          and the verifying toolchain fails the patch for it.
        - Never introduce an authorization server, an issuer or a user store
          the system does not have. Use the authentication the service already
          performs.
        - Never edit a .services, .data or .operation file. They are
          reconstructed output, not input.
        - Never disable a test or weaken an assertion. Giving a test the
          credential the service already accepts is allowed and expected.
        - The test suite must still pass on a CLEAN CHECKOUT of your patch.
        - Stay inside this worktree.

        Work autonomously. Do not ask questions; make the reasonable choice and
        record it in REFACTORING-NOTES.md at the repository root, listing what
        you changed, which operations you closed and with what rule, which
        you declared open and why the request allowed it, and anything you
        could not verify.
        '''.toString
    }

    /**
     * The invariant constraints of a §3.6 proposal.
     *
     * Earned on the sample as the §3.7 ones were: a value moved into a
     * committed compose file clears the finding and resolves nothing, so the
     * verifying toolchain greps the patch for every value the baseline
     * reported; a default on the placeholder is the smell again; and a test
     * that reads the secret from a file passes in the worktree and fails on
     * a clean checkout.
     */
    static def String credentialConstraints() {
        return '''
        You are resolving a security smell in a microservice system, inside a
        throwaway git worktree. Hard constraints, which override anything else:

        - Change application-level configuration, code and the compose file
          only. Never Kubernetes manifests, never a service mesh: the verifying
          toolchain does not read manifests, so a change there cannot be shown
          to work.
        - Never write a credential value into any committed file: not
          docker-compose.yml, not .env.example, not a test resource, not a
          comment, not REFACTORING-NOTES.md. The verifying toolchain greps your
          patch for every value the baseline reported as literal.
        - A placeholder for a credential carries no default. ${DB_PASSWORD:sa}
          is the smell again.
        - Move BOTH ends of a shared credential: the service that checks an
          API key and every service that sends it reference the same secret.
        - Never weaken a credential check or a credential to make a test pass:
          no empty password, no disabled check, no permitAll.
        - Never edit a .services, .data or .operation file. They are
          reconstructed output, not input.
        - Never disable a test or weaken an assertion. Giving a test its value
          through its own test properties is allowed and expected.
        - The test suite must still pass on a CLEAN CHECKOUT of your patch,
          with no .env and no secret file present. You cannot see this from
          inside this worktree, because the files are already here.
        - Commit no secret file. Commit the script that generates or decrypts
          it and add the output to .gitignore.
        - Use the mechanism the request names and no other. Each one adds
          infrastructure the verification has to bring up, and the choice is
          the user's.
        - Stay inside this worktree.

        Work autonomously. Do not ask questions; make the reasonable choice and
        record it in REFACTORING-NOTES.md at the repository root, listing what
        you changed, what you assumed, which names you introduced and which
        service reads each, and anything you could not verify.
        '''.toString
    }

    /**
     * The request itself: this cause, its findings, and what is out of scope.
     */
    static def String request(RefactoringRequest request) {
        if (request.forCredentials) {
            return credentialRequest(request)
        }
        if (request.forAccess) {
            return accessRequest(request)
        }
        val first = request.findings.head
        return '''
        Use the skill «request.skill».

        ## Finding

        Security smell: «ChannelVerdict.SMELL» («ChannelVerdict.REFERENCE»).

        «request.findings.size» finding(s) of this system share one cause:
        **«request.rootCauseLabel»**. Resolve the cause, which means changing
        every end of every channel below.

        ## The facts, as the reconstructed LEMMA models state them

        «FOR finding : request.findings»
        **«finding.caller» -> «finding.callee»** («finding.channel»)
        «IF !finding.reason.nullOrEmpty»
        Judged: «finding.reason»
        «ENDIF»
        «FOR item : finding.evidence»
            «item»
        «ENDFOR»

        «ENDFOR»
        The models carry no file paths by design. Locate the code yourself.

        ## Scope

        This cause only: «request.rootCauseLabel».
        «IF !request.otherCauses.empty»

        Do NOT touch the following, which are separate causes handled by their
        own proposals:
        «FOR other : request.otherCauses»
        - «other»
        «ENDFOR»
        «ENDIF»

        ## Done when

        - the refactoring «ChannelVerdict.REFACTORING» is in place at both ends
          of every channel above
        - every affected service still compiles
        - the test suite still passes on a clean checkout of your patch
        «IF first !== null && !first.refactoring.nullOrEmpty»

        The literature's refactoring for this smell is: «first.refactoring».
        «ENDIF»
        '''.toString
    }

    /**
     * A §3.6 request: the nodes that ship a credential of one store, the
     * mechanism the user chose, and what is out of scope.
     */
    private static def String credentialRequest(RefactoringRequest request) {
        val mechanism = SecretMechanism.of(request.mechanism)
        return '''
        Use the skill «request.skill».

        ## Finding

        Security smell: «CredentialVerdict.SMELL» («CredentialVerdict.REFERENCE»).

        «request.credentials.size» finding(s) of this system share one cause:
        **«request.rootCauseLabel»**. Resolve the cause, which means every
        credential below leaves the repository: the configuration keeps a
        placeholder with no default, and the deployment supplies the value.

        ## The facts, as the reconstructed LEMMA operation model states them

        «FOR credential : request.credentials»
        **«credential.node»**: `«credential.property»` («credential.kind»«IF !credential.profile.nullOrEmpty», profile «credential.profile»«ENDIF»)
        «IF !credential.reason.nullOrEmpty»
        Judged: «credential.reason»
        «ENDIF»
        «FOR item : credential.evidence»
            «item»
        «ENDFOR»

        «ENDFOR»
        The models carry no file paths and no values by design. Locate the
        configuration from what each node deploys, and read the value there.
        Two nodes built from one module share one configuration file; one
        change resolves both.

        ## Mechanism

        Move the values into: **«mechanism.label»** (`«mechanism.id»`).
        «mechanism.description»

        Follow the skill's base recipes and then `references/«mechanism.recipe»`.
        Do not choose a different mechanism.

        ## Scope

        This cause only: «request.rootCauseLabel».
        «IF !request.otherCauses.empty»

        Do NOT touch the following, which are separate causes handled by their
        own proposals:
        «FOR other : request.otherCauses»
        - «other»
        «ENDFOR»
        «ENDIF»

        ## Done when

        - every credential above reconstructs as a ConfiguredCredential with
          valueForm = "placeholder" and without hasDefault
        - no value the repository stated before appears in any committed file
        - every affected service still compiles
        - the test suite still passes on a clean checkout of your patch, with
          no .env and no secret file present
        - the system starts with the values supplied through «mechanism.label»

        The literature's refactoring for this smell is: «CredentialVerdict.REFACTORING».
        '''.toString
    }

    /**
     * A §3.1 request: the open operations of one service's chain, which of
     * them are to stay open, and what is out of scope.
     */
    private static def String accessRequest(RefactoringRequest request) {
        val service = request.access.head?.service ?: "the service"
        return '''
        Use the skill «request.skill».

        ## Finding

        Security smell: «AccessVerdict.SMELL» («AccessVerdict.REFERENCE»).

        «request.access.size» operation(s) of **«service»** may be invoked by
        anyone who reaches the service, and share one cause:
        **«request.rootCauseLabel»**. Resolve the cause, which means its
        filter chain closes every operation below that is not named as one to
        stay open, and states the ones that are as declared exceptions.

        ## The facts, as the reconstructed LEMMA service model states them

        «FOR finding : request.access»
        **«finding.anInterface».«finding.operation»** («finding.verb ?: "any method"» `«finding.path ?: "<no address>"»`)
        «IF !finding.reason.nullOrEmpty»
        Judged: «finding.reason»
        «ENDIF»
        «FOR item : finding.evidence»
            «item»
        «ENDFOR»

        «ENDFOR»
        The models carry no file paths by design. Locate the service's security
        configuration class and the controllers of the operations yourself.

        ## To stay open

        «IF request.keepOpen.empty»
        None. Close every operation above.
        «ELSE»
        Only these operations may be declared open, through a named constant of
        the configuration class; every other operation above is closed:
        «FOR name : request.keepOpen»
        - «name»
        «ENDFOR»
        «ENDIF»

        ## Scope

        This cause only: «request.rootCauseLabel».
        «IF !request.otherCauses.empty»

        Do NOT touch the following, which are separate causes handled by their
        own proposals:
        «FOR other : request.otherCauses»
        - «other»
        «ENDFOR»
        «ENDIF»

        ## Done when

        - the service's SecurityFilterChain reconstructs with
          authorization = "configured", not "unresolved"
        - every operation above that is not named as to stay open matches an
          AccessRule granting authenticated, hasRole or hasAuthority, or
          carries a PreAuthorize with method security enabled
        - every operation named as to stay open matches an AccessRule with
          permitAll and declaredOpen = true, and no other operation does
        - every affected service still compiles
        - the test suite still passes on a clean checkout of your patch
        - the system starts, a request to a closed operation without a
          credential is refused, and a request to a declared exception still
          answers as before

        The literature's refactoring for this smell is: «AccessVerdict.REFACTORING».
        '''.toString
    }
}
