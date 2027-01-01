// Markdown rendering of the Notes page (qml/pages/notes/markdown.js).
//
// Qt 5.12 has no Text.MarkdownText, so the page renders its notes through this
// pure library into the HTML subset QQuickText understands. The content is
// user input: every test below checks both rendering and escaping, because a
// note must never be able to inject markup or an unsafe link.
//
// Inputs are dedicated literals written for this test file; expected outputs
// are the exact HTML contract the rich-text item receives.

import assert from "node:assert/strict"
import { loadLibrary } from "./harnais.mjs"

const Markdown = loadLibrary("qml/pages/notes/markdown.js",
                             ["escapeHtml", "escapeAttribute", "safeUrl",
                              "inline", "toRichText"])

export default {
    "html special characters are escaped": () => {
        assert.equal(Markdown.escapeHtml("a & b < c > d"), "a &amp; b &lt; c &gt; d")
        assert.equal(Markdown.escapeAttribute('a "quoted" & <b>'),
                     "a &quot;quoted&quot; &amp; &lt;b&gt;")
    },

    "only http, https and mailto URLs are safe": () => {
        assert.equal(Markdown.safeUrl("https://example.test/a"), "https://example.test/a")
        assert.equal(Markdown.safeUrl("  http://example.test/a  "), "http://example.test/a")
        assert.equal(Markdown.safeUrl("mailto:user@example.test"), "mailto:user@example.test")
        assert.equal(Markdown.safeUrl("javascript:alert(1)"), "")
        assert.equal(Markdown.safeUrl("data:text/html,<script>"), "")
        assert.equal(Markdown.safeUrl("/relative"), "")
    },

    "raw html from a note is escaped": () => {
        assert.equal(Markdown.toRichText("<script>alert(1)</script>"),
                     "<p>&lt;script&gt;alert(1)&lt;/script&gt;</p>")
        assert.equal(Markdown.inline("<img src=x onerror=alert(1)>"),
                     "&lt;img src=x onerror=alert(1)&gt;")
    },

    "unsafe links stay plain text, safe links become anchors": () => {
        assert.equal(Markdown.inline("[click](javascript:alert(1))"),
                     "[click](javascript:alert(1))")
        assert.equal(Markdown.inline("[site](https://example.test/a)"),
                     '<a href="https://example.test/a">site</a>')
    },

    "quotes in an accepted link attribute are escaped": () => {
        assert.equal(Markdown.inline('[x](https://example.test/a"onclick="x)'),
                     '<a href="https://example.test/a&quot;onclick=&quot;x">x</a>')
    },

    "inline code is not interpreted as markup": () => {
        assert.equal(Markdown.inline("`**not bold** <b>`"),
                     "<code>**not bold** &lt;b&gt;</code>")
        assert.equal(Markdown.inline("`[x](https://example.test)`"),
                     "<code>[x](https://example.test)</code>")
    },

    "emphasis, strike-through and headings are rendered": () => {
        assert.equal(Markdown.inline("**bold** *italic* ~~gone~~"),
                     "<b>bold</b> <i>italic</i> <s>gone</s>")
        assert.equal(Markdown.toRichText("## Title"), "<h2>Title</h2>")
        assert.equal(Markdown.toRichText("###### Small"), "<h6>Small</h6>")
    },

    "paragraphs, quotes and lists follow the supported subset": () => {
        assert.equal(Markdown.toRichText("one\ntwo\n\nthree"),
                     "<p>one<br/>two</p><p>three</p>")
        assert.equal(Markdown.toRichText("> quoted"), "<p><i>quoted</i></p>")
        assert.equal(Markdown.toRichText("- one\n- two\n1. first\n2. second"),
                     "<ul><li>one</li><li>two</li></ul>"
                     + "<ol><li>first</li><li>second</li></ol>")
    },

    "fenced code keeps its lines escaped and literal": () => {
        assert.equal(Markdown.toRichText("```\n<b>raw</b>\n**not bold**\n```"),
                     "<pre><code>&lt;b&gt;raw&lt;/b&gt;\n**not bold**\n</code></pre>")
    },

    "a markdown table becomes an html table": () => {
        const markdown = "| a | b |\n|---|:---:|\n| 1 | 2 |\n| x | |"
        assert.equal(
            Markdown.toRichText(markdown),
            '<table border="1" cellspacing="0" cellpadding="4">'
            + "<tr><th>a</th><th>b</th></tr>"
            + "<tr><td>1</td><td>2</td></tr>"
            + "<tr><td>x</td><td></td></tr>"
            + "</table>")
    },

    "a horizontal rule is rendered as a visible text rule": () => {
        assert.equal(Markdown.toRichText("---"), "<p>──────────</p>")
        assert.equal(Markdown.toRichText("- - -"), "<p>──────────</p>")
    },

    "empty content renders an empty string and CRLF is normalised": () => {
        assert.equal(Markdown.toRichText(""), "")
        assert.equal(Markdown.toRichText(undefined), "")
        assert.equal(Markdown.toRichText("a\r\nb"), "<p>a<br/>b</p>")
    }
}
