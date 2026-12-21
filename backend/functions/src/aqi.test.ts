import { calculateAqi, getAqiCategory } from "./aqi";

describe("AQI Calculator", () => {
  test("returns Good for clean air", () => {
    const res = calculateAqi(5.0, 20);
    expect(res.aqi).toBeLessThanOrEqual(50);
    expect(res.aqiCategory).toBe("Good");
    expect(res.dominantPollutant).toBe("pm25");
  });

  test("returns Moderate for moderate PM2.5", () => {
    const res = calculateAqi(28.4, 46);
    expect(res.aqi).toBeGreaterThan(50);
    expect(res.aqi).toBeLessThanOrEqual(100);
    expect(res.aqiCategory).toBe("Moderate");
  });

  test("detects PM10 as dominant pollutant when coarse dust spikes", () => {
    const res = calculateAqi(8.0, 260);
    expect(res.dominantPollutant).toBe("pm10");
    expect(res.aqi).toBeGreaterThan(150);
  });

  test("caps extreme concentrations at 500 Hazardous", () => {
    expect(getAqiCategory(500)).toBe("Hazardous");
    expect(calculateAqi(700, 800).aqi).toBe(500);
  });
});