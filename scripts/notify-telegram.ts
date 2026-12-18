import crypto from 'crypto';
import fs from 'fs';
import path from 'path';
import { formatTelegramPhotoCaption, getKyivDateParts } from '../src/shared/schedule.ts';
import type { DayComparison } from '../src/shared/schedule.ts';
import { getSchedules } from '../server/scheduleService.ts';
import { renderSchedulePng } from '../server/chartRenderer.ts';

interface StoredScheduleState {
  todayDate: string;
  todaySignature: string;
  scope?: string;
  updatedAt: string;
}

function getKyivUtcOffsetHours(date: Date = new Date()): number {
  const parts = new Intl.DateTimeFormat('en-US', {
    timeZone: 'Europe/Kyiv',
    timeZoneName: 'shortOffset',
  }).formatToParts(date);
  const tz = parts.find((p) => p.type === 'timeZoneName')?.value ?? 'GMT+2';
  const match = tz.match(/GMT([+-]\d+)/);
  return match ? Number(match[1]) : 2;
}

function getUtcHourFromCron(cronExpr: string): number | null {
  const fields = cronExpr.trim().split(/\s+/);
  if (fields.length < 2) return null;
  const hourNum = Number(fields[1]);
  return Number.isInteger(hourNum) && hourNum >= 0 && hourNum <= 23 ? hourNum : null;
}

function resolveSafeStatePath(rawPath: string): string {
  const workspaceRoot = path.resolve(process.cwd());
  const resolved = path.resolve(workspaceRoot, rawPath);
  if (!resolved.startsWith(workspaceRoot + path.sep)) {
    throw new Error('Invalid STATE_FILE path: must stay inside workspace');
  }
  return resolved;
}

function computeDaySignature(day: DayComparison): string {
  const canonical = {
    dateStr: day.dateStr,
    people: day.people
      .filter((p) => p.person.source === 'yasno-kyiv')
      .map((p) => ({
        id: p.person.id,
        status: p.status,
        segments: p.segments,
      })),
  };
  return crypto.createHash('sha256').update(JSON.stringify(canonical)).digest('hex');
}

function loadPreviousState(statePath: string): StoredScheduleState | null {
  try {
    if (!fs.existsSync(statePath)) return null;
    const raw = fs.readFileSync(statePath, 'utf-8');
    const parsed = JSON.parse(raw) as Partial<StoredScheduleState>;
    if (
      typeof parsed.todayDate === 'string' &&
      typeof parsed.todaySignature === 'string'
    ) {
      return {
        todayDate: parsed.todayDate,
        todaySignature: parsed.todaySignature,
        scope: typeof parsed.scope === 'string' ? parsed.scope : undefined,
        updatedAt: typeof parsed.updatedAt === 'string' ? parsed.updatedAt : '',
      };
    }
    return null;
  } catch {
    return null;
  }
}

function saveState(statePath: string, state: StoredScheduleState): void {
  const dir = path.dirname(statePath);
  if (!fs.existsSync(dir)) {
    fs.mkdirSync(dir, { recursive: true });
  }
  fs.writeFileSync(statePath, JSON.stringify(state, null, 2), 'utf-8');
}

function removeState(statePath: string): void {
  try {
    if (fs.existsSync(statePath)) {
      fs.unlinkSync(statePath);
    }
  } catch {
    // ignore cleanup errors
  }
}

function writeGitHubOutput(key: string, value: string): void {
  const outputPath = process.env.GITHUB_OUTPUT?.trim();
  if (!outputPath) return;
  fs.appendFileSync(outputPath, `${key}=${value}\n`, 'utf-8');
}

async function sendTelegramPhoto(
  token: string,
  chatId: string,
  pngBuffer: Buffer,
  caption: string,
): Promise<void> {
  const url = `https://api.telegram.org/bot${encodeURIComponent(token)}/sendPhoto`;
  const form = new FormData();
  form.append('chat_id', chatId);
  form.append('caption', caption);
  form.append('parse_mode', 'HTML');
  form.append('photo', new Blob([new Uint8Array(pngBuffer)], { type: 'image/png' }), 'schedule.png');

  const res = await fetch(url, {
    method: 'POST',
    body: form,
  });

  if (!res.ok) {
    const body = await res.text().catch(() => '');
    throw new Error(`Telegram sendPhoto error ${res.status} for chat ${chatId}: ${body}`);
  }
}

