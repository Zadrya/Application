// SPDX-License-Identifier: GPL-3.0-or-later

package io.github.zadrya.app

import java.nio.ByteBuffer
import java.nio.charset.CharacterCodingException

/** The file is not what this app writes. It says nothing of what is in it. */
class SurfaceFormatException : Exception()

/**
 * Reads JSON as strictly as `parseStrictJson` in Dart, as far as the surface
 * content needs it (docs/adr/0053-content-of-surfaces-outside-the-app.md).
 * `org.json` lets a key given twice, `1.0` for `1`, comments and more pass.
 *
 * A value is a [Map], a [List], a [String], a [Long], a [Boolean] or null. Like
 * `ios/Shared/StrictJSON.swift` it also refuses what no field of the format can
 * hold: a number with a fraction or an exponent, and too many levels.
 */
class StrictJson private constructor(private val text: String, private val maxDepth: Int) {
    private var position = 0

    /** The next character that is not white space, without taking it. */
    private fun next(): Char? {
        while (position < text.length && text[position] in WHITE_SPACE) position++
        return text.getOrNull(position)
    }

    /** Takes [character] if it comes next, after any white space. */
    private fun take(character: Char): Boolean {
        if (next() != character) return false
        position++
        return true
    }

    private fun value(depth: Int): Any? {
        if (depth > maxDepth) throw SurfaceFormatException()
        if (take('{')) return members(depth + 1)
        if (take('[')) return elements(depth + 1)
        if (take('"')) return string()
        for ((word, value) in WORDS) {
            if (text.startsWith(word, position)) {
                position += word.length
                return value
            }
        }
        return integer()
    }

    private fun members(depth: Int): Map<String, Any?> {
        val members = mutableMapOf<String, Any?>()
        if (take('}')) return members
        do {
            if (!take('"')) throw SurfaceFormatException()
            val key = string()
            if (key in members || !take(':')) throw SurfaceFormatException()
            members[key] = value(depth)
        } while (take(','))
        if (!take('}')) throw SurfaceFormatException()
        return members
    }

    private fun elements(depth: Int): List<Any?> {
        val elements = mutableListOf<Any?>()
        if (take(']')) return elements
        do {
            elements += value(depth)
        } while (take(','))
        if (!take(']')) throw SurfaceFormatException()
        return elements
    }

    /** Takes the next character inside a string. */
    private fun character(): Char = text.getOrNull(position++) ?: throw SurfaceFormatException()

    /** The rest of a string, after its opening quote. */
    private fun string(): String {
        val string = StringBuilder()
        while (true) {
            val character = character()
            when {
                character == '"' -> return string.toString()
                character < ' ' -> throw SurfaceFormatException()
                character == '\\' -> string.appendCodePoint(escaped())
                else -> string.append(character)
            }
        }
    }

    /** The code point of an escape, after its backslash. */
    private fun escaped(): Int {
        val character = character()
        if (character != 'u') return ESCAPES[character]?.code ?: throw SurfaceFormatException()
        val unit = hexadecimal()
        if (unit.isLowSurrogate()) throw SurfaceFormatException()
        if (!unit.isHighSurrogate()) return unit.code
        // The first half of a surrogate pair: the second must follow.
        if (character() != '\\' || character() != 'u') throw SurfaceFormatException()
        val low = hexadecimal()
        if (!low.isLowSurrogate()) throw SurfaceFormatException()
        return Character.toCodePoint(unit, low)
    }

    private fun hexadecimal(): Char {
        val digits = String(CharArray(4) { character() })
        // The radix conversion alone would take a sign, or digits of any script.
        if (digits.any { it !in HEXADECIMAL }) throw SurfaceFormatException()
        return digits.toInt(16).toChar()
    }

    /** An integer; what follows a fraction or an exponent is left, and refused. */
    private fun integer(): Long {
        val sign = if (take('-')) "-" else ""
        val digits = text.substring(position).takeWhile { it in '0'..'9' }
        position += digits.length
        if (digits.length > 1 && digits[0] == '0') throw SurfaceFormatException()
        return (sign + digits).toLongOrNull() ?: throw SurfaceFormatException()
    }

    companion object {
        private const val WHITE_SPACE = " \t\n\r"
        private const val HEXADECIMAL = "0123456789abcdefABCDEF"
        private val WORDS = listOf("true" to true, "false" to false, "null" to null)
        private val ESCAPES = mapOf(
            '"' to '"',
            '\\' to '\\',
            '/' to '/',
            'b' to '\b',
            'f' to '\u000C',
            'n' to '\n',
            'r' to '\r',
            't' to '\t'
        )

        /**
         * The one value in [bytes], which must be UTF-8 text. The content has
         * three levels; the tests read their vectors with a higher [maxDepth].
         */
        fun parse(bytes: ByteArray, maxDepth: Int = 3): Any? {
            val text = try {
                // Unlike String(bytes), a new decoder refuses what is not UTF-8.
                Charsets.UTF_8.newDecoder().decode(ByteBuffer.wrap(bytes)).toString()
            } catch (_: CharacterCodingException) {
                throw SurfaceFormatException()
            }
            val reader = StrictJson(text, maxDepth)
            val value = reader.value(depth = 0)
            if (reader.next() != null) throw SurfaceFormatException()
            return value
        }
    }
}
