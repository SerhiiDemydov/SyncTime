export const PEOPLE = [
  { id: 'praktychna-1', name: 'Практична, 1', source: 'yasno-kyiv', group: '26.1', regionLabel: 'Київ (Yasno)' },
  { id: 'rechynskoho-25', name: 'Речинського, 25', source: 'yasno-kyiv', group: '60.1', regionLabel: 'Київ (Yasno)' },
  { id: 'poltava', name: 'Полтава', source: 'poltava', group: '3.1', regionLabel: 'Полтаваобленерго' },
] as const;

export type PersonConfig = (typeof PEOPLE)[number];
export type SlotState = 'on' | 'possible' | 'off' | 'unknown';
export type DayKey = 'today' | 'tomorrow';
export type ScheduleStatus = 'ScheduleApplies' | 'WaitingForSchedule' | 'EmergencyShutdowns' | 'Missing';

export const TZ = 'Europe/Kyiv';
export const YASNO_KYIV_URL =
  'https://app.yasno.ua/api/blackout-service/public/shutdowns/regions/25/dsos/902/planned-outages';
export const POLTAVA_URL =
  'https://raw.githubusercontent.com/yaroslav2901/OE_OUTAGE_DATA/main/data/Poltavaoblenergo.json';

export interface TimeRange {
  startMin: number;
  endMin: number;
  state: SlotState;
}

export interface PersonDaySchedule {
  person: PersonConfig;
  dateStr: string;
  status: ScheduleStatus;
  updatedOn: string | null;
  segments: TimeRange[];
  onRanges: TimeRange[];
  offRanges: TimeRange[];
  possibleRanges: TimeRange[];
  totalOnMinutes: number;
  totalPossibleMinutes: number;
  totalOffMinutes: number;
}

export interface PersonCurrentState {
  id: string;
  name: string;
  group: string;
  state: SlotState;
  nextChangeMin: number | null;
  nextChangeState: SlotState | null;
}

export interface CurrentStatusSummary {
  nowMin: number;
  nowFormatted: string;
  allHavePowerNow: boolean;
  allHavePowerOrPossibleNow: boolean;
  perPersonNow: PersonCurrentState[];
  activeWindow: TimeRange | null;
  nextCommonWindow: TimeRange | null;
}

export interface DayComparison {
  dayKey: DayKey;
  dateStr: string;
  dateLabel: string;
  people: PersonDaySchedule[];
  hasAllSchedules: boolean;
  waitingNames: string[];
  emergencyNames: string[];
  commonTimeline: TimeRange[];
  guaranteedOn: TimeRange[];
  includingPossibleOn: TimeRange[];
  possibleOnlyExtensions: TimeRange[];
  totalGuaranteedMinutes: number;
  totalIncludingPossibleMinutes: number;
  currentStatus: CurrentStatusSummary | null;
}

export interface SchedulesPayload {
  fetchedAt: string;
  kyivNowIso: string;
  kyivTodayStr: string;
  kyivTomorrowStr: string;
  today: DayComparison;
  tomorrow: DayComparison;
  sources: {
    yasnoUpdatedOn: string | null;
    poltavaUpdatedOn: string | null;
  };
}

export function formatMinutes(totalMin: number): string {
  const clamped = Math.max(0, Math.min(1440, Math.round(totalMin)));
  const hours = Math.floor(clamped / 60);
  const mins = clamped % 60;
  return `${String(hours).padStart(2, '0')}:${String(mins).padStart(2, '0')}`;
}

export function formatDurationUk(totalMin: number): string {
  const mins = Math.max(0, Math.round(totalMin));
  const h = Math.floor(mins / 60);
  const m = mins % 60;
  if (h === 0) return `${m} хв`;
  if (m === 0) return `${h} год`;
  return `${h} год ${m} хв`;
}

export function getKyivDateParts(date: Date = new Date()): {
  dateStr: string;
  nowMin: number;
  nowFormatted: string;
} {
  const dtf = new Intl.DateTimeFormat('en-CA', {
    timeZone: TZ,
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
    hour: '2-digit',
    minute: '2-digit',
    hour12: false,
  });
  const parts = dtf.formatToParts(date);
  const get = (type: string) => parts.find((p) => p.type === type)?.value ?? '00';
  const year = get('year');
  const month = get('month');
  const day = get('day');
  const hourRaw = Number(get('hour'));
  const hour = hourRaw === 24 ? 0 : hourRaw;
  const minute = Number(get('minute'));
  const nowMin = hour * 60 + minute;
  return {
    dateStr: `${year}-${month}-${day}`,
    nowMin,
    nowFormatted: `${String(hour).padStart(2, '0')}:${String(minute).padStart(2, '0')}`,
  };
}

