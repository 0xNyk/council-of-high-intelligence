"""Tests for provider detection and graceful fallback behavior."""

from pathlib import Path
import json
import subprocess
import pytest

import council_mcp.provider_detection as pd_mod
from council_mcp.provider_detection import (
    clear_provider_cache,
    detect_providers,
    get_available_providers,
    get_provider_count,
    fallback_anthropic_only,
)
from council_mcp.models import ExecMethod


@pytest.fixture(autouse=True)
def _reset_cache():
    clear_provider_cache()
    yield
    clear_provider_cache()


def test_detect_providers_missing_script_raises_when_no_fallback(tmp_path: Path):
    nonexistent = tmp_path / "detect-providers.sh"
    with pytest.raises(FileNotFoundError):
        detect_providers(script_path=nonexistent, fallback=False)


def test_detect_providers_degrades_gracefully_with_fallback(tmp_path: Path):
    nonexistent = tmp_path / "detect-providers.sh"
    providers = detect_providers(script_path=nonexistent, fallback=True)
    assert len(providers) == 1
    p = providers[0]
    assert p.name == "anthropic"
    assert p.available is True
    assert p.exec_method == ExecMethod.SUBAGENT.value
    assert p.models == ["opus", "sonnet", "haiku"]


def test_get_available_providers_defaults_to_fallback(tmp_path: Path):
    nonexistent = tmp_path / "detect-providers.sh"
    providers = get_available_providers(script_path=nonexistent)
    assert len(providers) == 1
    assert providers[0].name == "anthropic"
    assert get_provider_count(script_path=nonexistent) == 1


def test_fallback_anthropic_only():
    providers = fallback_anthropic_only()
    assert len(providers) == 1
    assert providers[0].name == "anthropic"
    assert providers[0].available is True


def test_detect_providers_default_passive_no_subprocess(monkeypatch):
    def fail_run(*args, **kwargs):
        raise AssertionError("subprocess.run should not be called in passive mode")

    monkeypatch.setattr(subprocess, "run", fail_run)
    monkeypatch.setattr(pd_mod.shutil, "which", lambda name: "/usr/local/bin/codex" if name == "codex" else None)
    monkeypatch.setenv("NVIDIA_API_KEY", "nvapi-test-123")

    providers = detect_providers()
    by_name = {p.name: p for p in providers}
    assert by_name["anthropic"].available is True
    assert by_name["openai"].available is True
    assert by_name["nvidia_nim"].available is True
    assert by_name["google"].available is False
    assert by_name["ollama"].available is False


def test_detect_providers_probe_caches_until_refresh(monkeypatch, tmp_path: Path):
    calls = 0
    fake_script = tmp_path / "detect-providers.sh"
    fake_script.write_text("#!/usr/bin/env bash\n", encoding="utf-8")

    def fake_run(*args, **kwargs):
        nonlocal calls
        calls += 1
        payload = {
            "providers": [
                {
                    "name": "anthropic",
                    "available": True,
                    "exec_method": "subagent",
                    "binary": "native",
                    "models": ["opus", "sonnet", "haiku"],
                }
            ]
        }
        return subprocess.CompletedProcess(args=args[0], returncode=0, stdout=json.dumps(payload), stderr="")

    monkeypatch.setattr(subprocess, "run", fake_run)
    monkeypatch.setattr(pd_mod, "resolve_scripts_dir", lambda: tmp_path)

    first = detect_providers(probe=True)
    second = detect_providers(probe=True)
    passive = detect_providers(probe=False)
    assert calls == 1
    assert len(first) == len(second) == len(passive) == 1

    detect_providers(probe=True, refresh=True)
    assert calls == 2
