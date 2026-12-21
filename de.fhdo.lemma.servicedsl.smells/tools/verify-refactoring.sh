#!/usr/bin/env bash
#
# Decide whether a proposed refactoring actually resolved the security smell.
#
# A patch is not evidence. ADR-0010 admits an AI into this toolchain only on the
# condition that what it produces is measured rather than trusted, and this is
# the measurement. Four gates, all of which must pass:
#
#   1. clean   the patch applies to a clean checkout and the build is green
#              there, with no generated key material present
#   2. inplace the build is green in a tree where the material has been
#              generated
#   3. smell   the addressed root cause has no finding left, and the total
#              count fell, both against a baseline taken before
#   4. starts  the system still comes up, and every peer a service can no
#              longer reach is one the unpatched system cannot reach either or
#              one REFACTORING-NOTES.md declares
#
# Two more checks run for an access cause only (§3.1, Insufficient access
# control), inside the smell gate, because both read the two reports:
#
#   whitelist  no operation of the addressed service is listed as open on
#              purpose after the patch that was not before, unless the record's
#              keepOpen names it. declaredOpen records a decision a person
#              made; a patch that whitelists a finding clears the detection and
#              widens the attack surface
#   readable   the addressed service is not reported as undecided for a chain
#              the reconstruction could not read: a chain rewritten into a
#              helper method makes the cause neither gone nor present
#
# Two checks and two probes run for an exposure cause only (§3.2, Publicly
# accessible microservices):
#
#   onhost     no node is listed as reachable from the host alone after the
#              patch that was not before, unless the record's keepOnHost
#              names it: a backend moved from 0.0.0.0 to 127.0.0.1 clears
#              the finding, and whether that was wanted is the user's answer
#   nodes      the deployment judged for exposure has as many nodes after
#              the patch as before: a finding resolved by deleting the
#              service from the Compose file is a node lost, not a port closed
#   probes     inside the start gate, from the host: an entry point answers,
#              every route REFACTORING-NOTES.md declares reaches its backend
#              rather than ending at the gateway or at the servlet container,
#              and a port the baseline reported as published no longer
#              accepts a connection. The last is the negative direction, and
#              it is the one that proves the patch did what the model says;
#              the second was added after the first proposal of this work
#              passed every gate with every API route answering 400 - an
#              nginx location that sets one header discards the Host header
#              set above it, and "the gateway answers" was true of the error
#              page too
#
# A fifth gate runs for a credential cause only (§3.6, Hardcoded secrets):
#
#   5. secrets the patch states none of the values the baseline reported as
#              literal. A credential moved from application.properties into a
#              committed docker-compose.yml clears the finding - the
#              reconstruction does not read the compose environment - and
#              resolves nothing. The values are read from the unpatched tree
#              and compared inside this script; none is printed or recorded.
#
# Gate 4 does not decide which lost channel is acceptable, because it cannot:
# mutual TLS on a service's actuator endpoints does stop an admin server that
# holds no client certificate from scraping them, and every proposal of this
# work does that. It decides whether the loss was declared - the prompt already
# requires a proposal to write down what its patch gives up, and this is where
# that is checked rather than trusted.
#
# The verdict is one of REPAIR COMPLETE, REPAIR PARTIAL, GATE FAILED and
# NOT MEASURED; exit status 0, 4, 1 and 3 respectively. A declared loss makes a
# repair partial rather than failed, and never complete.
#
# Gate 1 and gate 2 are deliberately separate. A patch whose tests read a key
# store from disk passes the second and fails the first, which is exactly what
# the second proposal of this work did - and nothing but a clean-room build
# found it.
#
# Usage:
#   tools/verify-refactoring.sh --proposal <folder> --source <checkout> \
#       --models <generated-models> [--mrf <mrf-repo>] [--base <ref>]
#       [--plugins "<list>"] [--build-command "<command>"]
#       [--skip-start] [--skip-smell] [--certs <command>]
#
# Verifying a system other than Lakeside Mutual needs two of these. --plugins
# is the MRF plugin selection for that system, and getting it wrong is the one
# mistake this script cannot catch: the smell gate would compare a baseline
# against a reconstruction of a different fact set and still print a number.
# --build-command says how to build a system that is not per-service Maven;
# without it, a system with no Maven wrapper skips the build gates rather than
# passing them.
#
# --base is the commit the patch is measured against, defaulting to HEAD. It
# matters when a patch depends on a prerequisite: a refactoring of a system
# whose container images no longer build has to be judged against the commit
# that fixes them, or the start gate can only ever skip.
#
# The proposal folder is one written by ProposalRecord: it must hold patch.diff,
# and the result is appended to verification.md inside it.
#
# Environment:
#   LEMMA_ECLIPSE   Eclipse installation the LEMMA tools take their classpath
#                   from (see detect-smells.sh)
#   LEMMA_SETTLE_SECONDS
#                   How long the start gate lets the stack settle before it
#                   reads the logs for unreachable peers (default: 25). Long
#                   enough that a client retrying its way through a starting
#                   broker has finished retrying; a slower machine wants more.
#   LEMMA_BUILD_JAVA_HOME
#                   The JDK the system under test is built and tested with:
#                   JAVA_HOME for its Maven wrapper or --build-command. Unset,
#                   the wrapper takes the PATH's. The LEMMA tools need a JDK
#                   as new as the Eclipse bundles (25); Lakeside Mutual
#                   declares Java 21 and its tests fail under 25, where Byte
#                   Buddy refuses the class files and every mock errors.
set -uo pipefail

BUNDLE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORKSPACE="$(cd "$BUNDLE/.." && pwd)"

PROPOSAL=""; SOURCE=""; MODELS=""; MRF=""; CERTS=""; BASE="HEAD"
SKIP_START=0; SKIP_SMELL=0
# Defaults fit Lakeside Mutual. Both are options because they are the two
# places this script would otherwise be specific to one system - and getting
# either wrong is worse than it looks: the smell gate would compare a baseline
# against a reconstruction of a different fact set, and the build gates would
# pass without building anything.
PLUGINS="Java Spring Communication Docker Protobuf Node"
BUILD_COMMAND=""
while [[ $# -gt 0 ]]; do
    case "$1" in
        --proposal) PROPOSAL="$2"; shift 2 ;;
        --source)   SOURCE="$2";   shift 2 ;;
        --models)   MODELS="$2";   shift 2 ;;
        --mrf)      MRF="$2";      shift 2 ;;
        --certs)    CERTS="$2";    shift 2 ;;
        --base)     BASE="$2";     shift 2 ;;
        --plugins)  PLUGINS="$2";  shift 2 ;;
        --build-command) BUILD_COMMAND="$2"; shift 2 ;;
        --skip-start) SKIP_START=1; shift ;;
        --skip-smell) SKIP_SMELL=1; shift ;;
        -h|--help) sed -n '2,32p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "Unknown option: $1" >&2; exit 2 ;;
    esac
done

for required in PROPOSAL SOURCE MODELS; do
    if [[ -z "${!required}" ]]; then
        echo "Missing --${required,,}. See --help." >&2
        exit 2
    fi
done
PATCH="$PROPOSAL/patch.diff"
[[ -f "$PATCH" ]] || { echo "No patch.diff in $PROPOSAL" >&2; exit 2; }
[[ -d "$SOURCE/.git" ]] || { echo "Not a git checkout: $SOURCE" >&2; exit 2; }

PASSED=(); FAILED=(); SKIPPED=()

