// node tests/model.test.js [seed]
const fs = require("fs"), assert = require("assert"), path = require("path");
const root = path.join(__dirname, ".."), read = file => fs.readFileSync(path.join(root, file), "utf8");
const source = read("Model.js").replace(".pragma library", "");
const names = [...source.matchAll(/^(?:function|var) (\w+)/gm)].map(match => match[1]);
const m = new Function(source + `;return {${names}}`)();
const plain = value => JSON.parse(JSON.stringify(value));

// ---- Layout.
const ws = (id, windows, monitor = "A") => ({ id, windows, monitor });
assert.deepEqual(m.rowIds([], "A", 0, 1), [1, 2, 3]);
assert.deepEqual(m.rowIds([ws(1, 1), ws(5, 2)], "A", 0, 1), [1, 2, 3, 4, 5, 6]);
assert.equal(m.rowIds([ws(10, 1)], "A", 0, 1).length, 10);
assert.deepEqual(m.rowIds([ws(11, 1, "B"), ws(25, 1, "B"), ws(-98, 1)], "B", 1, 11), [11, 12, 13, 25]);
assert.equal(m.firstShown(2, 1, 3), 0);
assert.equal(m.firstShown(5, 4, 3), 2);
assert.equal(m.firstShown(5, -1, 3), 0);
assert.equal(m.swaps(0, 9, 3), 2);
assert.equal(m.swaps(2, 0, 3), -2);
assert.throws(() => m.swaps(3, 0, 3));
assert.throws(() => m.rowIds([], "A", -1, 1));
assert.equal(m.scrollTo(50, 50, 200, 300), 0);
assert.equal(m.scrollTo(150, 50, 200, 100), 100);
assert.deepEqual([{ at: [9, 0] }, { at: [1, 5] }, { at: [1, 2] }].sort(m.byPosition).map(w => w.at), [[1, 2], [1, 5], [9, 0]]);
assert.equal(m.unread('[{"ts":5},{"ts":9},null,7]', 5), 1);
for (const bad of ["{broken", "null", '{"ts":9}', "", undefined, "[" + " ".repeat(m.HISTORY_CHARS_MAX)]) assert.equal(m.unread(bad, 0), 0);
assert.deepEqual(m.hostedEntries({ left: ["a", { id: "b" }], right: [{ id: "a" }, null, 7, { id: {} }] }, ["b"]).map(item => item.key), ["a#1", "a#2"]);
assert.equal(m.hostedEntries({ left: Array(1000).fill("a") }, []).length, m.WIDGETS_MAX);
assert.deepEqual(m.entryFor({}, "x"), { id: "x" });
assert.deepEqual(plain(m.parseBlocks("0\tDP-1\tmake\n1\t\tgone\nNaN\tX\ty\n-1\tY\tz")), { "DP-1": 0 });

// ---- Outside text never becomes a command, a path or markup.
const hostile = ["$(touch /tmp/x)", "`id`", "'; id; '", '" }) os.execute("id") --', "]] os.execute('id')", "a\nb", "a\0b",
  "../../etc/passwd", "/dev/zero", "x?path=/etc", "<img src='https://example.invalid/t'>", "\u202egnp.exe", "\\", "", null, undefined, {}, [], NaN, -1, 1e99, "A".repeat(1e6)];
const command = /^(|hl\.dsp\.focus\(\{ (window = "address:0x[0-9a-f]{1,16}"|workspace = "\d+") \}\)|o\.workspaces\.focus\(\d+, "[\w.:-]{1,64}"\)|hl\.dsp\.window\.move\(\{ workspace = "\d+", follow = false, window = "address:0x[0-9a-f]{1,16}" \}\)|hl\.dsp\.window\.swap\(\{ target = "address:0x[0-9a-f]{1,16}", window = "address:0x[0-9a-f]{1,16}" \}\))$/i;
const good = { address: "56516879f220" };
for (const bad of hostile) {
  const window = { address: bad };
  for (const sent of [m.focusWindow(window), m.moveWindow(window, 2), m.swapWindow(window, good), m.swapWindow(good, window), m.moveWindow(good, bad), m.focusWorkspace(bad, 0, "DP-1")])
    assert.equal(sent, "", String(bad).slice(0, 40));
  assert.match(m.focusWorkspace(3, 0, bad), command);
  assert.ok(m.line(bad).length <= m.TEXT_MAX);
  assert.doesNotMatch(m.line(bad), /[\0-\x1f\u202a-\u202e]/);
  assert.doesNotMatch(m.iconName(bad), /[\/?<>$`]/);
  assert.equal(m.artUrl(bad), "");
}
assert.equal(m.focusWindow(null), "");
assert.equal(m.focusWorkspace(12, 1, "HDMI-A-1"), 'o.workspaces.focus(2, "HDMI-A-1")');
assert.equal(m.moveWindow(good, 2), 'hl.dsp.window.move({ workspace = "2", follow = false, window = "address:0x56516879f220" })');
assert.equal(m.swapWindow(good, { address: "ab" }), 'hl.dsp.window.swap({ target = "address:0xab", window = "address:0x56516879f220" })');
for (const url of ["file:///dev/zero", "file:////dev/zero", "file:///%64ev/zero", "file:///tmp/../dev/zero", "file://host/x", "file:///proc/self/environ", "http://a/b", "qrc:/x", "image://icon/x", "data:x", "file:///%zz"])
  assert.equal(m.artUrl(url), "", url);
for (const url of ["file:///home/me/.cache/art.png", "https://i.scdn.co/image/ab"]) assert.equal(m.artUrl(url), url);

// ---- Fuzz: whatever comes in, the limits and the shape of a command hold.
const seed = Number(process.argv[2] || Date.now() % 1e9);
let state = seed || 1;
const random = below => { state = (state * 48271) % 2147483647; return state % below; };
const any = () => [() => hostile[random(hostile.length)], () => random(40) - 5, () => String.fromCharCode(...Array.from({ length: random(30) }, () => random(0x300)))][random(3)]();
try {
  for (let i = 0; i < 100000; i++) {
    const rows = m.rowIds(Array.from({ length: random(30) }, () => ws(any(), random(5), "B")), "B", random(4), random(40));
    assert.ok(rows.length >= m.MIN_ROWS && rows.length <= m.ROWS_MAX);
    assert.equal(new Set(rows).size, rows.length);
    const count = 1 + random(m.WINDOWS_MAX), from = random(count), steps = m.swaps(from, random(200) - 50, count);
    assert.ok(from + steps >= 0 && from + steps < count);
    const sent = [m.focusWorkspace(any(), random(4), any()), m.moveWindow({ address: any() }, any()), m.swapWindow({ address: any() }, { address: any() })];
    for (const text of sent) assert.match(text, command);
  }
} catch (error) { console.error("seed", seed); throw error; }

// ---- The QML keeps to it too.
const qml = fs.readdirSync(root).filter(file => file.endsWith(".qml"));
for (const file of qml) {
  const text = read(file);
  assert.equal((text.match(/\bText \{/g) || []).length, (text.match(/textFormat: Text\.PlainText/g) || []).length, file + ": every Text is plain");
  assert.doesNotMatch(text, /\b(root|bar)\.run\(|Qt\.createQmlObject|openUrlExternally/, file + ": no shell strings");
  if (file !== "Bar.qml") assert.doesNotMatch(text, /Hyprland\.dispatch|execDetached|execArgv|Process \{/, file + ": commands go through the bar");
}
assert.doesNotMatch(read("Bar.qml"), /seenAt(: | = )Date\.now\(\)(?! \/ 1000)/, "history times are in seconds");
console.log("ok, seed", seed);