export function addDaysToDateStr(dateStr: string, days: number): string {
  const [y, m, d] = dateStr.split('-').map(Number);
  const dt = new Date(Date.UTC(y, m - 1, d + days, 12, 0, 0));
  return dt.toISOString().slice(0, 10);
}

export function formatDateLabelUk(dateStr: string): string {
  const [y, m, d] = dateStr.split('-').map(Number);
  const dt = new Date(Date.UTC(y, m - 1, d, 12, 0, 0));
  const weekday = new Intl.DateTimeFormat('uk-UA', {
    timeZone: 'UTC',
    weekday: 'short',
  }).format(dt);
  return `${String(d).padStart(2, '0')}.${String(m).padStart(2, '0')}.${y} (${weekday})`;
}

export function epochSecToKyivDateStr(sec: number): string {
  return new Intl.DateTimeFormat('en-CA', {
    timeZone: TZ,
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
  }).format(new Date(sec * 1000));
}

export function compressMinuteStates(minutes: SlotState[]): TimeRange[] {
  if (minutes.length === 0) return [];
  const ranges: TimeRange[] = [];
  let startMin = 0;
  let current = minutes[0];
  for (let i = 1; i < minutes.length; i++) {
    if (minutes[i] !== current) {
      ranges.push({ startMin, endMin: i, state: current });
      startMin = i;
      current = minutes[i];
    }
  }
  ranges.push({ startMin, endMin: minutes.length, state: current });
  return ranges;
}

export function expandSegmentsToMinutes(segments: TimeRange[]): SlotState[] {
  const arr: SlotState[] = new Array(1440).fill('unknown');
  for (const seg of segments) {
    const start = Math.max(0, Math.min(1440, seg.startMin));
    const end = Math.max(0, Math.min(1440, seg.endMin));
    for (let m = start; m < end; m++) {
      arr[m] = seg.state;
    }
  }
  return arr;
}

export function buildPersonScheduleFromMinutes(
  person: PersonConfig,
  dateStr: string,
  status: ScheduleStatus,
  updatedOn: string | null,
  minutes: SlotState[],
): PersonDaySchedule {
  const segments = compressMinuteStates(minutes);
  const onRanges = segments.filter((s) => s.state === 'on');
  const offRanges = segments.filter((s) => s.state === 'off');
  const possibleRanges = segments.filter((s) => s.state === 'possible');

  const totalOnMinutes = onRanges.reduce((acc, r) => acc + (r.endMin - r.startMin), 0);
  const totalPossibleMinutes = possibleRanges.reduce((acc, r) => acc + (r.endMin - r.startMin), 0);
  const totalOffMinutes = offRanges.reduce((acc, r) => acc + (r.endMin - r.startMin), 0);

  return {
    person,
    dateStr,
    status,
    updatedOn,
    segments,
    onRanges,
    offRanges,
    possibleRanges,
    totalOnMinutes,
    totalPossibleMinutes,
    totalOffMinutes,
  };
}

function combineStatesAtMinute(states: SlotState[]): SlotState {
  if (states.some((s) => s === 'off')) return 'off';
  if (states.some((s) => s === 'unknown')) return 'unknown';
  if (states.some((s) => s === 'possible')) return 'possible';
  return 'on';
}

function findNextChange(
  minutes: SlotState[],
  nowMin: number,
  currentState: SlotState,
): { nextChangeMin: number | null; nextChangeState: SlotState | null } {
  for (let m = nowMin + 1; m < 1440; m++) {
    if (minutes[m] !== currentState) {
      return { nextChangeMin: m, nextChangeState: minutes[m] };
    }
  }
  return { nextChangeMin: null, nextChangeState: null };
}

