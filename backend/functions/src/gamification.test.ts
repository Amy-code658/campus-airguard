import { calculateLevel, getPeriodKey } from "./gamification";

describe("Gamification Helpers", () => {
  test("calculateLevel scales properly with XP", () => {
    expect(calculateLevel(0)).toBe(1);
    expect(calculateLevel(99)).toBe(1);
    expect(calculateLevel(100)).toBe(2);
    expect(calculateLevel(400)).toBe(3);
  });

  test("getPeriodKey formats daily, weekly, and one_time keys", () => {
    const sample = new Date("2026-12-22T10:00:00Z");
    expect(getPeriodKey("daily", sample)).toBe("2026-12-22");
    expect(getPeriodKey("weekly", sample)).toBe("2026-W52");
    expect(getPeriodKey("one_time", sample)).toBe("once");
  });
});
