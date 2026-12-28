#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
cd "${REPO_DIR}"

echo "== Council Simulation Checklist =="

pass() { echo "[PASS] $1"; }
fail() { echo "[FAIL] $1"; exit 1; }
warn() { echo "[WARN] $1"; }

# --- File existence checks ---

[[ -f "SKILL.md" ]] || fail "SKILL.md is missing"
pass "SKILL.md exists"
[[ -f "SKILL.codex.md" ]] || fail "SKILL.codex.md is missing"
pass "SKILL.codex.md exists"
[[ -f "SKILL.gemini.md" ]] || fail "SKILL.gemini.md is missing"
pass "SKILL.gemini.md exists"
[[ -f "SKILL.opencode.md" ]] || fail "SKILL.opencode.md is missing"
pass "SKILL.opencode.md exists"
[[ -f "SKILL.antigravity.md" ]] || fail "SKILL.antigravity.md is missing"
pass "SKILL.antigravity.md exists"

if compgen -G "agents/council-*.md" >/dev/null; then
  agent_count=$(compgen -G "agents/council-*.md" | wc -l | tr -d ' ')
  pass "Agent definitions found (count=${agent_count})"
else
  fail "No agent definitions found under agents/council-*.md"
fi

[[ -f "configs/provider-model-slots.example.yaml" ]] || fail "configs/provider-model-slots.example.yaml is missing"
pass "Provider/model slot template exists"

# --- Plugin manifest checks ---

[[ -f ".claude-plugin/plugin.json" ]] || fail ".claude-plugin/plugin.json is missing"
[[ -f ".claude-plugin/marketplace.json" ]] || fail ".claude-plugin/marketplace.json is missing"
[[ -e "skills/council/SKILL.md" ]] || fail "skills/council/SKILL.md (plugin skill path) is missing or a broken symlink"
pass "Plugin manifests and skill path present"

changelog_version=$(sed -nE 's/^## \[([0-9]+\.[0-9]+\.[0-9]+)\].*/\1/p' CHANGELOG.md | head -1)
plugin_version=$(sed -nE 's/.*"version": "([0-9]+\.[0-9]+\.[0-9]+)".*/\1/p' .claude-plugin/plugin.json | head -1)
marketplace_version=$(sed -nE 's/.*"version": "([0-9]+\.[0-9]+\.[0-9]+)".*/\1/p' .claude-plugin/marketplace.json | head -1)
if [[ "$plugin_version" != "$changelog_version" ]] || [[ "$marketplace_version" != "$changelog_version" ]]; then
  fail "Version drift: CHANGELOG=${changelog_version} plugin.json=${plugin_version} marketplace.json=${marketplace_version} — bump the manifests when releasing"
fi
pass "Plugin manifest versions match CHANGELOG (${changelog_version})"

[[ -f "CLAUDE.md" ]] || warn "CLAUDE.md is missing (recommended for project conventions)"

# --- SKILL.md content checks ---

grep -q "exploration-orthogonal" SKILL.md || fail "exploration-orthogonal profile missing in SKILL.md"
pass "exploration-orthogonal profile documented in SKILL.md"

grep -q "execution-lean" SKILL.md || fail "execution-lean profile missing in SKILL.md"
pass "execution-lean profile documented in SKILL.md"

grep -q -- "--models" SKILL.md || fail "--models flag missing in SKILL.md"
pass "--models flag documented in SKILL.md"

grep -q -- "--quick" SKILL.md || fail "--quick flag missing in SKILL.md"
pass "--quick mode documented in SKILL.md"

grep -q -- "--duo" SKILL.md || fail "--duo flag missing in SKILL.md"
pass "--duo mode documented in SKILL.md"

grep -q "CHECKPOINT" SKILL.md || fail "Execution checkpoints missing in SKILL.md"
pass "Execution checkpoints present in SKILL.md"

grep -q "VERIFY" SKILL.md || fail "Verification steps missing in SKILL.md"
pass "Verification steps present in SKILL.md"

