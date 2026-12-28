"""
Council of High Intelligence — Configuration Loader.

Loads YAML configuration files (auto-route-defaults, provider-model-slots)
and resolves the project root from the MCP server's location or an
environment variable.
"""

from __future__ import annotations

import json
import os
from pathlib import Path
from typing import Any

import yaml


def _get_bundled_or_source_path(folder_name: str) -> Path:
    """Helper to locate a folder either bundled in the package or in the source repo."""
    current = Path(__file__).resolve().parent
    
    # 1. Check if it's bundled inside the installed package
    bundled = current / folder_name
    if bundled.is_dir():
        return bundled
        
    # 2. Check if we are running from source (up two levels: src/council_mcp -> repo root)
    source_repo = current.parent.parent / folder_name
    if source_repo.is_dir():
        return source_repo
        
    raise FileNotFoundError(
        f"Could not locate '{folder_name}' directory. It is neither bundled in the "
        "package nor found in the source repository."
    )

def resolve_project_root() -> Path:
    """
    Resolve the CoHI project root directory.
    Returns the repository root if running from source. If running from an 
    installed package, returns the package root.
    """
    env_root = os.environ.get("COHI_PROJECT_ROOT")
    if env_root:
        root = Path(env_root).resolve()
        if root.is_dir():
            return root
        raise FileNotFoundError(f"COHI_PROJECT_ROOT={env_root!r} does not point to a valid directory.")
        
    current = Path(__file__).resolve().parent
    if (current / "agents").is_dir():
        return current
        
    # Running from source
    return current.parent.parent

def resolve_agents_dir() -> Path:
    """Resolve the directory containing council agent ``.md`` files."""
    env_dir = os.environ.get("COHI_AGENTS_DIR")
    if env_dir:
        agents = Path(env_dir).resolve()
        if agents.is_dir():
            return agents
        raise FileNotFoundError(f"COHI_AGENTS_DIR={env_dir!r} is invalid.")
    
    return _get_bundled_or_source_path("agents")

def resolve_scripts_dir() -> Path:
    """Resolve the ``scripts/`` directory."""
    return _get_bundled_or_source_path("scripts")

def resolve_configs_dir() -> Path:
    """Resolve the ``configs/`` directory."""
    return _get_bundled_or_source_path("configs")


def load_yaml(path: Path) -> dict[str, Any]:
    """
    Load and parse a YAML file.

    Args:
        path: Absolute or relative path to the YAML file.

    Returns:
        Parsed YAML content as a dictionary.

    Raises:
        FileNotFoundError: If the file does not exist.
        yaml.YAMLError: If the file contains invalid YAML.
    """
    path = Path(path).resolve()
    if not path.is_file():
        raise FileNotFoundError(f"YAML file not found: {path}")

    with open(path, encoding="utf-8") as fh:
        return yaml.safe_load(fh) or {}


def load_auto_route_defaults() -> dict[str, Any]:
    """
    Load ``configs/auto-route-defaults.yaml``.

    Returns:
        Dictionary with ``provider_models``, ``chairman_defaults``,
        and optionally ``chairman`` keys.
    """
    path = resolve_configs_dir() / "auto-route-defaults.yaml"
    return load_yaml(path)


def load_model_slots(path: str | Path) -> dict[str, Any]:
    """
    Load a provider-model-slots YAML file from ``configs/``.

    Args:
        path: Relative path to a YAML file within ``configs/``.
              Absolute paths and paths escaping ``configs/`` are rejected.

    Returns:
        Dictionary with ``profile``, ``strategy``, ``seats``,
        and ``fallback`` keys.

    Raises:
        ValueError: If ``path`` is empty, absolute, escapes ``configs/``,
                    or does not have a ``.yaml``/``.yml`` extension.
        FileNotFoundError: If the target file does not exist.
    """
    raw_str = str(path).strip()
    if not raw_str:
        raise ValueError("models_config_path must not be empty.")

    raw = Path(raw_str)
    if raw.is_absolute():
        raise ValueError(
            f"models_config_path must be relative to configs/, got absolute path: {path!r}"
        )

    configs_dir = resolve_configs_dir().resolve()
    candidate = (configs_dir / raw).resolve()
    if not candidate.is_relative_to(configs_dir) or candidate == configs_dir:
        raise ValueError(
            f"models_config_path must stay within configs/: {path!r}"
        )

    if candidate.suffix.lower() not in (".yaml", ".yml"):
        raise ValueError(
            f"models_config_path must be a YAML file under configs/: {path!r}"
        )

    return load_yaml(candidate)


def load_protocol_json() -> dict[str, Any]:
    """Load ``configs/protocol.json`` containing triads, duo pairs, and profiles."""
    path = resolve_configs_dir() / "protocol.json"
    if not path.is_file():
        raise FileNotFoundError(f"Could not find protocol.json at {path}")

    with open(path, encoding="utf-8") as fh:
        return json.load(fh)
