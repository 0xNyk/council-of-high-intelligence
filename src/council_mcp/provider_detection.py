"""
Council of High Intelligence — Provider Detection.

Provides passive local provider discovery by default (checking binaries on
``PATH`` and API-key environment variables without contacting external
endpoints) plus cached opt-in probing via ``scripts/detect-providers.sh``.
"""

from __future__ import annotations

import json
import os
import re
import shutil
import subprocess
import time
from pathlib import Path

from .config_loader import resolve_scripts_dir
from .models import ExecMethod, ProviderInfo

# Default TTL (seconds) for cached provider detection results.
DEFAULT_CACHE_TTL_SECONDS = 300.0

# Mapping from legacy exec_method names to current names.
_EXEC_METHOD_ALIASES: dict[str, str] = {
    "gemini_cli": ExecMethod.AGY.value,
}

_NIM_KEY_RE = re.compile(r"^nvapi-")
_CURSOR_DEFAULT_MODELS = [
    "gpt-5.4-high",
    "claude-opus-4-7-thinking-high",
    "gemini-3-pro",
    "grok-4",
]
_NIM_DEFAULT_MODELS = [
    "deepseek-ai/deepseek-v4-pro",
    "moonshotai/kimi-k2.6",
    "minimaxai/minimax-m2.7",
    "z-ai/glm-5.1",
    "qwen/qwen3.5-397b-a17b",
]
_NIM_ENDPOINT = "https://integrate.api.nvidia.com/v1"

# Cache keyed by mode ("local" or "probe") -> (monotonic_timestamp, providers).
_PROVIDER_CACHE: dict[str, tuple[float, list[ProviderInfo]]] = {}


def _normalise_exec_method(raw: str) -> str:
    """Map legacy exec_method names (e.g. ``gemini_cli``) to ``agy``."""
    return _EXEC_METHOD_ALIASES.get(raw, raw)


def clear_provider_cache() -> None:
    """Clear the in-memory provider detection cache."""
    _PROVIDER_CACHE.clear()


def _clone_providers(providers: list[ProviderInfo]) -> list[ProviderInfo]:
    """Return deep copies so callers cannot mutate cached entries."""
    return [p.model_copy(deep=True) for p in providers]


def _detect_providers_local() -> list[ProviderInfo]:
    """
    Detect providers passively via local binaries and environment variables.

    Never spawns external CLI probes or makes HTTP requests to provider APIs.
    Ollama requires live model inspection (`ollama list`), so it stays
    unavailable in passive mode until an explicit ``probe=True`` run confirms
    installed models.
    """
    codex_bin = shutil.which("codex")
    gemini_bin = shutil.which("gemini")
    ollama_bin = shutil.which("ollama")
    cursor_bin = shutil.which("cursor-agent")
    nim_key = os.environ.get("NVIDIA_API_KEY", "")
    nim_available = bool(_NIM_KEY_RE.match(nim_key))

    return [
        ProviderInfo(
            name="anthropic",
            available=True,
            exec_method=ExecMethod.SUBAGENT.value,
            binary="native",
            models=["opus", "sonnet", "haiku"],
        ),
        ProviderInfo(
            name="openai",
            available=bool(codex_bin),
            exec_method=ExecMethod.CODEX_EXEC.value,
            binary=codex_bin or "not_found",
            models=["gpt-5.4"] if codex_bin else [],
        ),
        ProviderInfo(
            name="google",
            available=bool(gemini_bin),
            exec_method=ExecMethod.AGY.value,
            binary=gemini_bin or "not_found",
            models=["gemini-3-pro"] if gemini_bin else [],
        ),
        ProviderInfo(
            name="ollama",
            available=False,
            exec_method=ExecMethod.OLLAMA_RUN.value,
            binary=ollama_bin or "not_found",
            models=[],
        ),
        ProviderInfo(
            name="cursor_cli",
            available=bool(cursor_bin),
            exec_method=ExecMethod.CURSOR_CLI.value,
            binary=cursor_bin or "not_found",
            models=list(_CURSOR_DEFAULT_MODELS) if cursor_bin else [],
        ),
        ProviderInfo(
            name="nvidia_nim",
            available=nim_available,
            exec_method=ExecMethod.OPENAI_COMPATIBLE_API.value,
            binary=_NIM_ENDPOINT,
            models=list(_NIM_DEFAULT_MODELS) if nim_available else [],
        ),
    ]


