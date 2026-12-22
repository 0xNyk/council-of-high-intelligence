"""Tests for config path restrictions, MCP server tools, and CLI transport."""

import json
import subprocess
import sys
from pathlib import Path
from unittest.mock import MagicMock

import pytest

from council_mcp import cli, config_loader, server
from council_mcp.provider_detection import clear_provider_cache


@pytest.fixture(autouse=True)
def _reset_provider_cache():
    clear_provider_cache()
    yield
    clear_provider_cache()


def test_load_model_slots_accepts_file_under_configs():
    data = config_loader.load_model_slots("provider-model-slots.example.yaml")
    assert "seats" in data


@pytest.mark.parametrize(
    "bad_path",
    [
        "",
        "   ",
        "/etc/passwd",
        str(Path(__file__).resolve()),
        "../README.md",
        "../../etc/passwd",
        "../configs/../README.md",
        "protocol.json",
        ".",
    ],
)
def test_load_model_slots_rejects_outside_configs_or_non_yaml(bad_path: str):
    with pytest.raises(ValueError):
        config_loader.load_model_slots(bad_path)


def test_load_protocol_json_reads_configs_only(monkeypatch, tmp_path: Path):
    configs_dir = tmp_path / "configs"
    configs_dir.mkdir()
    (configs_dir / "protocol.json").write_text(json.dumps({"source": "configs"}), encoding="utf-8")
    (tmp_path / "protocol.json").write_text(json.dumps({"source": "root"}), encoding="utf-8")

    monkeypatch.setattr(config_loader, "resolve_configs_dir", lambda: configs_dir)
    monkeypatch.setattr(config_loader, "resolve_project_root", lambda: tmp_path)

    loaded = config_loader.load_protocol_json()
    assert loaded == {"source": "configs"}

    (configs_dir / "protocol.json").unlink()
    with pytest.raises(FileNotFoundError):
        config_loader.load_protocol_json()


@pytest.mark.asyncio
async def test_compute_routing_rejects_path_traversal():
    raw = await server.compute_routing(
        member_names="socrates,feynman,ada",
        models_config_path="../README.md",
    )
    payload = json.loads(raw)
    assert "error" in payload

    abs_raw = await server.compute_routing(
        member_names="socrates,feynman,ada",
        models_config_path="/etc/passwd",
    )
    abs_payload = json.loads(abs_raw)
    assert "error" in abs_payload


@pytest.mark.asyncio
async def test_compute_routing_accepts_configs_yaml():
    raw = await server.compute_routing(
        member_names="socrates,feynman,ada",
        models_config_path="provider-model-slots.example.yaml",
    )
    payload = json.loads(raw)
    assert "slots" in payload
    assert len(payload["slots"]) == 3


@pytest.mark.asyncio
async def test_mcp_tools_do_not_run_detect_script_by_default(monkeypatch):
    def fail_run(*args, **kwargs):
        raise AssertionError("detect-providers.sh should not run on default tool calls")

    monkeypatch.setattr(subprocess, "run", fail_run)

    detect_payload = json.loads(await server.detect_providers())
    assert detect_payload["mode"] == "local"
    assert detect_payload["available_count"] >= 1

    routing_payload = json.loads(await server.compute_routing("socrates,feynman,ada"))
    assert "slots" in routing_payload

    preview_payload = json.loads(await server.preview_routing("Should we adopt MCP?"))
    assert "routing" in preview_payload

    chairman_payload = json.loads(await server.select_chairman_tool("socrates,feynman,ada"))
    assert "provider" in chairman_payload


def test_cli_runs_stdio_only(monkeypatch):
    run_mock = MagicMock()
    monkeypatch.setattr(cli.mcp, "run", run_mock)
    monkeypatch.setattr(sys, "argv", ["council", "mcp"])

    cli.main()
    run_mock.assert_called_once_with(transport="stdio")
