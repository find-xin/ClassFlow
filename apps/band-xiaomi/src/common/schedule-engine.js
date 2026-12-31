export const DAY_NAMES = ['一', '二', '三', '四', '五', '六', '日']
const EXCEPTION_TYPES = ['cancel', 'reschedule', 'room_change', 'makeup']
const DAY_MS = 24 * 60 * 60 * 1000
const MAX_COUNT_SCAN_DAYS = 3660

export function pad2(n) {
  return n < 10 ? '0' + n : '' + n
}

export function makeDayNumber(year, month, day) {
  return Math.floor(Date.UTC(year, month - 1, day) / DAY_MS)
}

export function todayNumber(now) {
  return makeDayNumber(now.getFullYear(), now.getMonth() + 1, now.getDate())
}

export function parseDateNumber(value) {
  if (!value) return null
  const match = /^(\d{4})-(\d{2})-(\d{2})/.exec(String(value).trim())
  if (!match) return null
  const year = parseInt(match[1], 10)
  const month = parseInt(match[2], 10)
  const day = parseInt(match[3], 10)
  if (isNaN(year) || isNaN(month) || isNaN(day) || month < 1 || month > 12 || day < 1 || day > 31) {
    return null
  }
  return makeDayNumber(year, month, day)
}

export function dateNumberToIso(num) {
  const d = new Date(num * DAY_MS)
  return d.getUTCFullYear() + '-' + pad2(d.getUTCMonth() + 1) + '-' + pad2(d.getUTCDate())
}

export function isoWeekday(num) {
  return (((num + 3) % 7) + 7) % 7 + 1
}

export function timeToMinutes(value) {
  if (!value) return -1
  const parts = String(value).trim().split(':')
  if (parts.length < 2) return -1
  const hour = parseInt(parts[0], 10)
  const minute = parseInt(parts[1], 10)
  if (isNaN(hour) || isNaN(minute) || hour < 0 || hour > 24 || minute < 0 || minute > 59) {
    return -1
  }
  if (hour === 24 && minute > 0) return -1
  return hour * 60 + minute
}

export function normalizeSchedulePayload(raw) {
  if (!raw || typeof raw !== 'object' || Array.isArray(raw)) return null
  if (!raw.semester || typeof raw.semester !== 'object' || Array.isArray(raw.semester)) return null
  if (raw.semester.sd !== undefined && typeof raw.semester.sd !== 'string') return null
  if (!Array.isArray(raw.sections)) return null
  const sections = []
  for (let i = 0; i < raw.sections.length; i++) {
    const s = raw.sections[i]
    if (!s || typeof s !== 'object') continue
    const n = Number(s.n)
    if (!isFinite(n) || n < 1) continue
    const sTime = String(s.s || '')
    const eTime = String(s.e || '')
    if (timeToMinutes(sTime) < 0 || timeToMinutes(eTime) < 0) continue
    sections.push({ n: n, s: sTime, e: eTime })
  }
  if (sections.length === 0) return null
  const twRaw = Number(raw.semester.tw)
  const tw = isFinite(twRaw) && twRaw >= 1 ? Math.min(60, Math.floor(twRaw)) : 20
  return {
    semester: {
      n: String(raw.semester.n || ''),
      sd: String(raw.semester.sd || '').substring(0, 10),
      tw: tw
    },
    sections: sections,
    courses: Array.isArray(raw.courses) ? raw.courses : [],
    events: Array.isArray(raw.events) ? raw.events : [],
    exceptions: Array.isArray(raw.exceptions) ? raw.exceptions : []
  }
}

function exceptionRank(ex) {
  const ty = String((ex && ex.ty) || '').toLowerCase()
  if (ty === 'cancel') return ex.rs === '单次删除' ? 5 : 4
  if (ty === 'reschedule') return 3
  if (ty === 'room_change') return 2
  if (ty === 'makeup') return 1
  return 0
}

