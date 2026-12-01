import { Resvg } from '@resvg/resvg-js';
import {
  formatDurationUk,
  formatMinutes,
} from '../src/shared/schedule.ts';
import type { DayComparison, SlotState, TimeRange } from '../src/shared/schedule.ts';

function escapeXml(value: string): string {
  return value
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&apos;');
}

function getSlotFill(state: SlotState, isCombined: boolean): string {
  if (state === 'on') {
    return isCombined ? '#10B981' : '#22C55E';
  }
  if (state === 'possible') {
    return '#F59E0B';
  }
  if (state === 'off') {
    return isCombined ? '#1E293B' : '#E11D48';
  }
  return '#334155';
}

function renderTimelineBars(
  segments: TimeRange[],
  xStart: number,
  y: number,
  width: number,
  height: number,
  clipId: string,
  isCombined: boolean,
): string {
  const rects = segments
    .map((seg) => {
      const segX = xStart + (seg.startMin / 1440) * width;
      const segW = Math.max(0.5, ((seg.endMin - seg.startMin) / 1440) * width);
      const fill = getSlotFill(seg.state, isCombined);
      return `<rect x="${segX.toFixed(2)}" y="${y}" width="${segW.toFixed(2)}" height="${height}" fill="${fill}" />`;
    })
    .join('\n      ');

  // Subtle vertical separators at transitions inside the bar
  const separators = segments
    .slice(1)
    .map((seg) => {
      const sepX = xStart + (seg.startMin / 1440) * width;
      return `<line x1="${sepX.toFixed(2)}" y1="${y}" x2="${sepX.toFixed(2)}" y2="${y + height}" stroke="#0F172A" stroke-width="1" stroke-opacity="0.35" />`;
    })
    .join('\n      ');

  // Direct time labels inside wide common 'on' bars
  let labels = '';
  if (isCombined) {
    labels = segments
      .filter((seg) => seg.state === 'on')
      .map((seg) => {
        const segX = xStart + (seg.startMin / 1440) * width;
        const segW = ((seg.endMin - seg.startMin) / 1440) * width;
        if (segW < 62) return '';
        const text =
          segW >= 90
            ? `${formatMinutes(seg.startMin)}–${formatMinutes(seg.endMin)}`
            : `${Math.floor(seg.startMin / 60)}–${Math.floor(seg.endMin / 60)}`;
        const centerX = segX + segW / 2;
        const centerY = y + height / 2 + 5;
        return `<text x="${centerX.toFixed(1)}" y="${centerY.toFixed(1)}" text-anchor="middle" font-family="DejaVu Sans, Liberation Sans, Noto Sans, sans-serif" font-size="12" font-weight="700" fill="#052E16">${escapeXml(text)}</text>`;
      })
      .filter(Boolean)
      .join('\n      ');
  }

  return `
    <clipPath id="${clipId}">
      <rect x="${xStart}" y="${y}" width="${width}" height="${height}" rx="7" ry="7" />
    </clipPath>
    <g clip-path="url(#${clipId})">
      <rect x="${xStart}" y="${y}" width="${width}" height="${height}" fill="#1E293B" />
      ${rects}
      ${separators}
      ${labels}
    </g>
    <rect x="${xStart}" y="${y}" width="${width}" height="${height}" rx="7" ry="7" fill="none" stroke="${
      isCombined ? '#334155' : '#1E293B'
    }" stroke-width="1.5" />
  `;
}

