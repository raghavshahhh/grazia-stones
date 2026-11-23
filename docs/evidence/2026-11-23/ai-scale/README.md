# AI Studio scale test (2026-11-23, branch fix/ai-viz-scale)

**Test photos:** 5 rooms.
- Exterior: room1 is a house front, room2 is a building facade.
- Interior: room3 living room, room4 bedroom, room5 empty room.

**Stones:** real catalogue photos.
- Golden Hexa, 200 × 231 mm
- Fluid Wave, 600 × 1200 mm
- Flute Fusion, 300 × 300 mm

**Runs:** all through the real endpoint as the qa.store test account.
- **before:** production prompt (old)
- **after:** new prompt, no wall size
- **wall:** new prompt plus the wall size a user would type (estimates: 13×10 ft, 20×8 m, 15×9 ft, 12×9 ft, 16×9 ft)
- **pro:** new prompt plus wall size, on gemini-3-pro-image (rooms 1 and 4 only)

Files:
- `roomN-original-before-after.jpg` shows original | before | after.
- `roomN-compare.jpg` shows before | after | wall (| pro).

## Reading

**Bedroom (room4), Golden Hexa across the ~1.6 m headboard:**

| Run | Pieces across |
|---|---|
| before | ~4.5 |
| after | ~5 |
| wall | ~6.5 |
| pro | ~5.5 |
| real | ~8 |

**House (room1):** pieces shrink from before to after to wall.
- Pro drew the right size but only clad the stone base, not the main wall.

**Rooms 2, 3 and 5:**
- after and wall give denser, more realistic patterns.
- before painted the door in room5 and turned room2's white sky blue. The new prompt keeps both.

**Pro model:** about 2x slower (17-21 s vs 11-12 s), not clearly better, and picked the wrong surface once.

**Conclusion:**
- The new prompt plus the wall size is the clear improvement.
- Keep gemini-3.1-flash-image first.
- Small pieces (hexa) still render about 20-25% large with wall size, and more without it. The disclaimer and the AR view cover that gap.
