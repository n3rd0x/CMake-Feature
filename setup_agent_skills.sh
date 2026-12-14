#!/usr/bin/env bash
# ************************************************************
# Make the agent skills of this repository visible to every agent.
#
# The skills live in .agents/skills/<name>/SKILL.md, which OpenCode,
# Codex and other agents read directly. This script adds:
#   - .claude/skills -> ../.agents/skills, for Claude Code.
#   - .agents/skills/<name> -> <submodule>/.agents/skills/<name>, for
#     every skill found in a checked out submodule, since agents only
#     look for skills up to the git root of the current repository.
#
# The created links are local: they are added to the repository's
# info/exclude, not to .gitignore, and never committed.
#
# Usage: ./setup_agent_skills.sh [--clean]
#   --clean  Remove the links this script creates.
# ************************************************************
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && git rev-parse --show-toplevel)"
cd "${ROOT}"

SKILLS_DIR=".agents/skills"
CLAUDE_LINK=".claude/skills"
EXCLUDE_FILE="$(git rev-parse --git-path info/exclude)"

clean=false
case "${1:-}" in
    "") ;;
    --clean) clean=true ;;
    -h | --help)
        sed -n '2,17p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
        exit 0
        ;;
    *)
        echo "Unknown option: $1 (use --help)" >&2
        exit 1
        ;;
esac

# Add a path to info/exclude once.
exclude() {
    mkdir -p "$(dirname "${EXCLUDE_FILE}")"
    touch "${EXCLUDE_FILE}"
    grep -qxF "/$1" "${EXCLUDE_FILE}" || echo "/$1" >>"${EXCLUDE_FILE}"
}

# Create or refresh a symlink; never replace a real file or directory.
link() {
    local target="$1" path="$2"
    if [[ -e "${path}" && ! -L "${path}" ]]; then
        echo "skip   ${path} (exists and is not a symlink)" >&2
        return
    fi
    mkdir -p "$(dirname "${path}")"
    ln -sfn "${target}" "${path}"
    exclude "${path}"
    echo "link   ${path} -> ${target}"
}

# Remove a symlink created by this script.
unlink_path() {
    local path="$1"
    if [[ -L "${path}" ]]; then
        rm "${path}"
        echo "remove ${path}"
    fi
}

# Skills of submodules: <submodule path> <skill name> per line.
submodule_skills() {
    git submodule --quiet foreach --recursive 'echo "$displaypath"' 2>/dev/null |
        while read -r sub; do
            [[ -d "${sub}/${SKILLS_DIR}" ]] || continue
            for skill in "${sub}/${SKILLS_DIR}"/*/; do
                [[ -f "${skill}SKILL.md" ]] && echo "${sub} $(basename "${skill}")"
            done
        done
}

if ${clean}; then
    unlink_path "${CLAUDE_LINK}"
    for path in "${SKILLS_DIR}"/*; do
        # Only links that point into a submodule were created here.
        [[ -L "${path}" ]] && unlink_path "${path}"
    done
    exit 0
fi

mkdir -p "${SKILLS_DIR}"

while read -r sub name; do
    [[ -n "${sub}" ]] || continue
    # Relative to .agents/skills.
    link "../../${sub}/${SKILLS_DIR}/${name}" "${SKILLS_DIR}/${name}"
done < <(submodule_skills)

link "../${SKILLS_DIR}" "${CLAUDE_LINK}"

echo "Skills:"
for skill in "${SKILLS_DIR}"/*/; do
    [[ -f "${skill}SKILL.md" ]] && echo "  $(basename "${skill}")"
done
