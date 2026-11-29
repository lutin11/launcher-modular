package io.github.lutin11.launchermodular

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.LinkAnnotation
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.withLink
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

@Composable
fun MarkdownPreview(markdown: String, modifier: Modifier = Modifier) {
    val textColor = MaterialTheme.colorScheme.onBackground
    val mutedColor = MaterialTheme.colorScheme.onSurfaceVariant
    val linkColor = MaterialTheme.colorScheme.primary
    val codeBackground = MaterialTheme.colorScheme.surfaceVariant

    Column(
        modifier = modifier.fillMaxWidth(),
        verticalArrangement = Arrangement.spacedBy(4.dp)
    ) {
        val lines = markdown.lines()
        var index = 0
        while (index < lines.size) {
            val line = lines[index]
            when {
                line.startsWith("```") -> {
                    val code = mutableListOf<String>()
                    index++
                    while (index < lines.size && !lines[index].startsWith("```")) {
                        code.add(lines[index])
                        index++
                    }
                    Surface(
                        color = codeBackground,
                        shape = RoundedCornerShape(8.dp),
                        modifier = Modifier.fillMaxWidth()
                    ) {
                        Text(
                            text = code.joinToString("\n"),
                            color = textColor,
                            fontFamily = FontFamily.Monospace,
                            fontSize = 12.sp,
                            modifier = Modifier.padding(8.dp)
                        )
                    }
                }
                line.matches(Regex("^#{1,6} .*")) -> {
                    val level = line.takeWhile { it == '#' }.length
                    val content = line.drop(level).trimStart()
                    Text(
                        text = inlineMarkdown(content, linkColor, codeBackground),
                        color = textColor,
                        fontSize = when (level) {
                            1 -> 22.sp
                            2 -> 19.sp
                            3 -> 17.sp
                            else -> 15.sp
                        },
                        fontWeight = FontWeight.Bold
                    )
                }
                line.startsWith("> ") -> {
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .height(IntrinsicSize.Min),
                        horizontalArrangement = Arrangement.spacedBy(8.dp)
                    ) {
                        Box(
                            modifier = Modifier
                                .width(2.dp)
                                .fillMaxHeight()
                                .background(linkColor)
                        )
                        Text(
                            text = inlineMarkdown(
                                line.removePrefix("> "),
                                linkColor,
                                codeBackground
                            ),
                            color = mutedColor,
                            fontSize = 13.sp,
                            fontStyle = FontStyle.Italic
                        )
                    }
                }
                line.matches(Regex("^[-*+] .*")) -> {
                    Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        Text("•", color = mutedColor, fontSize = 14.sp)
                        Text(
                            text = inlineMarkdown(
                                line.drop(2),
                                linkColor,
                                codeBackground
                            ),
                            color = textColor,
                            fontSize = 14.sp
                        )
                    }
                }
                line.matches(Regex("^\\d+\\. .*")) -> {
                    val marker = line.substringBefore(' ')
                    Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        Text(marker, color = mutedColor, fontSize = 14.sp)
                        Text(
                            text = inlineMarkdown(
                                line.substringAfter(' '),
                                linkColor,
                                codeBackground
                            ),
                            color = textColor,
                            fontSize = 14.sp
                        )
                    }
                }
                line.isBlank() -> Spacer(Modifier.height(4.dp))
                else -> Text(
                    text = inlineMarkdown(line, linkColor, codeBackground),
                    color = textColor,
                    fontSize = 14.sp
                )
            }
            index++
        }
    }
}

private fun inlineMarkdown(
    text: String,
    linkColor: Color,
    codeBackground: Color
): AnnotatedString = buildAnnotatedString {
    var index = 0
    while (index < text.length) {
        when {
            text.startsWith("**", index) -> {
                val end = text.indexOf("**", index + 2)
                if (end > index + 2) {
                    withStyle(SpanStyle(fontWeight = FontWeight.Bold)) {
                        append(inlineMarkdown(text.substring(index + 2, end), linkColor, codeBackground))
                    }
                    index = end + 2
                } else {
                    append("**")
                    index += 2
                }
            }
            text[index] == '`' -> {
                val end = text.indexOf('`', index + 1)
                if (end > index + 1) {
                    withStyle(
                        SpanStyle(
                            fontFamily = FontFamily.Monospace,
                            background = codeBackground
                        )
                    ) {
                        append(text.substring(index + 1, end))
                    }
                    index = end + 1
                } else {
                    append('`')
                    index++
                }
            }
            text[index] == '[' -> {
                val close = text.indexOf("](", index + 1)
                val end = if (close > index) text.indexOf(')', close + 2) else -1
                if (close > index && end > close) {
                    val label = text.substring(index + 1, close)
                    val url = text.substring(close + 2, end)
                    withLink(LinkAnnotation.Url(url)) {
                        withStyle(
                            SpanStyle(
                                color = linkColor,
                                textDecoration = TextDecoration.Underline
                            )
                        ) {
                            append(label)
                        }
                    }
                    index = end + 1
                } else {
                    append('[')
                    index++
                }
            }
            text[index] == '*' || text[index] == '_' -> {
                val marker = text[index]
                val end = text.indexOf(marker, index + 1)
                if (end > index + 1) {
                    withStyle(SpanStyle(fontStyle = FontStyle.Italic)) {
                        append(inlineMarkdown(text.substring(index + 1, end), linkColor, codeBackground))
                    }
                    index = end + 1
                } else {
                    append(marker)
                    index++
                }
            }
            else -> {
                append(text[index])
                index++
            }
        }
    }
}

fun markdownToPlainText(markdown: String): String =
    markdown.lines().joinToString(" ") { line ->
        line.replace(Regex("^#{1,6}\\s*"), "")
            .replace(Regex("^>\\s*"), "")
            .replace(Regex("^[-*+]\\s+"), "")
            .replace(Regex("^\\d+\\.\\s+"), "")
            .replace(Regex("\\*\\*(.+?)\\*\\*"), "$1")
            .replace(Regex("\\*(.+?)\\*"), "$1")
            .replace(Regex("`(.+?)`"), "$1")
            .replace(Regex("\\[(.+?)]\\(.+?\\)"), "$1")
    }.replace(Regex("\\s+"), " ").trim()
