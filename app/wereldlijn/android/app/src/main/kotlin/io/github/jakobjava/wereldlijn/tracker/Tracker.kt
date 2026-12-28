/*
 * What decides when the phone looks where it is (ADR 3). It takes what the
 * sensors say as events and gives back what to write down and what it wants to
 * hear next. It knows nothing of Android, files or clocks, so that a whole day
 * can be played through it in a test.
 *
 * Its one idea: the satellites are listened to every second while one moves,
 * and not at all while one doesn't. What is cheap (Wi-Fi, the chip that notices
 * movement, the one that counts steps) says when to begin and when to stop.
 */
package io.github.jakobjava.wereldlijn.tracker

import kotlin.math.cos
import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.min

/** One place the satellites gave. [at] counts from when the phone started. */
data class Fix(
    val at: Long,
    val time: Long,
    val lat: Double,
    val lon: Double,
    val near: Float,
    val height: Double? = null,
    val speed: Float? = null,
    val heading: Float? = null,
)

data class Spot(val lat: Double, val lon: Double) {
    /** How far it is to [other], in metres, for places near each other. */
    fun to(other: Spot): Double {
        val metres = 111_195.0
        val east = (other.lon - lon) * metres * cos(Math.toRadians((lat + other.lat) / 2))
        return hypot(east, (other.lat - lat) * metres)
    }
}

val Fix.spot get() = Spot(lat, lon)

/** What happened. [at] is in milliseconds since the phone started. */
sealed interface Event {
    val at: Long

    data class Start(override val at: Long) : Event
    data class Fixes(override val at: Long, val fixes: List<Fix>) : Event

    /** Places another app asked for, heard along. */
    data class Overheard(override val at: Long, val fix: Fix) : Event

    /** The steps counted since the phone started. */
    data class Steps(override val at: Long, val total: Long) : Event

    /** The chip that notices movement did. */
    data class Motion(override val at: Long) : Event

    /** The access point the phone is on now, or none. */
    data class Wifi(override val at: Long, val point: String?) : Event
    data class Battery(override val at: Long, val percent: Int, val charging: Boolean) : Event

    /** Whether someone is looking at the map. */
    data class Watched(override val at: Long, val watched: Boolean) : Event

    /** The time asked for in [Wants.tickAt] has come. */
    data class Tick(override val at: Long) : Event
}

/** Why nothing was measured before a stretch of the line. */
enum class Gap(val word: String) {
    /** The tracker was off. */
    OFF("off"),

    /** One was still, and the satellites had yet to be found. */
    WOKE("woke"),

    /** The satellites couldn't be heard: indoors, or under the ground. */
    LOST("lost"),
}

/** What is to be written down. */
sealed interface Record {
    data class Begin(val after: Gap) : Record
    data class Point(val fix: Fix, val steps: Long?) : Record

    /** One was still here: once when it began, and once more when it ended. */
    data class Rest(val at: Long, val spot: Spot) : Record
}

enum class State { SEEKING, MOVING, LOST, STILL }

enum class StepWatch { NONE, SLOW, WAKING }

/** What the tracker wants to hear. */
data class Wants(
    /** How often the satellites, in milliseconds; null for not at all. */
    val every: Long?,
    /** How long the phone may save places up before it hands them over. */
    val batch: Long,
    val steps: StepWatch,
    val motion: Boolean,
    /** When to be woken if nothing else happens. */
    val tickAt: Long?,
)

/**
 * The access points known not to move, each with where it is. One is learnt
 * when a stay on it was left at the place where it had begun; the Wi-Fi of a
 * train or of one's own second phone never passes that.
 */
class KnownWifi(points: Map<String, Spot> = emptyMap()) {
    private val points = LinkedHashMap(points)
    val all: Map<String, Spot> get() = points

    operator fun get(point: String?): Spot? = point?.let(points::get)

    fun learn(point: String, spot: Spot) {
        points.remove(point)
        points[point] = spot
        while (points.size > MOST) points.remove(points.keys.first())
    }

    /** One that turned out to be elsewhere. */
    fun forget(point: String) = points.remove(point)

    private companion object {
        const val MOST = 200
    }
}

class Tracker(val known: KnownWifi = KnownWifi()) {
    var state = State.SEEKING
        private set