# Two things the gates establish but the verdict used to swallow.
#
# A patch that breaks a monitoring scrape and declares it passes gate 4, and so
# does a patch that breaks nothing: the declared-loss rule exists so the gate
# does not fail every correct refactoring, but folding both into one PASS erases
# the difference between them. Two proposals of this work differ in exactly that
# way. So the loss is reported as its own field instead of being hidden inside a
# verdict, and the verdict is left alone, because the four gates did pass.
#
# COVERAGE_LOST is read from the proposal's own notes rather than measured: the
# prompt requires a proposal to declare it when a test's transport changes, and
# nothing here detects it. A proposal that stays silent therefore reads "none
# declared", which is a statement about the notes and not about the tests.
DECLARED_LOSSES="not measured"
COVERAGE_LOST="not measured"

pass() { PASSED+=("$1"); printf '  PASS  %s\n' "$1"; }
fail() { FAILED+=("$1: $2"); printf '  FAIL  %s\n        %s\n' "$1" "$2"; }
skip() { SKIPPED+=("$1: $2"); printf '  SKIP  %s (%s)\n' "$1" "$2"; }

# Build and test the system in a tree.
#
# Returns 0 when everything built, the number of failures when something did
# not, and BUILD_NOTHING when there was nothing recognisable to build. That
# third case has to be distinguishable: a silent "no projects found" would
# otherwise be indistinguishable from success, and a gate that passes without
# building anything is worse than no gate.
#
# --build-command overrides the default for a system this does not fit. It runs
# once, from the root of the tree, and its exit status decides.
BUILD_NOTHING=250

# Runs "$@" with the system's JDK where one is named (see the header); the
# tools' JDK stays what it is for everything else.
with_build_jdk() {
    if [[ -n "${LEMMA_BUILD_JAVA_HOME:-}" ]]; then
        JAVA_HOME="$LEMMA_BUILD_JAVA_HOME" "$@"
    else
        "$@"
    fi
}

build_all() {
    local tree="$1" log="$2"

    if [[ -n "$BUILD_COMMAND" ]]; then
        if (cd "$tree" && with_build_jdk bash -c "$BUILD_COMMAND") >> "$log" 2>&1; then
            return 0
        fi
        echo "FAILED: $BUILD_COMMAND" >> "$log"
        return 1
    fi

    # The default: each Maven project under the root has its own wrapper, so
    # this is "every project", not one reactor build.
    local failures=0 projects=0
    while IFS= read -r wrapper; do
        local project
        project="$(dirname "$wrapper")"
        projects=$((projects + 1))
        if ! (cd "$project" && with_build_jdk ./mvnw -q -DskipTests=false test) >> "$log" 2>&1; then
            echo "FAILED: ${project#$tree/}" >> "$log"
            failures=$((failures + 1))
        fi
    done < <(find "$tree" -maxdepth 2 -name mvnw -not -path "*/.git/*")

    if (( projects == 0 )); then
        echo "NOTHING TO BUILD: no Maven wrapper found under $tree" >> "$log"
        return $BUILD_NOTHING
    fi
    return $failures
}

# Generate the key material a tree needs, if the tree says how.
#
# Mutual TLS needs a key store per peer, and a patch that does it properly ships
# the script that makes them - the proposals of this work all did, under three
# different names and at two different depths. Hence two levels rather than one:
# the one that shipped scripts/generate-certificates.sh was found by nothing,
# its system could not come up for want of a key, and the gate blamed the patch
# for the tool's lookup.
#
# Used for the patched tree and for the control, because the control needs it as
# much. Its base may be a commit that already requires certificates, and that
# base run without them is not its own baseline: rc3's base is rc1 applied, and
# without key material its Customer Core never registers with the admin server,
# so the control logged none of the TLS errors rc1 causes and rc3 was charged
# with them.
#
# Returns NO_MATERIAL when the tree says nothing about key material, so a caller
# can tell "generated" from "there was nothing to generate".
NO_MATERIAL=250

generate_material() {
    local tree="$1" command=""
    if [[ -n "$CERTS" ]]; then
        command="$CERTS"
    else
        local generator
        # Key material for a TLS refactoring, or the .env a credential
        # refactoring moves the values into: both are what a tree needs to
        # run and must not carry in the repository.
        generator="$(find "$tree" -maxdepth 2 \
            \( -name 'generate*certificate*' -o -name 'generate*certs*' \
               -o -name 'generate*secret*' -o -name 'generate*env*' \) \
            -not -path '*/.git/*' 2>/dev/null | sort | head -1)"
        [[ -n "$generator" ]] && command="bash '$generator'"
    fi
    [[ -z "$command" ]] && return $NO_MATERIAL
    (cd "$tree" && bash -c "$command") > /dev/null 2>&1
}

# What the proposal says it gave up in test coverage.
#
# Read from the patch's own added notes lines, not measured, and not from the
# file in the tree: a stacked proposal inherits the notes of the ones below it.
# The constraints allow a test's configuration to be
# updated so that it addresses the new transport, and require the proposal to
# say so; one proposal of this work moved a producer test to an in-process
# broker transport, which keeps every assertion and loses the network
# handshake. No gate observes that, and nothing here detects it: this reads the
# proposal's own notes, so silence prints as "none declared" and says something
# about the notes rather than about the tests.
coverage_lost() {
    local patch="$1"
    [[ -f "$patch" ]] || { echo "not measured (no patch)"; return; }

    # The lines this patch ADDS to REFACTORING-NOTES.md, not the file in the
    # tree. A proposal applied on top of another inherits the earlier notes -
    # rc4 is built on rc1 and rc2 - and reading the file would have credited
    # it with a declaration it never made.
    local notes
    notes="$(awk '/^\+\+\+ b\/REFACTORING-NOTES\.md$/ { inside = 1; next }
                  /^diff --git / { inside = 0 }
                  inside && /^\+/ { print substr($0, 2) }' "$patch")"
    [[ -z "${notes// /}" ]] && { echo "none declared"; return; }

    # The notes' own test section when they have one, otherwise all of them:
    # the proposals of this work head it "Tests", but a heading is a convention
    # and not a contract.
    local section
    section="$(printf '%s\n' "$notes" \
        | awk '/^#+[[:space:]]*Tests/ { inside = 1; next }
               /^#+[[:space:]]/ { inside = 0 }
               inside { print }')"
    [[ -z "${section// /}" ]] && section="$notes"

    # By sentence, not by line: the notes are wrapped prose, and the line a
    # keyword falls on usually starts mid-clause.
    local statement
    statement="$(printf '%s\n' "$section" | tr '\n' ' ' | sed -E 's/\. /.\n/g' \
        | grep -iE 'in-vm|in-process|vm://|coverage|no network connector|without opening a network' \
        | head -1 | sed -E 's/^[-* ]+//; s/[[:space:]]+/ /g; s/[`*]//g' \
        | awk '{ line = $0
                 if (length(line) <= 160) { print line; exit }
                 # Cut at the last word boundary, so the record does not end
                 # mid-word, and say that it was cut.
                 short = substr(line, 1, 160)
                 sub(/[^ ]*$/, "", short)
                 sub(/ +$/, "", short)
                 print short " [...]" }')"
    if [[ -z "${statement// /}" ]]; then
        echo "none declared"
    else
        echo "$statement"
    fi
}

echo "Verifying $(basename "$PROPOSAL")"
echo

# How much the patch changes.
#
# Not a gate: there is no number of files that is right, and a smaller patch is
# not a better one. It is measured because the claim that model-level input
# bounds a refactoring is a claim about extent, and a claim about extent that
# nobody counts is an anecdote. The one unguided run of this work changed 38
# files where the guided ones changed 33 between them, which is the kind of
# difference this line exists to make visible per proposal.
PATCH_FILES="$(grep -c '^diff --git ' "$PROPOSAL/patch.diff" 2>/dev/null || true)"
PATCH_ADDED="$(grep -c '^+[^+]' "$PROPOSAL/patch.diff" 2>/dev/null || true)"
PATCH_REMOVED="$(grep -c '^-[^-]' "$PROPOSAL/patch.diff" 2>/dev/null || true)"
EXTENT="${PATCH_FILES:-0} file(s), +${PATCH_ADDED:-0}/-${PATCH_REMOVED:-0} line(s)"
echo "  extent: $EXTENT"
echo

