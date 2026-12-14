import {
  PEOPLE,
  POLTAVA_URL,
  VINNYTSIA_URL,
  YASNO_KYIV_URL,
  addDaysToDateStr,
  buildPersonScheduleFromMinutes,
  compareDaySchedules,
  epochSecToKyivDateStr,
  getKyivDateParts,
} from '../src/shared/schedule.ts';
import type {
  DayKey,
  PersonConfig,
  PersonDaySchedule,
  ScheduleStatus,
  SchedulesPayload,
  SlotState,
} from '../src/shared/schedule.ts';

interface YasnoSlot {
  start: number;
  end: number;
  type: string;
}

interface YasnoDay {
  slots?: YasnoSlot[];
  date?: string;
  status?: string;
}

interface YasnoGroupData {
  today?: YasnoDay;
  tomorrow?: YasnoDay;
  updatedOn?: string;
}

type YasnoResponse = Record<string, YasnoGroupData>;

interface HourlyOutageResponse {
  regionId?: string;
  lastUpdated?: string;
  fact?: {
    data?: Record<string, Record<string, Record<string, string>>>;
    update?: string;
    today?: number;
  };
}

const CACHE_TTL_MS = 60_000;

let cachedPayload: SchedulesPayload | null = null;
let cachedAtMs = 0;
let inFlightPromise: Promise<SchedulesPayload> | null = null;

async function fetchJsonWithTimeout<T>(url: string, timeoutMs = 12_000): Promise<T> {
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), timeoutMs);
  try {
    const res = await fetch(url, {
      signal: controller.signal,
      headers: {
        'Accept': 'application/json',
        'User-Agent': 'SvitloSync-OutageBot/1.0',
      },
    });
    if (!res.ok) {
      throw new Error(`HTTP ${res.status} while fetching ${url}`);
    }
    return (await res.json()) as T;
  } finally {
    clearTimeout(timer);
  }
}

function mapYasnoSlotType(type: string): SlotState {
  switch (type) {
    case 'NotPlanned':
      return 'on';
    case 'Definite':
      return 'off';
    case 'Possible':
      return 'possible';
    default:
      return 'unknown';
  }
}

function parseYasnoPersonDay(
  person: PersonConfig,
  yasnoData: YasnoResponse,
  dayKey: DayKey,
  fallbackDateStr: string,
): PersonDaySchedule {
  const groupData = yasnoData[person.group];
  const dayData = groupData?.[dayKey];
  const dateStr = dayData?.date ? dayData.date.slice(0, 10) : fallbackDateStr;
  const updatedOn = groupData?.updatedOn ?? null;

  const rawStatus = dayData?.status ?? 'Missing';
  let status: ScheduleStatus = 'Missing';
  if (rawStatus === 'ScheduleApplies') status = 'ScheduleApplies';
  else if (rawStatus === 'WaitingForSchedule') status = 'WaitingForSchedule';
  else if (rawStatus === 'EmergencyShutdowns') status = 'EmergencyShutdowns';

  const minutes: SlotState[] = new Array(1440).fill('unknown');
  const slots = dayData?.slots ?? [];

  if (status === 'ScheduleApplies' && slots.length > 0) {
    for (const slot of slots) {
      const start = Math.max(0, Math.min(1440, Math.round(slot.start)));
      const end = Math.max(0, Math.min(1440, Math.round(slot.end)));
      const mapped = mapYasnoSlotType(slot.type);
      for (let m = start; m < end; m++) {
        minutes[m] = mapped;
      }
    }
  } else if (status === 'ScheduleApplies' && slots.length === 0) {
    status = 'WaitingForSchedule';
  }

  return buildPersonScheduleFromMinutes(person, dateStr, status, updatedOn, minutes);
}

function parseHourlyOutagePersonDay(
  person: PersonConfig,
  outageData: HourlyOutageResponse,
  targetDateStr: string,
  options: { fillThirtyMinGaps?: boolean } = {},
): PersonDaySchedule {
  const factData = outageData.fact?.data ?? {};
  const updatedOn = outageData.lastUpdated ?? outageData.fact?.update ?? null;
  const groupKey = `GPV${person.group}`;

  let matchedHours: Record<string, string> | null = null;
  for (const [tsKey, groups] of Object.entries(factData)) {
    const sec = Number(tsKey);
    if (!Number.isFinite(sec)) continue;
    const dayDate = epochSecToKyivDateStr(sec);
    if (dayDate === targetDateStr) {
      matchedHours = groups?.[groupKey] ?? null;
      break;
    }
  }

  if (!matchedHours) {
    const minutes: SlotState[] = new Array(1440).fill('unknown');
    return buildPersonScheduleFromMinutes(
      person,
      targetDateStr,
      'WaitingForSchedule',
      updatedOn,
      minutes,
    );
  }

  const halfHours: SlotState[] = new Array(48).fill('unknown');
  for (let hour = 1; hour <= 24; hour++) {
    const code = matchedHours[String(hour)];
    const firstIdx = (hour - 1) * 2;
    const secondIdx = firstIdx + 1;

    let firstHalf: SlotState = 'unknown';
    let secondHalf: SlotState = 'unknown';

    switch (code) {
      case 'yes':
        firstHalf = 'on';
        secondHalf = 'on';
        break;
      case 'no':
        firstHalf = 'off';
        secondHalf = 'off';
        break;
      case 'maybe':
        firstHalf = 'possible';
        secondHalf = 'possible';
        break;
      case 'first':
        firstHalf = 'off';
        secondHalf = 'on';
        break;
      case 'second':
        firstHalf = 'on';
        secondHalf = 'off';
        break;
      case 'mfirst':
        firstHalf = 'possible';
        secondHalf = 'on';
        break;
      case 'msecond':
        firstHalf = 'on';
        secondHalf = 'possible';
        break;
      default:
        firstHalf = 'unknown';
        secondHalf = 'unknown';
    }

    halfHours[firstIdx] = firstHalf;
    halfHours[secondIdx] = secondHalf;
  }

  // Fill 30-minute gaps between definite outage ('off') and possible outage ('possible') with 'off' (+30 min)
  if (options.fillThirtyMinGaps) {
    for (let i = 0; i < 48; i++) {
      if (halfHours[i] === 'on') {
        const prev = i > 0 ? halfHours[i - 1] : null;
        const next = i < 47 ? halfHours[i + 1] : null;
        if ((prev === 'off' && next === 'possible') || (prev === 'possible' && next === 'off')) {
          halfHours[i] = 'off';
        }
      }
    }
  }

  const minutes: SlotState[] = new Array(1440).fill('unknown');
  for (let i = 0; i < 48; i++) {
    const startMin = i * 30;
    const endMin = startMin + 30;
    for (let m = startMin; m < endMin; m++) {
      minutes[m] = halfHours[i];
    }
  }

  return buildPersonScheduleFromMinutes(
    person,
    targetDateStr,
    'ScheduleApplies',
    updatedOn,
    minutes,
  );
}

