import crypto from 'crypto';
import fs from 'fs';
import path from 'path';
import { Bot, InlineKeyboard, InputFile } from 'grammy';
import type { Context } from 'grammy';
import {
  formatTelegramDayMessage,
  formatTelegramPhotoCaption,
} from '../src/shared/schedule.ts';
import type { SchedulesPayload } from '../src/shared/schedule.ts';
import { getSchedules } from './scheduleService.ts';
import { renderSchedulePng } from './chartRenderer.ts';

interface SubscriberRecord {
  chatId: number;
  label: string;
  subscribedAt: string;
}

export interface BotStatusInfo {
  configured: boolean;
  running: boolean;
  username: string | null;
  firstName: string | null;
  subscriberCount: number;
  lastCheckAt: string | null;
  lastError: string | null;
}

const DATA_DIR = path.resolve(process.cwd(), 'data');
const SUBSCRIBERS_FILE = path.resolve(DATA_DIR, 'subscribers.json');

let botInstance: Bot | null = null;
let botRunning = false;
let botUsername: string | null = null;
let botFirstName: string | null = null;
let lastError: string | null = null;
let lastCheckAt: string | null = null;
let lastKnownSignature: string | null = null;
let monitorInterval: ReturnType<typeof setInterval> | null = null;

function ensureSafeSubscribersPath(): string {
  if (!SUBSCRIBERS_FILE.startsWith(DATA_DIR + path.sep)) {
    throw new Error('Invalid subscribers storage path');
  }
  if (!fs.existsSync(DATA_DIR)) {
    fs.mkdirSync(DATA_DIR, { recursive: true });
  }
  return SUBSCRIBERS_FILE;
}

function loadSubscribers(): SubscriberRecord[] {
  try {
    const filePath = ensureSafeSubscribersPath();
    if (!fs.existsSync(filePath)) return [];
    const raw = fs.readFileSync(filePath, 'utf-8');
    const parsed = JSON.parse(raw);
    if (!Array.isArray(parsed)) return [];
    return parsed.filter(
      (item): item is SubscriberRecord =>
        typeof item === 'object' &&
        item !== null &&
        typeof item.chatId === 'number' &&
        Number.isFinite(item.chatId),
    );
  } catch {
    return [];
  }
}

function saveSubscribers(list: SubscriberRecord[]): void {
  const filePath = ensureSafeSubscribersPath();
  fs.writeFileSync(filePath, JSON.stringify(list, null, 2), 'utf-8');
}

function isSubscribed(chatId: number): boolean {
  return loadSubscribers().some((s) => s.chatId === chatId);
}

function addSubscriber(chatId: number, label: string): boolean {
  const list = loadSubscribers();
  if (list.some((s) => s.chatId === chatId)) return false;
  list.push({
    chatId,
    label: label.slice(0, 80),
    subscribedAt: new Date().toISOString(),
  });
  saveSubscribers(list);
  return true;
}

function removeSubscriber(chatId: number): boolean {
  const list = loadSubscribers();
  const next = list.filter((s) => s.chatId !== chatId);
  if (next.length === list.length) return false;
  saveSubscribers(next);
  return true;
}

function buildMainKeyboard(chatId?: number): InlineKeyboard {
  const subscribed = typeof chatId === 'number' ? isSubscribed(chatId) : false;
  const kb = new InlineKeyboard()
    .text('⚡ Зараз', 'cmd:now')
    .text('📅 Сьогодні', 'cmd:today')
    .text('📆 Завтра', 'cmd:tomorrow')
    .row();
  if (subscribed) {
    kb.text('🔕 Вимкнути сповіщення', 'cmd:unsubscribe');
  } else {
    kb.text('🔔 Сповіщати про зміни', 'cmd:subscribe');
  }
  return kb;
}

function computeScheduleSignature(payload: SchedulesPayload): string {
  const relevant = {
    todayDate: payload.today.dateStr,
    todayRanges: payload.today.guaranteedOn,
    todayWaiting: payload.today.waitingNames,
    tomorrowDate: payload.tomorrow.dateStr,
    tomorrowRanges: payload.tomorrow.guaranteedOn,
    tomorrowWaiting: payload.tomorrow.waitingNames,
  };
  return crypto.createHash('sha256').update(JSON.stringify(relevant)).digest('hex');
}

function getChatLabel(ctx: Context): string {
  const chat = ctx.chat;
  if (!chat) return 'Unknown chat';
  if ('title' in chat && chat.title) return chat.title;
  if ('username' in chat && chat.username) return `@${chat.username}`;
  if ('first_name' in chat && chat.first_name) return chat.first_name;
  return `Chat ${chat.id}`;
}

async function sendNowResponse(ctx: Context, isCallback = false): Promise<void> {
  const payload = await getSchedules(true);
  const caption = formatTelegramPhotoCaption(payload.today, 'now');
  const pngBuffer = renderSchedulePng(payload.today, 'now');
  const kb = buildMainKeyboard(ctx.chat?.id);
  if (isCallback) {
    await ctx.answerCallbackQuery().catch(() => {});
  }
  await ctx.replyWithPhoto(new InputFile(pngBuffer, 'schedule-now.png'), {
    caption,
    parse_mode: 'HTML',
    reply_markup: kb,
  });
}

