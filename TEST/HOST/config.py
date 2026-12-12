"""Locations and CPU limits for the Pascal test host."""

import os, tempfile
from pathlib import Path


WORKERS = max(1, min(6, (os.cpu_count() or 2) // 2))


def limit_host_cpu():
    """Keep test workers below normal priority and let Windows schedule them."""
    if os.name == "nt":
        import ctypes

        kernel = ctypes.WinDLL("kernel32", use_last_error=True)
        kernel.GetCurrentProcess.restype = ctypes.c_void_p
        kernel.SetPriorityClass.argtypes = [ctypes.c_void_p, ctypes.c_uint32]
        process = kernel.GetCurrentProcess()
        kernel.SetPriorityClass(process, 0x4000)  # BELOW_NORMAL_PRIORITY_CLASS


limit_host_cpu()

ROOT = Path(__file__).resolve().parents[2]
DEFAULT_WORK = (
    ROOT / ".git/kb2-test"
    if (ROOT / ".git").is_dir()
    else Path(tempfile.gettempdir()) / "kb2-test"
)
WORK = Path(os.environ.get("KB2_TEST_WORK", str(DEFAULT_WORK))).resolve()
