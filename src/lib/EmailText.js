.pragma library
.import "EmailEntities.js" as EmailEntities

// A mail as text: the readable part of Gmail's payload, decoded, its markup
// gone, its quoted history cut, and its links kept for the reader to draw.
// Everything here takes text in and gives text back; Email.qml fetches.

// How much of a part is read, in base64 characters (about 384 KB): all
// of this runs on the bar's own thread, and the sender sets the size.
// Far more text than the reader shows; a newsletter's markup is the bulk.
var partLimit = 512 * 1024;

// A part's base64url body as the reader shows it, "" when nothing is left.
function body(data, html) {
    return clean(decoded(data), html);
}

// A UTF-8 part's base64url body as text, up to the limit.
function decoded(data) {
    return utf8(unbase64(data.slice(0, partLimit)));
}

// A part's text as the reader shows it. A plain part that is really HTML
// is read as HTML. Some senders write a plain part's letters as entities
// too (ΔΕΗ's Greek, "&Alpha;&gamma;…"), so it is unescaped like an HTML one.
function clean(text, html) {
    const markup = html || /^\s*<(?:!doctype\b|[a-z][a-z0-9]*[\s\/>])|<\/?(?:html|body)\b[^<>]*>/i.test(text);
    return unquote(tidy(markup ? untag(text) : unentity(text)));
}

// Named references with their semicolon, and the few HTML also reads
// without one ("&copy 2026") when no letter, digit or "=" follows, so a
// link's "?a=1&copy=2" stays as it is. One pass, so "&amp;lt;" is "&lt;".
var reference = new RegExp("&(?:(#(?:x[0-9a-f]+|\\d+));?|([a-z][a-z0-9]+);|(" + EmailEntities.legacy.join("|") + ")(?![a-z0-9=]))", "gi");

// Gmail sends the snippet HTML-escaped, apostrophes included.
function unentity(text) {
    return text.replace(reference, function (all, code, name, bare) {
        if (code === undefined) {
            const key = name ?? bare;
            return Object.prototype.hasOwnProperty.call(EmailEntities.named, key) ? EmailEntities.named[key] : all;
        }
        let n = code[1].toLowerCase() === "x" ? parseInt(code.slice(2), 16) : parseInt(code.slice(1), 10);
        if (n === 0 || n > 0x10ffff || (n >= 0xd800 && n <= 0xdfff))
            return "\ufffd";
        // HTML's legacy numeric references use Windows-1252 in this range.
        const legacy = [0x20ac,0x81,0x201a,0x192,0x201e,0x2026,0x2020,0x2021,0x2c6,0x2030,0x160,0x2039,0x152,0x8d,0x17d,0x8f,0x90,0x2018,0x2019,0x201c,0x201d,0x2022,0x2013,0x2014,0x2dc,0x2122,0x161,0x203a,0x153,0x9d,0x17e,0x178];
        if (n >= 0x80 && n <= 0x9f)
            n = legacy[n - 0x80];
        return String.fromCodePoint(n);
    });
}

function attachment(p) {
    return !!p.filename || (p.headers ?? []).some(h => h.name.toLowerCase() === "content-disposition" && /^\s*attachment\b/i.test(h.value));
}

// The parts that hold a message's text of one type, in order. Usually
// one, but Apple Mail cuts the text round a picture into several parts of
// a multipart/mixed. A message forwarded inside it (message/rfc822) is
// left out, unless `forwarded` asks for that message's parts alone.
function mimeParts(p, type, forwarded, inside) {
    if (!p || attachment(p))
        return [];
    inside = inside || p.mimeType === "message/rfc822";
    if (inside && !forwarded)
        return [];
    const readable = part => part.mimeType === type && !attachment(part) && !!(part.body?.data || part.body?.attachmentId);
    if (p.mimeType === type)
        return readable(p) && inside === !!forwarded ? [p] : [];
    const children = p.parts ?? [];
    if (p.mimeType === "multipart/mixed" && inside === !!forwarded) {
        const pieces = children.filter(readable);
        if (pieces.length > 1)
            return pieces;
    }
    for (const child of children) {
        const found = mimeParts(child, type, forwarded, inside);
        if (found.length > 0)
            return found;
    }
    return [];
}

