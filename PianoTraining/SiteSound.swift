/// What runs inside a site beside its own scripts: it brings the site's sound back, and writes down what goes wrong there. `webkit.messageHandlers.site` gets each word as a kind and a text.
enum SiteSound {
    /// After half a minute in the background WebKit gives a page its sound back dead (https://bugs.webkit.org/show_bug.cgi?id=240646): it says "interrupted", or "running" with a clock that stands still, and what the site begins waits for it for ever. A call, an alarm or another app can do the same. Suspended and resumed, it goes again.
    static let script = #"""
    (() => {
        // A fault that comes again and again leaves room in the log for what comes after it. What the app goes by is no word for the log alone.
        let count = 0, minute = 0;
        const tell = (kind, text) => {
            const now = Math.floor(Date.now() / 60000);
            if (now != minute) [count, minute] = [0, now];
            if (++count <= 60 || ["silent", "sounds"].includes(kind)) webkit.messageHandlers.site.postMessage([kind, String(text).slice(0, 300)]);
        };
        const wait = time => new Promise(done => setTimeout(done, time));
        // WebKit may never answer.
        const within = (time, answer) => Promise.race([Promise.resolve(answer).catch(error => tell("sound", "refused, " + error)), wait(time)]);

        // Of each: whether the site wants it to run, when its clock was last seen to go, at how many looks it stood still, and how often it was not brought back.
        const all = new Map(), Sound = window.AudioContext, { suspend, resume } = Sound.prototype;
        window.AudioContext = new Proxy(Sound, { construct(own, given, made) {
            const one = Reflect.construct(own, given, made), state = { isWanted: null, seen: 0, still: 0, failed: 0 };
            all.set(one, state);
            one.addEventListener("statechange", () => {
                if (one.state == "running") state.isWanted ??= true;
                tell("sound", one.state);
            });
            return one;
        } });
        // Interrupted before it ever ran, it is the system that holds it.
        const wants = (one, state) => state.isWanted ?? one.state == "interrupted";
        // What the site stops itself stays so.
        Sound.prototype.suspend = function () { if (all.has(this)) all.get(this).isWanted = false; return suspend.call(this); };
        Sound.prototype.resume = function () { if (all.has(this)) all.get(this).isWanted = true; return resume.call(this); };

        const goes = async (one, state) => {
            const from = one.currentTime;
            await wait(120);
            const isSo = one.state == "running" && one.currentTime != from;
            if (isSo) Object.assign(state, { seen: Date.now(), still: 0 });
            return isSo;
        };
        const mend = async (one, state) => {
            tell("sound", `stands still, ${one.state}`);
            await within(500, resume.call(one));
            // Suspended while it is interrupted, it would not answer.
            if (!await goes(one, state) && one.state != "interrupted") {
                await within(500, suspend.call(one));
                await within(500, resume.call(one));
                await goes(one, state);
            }
            const isBack = state.still == 0;
            tell("sound", isBack ? "is back" : "is not back");
            if (isBack && state.failed >= 5) tell("sounds", "");
            state.failed = isBack ? 0 : state.failed + 1;
            if (state.failed == 5) tell("silent", "");
        };
        let now;
        // One that only begins stands still at the first look, too.
        const look = looks => now ??= (async () => {
            for (const [one, state] of all) {
                if (one.state == "closed") all.delete(one); else if (wants(one, state) && !await goes(one, state) && ++state.still >= looks) await mend(one, state);
            }
        })().finally(() => now = undefined);
        setInterval(() => { if (!document.hidden) look(2); }, 1000);

        // Before a button is pressed: at once where the sound went a moment ago.
        window.pianoSound = { async wake() {
            await now;
            if ([...all].some(([one, state]) => wants(one, state) && (one.state != "running" || Date.now() - state.seen > 2500))) await look(1);
        } };

        // What goes wrong. Addresses without what stands behind "?", which may be secret.
        const place = text => { try { const at = new URL(text, location.href); return at.host + at.pathname; } catch { return "?"; } };
        addEventListener("error", event => tell("error", event.message ? `${event.message} (${place(event.filename)}:${event.lineno})` : `not loaded: ${place(event.target?.src ?? event.target?.href)}`), true);
        addEventListener("unhandledrejection", event => tell("error", `in a promise: ${event.reason?.message ?? event.reason}`));
        const complain = console.error;
        console.error = (...words) => { tell("error", words.map(word => word?.message ?? word).join(" ")); complain.apply(console, words); };
        const get = window.fetch;
        window.fetch = function (...given) {
            const answer = get.apply(this, given), what = place(given[0]?.url ?? given[0]);
            answer.then(own => { if (!own.ok) tell("load", `${own.status} ${what}`); }, error => tell("load", `${what}: ${error}`));
            return answer;
        };
        const { open, send } = XMLHttpRequest.prototype, asked = new WeakMap();
        XMLHttpRequest.prototype.open = function (way, address, ...more) { asked.set(this, place(address)); return open.call(this, way, address, ...more); };
        XMLHttpRequest.prototype.send = function (...given) {
            this.addEventListener("loadend", () => { if (this.status < 200 || this.status >= 400) tell("load", `${this.status} ${asked.get(this)}`); });
            return send.apply(this, given);
        };
        // It goes from page to page without loading one.
        let last = location.pathname;
        const at = () => { if (location.pathname != last) tell("at", last = location.pathname); };
        for (const name of ["pushState", "replaceState"]) { const own = history[name]; history[name] = function (...given) { own.apply(this, given); at(); }; }
        addEventListener("popstate", at);
    })();
    """#
}
