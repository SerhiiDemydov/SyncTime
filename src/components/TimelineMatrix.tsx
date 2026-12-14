import { useState } from 'react';
import {
  formatDurationUk,
  formatMinutes,
  stateLabelUk,
} from '../shared/schedule.ts';
import type { DayComparison, SlotState, TimeRange } from '../shared/schedule.ts';

interface TimelineMatrixProps {
  day: DayComparison;
  includePossible: boolean;
}

interface HoveredSegment {
  rowTitle: string;
  range: TimeRange;
}

const ALL_HOURS = Array.from({ length: 25 }, (_, i) => i);
const INNER_HOUR_DIVIDERS = Array.from({ length: 23 }, (_, i) => i + 1);

function segmentColorClass(state: SlotState, isCombinedRow: boolean, includePossible: boolean): string {
  if (state === 'on') {
    return isCombinedRow ? 'bg-emerald-600 hover:bg-emerald-700' : 'bg-emerald-500 hover:bg-emerald-600';
  }
  if (state === 'possible') {
    if (isCombinedRow && includePossible) {
      return 'bg-amber-400 hover:bg-amber-500';
    }
    return 'bg-amber-400 hover:bg-amber-500';
  }
  if (state === 'off') {
    return isCombinedRow ? 'bg-slate-200 hover:bg-slate-300' : 'bg-rose-500/85 hover:bg-rose-600';
  }
  return 'bg-slate-100';
}

function HourlyBarDividers({ darkSurface = false }: { darkSurface?: boolean }) {
  return (
    <div className="absolute inset-0 pointer-events-none z-10">
      {INNER_HOUR_DIVIDERS.map((hour) => {
        const leftPct = (hour / 24) * 100;
        const isMajor = hour % 3 === 0;
        return (
          <div
            key={hour}
            style={{ left: `${leftPct}%` }}
            className={`absolute top-0 bottom-0 ${
              isMajor
                ? darkSurface
                  ? 'w-[1.5px] bg-slate-900/45'
                  : 'w-[1.5px] bg-slate-950/30'
                : darkSurface
                  ? 'w-px bg-slate-900/25'
                  : 'w-px bg-slate-950/15'
            }`}
          />
        );
      })}
    </div>
  );
}

