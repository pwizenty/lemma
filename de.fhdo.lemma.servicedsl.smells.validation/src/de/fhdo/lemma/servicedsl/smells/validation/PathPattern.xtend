package de.fhdo.lemma.servicedsl.smells.validation

import java.util.List

/**
 * Whether a path pattern of a Spring Security rule covers an operation's
 * endpoint.
 *
 * The one piece of Spring's semantics the smell decision needs: a rule names
 * ``/customers/**`` and an operation answers under ``/customers/{id}``, and
 * whether the first covers the second is a judgement about which operations a
 * rule guards - so it is made here, on the LEMMA side (ADR-0009), and the
 * reconstruction reports the pattern as written.
 *
 * The subset of ``AntPathMatcher`` the sample systems use, matched segment by
 * segment: ``**`` spans any number of segments including none, ``*`` any run
 * of characters inside one segment, ``?`` one character, and a ``{variable}``
 * on either side is one opaque segment. What this does not do is as
 * deliberate as what it does: no regex matchers, no ``{var:regex}``, no
 * suffix patterns - a rule written that way is reported by the reader as
 * ``unresolved`` before it reaches here.
 *
 * @author <a href="mailto:philip.wizenty@fh-dortmund.de">Philip Wizenty</a>
 */
class PathPattern {
    static val ANY_SEGMENTS = "**"

    /**
     * Whether the pattern covers the path.
     *
     * @param pattern the rule's pattern, as written
     * @param path the operation's address, as the model states it
     * @return true where a request to the path matches the rule
     */
    static def boolean matches(String pattern, String path) {
        if (pattern === null || path === null) {
            return false
        }
        return match(segments(pattern), 0, segments(path), 0)
    }

    private static def boolean match(List<String> pattern, int p, List<String> path, int s) {
        if (p == pattern.size) {
            return s == path.size
        }
        val segment = pattern.get(p)
        if (segment == ANY_SEGMENTS) {
            // Zero or more segments: try every split, shortest first.
            for (var skip = s; skip <= path.size; skip++) {
                if (match(pattern, p + 1, path, skip)) {
                    return true
                }
            }
            return false
        }
        if (s == path.size) {
            return false
        }
        return segmentMatches(segment, path.get(s)) && match(pattern, p + 1, path, s + 1)
    }

    /**
     * One segment of the pattern against one segment of the path.
     *
     * A variable on either side stands for any one segment: ``{id}`` in the
     * operation's address is bound at runtime, and a pattern's ``{var}`` is
     * Spring's own way of saying the same.
     */
    private static def boolean segmentMatches(String pattern, String segment) {
        if (isVariable(pattern) || isVariable(segment)) {
            return true
        }
        return glob(pattern, 0, segment, 0)
    }

    /**
     * Xtend has no character literal, so the pattern is walked as
     * one-character strings.
     */
    private static def boolean glob(String pattern, int p, String text, int t) {
        if (p == pattern.length) {
            return t == text.length
        }
        val character = pattern.substring(p, p + 1)
        if (character == "*") {
            for (var skip = t; skip <= text.length; skip++) {
                if (glob(pattern, p + 1, text, skip)) {
                    return true
                }
            }
            return false
        }
        if (t == text.length) {
            return false
        }
        if (character == "?" || character == text.substring(t, t + 1)) {
            return glob(pattern, p + 1, text, t + 1)
        }
        return false
    }

    private static def boolean isVariable(String segment) {
        return segment.length > 1 && segment.startsWith("{") && segment.endsWith("}")
    }

    /**
     * The segments of a path, empty segments dropped so that ``/a/`` and
     * ``/a`` and ``a`` are one path - which is how both Spring and the models
     * read them, an address being relative to the element above it.
     */
    static def List<String> segments(String path) {
        return path.split("/").filter[!empty].toList
    }

    /**
     * An operation's full address: the interface's address and the
     * operation's own, joined as Spring and LEMMA both read them - relative,
     * the second below the first.
     */
    static def String join(String interfaceAddress, String operationAddress) {
        val parts = newLinkedList
        if (interfaceAddress !== null) {
            parts.addAll(segments(interfaceAddress))
        }
        if (operationAddress !== null) {
            parts.addAll(segments(operationAddress))
        }
        return "/" + parts.join("/")
    }
}