def _run_detection_script(
    script_path: Path,
    timeout: int,
    fallback: bool,
) -> list[ProviderInfo]:
    """Execute ``detect-providers.sh`` and parse its JSON output."""
    if not script_path.is_file():
        if fallback:
            return fallback_anthropic_only()
        raise FileNotFoundError(
            f"Provider detection script not found: {script_path}"
        )

    try:
        result = subprocess.run(
            ["bash", str(script_path)],
            capture_output=True,
            text=True,
            timeout=timeout,
        )
        if result.returncode != 0:
            raise RuntimeError(
                f"Provider detection failed (exit {result.returncode}): "
                f"{result.stderr.strip()}"
            )
        data = json.loads(result.stdout)
    except Exception as exc:
        if fallback:
            return fallback_anthropic_only()
        if isinstance(exc, (FileNotFoundError, RuntimeError)):
            raise
        if isinstance(exc, subprocess.TimeoutExpired):
            raise RuntimeError(f"Provider detection timed out after {timeout}s.") from exc
        if isinstance(exc, json.JSONDecodeError):
            raise RuntimeError(f"Provider detection produced invalid JSON: {exc}") from exc
        raise RuntimeError(f"Provider detection error: {exc}") from exc

    providers: list[ProviderInfo] = []
    for entry in data.get("providers", []):
        providers.append(
            ProviderInfo(
                name=entry.get("name", ""),
                available=entry.get("available", False),
                exec_method=_normalise_exec_method(
                    entry.get("exec_method", "")
                ),
                binary=entry.get("binary", ""),
                models=entry.get("models", []),
            )
        )
    return providers


def detect_providers(
    script_path: str | Path | None = None,
    timeout: int = 30,
    fallback: bool = False,
    *,
    probe: bool = False,
    refresh: bool = False,
    cache_ttl: float = DEFAULT_CACHE_TTL_SECONDS,
) -> list[ProviderInfo]:
    """
    Detect available LLM providers and return structured ``ProviderInfo`` objects.

    By default (``probe=False`` and ``script_path=None``), performs fast passive
    local detection (checking local binaries on ``PATH`` and env vars) without
    contacting external provider APIs, and caches results for ``cache_ttl``
    seconds.  Pass ``probe=True`` to run ``scripts/detect-providers.sh``
    for live CLI/endpoint health verification (cached across calls unless
    ``refresh=True``).

    Args:
        script_path: Explicit path to ``detect-providers.sh``.  When given,
                     runs that script directly without using the default cache.
        timeout: Maximum seconds to wait for the detection script.
        fallback: If *True*, return Anthropic-only fallback when detection fails.
        probe: If *True*, invoke ``scripts/detect-providers.sh`` for live probes.
        refresh: If *True*, bypass cached detection results.
        cache_ttl: Cache lifetime in seconds (0 disables caching).

    Returns:
        List of ``ProviderInfo`` objects (one per provider, including
        unavailable ones).

    Raises:
        FileNotFoundError: If the detection script cannot be found and fallback=False.
        RuntimeError: If the script fails or produces invalid JSON and fallback=False.
    """
    if script_path is not None:
        return _run_detection_script(
            Path(script_path).resolve(),
            timeout=timeout,
            fallback=fallback,
        )

    now = time.monotonic()
    if not refresh and cache_ttl > 0:
        # Prefer a fresh live-probe cache entry even for passive callers.
        search_modes = ("probe",) if probe else ("probe", "local")
        for mode in search_modes:
            cached = _PROVIDER_CACHE.get(mode)
            if cached is not None and (now - cached[0]) < cache_ttl:
                return _clone_providers(cached[1])

    if probe:
        try:
            resolved_script = (resolve_scripts_dir() / "detect-providers.sh").resolve()
        except FileNotFoundError:
            if fallback:
                return fallback_anthropic_only()
            raise
        providers = _run_detection_script(
            resolved_script,
            timeout=timeout,
            fallback=fallback,
        )
        mode_key = "probe"
    else:
        providers = _detect_providers_local()
        mode_key = "local"

    if cache_ttl > 0:
        _PROVIDER_CACHE[mode_key] = (time.monotonic(), _clone_providers(providers))

    return providers


def get_available_providers(
    script_path: str | Path | None = None,
    fallback: bool = True,
    *,
    probe: bool = False,
    refresh: bool = False,
) -> list[ProviderInfo]:
    """Return only the providers that are currently available."""
    return [
        p
        for p in detect_providers(
            script_path,
            fallback=fallback,
            probe=probe,
            refresh=refresh,
        )
        if p.available
    ]


def get_provider_count(
    script_path: str | Path | None = None,
    fallback: bool = True,
    *,
    probe: bool = False,
    refresh: bool = False,
) -> int:
    """Return the number of available providers."""
    return len(
        get_available_providers(
            script_path,
            fallback=fallback,
            probe=probe,
            refresh=refresh,
        )
    )


def fallback_anthropic_only() -> list[ProviderInfo]:
    """
    Return a single-provider list with only Anthropic available.

    Used as a safe fallback when the detection script is missing or
    the system has no other providers.
    """
    return [
        ProviderInfo(
            name="anthropic",
            available=True,
            exec_method=ExecMethod.SUBAGENT.value,
            binary="native",
            models=["opus", "sonnet", "haiku"],
        ),
    ]