# Round 2 anonymization (issue #17) — protect against silent regression
grep -q "ANONYMIZED" SKILL.md || fail "Round 2 anonymization missing in SKILL.md (issue #17)"
grep -q "Member A" SKILL.md || fail "Member-label vocabulary missing in SKILL.md (issue #17)"
pass "Round 2 anonymization wired in SKILL.md"

grep -q "anonymiz" SKILL.codex.md || fail "Round 2 anonymization missing in SKILL.codex.md (issue #17)"
pass "Round 2 anonymization wired in SKILL.codex.md"

# Anti-conformity directive (issue #19) — must be in every Round 2 prompt
ac_count_skill=$(grep -c "Anti-conformity directive" SKILL.md || true)
if [[ "$ac_count_skill" -lt 3 ]]; then
  fail "Anti-conformity directive missing from one or more Round 2 prompts in SKILL.md (issue #19; expected ≥3 occurrences, found ${ac_count_skill})"
fi
pass "Anti-conformity directive present in all 3 Round 2 prompts in SKILL.md"

grep -q "Anti-conformity directive" SKILL.codex.md || fail "Anti-conformity directive missing in SKILL.codex.md (issue #19)"
pass "Anti-conformity directive present in SKILL.codex.md"

# Chairman role (issue #18) — must be wired into STEP 1.7, STEP 7, flags, and Codex
grep -q "STEP 1.7" SKILL.md || fail "Chairman selection step missing in SKILL.md (issue #18)"
grep -q -- "--chairman" SKILL.md || fail "--chairman flag missing in SKILL.md (issue #18)"
grep -q "CHAIRMAN" SKILL.md || fail "Chairman synthesis step missing in SKILL.md (issue #18)"
pass "Chairman role wired in SKILL.md (STEP 1.7 + --chairman flag + synthesis step)"

grep -q -i "chairman" SKILL.codex.md || fail "Chairman role missing in SKILL.codex.md (issue #18)"
pass "Chairman role wired in SKILL.codex.md"

grep -q "chairman_defaults" configs/auto-route-defaults.yaml || fail "chairman_defaults block missing in auto-route-defaults.yaml (issue #18)"
pass "Chairman defaults configured in auto-route-defaults.yaml"

# Verdict actionability sections (issue #21)
grep -q "Acceptable Compromises" SKILL.md || fail "Acceptable Compromises section missing in SKILL.md (issue #21)"
grep -q "Kill Criteria" SKILL.md || fail "Kill Criteria section missing in SKILL.md (issue #21)"
grep -q "Concrete Next Step" SKILL.md || fail "Concrete Next Step section missing in SKILL.md (issue #21)"
pass "Verdict actionability sections present in SKILL.md (Acceptable Compromises / Kill Criteria / Concrete Next Step)"

grep -q "Acceptable Compromises" SKILL.codex.md || fail "Acceptable Compromises missing in SKILL.codex.md (issue #21)"
grep -q "Kill Criteria" SKILL.codex.md || fail "Kill Criteria missing in SKILL.codex.md (issue #21)"
grep -q "Concrete Next Step" SKILL.codex.md || fail "Concrete Next Step missing in SKILL.codex.md (issue #21)"
pass "Verdict actionability sections present in SKILL.codex.md"

# OpenAI-compatible API archetype (issue #16) — must be wired in dispatch + routing
grep -q "openai_compatible_api" SKILL.md || fail "openai_compatible_api archetype missing in SKILL.md (issue #16)"
grep -q "base_url" SKILL.md || fail "base_url handling missing in SKILL.md (issue #16)"
grep -q "api_key_env" SKILL.md || fail "api_key_env handling missing in SKILL.md (issue #16)"
pass "openai_compatible_api archetype wired in SKILL.md (dispatch + base_url + api_key_env)"

grep -q "openai_compatible_api\|openai-compatible\|OpenAI-Compatible" SKILL.codex.md || fail "openai_compatible_api archetype missing in SKILL.codex.md (issue #16)"
pass "openai_compatible_api archetype wired in SKILL.codex.md"

# Session Metadata schema (issue #7 Phase 1)
grep -q "Session Metadata" SKILL.md || fail "Session Metadata block missing in SKILL.md (issue #7)"
grep -q "schema_version: 1" SKILL.md || fail "schema_version: 1 marker missing in SKILL.md Session Metadata (issue #7)"
pass "Session Metadata schema wired in SKILL.md"