async function sendDayResponse(
  ctx: Context,
  dayKey: 'today' | 'tomorrow',
  isCallback = false,
): Promise<void> {
  const payload = await getSchedules(true);
  const day = dayKey === 'today' ? payload.today : payload.tomorrow;
  const caption = formatTelegramPhotoCaption(day, 'full');
  const pngBuffer = renderSchedulePng(day, 'full');
  const kb = buildMainKeyboard(ctx.chat?.id);
  if (isCallback) {
    await ctx.answerCallbackQuery().catch(() => {});
  }
  await ctx.replyWithPhoto(new InputFile(pngBuffer, `schedule-${dayKey}.png`), {
    caption,
    parse_mode: 'HTML',
    reply_markup: kb,
  });
}

export async function startTelegramBot(): Promise<void> {
  const token = process.env.TELEGRAM_BOT_TOKEN?.trim();
  if (!token) {
    botRunning = false;
    lastError = null;
    return;
  }

  try {
    const bot = new Bot(token);
    botInstance = bot;

    bot.catch((err) => {
      lastError = err.error instanceof Error ? err.error.message : String(err.error);
      console.error('[TelegramBot] Handler error:', lastError);
    });

    bot.command('start', async (ctx) => {
      const chatId = ctx.chat.id;
      const intro = [
        '⚡ <b>SvitloSync — моніторинг спільного світла</b>',
        '',
        'Порівнюю графіки відключень для чотирьох адрес:',
        '• <b>Практична, 1</b> (Київ Yasno, 26.1)',
        '• <b>Речинського, 25</b> (Київ Yasno, 60.1)',
        '• <b>Полтава</b> (Полтаваобленерго, 3.1)',
        '• <b>Жмеринка</b> (Вінницяобленерго, 4.1)',
        '',
        'Оберіть команду нижче або скористайтесь меню:',
        '/now — стан зараз і наступне спільне вікно',
        '/today — спільні періоди на сьогодні',
        '/tomorrow — спільні періоди на завтра',
        '/subscribe — автосповіщення при зміні графіків',
      ].join('\n');

      await ctx.reply(intro, {
        parse_mode: 'HTML',
        reply_markup: buildMainKeyboard(chatId),
      });
    });

    bot.command('help', async (ctx) => {
      const helpText = [
        '📘 <b>Доступні команди:</b>',
        '/now — чи є світло зараз у всіх чотирьох',
        '/today — спільне світло на сьогодні',
        '/tomorrow — спільне світло на завтра',
        '/subscribe — підписатися на оновлення графіків',
        '/unsubscribe — відписатися від оновлень',
      ].join('\n');
      await ctx.reply(helpText, {
        parse_mode: 'HTML',
        reply_markup: buildMainKeyboard(ctx.chat.id),
      });
    });

    bot.command('now', async (ctx) => {
      await sendNowResponse(ctx, false);
    });

    bot.command('today', async (ctx) => {
      await sendDayResponse(ctx, 'today', false);
    });

    bot.command('tomorrow', async (ctx) => {
      await sendDayResponse(ctx, 'tomorrow', false);
    });

    bot.command('subscribe', async (ctx) => {
      const added = addSubscriber(ctx.chat.id, getChatLabel(ctx));
      const msg = added
        ? '🔔 <b>Підписку активовано!</b>\nНадсилатиму оновлення, щойно зміняться графіки або зʼявиться розклад на завтра.'
        : '🔔 Ви вже підписані на автоматичні оновлення.';
      await ctx.reply(msg, {
        parse_mode: 'HTML',
        reply_markup: buildMainKeyboard(ctx.chat.id),
      });
    });

    bot.command('unsubscribe', async (ctx) => {
      const removed = removeSubscriber(ctx.chat.id);
      const msg = removed
        ? '🔕 <b>Підписку скасовано.</b> Автосповіщення вимкнено.'
        : 'Ви не були підписані на сповіщення.';
      await ctx.reply(msg, {
        parse_mode: 'HTML',
        reply_markup: buildMainKeyboard(ctx.chat.id),
      });
    });

    bot.callbackQuery('cmd:now', async (ctx) => {
      await sendNowResponse(ctx, true);
    });

    bot.callbackQuery('cmd:today', async (ctx) => {
      await sendDayResponse(ctx, 'today', true);
    });

    bot.callbackQuery('cmd:tomorrow', async (ctx) => {
      await sendDayResponse(ctx, 'tomorrow', true);
    });

    bot.callbackQuery('cmd:subscribe', async (ctx) => {
      const chatId = ctx.chat?.id;
      if (chatId) {
        addSubscriber(chatId, getChatLabel(ctx));
      }
      await ctx.answerCallbackQuery({ text: 'Сповіщення увімкнено' }).catch(() => {});
      await ctx.reply('🔔 <b>Підписку активовано!</b> Повідомлятиму про зміни графіків.', {
        parse_mode: 'HTML',
        reply_markup: buildMainKeyboard(chatId),
      });
    });

    bot.callbackQuery('cmd:unsubscribe', async (ctx) => {
      const chatId = ctx.chat?.id;
      if (chatId) {
        removeSubscriber(chatId);
      }
      await ctx.answerCallbackQuery({ text: 'Сповіщення вимкнено' }).catch(() => {});
      await ctx.reply('🔕 <b>Підписку скасовано.</b>', {
        parse_mode: 'HTML',
        reply_markup: buildMainKeyboard(chatId),
      });
    });

    const me = await bot.api.getMe();
    botUsername = me.username ?? null;
    botFirstName = me.first_name ?? null;

    await bot.api.setMyCommands([
      { command: 'now', description: 'Стан зараз і наступне спільне світло' },
      { command: 'today', description: 'Коли світло є у всіх сьогодні' },
      { command: 'tomorrow', description: 'Коли світло є у всіх завтра' },
      { command: 'subscribe', description: 'Сповіщати про зміни графіків' },
      { command: 'unsubscribe', description: 'Вимкнути сповіщення' },
      { command: 'help', description: 'Довідка по командах' },
    ]);

    // Initialize signature before starting background monitor
    try {
      const initial = await getSchedules(false);
      lastKnownSignature = computeScheduleSignature(initial);
      lastCheckAt = new Date().toISOString();
    } catch {
      // Non-fatal on startup
    }

    bot.start({
      onStart: () => {
        botRunning = true;
        lastError = null;
        console.log(`[TelegramBot] Started polling as @${botUsername ?? 'bot'}`);
      },
    });

    if (monitorInterval) clearInterval(monitorInterval);
    monitorInterval = setInterval(() => {
      void checkAndBroadcastScheduleChanges();
    }, 5 * 60_000);
  } catch (err) {
    botRunning = false;
    lastError = err instanceof Error ? err.message : 'Failed to initialize Telegram bot';
    console.error('[TelegramBot] Startup failed:', lastError);
  }
}