export function createEngineState(rawData) {
  const data = normalizeSchedulePayload(rawData) || {
    semester: { n: '', sd: '', tw: 20 },
    sections: [],
    courses: [],
    events: [],
    exceptions: []
  }
  const sectionMap = Object.create(null)
  for (let i = 0; i < data.sections.length; i++) {
    const sec = data.sections[i]
    sectionMap[sec.n] = sec
  }
  const exceptionMap = Object.create(null)
  const arrivalExceptionsByDate = Object.create(null)
  for (let i = 0; i < data.exceptions.length; i++) {
    const ex = data.exceptions[i]
    if (!ex || typeof ex !== 'object') continue
    const ty = String(ex.ty || '').toLowerCase()
    if (EXCEPTION_TYPES.indexOf(ty) < 0) continue
    const od = String(ex.od || '').substring(0, 10)
    const sid = String(ex.sid || '').toLowerCase()
    if (sid && od) {
      const key = sid + '|' + od
      const current = exceptionMap[key]
      if (!current || exceptionRank(ex) > exceptionRank(current)) exceptionMap[key] = ex
    }
    if (ty === 'reschedule' || ty === 'makeup') {
      const td = String(ex.td || '').substring(0, 10)
      if (td) {
        if (!arrivalExceptionsByDate[td]) arrivalExceptionsByDate[td] = []
        arrivalExceptionsByDate[td].push(ex)
      }
    }
  }
  const scheduleLookup = Object.create(null)
  for (let i = 0; i < data.courses.length; i++) {
    const c = data.courses[i]
    if (c && c.i) scheduleLookup[String(c.i).toLowerCase()] = c
  }
  const sdNum = parseDateNumber(data.semester.sd)
  const firstMonday = sdNum === null ? null : sdNum - (isoWeekday(sdNum) - 1)
  return {
    data: data,
    sectionMap: sectionMap,
    exceptionMap: exceptionMap,
    arrivalExceptionsByDate: arrivalExceptionsByDate,
    scheduleLookup: scheduleLookup,
    firstMonday: firstMonday
  }
}

function exceptionFor(state, scheduleId, dateIso) {
  if (!scheduleId) return null
  return state.exceptionMap[String(scheduleId).toLowerCase() + '|' + dateIso] || null
}

export function actualWeekNumber(state, now) {
  if (state.firstMonday === null) return 1
  const today = todayNumber(now)
  const monday = today - (isoWeekday(today) - 1)
  return Math.floor((monday - state.firstMonday) / 7) + 1
}

export function displayWeekNumber(state, now) {
  const tw = Math.max(1, state.data.semester.tw || 20)
  const week = actualWeekNumber(state, now)
  return Math.max(1, Math.min(tw, week))
}

function baseWeekdayMatches(ev, wd, sdWd, dayNum, sdNum) {
  const hasDays = Array.isArray(ev.d) && ev.d.length > 0
  if (ev.f === 'daily') return !hasDays || ev.d.indexOf(wd) >= 0
  if (ev.f === 'workdays') return wd <= 5 && (!hasDays || ev.d.indexOf(wd) >= 0)
  if (ev.f === 'weekends') return wd >= 6 && (!hasDays || ev.d.indexOf(wd) >= 0)
  if (ev.f === 'weekly' || ev.f === 'biweekly' || ev.f === 'customDays' || ev.f === 'customWeeks') {
    return hasDays ? ev.d.indexOf(wd) >= 0 : wd === sdWd
  }
  if (ev.f === 'monthly') {
    return new Date(dayNum * DAY_MS).getUTCDate() === new Date(sdNum * DAY_MS).getUTCDate()
  }
  return false
}

function intervalMatches(ev, dayNum, sdNum, wd, sdWd) {
  const interval = ev.f === 'biweekly' ? 2 : Math.max(1, Number(ev.iw) || 1)
  if (interval <= 1) return true
  const startMonday = sdNum - (sdWd - 1)
  const curMonday = dayNum - (wd - 1)
  const weekDiff = Math.floor((curMonday - startMonday) / 7)
  return ((weekDiff % interval) + interval) % interval === 0
}

function customWeeksMatch(ev, dayNum, wd, firstMonday) {
  if (!Array.isArray(ev.cw) || ev.cw.length === 0) return true
  if (firstMonday === null) return false
  const curMonday = dayNum - (wd - 1)
  const weekNum = Math.floor((curMonday - firstMonday) / 7) + 1
  return ev.cw.indexOf(weekNum) >= 0
}