grep -q "Session Metadata\|session metadata\|session_metadata" SKILL.codex.md || fail "Session Metadata missing in SKILL.codex.md (issue #7)"
pass "Session Metadata referenced in SKILL.codex.md"

# --- SKILL.gemini.md parity checks ---
# The Gemini variant is the least-exercised of the three coordinator files and
# is exactly where feature drift shipped once before. Every protocol feature
# checked for codex above is checked for gemini here.

grep -q "anonymiz" SKILL.gemini.md || fail "Round 2 anonymization missing in SKILL.gemini.md (issue #17)"
pass "Round 2 anonymization wired in SKILL.gemini.md"

grep -q "Anti-conformity directive" SKILL.gemini.md || fail "Anti-conformity directive missing in SKILL.gemini.md (issue #19)"
pass "Anti-conformity directive present in SKILL.gemini.md"

grep -q -i "chairman" SKILL.gemini.md || fail "Chairman role missing in SKILL.gemini.md (issue #18)"
pass "Chairman role wired in SKILL.gemini.md"

grep -q "Acceptable Compromises" SKILL.gemini.md || fail "Acceptable Compromises missing in SKILL.gemini.md (issue #21)"
grep -q "Kill Criteria" SKILL.gemini.md || fail "Kill Criteria missing in SKILL.gemini.md (issue #21)"
grep -q "Concrete Next Step" SKILL.gemini.md || fail "Concrete Next Step missing in SKILL.gemini.md (issue #21)"
pass "Verdict actionability sections present in SKILL.gemini.md"

grep -q "openai_compatible_api\|openai-compatible\|OpenAI-Compatible" SKILL.gemini.md || fail "openai_compatible_api archetype missing in SKILL.gemini.md (issue #16)"
pass "openai_compatible_api archetype wired in SKILL.gemini.md"

grep -q "Session Metadata\|session metadata\|session_metadata" SKILL.gemini.md || fail "Session Metadata missing in SKILL.gemini.md (issue #7)"
pass "Session Metadata referenced in SKILL.gemini.md"

# --- SKILL.antigravity.md parity checks (same host-mirror rules as Gemini) ---

grep -q "anonymiz" SKILL.antigravity.md || fail "Round 2 anonymization missing in SKILL.antigravity.md (issue #17)"
pass "Round 2 anonymization wired in SKILL.antigravity.md"

grep -q "Anti-conformity directive" SKILL.antigravity.md || fail "Anti-conformity directive missing in SKILL.antigravity.md (issue #19)"
pass "Anti-conformity directive present in SKILL.antigravity.md"

grep -q -i "chairman" SKILL.antigravity.md || fail "Chairman role missing in SKILL.antigravity.md (issue #18)"
pass "Chairman role wired in SKILL.antigravity.md"

grep -q "Acceptable Compromises" SKILL.antigravity.md || fail "Acceptable Compromises missing in SKILL.antigravity.md (issue #21)"
grep -q "Kill Criteria" SKILL.antigravity.md || fail "Kill Criteria missing in SKILL.antigravity.md (issue #21)"
grep -q "Concrete Next Step" SKILL.antigravity.md || fail "Concrete Next Step missing in SKILL.antigravity.md (issue #21)"
pass "Verdict actionability sections present in SKILL.antigravity.md"

grep -q "openai_compatible_api\|openai-compatible\|OpenAI-Compatible" SKILL.antigravity.md || fail "openai_compatible_api archetype missing in SKILL.antigravity.md (issue #16)"
pass "openai_compatible_api archetype wired in SKILL.antigravity.md"

grep -q "Session Metadata\|session metadata\|session_metadata" SKILL.antigravity.md || fail "Session Metadata missing in SKILL.antigravity.md (issue #7)"
pass "Session Metadata referenced in SKILL.antigravity.md"

# --- Structured stance / weighted tally parity (PR #36) ---
# These coordinator files must carry the STANCE line, the Vote Tally
# verdict field, and the 1.5x domain-weight seat. This is the check that
# would have caught the Gemini regression.

