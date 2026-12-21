#!/usr/bin/env bash
#
# Run the headless tests of the bundles this fork owns, and fail if one fails.
#
# Two tests exist, and both are plain main() programs rather than JUnit tests:
#
#   de.fhdo.lemma.reconstruction.test.ReconstructionRegressionTest
#       generates models from recorded MRF output and compares them against
#       the accepted ones under de.fhdo.lemma.reconstruction/test/expected
#   de.fhdo.lemma.servicedsl.smells.test.SmellDetectionTest
#       judges the fixture models under de.fhdo.lemma.servicedsl.smells/test
#
# Each bundle is compiled the way its own script compiles it (reconstruct.sh,
# detect-smells.sh): the Xtend batch compiler and javac, with the classpath
# taken from an Eclipse installation, because this repository has no headless
# build. The compiled classes land in the same .headless/ folders those scripts
# use, so their --no-build and this one's see the same build.
#
# Usage:
#   tools/check.sh              compile both bundles, then run both tests
#   tools/check.sh --no-build   reuse the last compile
#
# Exit status: 0 when both tests pass, 1 when a compile or a test fails.
#
# Environment:
#   LEMMA_ECLIPSE   Eclipse installation to take the classpath from
#                   (default: /Applications/Eclipse DSL.app/Contents/Eclipse)
#   LEMMA_JAVA_HOME A JDK at least as new as the one Eclipse's JustJ runtime
#                   ships; without it, the Homebrew JDK is used when the one on
#                   the PATH is too old to read the Eclipse bundles

set -euo pipefail

WORKSPACE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ECLIPSE="${LEMMA_ECLIPSE:-/Applications/Eclipse DSL.app/Contents/Eclipse}"

# The Eclipse bundles are class files of the JDK Eclipse's own JustJ runtime
# ships - 25 at the time of writing - and a javac older than that cannot read
# them ("class file has wrong version"). The JDK macOS resolves through
# /usr/bin/javac is whichever is registered under /Library/Java, which need
# not be new enough. So an explicit LEMMA_JAVA_HOME wins; otherwise, when the
# javac on the PATH is older than the JustJ runtime, the Homebrew JDK is used
# if there is one. Nothing is changed outside this process.
required_java() {
    ls "$ECLIPSE/plugins" 2>/dev/null \
        | sed -nE 's/^org\.eclipse\.justj\.openjdk\.hotspot\.jre\.full_([0-9]+).*/\1/p' | head -1
}
javac_major() {
    "$1" -version 2>&1 | sed -nE 's/^javac ([0-9]+).*/\1/p'
}
if [[ -n "${LEMMA_JAVA_HOME:-}" ]]; then
    export PATH="$LEMMA_JAVA_HOME/bin:$PATH"
else
    REQUIRED_JAVA="$(required_java)"
    if [[ -n "$REQUIRED_JAVA" && "$(javac_major javac 2>/dev/null || echo 0)" -lt "$REQUIRED_JAVA" ]] \
        && [[ -x /opt/homebrew/opt/openjdk/bin/javac ]] \
        && [[ "$(javac_major /opt/homebrew/opt/openjdk/bin/javac)" -ge "$REQUIRED_JAVA" ]]; then
        export PATH="/opt/homebrew/opt/openjdk/bin:$PATH"
        echo "Using the Homebrew JDK $(javac_major javac): the Eclipse bundles need Java $REQUIRED_JAVA." >&2
    fi
fi

RECONSTRUCTION="$WORKSPACE/de.fhdo.lemma.reconstruction"
EXTRACTOR="$WORKSPACE/de.fhdo.lemma.servicedsl.extractor"
OPERATION_EXTRACTOR="$WORKSPACE/de.fhdo.lemma.operationdsl.extractor"
SMELLS="$WORKSPACE/de.fhdo.lemma.servicedsl.smells"
VALIDATION="$WORKSPACE/de.fhdo.lemma.servicedsl.smells.validation"
DIAGRAM="$WORKSPACE/de.fhdo.lemma.servicedsl.diagram"

BUILD_SOURCES=1
for argument in "$@"; do
    case "$argument" in
        --no-build) BUILD_SOURCES=0 ;;
        *) echo "Unknown option: $argument" >&2; exit 1 ;;
    esac
done

if [[ ! -d "$ECLIPSE/plugins" ]]; then
    echo "No Eclipse installation at: $ECLIPSE" >&2
    echo "Set LEMMA_ECLIPSE to one that has the Xtext and Xtend bundles." >&2
    exit 1
fi

# The jars of the languages, the modelling framework and the runtime they need.
# Not every plugin of the installation: unrelated ones register service providers
# that take over the JVM's file system or logging and make the compiler fail.
eclipse_classpath() {
    find "$ECLIPSE/plugins" -maxdepth 1 -name "*.jar" ! -name "*.source_*" \
        | grep -E "/(org\.eclipse\.(xtext|xtend|emf|equinox\.common|equinox\.registry\
|equinox\.preferences|core\.runtime|core\.jobs|core\.commands|core\.contenttype\
|core\.resources|core\.filesystem|core\.expressions|core\.databinding|osgi|jdt\.core\
|text|jface|swt|ui|e4\.ui|e4\.core)|com\.google\.(guava|inject)|javax\.inject\
|jakarta\.inject|jakarta\.annotation-api_3|org\.antlr|org\.apache\.(log4j|commons)\
|javax\.annotation|org\.objectweb|org\.osgi)" \
        | grep -v "jakarta.inject-api_1" \
        | tr '\n' ':'
}

