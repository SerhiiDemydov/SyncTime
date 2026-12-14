import { useCallback, useEffect, useState } from 'react';
import { AlertCircle, CheckCircle2, Clock, RefreshCw, Zap, ZapOff } from 'lucide-react';
import {
  formatDurationUk,
  formatMinutes,
  stateLabelUk,
} from './shared/schedule.ts';
import type { DayComparison, DayKey, SchedulesPayload, TimeRange } from './shared/schedule.ts';
import { TimelineMatrix } from './components/TimelineMatrix.tsx';
import { TelegramBotPanel } from './components/TelegramBotPanel.tsx';
import type { BotStatusInfo } from './components/TelegramBotPanel.tsx';

function formatIsoTimeKyiv(iso: string | null): string {
  if (!iso) return '—';
  const dt = new Date(iso);
  if (Number.isNaN(dt.getTime())) return iso;
  return new Intl.DateTimeFormat('uk-UA', {
    timeZone: 'Europe/Kyiv',
    day: '2-digit',
    month: '2-digit',
    hour: '2-digit',
    minute: '2-digit',
  }).format(dt);
}

function getLongestRange(ranges: TimeRange[]): TimeRange | null {
  if (ranges.length === 0) return null;
  return ranges.reduce((best, curr) =>
    curr.endMin - curr.startMin > best.endMin - best.startMin ? curr : best,
  );
}

