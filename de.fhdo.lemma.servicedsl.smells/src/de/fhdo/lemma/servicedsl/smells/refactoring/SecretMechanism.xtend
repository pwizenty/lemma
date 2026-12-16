package de.fhdo.lemma.servicedsl.smells.refactoring

import java.util.List
import org.eclipse.xtend.lib.annotations.Accessors

/**
 * Where the values of a hardcoded secret go once they leave the repository.
 *
 * §3.6 of Ponce et al. (2022) prescribes *Encrypt Secrets at Rest*, and its
 * sources add three practices: never alongside the application, never in the
 * repository, never through environment variables. The four mechanisms below
 * satisfy them to different degrees, and each adds infrastructure the start
 * gate has to bring up - so the choice is the user's, made in the quickfix's
 * dialog and carried in the request, never the proposer's.
 *
 * The detection sees the same thing for all four: a placeholder instead of a
 * literal. What differs is what a record can claim, which is why the
 * mechanism is written into the proposal record.
 *
 * @author <a href="mailto:philip.wizenty@fh-dortmund.de">Philip Wizenty</a>
 */
class SecretMechanism {
    public static val ENVIRONMENT = new SecretMechanism("environment",
        "Environment variables from a gitignored .env",
        "The smallest change: the configuration keeps a placeholder, docker-compose forwards " +
        "the name from a .env that is never committed. Out of the repository, but in plain " +
        "text beside the application and in the process environment.",
        "local-development.md")

    public static val SOPS = new SecretMechanism("sops",
        "Encrypted in the repository with SOPS and age",
        "As above, and the values are committed encrypted (secrets.enc.env); a script " +
        "decrypts them into .env with a key that stays outside the repository. Encrypted " +
        "at rest in the repository, which the paper asks for.",
        "sops-age.md")

    public static val CONFIGTREE = new SecretMechanism("configtree",
        "Docker secrets as files, read by Spring configtree",
        "One file per secret mounted under /run/secrets and read through " +
        "spring.config.import=configtree:. No environment variable carries a value; under " +
        "Docker Swarm the files are encrypted at rest.",
        "configtree-secrets.md")

    public static val VAULT = new SecretMechanism("vault",
        "A secret store: HashiCorp Vault through Spring Cloud Vault",
        "The values rest in Vault, encrypted and audited, fetched at start with a per-service " +
        "identity. The largest change: a Vault container, a dependency per service, and a " +
        "bootstrap secret that itself needs a home.",
        "vault.md")

    /**
     * The id the request and the record carry, and the skill matches on.
     */
    @Accessors(PUBLIC_GETTER)
    val String id

    @Accessors(PUBLIC_GETTER)
    val String label

    @Accessors(PUBLIC_GETTER)
    val String description

    /**
     * The recipe under the skill's references/ that implements it.
     */
    @Accessors(PUBLIC_GETTER)
    val String recipe

    private new(String id, String label, String description, String recipe) {
        this.id = id
        this.label = label
        this.description = description
        this.recipe = recipe
    }

    /**
     * Every mechanism, in the order a dialog offers them: least to most
     * infrastructure.
     */
    static def List<SecretMechanism> all() {
        return #[ENVIRONMENT, SOPS, CONFIGTREE, VAULT]
    }

    /**
     * The mechanism of an id, and the smallest one for an id nobody knows or
     * none at all - a request that names no mechanism is an environment one.
     */
    static def SecretMechanism of(String id) {
        return all.findFirst[it.id == id] ?: ENVIRONMENT
    }

    override toString() {
        return id
    }
}
