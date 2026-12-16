#!/usr/bin/env python3
"""UBM-4r3 Open-Meteo 取得専用 CLI（ネットワーク通信を行う唯一のファイル。UBM-3 の同名 CLI の隔離コピー）。

設計正本: discussion/notes/D-UBM-4r3-CIRCADIAN-GATE.md (r1.0 §1)。キャッシュは UBM-3 と共有（読取専用、既存 split の上書き拒否）。
- Archive は ERA5 Reanalysis（再解析値、直接観測値ではない）、live は Operational Analysis / Forecast Model。
- 実取得はユーザーの明示承認のもとでのみ実行する。--self-test は完全オフライン（urlopen を封鎖して検査）。
- URL ホワイトリスト: https://archive-api.open-meteo.com/v1/archive と https://api.open-meteo.com/v1/forecast のみ。
- キャッシュはリポジトリ外（既定 /Users/yamaguchimitsuyuki/.cache/ubm_3_weather）。書込みは .tmp -> os.replace の原子置換。
  1 都市あたり <city>.raw.json（API 応答の原バイト）・<city>.json（メタ＋量子化整数列）・<city>.json.sha256（最後に書く完了印）。
- 取得直後に UTC 連続 1h 刻み・長さ・欠測（null/NaN）・重複・単位を検査し、1 件でも違反なら例外で停止して何も書かない。
- 量子化は floor(x*scale+0.5) 固定。
- eval2024 は experiments/freeze-ubm-4r3-eval.txt（10 行）、dev2023 は experiments/freeze-ubm-4r3-dev.txt（9 行）が厳密照合を通るときだけ取得する（保守側の追加の錠）。
- phenomenal_claim = not_certified 固定。

使い方:
  python3 fetch_weather.py --split dev2023|eval2024|live [--cache-root DIR]
  python3 fetch_weather.py --self-test [--mock-cache-out DIR]
"""
import datetime
import hashlib
import json
import math
import os
import pathlib
import sys
import urllib.parse
import urllib.request

ARCHIVE_URL = "https://archive-api.open-meteo.com/v1/archive"
FORECAST_URL = "https://api.open-meteo.com/v1/forecast"
URL_WHITELIST = (ARCHIVE_URL, FORECAST_URL)
DEFAULT_CACHE_ROOT = "/Users/yamaguchimitsuyuki/.cache/ubm_3_weather"
REPO_ROOT = pathlib.Path(__file__).resolve().parents[2]

SCHEMA = "ubm-3/cache-1"
PHENOMENAL_CLAIM = "not_certified"
LICENSE = "CC-BY-4.0"
LICENSE_URL = "https://creativecommons.org/licenses/by/4.0/"
ATTRIBUTION = "Open-Meteo (ERA5 / national weather services)"
ROUNDING_RULE = "floor(x*scale+0.5)"

CITIES = (
    ("miami_beach", "Miami Beach, FL", 25.7907, -80.1300),
    ("tokyo", "Tokyo, JP", 35.6762, 139.6503),
    ("reykjavik", "Reykjavik, IS", 64.1466, -21.9426),
)
HOURLY_VARS = ("temperature_2m", "relative_humidity_2m", "precipitation",
               "surface_pressure", "shortwave_radiation", "weather_code")
EXPECTED_UNITS = {
    "time": "iso8601",
    "temperature_2m": "°C",
    "relative_humidity_2m": "%",
    "precipitation": "mm",
    "surface_pressure": "hPa",
    "shortwave_radiation": "W/m²",
    "weather_code": "wmo code",
}
# (量子化名, API 変数, 倍率)
QUANT = (
    ("T_d1", "temperature_2m", 10),
    ("RH", "relative_humidity_2m", 1),
    ("Prec_d1", "precipitation", 10),
    ("Pres_d1", "surface_pressure", 10),
    ("Rad", "shortwave_radiation", 1),
    ("weather_code", "weather_code", 1),
)
SPLITS = {
    "dev2023": {"start": "2022-12-29", "end": "2023-12-31", "hours": 8832, "url": ARCHIVE_URL,
                "data_kind": "ARCHIVE", "freeze": "experiments/freeze-ubm-4r3-dev.txt"},
    "eval2024": {"start": "2024-01-01", "end": "2024-12-31", "hours": 8784, "url": ARCHIVE_URL,
                 "data_kind": "ARCHIVE", "freeze": "experiments/freeze-ubm-4r3-eval.txt"},
    "live": {"start": None, "end": None, "hours": 744, "url": FORECAST_URL,
             "data_kind": "LIVE", "freeze": None},
}
TIME_FMT = "%Y-%m-%dT%H:%M"


class FetchError(Exception):
    pass


# ------------------------------------------------------------------ URL ホワイトリスト
def validate_url(url):
    """完全一致のホワイトリスト検査（スキーム・ホスト・パス・userinfo・port・fragment）。違反は FetchError。"""
    if not isinstance(url, str):
        raise FetchError("url must be str")
    parts = urllib.parse.urlsplit(url)
    base = "%s://%s%s" % (parts.scheme, parts.netloc, parts.path)
    if parts.scheme != "https":
        raise FetchError("scheme not https: %r" % url)
    if parts.username is not None or parts.password is not None or "@" in parts.netloc:
        raise FetchError("userinfo not allowed: %r" % url)
    if parts.port is not None:
        raise FetchError("explicit port not allowed: %r" % url)
    if parts.fragment:
        raise FetchError("fragment not allowed: %r" % url)
    if base not in URL_WHITELIST:
        raise FetchError("url not in whitelist: %r" % url)
    return True


