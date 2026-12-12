# UBM-0b 互換シム: Intel Mac (x86_64, Python 3.12, torch==2.2.2) の CPU で、公式 ~/universal-brain と
# site-packages（neuraltrain / torchtitan）を 1 バイトも変えずに読み込むための差し込み。
# 設計正本: discussion/notes/D-UBM-0b-REAL-EEG-BRIDGE.md §2.3。推論は CPU の SDPA 経路だけを通る
# （neuraltrain.models._titan.Attention は CUDA かつ sm80 以上のときだけ varlen_attn を呼ぶ）。
import contextlib
import enum
import importlib.machinery
import importlib.util
import math
import os
import sys
import types
from pathlib import Path

import torch
from torch import nn

_INSTALLED = False


def _module(name, attrs=None, path=None):
    m = types.ModuleType(name)
    if path is not None:
        m.__path__ = [str(path)]
        m.__spec__ = importlib.machinery.ModuleSpec(name, None, is_package=True)
        m.__spec__.submodule_search_locations = [str(path)]
    for k, v in (attrs or {}).items():
        setattr(m, k, v)
    sys.modules[name] = m
    parent, _, child = name.rpartition(".")
    if parent and parent in sys.modules:
        setattr(sys.modules[parent], child, m)
    return m


class RMSNorm(nn.Module):
    """torch>=2.4 の nn.RMSNorm と同じ引数・パラメータ名（weight）。float32 で計算して元の dtype に戻す。"""

    def __init__(self, normalized_shape, eps=None, elementwise_affine=True, device=None, dtype=None):
        super().__init__()
        if isinstance(normalized_shape, int):
            normalized_shape = (normalized_shape,)
        self.normalized_shape = tuple(normalized_shape)
        self.eps = eps
        self.elementwise_affine = elementwise_affine
        if elementwise_affine:
            self.weight = nn.Parameter(torch.ones(self.normalized_shape, device=device, dtype=dtype))
        else:
            self.register_parameter("weight", None)

    def reset_parameters(self):
        if self.weight is not None:
            nn.init.ones_(self.weight)

    def forward(self, x):
        dims = tuple(range(-len(self.normalized_shape), 0))
        xf = x.float()
        eps = torch.finfo(xf.dtype).eps if self.eps is None else self.eps
        y = xf * torch.rsqrt(xf.pow(2).mean(dim=dims, keepdim=True) + eps)
        if self.weight is not None:
            y = y * self.weight.float()
        return y.to(x.dtype)

    def extra_repr(self):
        return f"{self.normalized_shape}, eps={self.eps}, elementwise_affine={self.elementwise_affine}"


def _rmsnorm_reference(x, weight, eps):
    eps = torch.finfo(torch.float32).eps if eps is None else eps
    xf = x.double()
    return (xf / torch.sqrt((xf * xf).mean(dim=-1, keepdim=True) + eps) * weight.double()).float()


def verify_rmsnorm_reference():
    """eps=1e-5 と eps=None（finfo(float32).eps）の双方で直接参照式と max_abs_diff < 1e-6。"""
    g = torch.Generator().manual_seed(20261212)
    x = torch.randn(4, 7, 128, generator=g)
    w = torch.rand(128, generator=g) + 0.5
    out = {}
    for eps in (1e-5, None):
        m = RMSNorm(128, eps=eps)
        with torch.no_grad():
            m.weight.copy_(w)
            d = (m(x) - _rmsnorm_reference(x, w, eps)).abs().max().item()
        out["eps=" + str(eps)] = d
    names = [n for n, _ in RMSNorm(8).named_parameters()]
    ok = all(v < 1e-6 for v in out.values()) and names == ["weight"]
    return ok, {"max_abs_diff": out, "param_names": names}


