import { useEffect, useState } from 'react';
import type { ReactNode } from 'react';
import { Bot, Check, Copy, RefreshCw, Send } from 'lucide-react';

export interface BotStatusInfo {
  configured: boolean;
  running: boolean;
  username: string | null;
  firstName: string | null;
  subscriberCount: number;
  lastCheckAt: string | null;
  lastError: string | null;
}

interface TelegramPreviewResponse {
  command: string;
  html: string;
  plainText: string;
  generatedAt: string;
}

interface TelegramBotPanelProps {
  botStatus: BotStatusInfo | null;
  onRefreshStatus: () => Promise<void>;
}

type PreviewCommand = 'now' | 'today' | 'tomorrow';

/**
 * Safely renders a Telegram HTML subset (only <b> and <code>) as React elements
 * without injecting raw HTML into the DOM.
 */
function renderSafeTelegramLines(htmlText: string): ReactNode[] {
  const lines = htmlText.split('\n');
  return lines.map((line, lineIdx) => {
    if (line.trim() === '') {
      return <div key={lineIdx} className="h-2.5" />;
    }

    const tokens: ReactNode[] = [];
    const regex = /<(b|code)>([\s\S]*?)<\/\1>/g;
    let lastIndex = 0;
    let match: RegExpExecArray | null;
    let tokenIdx = 0;

    while ((match = regex.exec(line)) !== null) {
      if (match.index > lastIndex) {
        tokens.push(line.slice(lastIndex, match.index));
      }
      const tag = match[1];
      const inner = match[2];
      if (tag === 'b') {
        tokens.push(
          <strong key={`${lineIdx}-${tokenIdx++}`} className="font-semibold text-slate-900">
            {inner}
          </strong>,
        );
      } else {
        tokens.push(
          <code
            key={`${lineIdx}-${tokenIdx++}`}
            className="font-mono tabular-nums text-[13px] bg-slate-100 text-slate-900 px-1.5 py-0.5 rounded"
          >
            {inner}
          </code>,
        );
      }
      lastIndex = regex.lastIndex;
    }
    if (lastIndex < line.length) {
      tokens.push(line.slice(lastIndex));
    }

    return (
      <div key={lineIdx} className="leading-relaxed">
        {tokens}
      </div>
    );
  });
}