def build_url(split, lat, lon):
    spec = SPLITS[split]
    params = [("latitude", "%.4f" % lat), ("longitude", "%.4f" % lon)]
    if split == "live":
        params += [("past_days", "30"), ("forecast_days", "1")]
    else:
        params += [("start_date", spec["start"]), ("end_date", spec["end"])]
    params += [("hourly", ",".join(HOURLY_VARS)), ("timezone", "UTC"),
               ("temperature_unit", "celsius"), ("precipitation_unit", "mm")]
    url = spec["url"] + "?" + urllib.parse.urlencode(params, safe=",")
    validate_url(url)
    return url


# ------------------------------------------------------------------ 量子化・検査
def quantize(v, scale):
    if v is None or isinstance(v, bool) or not isinstance(v, (int, float)):
        raise FetchError("missing or non-numeric value: %r" % (v,))
    fv = float(v)
    if not math.isfinite(fv):
        raise FetchError("non-finite value: %r" % (v,))
    return int(math.floor(fv * float(scale) + 0.5))


def _parse_time(s):
    return datetime.datetime.strptime(s, TIME_FMT).replace(tzinfo=datetime.timezone.utc)


def validate_response(obj, split):
    """UTC 連続 1h 刻み・長さ・欠測・重複・単位・値域を厳密検査し、(start_dt, n) を返す。"""
    spec = SPLITS[split]
    if not isinstance(obj, dict):
        raise FetchError("response is not an object")
    if obj.get("utc_offset_seconds") != 0:
        raise FetchError("utc_offset_seconds != 0")
    if obj.get("timezone") not in ("GMT", "UTC"):
        raise FetchError("timezone not UTC/GMT: %r" % obj.get("timezone"))
    units = obj.get("hourly_units")
    if not isinstance(units, dict):
        raise FetchError("hourly_units missing")
    for k, u in EXPECTED_UNITS.items():
        if units.get(k) != u:
            raise FetchError("unit mismatch for %s: %r != %r" % (k, units.get(k), u))
    hourly = obj.get("hourly")
    if not isinstance(hourly, dict):
        raise FetchError("hourly missing")
    times = hourly.get("time")
    if not isinstance(times, list):
        raise FetchError("hourly.time missing")
    n = len(times)
    if n != spec["hours"]:
        raise FetchError("length %d != expected %d" % (n, spec["hours"]))
    t0 = _parse_time(times[0])
    if spec["start"] is not None:
        exp0 = _parse_time(spec["start"] + "T00:00")
        if t0 != exp0:
            raise FetchError("start %s != expected %s" % (times[0], spec["start"]))
    one_h = datetime.timedelta(hours=1)
    seen = set()
    for i, ts in enumerate(times):
        if not isinstance(ts, str):
            raise FetchError("time[%d] not a string" % i)
        if ts in seen:
            raise FetchError("duplicate time %s" % ts)
        seen.add(ts)
        if _parse_time(ts) != t0 + i * one_h:
            raise FetchError("non-contiguous time at index %d: %s" % (i, ts))
    if spec["end"] is not None:
        if times[-1] != spec["end"] + "T23:00":
            raise FetchError("end %s != expected %sT23:00" % (times[-1], spec["end"]))
    for var in HOURLY_VARS:
        arr = hourly.get(var)
        if not isinstance(arr, list) or len(arr) != n:
            raise FetchError("variable %s missing or wrong length" % var)
        for i, v in enumerate(arr):
            if v is None or isinstance(v, bool) or not isinstance(v, (int, float)) or not math.isfinite(float(v)):
                raise FetchError("missing/NaN value in %s at index %d" % (var, i))
    for i in range(n):
        rh = float(hourly["relative_humidity_2m"][i])
        if rh < 0.0 or rh > 100.0:
            raise FetchError("relative_humidity_2m out of range at %d" % i)
        if float(hourly["precipitation"][i]) < 0.0:
            raise FetchError("negative precipitation at %d" % i)
        if float(hourly["shortwave_radiation"][i]) < 0.0:
            raise FetchError("negative shortwave_radiation at %d" % i)
    return t0, n


def quantize_all(obj):
    hourly = obj["hourly"]
    return {qn: [quantize(v, sc) for v in hourly[var]] for (qn, var, sc) in QUANT}


def sha256_hex(b):
    return hashlib.sha256(b).hexdigest()


