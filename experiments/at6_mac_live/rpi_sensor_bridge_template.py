#!/usr/bin/env python3
"""Stage AT6 Phase B: Raspberry Pi センサ・ブリッジのテンプレート（Python3 標準ライブラリのみ）。

2 <= M <= 16, 2 <= d_m <= 64（1 リクエストの JSON 本文 <= 16 KiB）のセンサを read_sensors() の 1 箇所だけ差し替えれば、
at6_mac_server.jl の POST /api/step_multi へ既定 1 Hz（凍結コアの常駐スケール）で送れる。

  python3 rpi_sensor_bridge_template.py --dry-run --steps 5
  python3 rpi_sensor_bridge_template.py --url http://127.0.0.1:8769 --steps 20

接続先は 127.0.0.1 / localhost だけ（サーバも 127.0.0.1 にしか結ばない）。CSRF トークンは同じマシンの
GET / の HTML に埋め込まれた <meta name="at6-csrf"> から読む（ブラウザの CSRF 保護はそのまま）。
コアの project_to_core_input 自体は任意の M >= 2, d_m >= 2 を受け取るが、ローカル HTTP ブリッジでは DoS 防止のため
上記上限を課す。環境プロキシは使わず、HTTP リダイレクトはすべて拒む。
先頭 2 モダリティだけがコアに渡り、3 番目以降はコアが読まない（project_to_core_input の契約）。
phenomenal_claim = :not_certified。
"""
import argparse
import json
import math
import re
import time
import urllib.error
import urllib.parse
import urllib.request

MAX_M, MAX_D = 16, 64
MAX_BODY = 16 * 1024


class WakeQuantizer:
    """各モダリティの強度から 2-bit の wake (0..3) を因果に作る（適応ベースライン、判定の後で更新）。"""

    def __init__(self, init=0.01):
        self.base = init

    def __call__(self, level):
        ratio = level / (self.base + 1e-4)
        wake = 3 if ratio > 4.0 else 2 if ratio > 2.2 else 1 if ratio > 1.4 else 0
        self.base += (0.005 if wake >= 2 else 0.03) * (level - self.base)
        return wake


# ---------------------------------------------------------------------------
# ここだけを差し替える: 実機のセンサを読み、(wake_vec, feats_vec, valid_vec) を返す。
#   feats_vec: M 個のリスト、各 d_m >= 2 個の有限な実数（例: I2C 光センサ、超音波距離、IMU、マイク RMS）
#   wake_vec : M 個の 0..3 の整数（粗い起床信号）
#   valid_vec: M 個の bool（読めなかったら False = 欠測。無音・無変化は True で wake = 0）
# 下の既定は合成 3 モダリティ (M = 3, d_m = 3)。
# ---------------------------------------------------------------------------
_quant = [WakeQuantizer() for _ in range(3)]


def read_sensors(t):
    pulse = (t % 16) == 2              # 「音」のパルス
    follow = (t % 16) == 6             # 4 歩後の「視覚」の応答（右 = 正）。窓 [t+1, t+8] の中
    s1 = [0.9 if pulse else 0.02 * math.sin(0.7 * t), 0.6 if pulse else 0.01, 0.1]
    s2 = [0.5, 0.8 if follow else 0.01, 0.7 if follow else -0.02 * math.cos(0.3 * t)]
    s3 = [0.3 + 0.01 * math.sin(0.1 * t), 0.2, 0.1]   # 3 番目（コアは読まない）
    feats = [s1, s2, s3]
    levels = [abs(s1[0]), abs(s2[1]), abs(s3[0] - 0.3)]
    wake = [q(lv) for q, lv in zip(_quant, levels)]
    valid = [True, True, True]
    return wake, feats, valid


def check_payload(wake, feats, valid):
    m = len(feats)
    if not (2 <= m <= MAX_M and len(wake) == m and len(valid) == m):
        raise ValueError("need 2 <= M <= %d and one wake/valid per modality" % MAX_M)
    for f in feats:
        if not (2 <= len(f) <= MAX_D) or not all(isinstance(z, (int, float)) and math.isfinite(z) for z in f):
            raise ValueError("each modality needs 2..%d finite numbers" % MAX_D)
    if not all(isinstance(w, int) and 0 <= w <= 3 for w in wake):
        raise ValueError("wake must be ints in 0..3")
    if not all(isinstance(v, bool) for v in valid):
        raise ValueError("valid must be bools")


