# ETERNAL inventory visual system

No pixel art, no KayKit renders, no generic template used as final UI. Previous interface packs are retained under quarantine/ui_reference for inspection only. New thumbnails must depict the exact in-game model.

The item list contains 56 sources. render_item_icons.gd creates a transparent 512x512 studio render using 3D lighting, an orthographic camera fitted to each model and antialiasing. A render report verifies PNG dimensions and nonempty alpha bounds; visual quality still requires review. Rarity backgrounds and frames are separate UI layers, not baked into images. No synthetic silhouettes or placeholder text may be passed off as rendered item art.

Use a consistent dark navy/charcoal palette, antique brass trim, restrained rarity accents, comfortable touch targets, responsive layout and rich item information. Show a character equipment preview, inventory filters, accessible contrast, health/mana/stamina and item details. Do not equate render counts with visual approval or final gameplay.

The CI workflow runs the renderer and records outcomes. The demo UI (when available) is isolated from gameplay, with sample data explicitly marked as such.