def build_records(raw_bytes, split, city, fetched_at, url, mock):
    """原バイトから (meta_json_bytes) を作る。検査違反は FetchError（何も書かない）。"""
    key, name, lat, lon = city
    try:
        obj = json.loads(raw_bytes.decode("utf-8"))
    except ValueError as ex:
        raise FetchError("invalid JSON: %s" % ex)
    t0, n = validate_response(obj, split)
    q = quantize_all(obj)
    t_end = t0 + datetime.timedelta(hours=n - 1)
    observed_until = ""
    if split == "live":
        observed_until = fetched_at.replace(minute=0, second=0, microsecond=0).strftime(TIME_FMT)
    meta = {
        "schema": SCHEMA,
        "split": split,
        "data_kind": SPLITS[split]["data_kind"],
        "mock": bool(mock),
        "city_key": key,
        "city_name": name,
        "lat": lat,
        "lon": lon,
        "source_url": url,
        "model": ("best_match (archive-api: ERA5 reanalysis family)" if split != "live"
                  else "best_match (forecast-api: national weather services)"),
        "units": obj["hourly_units"],
        "rounding_rule": ROUNDING_RULE,
        "scales": {qn: sc for (qn, _, sc) in QUANT},
        "license": LICENSE,
        "license_url": LICENSE_URL,
        "attribution": ATTRIBUTION,
        "fetched_at_utc": fetched_at.strftime("%Y-%m-%dT%H:%M:%SZ"),
        "observed_until_utc": observed_until,
        "start_utc": t0.strftime(TIME_FMT),
        "end_utc": t_end.strftime(TIME_FMT),
        "n_hours": n,
        "raw_file": key + ".raw.json",
        "raw_sha256": sha256_hex(raw_bytes),
        "phenomenal_claim": PHENOMENAL_CLAIM,
    }
    doc = {"meta": meta, "quantized": q}
    return json.dumps(doc, ensure_ascii=False, sort_keys=True, separators=(",", ":")).encode("utf-8")


def write_atomic(path, data):
    path = pathlib.Path(path)
    tmp = path.with_name(path.name + ".tmp")
    with open(tmp, "wb") as f:
        f.write(data)
        f.flush()
        os.fsync(f.fileno())
    os.replace(tmp, path)


def _city_paths(split_dir, key):
    d = pathlib.Path(split_dir)
    return (d / (key + ".raw.json"), d / (key + ".json"), d / (key + ".json.sha256"))


def _refuse_if_any_exists(split_dir, key, split):
    """アーカイブは raw.json・json・.sha256 のいずれか 1 つでも在れば上書きを拒否する（.sha256 欠落時も）。"""
    for q in _city_paths(split_dir, key):
        if q.exists() or q.is_symlink():
            raise FetchError("cache file already exists for %s/%s (%s); refusing to overwrite" % (split, key, q.name))


def write_city_cache(split_dir, city, raw_bytes, meta_bytes, split=None):
    key = city[0]
    split_dir = pathlib.Path(split_dir)
    if split in ARCHIVE_SPLITS:
        _refuse_if_any_exists(split_dir, key, split)
    split_dir.mkdir(parents=True, exist_ok=True)
    write_atomic(split_dir / (key + ".raw.json"), raw_bytes)
    write_atomic(split_dir / (key + ".json"), meta_bytes)
    write_atomic(split_dir / (key + ".json.sha256"), (sha256_hex(meta_bytes) + "\n").encode("ascii"))


# ------------------------------------------------------------------ 実取得（--self-test では呼ばない）
class WhitelistRedirectHandler(urllib.request.HTTPRedirectHandler):
    """リダイレクト先を接続前にホワイトリストで検査し、許可外なら FetchError で止める。"""
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        validate_url(newurl)
        return super().redirect_request(req, fp, code, msg, headers, newurl)


def http_get(url):
    validate_url(url)
    req = urllib.request.Request(url, headers={"User-Agent": "ubm-4r3-fetch/1 (research, non-commercial)"})
    opener = urllib.request.build_opener(WhitelistRedirectHandler)
    with opener.open(req, timeout=120) as resp:
        validate_url(resp.geturl())  # リダイレクト先も同じホワイトリストで検査
        if resp.status != 200:
            raise FetchError("HTTP status %d" % resp.status)
        return resp.read()


OUT_REL = "experiments/ubm_4r3_circadian_gate/out"
WEIGHTS_REL = OUT_REL + "/dev_eval_weights.json"
DEV_STAMP_REL = OUT_REL + "/dev_pass.stamp"
EVAL_STARTED_REL = OUT_REL + "/eval_started.stamp"
EVAL_REPORT_REL = OUT_REL + "/eval_report.txt"
DEV_PASS_VERDICTS = ("DEV_FULL_PASS", "DEV_L1_ONLY_PASS")
EVAL_FINAL_VERDICTS = ("EVAL_FULL_PASS", "EVAL_L1_ONLY_PASS", "EVAL_FAIL")


def _read_freeze_map(path):
    """検証済みの凍結ファイルから {対象: sha256} を作る。"""
    lines = pathlib.Path(path).read_bytes().decode("utf-8")[:-1].split("\n")
    return {ln[66:]: ln[:64] for ln in lines}


def _read_stamp(path):
    d = {}
    for ln in pathlib.Path(path).read_bytes().decode("utf-8").splitlines():
        if "=" in ln:
            k, v = ln.split("=", 1)
            d[k] = v
    return d