export function compareDaySchedules(
  dayKey: DayKey,
  dateStr: string,
  peopleSchedules: PersonDaySchedule[],
  nowInfo?: { nowMin: number; nowFormatted: string },
): DayComparison {
  const waitingNames = peopleSchedules
    .filter((p) => p.status === 'WaitingForSchedule' || p.status === 'Missing')
    .map((p) => p.person.name);
  const emergencyNames = peopleSchedules
    .filter((p) => p.status === 'EmergencyShutdowns')
    .map((p) => p.person.name);
  const hasAllSchedules = waitingNames.length === 0 && emergencyNames.length === 0;

  const perPersonMinutes = peopleSchedules.map((p) => expandSegmentsToMinutes(p.segments));
  const combinedMinutes: SlotState[] = new Array(1440);
  const strictMinutes: SlotState[] = new Array(1440);
  const optimisticMinutes: SlotState[] = new Array(1440);

  for (let m = 0; m < 1440; m++) {
    const states = perPersonMinutes.map((arr) => arr[m]);
    const combined = combineStatesAtMinute(states);
    combinedMinutes[m] = combined;
    strictMinutes[m] = combined === 'on' ? 'on' : 'off';
    optimisticMinutes[m] = combined === 'on' || combined === 'possible' ? 'on' : 'off';
  }

  const commonTimeline = compressMinuteStates(combinedMinutes);
  const guaranteedOn = compressMinuteStates(strictMinutes).filter((r) => r.state === 'on');
  const includingPossibleOn = compressMinuteStates(optimisticMinutes).filter((r) => r.state === 'on');
  const possibleOnlyExtensions = commonTimeline.filter((r) => r.state === 'possible');

  const totalGuaranteedMinutes = guaranteedOn.reduce((acc, r) => acc + (r.endMin - r.startMin), 0);
  const totalIncludingPossibleMinutes = includingPossibleOn.reduce(
    (acc, r) => acc + (r.endMin - r.startMin),
    0,
  );

  let currentStatus: CurrentStatusSummary | null = null;
  if (dayKey === 'today' && nowInfo) {
    const nowMin = Math.max(0, Math.min(1439, nowInfo.nowMin));
    const perPersonNow: PersonCurrentState[] = peopleSchedules.map((p, idx) => {
      const mins = perPersonMinutes[idx];
      const state = mins[nowMin];
      const { nextChangeMin, nextChangeState } = findNextChange(mins, nowMin, state);
      return {
        id: p.person.id,
        name: p.person.name,
        group: p.person.group,
        state,
        nextChangeMin,
        nextChangeState,
      };
    });

    const combinedNow = combinedMinutes[nowMin];
    const allHavePowerNow = combinedNow === 'on';
    const allHavePowerOrPossibleNow = combinedNow === 'on' || combinedNow === 'possible';

    const activeWindow =
      guaranteedOn.find((r) => nowMin >= r.startMin && nowMin < r.endMin) ?? null;
    const nextCommonWindow =
      guaranteedOn.find((r) => r.startMin > nowMin) ?? null;

    currentStatus = {
      nowMin,
      nowFormatted: nowInfo.nowFormatted,
      allHavePowerNow,
      allHavePowerOrPossibleNow,
      perPersonNow,
      activeWindow,
      nextCommonWindow,
    };
  }

  return {
    dayKey,
    dateStr,
    dateLabel: formatDateLabelUk(dateStr),
    people: peopleSchedules,
    hasAllSchedules,
    waitingNames,
    emergencyNames,
    commonTimeline,
    guaranteedOn,
    includingPossibleOn,
    possibleOnlyExtensions,
    totalGuaranteedMinutes,
    totalIncludingPossibleMinutes,
    currentStatus,
  };
}

export function stateLabelUk(state: SlotState): string {
  switch (state) {
    case 'on':
      return 'Світло є';
    case 'possible':
      return 'Можливе відключення';
    case 'off':
      return 'Світла немає';
    case 'unknown':
      return 'Очікується графік';
  }
}