export function TimelineMatrix({ day, includePossible }: TimelineMatrixProps) {
  const [hovered, setHovered] = useState<HoveredSegment | null>(null);
  const nowMin = day.currentStatus?.nowMin ?? null;
  const nowPercent = nowMin !== null ? (nowMin / 1440) * 100 : null;
  const rowCount = day.people.length;

  const commonSegments: TimeRange[] = includePossible
    ? day.commonTimeline
    : day.commonTimeline.map((seg) =>
        seg.state === 'possible' ? { ...seg, state: 'off' } : seg,
      );

  return (
    <section
      id="timeline"
      className="bg-white border border-slate-200 rounded-xl overflow-hidden"
    >
      <div className="px-6 py-4 border-b border-slate-200 flex flex-wrap items-center justify-between gap-4">
        <div>
          <h2 className="text-base font-semibold text-slate-900">
            24-годинна шкала перетину · {day.dateLabel}
          </h2>
          <p className="text-xs text-slate-500 mt-0.5">
            Кожна вертикальна лінія позначає межу 1 години (підсилені лінії — кожні 3 години).
          </p>
        </div>

        <div className="flex flex-wrap items-center gap-4 text-xs text-slate-600">
          <span className="inline-flex items-center gap-1.5">
            <span className="w-3 h-3 rounded-sm bg-emerald-500 inline-block" aria-hidden="true" />
            Світло є
          </span>
          <span className="inline-flex items-center gap-1.5">
            <span className="w-3 h-3 rounded-sm bg-amber-400 inline-block" aria-hidden="true" />
            Можливе відключення
          </span>
          <span className="inline-flex items-center gap-1.5">
            <span className="w-3 h-3 rounded-sm bg-rose-500/85 inline-block" aria-hidden="true" />
            Відключення
          </span>
          <span className="inline-flex items-center gap-1.5">
            <span className="w-3 h-3 rounded-sm bg-slate-200 inline-block" aria-hidden="true" />
            Очікується графік
          </span>
        </div>
      </div>

      <div className="px-6 py-5 overflow-x-auto">
        <div className="min-w-[780px] relative">
          {/* Hour axis (00..24) */}
          <div className="grid grid-cols-[200px_1fr] gap-4 mb-2">
            <div className="text-xs font-medium text-slate-500">Адреса / Група</div>
            <div className="relative h-5">
              {ALL_HOURS.map((hour) => {
                const leftPct = (hour / 24) * 100;
                const translate =
                  hour === 0 ? 'translate-x-0' : hour === 24 ? '-translate-x-full' : '-translate-x-1/2';
                const isMajor = hour % 3 === 0;
                const isEven = hour % 2 === 0;
                return (
                  <span
                    key={hour}
                    style={{ left: `${leftPct}%` }}
                    className={`absolute top-0 font-mono tabular-nums ${translate} ${
                      isMajor
                        ? 'text-[11px] font-semibold text-slate-600'
                        : isEven
                          ? 'text-[11px] text-slate-400'
                          : 'text-[10px] text-slate-300'
                    }`}
                  >
                    {String(hour).padStart(2, '0')}
                  </span>
                );
              })}
            </div>
          </div>

          <div className="space-y-3 relative">
            {/* Address rows */}
            {day.people.map((item) => (
              <div key={item.person.id} className="grid grid-cols-[200px_1fr] gap-4 items-center">
                <div className="min-w-0">
                  <div className="text-sm font-medium text-slate-900 truncate">
                    {item.person.name}
                  </div>
                  <div className="text-xs text-slate-500 font-mono tabular-nums truncate">
                    {item.person.regionLabel} · {item.person.group}
                  </div>
                </div>

                <div className="relative h-9 bg-slate-100 rounded-md overflow-hidden flex border border-slate-200/80">
                  {item.segments.map((seg, idx) => {
                    const widthPct = ((seg.endMin - seg.startMin) / 1440) * 100;
                    return (
                      <div
                        key={`${item.person.id}-${idx}`}
                        style={{ width: `${widthPct}%` }}
                        onMouseEnter={() => setHovered({ rowTitle: item.person.name, range: seg })}
                        onMouseLeave={() => setHovered(null)}
                        className={`h-full transition-colors ${segmentColorClass(
                          seg.state,
                          false,
                          includePossible,
                        )}`}
                        title={`${item.person.name}: ${formatMinutes(seg.startMin)}–${formatMinutes(
                          seg.endMin,
                        )} (${stateLabelUk(seg.state)})`}
                      />
                    );
                  })}

                  <HourlyBarDividers />

                  {nowPercent !== null && (
                    <div
                      style={{ left: `${nowPercent}%` }}
                      className="absolute top-0 bottom-0 w-0.5 bg-slate-900 pointer-events-none z-20"
                      aria-hidden="true"
                    />
                  )}
                </div>
              </div>
            ))}

            {/* Divider */}
            <div className="border-t border-slate-200 my-1" />

            {/* Combined intersection row */}
            <div className="grid grid-cols-[200px_1fr] gap-4 items-center pt-1">
              <div className="min-w-0">
                <div className="text-sm font-semibold text-slate-900 truncate">
                  Спільне світло (Київ)
                </div>
                <div className="text-xs text-slate-500 font-mono tabular-nums truncate">
                  2 адреси ·{' '}
                  {formatDurationUk(
                    includePossible ? day.totalIncludingPossibleMinutes : day.totalGuaranteedMinutes,
                  )}
                </div>
              </div>

              <div className="relative h-11 bg-slate-100 rounded-md overflow-hidden flex border border-slate-300">
                {commonSegments.map((seg, idx) => {
                  const widthPct = ((seg.endMin - seg.startMin) / 1440) * 100;
                  const label =
                    seg.state === 'on'
                      ? 'Світло є на Практична, 1 та Речинського, 25'
                      : seg.state === 'possible'
                        ? 'Можливе відключення (Практична, 1 / Речинського, 25)'
                        : seg.state === 'unknown'
                          ? 'Очікується графік'
                          : 'Немає спільного світла';
                  return (
                    <div
                      key={`common-${idx}`}
                      style={{ width: `${widthPct}%` }}
                      onMouseEnter={() => setHovered({ rowTitle: 'Спільне світло', range: seg })}
                      onMouseLeave={() => setHovered(null)}
                      className={`h-full transition-colors ${segmentColorClass(
                        seg.state,
                        true,
                        includePossible,
                      )}`}
                      title={`${label}: ${formatMinutes(seg.startMin)}–${formatMinutes(seg.endMin)}`}
                    />
                  );
                })}

                <HourlyBarDividers darkSurface />

                {nowPercent !== null && (
                  <div
                    style={{ left: `${nowPercent}%` }}
                    className="absolute top-0 bottom-0 w-0.5 bg-slate-900 pointer-events-none z-20"
                    aria-hidden="true"
                  />
                )}
              </div>
            </div>
          </div>

          {/* Interactive detail readout */}
          <div className="mt-4 pt-3 border-t border-slate-100 flex flex-wrap items-center justify-between gap-2 text-xs text-slate-600 min-h-[28px]">
            {hovered ? (
              <div className="flex items-center gap-2 font-mono tabular-nums">
                <span className="font-sans font-medium text-slate-900">{hovered.rowTitle}:</span>
                <span>
                  {formatMinutes(hovered.range.startMin)}–{formatMinutes(hovered.range.endMin)}
                </span>
                <span aria-hidden="true">·</span>
                <span>{formatDurationUk(hovered.range.endMin - hovered.range.startMin)}</span>
                <span aria-hidden="true">·</span>
                <span className="font-sans text-slate-700">{stateLabelUk(hovered.range.state)}</span>
              </div>
            ) : (
              <span className="text-slate-400">
                {day.currentStatus
                  ? `Вертикальна лінія показує поточний київський час (${day.currentStatus.nowFormatted}).`
                  : 'Наведіть курсор на сегмент шкали для перегляду точного інтервалу.'}
              </span>
            )}
          </div>
        </div>
      </div>
    </section>
  );
}