for skill_file in SKILL.md SKILL.codex.md SKILL.gemini.md SKILL.antigravity.md; do
  grep -q "STANCE:" "${skill_file}" || fail "Structured STANCE line missing in ${skill_file} (PR #36)"
  grep -q "Vote Tally" "${skill_file}" || fail "Vote Tally verdict field missing in ${skill_file} (PR #36)"
  grep -q "1\.5" "${skill_file}" || fail "1.5x domain-weight seat missing in ${skill_file} (PR #36)"
  grep -q "2/3" "${skill_file}" || fail "2/3 consensus threshold missing in ${skill_file} (PR #36)"
done
pass "Structured stance + weighted tally present in the Claude, Codex, Gemini, and Antigravity SKILL files"

# NOTE: SKILL.opencode.md is existence/lint/install-guarded only for now. It was
# authored from a pre-v1.2.0 base and still lacks E3 (reasoning_method), E9
# (confidence factors in the STEP 6 tally), E7 (.council.yaml project overrides),
# and the Asset Resolution section. Extend the content-parity greps above to it
# once it reaches feature parity — tracked in the SKILL.opencode.md drift issue.

# --- Agent structure checks ---

required_sections=("Identity" "Grounding Protocol" "Analytical Method" "What You See" "What You Tend to Miss" "When Deliberating" "Output Format (Council Round 2)" "Output Format (Standalone)")

agent_structure_ok=true
for agent_file in agents/council-*.md; do
  agent_name=$(basename "${agent_file}" .md)
  for section in "${required_sections[@]}"; do
    if ! grep -q "## ${section}" "${agent_file}" 2>/dev/null; then
      # Some sections use slightly different headers, try partial match
      section_word=$(echo "${section}" | awk '{print $1}')
      if ! grep -qi "${section_word}" "${agent_file}" 2>/dev/null; then
        warn "${agent_name}: missing section '${section}'"
        agent_structure_ok=false
      fi
    fi
  done
done

if [[ "${agent_structure_ok}" == true ]]; then
  pass "All agents have consistent section structure"
else
  warn "Some agents have inconsistent section structure (see warnings above)"
fi

# --- Grounding protocol placement check ---

grounding_early=true
for agent_file in agents/council-*.md; do
  agent_name=$(basename "${agent_file}" .md)
  grounding_line=$(grep -n "## Grounding Protocol" "${agent_file}" 2>/dev/null | head -1 | cut -d: -f1 || echo "999")
  method_line=$(grep -n "## Analytical Method" "${agent_file}" 2>/dev/null | head -1 | cut -d: -f1 || echo "0")
  if [[ "${grounding_line}" -gt "${method_line}" ]] && [[ "${method_line}" -gt 0 ]]; then
    warn "${agent_name}: Grounding Protocol appears after Analytical Method (should be before)"
    grounding_early=false
  fi
done

if [[ "${grounding_early}" == true ]]; then
  pass "Grounding protocols placed before Analytical Method in all agents"
fi

# --- Triad member validation ---

for member_name in aristotle socrates feynman ada sun-tzu machiavelli aurelius lao-tzu torvalds musashi watts karpathy sutskever kahneman meadows munger taleb rams wald; do
  if [[ ! -f "agents/council-${member_name}.md" ]]; then
    fail "Missing agent file for triad member: council-${member_name}.md"
  fi
done
pass "All triad member agent files present"

# --- Verdict template dedup check ---

if grep -q "^{" demos/verdict-template.md 2>/dev/null; then
  warn "demos/verdict-template.md still contains template placeholders (should point to SKILL.md)"
fi
pass "Verdict template dedup check done"

# --- Auto-routing checks ---

[[ -f "scripts/detect-providers.sh" ]] || fail "scripts/detect-providers.sh is missing"
[[ -x "scripts/detect-providers.sh" ]] || fail "scripts/detect-providers.sh is not executable"
pass "detect-providers.sh exists and is executable"

if detect_output="$(bash scripts/detect-providers.sh 2>/dev/null)"; then
  if grep -q '"provider_count"' <<< "$detect_output"; then
    pass "detect-providers.sh produces valid JSON"
  else
    fail "detect-providers.sh output missing provider_count field"
  fi