COMPILER_CP="$(eclipse_classpath)"
ALL_BINS="$(find "$WORKSPACE" -maxdepth 2 -type d -name bin | tr '\n' ':')"

# The classpath of one bundle: the Eclipse jars, the Eclipse-built bin/ of
# every workspace bundle except the ones compiled here, and the bundle's own
# jars. A project compiled below must not also reach the classpath through its
# bin/: the same class twice makes Xtend resolve the stale copy, which surfaces
# as "cannot convert from Finding to Finding" or as a method that plainly
# exists being reported undefined.
#   $1  the bundle whose lib/ jars are added, if it has any
#   $2… the projects compiled from source
bundle_classpath() {
    local bundle="$1"; shift
    local compiled
    compiled="$(printf '%s|' "$@" | sed 's/|$//; s/\./\\./g')"
    local bins
    bins="$(printf '%s' "$ALL_BINS" | tr ':' '\n' \
        | grep -vE "^($compiled)/bin/?$" | tr '\n' ':')"
    local libs=""
    if [[ -d "$bundle/lib" ]]; then
        libs="$(find "$bundle/lib" -name "*.jar" | tr '\n' ':')"
    fi
    printf '%s' "$COMPILER_CP$bins$libs"
}

# Compile the Xtend of the given projects, in order, into $build/classes.
#   $1  the build folder
#   $2  the classpath
#   $3… the projects, dependencies first
compile() {
    local build="$1" classpath="$2"; shift 2
    rm -rf "$build"
    mkdir -p "$build/classes"
    local project name generated
    for project in "$@"; do
        name="$(basename "$project")"
        # The output has to share a parent with the sources, so it is generated
        # beside them and the classes are moved out afterwards.
        generated="$project/.headless-src"
        rm -rf "$generated" && mkdir -p "$generated"

        # The Xtend compiler reports an error and still exits zero, so its log
        # and what it produced are what say whether it worked. $build/classes
        # comes first so that a bundle compiled a moment ago wins over any
        # older copy of the same classes.
        java -cp "$COMPILER_CP" org.eclipse.xtend.core.compiler.batch.Main \
            -cp "$build/classes:$classpath" -d "$generated" "$project/src" \
            > "$build/$name.log" 2>&1 || true
        if grep -qE "^ERROR" "$build/$name.log" \
            || [[ -z "$(find "$generated" -name "*.java" -print -quit)" ]]; then
            grep -A3 "^ERROR" "$build/$name.log" | sort -u >&2 || true
            echo "Xtend compilation of $name failed; see $build/$name.log" >&2
            rm -rf "$generated"
            return 1
        fi

        # --release matches Bundle-RequiredExecutionEnvironment, so a method
        # newer than the bundle's Java fails here rather than in the IDE.
        # javac's notes on deprecated and unchecked uses of the generated Java
        # are not this script's business; its exit status is.
        # shellcheck disable=SC2046
        if ! javac -nowarn -proc:none --release 11 -d "$build/classes" \
            -cp "$build/classes:$classpath" $(find "$generated" -name "*.java") \
            > "$build/$name.javac" 2>&1; then
            grep -E "error:|^[0-9]+ error" "$build/$name.javac" >&2 \
                || cat "$build/$name.javac" >&2
            echo "Java compilation of $name failed; see $build/$name.javac" >&2
            rm -rf "$generated"
            return 1
        fi
        rm -rf "$generated"
        echo "  $name compiled"
    done
}

# Run one test with its bundle as the working directory: both tests read their
# fixtures, and the reconstruction its technology models, relative to it.
#   $1  the bundle
#   $2  the classpath
#   $3  the test class
run_test() {
    local bundle="$1" classpath="$2" test="$3"
    echo
    echo "=== $test"
    if [[ ! -d "$bundle/.headless/classes" ]]; then
        echo "Nothing compiled in $bundle; run without --no-build first." >&2
        return 1
    fi
    (cd "$bundle" && java -cp "$bundle/.headless/classes:$classpath" "$test")
}

RECONSTRUCTION_CP="$(bundle_classpath "$RECONSTRUCTION" "$EXTRACTOR" "$OPERATION_EXTRACTOR" "$RECONSTRUCTION")"
SMELLS_CP="$(bundle_classpath "$SMELLS" "$VALIDATION" "$DIAGRAM" "$SMELLS")"

if [[ "$BUILD_SOURCES" == 1 ]]; then
    echo "Compiling the Xtend of the two extractors and the reconstruction bundle..."
    compile "$RECONSTRUCTION/.headless" "$RECONSTRUCTION_CP" "$EXTRACTOR" "$OPERATION_EXTRACTOR" "$RECONSTRUCTION"
    echo "Compiling the Xtend of the rule, the reader and the detector..."
    compile "$SMELLS/.headless" "$SMELLS_CP" "$VALIDATION" "$DIAGRAM" "$SMELLS"
fi

# Both tests run even when the first fails, so one run reports everything.
FAILED=()
run_test "$RECONSTRUCTION" "$RECONSTRUCTION_CP" \
    de.fhdo.lemma.reconstruction.test.ReconstructionRegressionTest \
    || FAILED+=(ReconstructionRegressionTest)
run_test "$SMELLS" "$SMELLS_CP" \
    de.fhdo.lemma.servicedsl.smells.test.SmellDetectionTest \
    || FAILED+=(SmellDetectionTest)

echo
if [[ ${#FAILED[@]} -gt 0 ]]; then
    echo "FAILED: ${FAILED[*]}" >&2
    exit 1
fi
echo "Both tests passed."
