/* Whole stretches of a day, played through the tracker in no time. */
package io.github.jakobjava.wereldlijn.tracker

import kotlin.math.cos
import kotlin.random.Random
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

private const val SECOND = 1_000L
private const val MINUTE = 60 * SECOND
private const val NOON = 1_800_000_000_000L

/** A made-up phone, on which time only goes when it is told to. */
private class Phone(val tracker: Tracker = Tracker()) {
    var at = 0L
    var north = 0.0
    var steps = 0.0
    var satellites = true
    var satelliteSeconds = 0

    /** Whether what is saved up is ever handed over. */
    var handsOver = true
    val written = ArrayList<Record>()
    private val saved = ArrayList<Fix>()
    private var handedOver = 0L
    private val random = Random(7)

    init {
        tracker.ahead = NOON
        send(Event.Start(0))
    }

    fun send(event: Event) {
        written += tracker.on(event)
    }

    /** For [seconds], goes [speed] metres a second north, on foot or not. */
    fun go(seconds: Long, speed: Double, onFoot: Boolean, jitter: Double = 2.0) {
        repeat(seconds.toInt()) {
            at += SECOND
            north += speed
            if (onFoot) steps += speed / 0.75
            val wants = tracker.wants
            val every = wants.every
            if (every != null) {
                satelliteSeconds++
                if (satellites && at % every == 0L) {
                    saved += Fix(
                        at, NOON + at,
                        52.0 + (north + random.nextDouble(-jitter, jitter)) / 111_195,
                        13.0 + random.nextDouble(-jitter, jitter) /
                            (111_195 * cos(Math.toRadians(52.0))),
                        5f, speed = speed.toFloat(),
                    )
                }
                if (!handsOver && wants.batch > 0) saved.clear()
                if (saved.isNotEmpty() && at - handedOver >= wants.batch) {
                    send(Event.Fixes(at, saved.toList()))
                    saved.clear()
                    handedOver = at
                }
            } else {
                saved.clear()
            }
            if (onFoot && at % (10 * SECOND) == 0L && tracker.wants.steps != StepWatch.NONE) {
                send(Event.Steps(at, steps.toLong()))
            }
            if (speed > 0 && tracker.wants.motion) send(Event.Motion(at))
            tracker.wants.tickAt?.let { if (at >= it) send(Event.Tick(at)) }
        }
    }

    fun still(minutes: Long) = go(minutes * 60, 0.0, onFoot = false)
    fun walk(minutes: Long) = go(minutes * 60, 1.4, onFoot = true)
    fun wifi(point: String?) = send(Event.Wifi(at, point))
    fun points() = written.filterIsInstance<Record.Point>()
    fun gaps() = written.filterIsInstance<Record.Begin>().map { it.after }
    fun rests() = written.filterIsInstance<Record.Rest>()
}

class TrackerTest {
    @Test
    fun `a phone that never hands over what it saved up is soon found out`() {
        val phone = Phone()
        phone.handsOver = false
        phone.walk(30)
        assertFalse(phone.tracker.batches)
        // Less than a minute of it is lost, once.
        assertTrue(phone.points().size > 29 * 60)
        assertEquals(State.MOVING, phone.tracker.state)
        assertFalse(Gap.LOST in phone.gaps())
    }

    @Test
    fun `the underground is no reason to think ill of the phone`() {
        val phone = Phone()
        phone.walk(10)
        phone.satellites = false
        phone.go(600, 9.0, onFoot = false)
        phone.satellites = true
        phone.walk(10)
        assertTrue(phone.tracker.batches)
        assertEquals(30_000L, phone.tracker.wants.batch)
    }

    @Test
    fun `a walk is measured every second`() {
        val phone = Phone()
        phone.walk(10)
        assertEquals(State.MOVING, phone.tracker.state)
        val points = phone.written.filterIsInstance<Record.Point>()
        assertTrue("${points.size}", points.size > 560)
        assertEquals(listOf(Gap.OFF), phone.gaps())
    }

    @Test
    fun `still, the satellites are let go within four minutes and stay so`() {
        val phone = Phone()
        phone.walk(5)
        phone.still(4)
        assertEquals(State.STILL, phone.tracker.state)
        val before = phone.satelliteSeconds
        phone.still(8 * 60)
        assertEquals(before, phone.satelliteSeconds)
        assertNull(phone.tracker.wants.tickAt)
        assertEquals(1, phone.rests().size)
    }

    @Test
    fun `a red light is no stay`() {
        val phone = Phone()
        phone.go(300, 5.0, onFoot = false)
        phone.go(90, 0.0, onFoot = false)
        phone.go(300, 5.0, onFoot = false)
        assertTrue(phone.rests().isEmpty())
    }

    @Test
    fun `leaving is noticed, and the stay says from when to when`() {
        val phone = Phone()
        phone.walk(5)
        phone.still(60)
        val left = NOON + phone.at
        phone.walk(5)
        assertEquals(State.MOVING, phone.tracker.state)
        assertEquals(listOf(Gap.OFF, Gap.WOKE), phone.gaps())
        val (came, went) = phone.rests()
        assertTrue(went.at - came.at > 55 * MINUTE)
        assertTrue("${went.at - left}", went.at - left < 5 * SECOND)
        assertEquals(came.spot, went.spot)
    }