else
  fail "detect-providers.sh exited with error"
fi

[[ -f "configs/auto-route-defaults.yaml" ]] || fail "configs/auto-route-defaults.yaml is missing"
pass "Auto-route defaults config exists"

grep -q -- "--no-auto-route" SKILL.md || fail "--no-auto-route flag missing in SKILL.md"
pass "--no-auto-route flag documented in SKILL.md"

grep -q -- "--dry-route" SKILL.md || fail "--dry-route flag missing in SKILL.md"
pass "--dry-route flag documented in SKILL.md"

affinity_count=0
for agent_file in agents/council-*.md; do
  if grep -q "provider_affinity" "$agent_file" 2>/dev/null; then
    ((affinity_count+=1))
  fi
done
if [[ "$affinity_count" -eq "$agent_count" ]]; then
  pass "All agents have provider_affinity in frontmatter"
else
  warn "Only ${affinity_count}/${agent_count} agents have provider_affinity"
fi

reasoning_method_count=0
for agent_file in agents/council-*.md; do
  if grep -q "reasoning_method" "$agent_file" 2>/dev/null; then
    ((reasoning_method_count+=1))
  fi
done
if [[ "$reasoning_method_count" -eq "$agent_count" ]]; then
  pass "All agents have reasoning_method in frontmatter"
else
  warn "Only ${reasoning_method_count}/${agent_count} agents have reasoning_method"
fi

# --- Install script checks ---

if command -v shellcheck >/dev/null 2>&1; then
  # Match CI lint.yml, which checks all three shell scripts.
  shellcheck install.sh scripts/detect-providers.sh scripts/council-simulation-checklist.sh
  pass "shellcheck passed for install.sh, scripts/detect-providers.sh, and scripts/council-simulation-checklist.sh"
else
  warn "shellcheck not installed; skipped"
fi

python3 -S scripts/test-convert-agents-opencode.py
pass "opencode agent converter regression tests passed without site packages"

TMP_LOG_DIR="$(mktemp -d)"
trap 'rm -rf "${TMP_LOG_DIR}"' EXIT

# --- Regression checks: install dir flags and prompt dispatch templates ---

# install.sh must reject an empty or option-like value for every --*-dir flag
# (fixed in #99). HOME points into the temp dir so a regression cannot touch a
# real install target.
for dir_flag in --claude-dir --codex-dir --gemini-dir --antigravity-dir --opencode-dir; do
  if HOME="${TMP_LOG_DIR}/home" ./install.sh --dry-run "${dir_flag}" "" >"${TMP_LOG_DIR}/dir-flag.log" 2>&1; then
    fail "install.sh accepted an empty value for ${dir_flag}"
  fi
  grep -q -- "${dir_flag} requires a path argument" "${TMP_LOG_DIR}/dir-flag.log" || fail "install.sh rejected empty ${dir_flag} without the expected error"
  if HOME="${TMP_LOG_DIR}/home" ./install.sh "${dir_flag}" --dry-run >"${TMP_LOG_DIR}/dir-flag.log" 2>&1; then
    fail "install.sh accepted option-like value --dry-run for ${dir_flag}"
  fi
  grep -q -- "${dir_flag} requires a path argument" "${TMP_LOG_DIR}/dir-flag.log" || fail "install.sh rejected option-like ${dir_flag} without the expected error"
  if HOME="${TMP_LOG_DIR}/home" ./install.sh --dry-run "${dir_flag}" >"${TMP_LOG_DIR}/dir-flag.log" 2>&1; then
    fail "install.sh accepted ${dir_flag} with no value"
  fi
done
pass "install.sh rejects empty, missing, and option-like --*-dir values"