def _check_freeze_gate(split, repo_root=REPO_ROOT):
    """取得前のハードゲート（違反は FetchError、HTTP 呼び出しの前に止める）。
    dev2023: dev 凍結 9 行。eval2024: dev 9 行 + eval 10 行 + 先頭 9 の SHA 一致 + dev_pass.stamp。
    live: eval2024 の確定（eval_started.stamp と eval_report.txt の確定 EVAL verdict 行）。"""
    root = pathlib.Path(repo_root)
    if split == "live":
        for rel in (EVAL_STARTED_REL, EVAL_REPORT_REL):
            if not (root / rel).is_file():
                raise FetchError("live requires %s (eval2024 not finalized); refusing to fetch" % rel)
        try:
            rep = (root / EVAL_REPORT_REL).read_bytes().decode("utf-8")
        except (OSError, UnicodeDecodeError) as ex:
            raise FetchError("%s unreadable: %s" % (EVAL_REPORT_REL, ex))
        vlines = [ln for ln in rep.splitlines() if ln.startswith("EVAL verdict:")]
        if not vlines:
            raise FetchError("live requires 'EVAL verdict:' line in %s; refusing to fetch" % EVAL_REPORT_REL)
        if not any(("→ %s " % v) in (ln + " ") for ln in vlines for v in EVAL_FINAL_VERDICTS):
            raise FetchError("live requires finalized EVAL verdict in %s; refusing to fetch" % EVAL_REPORT_REL)
        return
    if split not in ARCHIVE_SPLITS:
        raise FetchError("unknown split %r" % split)
    dev_rel = SPLITS["dev2023"]["freeze"]
    dev_p = root / dev_rel
    if not dev_p.is_file():
        raise FetchError("%s requires %s (freeze not done); refusing to fetch" % (split, dev_rel))
    verify_freeze_file(dev_p, FREEZE_TARGETS["dev2023"], root)
    if split == "dev2023":
        return
    ev_rel = SPLITS["eval2024"]["freeze"]
    ev_p = root / ev_rel
    if not ev_p.is_file():
        raise FetchError("eval2024 requires %s (freeze not done); refusing to fetch" % ev_rel)
    verify_freeze_file(ev_p, FREEZE_TARGETS["eval2024"], root)
    dmap, emap = _read_freeze_map(dev_p), _read_freeze_map(ev_p)
    for t in FREEZE_TARGETS_DEV:
        if dmap[t] != emap[t]:
            raise FetchError("freeze-dev / freeze-eval sha256 disagree for %s; refusing to fetch" % t)
    st_p = root / DEV_STAMP_REL
    if not st_p.is_file():
        raise FetchError("eval2024 requires %s; refusing to fetch" % DEV_STAMP_REL)
    try:
        st = _read_stamp(st_p)
    except (OSError, UnicodeDecodeError) as ex:
        raise FetchError("%s unreadable: %s" % (DEV_STAMP_REL, ex))
    if st.get("verdict", "") not in DEV_PASS_VERDICTS:
        raise FetchError("dev_pass.stamp verdict %r not a DEV pass; refusing to fetch" % st.get("verdict"))
    if st.get("freeze_sha256", "") != sha256_hex(dev_p.read_bytes()):
        raise FetchError("dev_pass.stamp freeze_sha256 != sha256(%s); refusing to fetch" % dev_rel)
    w_p = root / WEIGHTS_REL
    if not w_p.is_file():
        raise FetchError("eval2024 requires %s; refusing to fetch" % WEIGHTS_REL)
    wsha = sha256_hex(w_p.read_bytes())
    if st.get("weights_sha256", "") != wsha or emap[WEIGHTS_REL] != wsha:
        raise FetchError("dev_pass.stamp weights_sha256 / freeze-eval weights line mismatch; refusing to fetch")


FREEZE_TARGETS_DEV = (
    "discussion/notes/D-UBM-4r3-CIRCADIAN-GATE.md",
    "experiments/ubm_4r3_circadian_gate/ubm_4r3_predictions.toml",
    "experiments/ubm_4r3_circadian_gate/fetch_weather.py",
    "experiments/ubm_4r3_circadian_gate/ubm_4r3_core.jl",
    "experiments/ubm_4r3_circadian_gate/ubm_4r3_engine.jl",
    "experiments/ubm_4r3_circadian_gate/ubm_4r3_translator.jl",
    "experiments/ubm_4r3_circadian_gate/ubm_4r3_server.jl",
    "experiments/ubm_4r3_circadian_gate/run_ubm_4r3.jl",
    "experiments/ubm_4r3_circadian_gate/ui/index.html",
)
FREEZE_TARGETS = {
    "dev2023": FREEZE_TARGETS_DEV,
    "eval2024": FREEZE_TARGETS_DEV + (WEIGHTS_REL,),
}
ARCHIVE_SPLITS = ("dev2023", "eval2024")