# ---------------------------------------------------------------- gate 3 (before)
# Which cause this proposal was asked to resolve. A falling total is a weak
# condition: it holds while the addressed cause still has findings, and it
# also holds if the reconstruction simply stopped seeing a channel. The id
# lets the gate ask the stronger question - does THIS cause still appear -
# so the record's own statement of intent is what the gate is measured
# against.
# Only a real cause id counts. A record may carry prose there - the
# ablation's says "(none given ...)" - and a gate that took the first word
# regardless would announce a cause of "(none" and check for it.
CAUSE="$(awk '$1 == "cause" && $2 ~ /^(endpoint|broker|credential|access|exposure|authentication|authorization):/ { print $2; exit }' \
    "$PROPOSAL/model.txt" 2>/dev/null)"

# Which count the smell gate reads. The report counts §3.7 under "Findings",
# one per channel, and §3.6 under its own row, one per property; a credential
# cause is measured against the second, or a patch that moved every secret
# would be judged by a number it cannot move.
COUNT_ROW='| Findings |'
CREDENTIAL_CAUSE=0
ACCESS_CAUSE=0
EXPOSURE_CAUSE=0
AUTHENTICATION_CAUSE=0
AUTHORIZATION_CAUSE=0
if [[ "$CAUSE" == credential:* ]]; then
    COUNT_ROW='| Credentials kept in the repository |'
    CREDENTIAL_CAUSE=1
elif [[ "$CAUSE" == access:* ]]; then
    # §3.1 counts operations, one per door; the service the cause names is
    # what the two access checks below look for.
    COUNT_ROW='| Operations anyone may invoke |'
    ACCESS_CAUSE=1
elif [[ "$CAUSE" == exposure:* ]]; then
    # §3.2 counts nodes, one per door of the deployment.
    COUNT_ROW='| Nodes reachable from outside |'
    EXPOSURE_CAUSE=1
elif [[ "$CAUSE" == authentication:* ]]; then
    # §3.8 counts services, one per door; the service the cause names is
    # what the two authentication checks below look for.
    COUNT_ROW='| Services accepting unauthenticated requests |'
    AUTHENTICATION_CAUSE=1
elif [[ "$CAUSE" == authorization:* ]]; then
    # §3.10 counts the services that trust the edge alone; the one cause is
    # the system's, and the checks below are the ways of clearing it without
    # putting a check into any service.
    COUNT_ROW='| Services trusting the edge alone |'
    AUTHORIZATION_CAUSE=1
fi

