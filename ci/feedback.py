#!/usr/bin/env python3
"""Reads the newest TestFlight crash reports for the app from App Store Connect and writes what's needed to find the
bug: when, which build, which iPhone and iOS, why it stopped, and the stack of the thread that crashed.

  python3 ci/feedback.py fetch  OUT_DIR RAW_DIR     (needs ASC_KEY_ID, ASC_ISSUER_ID, and the key file in ~/private_keys)
  python3 ci/feedback.py names  OUT_DIR RAW_DIR DSYM_BINARY    (adds function names and line numbers for the app's own frames)

OUT_DIR is published (the repository is public), so it gets no e-mail address, no comment text and no device or
account identifiers. RAW_DIR holds the full reports for the second step and is never published.
"""
import base64, json, os, re, subprocess, sys, time, urllib.request, urllib.error

BUNDLE = "com.michaelkoonmen.chalet"
API = "https://api.appstoreconnect.apple.com"


def b64(b):
    return base64.urlsafe_b64encode(b).rstrip(b"=").decode()


def token():
    kid, iss = os.environ["ASC_KEY_ID"], os.environ["ASC_ISSUER_ID"]
    key = os.path.expanduser("~/private_keys/AuthKey_%s.p8" % kid)
    now = int(time.time())
    msg = b64(json.dumps({"alg": "ES256", "kid": kid, "typ": "JWT"}).encode()) + "." + \
        b64(json.dumps({"iss": iss, "iat": now, "exp": now + 900, "aud": "appstoreconnect-v1"}).encode())
    der = subprocess.run(["openssl", "dgst", "-sha256", "-sign", key], input=msg.encode(), capture_output=True, check=True).stdout
    # the signature comes as two numbers wrapped in ASN.1; the token wants them as 32 bytes each, end to end
    i = 2 if der[1] < 0x80 else 2 + (der[1] & 0x7f)
    nums = []
    for _ in range(2):
        assert der[i] == 2
        n = der[i + 1]
        nums.append(int.from_bytes(der[i + 2:i + 2 + n], "big").to_bytes(32, "big"))
        i += 2 + n
    return msg + "." + b64(nums[0] + nums[1])


def get(path, tok):
    req = urllib.request.Request(API + path, headers={"Authorization": "Bearer " + tok})
    try:
        with urllib.request.urlopen(req, timeout=60) as r:
            return json.loads(r.read().decode())
    except urllib.error.HTTPError as e:
        return {"error": e.code, "body": e.read().decode()[:600]}


def parse(text):
    """The useful parts of one crash report, as lines of text, plus the app's frames for naming later."""
    out, app = [], []
    head, _, body = text.partition("\n")
    try:
        h = json.loads(head)
        j = json.loads(body)
    except Exception:
        h, j = None, None
    if j is None:
        # the older plain-text kind
        keep = re.findall(r"^(Hardware Model|OS Version|Version|Exception Type|Exception Codes|Exception Subtype|Exception Note|Termination Reason|Termination Description|Triggered by Thread|Launch Time|Date/Time):.*$", text, re.M)
        for m in re.finditer(r"^(Hardware Model|OS Version|Version|Exception Type|Exception Codes|Exception Subtype|Exception Note|Termination Reason|Termination Description|Triggered by Thread|Launch Time|Date/Time):.*$", text, re.M):
            out.append(m.group(0))
        m = re.search(r"^Application Specific Information:\n(.*?)\n\n", text, re.M | re.S)
        if m: out.append("Application Specific Information: " + m.group(1)[:1500])
        m = re.search(r"^Last Exception Backtrace:\n(.*?)\n\n", text, re.M | re.S)
        if m: out.append("Last exception backtrace:\n" + m.group(1)[:4000])
        m = re.search(r"^Thread \d+.*Crashed:\n(.*?)\n\n", text, re.M | re.S)
        if m:
            out.append("Crashed thread:\n" + m.group(1)[:6000])
            for f in re.finditer(r"^\d+\s+Chalet\s+(0x[0-9a-f]+)\s+(0x[0-9a-f]+) \+ (\d+)", m.group(1), re.M):
                app.append((int(f.group(2), 16), int(f.group(1), 16)))
        m = re.search(r"^\s*(0x[0-9a-f]+) -\s+0x[0-9a-f]+ Chalet arm64\S*\s+<([0-9a-f]+)>", text, re.M)
        if m: out.append("Chalet image: base %s uuid %s" % (m.group(1), m.group(2)))
        return out, app, (m.group(2) if m else "")
    out.append("when: %s   launched: %s" % (j.get("captureTime"), j.get("procLaunch")))
    out.append("device: %s   iOS: %s (%s)" % (j.get("modelCode"), (j.get("osVersion") or {}).get("train"), (j.get("osVersion") or {}).get("build")))
    bi = j.get("bundleInfo") or {}
    out.append("app build: %s (%s)" % (bi.get("CFBundleVersion"), bi.get("CFBundleShortVersionString")))
    for k in ("exception", "termination", "asi", "ktriageinfo", "reportNotes", "vmregioninfo", "instructionByteStream"):
        if k in j and k != "instructionByteStream": out.append("%s: %s" % (k, json.dumps(j[k])[:1800]))
    imgs = j.get("usedImages") or []
    def name(i): return imgs[i].get("name", "?") if 0 <= i < len(imgs) else "?"
    def frames(fr, label, limit=60):
        out.append(label)
        for n, f in enumerate(fr[:limit]):
            im = f.get("imageIndex", -1)
            sym = f.get("symbol")
            where = ("%s + %s" % (sym, f.get("symbolLocation", 0))) if sym else ("+0x%x" % f.get("imageOffset", 0))
            src = (" (%s:%s)" % (f.get("sourceFile"), f.get("sourceLine"))) if f.get("sourceFile") else ""
            out.append("  %2d %-28s %s%s" % (n, name(im), where, src))
            if name(im) == "Chalet" and 0 <= im < len(imgs):
                app.append((imgs[im].get("base", 0), imgs[im].get("base", 0) + f.get("imageOffset", 0)))
    if j.get("lastExceptionBacktrace"): frames(j["lastExceptionBacktrace"], "last exception backtrace:")
    th = [t for t in j.get("threads", []) if t.get("triggered")]
    for t in th[:1]:
        frames(t.get("frames", []), "crashed thread%s%s:" % ((" " + str(t.get("name"))) if t.get("name") else "", (" queue " + str(t.get("queue"))) if t.get("queue") else ""))
    # the main thread too, when it wasn't the one that crashed (a hang or a watchdog kill shows there)
    if th and j.get("threads") and not j["threads"][0].get("triggered"):
        frames(j["threads"][0].get("frames", []), "main thread:", 40)
    uuid = ""
    for im in imgs:
        if im.get("name") == "Chalet":
            uuid = (im.get("uuid") or "").replace("-", "").lower()
            out.append("Chalet image: base 0x%x uuid %s" % (im.get("base", 0), uuid))
    return out, app, uuid