export function TelegramBotPanel({ botStatus, onRefreshStatus }: TelegramBotPanelProps) {
  const [activeCmd, setActiveCmd] = useState<PreviewCommand>('today');
  const [preview, setPreview] = useState<TelegramPreviewResponse | null>(null);
  const [loadingPreview, setLoadingPreview] = useState<boolean>(false);
  const [copied, setCopied] = useState<boolean>(false);
  const [broadcastFeedback, setBroadcastFeedback] = useState<string | null>(null);
  const [broadcasting, setBroadcasting] = useState<boolean>(false);

  async function loadPreview(cmd: PreviewCommand) {
    setLoadingPreview(true);
    try {
      const res = await fetch(`/api/telegram/preview?cmd=${cmd}`);
      if (res.ok) {
        const data = (await res.json()) as TelegramPreviewResponse;
        setPreview(data);
      }
    } finally {
      setLoadingPreview(false);
    }
  }

  useEffect(() => {
    void loadPreview(activeCmd);
  }, [activeCmd]);

  async function handleCopy() {
    if (!preview?.plainText) return;
    try {
      await navigator.clipboard.writeText(preview.plainText);
      setCopied(true);
      setTimeout(() => setCopied(false), 2000);
    } catch {
      setCopied(false);
    }
  }

  async function handleBroadcast() {
    setBroadcasting(true);
    setBroadcastFeedback(null);
    try {
      const res = await fetch('/api/telegram/broadcast', { method: 'POST' });
      const data = (await res.json()) as { sent?: number; failed?: number; error?: string };
      if (!res.ok) {
        setBroadcastFeedback(data.error ?? 'Не вдалося надіслати розсилку.');
      } else {
        setBroadcastFeedback(`Надіслано підписникам: ${data.sent ?? 0}, помилок: ${data.failed ?? 0}.`);
      }
    } catch {
      setBroadcastFeedback('Помилка зʼєднання при розсилці.');
    } finally {
      setBroadcasting(false);
    }
  }

  return (
    <section
      id="telegram"
      className="grid grid-cols-1 lg:grid-cols-12 gap-6 items-start"
    >
      {/* Left column: Bot configuration & commands */}
      <div className="lg:col-span-5 bg-white border border-slate-200 rounded-xl p-6 space-y-5">
        <div className="flex items-start justify-between gap-4">
          <div className="flex items-center gap-3">
            <div className="w-10 h-10 rounded-lg bg-slate-900 text-white flex items-center justify-center shrink-0">
              <Bot className="w-5 h-5" />
            </div>
            <div>
              <h2 className="text-base font-semibold text-slate-900">Telegram-бот</h2>
              <p className="text-xs text-slate-500">
                {botStatus?.running && botStatus.username
                  ? `@${botStatus.username} · активний`
                  : botStatus?.configured
                    ? 'Токен задано · перевірка підключення'
                    : 'Очікує токен у змінній оточення TELEGRAM_BOT_TOKEN'}
              </p>
            </div>
          </div>

          <button
            type="button"
            onClick={() => void onRefreshStatus()}
            className="inline-flex items-center gap-1.5 px-3 py-1.5 text-xs font-medium text-slate-700 bg-slate-100 hover:bg-slate-200 rounded-lg transition-colors whitespace-nowrap shrink-0"
          >
            <RefreshCw className="w-3.5 h-3.5" />
            Перевірити
          </button>
        </div>

        <div className="border-t border-slate-100 pt-4 space-y-2 text-sm text-slate-600">
          <div className="flex items-center justify-between py-1">
            <span>Стан бота</span>
            <span className="font-medium text-slate-900">
              {botStatus?.running
                ? 'Працює (Long Polling)'
                : botStatus?.configured
                  ? 'Помилка запуску'
                  : 'Не налаштований'}
            </span>
          </div>
          <div className="flex items-center justify-between py-1">
            <span>Підписників автосповіщень</span>
            <span className="font-mono tabular-nums font-medium text-slate-900">
              {botStatus?.subscriberCount ?? 0}
            </span>
          </div>
          {botStatus?.lastError && (
            <div className="text-xs text-rose-700 bg-rose-50 border border-rose-200 rounded-lg p-3">
              {botStatus.lastError}
            </div>
          )}
        </div>

        <div className="border-t border-slate-100 pt-4">
          <h3 className="text-xs font-semibold text-slate-900 uppercase tracking-wider mb-3">
            Команди бота в Telegram
          </h3>
          <dl className="space-y-2 text-xs">
            <div className="flex items-baseline justify-between gap-4">
              <dt className="font-mono text-slate-900 font-medium">/now</dt>
              <dd className="text-slate-600 text-right">Чи є світло зараз у всіх 3 і наступне вікно</dd>
            </div>
            <div className="flex items-baseline justify-between gap-4">
              <dt className="font-mono text-slate-900 font-medium">/today</dt>
              <dd className="text-slate-600 text-right">Спільні періоди на сьогодні + відключення</dd>
            </div>
            <div className="flex items-baseline justify-between gap-4">
              <dt className="font-mono text-slate-900 font-medium">/tomorrow</dt>
              <dd className="text-slate-600 text-right">Спільні періоди на завтра (якщо є графік)</dd>
            </div>
            <div className="flex items-baseline justify-between gap-4">
              <dt className="font-mono text-slate-900 font-medium">/subscribe</dt>
              <dd className="text-slate-600 text-right">Автосповіщення при зміні графіків</dd>
            </div>
            <div className="flex items-baseline justify-between gap-4">
              <dt className="font-mono text-slate-900 font-medium">/unsubscribe</dt>
              <dd className="text-slate-600 text-right">Вимкнути автоматичні сповіщення</dd>
            </div>
          </dl>
        </div>

        {!botStatus?.running ? (
          <div className="border-t border-slate-100 pt-4 space-y-2">
            <h3 className="text-xs font-semibold text-slate-900">Як підключити свого Telegram-бота</h3>
            <ol className="list-decimal list-inside text-xs text-slate-600 space-y-1.5 leading-relaxed">
              <li>
                Відкрийте <span className="font-mono text-slate-900">@BotFather</span> у Telegram,
                виконайте <span className="font-mono text-slate-900">/newbot</span> та отримайте токен.
              </li>
              <li>
                Додайте секрет <span className="font-mono text-slate-900">TELEGRAM_BOT_TOKEN</span> у
                налаштуваннях Secrets вашого проєкту та перезапустіть сервер.
              </li>
              <li>
                Після запуску напишіть боту <span className="font-mono text-slate-900">/start</span>.
              </li>
            </ol>
          </div>
        ) : (
          <div className="border-t border-slate-100 pt-4 space-y-2">
            <button
              type="button"
              disabled={broadcasting || (botStatus.subscriberCount ?? 0) === 0}
              onClick={() => void handleBroadcast()}
              className="w-full inline-flex items-center justify-center gap-2 px-4 py-2 text-xs font-medium text-white bg-slate-900 hover:bg-slate-800 disabled:bg-slate-300 disabled:cursor-not-allowed rounded-lg transition-colors"
            >
              <Send className="w-3.5 h-3.5" />
              {broadcasting
                ? 'Надсилаємо...'
                : `Надіслати поточний графік підписникам (${botStatus.subscriberCount})`}
            </button>
            {broadcastFeedback && (
              <p className="text-xs text-slate-600 text-center">{broadcastFeedback}</p>
            )}
          </div>
        )}
      </div>

      {/* Right column: Interactive Bot Output Preview */}
      <div className="lg:col-span-7 bg-white border border-slate-200 rounded-xl overflow-hidden">
        <div className="px-6 py-4 border-b border-slate-200 flex flex-wrap items-center justify-between gap-3">
          <div>
            <h2 className="text-base font-semibold text-slate-900">
              Попередній перегляд відповіді бота
            </h2>
            <p className="text-xs text-slate-500 mt-0.5">
              Картка-графік і підпис, які бот надсилає в Telegram.
            </p>
          </div>

          <div className="flex items-center gap-2">
            <div className="flex items-center gap-1 p-1 bg-slate-100 rounded-lg">
              {(['now', 'today', 'tomorrow'] as PreviewCommand[]).map((cmd) => (
                <button
                  key={cmd}
                  type="button"
                  onClick={() => setActiveCmd(cmd)}
                  className={`px-3 py-1 text-xs font-mono font-medium rounded-md transition-colors whitespace-nowrap shrink-0 ${
                    activeCmd === cmd
                      ? 'bg-white text-slate-900 shadow-sm'
                      : 'text-slate-600 hover:text-slate-900'
                  }`}
                >
                  /{cmd}
                </button>
              ))}
            </div>

            <button
              type="button"
              onClick={() => void handleCopy()}
              disabled={!preview?.plainText}
              className="inline-flex items-center gap-1.5 px-3 py-1.5 text-xs font-medium text-slate-700 bg-slate-100 hover:bg-slate-200 disabled:opacity-50 rounded-lg transition-colors whitespace-nowrap shrink-0"
            >
              {copied ? <Check className="w-3.5 h-3.5 text-emerald-600" /> : <Copy className="w-3.5 h-3.5" />}
              {copied ? 'Скопійовано' : 'Копіювати'}
            </button>
          </div>
        </div>

        <div className="p-6 bg-slate-50">
          {loadingPreview && !preview ? (
            <div className="space-y-3 animate-pulse">
              <div className="aspect-[15/8] bg-slate-200 rounded-xl w-full" />
              <div className="h-4 bg-slate-200 rounded w-1/2" />
              <div className="h-4 bg-slate-200 rounded w-3/4" />
            </div>
          ) : preview ? (
            <div className="bg-white border border-slate-200 rounded-xl overflow-hidden shadow-xs">
              <div className="bg-slate-900">
                <img
                  src={`/api/telegram/chart.png?cmd=${activeCmd}&v=${encodeURIComponent(preview.generatedAt)}`}
                  alt={`Візуалізація графіка для команди /${activeCmd}`}
                  referrerPolicy="no-referrer"
                  className="w-full h-auto block"
                />
              </div>
              <div className="p-5 text-sm text-slate-800 space-y-1">
                {renderSafeTelegramLines(preview.html)}
              </div>
            </div>
          ) : (
            <div className="text-sm text-slate-500">Не вдалося згенерувати попередній перегляд.</div>
          )}
        </div>
      </div>
    </section>
  );
}
