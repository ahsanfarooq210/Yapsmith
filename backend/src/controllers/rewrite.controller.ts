import { Request, Response, NextFunction } from 'express';
import { recordUse, usedToday } from '../models/usage';

const LIMIT = Number(process.env.FREE_DAILY_LIMIT) || 100;
const MAX_CHARS = 4000;
const DEVICE_ID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
// OpenRouter tries these in order. Not openrouter/free: it can route to a content-safety classifier
// that replies "User Safety: safe" instead of rewriting.
const MODELS = (
  process.env.OPENROUTER_MODELS ||
  'google/gemma-4-31b-it:free,google/gemma-4-26b-a4b-it:free,minimax/minimax-m3.1-flash:free'
).split(',');

const deviceOf = (req: Request) => {
  const id = req.header('x-device-id') ?? '';
  return DEVICE_ID.test(id) ? id : null;
};

const fail = (res: Response, code: number, message: string, remaining?: number) =>
  res.status(code).json({ status: 'error', message, remaining });

export const getUsage = (req: Request, res: Response) => {
  const device = deviceOf(req);
  if (!device) return fail(res, 400, 'Missing device id');
  return res.json({ status: 'success', limit: LIMIT, remaining: LIMIT - usedToday(device) });
};

export const rewrite = async (req: Request, res: Response, next: NextFunction) => {
  const device = deviceOf(req);
  if (!device) return fail(res, 400, 'Missing device id');

  const { system, text } = req.body ?? {};
  if (typeof system !== 'string' || typeof text !== 'string' || !text.trim()) {
    return fail(res, 400, 'Send the text to rewrite');
  }
  if (system.length > MAX_CHARS || text.length > MAX_CHARS) {
    return fail(res, 413, `Text is too long. Keep it under ${MAX_CHARS} characters.`);
  }

  const apiKey = process.env.OPENROUTER_API_KEY;
  if (!apiKey) return fail(res, 503, 'Free mode is not set up on the server yet.');

  // Per-IP cap stops one machine from minting endless device ids.
  const ip = `ip:${req.ip}`;
  if (usedToday(device) >= LIMIT || usedToday(ip) >= LIMIT * 3) {
    return fail(res, 429, `You've used all ${LIMIT} free rewrites today. Add your own key in Settings or try again tomorrow.`, 0);
  }

  try {
    const ask = async (models: string[]) => {
      const response = await fetch('https://openrouter.ai/api/v1/chat/completions', {
        method: 'POST',
        headers: { Authorization: `Bearer ${apiKey}`, 'Content-Type': 'application/json', 'X-Title': 'Reword' },
        body: JSON.stringify({
          models,
          messages: [
            { role: 'system', content: system },
            { role: 'user', content: text },
          ],
          max_tokens: 1500,
        }),
        signal: AbortSignal.timeout(45_000),
      });
      const data: any = await response.json().catch(() => null);
      return { response, data, output: data?.choices?.[0]?.message?.content };
    };

    let { response, data, output } = await ask(MODELS);
    // OpenRouter only falls back on errors; an empty reply (Gemma does this for Urdu script) needs the next model.
    if (response.ok && (typeof output !== 'string' || !output.trim()) && MODELS.length > 1) {
      ({ response, data, output } = await ask(MODELS.slice(1)));
    }
    if (response.status === 429) {
      // The whole OpenRouter account is out of free requests, not just this user.
      return fail(res, 503, "Reword's free AI is out of requests for today. Add your own key in Settings or try again tomorrow.");
    }
    if (!response.ok || typeof output !== 'string' || !output.trim()) {
      return fail(res, 502, data?.error?.message || 'The AI model sent back nothing. Try again.');
    }

    // Count only successful rewrites, so provider errors don't eat the user's quota.
    recordUse(ip);
    const used = recordUse(device);
    return res.json({ status: 'success', output, remaining: LIMIT - used });
  } catch (err) {
    // Network failures and timeouts reaching OpenRouter get a readable message instead of "fetch failed".
    if (err instanceof Error && (err.name === 'TimeoutError' || err.message === 'fetch failed')) {
      return fail(res, 502, "Couldn't reach the AI right now. Try again in a moment.");
    }
    return next(err);
  }
};