# Dispatch templates must not splice {full prompt} into a command line, quoted
# or not: the placeholder is substituted before the shell parses the command, so
# quotes, backticks, or $(...) in prompt text would execute. The only allowed
# occurrence is a line holding nothing but the placeholder, i.e. the body of a
# quoted heredoc. Prose that names the placeholder in backticks is fine.
prompt_leaks=""
for skill_file in SKILL.md SKILL.codex.md SKILL.gemini.md SKILL.antigravity.md SKILL.opencode.md; do
  while IFS= read -r prompt_line; do
    trimmed="${prompt_line#"${prompt_line%%[![:space:]]*}"}"
    trimmed="${trimmed%"${trimmed##*[![:space:]]}"}"
    [[ "${trimmed}" == "{full prompt}" ]] && continue
    if [[ "${prompt_line}" == *"\"{full prompt}\""* || "${prompt_line}" == *"'{full prompt}'"* ]] \
      || grep -Eq '(cursor-agent|codex exec|gemini |agy |ollama run|--arg prompt)' <<< "${prompt_line}"; then
      prompt_leaks+="${skill_file}: ${trimmed}"$'\n'
    fi
  done < <(grep -F '{full prompt}' "${skill_file}" || true)
done
if [[ -n "${prompt_leaks}" ]]; then
  printf '%s' "${prompt_leaks}" >&2
  fail "{full prompt} is inlined into a dispatch command; pass it through a quoted heredoc instead"
fi
pass "no dispatch template inlines {full prompt} into a command line"

./install.sh --dry-run >"${TMP_LOG_DIR}/dry-run.log"
pass "install.sh --dry-run completed"

grep -q "Installed .* council agents" "${TMP_LOG_DIR}/dry-run.log" || fail "install dry-run output missing agent install summary"
pass "install summary output present"

./install.sh --dry-run --copy-configs >"${TMP_LOG_DIR}/dry-run-configs.log"
pass "install.sh --dry-run --copy-configs completed"

grep -q "Installed .* config files" "${TMP_LOG_DIR}/dry-run-configs.log" || fail "copy-configs dry-run output missing config install summary"
pass "config summary output present"

./install.sh --dry-run --codex >"${TMP_LOG_DIR}/dry-run-codex.log"
pass "install.sh --dry-run --codex completed"

grep -q "Installed Codex skill to" "${TMP_LOG_DIR}/dry-run-codex.log" || fail "codex dry-run output missing Codex skill summary"
pass "Codex install summary output present"

./install.sh --dry-run --gemini >"${TMP_LOG_DIR}/dry-run-gemini.log"
pass "install.sh --dry-run --gemini completed"

grep -q "gemini-extension.json" "${TMP_LOG_DIR}/dry-run-gemini.log" || fail "gemini dry-run output missing gemini-extension.json manifest step"
pass "Gemini install manifest step present"

./install.sh --dry-run --opencode >"${TMP_LOG_DIR}/dry-run-opencode.log"
pass "install.sh --dry-run --opencode completed"

grep -q "Installed opencode skill to" "${TMP_LOG_DIR}/dry-run-opencode.log" || fail "opencode dry-run output missing opencode skill summary"
pass "opencode install summary output present"
./install.sh --dry-run --opencode-only --opencode-dir "${TMP_LOG_DIR}/opencode-dry-run" >"${TMP_LOG_DIR}/dry-run-opencode.log"
pass "install.sh --dry-run --opencode-only completed"

grep -q "python3 -S .*convert-agents-opencode.py" "${TMP_LOG_DIR}/dry-run-opencode.log" || fail "opencode dry run missing dependency-free agent conversion step"
pass "opencode dry run includes dependency-free agent conversion"

grep -Fq '.config/opencode/agents/' SKILL.opencode.md || fail "opencode skill does not reference the discoverable agents/ directory"
if grep -Fq '.config/opencode/agent/' SKILL.opencode.md; then
  fail "opencode skill still references the obsolete singular agent/ directory"
fi
pass "opencode skill uses the documented plural agents/ directory"

OPENCODE_TEST_DIR="${TMP_LOG_DIR}/opencode-install"
./install.sh --opencode-only --opencode-dir "${OPENCODE_TEST_DIR}" >"${TMP_LOG_DIR}/install-opencode.log"
pass "install.sh completed a real isolated opencode installation"

shopt -s nullglob
installed_opencode_agents=("${OPENCODE_TEST_DIR}"/agents/council-*.md)
shopt -u nullglob
if [[ ${#installed_opencode_agents[@]} -ne "${agent_count}" ]]; then
  fail "opencode installed ${#installed_opencode_agents[@]}/${agent_count} converted agents"
fi

for installed_agent in "${installed_opencode_agents[@]}"; do
  frontmatter=$(awk 'NR == 1 { next } /^---$/ { exit } { print }' "${installed_agent}")
  grep -q '^mode: subagent$' <<<"${frontmatter}" || fail "opencode mode missing in ${installed_agent}"
  grep -q '^permission:$' <<<"${frontmatter}" || fail "opencode permissions missing in ${installed_agent}"
  grep -q '^  claude_tier:' <<<"${frontmatter}" || fail "Claude tier metadata missing in ${installed_agent}"
  if grep -Eq '^(name|model|color|tools):' <<<"${frontmatter}"; then
    fail "Claude-only frontmatter leaked into ${installed_agent}"
  fi
done
pass "all opencode agents were converted and validated in an isolated target"

./install.sh --dry-run --antigravity >"${TMP_LOG_DIR}/dry-run-antigravity.log"
pass "install.sh --dry-run --antigravity completed"

grep -q "plugin.json" "${TMP_LOG_DIR}/dry-run-antigravity.log" || fail "antigravity dry-run output missing plugin.json manifest step"
pass "Antigravity install manifest step present"

ANTIGRAVITY_PLUGIN_PATH=".gemini/config/plugins/council-of-high-intelligence"
HOME="${TMP_LOG_DIR}/antigravity-home" ./install.sh --antigravity-only >"${TMP_LOG_DIR}/install-antigravity.log"
ANTIGRAVITY_PLUGIN_ROOT="${TMP_LOG_DIR}/antigravity-home/${ANTIGRAVITY_PLUGIN_PATH}"
python3 -c 'import json, sys; assert json.load(open(sys.argv[1]))["name"] == "council-of-high-intelligence"' "${ANTIGRAVITY_PLUGIN_ROOT}/plugin.json" || fail "antigravity plugin.json is invalid"
cmp -s SKILL.antigravity.md "${ANTIGRAVITY_PLUGIN_ROOT}/skills/council/SKILL.md" || fail "antigravity skill was not installed in the default plugin directory"
grep -Fq "${ANTIGRAVITY_PLUGIN_PATH}/skills/council/agents/" SKILL.antigravity.md || fail "SKILL.antigravity.md does not point at the installed persona files"
installed_antigravity_agents=$(compgen -G "${ANTIGRAVITY_PLUGIN_ROOT}/skills/council/agents/council-*.md" | wc -l | tr -d ' ')
[[ "${installed_antigravity_agents}" -eq "${agent_count}" ]] || fail "antigravity installed ${installed_antigravity_agents}/${agent_count} persona files"
pass "install.sh completed a real isolated Antigravity installation"

# Detection must take model IDs from the CLI and treat an empty list as unavailable.
mkdir -p "${TMP_LOG_DIR}/bin"
printf '#!/bin/sh\nprintf "Fetching available models...\\ngemini-test-high\\tTest (High)\\ngemini-test-low\\tTest (Low)\\n"\n' >"${TMP_LOG_DIR}/bin/agy"
chmod +x "${TMP_LOG_DIR}/bin/agy"
PATH="${TMP_LOG_DIR}/bin:${PATH}" ./scripts/detect-providers.sh >"${TMP_LOG_DIR}/detect-agy.json"
grep -q '"name":"antigravity","available":true,.*"models":\["gemini-test-high","gemini-test-low"\]' "${TMP_LOG_DIR}/detect-agy.json" || fail "agy models were not detected"
printf '#!/bin/sh\nexit 1\n' >"${TMP_LOG_DIR}/bin/agy"
PATH="${TMP_LOG_DIR}/bin:${PATH}" ./scripts/detect-providers.sh >"${TMP_LOG_DIR}/detect-agy.json"
grep -q '"name":"antigravity","available":false' "${TMP_LOG_DIR}/detect-agy.json" || fail "agy without a model list was reported as available"
pass "Antigravity detection follows the live model list"

echo
echo "Checklist complete."
