// shortcut: counts live in memory, so they reset on restart and aren't shared across instances; move to Postgres/Redis before running more than one server.
const counts = new Map<string, { day: string; used: number }>();

export const today = () => new Date().toISOString().slice(0, 10);

export const usedToday = (key: string, day = today()): number => {
  const entry = counts.get(key);
  return entry && entry.day === day ? entry.used : 0;
};

export const recordUse = (key: string, day = today()): number => {
  const used = usedToday(key, day) + 1;
  counts.set(key, { day, used });
  return used;
};