function occurrenceCountUpTo(ev, sdNum, dayNum, firstMonday) {
  const sdWd = isoWeekday(sdNum)
  const hasCustomWeeks = Array.isArray(ev.cw) && ev.cw.length > 0
  const interval = ev.f === 'biweekly' ? 2 : Math.max(1, Number(ev.iw) || 1)

  if (ev.f !== 'monthly' && !hasCustomWeeks) {
    let perWeek = 0
    for (let offset = 0; offset < 7; offset++) {
      const wd = isoWeekday(sdNum + offset)
      if (baseWeekdayMatches(ev, wd, sdWd, sdNum + offset, sdNum)) perWeek++
    }
    if (perWeek === 0) return 0
    const totalDays = dayNum - sdNum + 1
    if (interval <= 1) {
      const fullWeeks = Math.floor(totalDays / 7)
      let count = fullWeeks * perWeek
      const rem = totalDays % 7
      for (let i = 0; i < rem; i++) {
        const n = sdNum + fullWeeks * 7 + i
        if (baseWeekdayMatches(ev, isoWeekday(n), sdWd, n, sdNum)) count++
      }
      return count
    }
    const startMonday = sdNum - (sdWd - 1)
    let count = 0
    const firstWeekEnd = startMonday + 6
    const endDay = Math.min(dayNum, firstWeekEnd)
    for (let n = sdNum; n <= endDay; n++) {
      if (baseWeekdayMatches(ev, isoWeekday(n), sdWd, n, sdNum)) count++
    }
    if (dayNum <= firstWeekEnd) return count
    const firstNextAlignedMonday = startMonday + interval * 7
    if (dayNum < firstNextAlignedMonday) return count
    const blockDays = interval * 7
    const fullCycles = Math.floor((dayNum - firstNextAlignedMonday + 1) / blockDays)
    count += fullCycles * perWeek
    const remStart = firstNextAlignedMonday + fullCycles * blockDays
    for (let n = remStart; n <= dayNum; n++) {
      const wd = isoWeekday(n)
      if (baseWeekdayMatches(ev, wd, sdWd, n, sdNum) && intervalMatches(ev, n, sdNum, wd, sdWd)) {
        count++
      }
    }
    return count
  }

  let count = 0
  const maxEnd = Math.min(dayNum, sdNum + MAX_COUNT_SCAN_DAYS)
  for (let n = sdNum; n <= maxEnd; n++) {
    const wd = isoWeekday(n)
    if (
      baseWeekdayMatches(ev, wd, sdWd, n, sdNum) &&
      intervalMatches(ev, n, sdNum, wd, sdWd) &&
      customWeeksMatch(ev, n, wd, firstMonday)
    ) {
      count++
      if (count > ev.ec) return count
    }
  }
  return count
}

export function eventMatchesDay(ev, dayNum, dateIso, firstMonday) {
  if (!ev || typeof ev !== 'object') return false
  if (Array.isArray(ev.ex) && ev.ex.indexOf(dateIso) >= 0) return false
  const sd = String(ev.sd || '').substring(0, 10)
  if (!sd) return false
  const ed = ev.ed ? String(ev.ed).substring(0, 10) : ''
  if (ev.f === 'none') {
    if (ed && ed >= sd) return dateIso >= sd && dateIso <= ed
    return dateIso === sd
  }
  if (dateIso < sd) return false
  if (ed && dateIso > ed) return false
  if (ev.et === 'untilDate' && ev.eu && dateIso > String(ev.eu).substring(0, 10)) return false
  const sdNum = parseDateNumber(sd)
  if (sdNum === null) return false
  const wd = isoWeekday(dayNum)
  const sdWd = isoWeekday(sdNum)
  if (!baseWeekdayMatches(ev, wd, sdWd, dayNum, sdNum)) return false
  if (!intervalMatches(ev, dayNum, sdNum, wd, sdWd)) return false
  if (!customWeeksMatch(ev, dayNum, wd, firstMonday)) return false
  if (ev.et === 'count' && ev.ec > 0) {
    if (occurrenceCountUpTo(ev, sdNum, dayNum, firstMonday) > ev.ec) return false
  }
  return true
}