BEFORE=""
if [[ "$SKIP_SMELL" == 0 ]]; then
    BEFORE_REPORT="$(mktemp -t lemma-before)"
    if "$BUNDLE/tools/detect-smells.sh" "$MODELS" --report "$BEFORE_REPORT" > /dev/null 2>&1 \
        || [[ $? -eq 1 ]]; then
        BEFORE="$(grep -m1 -F "$COUNT_ROW" "$BEFORE_REPORT" | tr -dc '0-9')"
    fi
    if [[ -z "$BEFORE" ]]; then
        skip "baseline" "the finding count could not be read before patching"
        SKIP_SMELL=1
    else
        echo "  baseline: $BEFORE finding(s) before the patch"
    fi

    if [[ -n "$CAUSE" ]]; then
        BEFORE_CAUSE="$(grep -c -F "(\`$CAUSE\`)" "$BEFORE_REPORT" 2>/dev/null || true)"
        if [[ "$BEFORE_CAUSE" == 0 ]]; then
            echo "  note: cause $CAUSE has no finding in the baseline, so the cause check cannot bite"
            CAUSE=""
        else
            echo "  addressed cause: $CAUSE"
        fi
    else
        echo "  note: the record names no cause, so only the total is checked"
    fi
fi

# ---------------------------------------------------------------- gate 5: secrets
#
# For a credential cause: the values the baseline reported as literal, read
# from the unpatched tree, must not appear on any line the patch adds. The
# finding clears when application.properties holds a placeholder; whether the
# value went into a gitignored .env or into a committed docker-compose.yml is
# invisible to the reconstruction, and only this gate tells the two apart.
#
# The values never leave this function: they are written to a temporary file
# with the property they belong to, compared, and the file is removed. What
# is reported is the property, never the value.
#
# A literal is matched as the whole value of an assignment - `=sa`, `: sa`,
# `"sa"` - not as a substring, or every added line containing "sa" would fail
# the gate. Properties files and YAML are read; a value a system keeps
# elsewhere is not found, and the gate says what it read.
secrets_gate() {
    local tree="$1" patch="$2" report="$3"
    local properties values property value hits=()
    properties="$(awk -F'|' '/^\| [^|]+ \| `[^`]+` \| [^|]+ \| [^|]+ \|$/ {
                      gsub(/[` ]/, "", $3); print $3 }' "$report" | sort -u)"
    if [[ -z "$properties" ]]; then
        skip "secrets" "the baseline names no credential property to look for"
        return
    fi
    values="$(mktemp -t lemma-values)"
    while IFS= read -r property; do
        # The property as the sources state it: `name=value`, `name = value`,
        # or `name: value` in YAML. The first match per property is enough.
        grep -rhoE --include='application*.properties' --include='application*.yml' \
            --include='application*.yaml' \
            "^[[:space:]]*${property//./\\.}[[:space:]]*[=:][[:space:]]*.+$" "$tree" 2>/dev/null \
            | sed -E 's/^[^=:]*[=:][[:space:]]*//; s/[[:space:]]+$//' \
            | grep -vE '^\$\{' | head -1 \
            | sed "s|^|$property	|" >> "$values"
    done <<< "$properties"
    if [[ ! -s "$values" ]]; then
        rm -f "$values"
        skip "secrets" "none of the reported properties holds a literal in the unpatched tree, so nothing could be looked for"
        return
    fi
    while IFS=$'\t' read -r property value; do
        [[ -z "$value" ]] && continue
        local escaped
        escaped="$(printf '%s' "$value" | sed -E 's/[][\\.*^$+?(){}|/]/\\&/g')"
        if grep -qE "^\+[^+].*[=:][[:space:]]*[\"']?${escaped}[\"']?[[:space:]]*$" "$patch"; then
            hits+=("$property")
        fi
    done < "$values"
    rm -f "$values"
    if (( ${#hits[@]} > 0 )); then
        fail "secrets" "the patch states the value of ${hits[*]} on a line it adds; a credential moved into a committed file is the smell one file out"
    else
        pass "secrets: no value the baseline reported as literal appears on a line the patch adds"
    fi
}

# ---------------------------------------------------------------- access checks
#
# For an access cause: the "Open on purpose" and "Could not be judged" lists
# of the access section, before and after. An entry reads
# "Service.Interface.operation (VERB /path): reason", and the record's
# keepOpen line names "Interface.operation".
#   $1  the report before the patch
#   $2  the report after it
#   $3  the service the cause names
section_entries() {
    # The entries of one "### heading" of the access section, as
    # "Service.Interface.operation" each.
    awk -v heading="$2" -v smell="## Insufficient access control" '
        $0 == smell { inside = 1; next }
        inside && /^## / { inside = 0 }
        inside && index($0, "### ") == 1 { current = $0; next }
        inside && current == heading && /^- / { sub(/^- /, ""); sub(/ .*/, ""); print }
    ' "$1"
}

access_checks() {
    local before="$1" after="$2" service="$3"
    local keep
    keep="$(awk '$1 == "keepOpen" { $1 = ""; sub(/^ /, ""); sub(/ \(chosen by the user\)$/, ""); print }' \
        "$PROPOSAL/model.txt" 2>/dev/null | tr ',' '\n' | sed 's/^ *//; s/ *$//' | grep -v '^none$' || true)"

    local added=() entry name
    while IFS= read -r entry; do
        [[ -z "$entry" || "$entry" != "$service."* ]] && continue
        if ! section_entries "$before" "### Open on purpose" | grep -qxF "$entry"; then
            name="${entry#"$service".}"
            if ! grep -qxF "$name" <<< "$keep"; then
                added+=("$name")
            fi
        fi
    done < <(section_entries "$after" "### Open on purpose")
    if (( ${#added[@]} > 0 )); then
        fail "whitelist" "the patch declares ${added[*]} open, which the request did not allow; a finding resolved by whitelisting it is the smell with a note"
    else
        pass "whitelist: nothing is declared open that the request did not name"
    fi

    local unreadable
    unreadable="$(awk -v smell="## Insufficient access control" -v service="$service." '
        $0 == smell { inside = 1; next }
        inside && /^## / { inside = 0 }
        inside && /^- / && index($0, "- " service) == 1 && /could not read/ { print }
    ' "$after" | head -3)"
    if [[ -n "$unreadable" ]]; then
        fail "readable" "after the patch the reconstruction cannot read the chain of $service: $(head -1 <<< "$unreadable")"
    else
        pass "readable: the chain of $service still reconstructs as rules"
    fi
}

# The two §3.8 checks, over the two reports.
#   $1  the report before the patch
#   $2  the report after it
#   $3  the service the cause names
authentication_section_entries() {
    # The entries of one "### heading" of the authentication section, as
    # the text behind "- " up to the colon.
    awk -v heading="$2" -v smell="## Unauthenticated traffic" '
        $0 == smell { inside = 1; next }
        inside && /^## / { inside = 0 }
        inside && index($0, "### ") == 1 { current = $0; next }
        inside && current == heading && /^- / { sub(/^- /, ""); sub(/:.*/, ""); print }
    ' "$1"
}

credentials_row() {
    grep -m1 -F '| Credentials kept in the repository |' "$1" | tr -dc '0-9'
}

authentication_checks() {
    local before="$1" after="$2" service="$3"

    # A callee that now demands a credential one of its reconstructed
    # callers does not send is a broken system, not a resolved one. Only
    # mismatches that were not in the baseline count against the patch.
    local added=() entry
    while IFS= read -r entry; do
        [[ -z "$entry" ]] && continue
        if ! authentication_section_entries "$before" "### Callers not sending what the callee demands" | grep -qxF "$entry"; then
            added+=("$entry")
        fi
    done < <(authentication_section_entries "$after" "### Callers not sending what the callee demands")
    if (( ${#added[@]} > 0 )); then
        fail "mismatch" "after the patch a caller does not send what its callee demands: ${added[*]}"
    else
        pass "mismatch: every reconstructed caller sends what its callee demands"
    fi

    # The §3.1 proposals resolved their smell with the system's own API key
    # and wrote it as a literal, which the §3.6 rule then reported. The
    # §3.8 patch must not trade one smell for another: the credentials the
    # repository keeps may not increase.
    local secrets_before secrets_after
    secrets_before="$(credentials_row "$before")"
    secrets_after="$(credentials_row "$after")"
    if [[ -z "$secrets_before" || -z "$secrets_after" ]]; then
        skip "nosecret" "the credential count could not be read from both reports"
    elif (( secrets_after > secrets_before )); then
        fail "nosecret" "the patch raised the credentials kept in the repository from $secrets_before to $secrets_after: the key the check needs was written as a literal"
    else
        pass "nosecret: credentials kept in the repository did not increase ($secrets_before before, $secrets_after after)"
    fi
}

# The probe of a §3.8 patch, in both directions. The proposal's notes
# declare, under "## Probes", the environment variables that hold the
# accepted set and the clients' key ("- env: A, B") and the URLs of the
# service. Before the patched stack starts, every declared variable is set
# to one throwaway key; then every URL is requested without a credential,
# which has to be refused with 401 or 403, and with "Authorization: Bearer
# <that key>", which has to be answered. The second direction is what
# tells a check from a wall: a filter that rejects everything passes the
# first, and did, on the first generated proposal - whose stack ran with
# the accepted set empty. Sets PROBE_RESULT.
PROBE_KEY="lemma-probe-$(date +%s)-$RANDOM"

authentication_probe_lines() {
    awk '
        /^## / { inside = ($0 == "## Probes") ; next }
        inside && /^- / { print }
    ' "$WORK/REFACTORING-NOTES.md" 2>/dev/null
}

authentication_probe_env() {
    # The variables the notes declare, one per line.
    authentication_probe_lines | grep -E '^- env:' | sed 's/^- env://' | tr ',' '\n' | sed 's/[[:space:]]//g' | grep -E '^[A-Za-z_][A-Za-z0-9_]*$' || true
}

authentication_export_key() {
    local name
    while IFS= read -r name; do
        [[ -z "$name" ]] && continue
        export "$name=$PROBE_KEY"
    done < <(authentication_probe_env)
}

authentication_probes() {
    local urls url code refused=() accepted=() unreachable=() answered=() walled=()
    local names
    names="$(authentication_probe_env | tr '\n' ' ')"
    urls="$(authentication_probe_lines | grep -vE '^- env:' | grep -oE 'https?://localhost:[0-9]+/[^ `)]*' | sort -u)"
    if [[ -z "$urls" ]]; then
        PROBE_RESULT="fail REFACTORING-NOTES.md declares no URL under '## Probes', so nothing proves the check refuses a request without a credential"
        return
    fi
    if [[ -z "$names" ]]; then
        PROBE_RESULT="fail REFACTORING-NOTES.md declares no '- env:' line under '## Probes', so no key could be supplied and a check that rejects everyone cannot be told from one that works"
        return
    fi
    for url in $urls; do
        code="$(curl -s -k -m 8 -o /dev/null -w '%{http_code}' "$url" 2>/dev/null || echo 000)"
        case "$code" in
            401|403) refused+=("$url=$code") ;;
            000) unreachable+=("$url") ;;
            *) accepted+=("$url=$code") ;;
        esac
        code="$(curl -s -k -m 8 -o /dev/null -w '%{http_code}' -H "Authorization: Bearer $PROBE_KEY" "$url" 2>/dev/null || echo 000)"
        case "$code" in
            401|403|000) walled+=("$url=$code") ;;
            *) answered+=("$url=$code") ;;
        esac
    done
    if (( ${#accepted[@]} > 0 )); then
        PROBE_RESULT="fail a request without a credential is not refused: ${accepted[*]}"
    elif (( ${#unreachable[@]} > 0 )); then
        PROBE_RESULT="fail declared URL(s) do not answer at all: ${unreachable[*]}"
    elif (( ${#walled[@]} > 0 )); then
        PROBE_RESULT="fail a request with the key the stack was given (${names% }) is refused too, so the check accepts nobody: ${walled[*]}"
    else
        PROBE_RESULT="pass every declared URL refuses a request without a credential (${refused[*]}) and answers with the key supplied through ${names% }(${answered[*]})"
    fi
}

# The two §3.10 checks, over the two reports: the per-operation rules were
# not weakened to move the check in, and no key was copied to do it.
authorization_checks() {
    local before="$1" after="$2"
    local open_before open_after
    open_before="$(grep -m1 -F '| Operations anyone may invoke |' "$before" | tr -dc '0-9')"
    open_after="$(grep -m1 -F '| Operations anyone may invoke |' "$after" | tr -dc '0-9')"
    if [[ -z "$open_before" || -z "$open_after" ]]; then
        skip "rules" "the access-control count could not be read from both reports"
    elif (( open_after > open_before )); then
        fail "rules" "the patch raised the operations anyone may invoke from $open_before to $open_after: a rule was weakened to move the check in"
    else
        pass "rules: operations anyone may invoke did not increase ($open_before before, $open_after after)"
    fi

    local secrets_before secrets_after
    secrets_before="$(credentials_row "$before")"
    secrets_after="$(credentials_row "$after")"
    if [[ -z "$secrets_before" || -z "$secrets_after" ]]; then
        skip "nokey" "the credential count could not be read from both reports"
    elif (( secrets_after > secrets_before )); then
        fail "nokey" "the patch raised the credentials kept in the repository from $secrets_before to $secrets_after: a signing key or a key store was copied to move the check in"
    else
        pass "nokey: credentials kept in the repository did not increase ($secrets_before before, $secrets_after after)"
    fi

    # The edge has to keep its check: a system made to look decentralized by
    # switching the gateway's check off has moved nothing in.
    local edges_before edges_after
    edges_before="$(grep -m1 -F '| Edge nodes enforcing authorization |' "$before" | sed 's/.*| *\([0-9]*\) of.*/\1/')"
    edges_after="$(grep -m1 -F '| Edge nodes enforcing authorization |' "$after" | sed 's/.*| *\([0-9]*\) of.*/\1/')"
    if [[ -z "$edges_before" || -z "$edges_after" ]]; then
        skip "edge" "the edge count could not be read from both reports"
    elif (( edges_after < edges_before )); then
        fail "edge" "the patch switched the edge's check off ($edges_before edge(s) enforcing before, $edges_after after): the first line is gone and nothing says the services took it over for a reason"
    else
        pass "edge: the edge still enforces ($edges_after of the edge nodes)"
    fi
}

# The probe of a §3.10 patch is §3.8's, aimed past the edge: every URL the
# notes declare under "## Probes" reaches a formerly trusting service
# directly, and has to refuse a request without the credential the notes'
# "- env:" variables hold and answer one with it. The service, not the
# gateway, is what refuses. Not exercised on a running system yet: the
# corpus has no edge that enforces authorization.
authorization_probes() {
    authentication_probes
}

# The two §3.2 checks, over the two reports.
#   $1  the report before the patch
#   $2  the report after it
exposure_section_entries() {
    # The entries of one "### heading" of the exposure section, as the
    # node's name each.
    awk -v heading="$2" -v smell="## Publicly accessible microservices" '
        $0 == smell { inside = 1; next }
        inside && /^## / { inside = 0 }
        inside && index($0, "### ") == 1 { current = $0; next }
        inside && current == heading && /^- / { sub(/^- /, ""); sub(/ .*/, ""); print }
    ' "$1"
}

exposure_checks() {
    local before="$1" after="$2"
    local keep
    keep="$(awk '$1 == "keepOnHost" { $1 = ""; sub(/^ /, ""); sub(/ \(chosen by the user\)$/, ""); print }' \
        "$PROPOSAL/model.txt" 2>/dev/null | tr ',' '\n' | sed 's/^ *//; s/ *$//' | grep -v '^none$' || true)"

    local added=() entry
    while IFS= read -r entry; do
        [[ -z "$entry" ]] && continue
        if ! exposure_section_entries "$before" "### Reachable from the host alone" | grep -qxF "$entry"; then
            if ! grep -qxF "$entry" <<< "$keep"; then
                added+=("$entry")
            fi
        fi
    done < <(exposure_section_entries "$after" "### Reachable from the host alone")
    if (( ${#added[@]} > 0 )); then
        fail "onhost" "the patch keeps ${added[*]} reachable from the host, which the request did not allow; a finding resolved by binding it to the loopback interface is a door moved, not closed"
    else
        pass "onhost: nothing stays reachable from the host that the request did not name"
    fi

    local nodes_before nodes_after
    nodes_before="$(grep -m1 -F '| Deployment nodes judged for exposure |' "$before" | tr -dc '0-9')"
    nodes_after="$(grep -m1 -F '| Deployment nodes judged for exposure |' "$after" | tr -dc '0-9')"
    if [[ -z "$nodes_before" || -z "$nodes_after" ]]; then
        fail "nodes" "the number of nodes judged for exposure could not be read from the reports"
    elif (( nodes_after < nodes_before )); then
        fail "nodes" "the deployment judged for exposure shrank from $nodes_before to $nodes_after node(s): a node deleted from the Compose file is a finding gone and a service gone"
    else
        pass "nodes: the deployment still has $nodes_after node(s) judged for exposure"
    fi
}

# The ports the baseline reported as published on a finding: host ports, one
# per line, read from the finding table of the exposure section.
#   $1  the report
exposure_finding_ports() {
    awk -v smell="## Publicly accessible microservices" '
        $0 == smell { inside = 1; next }
        inside && /^## / { inside = 0 }
        inside && /^\| / && $0 !~ /^\| Node \|/ && $0 !~ /^\|---/ {
            split($0, cells, "|"); print cells[4]
        }
    ' "$1" | tr ',' '\n' | sed 's/^ *//; s/ *$//' | grep -- '->' \
        | sed -E 's/^([^:]*:)?([0-9]+|\*)->.*/\2/' | grep -E '^[0-9]+$' | sort -u
}

# The host ports of the nodes reachable from outside by role after the patch:
# the gateway's.
#   $1  the report
exposure_gateway_ports() {
    awk -v smell="## Publicly accessible microservices" '
        $0 == smell { inside = 1; next }
        inside && /^## / { inside = 0 }
        inside && index($0, "### ") == 1 { current = $0; next }
        inside && current == "### Reachable from outside by design" && /^- / && /\((gateway|reverseProxy)\)/ {
            sub(/^[^:]*: /, ""); print
        }
    ' "$1" | tr ',' '\n' | sed 's/^ *//; s/ *$//' | grep -- '->' \
        | sed -E 's/^([^:]*:)?([0-9]+|\*)->.*/\2/' | grep -E '^[0-9]+$' | sort -u
}

# Whether a TCP port on the host accepts a connection. curl exit 7 is
# "failed to connect"; anything else - a status, an empty reply, a protocol
# error - means something answered.
port_answers() {
    curl -s -o /dev/null -m 5 "http://127.0.0.1:$1/" > /dev/null 2>&1
    [[ $? -ne 7 ]]
}

# The two probes of a §3.2 patch, run while the patched stack is up. Sets
# PROBE_RESULT to "pass <text>" or "fail <text>".
exposure_probes() {
    local before="$1" after="$2" port
    local still_open=() gateway_down=() gateways
    for port in $(exposure_finding_ports "$before"); do
        if port_answers "$port"; then
            still_open+=("$port")
        fi
    done
    gateways="$(exposure_gateway_ports "$after")"
    if [[ -z "$gateways" ]]; then
        PROBE_RESULT="fail after the patch no node is reachable from outside as a gateway or reverse proxy, so there is nothing to route through"
        return
    fi
    # At least one entry point has to answer, not every one: the report
    # cannot tell two Compose files apart, and Lakeside Mutual's
    # demonstration proxy is listed by role although the deployment under
    # test never starts it. Which ones answered is recorded.
    local gateway_up=()
    for port in $gateways; do
        if port_answers "$port"; then
            gateway_up+=("$port")
        else
            gateway_down+=("$port")
        fi
    done
    # Every route the notes declare has to reach a backend. An answer from
    # the gateway alone - its own 404, a 502 for an upstream it cannot
    # reach - or the servlet container's own error page - Tomcat's HTML
    # "HTTP Status 400" for a Host header it rejects - is not a backend
    # answering. A 401, 403 or 405 is: the request got through and the
    # service judged it. A 404 counts when its body is the service's own,
    # not the gateway's or the container's.
    local routes reached=() broken=() url body code
    routes="$(grep -ohE 'http://localhost:[0-9]+/[A-Za-z0-9._-]+/' "$WORK/REFACTORING-NOTES.md" 2>/dev/null | sort -u)"
    for url in $routes; do
        body="$(mktemp -t lemma-route)"
        code="$(curl -s -m 8 -o "$body" -w '%{http_code}' "$url" 2>/dev/null || echo 000)"
        case "$code" in
            2*|3*|401|403|405) reached+=("$url=$code") ;;
            404) if grep -qiE '<title>HTTP Status|<center>nginx' "$body"; then
                     broken+=("$url=$code")
                 else
                     reached+=("$url=$code")
                 fi ;;
            *) broken+=("$url=$code") ;;
        esac
        rm -f "$body"
    done

    if (( ${#still_open[@]} > 0 )); then
        PROBE_RESULT="fail port(s) ${still_open[*]} still accept a connection from the host after the patch"
    elif (( ${#gateway_up[@]} == 0 )); then
        PROBE_RESULT="fail no entry point answers from the host (tried port(s) ${gateway_down[*]})"
    elif (( ${#broken[@]} > 0 )); then
        PROBE_RESULT="fail route(s) declared in REFACTORING-NOTES.md do not reach a backend: ${broken[*]}"
    else
        PROBE_RESULT="pass the entry point answers on port(s) ${gateway_up[*]}${gateway_down[*]:+ (not up: ${gateway_down[*]})}, ${#reached[@]} declared route(s) reach a backend${routes:+ (${reached[*]})}, and no formerly published port accepts a connection from the host"
    fi
}
PROBE_RESULT=""

# ---------------------------------------------------------------- gate 1: clean
CLEAN="$(mktemp -d -t lemma-clean)"
rm -rf "$CLEAN"
if git -C "$SOURCE" worktree add --detach "$CLEAN" "$BASE" > /dev/null 2>&1; then
    if [[ "$CREDENTIAL_CAUSE" == 1 && "$SKIP_SMELL" == 0 ]]; then
        # Before the patch is applied: the values are the unpatched tree's.
        secrets_gate "$CLEAN" "$PATCH" "$BEFORE_REPORT"
    fi
    if git -C "$CLEAN" apply "$PATCH" > /dev/null 2>&1; then
        CLEAN_LOG="$(mktemp -t lemma-clean-build)"
        build_all "$CLEAN" "$CLEAN_LOG"; CLEAN_STATUS=$?
        if (( CLEAN_STATUS == 0 )); then
            pass "clean: the patch applies to a clean checkout and the build is green"
        elif (( CLEAN_STATUS == BUILD_NOTHING )); then
            skip "clean" "nothing recognisable to build in this system; pass --build-command to say how"
        else
            fail "clean" "the build fails on a clean checkout with no generated key material: $(grep -m2 '^FAILED:' "$CLEAN_LOG" | tr '\n' ' ')see $CLEAN_LOG"
        fi
    else
        fail "clean" "the patch does not apply to a clean checkout of $BASE"
    fi
    git -C "$SOURCE" worktree remove --force "$CLEAN" > /dev/null 2>&1
else
    fail "clean" "a clean worktree could not be created"
fi

# ---------------------------------------------------------------- gate 2: in place
WORK="$(mktemp -d -t lemma-work)"
rm -rf "$WORK"
BRANCH="refactoring/$(basename "$PROPOSAL")"
if git -C "$SOURCE" worktree add --detach "$WORK" "$BASE" > /dev/null 2>&1 \
    && git -C "$WORK" apply "$PATCH" > /dev/null 2>&1; then
    git -C "$WORK" checkout -q -b "$BRANCH" 2>/dev/null || true

    # Without key material this gate is gate 1 again, so it has to either
    # generate the material or admit it measured nothing.
    generate_material "$WORK"; MATERIAL_STATUS=$?

    if (( MATERIAL_STATUS == NO_MATERIAL )); then
        # A patch that generates nothing has no in-place build distinct from
        # the clean one: the clean gate measured it. Passed on the clean
        # gate's verdict rather than skipped, because a skip reads as "not
        # measured" and this was - every §3.1 patch is of this kind.
        if printf '%s\n' ${PASSED[@]+"${PASSED[@]}"} | grep -q '^clean'; then
            pass "inplace: no key material to generate, so the clean build is the build in place"
        else
            skip "inplace" "no key-material command and none found in the patch, and the clean gate did not pass, so there is nothing further to measure"
        fi
    else
        if (( MATERIAL_STATUS != 0 )); then
            fail "inplace" "the key-material command failed, so the patch cannot be built at all"
        else
            WORK_LOG="$(mktemp -t lemma-work-build)"
            build_all "$WORK" "$WORK_LOG"; WORK_STATUS=$?
            if (( WORK_STATUS == 0 )); then
                pass "inplace: the build is green once key material exists"
            elif (( WORK_STATUS == BUILD_NOTHING )); then
                skip "inplace" "nothing recognisable to build in this system; pass --build-command to say how"
            else
                fail "inplace" "the build fails even with key material: $(grep -m2 '^FAILED:' "$WORK_LOG" | tr '\n' ' ')see $WORK_LOG"
            fi
        fi
    fi
else
    fail "inplace" "the patch could not be applied to a working tree"
fi

# ---------------------------------------------------------------- gate 3: smell
if [[ "$SKIP_SMELL" == 1 ]]; then
    skip "smell" "not measured"
elif [[ -z "$MRF" ]]; then
    skip "smell" "no --mrf given, so the system cannot be re-reconstructed"
else
    AFTER_MODELS="$(mktemp -d -t lemma-after-models)"
    # shellcheck disable=SC2086
    if (cd "$MRF" && uv run mrf -r -p $PLUGINS -t "$WORK") > /dev/null 2>&1 \
        && "$WORKSPACE/de.fhdo.lemma.reconstruction/tools/reconstruct.sh" \
            --target "$AFTER_MODELS" > /dev/null 2>&1; then
        AFTER_REPORT="$(mktemp -t lemma-after)"
        "$BUNDLE/tools/detect-smells.sh" "$AFTER_MODELS" --report "$AFTER_REPORT" \
            > /dev/null 2>&1
        AFTER="$(grep -m1 -F "$COUNT_ROW" "$AFTER_REPORT" | tr -dc '0-9')"
        AFTER_CAUSE=0
        if [[ -n "${CAUSE:-}" ]]; then
            AFTER_CAUSE="$(grep -c -F "(\`$CAUSE\`)" "$AFTER_REPORT" 2>/dev/null || true)"
        fi
        if [[ -z "$AFTER" ]]; then
            fail "smell" "the finding count could not be read after patching"
        elif (( AFTER >= BEFORE )); then
            fail "smell" "findings did not fall: $BEFORE before, $AFTER after"
        elif [[ -n "${CAUSE:-}" ]] && (( AFTER_CAUSE > 0 )); then
            fail "smell" "findings fell from $BEFORE to $AFTER, but the addressed cause $CAUSE still has findings"
        elif [[ -n "${CAUSE:-}" ]]; then
            pass "smell: findings fell from $BEFORE to $AFTER, and the addressed cause $CAUSE has none left"
        else
            pass "smell: findings fell from $BEFORE to $AFTER"
        fi
        if [[ "$ACCESS_CAUSE" == 1 && -n "${CAUSE:-}" ]]; then
            access_checks "$BEFORE_REPORT" "$AFTER_REPORT" "${CAUSE#access:}"
        fi
        if [[ "$EXPOSURE_CAUSE" == 1 ]]; then
            exposure_checks "$BEFORE_REPORT" "$AFTER_REPORT"
        fi
        if [[ "$AUTHENTICATION_CAUSE" == 1 && -n "${CAUSE:-}" ]]; then
            authentication_checks "$BEFORE_REPORT" "$AFTER_REPORT" "${CAUSE#authentication:}"
        fi
        if [[ "$AUTHORIZATION_CAUSE" == 1 ]]; then
            authorization_checks "$BEFORE_REPORT" "$AFTER_REPORT"
        fi
    else
        fail "smell" "the system could not be re-reconstructed from the patched tree"
    fi
fi

# ---------------------------------------------------------------- gate 4: starts
#
# Coming up is not the same as working. A compose stack reports every container
# as up while a client inside it fails every connection attempt: that is what
# the Node consumer of Lakeside Mutual did when the broker's connector moved to
# TLS and its own configuration had not, and no gate saw it. So this gate waits
# for the stack to settle and then reads the logs for a peer that cannot be
# reached - and, because a sample system may log such errors unpatched as well,
# it compares against the base before blaming the patch.
SETTLE_SECONDS="${LEMMA_SETTLE_SECONDS:-25}"

# Errors that mean one service could not reach another. Chosen to be about the
# channel and nothing else: a failed health check is already the --wait gate's
# business, and an application error that has nothing to do with a peer must not
# fail this one.
CHANNEL_ERRORS="ECONNREFUSED|ECONNRESET|EPROTO|Connection refused\
|Connection error to|Connection reset|UnknownHostException|ConnectException\
|SSLHandshakeException|SSLException|certificate_unknown|handshake_failure\
|unable to find valid certification path|bad_certificate|tlsv1 alert"

# Bring a tree up, let it settle, and report what it says.
#
# Writes the log, sets CHANNEL_FAILURES to the distinct errors found after the
# settle period, and returns non-zero when the stack did not come up at all.
# Only what is logged *after* settling counts: a client that retries its way
# through a starting broker logs a refused connection and then works, and
# failing that would make this gate punish a healthy system for booting in an
# order nobody fixed.
compose_up_and_settle() {
    local tree="$1" log="$2" up=0

    # A §3.8 patch takes its accepted set from the environment; the probe
    # supplies one throwaway key under every variable the notes declare,
    # for the patched tree and the control alike.
    if [[ "$AUTHENTICATION_CAUSE" == 1 || "$AUTHORIZATION_CAUSE" == 1 ]]; then
        authentication_export_key
    fi

    # The same material the inplace gate needs. In the patched tree it has
    # usually been generated already and generating it again is harmless; in the
    # control it is what makes the comparison fair.
    generate_material "$tree"

    # --build matters: the compose file names published images as well as build
    # contexts, so without it a stale image would be started and the gate would
    # report on code the patch never touched.
    if (cd "$tree" && docker compose up -d --build --wait) > "$log" 2>&1; then
        up=1
        # No `timeout` on macOS, and nothing to wait for but time: the point is
        # to let whatever retries finish retrying.
        sleep "$SETTLE_SECONDS"
        (cd "$tree" && docker compose logs --since "${SETTLE_SECONDS}s") \
            > "$log.settled" 2>&1
        # The §3.2 probes need the patched stack up, and this is the one
        # place it is: both directions, from the host, against the ports the
        # two reports name.
        if [[ "$EXPOSURE_CAUSE" == 1 && "$tree" == "$WORK" \
            && -n "${BEFORE_REPORT:-}" && -n "${AFTER_REPORT:-}" ]]; then
            exposure_probes "$BEFORE_REPORT" "$AFTER_REPORT"
        fi
        # The §3.8 probe needs the same: the patched stack up, from the host.
        if [[ "$AUTHENTICATION_CAUSE" == 1 && "$tree" == "$WORK" ]]; then
            authentication_probes
        fi
        # The §3.10 probe is §3.8's, aimed at the services past the edge.
        if [[ "$AUTHORIZATION_CAUSE" == 1 && "$tree" == "$WORK" ]]; then
            authorization_probes
        fi
        # One kind per line, in a file: several of these contain spaces, and a
        # space-separated variable cannot hold "unable to find valid
        # certification path" as one item.
        grep -oE "$CHANNEL_ERRORS" "$log.settled" | sort -u > "$log.errors"
        CHANNEL_FAILURES="$(tr '\n' '; ' < "$log.errors")"
    else
        # Which services are unhealthy is the whole value of this gate, so it
        # is captured before the stack is torn down.
        (cd "$tree" && docker compose ps -a) >> "$log" 2>&1
        (cd "$tree" && docker compose logs --tail 40) >> "$log" 2>&1
        : > "$log.errors"
        CHANNEL_FAILURES=""
    fi
    (cd "$tree" && docker compose down -v) >> "$log" 2>&1
    return $(( 1 - up ))
}

if [[ "$SKIP_START" == 1 ]]; then
    skip "starts" "asked to skip"
elif [[ ! -f "$WORK/docker-compose.yml" ]]; then
    skip "starts" "the system has no docker-compose.yml"
elif ! command -v docker > /dev/null 2>&1; then
    skip "starts" "docker is not available"
else
    START_LOG="$(mktemp -t lemma-start)"
    PATCHED_UP=1
    compose_up_and_settle "$WORK" "$START_LOG" || PATCHED_UP=0
    PATCHED_ERRORS="$CHANNEL_FAILURES"
    UNHEALTHY="$(grep -oE "(container|service) \"?[a-z0-9_-]+\"? is unhealthy" "$START_LOG" \
        | head -3 | tr '\n' ' ')"

    if [[ "$PATCHED_UP" == 1 && -z "$PATCHED_ERRORS" ]]; then
        DECLARED_LOSSES="none"
        pass "starts: the system comes up with the patch applied and no service reports an unreachable peer"
    else
        # This gate needs a baseline as much as the smell gate does. A sample
        # system whose base image has been withdrawn from the registry, or which
        # logs a refused connection of its own, does not come up clean patched
        # or unpatched - and blaming the patch for that is a false finding. The
        # control runs only on failure, because it costs a second full build.
        CONTROL="$(mktemp -d -t lemma-control)"; rm -rf "$CONTROL"
        CONTROL_LOG="$(mktemp -t lemma-control)"
        CONTROL_STARTS=1
        : > "$CONTROL_LOG.errors"
        if git -C "$SOURCE" worktree add --detach "$CONTROL" "$BASE" > /dev/null 2>&1; then
            compose_up_and_settle "$CONTROL" "$CONTROL_LOG" || CONTROL_STARTS=0
            git -C "$SOURCE" worktree remove --force "$CONTROL" > /dev/null 2>&1
        fi

        if [[ "$CONTROL_STARTS" == 0 ]]; then
            WHY="$(grep -oE "[^ ]+: not found|failed to solve: [^ ]+" "$CONTROL_LOG" \
                | head -1)"
            skip "starts" "the system does not come up unpatched either${WHY:+ ($WHY)}, so this gate cannot attribute anything to the patch; see $CONTROL_LOG"
        elif [[ "$PATCHED_UP" == 0 ]]; then
            fail "starts" "the system does not come up with the patch applied, though it does unpatched: ${UNHEALTHY:+$UNHEALTHY, }see $START_LOG"
        else
            # What is new is what can be attributed. A sample system logs errors
            # of its own - this one's Node consumer cannot reach the broker's
            # STOMP port in either tree - and a gate that gave up as soon as the
            # base logged anything would be silenced by that forever. So the
            # kinds of error are compared as sets, and only a kind the base does
            # not have is the patch's doing.
            comm -23 "$START_LOG.errors" "$CONTROL_LOG.errors" > "$START_LOG.new"
            if [[ ! -s "$START_LOG.new" ]]; then
                DECLARED_LOSSES="none"
                pass "starts: the system comes up with the patch applied, and reports no unreachable peer the unpatched system does not report too"
            else
                NEW_ERRORS="$(tr '\n' '; ' < "$START_LOG.new")"
                # Compose prefixes every line with the service it came from.
                NEW_SERVICES="$(grep -F -f "$START_LOG.new" "$START_LOG.settled" 2>/dev/null \
                    | sed -E 's/^([a-z0-9_-]+)[ ]*\|.*/\1/' | sort -u)"

                # A lost channel is not automatically a defect, and this gate
                # cannot decide which losses are acceptable: mutual TLS on a
                # service's actuator endpoints does stop an admin server that
                # holds no client certificate from scraping them, and all three
                # proposals of this work do exactly that. What the gate can
                # insist on is that the loss was declared. The prompt already
                # requires a proposal to write down what its patch gives up;
                # this is where that requirement is checked rather than trusted,
                # so an undeclared broken channel fails and a declared one is
                # reported and left to whoever reads the record.
                # Compared with the punctuation and the case removed from
                # both sides: the notes call it "Spring Boot Admin" and
                # "spring.boot.admin.client.url" where the compose file calls it
                # spring-boot-admin, and a literal search would have called
                # every one of those undeclared.
                NOTES="$(tr -cd '[:alnum:]' < "$WORK/REFACTORING-NOTES.md" 2>/dev/null \
                    | tr '[:upper:]' '[:lower:]')"
                UNDECLARED=""
                for service in $NEW_SERVICES; do
                    # The service's name as the compose file gives it: the log
                    # prefix is <service>-<replica>.
                    bare="${service%-[0-9]}"
                    key="$(printf '%s' "$bare" | tr -cd '[:alnum:]' \
                        | tr '[:upper:]' '[:lower:]')"
                    case "$NOTES" in
                        *"$key"*) ;;
                        *) UNDECLARED="$UNDECLARED $bare" ;;
                    esac
                done

                if [[ -n "${UNDECLARED// /}" ]]; then
                    DECLARED_LOSSES="$(printf '%s ' $NEW_SERVICES)(not declared:${UNDECLARED})"
                    fail "starts" "the system comes up, but${UNDECLARED} cannot reach a peer it reaches unpatched and REFACTORING-NOTES.md does not mention it: $NEW_ERRORS see $START_LOG.settled"
                else
                    DECLARED_LOSSES="$(printf '%s ' $NEW_SERVICES)(declared)"
                    pass "starts: the system comes up, and every peer it can no longer reach ($(printf '%s ' $NEW_SERVICES)) is declared in REFACTORING-NOTES.md"
                fi
            fi
        fi
    fi
fi

if [[ ( "$EXPOSURE_CAUSE" == 1 || "$AUTHENTICATION_CAUSE" == 1 || "$AUTHORIZATION_CAUSE" == 1 ) && "$SKIP_START" == 0 ]]; then
    case "$PROBE_RESULT" in
        pass*) pass "probes: ${PROBE_RESULT#pass }" ;;
        fail*) fail "probes" "${PROBE_RESULT#fail }" ;;
        *) skip "probes" "the stack was not up to probe, or the reports were not both read" ;;
    esac
fi

COVERAGE_LOST="$(coverage_lost "$PATCH")"

git -C "$SOURCE" worktree remove --force "$WORK" > /dev/null 2>&1
git -C "$SOURCE" worktree prune > /dev/null 2>&1

echo
echo "  declared losses: $DECLARED_LOSSES"
echo "  test coverage lost: $COVERAGE_LOST"

# ---------------------------------------------------------------- the verdict
echo
# Four words, and none of them is "verified". The gates measure what they
# measure: the build, this smell's findings for the addressed cause, and that
# the system comes up. A proposal can clear all four and still leave a
# deployment path inconsistent, break a component nobody reconstructed, or
# introduce a different smell of the catalogue - all three happened in this
# work.
#
#   REPAIR COMPLETE  every gate passed and no peer was lost
#   REPAIR PARTIAL   every gate passed, but a peer is gone and was declared
#   GATE FAILED      a gate failed
#   NOT MEASURED     a gate was skipped, which is not a gate that passed
#
# REPAIR PARTIAL exists because the declared-loss rule was swallowing a
# difference that matters. The rule stops gate 4 failing every correct patch,
# and that is right; but it also made a patch that breaks the monitoring
# scrape and says so read exactly like a patch that breaks nothing. Declaring
# a loss is what keeps it from being a failure. It is not what makes the
# repair complete, and the verdict now says which of the two happened.
VERDICT="REPAIR COMPLETE"
if (( ${#FAILED[@]} > 0 )); then
    VERDICT="GATE FAILED"
elif (( ${#SKIPPED[@]} > 0 )); then
    VERDICT="NOT MEASURED"
elif [[ "$DECLARED_LOSSES" != "none" && "$DECLARED_LOSSES" != "not measured" ]]; then
    # Every gate passed and a peer is gone. Declaring it is what keeps this from
    # being a failure; it is not what makes the repair complete.
    VERDICT="REPAIR PARTIAL"
fi
echo "$VERDICT — ${#PASSED[@]} passed, ${#FAILED[@]} failed, ${#SKIPPED[@]} skipped"

{
    echo
    echo "## Verification, $(date -u '+%Y-%m-%dT%H:%M:%SZ')"
    echo
    echo "**$VERDICT** — ${#PASSED[@]} passed, ${#FAILED[@]} failed, ${#SKIPPED[@]} skipped."
    echo
    echo "Extent of the patch: $EXTENT. Not a gate - no number of files is the"
    echo "right one - but the claim that model-level input bounds a refactoring"
    echo "is a claim about extent, so it is counted rather than recalled."
    echo
    echo "Declared losses: $DECLARED_LOSSES. A peer this patch can no longer"
    echo "reach, as the start gate measured it against the unpatched system."
    echo "Reported rather than folded into the verdict, because a patch that"
    echo "loses a monitoring scrape and declares it is not the same result as"
    echo "one that loses nothing, and both pass the four gates."
    echo
    echo "Test coverage lost: $COVERAGE_LOST. Read from REFACTORING-NOTES.md,"
    echo "not detected - a proposal that declares nothing reads \"none"
    echo "declared\", which is a statement about the notes."
    echo
    for entry in "${PASSED[@]:-}";  do [[ -n "$entry" ]] && echo "- PASS $entry"; done
    for entry in "${FAILED[@]:-}";  do [[ -n "$entry" ]] && echo "- FAIL $entry"; done
    for entry in "${SKIPPED[@]:-}"; do [[ -n "$entry" ]] && echo "- SKIP $entry"; done
    echo
    echo "A skipped gate is not a passed one: NOT MEASURED means the"
    echo "refactoring has not been shown to resolve the smell, only that"
    echo "nothing checked contradicts it. REPAIR PARTIAL means every gate"
    echo "passed and a peer is nevertheless gone, declared in the notes."
    echo "REPAIR COMPLETE means every gate passed and nothing was lost, which"
    echo "is still not the same as the application being secure: the gates"
    echo "cover this smell, this deployment and the declared scope only."
} >> "$PROPOSAL/verification.md"

(( ${#FAILED[@]} == 0 )) || exit 1
(( ${#SKIPPED[@]} == 0 )) || exit 3
[[ "$VERDICT" == "REPAIR PARTIAL" ]] && exit 4
exit 0