def verify_freeze_file(freeze_path, targets, root):
    """凍結ファイルの厳密照合: 行数・空行禁止・重複禁止・対象集合の完全一致・全ファイルの SHA-256 完全一致。"""
    rel = str(freeze_path)
    try:
        text = pathlib.Path(freeze_path).read_bytes().decode("utf-8")
    except (OSError, UnicodeDecodeError) as ex:
        raise FetchError("%s unreadable: %s" % (rel, ex))
    if not text.endswith("\n"):
        raise FetchError("%s must end with newline" % rel)
    lines = text[:-1].split("\n")
    if len(lines) != len(targets):
        raise FetchError("%s has %d lines, expected %d" % (rel, len(lines), len(targets)))
    seen = {}
    for ln in lines:
        if ln.strip() == "":
            raise FetchError("%s has blank line" % rel)
        if len(ln) < 67 or ln[64:66] != "  " or any(ch not in "0123456789abcdef" for ch in ln[:64]):
            raise FetchError("%s malformed line: %r" % (rel, ln))
        path = ln[66:]
        if path in seen:
            raise FetchError("%s duplicate target: %s" % (rel, path))
        seen[path] = ln[:64]
    if set(seen) != set(targets):
        raise FetchError("%s target set mismatch: missing=%r extra=%r"
                         % (rel, sorted(set(targets) - set(seen)), sorted(set(seen) - set(targets))))
    for path, want in seen.items():
        fp = pathlib.Path(root) / path
        if not fp.is_file():
            raise FetchError("%s target missing on disk: %s" % (rel, path))
        got = sha256_hex(fp.read_bytes())
        if got != want:
            raise FetchError("%s sha256 mismatch for %s" % (rel, path))
    return True


def fetch_split_precheck(split_dir, split):
    if split in ARCHIVE_SPLITS:
        for city in CITIES:
            _refuse_if_any_exists(split_dir, city[0], split)


def fetch_split(split, cache_root, repo_root=REPO_ROOT, http_get_fn=http_get):
    _check_freeze_gate(split, repo_root)
    split_dir = pathlib.Path(cache_root) / split
    fetch_split_precheck(split_dir, split)
    staged = []
    for city in CITIES:
        url = build_url(split, city[2], city[3])
        fetched_at = datetime.datetime.now(datetime.timezone.utc)
        raw = http_get_fn(url)
        meta_bytes = build_records(raw, split, city, fetched_at, url, mock=False)
        staged.append((city, raw, meta_bytes))
        print("[fetch] %s/%s OK raw_sha256=%s" % (split, city[0], sha256_hex(raw)))
    # 3 都市すべて検査通過後にだけ書く
    for city, raw, meta_bytes in staged:
        write_city_cache(split_dir, city, raw, meta_bytes, split=split)
    print("[fetch] wrote %d cities to %s (license %s, attribution: %s)" % (len(staged), split_dir, LICENSE, ATTRIBUTION))


# ------------------------------------------------------------------ 自己試験（完全オフライン）
class _LCG:
    def __init__(self, seed):
        self.s = seed & 0xFFFFFFFFFFFFFFFF

    def next(self):
        self.s = (self.s * 6364136223846793005 + 1442695040888963407) & 0xFFFFFFFFFFFFFFFF
        return (self.s >> 33) / float(1 << 31)


def mock_response(split, city_idx, start=None, hours=None):
    """決定論の模擬 Open-Meteo 応答（dict）。実気象ではない。"""
    spec = SPLITS[split]
    n = hours if hours is not None else spec["hours"]
    if start is None:
        start = spec["start"] or "2026-11-13"
    t0 = _parse_time(start + "T00:00")
    rng = _LCG(1000003 * (city_idx + 1) + n)
    base_t = (26.0, 16.0, 4.0)[city_idx]
    amp_season = (3.0, 9.0, 6.0)[city_idx]
    rain_p = (0.10, 0.08, 0.14)[city_idx]
    times, T, RH, P, PR, RAD, WC = [], [], [], [], [], [], []
    pres = 1013.0
    raining = 0
    for i in range(n):
        ts = t0 + datetime.timedelta(hours=i)
        times.append(ts.strftime(TIME_FMT))
        doy = ts.timetuple().tm_yday
        hr = ts.hour
        season = math.sin(2.0 * math.pi * (doy - 110) / 365.0)
        diurnal = math.sin(2.0 * math.pi * (hr - 9) / 24.0)
        if raining > 0:
            raining -= 1
        elif rng.next() < rain_p / 6.0:
            raining = 1 + int(rng.next() * 10)
        t = base_t + amp_season * season + 4.0 * diurnal + 2.0 * (rng.next() - 0.5)
        T.append(round(t, 1))
        rh = 60.0 + 25.0 * (1 if raining else 0) - 12.0 * diurnal + 10.0 * (rng.next() - 0.5)
        RH.append(int(max(0, min(100, round(rh)))))
        P.append(round(rng.next() * 6.0, 1) if raining else 0.0)
        pres += (rng.next() - 0.5) * 1.2 - (0.4 if raining else -0.05) + (1013.0 - pres) * 0.02
        PR.append(round(pres, 1))
        sun = max(0.0, math.sin(2.0 * math.pi * (hr - 6) / 24.0))
        rad = 850.0 * sun * (0.3 if raining else 1.0) * (0.75 + 0.25 * season)
        RAD.append(float(max(0, int(rad))))
        WC.append(61 if raining else (0 if sun > 0.2 else 1))
    return {
        "latitude": CITIES[city_idx][2], "longitude": CITIES[city_idx][3],
        "generationtime_ms": 0.1, "utc_offset_seconds": 0, "timezone": "GMT",
        "timezone_abbreviation": "GMT", "elevation": 1.0,
        "hourly_units": dict(EXPECTED_UNITS),
        "hourly": {"time": times, "temperature_2m": T, "relative_humidity_2m": RH, "precipitation": P,
                   "surface_pressure": PR, "shortwave_radiation": RAD, "weather_code": WC},
    }


