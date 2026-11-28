.pragma library

// The clock's world: time zones placed on the map, the sun over it, and how
// far another place's clock is from this one. Pure, so tests can run it.

const degree = Math.PI / 180;

// ±DDMM±DDDMM or ±DDMMSS±DDDMMSS, as zone1970.tab writes a city's place.
function coords(text) {
    const match = /^([+-])(\d{2})(\d{2})(\d{2})?([+-])(\d{3})(\d{2})(\d{2})?$/.exec(text);
    if (!match)
        return null;
    const part = (sign, d, m, s) => (sign === "-" ? -1 : 1) * (Number(d) + Number(m) / 60 + Number(s ?? 0) / 3600);
    return { lat: part(match[1], match[2], match[3], match[4]), lon: part(match[5], match[6], match[7], match[8]) };
}

// "+0530" as minutes east of UTC.
function offset(text) {
    const match = /^([+-])(\d{2})(\d{2})$/.exec(text);
    return match ? (match[1] === "-" ? -1 : 1) * (Number(match[2]) * 60 + Number(match[3])) : null;
}

// The zone's own city: "America/Argentina/Buenos_Aires" is Buenos Aires.
function city(zone) {
    return zone.slice(zone.lastIndexOf("/") + 1).replace(/_/g, " ");
}

// scripts/zones.sh's output: the local zone, whether the clock is synced, and
// every zone with its place and offset.
function parse(text) {
    const out = { local: "", synced: null, zones: [] };
    for (const line of text.split("\n")) {
        const words = line.trim().split(/\s+/);
        if (words[0] === "local")
            out.local = words[1] ?? "";
        else if (words[0] === "synced")
            out.synced = words[1] === "yes" ? true : words[1] === "no" ? false : null;
        else if (words.length === 3) {
            const place = coords(words[0]);
            const minutes = offset(words[2]);
            if (place && minutes !== null)
                out.zones.push({ zone: words[1], city: city(words[1]), lat: place.lat, lon: place.lon, offset: minutes });
        }
    }
    return out;
}

// The angle between two places, in degrees.
function distance(a, b) {
    const cos = Math.sin(a.lat * degree) * Math.sin(b.lat * degree)
        + Math.cos(a.lat * degree) * Math.cos(b.lat * degree) * Math.cos((a.lon - b.lon) * degree);
    return Math.acos(Math.max(-1, Math.min(1, cos))) / degree;
}

// The zone whose city is nearest, within `reach` degrees; null past that.
function nearest(zones, place, reach) {
    let best = null;
    let bestDistance = reach;
    for (const zone of zones) {
        const d = distance(zone, place);
        if (d < bestDistance) {
            best = zone;
            bestDistance = d;
        }
    }
    return best;
}

// Where the sun is overhead at `ms`, in degrees (the NOAA low-precision
// formulae, good to a fraction of a degree).
function sun(ms) {
    const days = ms / 86400000 - 10957.5;
    const anomaly = (357.529 + 0.98560028 * days) * degree;
    const mean = 280.459 + 0.98564736 * days;
    const ecliptic = (mean + 1.915 * Math.sin(anomaly) + 0.020 * Math.sin(2 * anomaly)) * degree;
    const tilt = (23.439 - 0.00000036 * days) * degree;
    const ascension = Math.atan2(Math.cos(tilt) * Math.sin(ecliptic), Math.cos(ecliptic)) / degree;
    // The equation of time, as the angle the true sun runs ahead of the mean one.
    const ahead = ((mean - ascension) % 360 + 540) % 360 - 180;
    const hours = (ms % 86400000 + 86400000) % 86400000 / 3600000;
    const lon = ((15 * (12 - hours) - ahead) % 360 + 540) % 360 - 180;
    return { lat: Math.asin(Math.sin(tilt) * Math.sin(ecliptic)) / degree, lon };
}

// Whether the sun is up at `place` (above the horizon's refraction).
function daylight(place, ms) {
    const s = sun(ms);
    const height = Math.sin(place.lat * degree) * Math.sin(s.lat * degree)
        + Math.cos(place.lat * degree) * Math.cos(s.lat * degree) * Math.cos((place.lon - s.lon) * degree);
    return height > -0.0145;
}

// The moment as another zone's clock reads it, to format with local names:
// `ms` moved by the difference between that zone's offset and this one's.
function wall(ms, minutes) {
    const local = -new Date(ms).getTimezoneOffset();
    return new Date(ms + (minutes - local) * 60000);
}

// How far a zone's clock is from this one: "+7h", "−2h", "+5h30", or "" when
// it is the same.
function gap(minutes, localMinutes) {
    const diff = minutes - localMinutes;
    if (diff === 0)
        return "";
    const size = Math.abs(diff);
    const rest = size % 60;
    return (diff > 0 ? "+" : "−") + Math.floor(size / 60) + "h" + (rest ? String(rest).padStart(2, "0") : "");
}

// "Tomorrow" or "Yesterday" when the zone's date is not this one's.
function dayWord(ms, minutes) {
    const there = wall(ms, minutes);
    const here = new Date(ms);
    const days = Math.round((new Date(there.getFullYear(), there.getMonth(), there.getDate())
        - new Date(here.getFullYear(), here.getMonth(), here.getDate())) / 86400000);
    return days > 0 ? "Tomorrow" : days < 0 ? "Yesterday" : "";
}

// The map's band and grid, shared with scripts/world-mask.py.
const north = 84;
const south = -60;
const cols = 100;
const rows = 40;

// Map fractions (0..1 across, 0..1 down) to a place, and back.
function place(fx, fy) {
    return { lon: fx * 360 - 180, lat: north - fy * (north - south) };
}

function spot(where) {
    return { x: (where.lon + 180) / 360, y: (north - where.lat) / (north - south) };
}