def _find_torchtitan_dir():
    spec = importlib.util.find_spec("torchtitan")
    if spec is not None and spec.submodule_search_locations:
        return Path(list(spec.submodule_search_locations)[0])
    for p in sys.path:
        cand = Path(p) / "torchtitan"
        if (cand / "__init__.py").is_file():
            return cand
    raise ImportError("torchtitan package directory not found")


def install_compat_shim():
    global _INSTALLED
    if _INSTALLED:
        return
    torch.compile = lambda fn=None, *a, **k: (fn if fn is not None else (lambda f: f))
    if not hasattr(nn, "RMSNorm"):
        nn.RMSNorm = RMSNorm

    # torch.distributed.tensor（2.2 では空の包みと parallel だけ）に _tensor の公開名を足す
    import torch.distributed.tensor as dtensor_pkg
    import torch.distributed._tensor as _t
    import torch.distributed._tensor.placement_types as _pt

    for k in ("DTensor", "DeviceMesh", "Placement", "Replicate", "Shard", "distribute_tensor",
              "distribute_module", "init_device_mesh"):
        if hasattr(_t, k) and not hasattr(dtensor_pkg, k):
            setattr(dtensor_pkg, k, getattr(_t, k))

    class _StridedShard(_pt.Shard):
        pass

    pt_attrs = {k: getattr(_pt, k) for k in dir(_pt) if not k.startswith("__")}
    pt_attrs["_StridedShard"] = _StridedShard
    _module("torch.distributed.tensor.placement_types", pt_attrs)

    # torch.nn.attention / varlen / flex_attention（CPU 推論では呼ばれない名前だけ用意する）
    class SDPBackend(enum.IntEnum):
        ERROR = -1
        MATH = 0
        FLASH_ATTENTION = 1
        EFFICIENT_ATTENTION = 2
        CUDNN_ATTENTION = 3

    @contextlib.contextmanager
    def sdpa_kernel(*a, **k):
        yield

    att = _module("torch.nn.attention", {"SDPBackend": SDPBackend, "sdpa_kernel": sdpa_kernel})

    def _unavailable(name):
        def f(*a, **k):
            raise RuntimeError(f"{name} is not available in the UBM-0b CPU shim (torch 2.2.2)")
        f.__name__ = name
        return f

    def varlen_attn(query, key, value, cu_seq_q, cu_seq_k, max_q, max_k, is_causal=False):
        raise RuntimeError("varlen_attn is CUDA-only; the CPU path uses SDPA per sequence")

    _module("torch.nn.attention.varlen", {"varlen_attn": varlen_attn})

    class BlockMask:
        pass

    _module("torch.nn.attention.flex_attention", {
        "BlockMask": BlockMask, "_mask_mod_signature": object, "_score_mod_signature": object,
        "create_block_mask": _unavailable("create_block_mask"), "flex_attention": _unavailable("flex_attention"),
        "and_masks": _unavailable("and_masks"), "or_masks": _unavailable("or_masks"),
    })
    att.varlen = sys.modules["torch.nn.attention.varlen"]
    att.flex_attention = sys.modules["torch.nn.attention.flex_attention"]

    import torch.distributed.checkpoint as dcp  # 学習の HF 変換器でしか使われない名前

    if not hasattr(dcp, "HuggingFaceStorageReader"):
        dcp.HuggingFaceStorageReader = type("HuggingFaceStorageReader", (), {})

    # torchtitan: 学習用の __init__（quantization・学習器の登録）を通さず、実ディレクトリから子モジュールを読む
    from universal_brain._no_triton import skip_moe_kernels  # 公式の MoE カーネル差し替え（無変更）

    skip_moe_kernels()
    tt = _find_torchtitan_dir()
    for name, sub in (("torchtitan", ""), ("torchtitan.models", "models"),
                      ("torchtitan.models.llama3", "models/llama3"), ("torchtitan.components", "components"),
                      ("torchtitan.components.quantization", "components/quantization"),
                      ("torchtitan.protocols", "protocols")):
        if name not in sys.modules or not getattr(sys.modules[name], "_ubm0b_shim", False):
            m = _module(name, path=tt / sub if sub else tt)
            m._ubm0b_shim = True
    sys.modules["torchtitan"].__version__ = "0.2.2+ubm0b_shim"

    class BaseTokenizer:  # 学習用の HF tokenizers（未導入）に代えて型だけ置く
        pass

    _module("torchtitan.components.tokenizer", {"BaseTokenizer": BaseTokenizer,
                                                "build_hf_tokenizer": _unavailable("build_hf_tokenizer")})

    def _train_spec_getattr(name):  # 学習の TrainSpec（pipelining 依存）は通さず、推論に要る型だけ model から渡す
        if name in ("ModelProtocol", "BaseModelArgs"):
            return getattr(importlib.import_module("torchtitan.protocols.model"), name)
        raise AttributeError(f"torchtitan.protocols.train_spec.{name} is not available in the UBM-0b CPU shim")

    _module("torchtitan.protocols.train_spec", {"__getattr__": _train_spec_getattr})
    _INSTALLED = True