def fetch(out_dir, raw_dir):
    os.makedirs(out_dir, exist_ok=True); os.makedirs(raw_dir, exist_ok=True)
    lines = []
    tok = token()
    apps = get("/v1/apps?filter[bundleId]=%s&fields[apps]=bundleId" % BUNDLE, tok)
    if not apps.get("data"):
        lines.append("could not find the app: %s" % json.dumps(apps)[:600])
        open(os.path.join(out_dir, "feedback.txt"), "w").write("\n".join(lines) + "\n"); return
    app_id = apps["data"][0]["id"]
    subs = get("/v1/apps/%s/betaFeedbackCrashSubmissions?sort=-createdDate&limit=6&include=build&fields[builds]=version"
               "&fields[betaFeedbackCrashSubmissions]=createdDate,deviceModel,osVersion,appUptimeInMilliseconds,architecture,build" % app_id, tok)
    if "data" not in subs:
        lines.append("could not list crash reports: %s" % json.dumps(subs)[:900])
    builds = {b["id"]: b.get("attributes", {}).get("version") for b in subs.get("included", []) if b.get("type") == "builds"}
    lines.append("crash reports on file: %s (showing the newest %d)" % ((subs.get("meta") or {}).get("paging", {}).get("total"), min(3, len(subs.get("data", [])))))
    for n, s in enumerate(subs.get("data", [])):
        a = s.get("attributes", {})
        b = ((s.get("relationships") or {}).get("build") or {}).get("data") or {}
        lines.append("")
        lines.append("=== report %d: sent %s, build %s, %s, iOS %s, running for %s ms" % (n + 1, a.get("createdDate"), builds.get(b.get("id")), a.get("deviceModel"), a.get("osVersion"), a.get("appUptimeInMilliseconds")))
        if n >= 3: continue
        log = get("/v1/betaFeedbackCrashSubmissions/%s/crashLog" % s["id"], tok)
        text = ((log.get("data") or {}).get("attributes") or {}).get("logText")
        if not text:
            lines.append("no crash log with this one: %s" % json.dumps(log)[:400]); continue
        open(os.path.join(raw_dir, "crash%d.txt" % (n + 1)), "w").write(text)
        part, app, uuid = parse(text)
        lines += part
        json.dump({"frames": app, "uuid": uuid}, open(os.path.join(raw_dir, "crash%d.json" % (n + 1)), "w"))
    open(os.path.join(out_dir, "feedback.txt"), "w").write("\n".join(lines) + "\n")
    print("\n".join(lines)[:3000])


def names(out_dir, raw_dir, binary):
    lines = []
    got = subprocess.run(["dwarfdump", "--uuid", binary], capture_output=True, text=True).stdout
    built = "".join(re.findall(r"UUID: ([0-9A-F-]+) \(arm64\)", got)).replace("-", "").lower()
    lines.append("rebuilt binary uuid: %s" % built)
    for n in (1, 2, 3):
        p = os.path.join(raw_dir, "crash%d.json" % n)
        if not os.path.exists(p): continue
        d = json.load(open(p))
        lines.append("")
        lines.append("=== report %d: the app's own frames by name (the rebuilt app is %s)" % (n, "the same binary as the one that crashed" if d["uuid"] == built else "NOT byte-identical to the one that crashed (uuid %s): names may be off" % d["uuid"]))
        if not d["frames"]: lines.append("  (none of the app's own code is on the crashed thread)"); continue
        base = d["frames"][0][0]
        r = subprocess.run(["atos", "-arch", "arm64", "-o", binary, "-l", hex(base)] + [hex(a) for _, a in d["frames"]], capture_output=True, text=True)
        for (b, a), s in zip(d["frames"], r.stdout.splitlines()):
            lines.append("  +0x%x  %s" % (a - b, s))
        if r.stderr.strip(): lines.append("  atos: " + r.stderr.strip()[:300])
    open(os.path.join(out_dir, "names.txt"), "w").write("\n".join(lines) + "\n")
    print("\n".join(lines)[:3000])


if __name__ == "__main__":
    if sys.argv[1] == "fetch": fetch(sys.argv[2], sys.argv[3])
    else: names(sys.argv[2], sys.argv[3], sys.argv[4])
