package org.classflow

import org.classflow.automation.*
import org.json.*
import org.junit.Assert.*
import org.junit.Test
import java.io.File

class AndroidAutomationTest {
    private class Store : AutomationStore {
        var data = JSONObject("""{"semesters":[{"id":"sem","name":"Term","startDate":"2026-09-01","endDate":"2027-01-01","totalWeeks":20,"isCurrent":true}],"sections":[],"courses":[],"events":[],"tasks":[],"exceptions":[],"tombstones":[],"receipts":{}}""")
        var commits = 0
        override fun applyCleanup(plan: org.classflow.data.local.CalendarCancellationCleanup.Plan) {
            val codec = org.classflow.data.local.CourseDataManager
            commit(read().put("events", JSONArray(codec.serializeSchedules(plan.events)))
                .put("exceptions", JSONArray(codec.serializeExceptions(plan.exceptions))))
        }
        override fun read() = JSONObject(data.toString())
        override fun commit(snapshot: JSONObject) { data = JSONObject(snapshot.toString()); commits++ }
    }
    private fun executor(store: Store) = AndroidAutomation(store, AutomationContract(File("src/main/assets/android_mcp_tools.json").readText()))
    private fun batch(id: String = "one", dry: Boolean = false) = JSONObject("""{"batch_id":"$id","dry_run":$dry,"operations":[{"kind":"events","action":"create","changes":{"semesterId":"sem","title":"Study","startDate":"2026-10-22","startTime":"09:00","endTime":"10:00","frequency":"daily"}}]}""")
    @Test fun atomicCommitReplayAndProjection() {
        val store = Store(); val executor = executor(store)
        executor.call("batch_edit_items", batch())
        assertEquals(1, store.commits)
        assertTrue(executor.call("batch_edit_items", batch()).getBoolean("replayed"))
        assertEquals(1, store.commits)
        val items = executor.call("query_timetable", JSONObject("""{"week":8,"day_of_week":4}"""))
        assertEquals(1, items.getInt("total"))
        assertEquals("Study", items.getJSONArray("items").getJSONObject(0).getString("title"))
    }
    @Test fun dryRunAndFailureDoNotWrite() {
        val store = Store(); val executor = executor(store)
        executor.call("batch_edit_items", batch(dry=true))
        val invalid = batch(); invalid.getJSONArray("operations").put(JSONObject("""{"kind":"events","action":"delete","id":"missing"}"""))
        assertThrows(IllegalArgumentException::class.java) { executor.call("batch_edit_items", invalid) }
        assertEquals(0, store.commits); assertEquals(0, store.data.getJSONArray("events").length())
    }
    @Test fun rejectUnknownFieldsBadDatesAndChangedReplay() {
        val store = Store(); val executor = executor(store)
        for ((field,value) in listOf("password" to "secret", "startDate" to "2026-02-30", "frequency" to "fake")) {
            val invalid = batch(); invalid.getJSONArray("operations").getJSONObject(0).getJSONObject("changes").put(field,value)
            assertThrows(IllegalArgumentException::class.java) { executor.call("batch_edit_items", invalid) }
        }
        executor.call("batch_edit_items", batch())
        val changed = batch(); changed.getJSONArray("operations").getJSONObject(0).getJSONObject("changes").put("title","Changed")
        assertThrows(IllegalArgumentException::class.java) { executor.call("batch_edit_items", changed) }
        assertEquals(1,store.commits)
    }
    @Test fun duplicatesKeepIndependentUUIDsAndDeletionReplaysSafely() {
        val store=Store(); val executor=executor(store)
        executor.call("batch_edit_items",batch("a")); executor.call("batch_edit_items",batch("b"))
        val id=store.data.getJSONArray("events").getJSONObject(0).getString("id")
        val delete=JSONObject("""{"batch_id":"delete","operations":[{"kind":"events","action":"delete","id":"$id"}]}""")
        executor.call("batch_edit_items",delete); executor.call("batch_edit_items",batch("c")); executor.call("batch_edit_items",delete)
        assertEquals(2,store.data.getJSONArray("events").length()); assertEquals(1,store.data.getJSONArray("tombstones").length())
    }
    @Test fun protocolDoesNotAdvertiseMacCapabilities() {
        val executor=executor(Store())
        val response=executor.rpc(JSONObject("""{"jsonrpc":"2.0","id":1,"method":"tools/list"}"""))!!
        assertEquals(6,response.getJSONObject("result").getJSONArray("tools").length())
        assertNull(executor.rpc(JSONObject("""{"jsonrpc":"2.0","method":"notifications/initialized"}""")))
    }
    @Test fun syncGateRejectsAutomationDuringSync() {
        AutomationGate.beginSync()
        try { assertThrows(IllegalArgumentException::class.java) { AutomationGate.execute { error("must not execute") } } }
        finally { AutomationGate.endSync() }
        assertEquals(1,AutomationGate.execute { 1 })
    }
    @Test fun cancellationPreviewIsReadOnlyAndRequiresConfirmation() {
        val store = Store()
        val executor = executor(store)
        store.data.put("events", JSONArray("""[{"id":"series","title":"Study","frequency":"daily","startDate":"2026-10-22","startTime":"09:00","endTime":"10:00"}]"""))
        store.data.put("exceptions", JSONArray("""[{"id":"cancel","scheduleId":"series","originalDate":"2026-10-23","type":"CANCEL"}]"""))
        val preview = executor.call("preview_calendar_cancellation_cleanup", JSONObject())
        assertEquals(0, store.commits)
        assertEquals("2026-10-23", preview.getJSONArray("series").getJSONObject(0).getJSONArray("dates").getString(0))
        val args = JSONObject().put("preview_token", preview.getString("preview_token")).put("confirmed", false)
        assertThrows(IllegalArgumentException::class.java) { executor.call("apply_calendar_cancellation_cleanup", args) }
        args.put("confirmed", true)
        assertEquals(1, executor.call("apply_calendar_cancellation_cleanup", args).getInt("removed_records"))
        assertThrows(IllegalArgumentException::class.java) { executor.call("apply_calendar_cancellation_cleanup", args) }
        assertEquals(1, store.commits)
        assertEquals(0, store.data.getJSONArray("exceptions").length())
        assertEquals("2026-10-23", store.data.getJSONArray("events").getJSONObject(0).getJSONArray("excludedDates").getString(0))
    }
    @Test fun cleanupFingerprintRejectsAChangedOccurrenceBeforeApplying() {
        val store = Store()
        val executor = executor(store)
        val preview = executor.call("preview_calendar_cancellation_cleanup", JSONObject())
        store.data.getJSONArray("events").put(JSONObject().put("id", "new-event"))
        val apply = JSONObject().put("preview_token", preview.getString("preview_token")).put("confirmed", true)
        assertThrows(IllegalArgumentException::class.java) { executor.call("apply_calendar_cancellation_cleanup", apply) }
        assertEquals(0, store.commits)
    }