def shim_sha256():
    import hashlib
    return hashlib.sha256(Path(__file__).read_bytes()).hexdigest()


def check_state_dict_keys(model, ckpt_state, device="eeg"):
    """encoder の全パラメータ・バッファがチェックポイント内にあり（missing == 0）、形と値が一致し、有限であること。
    load_encoder は device の部分だけを読むので、照合の対象はチェックポイントのうち他デバイスの tokenizers.<他>.* を
    除いた部分木とし、そこに対応のないキーを unexpected と数える。モデル側のキーはチェックポイントのキーに
    接頭辞（"model." など）が付いた形なので、最長の接尾辞一致で対応づける。"""
    sd = model.state_dict()
    others = {k.split(".")[1] for k in ckpt_state if k.startswith("tokenizers.")} - {device}
    scope = {k for k in ckpt_state if not any(k.startswith(f"tokenizers.{o}.") for o in others)}
    missing, shape_mismatch, value_mismatch, nonfinite = [], [], [], []
    matched = {}
    for k, v in sd.items():
        cands = [c for c in scope if k == c or k.endswith("." + c)]
        if not cands:
            missing.append(k)
            continue
        c = max(cands, key=len)
        w = ckpt_state[c]
        if tuple(w.shape) != tuple(v.shape):
            shape_mismatch.append(k)
        elif not torch.equal(w.to(v.dtype), v):
            value_mismatch.append(k)
        if v.is_floating_point() and not torch.isfinite(v).all():
            nonfinite.append(k)
        matched[c] = k
    unexpected = sorted(c for c in scope if c not in matched)
    return {
        "n_model_keys": len(sd), "n_ckpt_keys": len(ckpt_state), "n_scope_keys": len(scope), "n_matched": len(matched),
        "missing_keys": missing, "unexpected_keys": unexpected, "shape_mismatch": shape_mismatch,
        "value_mismatch": value_mismatch, "nonfinite": nonfinite,
    }


def load_xtiny_eeg_strict(snapshot_dir):
    """決定性を固定して公式 load_encoder で eeg の encoder を読み、safetensors のキーと値を照合する。"""
    install_compat_shim()
    torch.set_num_threads(1)
    torch.use_deterministic_algorithms(True)
    from safetensors.torch import load_file
    from universal_brain import load_encoder

    snapshot_dir = Path(snapshot_dir)
    enc = load_encoder(snapshot_dir, device="eeg", progress=False)
    enc.eval()
    enc.float()
    keys = check_state_dict_keys(enc, load_file(str(snapshot_dir / "model.safetensors")))
    ok = (keys["missing_keys"] == [] and keys["unexpected_keys"] == [] and keys["shape_mismatch"] == []
          and keys["value_mismatch"] == [] and keys["nonfinite"] == [] and keys["n_matched"] == keys["n_model_keys"]
          and keys["n_scope_keys"] == keys["n_model_keys"])
    return enc, ok, keys