export function formatTelegramDayMessage(
  day: DayComparison,
  options: { includeAddresses?: boolean; mode?: 'full' | 'now' } = {},
): string {
  const { includeAddresses = true, mode = 'full' } = options;
  const lines: string[] = [];

  if (mode === 'now' && day.currentStatus) {
    const cs = day.currentStatus;
    lines.push(`⚡ <b>Стан зараз (${cs.nowFormatted}, Київ)</b>`);
    lines.push('');
    if (!day.hasAllSchedules && day.waitingNames.length > 0) {
      lines.push(`⏳ Немає повного графіка для: ${day.waitingNames.join(', ')}`);
    }
    if (cs.allHavePowerNow) {
      lines.push(`✅ <b>Світло є у всіх трьох!</b>`);
      if (cs.activeWindow) {
        const left = cs.activeWindow.endMin - cs.nowMin;
        lines.push(
          `🕒 Поточне спільне вікно: <code>${formatMinutes(cs.activeWindow.startMin)}–${formatMinutes(cs.activeWindow.endMin)}</code> (залишилось ${formatDurationUk(left)})`,
        );
      }
    } else if (cs.allHavePowerOrPossibleNow) {
      lines.push(`🟡 <b>Зараз можливе відключення на одній із адрес</b>`);
    } else {
      lines.push(`🔴 <b>Зараз світло є не у всіх</b>`);
    }

    if (!cs.allHavePowerNow && cs.nextCommonWindow) {
      const waitMin = cs.nextCommonWindow.startMin - cs.nowMin;
      lines.push(
        `⏭ Наступне спільне світло: <code>${formatMinutes(cs.nextCommonWindow.startMin)}–${formatMinutes(cs.nextCommonWindow.endMin)}</code> (через ${formatDurationUk(waitMin)})`,
      );
    } else if (!cs.allHavePowerNow && day.hasAllSchedules) {
      lines.push(`⚠️ Сьогодні до кінця доби спільних вікон більше немає.`);
    }

    lines.push('');
    for (const p of cs.perPersonNow) {
      const icon =
        p.state === 'on' ? '🟢' : p.state === 'possible' ? '🟡' : p.state === 'off' ? '🔴' : '⚪';
      const nextStr =
        p.nextChangeMin !== null && p.nextChangeState
          ? ` → ${stateLabelUk(p.nextChangeState).toLowerCase()} о ${formatMinutes(p.nextChangeMin)}`
          : '';
      lines.push(`${icon} <b>${p.name}</b> (${p.group}): ${stateLabelUk(p.state)}${nextStr}`);
    }
    return lines.join('\n');
  }

  const titleDay = day.dayKey === 'today' ? 'Сьогодні' : 'Завтра';
  lines.push(`💡 <b>Спільне світло — ${titleDay}, ${day.dateLabel}</b>`);

  if (day.currentStatus) {
    const cs = day.currentStatus;
    if (cs.allHavePowerNow && cs.activeWindow) {
      lines.push(
        `✅ Зараз (${cs.nowFormatted}) світло є у всіх до <code>${formatMinutes(cs.activeWindow.endMin)}</code>`,
      );
    } else if (cs.nextCommonWindow) {
      lines.push(
        `🔴 Зараз (${cs.nowFormatted}) не у всіх · наступне вікно о <code>${formatMinutes(cs.nextCommonWindow.startMin)}</code>`,
      );
    }
  }

  lines.push('');

  if (day.emergencyNames.length > 0) {
    lines.push(`🚨 Екстрені відключення: ${day.emergencyNames.join(', ')}`);
  }

  if (day.waitingNames.length > 0) {
    lines.push(`⏳ Графік ще не опубліковано для: <b>${day.waitingNames.join(', ')}</b>`);
    lines.push('');
  } else {
    if (day.guaranteedOn.length === 0) {
      lines.push('😔 Гарантованих періодів, коли світло є у всіх трьох одночасно, немає.');
    } else {
      lines.push(
        `🟢 <b>Коли світло є у всіх трьох (${formatDurationUk(day.totalGuaranteedMinutes)}):</b>`,
      );
      for (const r of day.guaranteedOn) {
        lines.push(
          `• <code>${formatMinutes(r.startMin)}–${formatMinutes(r.endMin)}</code> (${formatDurationUk(r.endMin - r.startMin)})`,
        );
      }
    }

    if (day.possibleOnlyExtensions.length > 0) {
      lines.push('');
      lines.push(
        `🟡 <b>Додатково можливо є світло (якщо без можливого відкл.):</b>`,
      );
      for (const r of day.possibleOnlyExtensions) {
        lines.push(
          `• <code>${formatMinutes(r.startMin)}–${formatMinutes(r.endMin)}</code> (${formatDurationUk(r.endMin - r.startMin)})`,
        );
      }
    }
    lines.push('');
  }

  if (includeAddresses) {
    lines.push('📍 <b>Відключення по адресах:</b>');
    for (const item of day.people) {
      if (item.status === 'WaitingForSchedule' || item.status === 'Missing') {
        lines.push(`• <b>${item.person.name}</b> (${item.person.group}): графік очікується`);
      } else if (item.status === 'EmergencyShutdowns') {
        lines.push(`• <b>${item.person.name}</b> (${item.person.group}): екстрені відключення`);
      } else {
        const offs =
          item.offRanges.length > 0
            ? item.offRanges.map((r) => `${formatMinutes(r.startMin)}–${formatMinutes(r.endMin)}`).join(', ')
            : 'без відключень';
        const poss =
          item.possibleRanges.length > 0
            ? ` (можл.: ${item.possibleRanges.map((r) => `${formatMinutes(r.startMin)}–${formatMinutes(r.endMin)}`).join(', ')})`
            : '';
        lines.push(`• <b>${item.person.name}</b> (${item.person.group}): ${offs}${poss}`);
      }
    }
  }

  return lines.join('\n');
}

export function formatTelegramPhotoCaption(
  day: DayComparison,
  mode: 'full' | 'now' = 'full',
): string {
  const full = formatTelegramDayMessage(day, { includeAddresses: true, mode });
  const strippedLength = full.replace(/<\/?(b|code)>/g, '').length;
  if (strippedLength <= 980) {
    return full;
  }
  return formatTelegramDayMessage(day, { includeAddresses: false, mode });
}