    @Test fun eventsAcceptAndNormalizeLegacyUntilEndType() {
        val store = Store()
        val executor = executor(store)
        val payload = batch("until")
        payload.getJSONArray("operations").getJSONObject(0).getJSONObject("changes")
            .put("endRepeatType", "until")
            .put("endRepeatUntil", "2026-10-30")
        executor.call("batch_edit_items", payload)
        assertEquals("untilDate", store.data.getJSONArray("events").getJSONObject(0).getString("endRepeatType"))

        val untilDatePayload = batch("untilDate")
        untilDatePayload.getJSONArray("operations").getJSONObject(0).getJSONObject("changes")
            .put("endRepeatType", "untilDate")
            .put("endRepeatUntil", "2026-10-30")
        executor.call("batch_edit_items", untilDatePayload)
        assertEquals(2, store.data.getJSONArray("events").length())
    }

    @Test fun eventsAcceptModelTimeModeAndDatetimeStrings() {
        val store = Store()
        val executor = executor(store)
        val create = JSONObject("""{"batch_id":"time","operations":[{"kind":"events","action":"create","changes":{"semesterId":"sem","title":"Timed","startDate":"2026-10-22","startTime":"2026-10-22 09:00","endTime":"2026-10-22 10:00","timeMode":"time"}}]}""")
        executor.call("batch_edit_items", create)
        val stored = store.data.getJSONArray("events").getJSONObject(0)
        assertEquals("time", stored.getString("timeMode"))
        val readBack = executor.call("get_editing_context", JSONObject().put("kind", "events"))
        val event = readBack.getJSONArray("items").getJSONObject(0)
        val update = JSONObject("""{"batch_id":"time-update","operations":[{"kind":"events","action":"update","id":"${event.getString("id")}","changes":{"timeMode":"clock"}}]}""")
        executor.call("batch_edit_items", update)
        assertEquals("time", store.data.getJSONArray("events").getJSONObject(0).getString("timeMode"))
    }

    @Test fun allDayEventCreateDefaultsTimes() {
        val store = Store()
        val executor = executor(store)
        val create = JSONObject("""{"batch_id":"allday","operations":[{"kind":"events","action":"create","changes":{"semesterId":"sem","title":"Holiday","startDate":"2026-10-23","endDate":"2026-10-24","isAllDay":true}}]}""")
        executor.call("batch_edit_items", create)
        val event = store.data.getJSONArray("events").getJSONObject(0)
        assertEquals("00:00", event.getString("startTime"))
        assertEquals("23:59", event.getString("endTime"))
    }
}
