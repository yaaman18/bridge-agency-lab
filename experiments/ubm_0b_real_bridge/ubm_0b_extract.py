# UBM-0b 抽出器: 実 universal-brain-xtiny（eeg）× PhysioNet EEGBCI の窓埋め込み・固定射影・因果検査。
# 設計正本: discussion/notes/D-UBM-0b-REAL-EEG-BRIDGE.md (r1.0) §1〜§3。
#   --mode unit  : calib 区間 [0, 3840) だけを読む（eval 区間と S002 には触れない、EDF の sha256 も取らない）
#   --mode calib : dev 用。calib 18 窓だけを読む（同上）
#   --mode eval  : 凍結後の本番。全 4 EDF の sha256 を照合してから eval 30 窓・S002 を読む
# 出力（CC BY-NC 派生物）は --out-dir（リポジトリ外）にだけ書く。
import argparse
import hashlib
import json
import os
import random
import subprocess
import sys
import tempfile
import tomllib
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent.parent
sys.dont_write_bytecode = True  # リポジトリ内に __pycache__ を作らない
sys.path.insert(0, str(HERE))

REQUIRED_ENV = {"HF_HUB_OFFLINE": "1", "OMP_NUM_THREADS": "1", "MKL_NUM_THREADS": "1", "OPENBLAS_NUM_THREADS": "1"}

import numpy as np  # noqa: E402
import torch  # noqa: E402
from scipy.signal import butter, filtfilt, iirnotch, resample_poly, sosfiltfilt  # noqa: E402

from ubm_compat_shim import (  # noqa: E402
    install_compat_shim, load_xtiny_eeg_strict, shim_sha256, verify_rmsnorm_reference,
)

RAW_HZ = 160
TGT_HZ = 200
RAW_WIN = 1280
TGT_WIN = 1600
CALIB_MAX_SAMPLE = 3840          # calib 区間の終端（排他的）。unit・calib はここより先を読まない
CLIP = 20.0
BAND = (0.1, 75.0)
NOTCH_HZ = (50.0, 60.0)
NOTCH_Q = 30.0
EDF_IDS = ("S001R01", "S001R02", "S002R01", "S002R02")
CLASS_OF = {"R01": 0, "R02": 1}  # 0 = 開眼 EO, 1 = 閉眼 EC

EXTRACT_CFG = {
    "raw_sfreq_hz": RAW_HZ, "target_sfreq_hz": TGT_HZ, "raw_window_samples": RAW_WIN,
    "target_window_samples": TGT_WIN, "first_sample_subtract": True,
    "resample_poly": {"up": 5, "down": 4, "padtype": "line"},
    "bandpass": {"order": 4, "band_hz": list(BAND), "fs": 200.0, "method": "sosfiltfilt"},
    "notch": {"freqs_hz": list(NOTCH_HZ), "Q": NOTCH_Q, "method": "filtfilt"},
    "robust_scaling": {"center": "median", "scale": "iqr_25_75", "clip": CLIP, "dtype": "float32"},
    "channel_positions": "eegbci.standardize + standard_1005 head frame -> fsaverage_head_to_mni (metres)",
    "embedding": "tokens.mean(dim=1), batch=1, float32",
}