export default function App() {
  const [data, setData] = useState<SchedulesPayload | null>(null);
  const [botStatus, setBotStatus] = useState<BotStatusInfo | null>(null);
  const [loading, setLoading] = useState<boolean>(true);
  const [refreshing, setRefreshing] = useState<boolean>(false);
  const [error, setError] = useState<string | null>(null);
  const [selectedDay, setSelectedDay] = useState<DayKey>('today');
  const [includePossible, setIncludePossible] = useState<boolean>(false);

  const fetchBotStatus = useCallback(async () => {
    try {
      const res = await fetch('/api/telegram/status');
      if (res.ok) {
        const json = (await res.json()) as BotStatusInfo;
        setBotStatus(json);
      }
    } catch {
      // Keep previous status if transient error
    }
  }, []);

  const fetchSchedules = useCallback(async (forceRefresh = false) => {
    if (forceRefresh) {
      setRefreshing(true);
    } else {
      setLoading(true);
    }
    setError(null);
    try {
      const url = forceRefresh ? '/api/schedules?refresh=1' : '/api/schedules';
      const res = await fetch(url);
      const json = (await res.json()) as SchedulesPayload & { error?: string };
      if (!res.ok) {
        throw new Error(json.error ?? 'Не вдалося завантажити графіки');
      }
      setData(json);
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Помилка завантаження даних');
    } finally {
      setLoading(false);
      setRefreshing(false);
    }
  }, []);

  useEffect(() => {
    void fetchSchedules(false);
    void fetchBotStatus();
    const timer = setInterval(() => {
      void fetchSchedules(false);
    }, 60_000);
    return () => clearInterval(timer);
  }, [fetchSchedules, fetchBotStatus]);

  const activeDay: DayComparison | null = data
    ? selectedDay === 'today'
      ? data.today
      : data.tomorrow
    : null;

  const activeRanges = activeDay
    ? includePossible
      ? activeDay.includingPossibleOn
      : activeDay.guaranteedOn
    : [];

  const totalCommonMinutes = activeDay
    ? includePossible
      ? activeDay.totalIncludingPossibleMinutes
      : activeDay.totalGuaranteedMinutes
    : 0;

  const longestWindow = getLongestRange(activeRanges);
  const todayStatus = data?.today.currentStatus ?? null;

  return (
    <div className="min-h-screen bg-slate-50 text-slate-900 flex flex-col">
      {/* Top Bar: strict 3-zone contract */}
      <header className="bg-white border-b border-slate-200 sticky top-0 z-30">
        <div className="max-w-[1200px] mx-auto px-6 h-16 flex items-center justify-between gap-8">
          <a
            href="#top"
            className="text-lg font-display font-bold tracking-tight text-slate-900 whitespace-nowrap shrink-0"
          >
            SvitloSync
          </a>

          <nav
            aria-label="Основна навігація"
            className="hidden md:flex items-center gap-6 text-sm font-medium text-slate-600"
          >
            <a
              href="#timeline"
              className="hover:text-slate-900 transition-colors whitespace-nowrap shrink-0"
            >
              Таймлайн
            </a>
            <a
              href="#windows"
              className="hover:text-slate-900 transition-colors whitespace-nowrap shrink-0"
            >
              Спільні вікна
            </a>
            <a
              href="#addresses"
              className="hover:text-slate-900 transition-colors whitespace-nowrap shrink-0"
            >
              Адреси
            </a>
            <a
              href="#telegram"
              className="hover:text-slate-900 transition-colors whitespace-nowrap shrink-0"
            >
              Telegram-бот
            </a>
          </nav>

          <div className="flex items-center shrink-0">
            <button
              type="button"
              onClick={() => {
                void fetchSchedules(true);
                void fetchBotStatus();
              }}
              disabled={refreshing}
              className="inline-flex items-center gap-2 px-4 py-2 text-xs font-medium text-white bg-slate-900 hover:bg-slate-800 disabled:opacity-60 rounded-lg transition-colors whitespace-nowrap shrink-0"
            >
              <RefreshCw className={`w-3.5 h-3.5 ${refreshing ? 'animate-spin' : ''}`} />
              {refreshing ? 'Оновлення...' : 'Оновити дані'}
            </button>
          </div>
        </div>
      </header>

      <main id="top" className="flex-1 max-w-[1200px] w-full mx-auto px-6 py-8 space-y-6">
        {/* Hero / Summary Strip */}
        <section className="space-y-5">
          <div className="flex flex-col lg:flex-row lg:items-end justify-between gap-4">
            <div className="space-y-1.5">
              <div className="flex flex-wrap items-center gap-2 text-xs text-slate-500">
                <span>Europe/Kyiv</span>
                <span aria-hidden="true">·</span>
                <span>Yasno Київ (26.1, 60.1) + Полтава (3.1) + Жмеринка (4.1)</span>
                {data && (
                  <>
                    <span aria-hidden="true">·</span>
                    <span className="font-mono tabular-nums">
                      Оновлено {formatIsoTimeKyiv(data.fetchedAt)}
                    </span>
                  </>
                )}
              </div>
              <h1 className="text-2xl sm:text-3xl font-display font-bold tracking-tight text-slate-900 text-balance max-w-2xl">
                Спільне світло: Практична, 1 та Речинського, 25
              </h1>
            </div>

            {/* Day Switcher & Possible Toggle */}
            <div className="flex flex-wrap items-center gap-3">
              <div className="flex items-center gap-1 p-1 bg-slate-200/70 rounded-lg">
                <button
                  type="button"
                  onClick={() => setSelectedDay('today')}
                  className={`px-3.5 py-1.5 text-xs font-medium rounded-md transition-colors whitespace-nowrap shrink-0 ${
                    selectedDay === 'today'
                      ? 'bg-white text-slate-900 shadow-xs'
                      : 'text-slate-600 hover:text-slate-900'
                  }`}
                >
                  Сьогодні{data ? ` · ${data.today.dateStr.slice(5).split('-').reverse().join('.')}` : ''}
                </button>
                <button
                  type="button"
                  onClick={() => setSelectedDay('tomorrow')}
                  className={`px-3.5 py-1.5 text-xs font-medium rounded-md transition-colors whitespace-nowrap shrink-0 ${
                    selectedDay === 'tomorrow'
                      ? 'bg-white text-slate-900 shadow-xs'
                      : 'text-slate-600 hover:text-slate-900'
                  }`}
                >
                  Завтра{data ? ` · ${data.tomorrow.dateStr.slice(5).split('-').reverse().join('.')}` : ''}
                </button>
              </div>

              <button
                type="button"
                onClick={() => setIncludePossible((prev) => !prev)}
                aria-pressed={includePossible}
                className={`px-3.5 py-2 text-xs font-medium rounded-lg border transition-colors whitespace-nowrap shrink-0 ${
                  includePossible
                    ? 'bg-amber-50 border-amber-300 text-amber-900'
                    : 'bg-white border-slate-200 text-slate-700 hover:bg-slate-50'
                }`}
              >
                {includePossible ? 'Враховуються можливі вікна' : 'Тільки гарантоване світло'}
              </button>
            </div>
          </div>

          {/* Error Banner */}
          {error && (
            <div className="bg-rose-50 border border-rose-200 rounded-xl p-4 flex flex-wrap items-center justify-between gap-3">
              <div className="flex items-center gap-2.5 text-sm text-rose-800">
                <AlertCircle className="w-4 h-4 shrink-0" />
                <span>{error}</span>
              </div>
              <button
                type="button"
                onClick={() => void fetchSchedules(true)}
                className="px-3 py-1.5 text-xs font-medium text-rose-900 bg-white border border-rose-200 rounded-lg hover:bg-rose-100 transition-colors whitespace-nowrap shrink-0"
              >
                Спробувати знову
              </button>
            </div>
          )}

          {/* 4-column KPI Strip */}
          {loading && !data ? (
            <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 bg-white border border-slate-200 rounded-xl divide-y sm:divide-y-0 sm:divide-x divide-slate-200 animate-pulse">
              {[0, 1, 2, 3].map((idx) => (
                <div key={idx} className="p-5 space-y-2.5">
                  <div className="h-3 bg-slate-200 rounded w-24" />
                  <div className="h-6 bg-slate-200 rounded w-36" />
                  <div className="h-3 bg-slate-100 rounded w-28" />
                </div>
              ))}
            </div>
          ) : data && activeDay ? (
            <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 bg-white border border-slate-200 rounded-xl divide-y sm:divide-y-0 sm:divide-x divide-slate-200">
              {/* KPI 1: Current live status */}
              <div className="p-5 space-y-1">
                <div className="text-xs text-slate-500">
                  Стан зараз · {todayStatus?.nowFormatted ?? '—'}
                </div>
                <div className="flex items-center gap-2">
                  {todayStatus?.allHavePowerNow ? (
                    <>
                      <CheckCircle2 className="w-5 h-5 text-emerald-600 shrink-0" />
                      <span className="text-base font-semibold text-emerald-700">
                        Світло є на обох
                      </span>
                    </>
                  ) : todayStatus?.allHavePowerOrPossibleNow ? (
                    <>
                      <Zap className="w-5 h-5 text-amber-600 shrink-0" />
                      <span className="text-base font-semibold text-amber-700">
                        Можливе відключення
                      </span>
                    </>
                  ) : (
                    <>
                      <ZapOff className="w-5 h-5 text-rose-600 shrink-0" />
                      <span className="text-base font-semibold text-rose-700">
                        Не на обох адресах
                      </span>
                    </>
                  )}
                </div>
                <div className="text-xs text-slate-500 font-mono tabular-nums">
                  {todayStatus?.activeWindow
                    ? `Вікно до ${formatMinutes(todayStatus.activeWindow.endMin)}`
                    : todayStatus?.nextCommonWindow
                      ? `Наступне о ${formatMinutes(todayStatus.nextCommonWindow.startMin)}`
                      : 'Перевірте таблицю нижче'}
                </div>
              </div>

              {/* KPI 2: Total common power hours */}
              <div className="p-5 space-y-1">
                <div className="text-xs text-slate-500">
                  {includePossible ? 'Разом (з можливими)' : 'Гарантовано разом'}
                </div>
                <div className="text-2xl font-display font-bold font-mono tabular-nums text-slate-900">
                  {activeDay.hasAllSchedules ? formatDurationUk(totalCommonMinutes) : 'Очікується'}
                </div>
                <div className="text-xs text-slate-500 font-mono tabular-nums">
                  {activeDay.hasAllSchedules
                    ? `Спільних вікон: ${activeRanges.length}`
                    : `Немає графіка: ${activeDay.waitingNames.length}`}
                </div>
              </div>

              {/* KPI 3: Longest common window */}
              <div className="p-5 space-y-1">
                <div className="text-xs text-slate-500">Найдовше спільне вікно</div>
                <div className="text-2xl font-display font-bold font-mono tabular-nums text-slate-900">
                  {longestWindow
                    ? `${formatMinutes(longestWindow.startMin)}–${formatMinutes(longestWindow.endMin)}`
                    : '—'}
                </div>
                <div className="text-xs text-slate-500 font-mono tabular-nums">
                  {longestWindow
                    ? `Тривалість: ${formatDurationUk(longestWindow.endMin - longestWindow.startMin)}`
                    : 'Немає підтверджених вікон'}
                </div>
              </div>

              {/* KPI 4: Next common window */}
              <div className="p-5 space-y-1">
                <div className="text-xs text-slate-500">Наступне спільне світло</div>
                <div className="text-2xl font-display font-bold font-mono tabular-nums text-slate-900">
                  {todayStatus?.nextCommonWindow
                    ? `${formatMinutes(todayStatus.nextCommonWindow.startMin)}–${formatMinutes(
                        todayStatus.nextCommonWindow.endMin,
                      )}`
                    : todayStatus?.activeWindow
                      ? 'Триває зараз'
                      : '—'}
                </div>
                <div className="text-xs text-slate-500 font-mono tabular-nums">
                  {todayStatus?.nextCommonWindow
                    ? `Через ${formatDurationUk(todayStatus.nextCommonWindow.startMin - todayStatus.nowMin)}`
                    : todayStatus?.activeWindow
                      ? `Ще ${formatDurationUk(todayStatus.activeWindow.endMin - todayStatus.nowMin)}`
                      : 'На сьогодні вікон більше немає'}
                </div>
              </div>
            </div>
          ) : null}
        </section>

        {/* Waiting / Emergency notices if any */}
        {activeDay && activeDay.waitingNames.length > 0 && (
          <div className="bg-amber-50 border border-amber-200 rounded-xl px-5 py-3.5 flex items-center gap-3 text-sm text-amber-900">
            <Clock className="w-4 h-4 shrink-0 text-amber-700" />
            <span>
              Графік на <strong>{activeDay.dateLabel}</strong> ще не опубліковано для:{' '}
              <strong>{activeDay.waitingNames.join(', ')}</strong>. Щойно постачальник оновить дані,
              перетин зʼявиться автоматично.
            </span>
          </div>
        )}

        {/* 24-hour Timeline Matrix */}
        {activeDay ? (
          <TimelineMatrix day={activeDay} includePossible={includePossible} />
        ) : loading ? (
          <div className="bg-white border border-slate-200 rounded-xl p-6 h-72 animate-pulse" />
        ) : null}

        {/* Common Windows Table + Per-Address Breakdown */}
        {activeDay && (
          <div className="grid grid-cols-1 lg:grid-cols-12 gap-6 items-start">
            {/* Common Power Windows */}
            <section
              id="windows"
              className="lg:col-span-5 bg-white border border-slate-200 rounded-xl overflow-hidden"
            >
              <div className="px-6 py-4 border-b border-slate-200 flex items-center justify-between gap-4">
                <div>
                  <h2 className="text-base font-semibold text-slate-900">
                    Періоди спільного світла
                  </h2>
                  <p className="text-xs text-slate-500 mt-0.5">
                    Інтервали, коли світло є одночасно на Практична, 1 та Речинського, 25.
                  </p>
                </div>
              </div>

              {!activeDay.hasAllSchedules ? (
                <div className="p-6 text-sm text-slate-600">
                  Для розрахунку спільних вікон потрібні опубліковані графіки Практична, 1 та Речинського, 25.
                  Очікуємо дані для: {activeDay.waitingNames.join(', ')}.
                </div>
              ) : activeRanges.length === 0 ? (
                <div className="p-6 text-sm text-slate-600">
                  На цю добу немає інтервалів, коли світло є одночасно на Практична, 1 та Речинського, 25.
                </div>
              ) : (
                <div className="overflow-x-auto">
                  <table className="w-full text-left border-collapse">
                    <thead>
                      <tr className="border-b border-slate-200 text-xs font-medium text-slate-500 bg-slate-50/60">
                        <th className="py-2.5 px-6">Часове вікно</th>
                        <th className="py-2.5 px-4 text-right">Тривалість</th>
                        <th className="py-2.5 px-6 text-right">Статус</th>
                      </tr>
                    </thead>
                    <tbody className="divide-y divide-slate-100 text-sm">
                      {activeRanges.map((range, idx) => {
                        const isCurrentlyActive =
                          selectedDay === 'today' &&
                          todayStatus &&
                          todayStatus.nowMin >= range.startMin &&
                          todayStatus.nowMin < range.endMin;

                        return (
                          <tr
                            key={`${range.startMin}-${range.endMin}-${idx}`}
                            className={`h-11 transition-colors ${
                              isCurrentlyActive ? 'bg-emerald-50/70' : 'hover:bg-slate-50'
                            }`}
                          >
                            <td className="px-6 font-mono tabular-nums font-medium text-slate-900">
                              {formatMinutes(range.startMin)}–{formatMinutes(range.endMin)}
                            </td>
                            <td className="px-4 text-right font-mono tabular-nums text-slate-600">
                              {formatDurationUk(range.endMin - range.startMin)}
                            </td>
                            <td className="px-6 text-right text-xs">
                              {isCurrentlyActive ? (
                                <span className="font-semibold text-emerald-700">Зараз триває</span>
                              ) : (
                                <span className="text-slate-500">Заплановано</span>
                              )}
                            </td>
                          </tr>
                        );
                      })}
                    </tbody>
                  </table>
                </div>
              )}

              {!includePossible && activeDay.possibleOnlyExtensions.length > 0 && (
                <div className="px-6 py-3 border-t border-slate-100 bg-amber-50/50 text-xs text-amber-900">
                  Додаткові вікна з можливим відключенням:{' '}
                  <span className="font-mono tabular-nums font-medium">
                    {activeDay.possibleOnlyExtensions
                      .map((r) => `${formatMinutes(r.startMin)}–${formatMinutes(r.endMin)}`)
                      .join(', ')}
                  </span>
                </div>
              )}
            </section>

            {/* Per-Address Breakdown */}
            <section
              id="addresses"
              className="lg:col-span-7 bg-white border border-slate-200 rounded-xl overflow-hidden"
            >
              <div className="px-6 py-4 border-b border-slate-200">
                <h2 className="text-base font-semibold text-slate-900">Деталізація по адресах</h2>
                <p className="text-xs text-slate-500 mt-0.5">
                  Окремі періоди відключень та поточний стан кожної точки.
                </p>
              </div>

              <div className="divide-y divide-slate-100">
                {activeDay.people.map((item) => {
                  const nowState = todayStatus?.perPersonNow.find((p) => p.id === item.person.id);

                  return (
                    <div key={item.person.id} className="px-6 py-4 space-y-2">
                      <div className="flex flex-wrap items-baseline justify-between gap-2">
                        <div className="flex flex-wrap items-baseline gap-2">
                          <span className="text-sm font-semibold text-slate-900">
                            {item.person.name}
                          </span>
                          <span className="text-xs text-slate-500">
                            {item.person.regionLabel} · Група {item.person.group}
                          </span>
                        </div>

                        <div className="text-xs font-mono tabular-nums text-slate-600">
                          {item.status === 'ScheduleApplies'
                            ? `Зі світлом: ${formatDurationUk(item.totalOnMinutes)}`
                            : item.status === 'EmergencyShutdowns'
                              ? 'Екстрені відключення'
                              : 'Графік очікується'}
                        </div>
                      </div>

                      <div className="flex flex-wrap items-center justify-between gap-2 text-xs">
                        <div className="text-slate-600">
                          <span className="text-slate-500">Відключення: </span>
                          {item.status === 'WaitingForSchedule' || item.status === 'Missing' ? (
                            <span>дані ще не опубліковані</span>
                          ) : item.offRanges.length === 0 ? (
                            <span className="text-emerald-700 font-medium">
                              планових відключень немає
                            </span>
                          ) : (
                            <span className="font-mono tabular-nums text-slate-900">
                              {item.offRanges
                                .map((r) => `${formatMinutes(r.startMin)}–${formatMinutes(r.endMin)}`)
                                .join(', ')}
                            </span>
                          )}
                          {item.possibleRanges.length > 0 && (
                            <span className="text-amber-700 ml-2 font-mono tabular-nums">
                              (можл.:{' '}
                              {item.possibleRanges
                                .map((r) => `${formatMinutes(r.startMin)}–${formatMinutes(r.endMin)}`)
                                .join(', ')}
                              )
                            </span>
                          )}
                        </div>

                        {selectedDay === 'today' && nowState && (
                          <div className="text-slate-700 font-medium">
                            Зараз:{' '}
                            <span
                              className={
                                nowState.state === 'on'
                                  ? 'text-emerald-700'
                                  : nowState.state === 'possible'
                                    ? 'text-amber-700'
                                    : nowState.state === 'off'
                                      ? 'text-rose-700'
                                      : 'text-slate-500'
                              }
                            >
                              {stateLabelUk(nowState.state)}
                            </span>
                          </div>
                        )}
                      </div>
                    </div>
                  );
                })}
              </div>
            </section>
          </div>
        )}

        {/* Telegram Bot Panel */}
        <TelegramBotPanel botStatus={botStatus} onRefreshStatus={fetchBotStatus} />
      </main>

      <footer className="border-t border-slate-200 bg-white mt-8">
        <div className="max-w-[1200px] mx-auto px-6 py-4 flex flex-wrap items-center justify-between gap-4 text-xs text-slate-500">
          <span>SvitloSync · Часовий пояс Europe/Kyiv</span>
          <span>Джерела: Yasno Київ (26.1, 60.1) · Полтаваобленерго (3.1) · Вінницяобленерго (4.1)</span>
        </div>
      </footer>
    </div>
  );
}
