interface CacheEntry {
  id: number;
  key?: string;
}

interface CacheListResponse {
  actions_caches?: CacheEntry[];
}

const CACHE_PREFIX = 'schedule-state-';

async function main(): Promise<void> {
  const token = process.env.GITHUB_TOKEN?.trim();
  const repo = process.env.GITHUB_REPOSITORY?.trim();

  if (!token || !repo) {
    console.log('Skipping GitHub cache cleanup: missing GITHUB_TOKEN or GITHUB_REPOSITORY.');
    return;
  }

  if (!/^[A-Za-z0-9_.-]+\/[A-Za-z0-9_.-]+$/.test(repo)) {
    throw new Error('Invalid GITHUB_REPOSITORY format.');
  }

  const headers: Record<string, string> = {
    Authorization: `Bearer ${token}`,
    Accept: 'application/vnd.github+json',
    'X-GitHub-Api-Version': '2022-11-28',
  };

  const listUrl = `https://api.github.com/repos/${repo}/actions/caches?key=${encodeURIComponent(CACHE_PREFIX)}&per_page=100`;
  const listRes = await fetch(listUrl, { headers });

  if (!listRes.ok) {
    console.log(`Could not list GitHub Actions caches (HTTP ${listRes.status}). Skipping cleanup.`);
    return;
  }

  const data = (await listRes.json()) as CacheListResponse;
  const targets = (data.actions_caches ?? []).filter(
    (entry) => typeof entry.id === 'number' && typeof entry.key === 'string' && entry.key.startsWith(CACHE_PREFIX),
  );

  if (targets.length === 0) {
    console.log('No schedule snapshot caches to delete.');
    return;
  }

  for (const entry of targets) {
    const deleteUrl = `https://api.github.com/repos/${repo}/actions/caches/${encodeURIComponent(String(entry.id))}`;
    const delRes = await fetch(deleteUrl, { method: 'DELETE', headers });
    if (delRes.ok) {
      console.log(`Deleted schedule snapshot cache "${entry.key}" (id: ${entry.id}).`);
    } else {
      console.log(`Failed to delete cache "${entry.key}" (HTTP ${delRes.status}).`);
    }
  }
}

main().catch((err) => {
  const message = err instanceof Error ? err.message : String(err);
  console.log(`Cache cleanup warning: ${message}`);
});