def _expect_fail(fn, label, failures):
    try:
        fn()
    except FetchError:
        return
    failures.append("expected rejection not raised: " + label)


def self_test(mock_out=None):
    failures = []

    def _blocked(*a, **k):
        raise RuntimeError("network access attempted during self-test")
    urllib.request.urlopen = _blocked  # 自己試験中のネットワーク封鎖

    # 1. URL ホワイトリスト
    for split in SPLITS:
        for c in CITIES:
            try:
                build_url(split, c[2], c[3])
            except FetchError as ex:
                failures.append("valid url rejected: %s" % ex)
    bad_urls = [
        "http://archive-api.open-meteo.com/v1/archive?x=1",
        "https://archive-api.open-meteo.com.evil.example/v1/archive",
        "https://evil.example/v1/archive",
        "https://archive-api.open-meteo.com/v1/archive/../forecast",
        "https://user@archive-api.open-meteo.com/v1/archive",
        "https://archive-api.open-meteo.com:8443/v1/archive",
        "https://api.open-meteo.com/v1/forecast#frag",
        "https://customer-api.open-meteo.com/v1/forecast",
        "ftp://api.open-meteo.com/v1/forecast",
    ]
    for u in bad_urls:
        _expect_fail(lambda u=u: validate_url(u), "bad url " + u, failures)

    # 2. 丸め規則
    for v, sc, exp in ((25.3, 10, 253), (-0.05, 10, 0), (-1.25, 10, -12), (0.0, 10, 0),
                       (1013.2, 10, 10132), (78, 1, 78), (345.0, 1, 345), (-12.36, 10, -124)):
        got = quantize(v, sc)
        if got != exp:
            failures.append("quantize(%r,%r)=%r != %r" % (v, sc, got, exp))

    # 3. 模擬応答の検査通過と再量子化ビット一致（原バイト経由）
    fixed_now = datetime.datetime(2026, 12, 14, 9, 37, 0, tzinfo=datetime.timezone.utc)
    for split in ("dev2023", "eval2024", "live"):  # UBM-4r3: eval2024 の模擬も書く（Julia 側の窓 1 助走連結試験用、実取得なし）
        for ci, c in enumerate(CITIES):
            obj = mock_response(split, ci)
            raw = json.dumps(obj, ensure_ascii=False).encode("utf-8")
            try:
                meta_bytes = build_records(raw, split, c, fixed_now, build_url(split, c[2], c[3]), mock=True)
            except FetchError as ex:
                failures.append("mock %s/%s rejected: %s" % (split, c[0], ex))
                continue
            doc = json.loads(meta_bytes.decode("utf-8"))
            q2 = quantize_all(json.loads(raw.decode("utf-8")))
            if q2 != doc["quantized"]:
                failures.append("requantize mismatch %s/%s" % (split, c[0]))
            if doc["meta"]["raw_sha256"] != sha256_hex(raw):
                failures.append("raw_sha256 mismatch %s/%s" % (split, c[0]))
            if mock_out is not None:
                write_city_cache(pathlib.Path(mock_out) / split, c, raw, meta_bytes)

    # 4. 欠測・NaN・重複・欠落・単位・長さ・時差の拒否
    def mutated(fn):
        o = mock_response("dev2023", 0)
        fn(o)
        return json.dumps(o, ensure_ascii=False, allow_nan=True).encode("utf-8")

    def try_build(raw):
        return lambda: build_records(raw, "dev2023", CITIES[0], fixed_now, build_url("dev2023", 0, 0), mock=True)

    def m_null(o): o["hourly"]["temperature_2m"][100] = None
    def m_nan(o): o["hourly"]["precipitation"][200] = float("nan")
    def m_dup(o): o["hourly"]["time"][50] = o["hourly"]["time"][49]
    def m_gap(o): o["hourly"]["time"][60] = "2023-01-05T07:30"
    def m_unit(o): o["hourly_units"]["temperature_2m"] = "°F"
    def m_short(o):
        for k in o["hourly"]:
            o["hourly"][k] = o["hourly"][k][:-1]
    def m_off(o): o["utc_offset_seconds"] = 3600
    def m_rh(o): o["hourly"]["relative_humidity_2m"][10] = 101
    def m_bool(o): o["hourly"]["weather_code"][5] = True
    for nm, fn in (("null", m_null), ("nan", m_nan), ("dup", m_dup), ("gap", m_gap), ("unit", m_unit),
                   ("short", m_short), ("utc_offset", m_off), ("rh_range", m_rh), ("bool", m_bool)):
        _expect_fail(try_build(mutated(fn)), "mutation " + nm, failures)

    # 4b. 凍結ファイルの厳密照合（一時ディレクトリ内の偽の対象で検査）
    import tempfile
    with tempfile.TemporaryDirectory() as td:
        root = pathlib.Path(td)
        tg = ("a/x.txt", "a/y.txt", "b/z.txt")
        for i, t in enumerate(tg):
            (root / t).parent.mkdir(parents=True, exist_ok=True)
            (root / t).write_bytes(("content %d\n" % i).encode())
        good = ["%s  %s" % (sha256_hex((root / t).read_bytes()), t) for t in tg]
        fz = root / "freeze.txt"

        def wr(ls, tail="\n"):
            fz.write_bytes(("\n".join(ls) + tail).encode())
        wr(good)
        try:
            verify_freeze_file(fz, tg, root)
        except FetchError as ex:
            failures.append("valid freeze rejected: %s" % ex)
        bad_cases = {
            "fake_one_line": [good[0]],
            "fake_line_extra": good + ["0" * 64 + "  a/x.txt"],
            "missing_target": good[:2],
            "blank_line": good[:2] + [""] + good[2:],
            "duplicate": good[:2] + [good[1]],
            "wrong_target": good[:2] + [good[2][:66] + "b/other.txt"],
            "sha_mismatch": good[:2] + ["f" * 64 + "  " + tg[2]],
            "bad_hex": good[:2] + ["Z" * 64 + "  " + tg[2]],
        }
        for nm, ls in bad_cases.items():
            wr(ls)
            _expect_fail(lambda: verify_freeze_file(fz, tg, root), "freeze " + nm, failures)
        wr(good, tail="")
        _expect_fail(lambda: verify_freeze_file(fz, tg, root), "freeze no_trailing_newline", failures)
        wr(good)
        (root / tg[1]).write_bytes(b"tampered\n")
        _expect_fail(lambda: verify_freeze_file(fz, tg, root), "freeze file_tampered", failures)
        if len(FREEZE_TARGETS["dev2023"]) != 9 or len(FREEZE_TARGETS["eval2024"]) != 10:
            failures.append("freeze target counts not 9/10")

    # 4c. 許可外リダイレクトの接続前拒否（ハンドラ単体、通信なし）
    h = WhitelistRedirectHandler()
    req0 = urllib.request.Request(ARCHIVE_URL + "?latitude=0")
    for nu in ("https://evil.example/v1/archive", "http://archive-api.open-meteo.com/v1/archive",
               "https://archive-api.open-meteo.com/v1/other"):
        _expect_fail(lambda nu=nu: h.redirect_request(req0, None, 302, "Found", {}, nu), "redirect " + nu, failures)
    try:
        r2 = h.redirect_request(req0, None, 302, "Found", {}, FORECAST_URL + "?x=1")
        if r2 is None or r2.full_url != FORECAST_URL + "?x=1":
            failures.append("whitelisted redirect not built")
    except FetchError as ex:
        failures.append("whitelisted redirect rejected: %s" % ex)

    # 4d. アーカイブ非上書き（.sha256 欠落でも raw.json か json が残っていれば拒否）
    with tempfile.TemporaryDirectory() as td:
        c0 = CITIES[0]
        for leftover in (".raw.json", ".json", ".json.sha256"):
            d = pathlib.Path(td) / leftover.strip(".").replace(".", "_") / "dev2023"
            d.mkdir(parents=True)
            (d / (c0[0] + leftover)).write_bytes(b"old")
            _expect_fail(lambda d=d: write_city_cache(d, c0, b"new", b"new", split="dev2023"),
                         "overwrite with leftover " + leftover, failures)
            _expect_fail(lambda d=d: fetch_split_precheck(d, "dev2023"), "precheck leftover " + leftover, failures)
            if (d / (c0[0] + leftover)).read_bytes() != b"old":
                failures.append("leftover modified " + leftover)

    # 4e. 取得前ハードゲート（eval2024 / live）: 偽の repo_root で陰性・陽性、HTTP 呼び出し 0 回を数える
    def _build_gate_root(rt, dev_verdict="DEV_FULL_PASS", stamp=True, weights_bad=False, freeze_disagree=False,
                         eval_started=True, eval_report=True, verdict_line=True):
        for i, t in enumerate(FREEZE_TARGETS["eval2024"]):
            (rt / t).parent.mkdir(parents=True, exist_ok=True)
            (rt / t).write_bytes(("gate target %d\n" % i).encode())
        dev_lines = ["%s  %s" % (sha256_hex((rt / t).read_bytes()), t) for t in FREEZE_TARGETS_DEV]
        (rt / SPLITS["dev2023"]["freeze"]).write_bytes(("\n".join(dev_lines) + "\n").encode())
        ev_lines = list(dev_lines) + ["%s  %s" % (sha256_hex((rt / WEIGHTS_REL).read_bytes()), WEIGHTS_REL)]
        if freeze_disagree:
            # dev 凍結の後で対象を改変し eval 凍結だけ新しい SHA で書く（dev と eval の SHA 齟齬）。
            # 両凍結が disk と一致すれば SHA は一致するので、齟齬はここでは dev 凍結の照合で先に止まる。
            t0 = FREEZE_TARGETS_DEV[0]
            (rt / t0).write_bytes(b"changed after dev freeze\n")
            ev_lines[0] = "%s  %s" % (sha256_hex((rt / t0).read_bytes()), t0)
        (rt / SPLITS["eval2024"]["freeze"]).write_bytes(("\n".join(ev_lines) + "\n").encode())
        fsha = sha256_hex((rt / SPLITS["dev2023"]["freeze"]).read_bytes())
        wsha = "0" * 64 if weights_bad else sha256_hex((rt / WEIGHTS_REL).read_bytes())
        if stamp:
            (rt / DEV_STAMP_REL).write_bytes(("verdict=%s\nfreeze_sha256=%s\nweights_sha256=%s\nphenomenal_claim=not_certified\n"
                                              % (dev_verdict, fsha, wsha)).encode())
        if eval_started:
            (rt / EVAL_STARTED_REL).write_bytes(b"started_utc=2026-12-14T00:00:00\n")
        if eval_report:
            body = "W1: ...\n"
            if verdict_line:
                body += "EVAL verdict: W1=PASS W2-L1=FAIL W2-L2=FAIL (independent) W3=PASS W4=PASS → EVAL_FAIL (no re-tuning; report as is)\n"
            (rt / EVAL_REPORT_REL).write_bytes(body.encode())

    http_calls = [0]

    def _counting_http(url):
        http_calls[0] += 1
        raise RuntimeError("http must not be called in gate tests")

    gate_neg = (
        ("eval2024", "no_dev_pass_stamp", dict(stamp=False)),
        ("eval2024", "verdict_DEV_FAIL", dict(dev_verdict="DEV_FAIL")),
        ("eval2024", "weights_sha_mismatch", dict(weights_bad=True)),
        ("eval2024", "freeze_dev_eval_disagree", dict(freeze_disagree=True)),
        ("live", "no_eval_report", dict(eval_report=False)),
        ("live", "no_eval_started", dict(eval_started=False)),
        ("live", "no_eval_verdict_line", dict(verdict_line=False)),
    )
    for sp, nm, kw in gate_neg:
        with tempfile.TemporaryDirectory() as td, tempfile.TemporaryDirectory() as cd:
            rt = pathlib.Path(td)
            _build_gate_root(rt, **kw)
            before = http_calls[0]
            _expect_fail(lambda sp=sp, rt=rt, cd=cd: fetch_split(sp, cd, repo_root=rt, http_get_fn=_counting_http),
                         "gate %s %s" % (sp, nm), failures)
            if http_calls[0] != before:
                failures.append("gate %s %s: http called %d times" % (sp, nm, http_calls[0] - before))
            if any(pathlib.Path(cd).rglob("*")):
                failures.append("gate %s %s: cache written" % (sp, nm))
    with tempfile.TemporaryDirectory() as td:
        rt = pathlib.Path(td)
        _build_gate_root(rt)
        for sp in ("eval2024", "live"):
            try:
                _check_freeze_gate(sp, rt)
            except FetchError as ex:
                failures.append("gate %s valid mock rejected: %s" % (sp, ex))
    if http_calls[0] != 0:
        failures.append("gate tests http calls total %d != 0" % http_calls[0])

    # 5. 原子書込み（.tmp が残らない）
    if mock_out is not None:
        leftovers = [p.name for p in pathlib.Path(mock_out).rglob("*.tmp")]
        if leftovers:
            failures.append("tmp leftovers: %r" % leftovers)

    if failures:
        for f in failures:
            print("[self-test] FAIL " + f)
        print("SELF_TEST_FAIL (%d)" % len(failures))
        return 1
    print("[self-test] url_whitelist=OK redirect_prereject=OK freeze_strict=OK fetch_gate_eval_live=OK(neg=7,http_calls=0) no_overwrite=OK rounding=OK requantize_bitmatch=OK reject_missing_nan_dup_gap_unit_len=OK atomic=%s"
          % ("OK" if mock_out is not None else "SKIPPED(no --mock-cache-out)"))
    print("SELF_TEST_PASS")
    return 0


def main(argv):
    split = None
    cache_root = DEFAULT_CACHE_ROOT
    do_self_test = False
    mock_out = None
    i = 0
    while i < len(argv):
        a = argv[i]
        if a == "--split" and i + 1 < len(argv):
            split = argv[i + 1]; i += 2
        elif a == "--cache-root" and i + 1 < len(argv):
            cache_root = argv[i + 1]; i += 2
        elif a == "--self-test":
            do_self_test = True; i += 1
        elif a == "--mock-cache-out" and i + 1 < len(argv):
            mock_out = argv[i + 1]; i += 2
        else:
            print("unknown argument: %s" % a, file=sys.stderr)
            return 2
    if do_self_test:
        return self_test(mock_out)
    if split not in SPLITS:
        print("--split must be one of dev2023 | eval2024 | live", file=sys.stderr)
        return 2
    try:
        fetch_split(split, cache_root)
    except FetchError as ex:
        print("[fetch] ABORT (nothing written): %s" % ex, file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
