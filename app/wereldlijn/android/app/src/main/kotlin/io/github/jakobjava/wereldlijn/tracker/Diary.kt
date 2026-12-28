/*
 * The files the tracker writes: a journal for each day in the app's own folder,
 * put on the disk as it comes in, and the day's GPX in the folder a sync app
 * carries to the computer, made from it and written whole (ADR 2).
 */
package io.github.jakobjava.wereldlijn.tracker

import android.content.Context
import android.content.SharedPreferences
import android.os.Environment
import android.util.Log
import java.io.File
import java.io.FileOutputStream
import java.io.IOException
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId

class Diary(context: Context) {
    private val journals = File(context.filesDir, "journal").apply { mkdirs() }
    private val batteries = File(context.filesDir, "battery").apply { mkdirs() }
    private val names: SharedPreferences =
        context.getSharedPreferences("diary", Context.MODE_PRIVATE)
    private var begin: String? = null
    private val unsaved = LinkedHashSet<File>()

    init {
        // What a crash or an empty battery kept from being saved.
        journals.listFiles()?.sorted()?.let(unsaved::addAll)
    }

    /** Puts [records] on the disk, and gives them as lines. */
    fun write(records: List<Record>): List<String> {
        val lines = records.map(Gpx::line)
        val byDay = LinkedHashMap<File, StringBuilder>()
        for (line in lines) {
            val time = Gpx.timeOf(line)
            if (time == null) {
                begin = line
                continue
            }
            val text = byDay.getOrPut(journal(dayOf(time)), ::StringBuilder)
            begin?.let { text.append(it).append('\n') }
            begin = null
            text.append(line).append('\n')
        }
        for ((file, text) in byDay) {
            FileOutputStream(file, true).use {
                it.write(text.toString().toByteArray())
                it.fd.sync()
            }
            unsaved += file
        }
        return lines
    }

    /** The place of the stay the last journal ends in, if it ends in one. */
    fun lastRest(): Spot? {
        val file = journals.listFiles()?.maxOrNull() ?: return null
        val parts = file.readLines().lastOrNull()?.split(' ') ?: return null
        if (parts[0] != "r" || parts.size != 4) return null
        return Spot(
            parts[2].toDoubleOrNull() ?: return null,
            parts[3].toDoubleOrNull() ?: return null,
        )
    }

    /** Notes how full the battery is, for what each way of tracking costs. */
    fun battery(line: String, time: Long) {
        val month = dayOf(time).toString().substring(0, 7)
        val file = File(batteries, "$month.csv")
        val head = if (file.exists()) "" else "time,state,percent,microamphours,charging,screen\n"
        file.appendText("$head${Instant.ofEpochMilli(time)},$line\n")
        unsaved += file
    }

    /** Makes the files in the folder as new as what was measured. */
    fun save() {
        val today = journal(dayOf(System.currentTimeMillis()))
        for (file in unsaved.toList()) {
            try {
                if (file.parentFile == batteries) {
                    put(File(folder, "battery"), file.name, file.readText())
                } else {
                    val day = file.nameWithoutExtension
                    val text = file.useLines(block = Gpx::of)
                    put(File(folder, "lines/${day.substring(0, 4)}"), "$day.gpx", text)
                    // A day that is over needs no journal any more.
                    if (file < today) file.delete()
                }
                unsaved -= file
            } catch (error: IOException) {
                // Kept, and tried again the next time.
                Log.w("wereldlijn", "Not saved: ${file.name}", error)
            }
        }
    }

    /** Writes [text] beside the file, and then puts it in its place. */
    private fun put(inside: File, name: String, text: String) {
        inside.mkdirs()
        val file = names.getString(name, null)?.let { File(inside, it) } ?: claim(inside, name)
        val beside = File(inside, ".${file.name}.part")
        FileOutputStream(beside).use {
            it.write(text.toByteArray())
            it.fd.sync()
        }
        if (!beside.renameTo(file)) throw IOException("${file.name} can't be put in its place")
        // In the shared folders Android goes on giving the time of the file that was
        // there before. What syncs the folder would take the new one for the old.
        file.setLastModified(System.currentTimeMillis())
    }

    /**
     * A name nobody has yet. One that is there already is from before the app was
     * installed anew, and mustn't be written over.
     */
    private fun claim(inside: File, name: String): File {
        val stem = name.substringBeforeLast('.')
        val ending = name.substringAfterLast('.')
        for (count in 1..99) {
            val file = File(inside, if (count == 1) name else "$stem-$count.$ending")
            val made = try {
                file.createNewFile()
            } catch (_: IOException) {
                false
            }
            if (made) {
                names.edit().putString(name, file.name).apply()
                return file
            }
        }
        throw IOException("$inside can't be written to")
    }

    private fun journal(day: LocalDate) = File(journals, "$day.log")

    private fun dayOf(time: Long): LocalDate =
        Instant.ofEpochMilli(time).atZone(ZoneId.systemDefault()).toLocalDate()

    companion object {
        /** Where the line is kept: a plain folder other apps can read. */
        val folder: File
            get() = File(
                Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOCUMENTS),
                "wereldlijn",
            )
    }
}
