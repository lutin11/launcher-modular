package io.github.lutin11.launchermodular

import android.content.Context
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.LinkAnnotation
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.withLink
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

class MarkdownTutorialStore(context: Context) {

    private val preferences =
        context.getSharedPreferences("launcher_markdown_help", Context.MODE_PRIVATE)

    fun hasSeen(): Boolean = preferences.getBoolean("seen", false)

    fun markSeen() {
        preferences.edit().putBoolean("seen", true).apply()
    }
}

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
                isTableStart(lines, index) -> {
                    val headers = splitTableRow(line)
                    val separators = splitTableRow(lines[index + 1])
                    val alignments = separators.map { separator ->
                        when {
                            separator.startsWith(":") && separator.endsWith(":") ->
                                TextAlign.Center
                            separator.endsWith(":") -> TextAlign.Right
                            else -> TextAlign.Left
                        }
                    }
                    val rows = mutableListOf<List<String>>()
                    var rowIndex = index + 2
                    while (rowIndex < lines.size &&
                        lines[rowIndex].isNotBlank() &&
                        lines[rowIndex].contains('|')
                    ) {
                        rows.add(splitTableRow(lines[rowIndex]))
                        rowIndex++
                    }
                    MarkdownTable(
                        headers = headers,
                        alignments = alignments,
                        rows = rows,
                        linkColor = linkColor,
                        codeBackground = codeBackground,
                        textColor = textColor
                    )
                    index = rowIndex - 1
                }
                line.matches(Regex("^\\s*([-*_])(\\s*\\1){2,}\\s*$")) -> {
                    Box(
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(vertical = 4.dp)
                            .height(1.dp)
                            .background(mutedColor.copy(alpha = 0.5f))
                    )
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
                line.matches(Regex("^[-*+] \\[[ xX]\\] .*")) -> {
                    val checked = line[3].equals('x', ignoreCase = true)
                    val content = line.drop(6).trimStart()
                    Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        Text(
                            text = if (checked) "☑" else "☐",
                            color = if (checked) linkColor else mutedColor,
                            fontSize = 14.sp
                        )
                        Text(
                            text = inlineMarkdown(content, linkColor, codeBackground),
                            color = if (checked) mutedColor else textColor,
                            fontSize = 14.sp,
                            textDecoration = if (checked)
                                TextDecoration.LineThrough
                            else
                                null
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

@Composable
fun MarkdownTutorialDialog(onDismiss: () -> Unit) {
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.markdown_help_title)) },
        text = {
            Column(
                modifier = Modifier
                    .heightIn(max = 460.dp)
                    .verticalScroll(rememberScrollState()),
                verticalArrangement = Arrangement.spacedBy(6.dp)
            ) {
                Text(
                    text = stringResource(R.string.markdown_help_intro),
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    fontSize = 12.sp
                )
                MarkdownHelpRow(
                    syntaxRes = R.string.markdown_example_bold,
                    descriptionRes = R.string.markdown_help_bold
                )
                MarkdownHelpRow(
                    syntaxRes = R.string.markdown_example_italic,
                    descriptionRes = R.string.markdown_help_italic
                )
                MarkdownHelpRow(
                    syntaxRes = R.string.markdown_example_headings,
                    descriptionRes = R.string.markdown_help_heading_levels
                )
                MarkdownHelpRow(
                    syntaxRes = R.string.markdown_example_bullet,
                    descriptionRes = R.string.markdown_help_bullet
                )
                MarkdownHelpRow(
                    syntaxRes = R.string.markdown_example_numbered,
                    descriptionRes = R.string.markdown_help_numbered
                )
                MarkdownHelpRow(
                    syntaxRes = R.string.markdown_example_link,
                    descriptionRes = R.string.markdown_help_link
                )
                MarkdownHelpRow(
                    syntaxRes = R.string.markdown_example_task_list,
                    descriptionRes = R.string.markdown_help_task_list
                )
                MarkdownHelpRow(
                    syntaxRes = R.string.markdown_example_quote,
                    descriptionRes = R.string.markdown_help_quote
                )
                MarkdownHelpRow(
                    syntaxRes = R.string.markdown_example_table,
                    descriptionRes = R.string.markdown_help_table
                )
                MarkdownHelpRow(
                    syntaxRes = R.string.markdown_example_strikethrough,
                    descriptionRes = R.string.markdown_help_strikethrough
                )
                MarkdownHelpRow(
                    syntaxRes = R.string.markdown_example_horizontal_rule,
                    descriptionRes = R.string.markdown_help_horizontal_rule
                )
                MarkdownHelpRow(
                    syntaxRes = R.string.markdown_example_inline_code,
                    descriptionRes = R.string.markdown_help_inline_code
                )
                MarkdownHelpRow(
                    syntaxRes = R.string.markdown_example_code_block,
                    descriptionRes = R.string.markdown_help_code_block
                )
            }
        },
        confirmButton = {
            TextButton(onClick = onDismiss) {
                Text(stringResource(R.string.markdown_help_got_it))
            }
        }
    )
}

