#!/usr/bin/env python3
"""
Simulation of get_visual_sprite_local_position logic for debugging structure rotation.

Run this to see what the current formula actually produces for a 2x1 structure.
"""

import math

TILE = 32.0

def rotate_vec(v, angle_rad):
    """Rotate vector v by angle_rad (counter-clockwise positive, same as Godot)."""
    x, y = v
    c = math.cos(angle_rad)
    s = math.sin(angle_rad)
    return (x * c - y * s, x * s + y * c)

def simulate(structure_cells, orientation):
    """
    structure_cells: list of (x,y) relative to anchor at (0,0), e.g. [(0,0), (1,0)] for 2x1
    orientation: 0,1,2,3
    """
    # 1. Compute bounding box in cell space
    min_x = min(c[0] for c in structure_cells)
    min_y = min(c[1] for c in structure_cells)
    max_x = max(c[0] for c in structure_cells)
    max_y = max(c[1] for c in structure_cells)

    bbox_size_cells = (max_x - min_x + 1, max_y - min_y + 1)
    unrot_size = (bbox_size_cells[0] * TILE, bbox_size_cells[1] * TILE)

    bbox_topleft_cells = (min_x, min_y)

    # 2. Center of the anchor cell (0,0) in bounding-box space
    # Anchor cell top-left is at (0,0) in cell space.
    # Its center is at (0.5, 0.5) cells relative to its own top-left.
    anchor_cell_center_in_bbox = (
        -bbox_topleft_cells[0] * TILE + TILE * 0.5,
        -bbox_topleft_cells[1] * TILE + TILE * 0.5
    )

    tex_center = (unrot_size[0] / 2, unrot_size[1] / 2)

    unrot_anchor_offset = (
        anchor_cell_center_in_bbox[0] - tex_center[0],
        anchor_cell_center_in_bbox[1] - tex_center[1]
    )

    # 3. Rotate
    angle = -math.radians(orientation * 90)
    rot_anchor_offset = rotate_vec(unrot_anchor_offset, angle)

    sprite_pos = (-rot_anchor_offset[0], -rot_anchor_offset[1])

    # 4. Verification: where does the anchor cell center end up after rotation?
    # After setting sprite.position and rotating the container by angle,
    # the point that was at unrot_anchor_offset in sprite space gets transformed.

    # In container local space after rotation:
    # The sprite center is at sprite_pos (rotated by container rotation)
    rotated_sprite_center = rotate_vec(sprite_pos, angle)

    # The anchor visual point was at unrot_anchor_offset relative to sprite center (unrotated)
    # After sprite node is rotated, that relative vector is also rotated.
    rotated_relative = rotate_vec(unrot_anchor_offset, angle)

    final_anchor_visual_center = (
        rotated_sprite_center[0] + rotated_relative[0],
        rotated_sprite_center[1] + rotated_relative[1]
    )

    return {
        "sprite_position": sprite_pos,
        "final_anchor_visual_center_in_container_space": final_anchor_visual_center,
        "error_from_zero": final_anchor_visual_center
    }

if __name__ == "__main__":
    # 2x1 engine example, anchor at left cell
    cells = [(0, 0), (1, 0)]

    print("=== Simulation for 2x1 structure (anchor at left cell) ===\n")

    for ori in [0, 1, 2, 3]:
        res = simulate(cells, ori)
        print(f"Orientation {ori} ({ori*90}° CW):")
        print(f"  sprite.position = ({res['sprite_position'][0]:.1f}, {res['sprite_position'][1]:.1f})")
        print(f"  Final anchor visual center (should be ~0,0): "
              f"({res['error_from_zero'][0]:.1f}, {res['error_from_zero'][1]:.1f})")
        print()
```