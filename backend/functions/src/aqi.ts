//aqi breakpoint calculator 

export type AqiCategory =
  | "Good"
  | "Moderate"
  | "Unhealthy for Sensitive"
  | "Unhealthy"
  | "Very Unhealthy"
  | "Hazardous";

export interface AqiResult {
  aqi: number;
  aqiCategory: AqiCategory;
  dominantPollutant: "pm25" | "pm10";
}

interface Breakpoint {
  cLow: number;
  cHigh: number;
  iLow: number;
  iHigh: number;
}

// US EPA 2024 PM2.5 (ug/m3) breakpoints
const PM25_BREAKPOINTS: Breakpoint[] = [
  { cLow: 0.0, cHigh: 9.0, iLow: 0, iHigh: 50 },
  { cLow: 9.1, cHigh: 35.4, iLow: 51, iHigh: 100 },
  { cLow: 35.5, cHigh: 55.4, iLow: 101, iHigh: 150 },
  { cLow: 55.5, cHigh: 125.4, iLow: 151, iHigh: 200 },
  { cLow: 125.5, cHigh: 225.4, iLow: 201, iHigh: 300 },
  { cLow: 225.5, cHigh: 325.4, iLow: 301, iHigh: 400 },
  { cLow: 325.5, cHigh: 500.4, iLow: 401, iHigh: 500 },
];

// US EPA PM10 (ug/m3) breakpoints
const PM10_BREAKPOINTS: Breakpoint[] = [
  { cLow: 0, cHigh: 54, iLow: 0, iHigh: 50 },
  { cLow: 55, cHigh: 154, iLow: 51, iHigh: 100 },
  { cLow: 155, cHigh: 254, iLow: 101, iHigh: 150 },
  { cLow: 255, cHigh: 354, iLow: 151, iHigh: 200 },
  { cLow: 355, cHigh: 424, iLow: 201, iHigh: 300 },
  { cLow: 425, cHigh: 504, iLow: 301, iHigh: 400 },
  { cLow: 505, cHigh: 604, iLow: 401, iHigh: 500 },
];

function computeSubIndex(conc: number, bps: Breakpoint[]): number {
  if (conc <= 0) return 0;
  for (const bp of bps) {
    if (conc >= bp.cLow && conc <= bp.cHigh) {
      return Math.round(
        ((bp.iHigh - bp.iLow) / (bp.cHigh - bp.cLow)) * (conc - bp.cLow) +
          bp.iLow
      );
    }
  }
  return 500; // Above highest breakpoint caps at 500
}

export function getAqiCategory(aqi: number): AqiCategory {
  if (aqi <= 50) return "Good";
  if (aqi <= 100) return "Moderate";
  if (aqi <= 150) return "Unhealthy for Sensitive";
  if (aqi <= 200) return "Unhealthy";
  if (aqi <= 300) return "Very Unhealthy";
  return "Hazardous";
}

export function calculateAqi(pm25: number, pm10: number): AqiResult {
  const pm25Truncated = Math.floor(pm25 * 10) / 10;
  const pm10Truncated = Math.floor(pm10);

  const subPm25 = computeSubIndex(pm25Truncated, PM25_BREAKPOINTS);
  const subPm10 = computeSubIndex(pm10Truncated, PM10_BREAKPOINTS);

  const aqi = Math.max(subPm25, subPm10);
  const dominantPollutant = subPm25 >= subPm10 ? "pm25" : "pm10";

  return {
    aqi,
    aqiCategory: getAqiCategory(aqi),
    dominantPollutant,
  };
}