@Composable
private fun MarkdownHelpRow(syntaxRes: Int, descriptionRes: Int) {
    val syntax = stringResource(syntaxRes)
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(6.dp))
            .background(MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.55f))
            .padding(horizontal = 8.dp, vertical = 6.dp)
    ) {
        Text(
            text = stringResource(descriptionRes),
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            fontSize = 11.sp
        )
        Text(
            text = syntax,
            color = MaterialTheme.colorScheme.primary,
            fontFamily = FontFamily.Monospace,
            fontSize = 13.sp,
            modifier = Modifier.padding(top = 2.dp)
        )
        Surface(
            color = MaterialTheme.colorScheme.surface,
            shape = RoundedCornerShape(4.dp),
            modifier = Modifier
                .fillMaxWidth()
                .padding(top = 4.dp)
        ) {
            MarkdownPreview(
                markdown = syntax,
                modifier = Modifier.padding(8.dp)
            )
        }
    }
}

private fun splitTableRow(line: String): List<String> {
    var value = line.trim()
    if (value.startsWith("|"))
        value = value.drop(1)
    if (value.endsWith("|"))
        value = value.dropLast(1)
    return value.split("|").map { it.trim() }
}

private fun isTableStart(lines: List<String>, index: Int): Boolean {
    if (index + 1 >= lines.size)
        return false
    if (!lines[index].contains('|'))
        return false
    val separator = splitTableRow(lines[index + 1])
    return separator.isNotEmpty() && separator.all {
        it.matches(Regex("^:?-{3,}:?$"))
    }
}

@Composable
private fun MarkdownTable(
    headers: List<String>,
    alignments: List<TextAlign>,
    rows: List<List<String>>,
    linkColor: Color,
    codeBackground: Color,
    textColor: Color
) {
    val columns = maxOf(
        headers.size,
        alignments.size,
        rows.maxOfOrNull { it.size } ?: 0
    ).coerceAtLeast(1)
    val outline = MaterialTheme.colorScheme.outline
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(6.dp))
            .border(
                width = 1.dp,
                color = outline.copy(alpha = 0.5f),
                shape = RoundedCornerShape(6.dp)
            )
    ) {
        MarkdownTableRow(
            cells = headers,
            columns = columns,
            alignments = alignments,
            header = true,
            linkColor = linkColor,
            codeBackground = codeBackground,
            textColor = textColor
        )
        rows.forEach { row ->
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .height(1.dp)
                    .background(outline.copy(alpha = 0.3f))
            )
            MarkdownTableRow(
                cells = row,
                columns = columns,
                alignments = alignments,
                header = false,
                linkColor = linkColor,
                codeBackground = codeBackground,
                textColor = textColor
            )
        }
    }
}

@Composable
private fun MarkdownTableRow(
    cells: List<String>,
    columns: Int,
    alignments: List<TextAlign>,
    header: Boolean,
    linkColor: Color,
    codeBackground: Color,
    textColor: Color
) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .background(
                if (header)
                    MaterialTheme.colorScheme.surfaceVariant
                else
                    Color.Transparent
            ),
        verticalAlignment = Alignment.Top
    ) {
        for (column in 0 until columns) {
            Text(
                text = inlineMarkdown(
                    cells.getOrElse(column) { "" },
                    linkColor,
                    codeBackground
                ),
                color = textColor,
                fontSize = 12.sp,
                fontWeight = if (header) FontWeight.Bold else FontWeight.Normal,
                textAlign = alignments.getOrElse(column) { TextAlign.Left },
                modifier = Modifier
                    .weight(1f)
                    .padding(horizontal = 6.dp, vertical = 4.dp)
            )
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
            text.startsWith("~~", index) -> {
                val end = text.indexOf("~~", index + 2)
                if (end > index + 2) {
                    withStyle(SpanStyle(textDecoration = TextDecoration.LineThrough)) {
                        append(inlineMarkdown(
                            text.substring(index + 2, end),
                            linkColor,
                            codeBackground
                        ))
                    }
                    index = end + 2
                } else {
                    append("~~")
                    index += 2
                }
            }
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
