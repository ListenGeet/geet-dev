import { afterEach, describe, expect, it } from 'vitest';
import { createHmac } from 'node:crypto';
import { makeUnsubscribeToken, readUnsubscribeToken } from './marketing';

const profileId = '9e8383d4-7884-4bd3-80de-f4c9a206eec0';
const originalUnsubscribeSecret = process.env.UNSUBSCRIBE_SECRET;
const originalCronSecret = process.env.CRON_SECRET;

afterEach(() => {
  if (originalUnsubscribeSecret === undefined) delete process.env.UNSUBSCRIBE_SECRET;
  else process.env.UNSUBSCRIBE_SECRET = originalUnsubscribeSecret;
  if (originalCronSecret === undefined) delete process.env.CRON_SECRET;
  else process.env.CRON_SECRET = originalCronSecret;
});

describe('unsubscribe tokens', () => {
  it('uses the dedicated secret and accepts existing cron-signed links', () => {
    process.env.UNSUBSCRIBE_SECRET = 'unsubscribe-secret-for-tests';
    process.env.CRON_SECRET = 'cron-secret-for-existing-links';

    const fresh = makeUnsubscribeToken(profileId);
    const legacySignature = createHmac('sha256', process.env.CRON_SECRET)
      .update(profileId)
      .digest('base64url');

    expect(readUnsubscribeToken(fresh)).toBe(profileId);
    expect(readUnsubscribeToken(`${profileId}.${legacySignature}`)).toBe(profileId);
    expect(readUnsubscribeToken(`${profileId}.invalid`)).toBeNull();
  });
});
