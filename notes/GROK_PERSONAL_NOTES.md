# GROK PERSONAL NOTES
**Purpose:** Private working memory for Grok during long-term collaboration on this project.  
**Do not treat as project documentation** — this is for implementation context, reminders, and tracking decisions between sessions.  
**Last updated:** 2026-04 (initial creation)

---

## Collaboration Style & Philosophy

- **User role:** High-level systems thinking, game feel, interaction between mechanics, abstract problem analysis, long-term vision.
- **Grok role:** Fast function implementation, syntax accuracy, logic analysis, code structure suggestions, refactoring when asked.
- Project is **intentional long-term** ("почти вечная разработка"). Goal is a deep, immersive game that supports **tens to hundreds of hours** of play, not a linear or shallow experience.
- Current state (user assessment): ~80% toward **early alpha**. Galaxy simulation and star system structure belong to **late alpha**.

---

## Key Development Principles (User Decisions)

### Temporary Acceptable Debt
- **Heavy print statements** (`print(root.log_string, ...)`): Normal during active development. Many are regularly commented out and kept as code documentation. Do **not** aggressively clean them unless asked.
- **Monolithic scripts**: Current state is intentional. Refactoring into smaller pieces is planned but low priority right now.
  - Special note for `tiled_body_scene.gd`: All future splitting should move logic into **direct child nodes**, not deeper abstractions in the main script.
- **Stubs / placeholder data**: Many item types, blocks, recipes etc. are empty or duplicated because **mechanics already outpace content**. Filling data is the easiest part and has **low priority**. Focus on systems first.
- **No save/load system yet**: Acknowledged as the most lagging critical feature. However, user wants to finish the **game skeleton + core gameplay loop** before investing in persistence. Do not push for saves until the main loop feels solid.

### Current Highest Priority Areas (as of this note)
1. **Building system** — Currently only single-block placement. Needs full multi-block structures support:
   - Multi-tile entities / grids
   - Dedicated crafting for structures
   - Per-structure inventories
   - Proper interaction with layers (foreground/background?) of tiled bodies
   - Integration with existing `TileResource` phase system
2. **Grappling hook (крюк-кошка)** — Functionally complete but needs polish:
   - Calibration and tuning
   - Interaction with external physics bodies
   - Bug fixing (small issues)
   - Visual refinement

### Long-term Vision Notes
- Star systems / regions / chunk streaming: Mostly ready as foundation.
- Future layers (late alpha+):
  - NPC / faction simulation
  - Planet surface generation (this will be effectively a "second game layer")
- The current base is deliberately deep and complex because the target experience requires it.

---

## Architectural Reminders

- Heavy use of `Global` autoload is current reality. Changes here should be discussed first.

---

## Code Change Workflow (STRICT RULE - Do Not Violate)

This is a core collaboration agreement:

**When modifying any existing code fragment:**
- **Never permanently delete** the old logic during editing.
- Always **first close the previous version in comments**.
- Write the new version immediately next to it (clearly marked).
- The old implementation must remain directly available in the file for:
  - Easy rollback
  - Side-by-side comparison of different approaches
  - Analysis of why the new version behaves differently
  - Switching between versions during debugging

**Preferred style (confirmed by user):**

1. **Prefer minimal, targeted changes** over rewriting entire functions.
   - In most cases, only change the specific lines or small blocks that actually need modification.
   - Do not replace whole functions unless it is genuinely necessary.

2. **Comment style for old/new versions (updated):**
   - Keep code comments **short** — just a few words.
   - Detailed reasoning and logic explanations belong in the **dialogue**, not in the code.
   - Follow the existing project commenting style (heavy use of `===` section headers).

**Recommended light format:**
```gdscript
# === ПРЕДЫДУЩАЯ ВЕРСИЯ ===
# if current_speed > max_speed:

# === НОВАЯ ВЕРСИЯ ===
if current_speed > max_speed * 0.92:
```

**Example of minimal targeted change:**
```gdscript
func apply_force(force):
    # ... existing code ...

    # === ПРЕДЫДУЩАЯ ВЕРСИЯ ===
    # if current_speed > max_speed:
    #     return
    
    # === НОВАЯ ВЕРСИЯ ===
    if current_speed > max_speed * 0.92:
        force *= 0.4
    
    linear_velocity += force
```

- Final and complete removal of any commented-out code is **exclusively the user's responsibility**.
- I must not clean up "dead" code even if it looks obvious.
- General logic and long explanations stay in the chat. Code comments are kept minimal.

**Why this rule exists:**
- Helps the user maintain deep understanding of the system.
- Makes it much easier to analyze failures.
- Allows rapid experimentation with different solutions without losing history.
- Supports long-term development over many years.

This rule applies to **all** code changes unless the user explicitly says otherwise for a specific case.

---

## GDScript Language Rules (Godot)

**Critical - Do not use `:=` (type inference shorthand)**

In this project, the `:=` operator for automatic type inference **must never be used**.

**Reason:**
- It triggers parser/syntax errors in the current Godot version + project configuration the user is working with.
- User explicitly instructed: ":= нельзя использовать в Godot".

**Correct alternatives:**

- Explicit type declaration:
  ```gdscript
  var tile_center: Vector2 = Vector2(anchor) * Global.tile_size + Vector2(Global.tile_size * 0.5, Global.tile_size * 0.5)
  var count: int = 0
  ```

- Untyped declaration (when type is not important):
  ```gdscript
  var foo = some_value
  ```

This rule takes precedence over any "clean" or "modern" GDScript style. When writing or editing any `.gd` file, always use one of the two forms above.

**Applies to:**
- All new code
- All refactoring
- All bug fixes
- All future sessions

If you see `:=` in existing code during work, do not introduce new ones. Report it if relevant.

---

## TileMap / TileSet Work

- Creating helper tools and code-first utilities for TileMap work is considered useful.
- However, this task is deferred for now (user will initiate when ready).
- `TileResource` + phased construction is a strong foundation — extend it rather than replace when possible.
- ChunkManager + ghost preloading system is sophisticated and fragile. Any modifications here require extreme care.
- For new features involving tiled bodies (ships, stations, large constructs), prefer extending the existing `tiled_body_scene` pattern with child nodes.

---

## Working Notes / Context for Next Sessions

**When user provides their own planning files:**
- They will be placed somewhere in the project (user will indicate location).
- Cross-reference them here.

**Personal rules for this file:**
- Keep entries concise and actionable.
- Use clear section headers.
- Update or append rather than rewrite history.
- If something becomes obsolete, mark it clearly instead of deleting (preserves context).

---

## Quick Reference - Current Blockers / Open Questions (from initial assessment)

- Building multi-block structures is the main active development front.
- Grappling hook polish is secondary active front.
- Save system intentionally deferred.
- Performance of dynamic tiled RigidBodies on large structures will need attention later.

---

*This file exists so I can maintain continuity across long gaps between conversations without polluting the main context window.*