    @Test
    fun `movement in vain is tried less and less often`() {
        val phone = Phone()
        phone.walk(5)
        phone.still(10)
        phone.satellites = false
        val before = phone.satelliteSeconds
        // Fidgeting at a desk for two hours: the chip calls all the time.
        repeat(120 * 60) {
            if (phone.tracker.wants.motion) phone.send(Event.Motion(phone.at))
            phone.go(1, 0.0, onFoot = false)
        }
        val share = (phone.satelliteSeconds - before) / 7200.0
        assertTrue("$share", share < 0.25)
    }

    @Test
    fun `underground nothing is sought in vain, and steps bring it back`() {
        val phone = Phone()
        phone.walk(5)
        phone.satellites = false
        val before = phone.satelliteSeconds
        phone.go(18 * 60, 12.0, onFoot = false)
        assertEquals(State.LOST, phone.tracker.state)
        assertTrue("${phone.satelliteSeconds - before}", phone.satelliteSeconds - before < 240)
        phone.satellites = true
        val out = phone.at
        while (phone.tracker.state != State.MOVING) phone.go(1, 1.4, onFoot = true)
        assertTrue("${phone.at - out}", phone.at - out < 60 * SECOND)
        assertEquals(listOf(Gap.OFF, Gap.LOST), phone.gaps())
        assertTrue(phone.rests().isEmpty())
    }

    @Test
    fun `an access point is learnt by staying, and is then a doorbell`() {
        val phone = Phone()
        phone.walk(5)
        phone.wifi("home")
        phone.still(60)
        phone.wifi(null)
        phone.walk(10)
        assertEquals(setOf("home"), phone.tracker.known.all.keys)

        // Home again: known at once, though the satellites are gone indoors.
        phone.go(600, -1.4, onFoot = true)
        phone.satellites = false
        phone.wifi("home")
        phone.still(3)
        assertEquals(State.STILL, phone.tracker.state)
        assertFalse(phone.tracker.wants.motion)
        assertEquals(StepWatch.NONE, phone.tracker.wants.steps)
        assertNull(phone.tracker.wants.tickAt)

        phone.satellites = true
        phone.wifi(null)
        assertEquals(State.SEEKING, phone.tracker.state)
        phone.walk(2)
        assertEquals(State.MOVING, phone.tracker.state)
    }

    @Test
    fun `the wifi of a train is not learnt`() {
        val phone = Phone()
        phone.walk(5)
        phone.wifi("train")
        phone.still(5)
        phone.satellites = false
        phone.go(40 * 60, 30.0, onFoot = false)
        phone.satellites = true
        phone.wifi(null)
        phone.walk(5)
        assertTrue(phone.tracker.known.all.isEmpty())
    }

    @Test
    fun `with little battery left it looks less often`() {
        val phone = Phone()
        phone.walk(2)
        phone.send(Event.Battery(phone.at, 12, false))
        assertEquals(5_000L, phone.tracker.wants.every)
        phone.send(Event.Battery(phone.at, 12, true))
        assertEquals(1_000L, phone.tracker.wants.every)
    }

    @Test
    fun `one echo off a wall is not leaving`() {
        val phone = Phone()
        phone.walk(5)
        phone.still(10)
        phone.send(Event.Motion(phone.at))
        val echo = Fix(phone.at, NOON + phone.at, 52.0 + (phone.north + 90) / 111_195, 13.0, 10f)
        phone.send(Event.Fixes(phone.at, listOf(echo)))
        phone.still(3)
        assertEquals(State.STILL, phone.tracker.state)
        assertEquals(1, phone.rests().size)
    }
}

class GpxTest {
    @Test
    fun `a journal becomes a file, and a line cut short is left out`() {
        val fix = Fix(1, 1_800_000_000_500, 52.5, 13.25, 4.2f, 34.0, 1.4f, 90f)
        val spot = Spot(52.5, 13.25)
        val journal = listOf(
            Record.Begin(Gap.OFF),
            Record.Point(fix, 12),
            Record.Rest(1_800_000_060_000, spot),
            Record.Begin(Gap.WOKE),
            Record.Point(fix.copy(height = null, speed = null, heading = null), null),
        ).map(Gpx::line) + "p 18000000"
        val gpx = Gpx.of(journal.asSequence())
        assertTrue(
            gpx,
            gpx.contains(
                "<trkpt lat=\"52.5000000\" lon=\"13.2500000\"><ele>34.0</ele>" +
                    "<time>2027-01-15T08:00:00.500Z</time><extensions><w:m near=\"4.2\"" +
                    " speed=\"1.40\" heading=\"90\" steps=\"12\"/></extensions></trkpt>",
            ),
        )
        assertEquals(2, gpx.split("<trkseg>").size - 1)
        assertTrue(gpx.indexOf("<w:after>off") < gpx.indexOf("<w:after>woke"))
        assertEquals(3, gpx.split("<trkpt").size - 1)
        assertNull(Gpx.timeOf("b off"))
        assertEquals(1_800_000_000_500, Gpx.timeOf(journal[1]))
    }
}