function parsePersonForDay(
  person: PersonConfig,
  yasnoData: YasnoResponse,
  poltavaData: HourlyOutageResponse,
  vinnytsiaData: HourlyOutageResponse,
  dayKey: DayKey,
  dateStr: string,
): PersonDaySchedule {
  if (person.source === 'yasno-kyiv') {
    return parseYasnoPersonDay(person, yasnoData, dayKey, dateStr);
  }
  if (person.source === 'poltava') {
    return parseHourlyOutagePersonDay(person, poltavaData, dateStr, { fillThirtyMinGaps: true });
  }
  return parseHourlyOutagePersonDay(person, vinnytsiaData, dateStr, { fillThirtyMinGaps: false });
}

export async function getSchedules(forceRefresh = false): Promise<SchedulesPayload> {
  const nowMs = Date.now();
  if (!forceRefresh && cachedPayload && nowMs - cachedAtMs < CACHE_TTL_MS) {
    return refreshTodayCurrentClock(cachedPayload);
  }

  if (inFlightPromise && !forceRefresh) {
    return inFlightPromise;
  }

  inFlightPromise = (async () => {
    const [yasnoData, poltavaData, vinnytsiaData] = await Promise.all([
      fetchJsonWithTimeout<YasnoResponse>(YASNO_KYIV_URL),
      fetchJsonWithTimeout<HourlyOutageResponse>(POLTAVA_URL),
      fetchJsonWithTimeout<HourlyOutageResponse>(VINNYTSIA_URL),
    ]);

    const nowDate = new Date();
    const kyivNow = getKyivDateParts(nowDate);
    const kyivTodayStr = kyivNow.dateStr;
    const kyivTomorrowStr = addDaysToDateStr(kyivTodayStr, 1);

    const todayPeople = PEOPLE.map((person) =>
      parsePersonForDay(person, yasnoData, poltavaData, vinnytsiaData, 'today', kyivTodayStr),
    );

    const tomorrowPeople = PEOPLE.map((person) =>
      parsePersonForDay(person, yasnoData, poltavaData, vinnytsiaData, 'tomorrow', kyivTomorrowStr),
    );

    const today = compareDaySchedules('today', kyivTodayStr, todayPeople, {
      nowMin: kyivNow.nowMin,
      nowFormatted: kyivNow.nowFormatted,
    });
    const tomorrow = compareDaySchedules('tomorrow', kyivTomorrowStr, tomorrowPeople);

    const yasnoUpdatedOn =
      yasnoData[PEOPLE[0].group]?.updatedOn ?? yasnoData[PEOPLE[1].group]?.updatedOn ?? null;
    const poltavaUpdatedOn = poltavaData.lastUpdated ?? poltavaData.fact?.update ?? null;
    const vinnytsiaUpdatedOn = vinnytsiaData.lastUpdated ?? vinnytsiaData.fact?.update ?? null;

    const payload: SchedulesPayload = {
      fetchedAt: nowDate.toISOString(),
      kyivNowIso: nowDate.toISOString(),
      kyivTodayStr,
      kyivTomorrowStr,
      today,
      tomorrow,
      sources: {
        yasnoUpdatedOn,
        poltavaUpdatedOn,
        vinnytsiaUpdatedOn,
      },
    };

    cachedPayload = payload;
    cachedAtMs = Date.now();
    return payload;
  })();

  try {
    return await inFlightPromise;
  } finally {
    inFlightPromise = null;
  }
}

function refreshTodayCurrentClock(payload: SchedulesPayload): SchedulesPayload {
  const nowDate = new Date();
  const kyivNow = getKyivDateParts(nowDate);
  if (kyivNow.dateStr !== payload.kyivTodayStr) {
    return payload;
  }
  const today = compareDaySchedules('today', payload.kyivTodayStr, payload.today.people, {
    nowMin: kyivNow.nowMin,
    nowFormatted: kyivNow.nowFormatted,
  });
  return {
    ...payload,
    kyivNowIso: nowDate.toISOString(),
    today,
  };
}