export function buildScheduleSvg(day: DayComparison, mode: 'full' | 'now' = 'full'): string {
  const W = 1200;
  const H = 640;
  const font = 'DejaVu Sans, Liberation Sans, Noto Sans, sans-serif';
  const monoFont = 'DejaVu Sans Mono, JetBrains Mono, Liberation Mono, monospace';

  const trackX = 330;
  const trackW = 822;
  const dayTitle = day.dayKey === 'today' ? 'Сьогодні' : 'Завтра';

  const headerSubtitle =
    mode === 'now' && day.currentStatus
      ? `Станом на ${day.currentStatus.nowFormatted} (Київ) · Практична, 1 (26.1) · Речинського, 25 (60.1) · Полтава (3.1)`
      : `Практична, 1 (26.1) · Речинського, 25 (60.1) · Полтава (3.1)`;

  let kpiTitle = 'ГАРАНТОВАНО РАЗОМ';
  let kpiValue = day.hasAllSchedules ? formatDurationUk(day.totalGuaranteedMinutes) : 'Очікується';
  let kpiColor = day.hasAllSchedules && day.totalGuaranteedMinutes > 0 ? '#22C55E' : '#F59E0B';

  if (mode === 'now' && day.currentStatus) {
    kpiTitle = 'СТАН ЗАРАЗ';
    if (day.currentStatus.allHavePowerNow) {
      kpiValue = 'Є У ВСІХ 3';
      kpiColor = '#22C55E';
    } else if (day.currentStatus.allHavePowerOrPossibleNow) {
      kpiValue = 'МОЖЛИВЕ ВІДКЛ.';
      kpiColor = '#F59E0B';
    } else {
      kpiValue = 'НЕ У ВСІХ';
      kpiColor = '#FB7185';
    }
  }

  // Vertical hour gridlines every 2 hours
  const hourLines: string[] = [];
  for (let h = 0; h <= 24; h += 2) {
    const x = trackX + (h / 24) * trackW;
    const anchor = h === 0 ? 'start' : h === 24 ? 'end' : 'middle';
    hourLines.push(
      `<text x="${x.toFixed(1)}" y="156" text-anchor="${anchor}" font-family="${monoFont}" font-size="13" fill="#94A3B8">${String(
        h,
      ).padStart(2, '0')}</text>`,
    );
    hourLines.push(
      `<line x1="${x.toFixed(1)}" y1="164" x2="${x.toFixed(1)}" y2="452" stroke="#334155" stroke-width="1" stroke-dasharray="${
        h === 0 || h === 24 ? 'none' : '3 4'
      }" stroke-opacity="0.7" />`,
    );
  }

  // Address rows
  const rowYPositions = [172, 236, 300];
  const rowHeight = 44;

  const addressRowsSvg = day.people
    .map((item, idx) => {
      const y = rowYPositions[idx] ?? 172 + idx * 64;
      const bar = renderTimelineBars(
        item.segments,
        trackX,
        y,
        trackW,
        rowHeight,
        `clip-person-${idx}`,
        false,
      );

      const shortRegion = item.person.source === 'yasno-kyiv' ? 'Київ' : 'Полтава';
      const statusSub =
        item.status === 'ScheduleApplies'
          ? `${shortRegion} · ${item.person.group} · світло ${formatDurationUk(item.totalOnMinutes)}`
          : `${shortRegion} · ${item.person.group} · очікується`;

      return `
        <text x="48" y="${y + 18}" font-family="${font}" font-size="17" font-weight="700" fill="#F8FAFC">${escapeXml(
          item.person.name,
        )}</text>
        <text x="48" y="${y + 38}" font-family="${font}" font-size="12" fill="#94A3B8">${escapeXml(
          statusSub,
        )}</text>
        ${bar}
      `;
    })
    .join('\n');

  // Combined intersection row
  const commonY = 384;
  const commonHeight = 56;
  const commonBar = renderTimelineBars(
    day.commonTimeline,
    trackX,
    commonY,
    trackW,
    commonHeight,
    'clip-common-row',
    true,
  );

  // Current Kyiv time marker line only in /now mode
  let nowLineSvg = '';
  if (mode === 'now' && day.currentStatus) {
    const nowX = trackX + (day.currentStatus.nowMin / 1440) * trackW;
    nowLineSvg = `
      <line x1="${nowX.toFixed(1)}" y1="138" x2="${nowX.toFixed(1)}" y2="448" stroke="#38BDF8" stroke-width="2.5" />
      <rect x="${(nowX - 28).toFixed(1)}" y="116" width="56" height="22" rx="5" fill="#0284C7" />
      <text x="${nowX.toFixed(1)}" y="131" text-anchor="middle" font-family="${monoFont}" font-size="12" font-weight="700" fill="#FFFFFF">${escapeXml(
        day.currentStatus.nowFormatted,
      )}</text>
    `;
  }

  // Bottom common windows cards
  let bottomChipsSvg = '';
  if (!day.hasAllSchedules) {
    bottomChipsSvg = `
      <rect x="48" y="492" width="1104" height="58" rx="10" fill="#1E293B" stroke="#334155" stroke-width="1" />
      <text x="70" y="527" font-family="${font}" font-size="16" fill="#FBBF24">Графік ще не опубліковано для: ${escapeXml(
        day.waitingNames.join(', '),
      )}</text>
    `;
  } else if (day.guaranteedOn.length === 0) {
    bottomChipsSvg = `
      <rect x="48" y="492" width="1104" height="58" rx="10" fill="#1E293B" stroke="#334155" stroke-width="1" />
      <text x="70" y="527" font-family="${font}" font-size="16" fill="#F87171">Сьогодні немає інтервалів, коли світло є у всіх трьох одночасно.</text>
    `;
  } else {
    const maxChips = Math.min(day.guaranteedOn.length, 6);
    const gap = 12;
    const totalW = 1104;
    const chipW = Math.min(240, Math.floor((totalW - gap * (maxChips - 1)) / maxChips));

    bottomChipsSvg = day.guaranteedOn
      .slice(0, maxChips)
      .map((r, idx) => {
        const cx = 48 + idx * (chipW + gap);
        const cy = 492;
        const timeStr = `${formatMinutes(r.startMin)}–${formatMinutes(r.endMin)}`;
        const durStr = formatDurationUk(r.endMin - r.startMin);
        return `
          <rect x="${cx}" y="${cy}" width="${chipW}" height="62" rx="10" fill="#064E3B" stroke="#10B981" stroke-width="1.5" />
          <text x="${cx + 16}" y="${cy + 27}" font-family="${monoFont}" font-size="17" font-weight="700" fill="#ECFDF5">${escapeXml(
            timeStr,
          )}</text>
          <text x="${cx + 16}" y="${cy + 48}" font-family="${font}" font-size="13" fill="#6EE7B7">${escapeXml(
            durStr,
          )}</text>
        `;
      })
      .join('\n');
  }

  return `<?xml version="1.0" encoding="UTF-8"?>
<svg xmlns="http://www.w3.org/2000/svg" width="${W}" height="${H}" viewBox="0 0 ${W} ${H}">
  <rect width="${W}" height="${H}" fill="#0F172A" />

  <!-- Top header -->
  <text x="48" y="56" font-family="${font}" font-size="28" font-weight="700" fill="#F8FAFC">Спільне світло · ${escapeXml(
    dayTitle,
  )}, ${escapeXml(day.dateLabel)}</text>
  <text x="48" y="86" font-family="${font}" font-size="14" fill="#94A3B8">${escapeXml(
    headerSubtitle,
  )}</text>

  <!-- Right KPI summary -->
  <text x="1152" y="42" text-anchor="end" font-family="${font}" font-size="12" font-weight="700" fill="#94A3B8">${escapeXml(
    kpiTitle,
  )}</text>
  <text x="1152" y="80" text-anchor="end" font-family="${font}" font-size="30" font-weight="700" fill="${kpiColor}">${escapeXml(
    kpiValue,
  )}</text>

  <line x1="48" y1="108" x2="1152" y2="108" stroke="#1E293B" stroke-width="1.5" />

  <!-- Hour grid -->
  ${hourLines.join('\n  ')}

  <!-- Address rows -->
  ${addressRowsSvg}

  <!-- Divider before combined row -->
  <line x1="48" y1="362" x2="1152" y2="362" stroke="#334155" stroke-width="1" />

  <!-- Combined row -->
  <text x="48" y="${commonY + 23}" font-family="${font}" font-size="17" font-weight="700" fill="#34D399">СПІЛЬНЕ СВІТЛО</text>
  <text x="48" y="${commonY + 43}" font-family="${font}" font-size="12" fill="#94A3B8">Є у всіх 3 одночасно</text>
  ${commonBar}

  ${nowLineSvg}

  <!-- Bottom section header -->
  <text x="48" y="478" font-family="${font}" font-size="13" font-weight="700" fill="#94A3B8">ПЕРІОДИ, КОЛИ СВІТЛО Є У ВСІХ ТРЬОХ:</text>

  <!-- Bottom window cards -->
  ${bottomChipsSvg}

  <!-- Legend footer -->
  <rect x="48" y="588" width="14" height="14" rx="3" fill="#22C55E" />
  <text x="70" y="600" font-family="${font}" font-size="13" fill="#CBD5E1">Світло є</text>

  <rect x="175" y="588" width="14" height="14" rx="3" fill="#F59E0B" />
  <text x="197" y="600" font-family="${font}" font-size="13" fill="#CBD5E1">Можливе відключення</text>

  <rect x="385" y="588" width="14" height="14" rx="3" fill="#E11D48" />
  <text x="407" y="600" font-family="${font}" font-size="13" fill="#CBD5E1">Відключення</text>

  <rect x="530" y="588" width="14" height="14" rx="3" fill="#1E293B" stroke="#475569" stroke-width="1" />
  <text x="552" y="600" font-family="${font}" font-size="13" fill="#CBD5E1">Немає спільного світла</text>

  <text x="1152" y="600" text-anchor="end" font-family="${font}" font-size="13" fill="#64748B">SvitloSync · Europe/Kyiv</text>
</svg>`;
}

export function renderSchedulePng(day: DayComparison, mode: 'full' | 'now' = 'full'): Buffer {
  const svg = buildScheduleSvg(day, mode);
  const resvg = new Resvg(svg, {
    fitTo: { mode: 'width', value: 1200 },
    font: {
      loadSystemFonts: true,
      defaultFontFamily: 'DejaVu Sans',
    },
  });
  const pngData = resvg.render();
  return pngData.asPng();
}