    /**
     * Whether the phone does hand over the places it saves up. Some say they will,
     * and never do; that is found out by what comes when they are asked for it.
     */
    var batches = true

    /** Since when something saved up is owed, and since when that is doubted. */
    private var owedSince = 0L
    private var doubtedAt: Long? = null

    private var now = 0L
    private var watched = false
    private var percent = 100
    private var charging = false
    private var wifi: String? = null
    private var wifiSince = 0L
    private var steps: Long? = null

    /** Why the line has a hole before the next thing written; null for none. */
    private var gap: Gap? = Gap.OFF

    // ── The stay one is in, or was last in ────────────────────────────────

    /** Where one is still, if that is known; and whether it is certain. */
    private var place: Spot? = null
    private var certain = false
    private var restSince = 0L
    private val restWifi = LinkedHashSet<String>()

    // ── Seeking ───────────────────────────────────────────────────────────

    private var from = State.LOST
    private var seekSince = 0L
    private var heard = ArrayList<Fix>()
    private var inVain = 0
    private var notBefore = 0L
    private var called = false
    private var stepsAtSeek = 0L

    // ── Moving ────────────────────────────────────────────────────────────

    private val lately = ArrayDeque<Pair<Fix, Long>>()
    private var goodAt = 0L
    private var last: Spot? = null
    private var checkedAt = 0L

    // ── Lost ──────────────────────────────────────────────────────────────

    private var lostSince = 0L
    private var tryAt = 0L
    private var stepsAtTry = 0L
    private var steppedAt = 0L

    private val out = ArrayList<Record>()

    /** Goes on with the stay at [spot] the last one was in when it was cut short. */
    fun resume(spot: Spot, at: Long) {
        now = at
        gap = null
        state = State.STILL
        place = spot
        last = spot
        certain = true
        restSince = at
    }

    /** Takes [event], and gives what is to be written down because of it. */
    fun on(event: Event): List<Record> {
        now = max(now, event.at)
        when (event) {
            is Event.Start -> seek(if (place == null) State.LOST else State.STILL)
            is Event.Fixes -> fixes(event.fixes)
            is Event.Overheard -> overheard(event.fix)
            is Event.Steps -> stepped(event.total)
            is Event.Motion -> moved()
            is Event.Wifi -> wifi(event.point)
            is Event.Battery -> {
                percent = event.percent
                charging = event.charging
            }
            is Event.Watched -> watched = event.watched
            is Event.Tick -> Unit
        }
        time()
        if (event is Event.Fixes || wants.batch == 0L) owedSince = now
        return out.toList().also { out.clear() }
    }

    val wants: Wants
        get() = when (state) {
            State.SEEKING -> Wants(1_000, 0, StepWatch.SLOW, false, seekSince + patience())
            State.MOVING -> Wants(
                every(),
                if (saves()) BATCH else 0,
                StepWatch.SLOW,
                false,
                if (saves()) owedSince + LATE else goodAt + SILENCE + BATCH + 1_000,
            )
            State.LOST -> Wants(
                null, 0, StepWatch.WAKING, false,
                if (known[wifi] != null) min(tryAt, wifiSince + SETTLED) else tryAt,
            )
            State.STILL ->
                if (known[wifi] != null) {
                    Wants(null, 0, StepWatch.NONE, false, null)
                } else {
                    Wants(null, 0, StepWatch.SLOW, !called, if (called) notBefore else null)
                }
        }

    /** Whether the phone is to save places up. */
    private fun saves() = batches && !watched && doubtedAt == null

    private fun every(): Long = when {
        charging || percent > LOW -> 1_000
        percent > VERY_LOW -> 5_000
        else -> 30_000
    }

    /** How long to go on seeking. */
    private fun patience(): Long = when {
        from == State.STILL && heard.isEmpty() -> 60_000
        from == State.STILL -> 120_000
        gap == Gap.OFF -> 120_000
        else -> 25_000
    }