async function checkAndBroadcastScheduleChanges(): Promise<void> {
  if (!botInstance || !botRunning) return;
  const subscribers = loadSubscribers();
  if (subscribers.length === 0) return;

  try {
    const payload = await getSchedules(true);
    lastCheckAt = new Date().toISOString();
    const signature = computeScheduleSignature(payload);

    if (lastKnownSignature && signature !== lastKnownSignature) {
      const pngBuffer = renderSchedulePng(payload.today, 'full');
      const caption = [
        '🔄 <b>Оновлено графік спільного світла!</b>',
        '',
        formatTelegramDayMessage(payload.today, { includeAddresses: false, mode: 'full' }),
        payload.tomorrow.hasAllSchedules
          ? '\n' + formatTelegramDayMessage(payload.tomorrow, { includeAddresses: false, mode: 'full' })
          : '',
      ]
        .filter(Boolean)
        .join('\n')
        .slice(0, 1000);

      for (const sub of subscribers) {
        try {
          await botInstance.api.sendPhoto(
            sub.chatId,
            new InputFile(pngBuffer, 'schedule-update.png'),
            {
              caption,
              parse_mode: 'HTML',
              reply_markup: buildMainKeyboard(sub.chatId),
            },
          );
        } catch (sendErr) {
          console.error(`[TelegramBot] Failed notify chat ${sub.chatId}:`, sendErr);
        }
      }
    }

    lastKnownSignature = signature;
  } catch (err) {
    lastError = err instanceof Error ? err.message : 'Schedule check failed';
  }
}

export async function broadcastTestMessage(): Promise<{ sent: number; failed: number }> {
  if (!botInstance || !botRunning) {
    throw new Error('Telegram bot is not running');
  }
  const subscribers = loadSubscribers();
  const payload = await getSchedules(true);
  const caption = formatTelegramPhotoCaption(payload.today, 'full');
  const pngBuffer = renderSchedulePng(payload.today, 'full');

  let sent = 0;
  let failed = 0;
  for (const sub of subscribers) {
    try {
      await botInstance.api.sendPhoto(
        sub.chatId,
        new InputFile(pngBuffer, 'schedule-today.png'),
        {
          caption,
          parse_mode: 'HTML',
          reply_markup: buildMainKeyboard(sub.chatId),
        },
      );
      sent += 1;
    } catch {
      failed += 1;
    }
  }
  return { sent, failed };
}

export function getBotStatus(): BotStatusInfo {
  const token = process.env.TELEGRAM_BOT_TOKEN?.trim();
  return {
    configured: Boolean(token),
    running: botRunning,
    username: botUsername,
    firstName: botFirstName,
    subscriberCount: loadSubscribers().length,
    lastCheckAt,
    lastError,
  };
}