def local_base(url):
    u = urllib.parse.urlparse(url)
    if u.scheme != "http" or u.hostname not in ("127.0.0.1", "localhost") or u.port is None:
        raise SystemExit("--url must be http://127.0.0.1:<port> or http://localhost:<port>")
    return "http://%s:%d" % (u.hostname, u.port)


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        raise urllib.error.HTTPError(req.full_url, code, "redirect refused: %s" % newurl, headers, fp)


# 環境プロキシ無効・リダイレクト全面拒否（127.0.0.1 / localhost 以外への迂回を塞ぐ）
OPENER = urllib.request.build_opener(urllib.request.ProxyHandler({}), NoRedirect())


def fetch_token(base):
    with OPENER.open(base + "/", timeout=5) as r:
        html = r.read().decode("utf-8")
    m = re.search(r'<meta name="at6-csrf" content="([0-9a-f]{48})"', html)
    if not m:
        raise SystemExit("CSRF token not found in GET / (is this the AT6 server?)")
    return m.group(1)


def post_step_multi(base, token, payload):
    req = urllib.request.Request(base + "/api/step_multi", data=json.dumps(payload).encode("utf-8"), method="POST",
                                 headers={"Content-Type": "application/json", "X-AT6-CSRF": token})
    with OPENER.open(req, timeout=5) as r:
        return json.loads(r.read().decode("utf-8"))


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--dry-run", action="store_true", help="サーバへ送らず合成センサ列を表示する")
    ap.add_argument("--url", default="http://127.0.0.1:8769")
    ap.add_argument("--steps", type=int, default=20)
    ap.add_argument("--hz", type=float, default=1.0)
    ap.add_argument("--env-stress", type=float, default=1.0)
    a = ap.parse_args()
    if not (0.0 < a.hz <= 20.0) or a.steps < 1:
        raise SystemExit("--hz must be in (0, 20] and --steps >= 1")
    if not (0.1 <= a.env_stress <= 64.0):
        raise SystemExit("--env-stress must be in [0.1, 64]")
    period = 1.0 / a.hz
    base = token = None
    if not a.dry_run:
        base = local_base(a.url)
        token = fetch_token(base)
        print("connected %s (token from GET /)" % base)
    for t in range(1, a.steps + 1):
        t0 = time.monotonic()
        wake, feats, valid = read_sensors(t)
        check_payload(wake, feats, valid)
        payload = {"dt_ms": int(round(1000 * period)), "wake_vec": wake, "feats_vec": feats, "valid_vec": valid,
                   "env_stress": a.env_stress, "storm_ratio": 0.0}
        body = json.dumps(payload).encode("utf-8")
        if len(body) > MAX_BODY:
            raise ValueError("JSON body %d bytes exceeds %d" % (len(body), MAX_BODY))
        if a.dry_run:
            print("t=%d M=%d d=%s wake=%s valid=%s feats=%s" % (t, len(feats), [len(f) for f in feats], wake, valid,
                                                              [[round(z, 4) for z in f] for f in feats]))
        else:
            j = post_step_multi(base, token, payload)
            row = " | ".join("%s act=%s E=%d eta=%ds cons=%d win=%s %s" % (
                g["kind"], g["act_label"], g["E_body"], g["idle_eta_sec"], g["cons_err"],
                "[%d..%d]" % (g["win"]["open"], g["win"]["expire"]) if g["win"]["active"] else "-",
                "alive" if g["alive"] else "dead") for g in j["groups"])
            print("t=%d any_win_active=%s %s" % (j["t"], j["any_win_active"], row))
        dt = time.monotonic() - t0
        if t < a.steps and dt < period:
            time.sleep(period - dt)
    if not a.dry_run:
        print("recording: %s" % j["recording"])
    print("phenomenal_claim = :not_certified")


if __name__ == "__main__":
    main()
