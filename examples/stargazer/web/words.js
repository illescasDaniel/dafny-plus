// Directions and days in words.
const winds = ["north", "northeast", "east", "southeast", "south", "southwest", "west", "northwest"];
export const direction = ({ azimuth, altitude }) =>
  altitude > 80 ? "overhead" : `${winds[Math.round(azimuth / 45) % 8]}, ${altitude}\u00b0 up`;
export const day = time => new Date(time).toLocaleDateString("en", { day: "numeric", month: "long", year: "numeric" });