def sha256_file(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def sha256_bytes(b):
    return hashlib.sha256(b).hexdigest()


def canon(obj):
    return json.dumps(obj, sort_keys=True, separators=(",", ":"), ensure_ascii=True)


def extract_cfg_sha256(pred):
    cfg = dict(EXTRACT_CFG, shim_sha256=shim_sha256(), weights_sha256=pred["external_assets"]["weights_sha256"],
               encoder_id=pred["external_assets"]["encoder_id"])
    return sha256_bytes(canon(cfg).encode())


def edf_path(pred, edf_id):
    return Path(pred["external_assets"]["mne_data_dir"]) / edf_id[:4] / f"{edf_id}.edf"


# ---------------------------------------------------------------- 読込・前処理（§2.1）
def read_edf_slice_160hz(path, max_sample=None):
    """EDF を読み、max_sample があれば [0, max_sample) だけを取り出す（それより先はメモリに載せない）。
    戻り値: (data (64, n) float64, positions (64, 3) float64 MNI305 metres, ch_names)。"""
    import mne
    from mne.datasets import eegbci
    from neuralset.extractors.channels import fsaverage_head_to_mni

    raw = mne.io.read_raw_edf(str(path), preload=False, verbose="error")
    if raw.info["sfreq"] != RAW_HZ or len(raw.ch_names) != 64:
        raise RuntimeError(f"unexpected EDF layout: sfreq={raw.info['sfreq']} n_ch={len(raw.ch_names)}")
    eegbci.standardize(raw)
    raw.set_montage("standard_1005", verbose="error")
    if max_sample is None:
        data, _ = raw[:, :]
    else:
        if raw.n_times < max_sample:
            raise RuntimeError(f"recording shorter than {max_sample}")
        data, _ = raw[:, :max_sample]
    data = np.asarray(data, dtype=np.float64)
    if max_sample is not None and data.shape[1] != max_sample:
        raise RuntimeError("slice length mismatch")
    head = np.array([ch["loc"][:3] for ch in raw.info["chs"]], dtype=np.float64)
    if np.any(np.all(head == 0, axis=1)) or not np.all(np.isfinite(head)):
        raise RuntimeError("channel without montage position")
    to_mni = fsaverage_head_to_mni()
    pos = head @ to_mni[:3, :3].T + to_mni[:3, 3]
    return data, pos, list(raw.ch_names)


_SOS = butter(4, list(BAND), btype="bandpass", fs=200.0, output="sos")
_SOS_LP = butter(4, BAND[1], btype="lowpass", fs=200.0, output="sos")
_NOTCH = [iirnotch(f, NOTCH_Q, fs=200.0) for f in NOTCH_HZ]


def _filter_200(x, apply_hp=True):
    x = sosfiltfilt(_SOS if apply_hp else _SOS_LP, x, axis=-1)
    for b, a in _NOTCH:
        x = filtfilt(b, a, x, axis=-1)
    return x


def _robust_scale(x):
    med = np.median(x, axis=-1, keepdims=True)
    q75, q25 = np.percentile(x, [75, 25], axis=-1, keepdims=True)
    iqr = q75 - q25
    iqr[iqr == 0] = 1.0
    return np.clip((x - med) / iqr, -CLIP, CLIP).astype(np.float32)


def preprocess_window_160_to_200(seg_160, apply_hp=True):
    """1 窓 (64, 1280) @160 Hz -> (64, 1600) float32 @200 Hz。窓の外は読まない（窓終了時因果性）。
    apply_hp=False は半窓分散比の無ハイパス対照（0.1 Hz の高域通過だけを外し、75 Hz 低域通過とノッチは残す）。"""
    seg = np.asarray(seg_160, dtype=np.float64)
    if seg.shape[-1] != RAW_WIN:
        raise ValueError(f"window must be {RAW_WIN} samples, got {seg.shape}")
    seg = seg - seg[:, :1]
    x = resample_poly(seg, 5, 4, axis=-1, padtype="line")
    assert x.shape[-1] == TGT_WIN
    x = _filter_200(x, apply_hp=apply_hp)
    return _robust_scale(x)


def preprocess_leaky_full(data_160, start_sample):
    """漏洩陰性対照: 配列全体に一括で先頭減算・resample_poly・フィルタ・median/IQR を掛けてから窓を切り出す。"""
    seg = np.asarray(data_160, dtype=np.float64)
    seg = seg - seg[:, :1]
    x = resample_poly(seg, 5, 4, axis=-1, padtype="line")
    x = _filter_200(x, apply_hp=True)
    x = _robust_scale(x)
    s = start_sample * 5 // 4
    return x[:, s:s + TGT_WIN]


def half_window_variance_ratio(x):
    return float(np.mean(np.var(x[:, :TGT_WIN // 2], axis=-1)) / np.mean(np.var(x[:, TGT_WIN // 2:], axis=-1)))


# ---------------------------------------------------------------- 埋め込み
class Embedder:
    def __init__(self, pred):
        install_compat_shim()
        snap = pred["external_assets"]["hf_snapshot_dir"]
        self.enc, self.load_ok, self.keys = load_xtiny_eeg_strict(snap)

    def embed(self, x, pos):
        """x (64, 1600) float32, pos (64, 3) -> (128,) float32。常に batch=1。"""
        xt = torch.from_numpy(np.ascontiguousarray(x, dtype=np.float32))[None]
        pt = torch.from_numpy(np.ascontiguousarray(pos, dtype=np.float32))[None]
        with torch.no_grad():
            tokens = self.enc(x=xt, channel_positions=pt)
        e = tokens.mean(dim=1)[0].to(torch.float32).numpy().copy()
        return e


def emb_sha(e):
    return sha256_bytes(np.ascontiguousarray(e, dtype="<f4").tobytes())


def window_key(edf_id, start, cfg_sha):
    return f"{edf_id}:{start}:{start + RAW_WIN}:{cfg_sha}"


def starts_samples(secs):
    return [int(s) * RAW_HZ for s in secs]


def embed_windows(emb, data, pos, edf_id, starts, cfg_sha):
    out = []
    for s in starts:
        if s + RAW_WIN > data.shape[1]:
            raise RuntimeError(f"window {edf_id}@{s} beyond loaded data")
        e = emb.embed(preprocess_window_160_to_200(data[:, s:s + RAW_WIN]), pos)
        if not np.all(np.isfinite(e)):
            raise RuntimeError(f"non-finite embedding {edf_id}@{s}")
        out.append({"edf_id": edf_id, "start_sample": s, "end_sample": s + RAW_WIN,
                    "key": window_key(edf_id, s, cfg_sha), "y": CLASS_OF[edf_id[4:]], "emb": e})
    return out


def table_sha256(rows):
    h = hashlib.sha256()
    for r in sorted(rows, key=lambda r: r["key"]):
        h.update(r["key"].encode() + b"\0" + np.ascontiguousarray(r["emb"], dtype="<f4").tobytes())
    return h.hexdigest()


def write_table(out_dir, name, rows):
    rows = sorted(rows, key=lambda r: r["key"])
    with open(out_dir / f"{name}.bin", "wb") as f:
        for r in rows:
            f.write(np.ascontiguousarray(r["emb"], dtype="<f4").tobytes())
    with open(out_dir / f"{name}.keys.json", "w") as f:
        json.dump([r["key"] for r in rows], f)


# ---------------------------------------------------------------- 固定射影の校正（§1.2）
def calibrate(rows):
    eo = np.mean([r["emb"].astype(np.float64) for r in rows if r["y"] == 0], axis=0)
    ec = np.mean([r["emb"].astype(np.float64) for r in rows if r["y"] == 1], axis=0)
    d = ec - eo
    n = float(np.linalg.norm(d))
    if not n > 0:
        return None, None, n
    v = d / n
    b = float(0.5 * v @ (eo + ec))
    return v, b, n


def project(rows, v, b):
    for r in rows:
        r["score"] = float(r["emb"].astype(np.float64) @ v)
        r["y_hat"] = 1 if r["score"] >= b else 0
    return rows


def acc_of(rows):
    return sum(r["y_hat"] == r["y"] for r in rows), len(rows)


def public(rows):
    return [{k: r[k] for k in ("edf_id", "start_sample", "end_sample", "key", "y", "y_hat", "score")}
            | {"emb_sha256": emb_sha(r["emb"])} for r in rows]


# ---------------------------------------------------------------- 検査
def determinism_check(emb, pos):
    g = torch.Generator().manual_seed(2345678)
    x = torch.randn(64, TGT_WIN, generator=g).clamp(-CLIP, CLIP).numpy().astype(np.float32)
    a = emb.embed(x, pos)
    b = emb.embed(x, pos)
    return bool(np.all(np.isfinite(a)) and a.tobytes() == b.tobytes()), emb_sha(a)


def cache_bypass_check(emb, pred, table, cfg_sha, max_sample, seed):
    """表から 3 窓を選び、生 EDF を読み直して再抽出し、バイト列が一致すること。"""
    picks = random.Random(seed).sample(range(len(table)), 3)
    res = []
    loaded = {}
    for i in picks:
        r = table[i]
        if r["edf_id"] not in loaded:
            loaded[r["edf_id"]] = read_edf_slice_160hz(edf_path(pred, r["edf_id"]), max_sample)[:2]
        data, pos = loaded[r["edf_id"]]
        s = r["start_sample"]
        e = emb.embed(preprocess_window_160_to_200(data[:, s:s + RAW_WIN]), pos)
        res.append({"key": r["key"], "finite": bool(np.all(np.isfinite(e))),
                    "exact": e.tobytes() == r["emb"].tobytes()})
    return all(x["finite"] and x["exact"] for x in res), res


def causal_check(emb, data, pos, split, v, b, seed, edf_id="S001R01"):
    """i >= split を雑音で置き換えた配列で、終了添字 <= split の全窓の埋め込みがバイト一致し、
    漏洩版（一括前処理）では過去窓の埋め込みに差が出ること。改変域と交わる 3 窓は改変の到達を確かめる。"""
    n = data.shape[1]
    rng = np.random.default_rng(seed)
    mod = data.copy()
    scale = float(np.std(data[:, :split]))
    mod[:, split:] = rng.normal(0.0, 3.0 * scale, size=(data.shape[0], n - split))
    prefix = list(range(0, split - RAW_WIN + 1, 2 * RAW_HZ))
    cross = [split - 960, split - 640, split - 320]
    out = {"split_sample": split, "edf_id": edf_id, "prefix": [], "crossing": []}
    ok_prefix = True
    for s in prefix:
        a = emb.embed(preprocess_window_160_to_200(data[:, s:s + RAW_WIN]), pos)
        m = emb.embed(preprocess_window_160_to_200(mod[:, s:s + RAW_WIN]), pos)
        exact = bool(np.all(np.isfinite(a)) and np.all(np.isfinite(m)) and a.tobytes() == m.tobytes())
        ok_prefix &= exact
        out["prefix"].append({"start_sample": s, "end_sample": s + RAW_WIN, "exact": exact,
                              "pre": {"y_hat": int(a.astype(np.float64) @ v >= b), "emb_sha256": emb_sha(a)},
                              "post": {"y_hat": int(m.astype(np.float64) @ v >= b), "emb_sha256": emb_sha(m)}})
    reach = True
    for s in cross:
        a = emb.embed(preprocess_window_160_to_200(data[:, s:s + RAW_WIN]), pos)
        m = emb.embed(preprocess_window_160_to_200(mod[:, s:s + RAW_WIN]), pos)
        reach &= a.tobytes() != m.tobytes()
        out["crossing"].append({"start_sample": s, "end_sample": s + RAW_WIN,
                                "pre": {"y_hat": int(a.astype(np.float64) @ v >= b), "emb_sha256": emb_sha(a)},
                                "post": {"y_hat": int(m.astype(np.float64) @ v >= b), "emb_sha256": emb_sha(m)}})
    leak = 0.0
    for s in prefix:
        a = emb.embed(preprocess_leaky_full(data, s), pos)
        m = emb.embed(preprocess_leaky_full(mod, s), pos)
        leak = max(leak, float(np.max(np.abs(a - m))))
    out["prefix_exact"] = bool(ok_prefix)
    out["modification_reaches_crossing"] = bool(reach)
    out["leaky_max_abs_diff"] = leak
    out["leaky_detected"] = bool(leak > 0)
    out["pass"] = bool(ok_prefix and reach and leak > 0)
    return out


def versions():
    import mne
    import scipy
    import safetensors
    return {"python": sys.version.split()[0], "torch": torch.__version__, "numpy": np.__version__,
            "scipy": scipy.__version__, "mne": mne.__version__, "safetensors": safetensors.__version__}


def to_jsonable(x):
    if isinstance(x, dict):
        return {k: to_jsonable(v) for k, v in x.items()}
    if isinstance(x, (list, tuple)):
        return [to_jsonable(v) for v in x]
    if isinstance(x, (np.floating,)):
        return float(x)
    if isinstance(x, (np.integer,)):
        return int(x)
    if isinstance(x, np.ndarray):
        return [float(v) for v in x]
    if isinstance(x, float) and not np.isfinite(x):
        return None
    return x


def dump(path, obj):
    with open(path, "w") as f:
        json.dump(to_jsonable(obj), f, ensure_ascii=True, allow_nan=False, indent=1)


# ---------------------------------------------------------------- 実行
def common_setup(pred):
    bad = {k: os.environ.get(k) for k, v in REQUIRED_ENV.items() if os.environ.get(k) != v}
    if bad:
        print(f"ENV_FAIL {bad}")
        sys.exit(2)
    snap = Path(pred["external_assets"]["hf_snapshot_dir"])
    w = sha256_file(snap / "model.safetensors")
    return w == pred["external_assets"]["weights_sha256"], w


def calib_windows(emb, pred, cfg_sha):
    starts = starts_samples(pred["windows"]["calib_starts_sec"])
    rows, data_pos = [], {}
    for edf_id in ("S001R01", "S001R02"):
        data, pos, _ = read_edf_slice_160hz(edf_path(pred, edf_id), CALIB_MAX_SAMPLE)
        data_pos[edf_id] = (data, pos)
        rows += embed_windows(emb, data, pos, edf_id, starts, cfg_sha)
    return rows, data_pos


def run_unit(pred, args):
    checks = {}
    info = {}
    w_ok, w = common_setup(pred)
    checks["weights_sha256"] = w_ok
    info["weights_sha256"] = w
    r_ok, r_info = verify_rmsnorm_reference()
    checks["rmsnorm_reference"] = r_ok
    info["rmsnorm"] = r_info
    emb = Embedder(pred)
    checks["load_strict_missing0_unexpected0_finite"] = emb.load_ok
    info["state_dict_keys"] = emb.keys
    cfg_sha = extract_cfg_sha256(pred)
    starts = starts_samples(pred["windows"]["calib_starts_sec"])

    rows, data_pos = calib_windows(emb, pred, cfg_sha)
    pos = data_pos["S001R01"][1]
    d_ok, d_sha = determinism_check(emb, pos)
    checks["determinism_2x_bytes"] = d_ok
    info["determinism_emb_sha256"] = d_sha

    r_hp, r_nohp = [], []
    for edf_id in ("S001R01", "S001R02"):
        data = data_pos[edf_id][0]
        for s in starts:
            seg = data[:, s:s + RAW_WIN]
            r_hp.append(half_window_variance_ratio(preprocess_window_160_to_200(seg, True)))
            r_nohp.append(half_window_variance_ratio(preprocess_window_160_to_200(seg, False)))
    m_hp, m_nohp = float(np.median(r_hp)), float(np.median(r_nohp))
    in_range = 0.5 <= m_hp <= 2.0   # 設計書 r1.1 §2.1: 必須合否はこれだけ。ハイパスなし対照と比は記述報告
    checks["half_window_variance_ratio"] = bool(in_range)
    info["half_window_variance_ratio"] = {"median_hp": m_hp, "median_nohp": m_nohp, "in_range_0.5_2.0": in_range,
                                          "ratio_hp_over_nohp_descriptive": m_hp / m_nohp, "n_windows": len(r_hp)}

    v, b, norm = calibrate(rows)
    checks["calib_mu_diff_norm_gt_0"] = bool(v is not None)
    info["calib"] = {"mu_diff_norm": norm}
    if v is None:
        v, b = np.zeros(128), 0.0
    project(rows, v, b)
    c, n = acc_of(rows)
    info["calib"].update({"b": b, "acc_calib_18": [c, n]})

    split = pred["windows"]["unit_causal_split_sample"]
    data0 = data_pos["S001R01"][0]
    cz = causal_check(emb, data0, pos, split, v, b, pred["seeds"]["unit_dummy_seed"])
    checks["causal_split_2560_prefix_bytes_exact"] = cz["prefix_exact"] and len(cz["prefix"]) == 5
    checks["causal_modification_reaches_crossing"] = cz["modification_reaches_crossing"]
    checks["leaky_negative_control_detected"] = cz["leaky_detected"]
    info["causal"] = {k: cz[k] for k in ("split_sample", "prefix_exact", "modification_reaches_crossing",
                                         "leaky_max_abs_diff", "leaky_detected")}
    def _sub(td, extra):
        return subprocess.run([sys.executable, "-I", "-B", str(Path(__file__).resolve()), "--mode", "eval",
                               "--out-dir", str(Path(td) / "o")] + extra,
                              capture_output=True, text=True, cwd=td,
                              env=os.environ | {"PYTHONDONTWRITEBYTECODE": "1"})
    with tempfile.TemporaryDirectory() as td:
        # 反例 ①: 中身が正規と同じ別パス、および存在しない非正規パスでも open()・EDF 前に exit(2)
        alt = Path(td) / "ubm_0b_predictions.toml"
        alt.write_bytes((ROOT / PRED_REL).read_bytes())
        p = _sub(td, ["--predictions", str(alt)])
        checks["eval_rejects_noncanonical_predictions_exit2"] = (
            p.returncode == 2 and "FREEZE_GUARD_FAIL" in p.stdout and "noncanonical predictions" in p.stdout)
        p_miss = _sub(td, ["--predictions", str(Path(td) / "nonexistent_predictions.toml")])
        checks["eval_rejects_missing_noncanonical_predictions_exit2"] = (
            p_miss.returncode == 2 and "FREEZE_GUARD_FAIL" in p_miss.stdout and "noncanonical predictions" in p_miss.stdout)
        # 反例 ③: 正規マニフェスト不在で exit(2)。存在するときは EDF を読まないよう関数を不在パスで直接呼ぶ
        if not FREEZE_PATH.exists():
            p = _sub(td, [])
            checks["eval_freeze_guard_absent_exit2"] = p.returncode == 2 and "FREEZE_GUARD_FAIL" in p.stdout
        else:
            checks["eval_freeze_guard_absent_exit2"] = freeze_guard(pred, Path(td) / "absent.txt") is not None
        # 反例 ③: --freeze-file 自体を argparse が拒否する
        p = _sub(td, ["--freeze-file", str(Path(td) / "x.txt")])
        checks["argparse_rejects_freeze_file_arg"] = p.returncode == 2 and "unrecognized arguments" in p.stderr
        assert not (Path(td) / "o").exists() or not any((Path(td) / "o").iterdir())
    # 反例 ②: 空行入り 7 行・末尾空行は拒否、正しい 6 行は通る
    six = "\n".join(f"{'0' * 64}  {r}" for r in FREEZE_RELS)
    bad = [six[:six.index("\n")] + "\n\n" + six[six.index("\n") + 1:], six + "\n\n", "\n" + six]
    rej = []
    for t in bad:
        try:
            parse_strict_freeze_lines(t)
            rej.append(False)
        except ValueError:
            rej.append(True)
    checks["strict_freeze_lines_rejects_blank"] = (all(rej) and len(parse_strict_freeze_lines(six)) == 6
                                                   and len(parse_strict_freeze_lines(six + "\n")) == 6)
    info["read_max_sample"] = CALIB_MAX_SAMPLE
    info["edf_sha256"] = "not_computed_in_unit (eval-sealed)"
    if args.causal_bundle_out:
        dump(args.causal_bundle_out, {"mode": "unit", "v": v, "b": b, "causal": cz, "calib": public(rows),
                                      "weights_sha256": w, "shim_sha256": shim_sha256(), "extract_cfg_sha256": cfg_sha})
    report = {"mode": "unit", "checks": checks, "info": info, "all_pass": all(checks.values()),
              "versions": versions(), "shim_sha256": shim_sha256()}
    if args.out_dir:
        dump(Path(args.out_dir) / "unit_report.json", report)
    for k, ok in checks.items():
        print(("  PASS " if ok else "  FAIL ") + k)
    print(canon({k: info[k] for k in ("half_window_variance_ratio", "calib", "causal", "determinism_emb_sha256")}))
    print("PY_UNIT_PASS" if report["all_pass"] else "PY_UNIT_FAIL")
    return 0 if report["all_pass"] else 1


def bundle_common(pred, emb, w, cfg_sha):
    return {"weights_sha256": w, "weights_sha256_ok": w == pred["external_assets"]["weights_sha256"],
            "shim_sha256": shim_sha256(), "extract_cfg_sha256": cfg_sha, "extract_cfg": EXTRACT_CFG,
            "versions": versions(), "load_strict_ok": emb.load_ok, "state_dict_keys": emb.keys,
            "encoder_id": pred["external_assets"]["encoder_id"]}


def run_calib(pred, args):
    out = Path(args.out_dir)
    w_ok, w = common_setup(pred)
    if not w_ok:
        print("WEIGHTS_SHA256_MISMATCH")
        return 2
    emb = Embedder(pred)
    cfg_sha = extract_cfg_sha256(pred)
    rows, data_pos = calib_windows(emb, pred, cfg_sha)
    v, b, norm = calibrate(rows)
    if v is None:
        print("CALIB_FAIL")
        return 2
    project(rows, v, b)
    seed = pred["seeds"]["unit_dummy_seed"]
    cb_ok, cb = cache_bypass_check(emb, pred, rows, cfg_sha, CALIB_MAX_SAMPLE, seed)
    cz = causal_check(emb, data_pos["S001R01"][0], data_pos["S001R01"][1],
                      pred["windows"]["unit_causal_split_sample"], v, b, seed)
    write_table(out, "embedding_table_calib", rows)
    c, n = acc_of(rows)
    bundle = bundle_common(pred, emb, w, cfg_sha) | {
        "mode": "calib", "v": v, "b": b, "mu_diff_norm": norm, "calib": public(rows), "acc_calib_18": [c, n],
        "table_sha256": table_sha256(rows), "cache_bypass_ok": cb_ok, "cache_bypass": cb, "causal": cz,
        "edf_sha256": "not_computed_in_dev (eval-sealed)", "read_max_sample": CALIB_MAX_SAMPLE}
    dump(out / "calib_bundle.json", bundle)
    print(f"calib acc={c}/{n} cache_bypass={cb_ok} causal={cz['pass']} table_sha256={bundle['table_sha256']}")
    return 0


FREEZE_RELS = ("discussion/notes/D-UBM-0b-REAL-EEG-BRIDGE.md", "experiments/ubm_0b_real_bridge/ubm_0b_predictions.toml",
               "experiments/ubm_0b_real_bridge/ubm_compat_shim.py", "experiments/ubm_0b_real_bridge/ubm_0b_extract.py",
               "experiments/ubm_0b_real_bridge/run_ubm_0b.jl", "experiments/ubm_0a_multiscale_bridge/ubm_0a_core.jl")


PRED_REL = "experiments/ubm_0b_real_bridge/ubm_0b_predictions.toml"
FREEZE_PATH = ROOT / "experiments" / "freeze-ubm-0b.txt"


def parse_strict_freeze_lines(text):
    """厳密に 6 行（空行・末尾空行・前後空白の行を許さない）。違反は ValueError。"""
    raw = text.splitlines()
    if text.endswith("\n\n") or text.endswith("\r\n\r\n"):
        raise ValueError("trailing blank line")
    if any(ln.strip() == "" for ln in raw):
        raise ValueError("blank line present")
    if any(ln != ln.strip() for ln in raw):
        raise ValueError("leading/trailing whitespace")
    if len(raw) != 6:
        raise ValueError(f"expected exactly 6 lines, got {len(raw)}")
    return raw


def freeze_guard(pred, fz=FREEZE_PATH):
    """eval の EDF に触れる前の凍結検証。失敗は理由を返す（None なら合格）。マニフェストは正規の 1 つだけ（CLI で差し替え不可）。"""
    fz = Path(fz)
    if not fz.is_file():
        return f"{fz} not found"
    try:
        lines = parse_strict_freeze_lines(fz.read_text())
    except ValueError as e:
        return str(e)
    got = set()
    for ln in lines:
        parts = ln.split()
        if len(parts) != 2:
            return f"bad line: {ln}"
        h, rel = parts
        if rel not in FREEZE_RELS:
            return f"unexpected file: {rel}"
        if not (ROOT / rel).is_file():
            return f"missing file: {rel}"
        if sha256_file(ROOT / rel) != h:
            return f"sha256 mismatch: {rel}"
        got.add(rel)
    if got != set(FREEZE_RELS):
        return "files mismatch"
    if sha256_file(ROOT / FREEZE_RELS[0]) != pred["meta"]["design_doc_sha256"]:
        return "design_doc_sha256 mismatch"
    if sha256_file(ROOT / FREEZE_RELS[5]) != pred["meta"]["ubm0a_core_sha256"]:
        return "ubm0a_core_sha256 mismatch"
    return None


def cond_acc(rows):
    """S002 の条件別の分子・分母（R01=EO, R02=EC）。"""
    out = {}
    for cond, suf in (("eo", "R01"), ("ec", "R02")):
        c, n = acc_of([r for r in rows if r["edf_id"].endswith(suf)])
        out[f"{cond}_correct"], out[f"{cond}_total"] = c, n
    return out


def run_eval(pred, args):
    if Path(args.predictions).resolve() != (ROOT / PRED_REL).resolve():
        print(f"FREEZE_GUARD_FAIL: noncanonical predictions path {args.predictions}")
        return 2
    msg = freeze_guard(pred)
    if msg is not None:
        print(f"FREEZE_GUARD_FAIL: {msg}")
        return 2
    print("FREEZE_GUARD_OK")
    out = Path(args.out_dir)
    w_ok, w = common_setup(pred)
    if not w_ok:
        print("WEIGHTS_SHA256_MISMATCH")
        return 2
    ea = pred["external_assets"]
    edf_sha = {}
    for edf_id in EDF_IDS:
        edf_sha[edf_id] = sha256_file(edf_path(pred, edf_id))
        if edf_sha[edf_id] != ea[f"{edf_id}_sha256"]:
            print(f"EDF_SHA256_MISMATCH {edf_id}")
            return 2
    emb = Embedder(pred)
    cfg_sha = extract_cfg_sha256(pred)
    W = pred["windows"]
    full = {e: read_edf_slice_160hz(edf_path(pred, e), None)[:2] for e in EDF_IDS}
    calib = []
    for e in ("S001R01", "S001R02"):
        calib += embed_windows(emb, full[e][0], full[e][1], e, starts_samples(W["calib_starts_sec"]), cfg_sha)
    v, b, norm = calibrate(calib)
    if v is None:
        print("CALIB_FAIL")
        return 2
    project(calib, v, b)
    ev, s2 = [], []
    for e in ("S001R01", "S001R02"):
        ev += embed_windows(emb, full[e][0], full[e][1], e, starts_samples(W["eval_starts_sec"]), cfg_sha)
    for e in ("S002R01", "S002R02"):
        s2 += embed_windows(emb, full[e][0], full[e][1], e, starts_samples(W["s002_starts_sec"]), cfg_sha)
    project(ev, v, b)
    project(s2, v, b)
    non = set(starts_samples(W["eval_nonoverlap_starts_sec"]))
    non2 = set(starts_samples(W["s002_nonoverlap_starts_sec"]))
    ev_non = [r for r in ev if r["start_sample"] in non]
    s2_non = [r for r in s2 if r["start_sample"] in non2]
    seed = pred["seeds"]["unit_dummy_seed"]
    cb_ok, cb = cache_bypass_check(emb, pred, ev, cfg_sha, None, seed)
    cz = causal_check(emb, full["S001R01"][0], full["S001R01"][1], W["eval_causal_split_sample"], v, b, seed)
    table = calib + ev + s2
    write_table(out, "embedding_table_eval", table)
    bundle = bundle_common(pred, emb, w, cfg_sha) | {
        "mode": "eval", "v": v, "b": b, "mu_diff_norm": norm, "edf_sha256": edf_sha, "edf_sha256_ok": True,
        "calib": public(calib), "eval": public(ev), "eval_nonoverlap": public(ev_non),
        "s002": public(s2), "s002_nonoverlap": public(s2_non),
        "acc_calib_18": list(acc_of(calib)), "acc_eval_30": list(acc_of(ev)), "acc_eval_nonoverlap_8": list(acc_of(ev_non)),
        "acc_s002": list(acc_of(s2)), "acc_s002_nonoverlap": list(acc_of(s2_non)),
        "acc_s002_by_cond": cond_acc(s2), "acc_s002_nonoverlap_by_cond": cond_acc(s2_non),
        "table_sha256": table_sha256(table), "cache_bypass_ok": cb_ok, "cache_bypass": cb, "causal": cz}
    dump(out / "eval_bundle.json", bundle)
    print(f"eval acc30={bundle['acc_eval_30']} non8={bundle['acc_eval_nonoverlap_8']} s002={bundle['acc_s002']} "
          f"cache_bypass={cb_ok} causal={cz['pass']}")
    return 0


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--mode", required=True, choices=["unit", "calib", "eval"])
    ap.add_argument("--out-dir", default=None)
    ap.add_argument("--causal-bundle-out", default=None)
    ap.add_argument("--predictions", default=str(HERE / "ubm_0b_predictions.toml"))
    args = ap.parse_args()
    if args.mode == "eval" and Path(args.predictions).resolve() != (ROOT / PRED_REL).resolve():
        print(f"FREEZE_GUARD_FAIL: noncanonical predictions path {args.predictions}")
        return 2
    with open(args.predictions, "rb") as f:
        pred = tomllib.load(f)
    for p in (args.out_dir, args.causal_bundle_out):
        if p is not None and Path(p).resolve().is_relative_to(ROOT.resolve()):
            print(f"OUTPUT_INSIDE_REPO_REFUSED {p}")
            return 2
    if args.mode != "unit" and args.out_dir is None:
        print("--out-dir is required")
        return 2
    if args.out_dir:
        Path(args.out_dir).mkdir(parents=True, exist_ok=True)
    return {"unit": run_unit, "calib": run_calib, "eval": run_eval}[args.mode](pred, args)


if __name__ == "__main__":
    sys.exit(main())