function decorateItem(item) {
  const details = []
  if (item.location) details.push('📍 ' + item.location)
  if (item.isCourse) details.push('第' + item.startSection + '-' + item.endSection + '节')
  if (item.teacher) details.push(item.teacher)
  item.detailText = details.join(' · ')
  return item
}

export function projectDay(state, week, dayIndex) {
  const firstMonday = state.firstMonday === null ? todayNumber(new Date()) - (isoWeekday(todayNumber(new Date())) - 1) : state.firstMonday
  const dayNum = firstMonday + (week - 1) * 7 + dayIndex
  const dateIso = dateNumberToIso(dayNum)
  const weekday = dayIndex + 1
  const items = []
  const coursesList = state.data.courses || []

  for (let i = 0; i < coursesList.length; i++) {
    const c = coursesList[i]
    if (!c || c.d !== weekday || !Array.isArray(c.w) || c.w.indexOf(week) < 0) continue
    const ex = exceptionFor(state, c.i, dateIso)
    if (ex && (ex.ty === 'cancel' || ex.ty === 'reschedule')) continue
    const startSec = state.sectionMap[Number(c.a)]
    const endSec = state.sectionMap[Number(c.b)]
    if (!startSec || !endSec) continue
    const sMin = timeToMinutes(startSec.s)
    const eMin = timeToMinutes(endSec.e)
    if (sMin < 0 || eMin <= sMin) continue
    let location = c.l || ''
    if (ex && ex.ty === 'room_change' && ex.tc) location = ex.tc
    items.push(decorateItem({
      key: dateIso + '|' + (c.i || c.t) + '|' + startSec.s,
      scheduleId: c.i || '',
      title: c.t,
      start: startSec.s,
      end: endSec.e,
      sMin: sMin,
      eMin: eMin,
      color: c.c || '#0A84FF',
      isCourse: true,
      startSection: c.a,
      endSection: c.b,
      location: location,
      teacher: c.r || ''
    }))
  }

  const arrivals = state.arrivalExceptionsByDate[dateIso] || []
  for (let i = 0; i < arrivals.length; i++) {
    const ex = arrivals[i]
    const ty = String(ex.ty || '').toLowerCase()
    const c = state.scheduleLookup[String(ex.sid || '').toLowerCase()]
    if (!c) continue
    const first = Number(ex.sa || c.a)
    const last = Number(ex.sb || c.b)
    const startSec = state.sectionMap[first]
    const endSec = state.sectionMap[last]
    if (!startSec || !endSec) continue
    const sMin = timeToMinutes(startSec.s)
    const eMin = timeToMinutes(endSec.e)
    if (sMin < 0 || eMin <= sMin) continue
    const arrival = decorateItem({
      key: dateIso + '|ex' + String(ex.i || c.i || c.t) + '|' + startSec.s,
      scheduleId: c.i || '',
      title: c.t,
      start: startSec.s,
      end: endSec.e,
      sMin: sMin,
      eMin: eMin,
      color: c.c || '#0A84FF',
      isCourse: true,
      startSection: first,
      endSection: last,
      location: ex.tc || c.l || '',
      teacher: c.r || ''
    })
    arrival.detailText = (ty === 'reschedule' ? '调课 · ' : '补课 · ') + (arrival.detailText || '')
    items.push(arrival)
  }

  const eventsList = state.data.events || []
  for (let i = 0; i < eventsList.length; i++) {
    const ev = eventsList[i]
    if (!eventMatchesDay(ev, dayNum, dateIso, state.firstMonday)) continue
    const ex = exceptionFor(state, ev.i, dateIso)
    if (ex && ex.ty === 'cancel') continue
    let location = ev.l || ''
    if (ex && ex.ty === 'room_change' && ex.tc) location = ex.tc
    const sMin = timeToMinutes(ev.s)
    const eMin = timeToMinutes(ev.e)
    if (sMin < 0 || eMin <= sMin) continue
    items.push(decorateItem({
      key: dateIso + '|' + (ev.i || ev.t) + '|' + ev.s,
      scheduleId: ev.i || '',
      title: ev.t,
      start: ev.s,
      end: ev.e,
      sMin: sMin,
      eMin: eMin,
      color: ev.c || '#FF5A5F',
      isCourse: false,
      startSection: 0,
      endSection: 0,
      location: location,
      teacher: ''
    }))
  }

  items.sort(function (a, b) {
    if (a.sMin !== b.sMin) return a.sMin - b.sMin
    if (a.eMin !== b.eMin) return a.eMin - b.eMin
    if (a.isCourse !== b.isCourse) return a.isCourse ? -1 : 1
    return a.title < b.title ? -1 : (a.title > b.title ? 1 : 0)
  })

  const seen = Object.create(null)
  const deduped = []
  for (let i = 0; i < items.length; i++) {
    const it = items[i]
    const key = it.title + '|' + it.start + '|' + it.end
    if (seen[key]) continue
    seen[key] = true
    deduped.push(it)
  }

  const courseItems = []
  for (let i = 0; i < deduped.length; i++) {
    if (deduped[i].isCourse) courseItems.push(deduped[i])
  }

  const finalItems = []
  for (let i = 0; i < deduped.length; i++) {
    const it = deduped[i]
    if (it.isCourse) {
      finalItems.push(it)
      continue
    }
    let overlapsCourse = false
    for (let j = 0; j < courseItems.length; j++) {
      const c = courseItems[j]
      if (it.sMin < c.eMin && c.sMin < it.eMin) {
        overlapsCourse = true
        break
      }
    }
    if (!overlapsCourse) finalItems.push(it)
  }
  return finalItems
}