    private fun time() {
        when (state) {
            State.SEEKING -> if (now >= seekSince + patience()) giveUp()
            State.MOVING -> if (saves() && now - owedSince >= LATE) {
                // Nothing came. Either there is nothing to be seen, or it is kept:
                // what comes when each place is asked for by itself will tell.
                doubtedAt = now
            } else if (now - goodAt > SILENCE + BATCH) {
                lose()
                // Come home, most likely: no need to wait to be sure of it.
                if (known[wifi] != null) time()
            }
            State.LOST -> when {
                known[wifi] != null && now - wifiSince >= SETTLED -> rest(known[wifi]!!, now)
                now - lostSince > LONG_LOST && now - steppedAt > STEPLESS -> {
                    // Most likely sitting somewhere without a view of the sky. Where
                    // isn't known for certain, so nothing is written of it.
                    state = State.STILL
                    certain = false
                    place = last
                    restSince = lostSince
                    begunRest()
                }
                now >= tryAt -> seek(State.LOST)
            }
            State.STILL -> if (called && now >= notBefore) seek(State.STILL)
        }
    }

    // ── What each event does ──────────────────────────────────────────────

    private fun fixes(fixes: List<Fix>) {
        doubtedAt?.let {
            if (now - it < AT_ONCE) batches = false
            doubtedAt = null
        }
        for (fix in fixes) {
            ahead = fix.time - fix.at
            if (fix.near > USABLE) continue
            when (state) {
                State.SEEKING -> sought(fix)
                State.MOVING -> went(fix)
                // Handed over late, after the satellites were let go.
                State.LOST, State.STILL -> Unit
            }
        }
        if (state == State.MOVING) settle()
    }

    private fun overheard(fix: Fix) {
        if (fix.near > GOOD) return
        when (state) {
            State.LOST -> {
                begin(listOf(fix))
            }
            State.STILL -> {
                val place = place ?: return
                if (known[wifi] == null && place.to(fix.spot) > FAR) {
                    leave(fix.time, listOf(fix))
                }
            }
            else -> Unit
        }
    }

    private fun stepped(total: Long) {
        val before = steps ?: total
        // Counted from nought again: the phone was started anew.
        steps = total
        if (total > before) steppedAt = now
        if (total < before) {
            stepsAtTry = total
            stepsAtSeek = total
        }
        when (state) {
            State.LOST -> {
                // Walking again: up from the underground, or out of a building.
                val enough = STEPS_OUT shl min(inVain, 3)
                if (total - stepsAtTry >= enough) seek(State.LOST)
            }
            State.STILL ->
                if (known[wifi] == null && inVain > 0 && total - stepsAtSeek >= STEPS_ON) {
                    seek(State.STILL)
                }
            else -> Unit
        }
    }

    private fun moved() {
        if (state != State.STILL || known[wifi] != null) return
        if (now >= notBefore) seek(State.STILL) else called = true
    }

    private fun wifi(point: String?) {
        if (point == wifi) return
        val before = wifi
        wifi = point
        wifiSince = now
        if (state != State.STILL) return
        if (point != null) {
            restWifi += point
        } else if (before != null) {
            // The doorbell: one has most likely gone out.
            inVain = 0
            seek(State.STILL)
        }
    }

    // ── Seeking ───────────────────────────────────────────────────────────

    private fun seek(from: State) {
        this.from = from
        state = State.SEEKING
        seekSince = now
        stepsAtSeek = steps ?: 0
        called = false
        heard = ArrayList()
    }

    private fun sought(fix: Fix) {
        heard += fix
        val origin = if (from == State.STILL) place else null
        if (origin == null) {
            if (fix.near <= GOOD) begin(heard.filter { it.near <= GOOD })
            return
        }
        if (fix.near > SURE) return
        // Two in a row well away from where one was: a single one may be an echo
        // off a wall.
        val away = heard.filter { it.near <= SURE }.takeLast(2)
        val gone = away.size == 2 &&
            away.all { origin.to(it.spot) > max(AWAY, 2.0 * it.near) }
        if (gone) leave(timeOf(seekSince), heard)
    }

    private fun giveUp() {
        inVain++
        if (from == State.STILL) {
            state = State.STILL
            notBefore = now + (60_000L shl min(inVain - 1, 2))
            called = false
        } else {
            state = State.LOST
            if (gap == Gap.OFF && inVain == 1) lostSince = now
            stepsAtTry = steps ?: 0
            tryAt = now + 60_000L * min(1 + inVain, 5)
        }
    }

    /** How far the time of day is ahead of the phone's own count: as the phone
     *  has it, until the satellites say it better. */
    var ahead: Long = 0

    /** The time of day at [at]. */
    private fun timeOf(at: Long): Long = at + ahead

