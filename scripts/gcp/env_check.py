"""Checks the installed environment on a GPU machine before a job uses it.

Run by `setup.sh` right after `poetry install`. It prints the versions that matter for the GPU
libraries and runs a small fp32 and bf16 matrix product on the GPU (bf16 goes through cuBLASLt).
Until 15.12.2026 the lock file installed two versions of `nvidia-cublas` into one folder, and a
mixed pair of libraries crashed `import torch` on some machines (report 22, Part I.3); this check
makes such a failure short and clear, before any run folder is copied.
"""

from __future__ import annotations

import importlib.metadata
import sys

import torch

PACKAGES = ("torch", "nvidia-cublas", "nvidia-cuda-nvrtc", "vllm", "transformers", "trl")


def version(name: str) -> str:
    """The installed version of a distribution.

    :param name: The distribution name, for example `nvidia-cublas`.
    :returns: Its version, or `-` if it is not installed.
    """
    try:
        return importlib.metadata.version(name)
    except importlib.metadata.PackageNotFoundError:
        return "-"


def main() -> int:
    """Prints the versions and checks GPU matrix products.

    :returns: 0 if the checks pass, 1 otherwise.
    """
    print("versions: " + ", ".join(f"{p} {version(p)}" for p in PACKAGES), flush=True)
    if not torch.cuda.is_available():
        print("environment check: no CUDA device", flush=True)
        return 1
    a = torch.randn(512, 512, device="cuda")
    for dtype in (torch.float32, torch.bfloat16):
        x = a.to(dtype)
        product = (x @ x.T).float()
        torch.cuda.synchronize()
        if not torch.isfinite(product).all() or product.trace() <= 0:
            print(f"environment check: wrong {dtype} matrix product", flush=True)
            return 1
    print(f"environment check passed on {torch.cuda.get_device_name()}", flush=True)
    return 0


if __name__ == "__main__":
    sys.exit(main())