async function main(): Promise<void> {
  const token = process.env.TELEGRAM_BOT_TOKEN?.trim();
  const chatIdsRaw = process.env.TELEGRAM_CHAT_ID?.trim();
  const targetHourRaw = (process.env.TARGET_KYIV_HOUR ?? process.env.ONLY_AT_KYIV_HOUR)?.trim();
  const triggerCron = process.env.TRIGGER_CRON?.trim();
  const forceSend = process.env.FORCE_SEND === 'true';
  const checkChangesOnly = process.env.CHECK_CHANGES_ONLY === 'true';
  const deleteStateAfterCheck = process.env.DELETE_STATE_AFTER_CHECK === 'true';
  const stateFileRaw = process.env.STATE_FILE?.trim() || '.schedule-cache/last-state.json';

  if (!token) {
    throw new Error('Missing TELEGRAM_BOT_TOKEN environment variable.');
  }
  if (!chatIdsRaw) {
    throw new Error('Missing TELEGRAM_CHAT_ID environment variable.');
  }

  if (!forceSend && targetHourRaw) {
    const targetHour = Number(targetHourRaw);
    if (Number.isFinite(targetHour)) {
      const now = new Date();
      const cronUtcHour = triggerCron ? getUtcHourFromCron(triggerCron) : null;

      if (cronUtcHour !== null) {
        const offset = getKyivUtcOffsetHours(now);
        const scheduledKyivHour = (cronUtcHour + offset) % 24;
        if (scheduledKyivHour !== targetHour) {
          console.log(
            `Skipping cron "${triggerCron}": UTC+${offset} maps to ${scheduledKyivHour}:xx Kyiv, target is ${targetHour}:xx Kyiv.`,
          );
          writeGitHubOutput('state_updated', 'false');
          return;
        }
      } else {
        const { nowMin, nowFormatted } = getKyivDateParts(now);
        const currentKyivHour = Math.floor(nowMin / 60);
        if (currentKyivHour !== targetHour) {
          console.log(
            `Skipping notification: Kyiv time is ${nowFormatted} (hour ${currentKyivHour}), target hour is ${targetHour}.`,
          );
          writeGitHubOutput('state_updated', 'false');
          return;
        }
      }
    }
  }

  const chatIds = chatIdsRaw
    .split(',')
    .map((id) => id.trim())
    .filter(Boolean);

  if (chatIds.length === 0) {
    throw new Error('TELEGRAM_CHAT_ID does not contain any valid chat IDs.');
  }

  const schedules = await getSchedules(true);
  const statePath = resolveSafeStatePath(stateFileRaw);
  const prevState = loadPreviousState(statePath);

  const todaySignature = computeDaySignature(schedules.today);
  const nextState: StoredScheduleState = {
    todayDate: schedules.today.dateStr,
    todaySignature,
    scope: 'kyiv-only',
    updatedAt: new Date().toISOString(),
  };

  if (checkChangesOnly && !forceSend) {
    if (!prevState) {
      writeGitHubOutput('state_updated', 'false');
      console.log(
        `No morning snapshot found for today (${schedules.today.dateStr}). Nothing sent.`,
      );
      return;
    }

    if (prevState.scope !== 'kyiv-only') {
      if (deleteStateAfterCheck) removeState(statePath);
      writeGitHubOutput('state_updated', 'false');
      console.log(
        `Legacy multi-city snapshot ignored after switching to Kyiv-only checks (${schedules.today.dateStr}).`,
      );
      return;
    }

    if (prevState.todayDate !== schedules.today.dateStr) {
      if (deleteStateAfterCheck) removeState(statePath);
      writeGitHubOutput('state_updated', 'false');
      console.log(
        `Saved snapshot is for ${prevState.todayDate}, not today (${schedules.today.dateStr}). Skipping check.`,
      );
      return;
    }

    if (prevState.todaySignature === todaySignature) {
      if (deleteStateAfterCheck) removeState(statePath);
      writeGitHubOutput('state_updated', 'false');
      console.log(`No Kyiv schedule changes detected for today (${schedules.today.dateStr}).`);
      return;
    }

    const caption = `🔄 <b>Оновлено графік на сьогодні!</b>\n\n${formatTelegramPhotoCaption(schedules.today, 'full')}`;
    const pngBuffer = renderSchedulePng(schedules.today, 'full');
    for (const chatId of chatIds) {
      await sendTelegramPhoto(token, chatId, pngBuffer, caption);
      console.log(`Sent updated today schedule PNG to chat ${chatId} (${schedules.today.dateStr}).`);
    }

    if (deleteStateAfterCheck) {
      removeState(statePath);
    } else {
      saveState(statePath, nextState);
    }
    writeGitHubOutput('state_updated', deleteStateAfterCheck ? 'false' : 'true');
    return;
  }

  // Standard daily send (Action #1 or force_send)
  const caption = formatTelegramPhotoCaption(schedules.today, 'full');
  const pngBuffer = renderSchedulePng(schedules.today, 'full');

  for (const chatId of chatIds) {
    await sendTelegramPhoto(token, chatId, pngBuffer, caption);
    console.log(`Sent visual schedule PNG to chat ${chatId} (${schedules.today.dateStr}).`);
  }

  if (checkChangesOnly && deleteStateAfterCheck) {
    removeState(statePath);
    writeGitHubOutput('state_updated', 'false');
  } else {
    saveState(statePath, nextState);
    writeGitHubOutput('state_updated', 'true');
  }
}

main().catch((err) => {
  const message = err instanceof Error ? err.message : String(err);
  console.error(message);
  process.exit(1);
});