    /** Goes on from where one was still, or was lost. */
    private fun leave(left: Long, fixes: List<Fix>) {
        val place = place
        if (certain && place != null) {
            out += Record.Rest(left, place)
            gap = Gap.WOKE
        }
        val first = fixes.first { it.near <= GOOD }
        if (place != null && now - restSince >= LEARNT) {
            // Left where it began: what it was on doesn't move.
            if (place.to(first.spot) < SAME) {
                restWifi.forEach { known.learn(it, place) }
            } else if (!certain) {
                restWifi.forEach(known::forget)
            }
        }
        begin(fixes)
    }

    private fun begin(fixes: List<Fix>) {
        state = State.MOVING
        inVain = 0
        lately.clear()
        goodAt = now
        checkedAt = now
        fixes.forEach(::went)
    }

    // ── Moving ────────────────────────────────────────────────────────────

    private fun went(fix: Fix) {
        gap?.let { out += Record.Begin(it) }
        gap = null
        out += Record.Point(fix, steps)
        if (fix.near > GOOD) return
        goodAt = max(goodAt, fix.at)
        last = fix.spot
        lately += fix to (steps ?: 0)
        while (lately.first().first.at < fix.at - WINDOW) lately.removeFirst()
    }

    /** Whether one has been in one place for a while. */
    private fun settle() {
        val spot = last ?: return
        val home = known[wifi]
        if (home != null && now - wifiSince >= SETTLED && home.to(spot) < SAME) {
            rest(home, now)
            return
        }
        if (now - checkedAt < CHECK || lately.size < 3) return
        checkedAt = now
        val end = lately.last().first
        if (end.at - lately.first().first.at < WINDOW - CHECK) return
        if ((steps ?: 0) - lately.first().second > FEW_STEPS) return
        val middle = Spot(
            middle(lately.map { it.first.lat }),
            middle(lately.map { it.first.lon }),
        )
        val near = middle(lately.map { it.first.near.toDouble() })
        val within = max(ONE_PLACE, 1.5 * near)
        val inside = lately.count { middle.to(it.first.spot) <= within }
        if (inside >= lately.size * 0.9) rest(middle, now)
    }

    private fun middle(of: List<Double>): Double = of.sorted()[of.size / 2]

    private fun rest(spot: Spot, at: Long) {
        gap?.let { out += Record.Begin(it) }
        gap = null
        out += Record.Rest(timeOf(at), spot)
        state = State.STILL
        place = spot
        certain = true
        restSince = at
        begunRest()
    }

    private fun begunRest() {
        inVain = 0
        notBefore = 0
        called = false
        restWifi.clear()
        wifi?.let { restWifi += it }
        lately.clear()
    }

    private fun lose() {
        state = State.LOST
        gap = Gap.LOST
        doubtedAt = null
        lostSince = goodAt
        inVain = 0
        stepsAtTry = steps ?: 0
        steppedAt = now
        tryAt = now + 120_000
        lately.clear()
    }

    private companion object {
        const val BATCH = 30_000L

        /** How long after the last places the next ones are late; and how soon
         *  they come, asked for one by one, if they were there all along. */
        const val LATE = BATCH + 10_000L
        const val AT_ONCE = 5_000L
        const val LOW = 15
        const val VERY_LOW = 5

        /** How exact a place has to be, in metres, to be written down; to be
         *  gone by; and to leave a place on. */
        const val USABLE = 100f
        const val GOOD = 50f
        const val SURE = 30f

        /** How far from a place one has to be to have left it. */
        const val AWAY = 40.0
        const val FAR = 120.0

        /** So near is the same place. */
        const val SAME = 300.0
        const val ONE_PLACE = 20.0

        /** How long in one place is still, and how often that is looked at. */
        const val WINDOW = 180_000L
        const val CHECK = 15_000L
        const val FEW_STEPS = 40L

        /** How long on a known access point is having arrived. */
        const val SETTLED = 60_000L

        /** How long without a good place is having lost the satellites. */
        const val SILENCE = 45_000L
        const val LONG_LOST = 20 * 60_000L
        const val STEPLESS = 10 * 60_000L

        /** Steps that say one is walking again. */
        const val STEPS_OUT = 20L
        const val STEPS_ON = 100L

        /** How long a stay has to be for its access points to be learnt. */
        const val LEARNT = 20 * 60_000L
    }
}
