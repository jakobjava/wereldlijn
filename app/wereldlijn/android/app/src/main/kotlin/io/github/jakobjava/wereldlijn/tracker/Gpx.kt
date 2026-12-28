/*
 * The line as it is kept (docs/file-format.md): one GPX file for each day, which
 * any program for maps can open. While a day goes on it is a journal, a line of
 * text for each thing measured, so that a crash loses nothing; the GPX is made
 * from that, whole.
 */
package io.github.jakobjava.wereldlijn.tracker

import java.time.Instant
import java.time.temporal.ChronoUnit
import java.util.Locale

object Gpx {
    /** [record] as a line of the journal. */
    fun line(record: Record): String = when (record) {
        is Record.Begin -> "b ${record.after.word}"
        is Record.Rest -> "r ${record.at} ${seven(record.spot.lat)} ${seven(record.spot.lon)}"
        is Record.Point -> record.fix.run {
            listOf(
                "p", time.toString(), seven(lat), seven(lon), one(near),
                height?.let(::one) ?: "-",
                speed?.let { String.format(Locale.ROOT, "%.2f", it) } ?: "-",
                heading?.let { String.format(Locale.ROOT, "%.0f", it) } ?: "-",
                record.steps?.toString() ?: "-",
            ).joinToString(" ")
        }
    }

    /** When what is on [line] was, or null where it says no time. */
    fun timeOf(line: String): Long? =
        if (line.startsWith("b")) null else line.split(' ').getOrNull(1)?.toLongOrNull()

    /**
     * The whole file for a day, from the [lines] of its journal. One that can't be
     * read, cut short as the phone went off, is left out.
     */
    fun of(lines: Sequence<String>): String = buildString {
        append("<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n")
        append("<gpx version=\"1.1\" creator=\"wereldlijn\"")
        append(" xmlns=\"http://www.topografix.com/GPX/1/1\"")
        append(" xmlns:w=\"https://github.com/jakobjava/wereldlijn\">\n<trk>\n")
        var after: String? = "day"
        var open = false
        fun close() {
            if (!open) return
            append("<extensions><w:after>").append(after).append("</w:after></extensions>\n")
            append("</trkseg>\n")
            open = false
        }
        for (line in lines) {
            val parts = line.split(' ')
            if (parts[0] == "b" && parts.size == 2) {
                close()
                after = parts[1]
                continue
            }
            val point = point(parts) ?: continue
            if (!open) append("<trkseg>\n")
            open = true
            append(point)
        }
        close()
        append("</trk>\n</gpx>\n")
    }

    private fun point(parts: List<String>): String? {
        val rest = parts[0] == "r" && parts.size == 4
        if (!rest && !(parts[0] == "p" && parts.size == 9)) return null
        val time = parts[1].toLongOrNull() ?: return null
        val lat = parts[2].toDoubleOrNull() ?: return null
        val lon = parts[3].toDoubleOrNull() ?: return null
        return buildString {
            append("<trkpt lat=\"").append(seven(lat)).append("\" lon=\"").append(seven(lon))
            append("\">")
            if (!rest && parts[5] != "-") append("<ele>").append(parts[5]).append("</ele>")
            val at = Instant.ofEpochMilli(time).truncatedTo(ChronoUnit.MILLIS)
            append("<time>").append(at).append("</time><extensions><w:m")
            if (rest) {
                append(" still=\"1\"")
            } else {
                append(" near=\"").append(parts[4]).append('"')
                if (parts[6] != "-") append(" speed=\"").append(parts[6]).append('"')
                if (parts[7] != "-") append(" heading=\"").append(parts[7]).append('"')
                if (parts[8] != "-") append(" steps=\"").append(parts[8]).append('"')
            }
            append("/></extensions></trkpt>\n")
        }
    }

    private fun seven(degrees: Double) = String.format(Locale.ROOT, "%.7f", degrees)
    private fun one(metres: Number) = String.format(Locale.ROOT, "%.1f", metres.toDouble())
}