// What browsers read a mislabelled charset as, which is what the sender
// saw: Latin-1 as Windows-1252, GB2312 as its GB18030 superset, and so on.
var charsets = {
    "iso-8859-1": "windows-1252", "iso8859-1": "windows-1252", "iso_8859-1": "windows-1252", "latin1": "windows-1252", "l1": "windows-1252", "cp819": "windows-1252",
    "iso-8859-9": "windows-1254", "latin5": "windows-1254", "iso-8859-11": "windows-874", "tis-620": "windows-874",
    "gb2312": "gb18030", "gbk": "gb18030", "x-gbk": "gb18030", "gb_2312-80": "gb18030",
    "ks_c_5601-1987": "cp949", "euc-kr": "cp949", "shift_jis": "cp932", "sjis": "cp932", "x-sjis": "cp932", "windows-31j": "cp932",
    "big5": "big5-hkscs"
};

// The charset a part is written in, as iconv names it: its Content-Type's,
// or else an HTML part's own <meta>. "" for UTF-8, which QML reads itself,
// and for ASCII, which is UTF-8 too. Gmail hands a part over already in
// UTF-8 but under the label its sender gave it (Outlook's Greek says
// "iso-8859-7"), and iconv would read every letter as two, so a part
// whose bytes are UTF-8 is read as UTF-8 whatever it says.
function charset(part, data) {
    const type = (part.headers ?? []).find(h => h.name.toLowerCase() === "content-type")?.value ?? "";
    let name = type.match(/\bcharset\s*=\s*["']?([^"';\s]+)/i)?.[1];
    if (!name && part.mimeType === "text/html")
        name = String.fromCharCode.apply(null, unbase64(data.slice(0, 4096))).match(/<meta\b[^<>]*?\bcharset\s*=\s*["']?([^"';\s\/>]+)/i)?.[1];
    name = (name ?? "").toLowerCase();
    name = charsets[name] ?? name;
    if (/^(?:utf-?8|(?:us-)?ascii)?$/.test(name) || !/^[a-z0-9][a-z0-9._:-]*$/.test(name))
        return "";
    return isUtf8(unbase64(data)) ? "" : name;
}

// Whether the bytes past ASCII are all UTF-8, with at least one of them.
// A legacy charset's letters are single bytes, which UTF-8 never leaves
// alone, so its text almost never passes. A sequence the part limit cut
// short proves nothing either way.
function isUtf8(bytes) {
    let wide = false;
    for (let i = 0; i < bytes.length; i++) {
        if (bytes[i] < 0x80)
            continue;
        const n = trailing(bytes[i]);
        if (n === 0)
            return false;
        for (let k = 1; k <= n && i + k < bytes.length; k++) {
            if ((bytes[i + k] & 0xc0) !== 0x80)
                return false;
        }
        wide = wide || i + n < bytes.length;
        i += n;
    }
    return wide;
}

// How many continuation bytes a UTF-8 lead byte takes; 0 when it leads none.
function trailing(b) {
    return b >= 0xc2 && b <= 0xdf ? 1 : b >= 0xe0 && b <= 0xef ? 2 : b >= 0xf0 && b <= 0xf4 ? 3 : 0;
}

// Gmail's base64url in the standard alphabet, padded, as base64(1) reads it.
function standard(data) {
    const plain = data.replace(/-/g, "+").replace(/_/g, "/").replace(/[^A-Za-z0-9+\/]/g, "");
    return plain + "===".slice((plain.length + 3) % 4);
}

// Gmail's base64url to bytes, as a list of numbers.
function unbase64(data) {
    const alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_";
    const bytes = [];
    let bits = 0;
    let value = 0;
    for (const c of data) {
        const v = alphabet.indexOf(c);
        if (v < 0)
            continue;
        value = (value << 6) | v;
        bits += 6;
        if (bits >= 8) {
            bits -= 8;
            bytes.push((value >> bits) & 0xff);
        }
    }
    return bytes;
}

// Invalid UTF-8 becomes a replacement character instead of crashing QML.
function utf8(bytes) {
    let out = "";
    for (let i = 0; i < bytes.length; i++) {
        const b = bytes[i];
        if (b < 0x80) {
            out += String.fromCharCode(b);
            continue;
        }
        const n = trailing(b);
        let cp = b & (n === 1 ? 0x1f : n === 2 ? 0x0f : 0x07);
        let valid = n > 0;
        for (let k = 1; k <= n && valid; k++) {
            const c = bytes[i + k];
            valid = c !== undefined && (c & 0xc0) === 0x80;
            cp = (cp << 6) | (c & 0x3f);
        }
        if (!valid || cp < (n === 1 ? 0x80 : n === 2 ? 0x800 : 0x10000) || cp > 0x10ffff || (cp >= 0xd800 && cp <= 0xdfff)) {
            out += "\ufffd";
            continue;
        }
        out += String.fromCodePoint(cp);
        i += n;
    }
    return out;
}

// Each element `open` finds, through the first `close` after it, put
// through `swap(match, inside)`: /<open>[\s\S]*?<close>/ in one pass.
// The regex looks again from every opening for a closing tag, to the end
// of the mail when there is none, so a sender's thousand unclosed spans
// held the bar for seconds. Here a closing tag missing after one opening
// is known to be missing after all the later ones. `close(match)` gives
// the closing tag as a pattern.
function elements(html, open, close, swap) {
    const after = ({});
    let out = "", from = 0, m;
    open.lastIndex = 0;
    while ((m = open.exec(html)) !== null) {
        const key = close(m);
        let end = after[key];
        if (end === undefined || end !== null && end.index < open.lastIndex) {
            const find = new RegExp(key, "gi");
            find.lastIndex = open.lastIndex;
            const found = find.exec(html);
            end = after[key] = found ? { index: found.index, end: find.lastIndex } : null;
        }
        if (end === null)
            continue;
        out += html.slice(from, m.index) + swap(m, html.slice(open.lastIndex, end.index));
        from = open.lastIndex = end.end;
    }
    return out + html.slice(from);
}

// The markup as a browser reads it, so that every later pattern can take
// <…> for a tag: a "<" that opens none ("a < b") is text, a "<" or ">"
// inside a quoted attribute is written as an entity, and a tag the mail
// ends inside goes. A script's or style sheet's insides are passed over
// whole. One pass: a quote that never closes is known not to close for
// every later one too.
function markup(html) {
    const lower = html.toLowerCase();
    const inTag = /[=<>]/g;
    const unclosed = ({});
    let out = "", i = 0;
    for (;;) {
        const lt = html.indexOf("<", i);
        if (lt < 0)
            return out + html.slice(i);
        out += html.slice(i, lt);
        const next = html.slice(lt + 1, lt + 3);
        if (!/^(?:[a-z]|\/[a-z]|[!?])/i.test(next)) {
            out += "&lt;";
            i = lt + 1;
            continue;
        }
        // A closing tag, a declaration or <?…>: through its ">".
        if (!/^[a-z]/i.test(next)) {
            const gt = html.indexOf(">", lt);
            if (gt < 0)
                return out;
            out += html.slice(lt, gt + 1);
            i = gt + 1;
            continue;
        }
        out += "<";
        let j = lt + 1, m, ended = false;
        inTag.lastIndex = j;
        while ((m = inTag.exec(html)) !== null) {
            out += html.slice(j, m.index);
            j = m.index + 1;
            if (m[0] === ">") {
                out += ">";
                ended = true;
                break;
            }
            if (m[0] === "<") {
                out += "&lt;";
                continue;
            }
            out += "=";
            while (j < html.length && /\s/.test(html[j]))
                out += html[j++];
            const quote = html[j];
            if ((quote === '"' || quote === "'") && !unclosed[quote]) {
                const end = html.indexOf(quote, j + 1);
                if (end < 0)
                    unclosed[quote] = true;
                else {
                    out += quote + html.slice(j + 1, end).replace(/</g, "&lt;").replace(/>/g, "&gt;") + quote;
                    j = end + 1;
                }
            }
            inTag.lastIndex = j;
        }
        if (!ended)
            return out.slice(0, out.lastIndexOf("<"));
        i = j;
        const name = /^(script|style)\b/.exec(lower.slice(lt + 1, lt + 7));
        // One left open runs to the end, as in a browser.
        if (name) {
            const end = lower.indexOf("</" + name[1], i);
            if (end < 0)
                return out + html.slice(i) + "</" + name[1] + ">";
            out += html.slice(i, end);
            i = end;
        }
    }
}

// A tag's attributes by lower-case name, their values unescaped: the
// first of each name counts, as in a browser.
function attributes(text) {
    const found = Object.create(null);
    const pattern = /([^\s"'=<>\/]+)(?:\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s>]+)))?/g;
    let m;
    while ((m = pattern.exec(text)) !== null)
        if (!(m[1].toLowerCase() in found))
            found[m[1].toLowerCase()] = unentity(m[2] ?? m[3] ?? m[4] ?? "");
    return found;
}

// A style attribute's declarations, lower case, the last of each name
// counting and "!important" dropped.
function declarations(style) {
    const found = Object.create(null);
    for (const part of style.split(";")) {
        const colon = part.indexOf(":");
        if (colon > 0)
            found[part.slice(0, colon).trim().toLowerCase()] = part.slice(colon + 1).replace(/!\s*important/i, "").trim().toLowerCase();
    }
    return found;
}

// The classes and ids a style sheet hides (".hide{display:none}"), each
// to whether it says !important. Only rules outside @media count: inside
// one they show or hide a copy for one screen size, and the mail outside
// it is what a desktop reader sees. Only plain ".name" or "tag.name" and
// "#id" selectors count; anything more takes a real cascade.
function hiddenBy(css, hidden) {
    css = elements(css, /\/\*/g, () => "\\*\\/", () => "");
    const brace = /[{}]/g;
    let depth = 0, start = 0, open = 0, m;
    while ((m = brace.exec(css)) !== null) {
        if (m[0] === "{") {
            if (depth++ === 0)
                open = m.index;
            continue;
        }
        if (depth === 0) {
            start = m.index + 1;
            continue;
        }
        if (--depth > 0)
            continue;
        const selectors = css.slice(start, open).trim();
        const rule = css.slice(open + 1, m.index);
        start = m.index + 1;
        if (selectors[0] === "@" || !/(?:^|;|\s)display\s*:\s*none\b/i.test(rule))
            continue;
        const important = /display\s*:\s*none\s*!\s*important/i.test(rule);
        for (const selector of selectors.split(",")) {
            const name = selector.trim().match(/^[a-z0-9]*([.#][\w-]+)$/i);
            if (name)
                hidden[name[1]] = important || hidden[name[1]] === true;
        }
    }
}

// Elements that hold nothing, and so never close.
var voids = /^(?:area|base|br|col|embed|hr|img|input|link|meta|param|source|track|wbr)$/;
var blocks = /^(?:address|article|aside|blockquote|div|dl|fieldset|figure|footer|form|h[1-6]|header|hr|main|nav|ol|p|pre|section|table|ul)$/;

// Whether an element still open ends where `name` opens, as
// "<li>One<li>Two" and "<p>Text<div>" do in a browser.
function endsAt(open, name) {
    if (open === name)
        return /^(?:p|li|dt|dd|option|tr|td|th)$/.test(name);
    if (open === "p")
        return blocks.test(name);
    if (open === "td" || open === "th")
        return /^(?:td|th|tr)$/.test(name);
    return (open === "dt" || open === "dd") && (name === "dt" || name === "dd");
}

// A length of 0, in any unit.
function nothing(value) {
    return value !== undefined && /^[-+]?0*\.?0+(?:[a-z]+|%)?$/.test(value);
}

// The mail as it is drawn: what the sender hid goes, nested or not. One
// pass over the tags, the open elements on a stack, each with what it
// passes on to what is inside it: hidden outright (display:none, the
// `hidden` attribute, opacity 0, a hiding class), invisible until a child
// says visible, a font size of 0 until a child sets one (round a
// template's columns, where only the gaps between them are 0), the line
// breaks and spaces <pre> keeps, and the list that numbers its items.
// Kept spaces, tabs and line breaks come out as \ue003, \ue004 and
// \ue006, for untag to put back once it has squeezed the rest.
function rendered(html, hidden) {
    const tag = /<(\/?)([a-z][a-z0-9:-]*)([^<>]*)>/gi;
    const stack = [{ name: "", hide: false, invisible: false, zero: false, space: "", list: null }];
    const open = Object.create(null);
    const out = [];
    let from = 0, fresh = false, select = null, m;
    const shown = f => !f.hide && !f.invisible && !f.zero;
    const escape = text => text.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
    const text = function (piece) {
        if (!piece)
            return;
        if (select) {
            if (select.option !== null)
                select.option += piece;
            return;
        }
        const f = stack[stack.length - 1];
        if (fresh)
            piece = piece.replace(/^\r?\n/, "");
        fresh = false;
        if (!shown(f))
            return;
        if (f.space !== "")
            piece = piece.replace(f.space === "line" ? /[ \t]*(?:\r\n?|\n)[ \t]*/g : /\r\n?|\n/g, "\ue006");
        if (f.space === "pre")
            piece = piece.replace(/ /g, "\ue003").replace(/\t/g, "\ue004");
        out.push(piece);
    };
    // A <select> shows its chosen option, or its first.
    const option = function () {
        if (select.option !== null) {
            const words = select.option.trim();
            select.first = select.first ?? words;
            if (select.selected && select.chosen === null)
                select.chosen = words;
        }
        select.option = null;
    };
    const unselect = function () {
        option();
        if (select.shown)
            out.push(" " + (select.chosen ?? select.first ?? "") + " ");
        select = null;
    };
    tag.lastIndex = 0;
    while ((m = tag.exec(html)) !== null) {
        text(html.slice(from, m.index));
        from = tag.lastIndex;
        const name = m[2].toLowerCase();
        if (select) {
            if (name === "option" && !m[1]) {
                option();
                select.option = "";
                select.selected = "selected" in attributes(m[3]);
            } else if (name === "option")
                option();
            else if (name === "select" && m[1])
                unselect();
            continue;
        }
        if (m[1]) {
            if (!open[name]) {
                if (!stack[stack.length - 1].hide)
                    out.push(m[0]);
                continue;
            }
            let f;
            do {
                f = stack.pop();
                open[f.name]--;
            } while (f.name !== name);
            // A list inside a list ends with only a line break.
            if (!f.hide)
                out.push(f.list?.depth > 1 && /^(?:ul|ol|menu)$/.test(name) ? "</div>" : m[0]);
            continue;
        }
        while (stack.length > 1 && endsAt(stack[stack.length - 1].name, name))
            open[stack.pop().name]--;
        const parent = stack[stack.length - 1];
        const a = attributes(m[3]);
        const css = declarations(a.style ?? "");
        const ruled = key => key in hidden && (hidden[key] || css.display === undefined);
        const f = {
            name: name,
            hide: parent.hide || "hidden" in a || css.display === "none" || css["mso-hide"] === "all" || nothing(css["max-height"]) || nothing(css.opacity)
                || (a.class ?? "").split(/\s+/).some(c => c !== "" && ruled("." + c)) || (a.id !== undefined && ruled("#" + a.id)),
            invisible: /^(?:hidden|collapse)$/.test(css.visibility ?? "") ? true : css.visibility === "visible" ? false : parent.invisible,
            zero: css["font-size"] !== undefined ? nothing(css["font-size"])
                : css.font !== undefined && /\d/.test(css.font) ? /^(?:[a-z-]+\s+)*[-+]?0*\.?0+(?:[a-z]+|%)?(?:\s*\/|\s|$)/.test(css.font)
                : parent.zero,
            space: /^(?:pre|pre-wrap|break-spaces)$/.test(css["white-space"] ?? "") ? "pre" : css["white-space"] === "pre-line" ? "line"
                : /^(?:normal|nowrap)$/.test(css["white-space"] ?? "") ? "" : /^(?:pre|textarea|listing|xmp)$/.test(name) ? "pre" : parent.space,
            list: name === "ol" || name === "ul" || name === "menu"
                ? { ordered: name === "ol", n: (parseInt(a.start, 10) || 1) - 1, depth: (parent.list?.depth ?? 0) + 1 } : parent.list
        };
        if (name === "select") {
            select = { shown: shown(f), first: null, chosen: null, option: null, selected: false };
            continue;
        }
        if (!f.hide)
            out.push(m[0]);
        if (name === "li") {
            const list = parent.list;
            let mark = "• ";
            if (list?.ordered) {
                list.n = parseInt(a.value, 10) || list.n + 1;
                mark = list.n + ". ";
            }
            if (shown(f))
                out.push("\ue003\ue003".repeat(Math.max(0, (list?.depth ?? 1) - 1)) + mark);
        }
        if (name === "input" && /^(?:submit|button|reset)$/i.test(a.type ?? "") && shown(f))
            out.push(" " + escape(a.value ?? "") + " ");
        fresh = f.space === "pre" && /^(?:pre|textarea|listing)$/.test(name);
        if (!voids.test(name)) {
            stack.push(f);
            open[name] = (open[name] ?? 0) + 1;
        }
    }
    text(html.slice(from));
    if (select)
        unselect();
    return out.join("");
}

// Where a quoted reply begins, and the words that say a quote is a
// forwarded mail instead, to be read like the rest.
var forwarded = /forwarded message|weitergeleitete nachricht|message transféré|message réexpédié|mensaje reenviado|messaggio inoltrato|mensagem encaminhada|doorgestuurd bericht|προωθημένο μήνυμα|προωθημένου μηνύματος/i;

// Keep HTML link destinations, discard layout and non-content markup.
function untag(html) {
    const gone = () => "";
    const closing = m => "<\\/" + m[1] + "\\s*>";
    html = elements(html, /<!--/g, () => "-->", gone);
    html = markup(html);
    const hidden = Object.create(null);
    html = elements(html, /<style\b[^<>]*>/gi, () => "<\\/style\\s*>", function (m, css) {
        hiddenBy(css, hidden);
        return "";
    });
    html = elements(html, /<(script|head|title|noscript|template|svg|xml|object)\b[^<>]*>/gi, closing, gone);
    html = rendered(html, hidden);
    // Gmail's, Yahoo's, Proton's and Apple's quoted mail, marked here and cut below.
    html = html.replace(/<(?:div|blockquote)\b[^<>]*(?:\bclass\s*=\s*["'][^"'<>]*\b(?:gmail_quote|yahoo_quoted|protonmail_quote)\b|\btype\s*=\s*["']?cite\b)[^<>]*>/i, "\ue005$&");
    html = elements(html, /<a\b([^<>]*)>/gi, () => "<\\/a\\s*>", function (m, label) {
        // A picture's link has no words to read, and in its place the
        // reader would only spell out a tracking site's name.
        if (!unentity(label.replace(/<[^<>]*>/g, "")).trim())
            return "";
        const url = (attributes(m[1]).href ?? "").trim();
        return /^https?:\/\//i.test(url) ? "\ue000" + label + "\ue001" + url.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;") + "\ue002" : label;
    });
    let text = unentity(html
        .replace(/\s+/g, " ")
        .replace(/<br\b[^<>]*>/gi, "\n")
        // A paragraph's end keeps a blank line after it (\u2029 until
        // the newlines are counted), and a heading one before it too; a
        // box's edge is only a line break.
        .replace(/<\/(?:p|pre|h[1-6]|blockquote|table|ul|ol)\s*>|<h[1-6]\b[^<>]*>|<hr\b[^<>]*>/gi, "\u2029")
        .replace(/<\/?(?:p|pre|div|tr|li|h[1-6]|blockquote|table|ul|ol)\b[^<>]*>/gi, "\n")
        .replace(/<\/?(?:td|th|button)\b[^<>]*>/gi, " ")
        .replace(/<[^<>]+>/g, ""))
        .replace(/[^\S\n\u2029]+/g, " ").replace(/ *\n */g, "\n").replace(/\n{2,}/g, "\n")
        .replace(/\s*\u2029[\s\u2029]*/g, "\n\n").replace(/\ue003/g, " ").replace(/\ue004/g, "\t").replace(/\ue006/g, "\n");
    // A quote cut, unless the line before it or its first says it is a forward.
    const quote = text.indexOf("\ue005");
    if (quote >= 0) {
        const before = text.slice(0, quote).replace(/\s+$/, ""), after = text.slice(quote + 1).replace(/^\s+/, "");
        text = forwarded.test(before.split("\n").pop() + "\n" + after.split("\n")[0]) ? before + "\n" + after : before;
    }
    return text.trim();
}

// A mail as text, whichever part it came from: nothing that takes no room,
// and the layout's scaffolding gone.
function tidy(text) {
    return text
        // Characters that draw nothing: soft hyphens, zero-width spaces
        // and joiners (bar the emoji one), direction marks, the fillers a
        // preview line is padded with.
        .replace(/[\u00ad\u034f\u061c\u115f\u1160\u17b4\u17b5\u180e\u200b\u200c\u200e\u200f\u202a-\u202e\u2060-\u2064\u2066-\u206f\u3164\ufeff\uffa0]/g, "")
        // Gmail's stand-ins for pictures it did not inline.
        .replace(/\[(?:image|cid):[^\]\n]*\]/gi, "")
        // Rules drawn in characters.
        .replace(/^[^\S\n]*[-=_*~•·|#.]{3,}[^\S\n]*$/gm, "")
        .replace(/[^\S\n]+$/gm, "")
        .replace(/\n{3,}/g, "\n\n")
        .trim();
}

// Only generated anchors reach the UI; mail HTML never reaches Qt's renderer.
// A link in an HTML mail, as untag leaves it: \ue000 its words \ue001
// where it goes \ue002, private characters no mail text uses, for
// richText to make a link of and plain to spell out.
function linkPattern() {
    return /\ue000([^\ue001]*)\ue001([^\ue002]*)\ue002/g;
}

// A link says what it is rather than where it goes: an HTML link its
// words, "View online <https://\u2026>" in a plain mail its words, and a bare
// address its site. The address itself is a click away, drawn in `colour`.
function richText(text, colour) {
    const escape = value => value.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;");
    const site = url => url.replace(/^https?:\/\//i, "").replace(/^www\./i, "").split(/[\/?#]/)[0];
    const link = (url, words) => `<a href="${escape(/^www\./i.test(url) ? "https://" + url : url)}" style="color: ${colour}">${escape(words || site(url))}</a>`;
    const closers = { "<": ">", "[": "]", "(": ")" };
    const pattern = /(?:https?:\/\/|www\.)[^\s<>"\]\u200b-\u200d\ufeff]+/gi;
    const linkify = function (part) {
        let result = "";
        let offset = 0;
        let match;
        pattern.lastIndex = 0;
        while ((match = pattern.exec(part)) !== null) {
            let url = match[0].replace(/[.,;:!?]+$/, "");
            // Keep balanced parentheses in URLs, but leave prose punctuation out.
            while (url.endsWith(")") && (url.match(/\)/g) ?? []).length > (url.match(/\(/g) ?? []).length)
                url = url.slice(0, -1);
            const end = match.index + url.length;
            let before = part.slice(offset, match.index);
            let words = "";
            // "Label <url>": the bracket goes, and a short label on the
            // same line becomes the link.
            const close = closers[before.slice(-1)];
            if (close && part[end] === close) {
                before = before.slice(0, -1);
                const start = before.lastIndexOf("\n") + 1;
                const label = before.slice(start).trim().replace(/:$/, "");
                if (label.length > 0 && label.length <= 40) {
                    words = label;
                    before = before.slice(0, start) + before.slice(start).match(/^\s*/)[0];
                }
            }
            result += escape(before) + link(url, words);
            offset = end + (close && part[end] === close ? 1 : 0);
        }
        return result + escape(part.slice(offset));
    };
    let result = "";
    let offset = 0;
    const marked = linkPattern();
    let match;
    while ((match = marked.exec(text)) !== null) {
        result += linkify(text.slice(offset, match.index));
        const words = match[1].trim();
        result += /^https?:\/\//i.test(match[2]) ? link(match[2], words === match[2] ? "" : words) : escape(match[1]);
        offset = match.index + match[0].length;
    }
    return "<span style=\"white-space: pre-wrap\">" + (result + linkify(text.slice(offset))).replace(/\n/g, "<br>") + "</span>";
}

// The same text for a reader that shows no links: "label (url)".
function plain(text) {
    return text.replace(linkPattern(),
        (all, words, url) => !words.trim() || words.trim() === url ? url : `${words} (${url})`);
}

// Where the history under a reply begins. "On … wrote:", as each client
// and language words it, often wrapped onto a second line; the line
// Outlook draws over an older mail; and Outlook's From / Sent / Subject
// block, unless its subject or a line over it says the mail is forwarded.
var attribution = /^\s*(?:On|Am|Le|El|Il|Em|Op|Den|W dniu|Στις)\s.*(?:wrote|schrieb|a écrit|escribió|ha scritto|escreveu|schreef|skrev|napisał|έγραψε)(?:\s.*)?\s*:\s*$/;
var original = /^\s*-{2,}\s*(?:original message|ursprüngliche nachricht|message d'origine|mensaje original|messaggio originale|mensagem original|oorspronkelijk bericht|αρχικό μήνυμα)\s*-{2,}\s*$/i;
var sender = /^\s*\*?(?:From|Από|Von|De|Da|Van|Från|Od|От)\s*:\*?\s*\S/i;
var sent = /^\s*\*?(?:Sent|Date|Στάλθηκε|Εστάλη|Ημερομηνία|Gesendet|Datum|Envoyé|Enviado|Fecha|Inviato|Data|Verzonden|Skickat|Wysłano|Отправлено)\s*:\*?\s*\S/i;
var subject = /^\s*\*?(?:Subject|Θέμα|Betreff|Objet|Asunto|Oggetto|Assunto|Onderwerp|Ämne|Temat|Тема)\s*:\*?\s*(.*)$/i;
var forward = /^\s*(?:fwd?|wg|tr|rv|enc|doorst|vs|πρθ)\s*:/i;

function headers(lines, i) {
    if (!sender.test(lines[i]))
        return false;
    let dated = false, about = null;
    for (let k = i + 1; k < Math.min(lines.length, i + 6); k++) {
        dated = dated || sent.test(lines[k]);
        about = about ?? lines[k].match(subject)?.[1] ?? null;
    }
    return dated && about !== null && !forward.test(about) && !lines.slice(Math.max(0, i - 3), i).some(line => forwarded.test(line));
}

// The mail without what it is replying to: everything from where the
// history begins, and any line quoted with ">", bar a lone one that reads
// as a comparison ("> 5 items"). A cut that would leave nothing is not
// made: then the history is all there is.
function unquote(text) {
    const lines = text.replace(/\r\n?/g, "\n").replace(/[\u200b\ufeff]/g, "").replace(/[\u00a0\u202f]/g, " ").split("\n");
    const kept = [];
    const quoted = line => /^\s*>/.test(line ?? "");
    for (let i = 0; i < lines.length; i++) {
        const line = lines[i];
        const history = attribution.test(line) || attribution.test(line + " " + (lines[i + 1] ?? "")) || original.test(line) || headers(lines, i);
        if (history && kept.some(l => l.trim() !== ""))
            break;
        if (quoted(line) && !(!quoted(lines[i - 1]) && !quoted(lines[i + 1]) && /^\s*>=?\s*[-+]?[\d$€£¥%]/.test(line)))
            continue;
        kept.push(line.replace(/\s+$/, ""));
    }
    return kept.join("\n").replace(/\n{3,}/g, "\n\n").trim();
}
