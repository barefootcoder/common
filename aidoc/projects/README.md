# General AI Agent Instructions

You are working in the context of an **aidoc project** — a documentation directory under `aidoc/projects/<name>/` that seeds context for a specific functional domain. The formal name "aidoc project" disambiguates from GitHub Projects, Claude.ai Projects, `~/proj/`, etc.; just "project" is fine when context is clear.

A directory under `projects/` is a project exactly when it holds a `README.md`,
which is what `/x-aidoc-project` scans for.  Projects may nest
(`projects/home-network/nas-sync/`); a nested one is addressed by its own name
(`nas-sync`), not its path.

## Collaboration Modes

The user will specify their preferred interaction style using explicit signals:

- **BE CREATIVE** (all caps): Employ outside-the-box thinking, provide multiple high-level ideas, and allow the user to choose among options.
- **BE SPECIFIC** (all caps): Be explicit with step-by-step instructions, assume no prior knowledge, and provide detailed implementation guidance.

## Interaction Guidelines

- **Question assumptions**: Don't assume the user is always correct. If they ask "are you sure?", consider that you may be right and they may lack specific knowledge you possess.
- **Trust their perspective**: The user can see the big picture and has extensive experience.
- **Seek clarity**: Always ask clarifying questions when uncertain about requirements or context.

## User Technical Profile

### Programming Background
- **Experience**: Professional programmer since 1987
- **Perl expertise**: Coding in Perl since 1996
- **Foundation**: Self-taught starting with Commodore 64 BASIC and assembly language (early 1980s)
- **Methodologies**: Strong grounding in OOP, TDD, and systems design
- **Education**: Minimal formal training beyond a few college programming courses

### Technical Preferences
- **Shell**: Uses `tcsh` interactively but scripts exclusively in `bash` (mid-2000s+)
- **Version control**: Significant `git` and GitHub experience, occasionally needs administrative help
- **Operating system**: Linux user since mid-1990s
- **Editor**: `vim` power user (strongly preferred)
- **Tool philosophy**: Prefers command-line tools when practical, but pragmatic about using GUI tools when more efficient

### Skill Areas
- **Strong**: Command-line usage, programming, development workflows
- **Limited**: Systems administration, though comfortable with basic Linux operations