export function projectWeek(state, week) {
  const data = []
  for (let d = 0; d < 7; d++) data.push(projectDay(state, week, d))
  return data
}

export function buildHero(state, weekData, now, actualWeek) {
  const tw = Math.max(1, state.data.semester.tw || 20)
  if (actualWeek < 1 || actualWeek > tw) return null
  const nowIdx = isoWeekday(todayNumber(now)) - 1
  const nowMin = now.getHours() * 60 + now.getMinutes()
  const todayItems = weekData[nowIdx] || []

  for (let i = 0; i < todayItems.length; i++) {
    const it = todayItems[i]
    if (nowMin < it.eMin) {
      let statusText = '下一项'
      let statusBg = '#10283F'
      let statusColor = '#64D2FF'
      if (nowMin >= it.sMin) {
        const left = Math.max(1, Math.ceil(it.eMin - nowMin))
        statusText = '剩' + left + '分钟'
        statusBg = '#12331F'
        statusColor = '#30D158'
      } else {
        const wait = it.sMin - nowMin
        if (wait <= 60) statusText = wait + '分钟后'
      }
      return {
        title: it.title,
        statusText: statusText,
        statusBg: statusBg,
        statusColor: statusColor,
        metaText: it.isCourse ? '课程' : '日程',
        detailText: it.detailText,
        timeText: it.start + '-' + it.end,
        color: it.color
      }
    }
  }

  for (let offset = 1; offset < 7; offset++) {
    const idx = nowIdx + offset
    if (idx >= 7) break
    const nextItems = weekData[idx] || []
    if (nextItems.length > 0) {
      const it = nextItems[0]
      const prefix = offset === 1 ? '明天' : ('周' + DAY_NAMES[idx])
      return {
        title: it.title,
        statusText: prefix,
        statusBg: '#1C1C1E',
        statusColor: '#A1A1A6',
        metaText: it.isCourse ? '课程' : '日程',
        detailText: it.detailText,
        timeText: it.start + '-' + it.end,
        color: it.color
      }
    }
  }

  if (actualWeek < tw) {
    const nextMondayItems = projectDay(state, actualWeek + 1, 0)
    if (nextMondayItems.length > 0) {
      const it = nextMondayItems[0]
      return {
        title: it.title,
        statusText: nowIdx === 6 ? '明天' : '下周一',
        statusBg: '#1C1C1E',
        statusColor: '#A1A1A6',
        metaText: it.isCourse ? '课程' : '日程',
        detailText: it.detailText,
        timeText: it.start + '-' + it.end,
        color: it.color
      }
    }
  }

  return null
}

export function formatEmptySub(semesterName, currentWeek) {
  return semesterName ? (semesterName + ' · 第' + currentWeek + '周') : ('第' + currentWeek + '周')
}
