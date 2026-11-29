package io.github.lutin11.launchermodular

import java.util.Locale
import kotlin.math.abs
import kotlin.math.pow
import kotlin.math.round

/**
 * Small arithmetic evaluator used by the Home search bar. It supports the
 * usual operators (+ - * / % ^), parentheses, unary signs and decimal
 * numbers. Returns null when the text is not an operation or cannot be
 * evaluated (for example a division by zero).
 */
object Calculator {

    fun evaluate(input: String): Double? {
        val text = input.replace(" ", "").replace("×", "*").replace("÷", "/")
            .replace(",", ".")
        if (text.isEmpty() || text.none { it.isDigit() })
            return null
        if (text.any { !it.isDigit() && it !in ".+-*/%^()" })
            return null
        // A lone number is not an operation: show the result only when there
        // is an operator (a leading sign alone does not count) or parentheses.
        if (!text.drop(1).any { it in "+-*/%^" } && !text.contains('('))
            return null
        return try {
            val value = Parser(text).parse()
            if (value.isFinite()) value else null
        } catch (error: Exception) {
            null
        }
    }

    fun format(value: Double): String {
        if (abs(value - round(value)) < 1e-9 && abs(value) < 1e15)
            return value.toLong().toString()
        return String.format(Locale.US, "%.6f", value)
            .trimEnd('0')
            .trimEnd('.')
    }

    private class Parser(private val text: String) {
        private var position = 0

        fun parse(): Double {
            val value = expression()
            if (position != text.length)
                throw IllegalArgumentException("Unexpected character")
            return value
        }

        private fun expression(): Double {
            var value = term()
            while (true) {
                when (peek()) {
                    '+' -> { position++; value += term() }
                    '-' -> { position++; value -= term() }
                    else -> return value
                }
            }
        }

        private fun term(): Double {
            var value = power()
            while (true) {
                when (peek()) {
                    '*' -> { position++; value *= power() }
                    '/' -> {
                        position++
                        val divisor = power()
                        if (divisor == 0.0) throw ArithmeticException("Division by zero")
                        value /= divisor
                    }
                    '%' -> {
                        position++
                        val divisor = power()
                        if (divisor == 0.0) throw ArithmeticException("Division by zero")
                        value %= divisor
                    }
                    else -> return value
                }
            }
        }

        private fun power(): Double {
            val base = unary()
            if (peek() == '^') {
                position++
                return base.pow(power())
            }
            return base
        }

        private fun unary(): Double = when (peek()) {
            '+' -> { position++; unary() }
            '-' -> { position++; -unary() }
            else -> primary()
        }

        private fun primary(): Double {
            if (peek() == '(') {
                position++
                val value = expression()
                if (peek() != ')') throw IllegalArgumentException("Missing parenthesis")
                position++
                return value
            }
            return number()
        }

        private fun number(): Double {
            val start = position
            while (position < text.length &&
                (text[position].isDigit() || text[position] == '.')
            ) {
                position++
            }
            if (start == position)
                throw IllegalArgumentException("Number expected")
            return text.substring(start, position).toDouble()
        }

        private fun peek(): Char? = if (position < text.length) text[position] else null
    }
}
