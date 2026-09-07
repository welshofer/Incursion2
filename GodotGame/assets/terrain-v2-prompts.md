# Terrain materials v2

Generated with the built-in image generation tool, 2026-09-07.
Style reference: Resources/Sprites/TankArena/Revival/keyart.png.

## Base color

Use case: stylized-concept. Asset type: production terrain base-color texture atlas for Incursion 2, an isometric armored combat game. The attached image is STYLE REFERENCE ONLY: its weathered realistic stone, olive vegetation, brown earth and military mood. Generate a new 2048x2048 square image split precisely into FOUR seamless square texture quadrants, no margins, dividers, labels, lettering, objects, tanks, buildings, perspective, baked shadows or directional lighting. Each quadrant is a flat orthographic scan of a ground material with uniformly even diffuse lighting and small believable details. TOP LEFT: worn grey warm cobblestone/concrete roadway, irregular cracked slabs, gritty fine gravel. TOP RIGHT: compact dry brown earth, subtle ruts, scattered tiny stones, no large tracks. BOTTOM LEFT: patchy low olive grass, moss and tiny dry leaves mixed with soil, no trees. BOTTOM RIGHT: damp riverbank gravel with grey rounded pebbles, dark earth and sparse green moss, no visible water. Photorealistic material microdetail, high fidelity, muted natural palette that matches the reference. No large contrast seams, each quadrant must tile continuously at its own four boundaries. Fill entire image edge to edge. Output only the material atlas.

## Normal map

Create a tangent-space normal-map companion texture for the supplied terrain base-color atlas, preserving every material quadrant and surface-feature position exactly. 2048x2048 square. This is a technical game-engine texture, not an illustration: flat surfaces RGB (128,128,255), OpenGL normal orientation (+Y green up), shallow cracks recessed, gravel rounded, subtle grass/soil relief. Same four equal quadrants, no margins/labels/borders/text, no diffuse colors, no lighting, no shadows. No change to composition, scale or texture locations. Normal detail must stay restrained to avoid noisy sparkling at an isometric camera. Output only the purple-blue normal map.

## Roughness

Technical texture conversion, not an illustration. Produce a grayscale PBR roughness-map companion to the supplied 2048x2048 terrain atlas. Preserve exact positions and scale of all features and all four equal quadrants. White means rough; black means smooth. Top-left roadway predominantly pale grey with slightly smoother slab faces and rough bright grit/cracks. Top-right dry soil pale grey/white. Bottom-left grass/moss pale grey/white with organic variation. Bottom-right damp riverbank gravel medium grey with smoother darker rounded pebble faces and rougher soil. No color, no labels, no text, no borders, no specular lighting or directional shadows, no perspective. Entire image edge to edge. Subtle contrast; appropriate for a realistic isometric combat game.
