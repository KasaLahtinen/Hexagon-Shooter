# Hexagon Shooter: Game Design Document

**1. Introduction**

Hexagon Shooter is a fast-paced, skill-based arcade game where players control a rotating hexagon to defend against incoming projectiles of varying colors. The objective is to align the hexagon's faces with the projectiles' colors to destroy them and earn points. Mismatched projectiles damage the hexagon, and the game ends when its core is exposed and hit.

**2. Core Gameplay Mechanics**

*   **Hexagon Control:** The player controls a central hexagon with six faces. Rotation is controlled via touch input (swiping or tapping).
*   **Projectile Spawning:** Projectiles spawn randomly from different directions around the hexagon, following defined patterns.
*   **Color Matching:** Aligning a hexagon face with a projectile of the same color destroys the projectile and awards points.
*   **Damage System:** Incorrectly aligned projectiles damage the corresponding hexagon face, reducing its health layers.
*   **Core Exposure:** When a face's health is depleted, the core behind that face is exposed. The core is a central area within the hexagon that becomes increasingly vulnerable as faces are destroyed.
*   **Game Over:** The game ends when a projectile hits the exposed core of the hexagon.
*   **Scoring and Combos:** Consecutive correct hits build up combo bonuses, significantly increasing score multipliers.

**3. Development Milestones**

*   **Milestone 1: Core Gameplay Mechanics:**
    *   ~~Implement touch controls for hexagon rotation.~~
    *   ~~Implement projectile spawning, movement, and collision detection.~~
    *   ~~Implement a basic scoring system.~~
*   **Milestone 2: Visual Elements:**
    *   ~~Implement visual representation of face health (e.g., depleting bars, color changes).~~
    *   ~~Create distinct visual effects for correct/incorrect projectile interactions (e.g., particle effects, flashes).~~
    *   ~~Design the game arena's aesthetics (backgrounds, lighting, etc.).~~
*   **Milestone 3: Dynamic Music System (In-Godot Implementation):**
    *   ~~Implement dynamic background music using Godot's built-in audio tools (AudioStreamPlayer, Timers).~~
    *   ~~Implement music changes based on gameplay events (combo streaks, game speed, near-death situations).~~
*   **Milestone 4: User Interface (UI) Design:**
    *   ~~Create a clear and informative score display.~~
    *   ~~Design visual health indicators for each hexagon face.~~
    *   ~~Design and implement main menu, pause menu, and game over screen.~~
*   **Milestone 5: Difficulty Balancing & Game Progression:**
    *   ~~Implement increasing projectile speed and frequency over time.~~
    *   ~~Introduce more complex projectile patterns as the player progresses (e.g., curves, homing projectiles).~~
    *   ~~Consider reducing the initial health of hexagon faces as difficulty increases.~~
*   **Milestone 6: Highscore and Networking:**
    *   Implement local and global high score tracking.
    *   Implement server-side validation and security measures to prevent cheating.
*   **Milestone 7: Polish and Final Touches:**
    *   Add polished visual effects, animations, and camera transitions.
    *   Implement sound effects for projectiles, damage, scoring, and UI interactions.
    *   ~~Consider implementing power-ups (e.g., temporary shield, slow motion, color change).~~
*   **Milestone 8: Playtesting & Quality Assurance:**
    *   Conduct thorough testing for bugs and performance issues.
    *   Adjust difficulty based on player feedback.

**4. Technical Specifications**

*   **Engine:** Godot Engine (latest stable version)
*   **Programming Language:** GDScript
*   **Audio/Visual Assets:** Custom-designed assets.
*   **Music Generation:** Procedural music generated within Godot using AudioStreamPlayer, Timers, and potentially simple algorithms with AudioStreamGenerator.
*   **Networking:** Secure online high score tracking using HTTPS and server-side validation.

**5. Gameplay Details**

*   **Hexagon Face and Layer Mechanics:** Each face has multiple health layers, represented visually. A hit removes a layer; when all layers are gone, the core is exposed. *(Update: The finalized game will use multiple concentric layers of faces around the core, similar to Breakout in a hexagon arrangement. Projectiles must penetrate outer layers to reach inner layers.)*
*   **Projectile Behavior:**
    *   Projectiles spawn randomly from different directions.
    *   Projectile patterns:
        *   Straight lines (varying speeds).
        *   Curves (varying curvature).
        *   Homing projectiles (tracking the hexagon).
    *   Projectile speed and frequency increase with game progression.
*   **Losing Condition:** A projectile hitting the exposed core results in game over.
*   **Scoring and Combo Bonuses:** Consecutive correct hits increase a combo multiplier, awarding more points. The multiplier resets upon a missed hit.

**6. Project Structure and Implementation Details**

This section details the project's structure within Godot and the implementation details of key game mechanics.

**6.1 Project File Structure (Godot's File System)**

```
HexagonShooter/
├── scenes/
│   ├── main_scene.tscn        # Main game scene
│   ├── hexagon.tscn           # Hexagon player scene
│   ├── face.tscn              # Face scene
│   ├── projectile.tscn        # Projectile scene
│   └── ui.tscn                # User interface CanvasLayer (HUD, Menus)
├── scripts/
│   ├── main_scene.gd        # Script for the main game logic
│   ├── hexagon.gd           # Script for hexagon controls and procedural generation
│   ├── face.gd              # Script for face health, healing, and damage
│   ├── projectile.gd        # Script for projectile behavior
│   ├── ui.gd                # Script for UI elements and game state
│   └── global/              # Autoload scripts
│       ├── palette.gd       # Theme configuration and palette swapping
│       └── synth_engine.gd  # Procedural audio synthesis (Milestone 3)
├── resources/               # Godot resources defining projectile types
├── assets/
│   └── face_shader.gdshader # Procedural glass/noise ShaderMaterial
└── project.godot            # Godot project file
```

**6.2 Core Nodes and Scene Structure**

*   **`main_scene.tscn` (Main Game Scene):**
    *   `Node2D` (Root)
        *   `Camera2D`
        *   `Hexagon` (Instance of the hexagon scene)
        *   `Projectiles` (Node2D parent for dynamic projectile spawning)
        *   `UI` (CanvasLayer for UI elements, process mode: Always)
        *   `ProjectileTimer` (For spawning projectiles)

*   **`hexagon.tscn` (Hexagon Scene):**
    *   `Node2D` (Root)
        *   `Faces` (Node2D Parent for procedurally generated face concentric layers)
        *   `Core` (Area2D for detecting hits on the exposed center)
            *   `CollisionShape2D` (Static CircleShape2D)

*   **`face.tscn` (Face Scene):**
    *   `Area2D` (Root)
        *   `Polygon2D` (Procedural shape with ShaderMaterial attached)
        *   `CollisionPolygon2D`

*   **`projectile.tscn` (Projectile Scene):**
    *   `Area2D` (Root)
        *   `CollisionShape2D`
        *   `Polygon2D` (Procedural diamond shape with ShaderMaterial)
        *   `Trail` (GPUParticles2D for light trails)

*   **`ui.tscn` (UI Scene):**
    *   `CanvasLayer` (Root)
        *   `HUD` (Score and Combo tracking during gameplay)
        *   `MainMenu` (Play and Theme buttons)
        *   `GameOverMenu` (Final score and Retry button)

**6.3 Key Scripts and Their Responsibilities:**

*   **`main_scene.gd`:** Coordinates signal routing between UI and Hexagon, instantiates projectiles, and handles combo multipliers.
*   **`hexagon.gd`:** Procedurally generates layers of `face.tscn` instances in rings. Handles touch input rotation (`InputEventScreenTouch`), global color updating when the palette changes, and detecting hits on the static central `Core` area.
*   **`face.gd`:** Manages the health of the individual face segment. Triggers damage flashes, additive blend particles, and emits signals for matches, mismatches, or destruction. Also handles the healing loop when a damaged face blocks a matching color.
*   **`projectile.gd`:** Uses `ProjectileData` resources to move toward the `global_position` of its assigned target. Updates its `Polygon2D` color and `Trail` particle color dynamically.
*   **`ui.gd`:** Manages state pausing (`get_tree().paused`), updates HUD elements, and controls menu visibility.
*   **`palette.gd`:** Global static class (`class_name Palette`) holding dictionaries of Color themes (Synthwave, Cyberpunk, Pastel).
*   **`synth_engine.gd` (Autoload):** Procedural audio system generating soundwaves and music based on the object-pooling pattern.

**6.4 Core Implementation Details**

*   **Core Collision:** The `hexagon.tscn` contains an `Area2D` named "Core Area" with a ~~`CollisionPolygon2D`~~ static `CircleShape2D`. This represents the core's collision area. Initially, this polygon covers the central part of the hexagon.
*   **Face Destruction and Core Expansion:** When a face's health reaches zero (handled in the `face.gd` script), the following happens:
    1.  The `face.gd` script ~~notifies the parent `hexagon.gd` script~~ emits a `face_destroyed` signal to notify the parent `hexagon.gd` script about the face's destruction.
    2.  The `hexagon.gd` script marks the face as destroyed ~~and calls a function to update the core's collision shape.~~
    3.  ~~The `update_core_collision_shape()` function in `hexagon.gd` dynamically modifies the `CollisionPolygon2D` of the "Core Area" to include the area previously covered by the destroyed face. This effectively expands the core's collision area. This can be done by transforming the points of the face's collision polygon to the hexagon's local space and adding them to the core's polygon. Duplicate points should be removed to avoid issues.~~
    *(Update: Dynamic core expansion has been scrapped. The core utilizes a static `CircleShape2D` in the center. This naturally supports the layered "Breakout-style" faces, allowing projectiles to physically travel through gaps in the outer layers to reach inner layers, only triggering Game Over when the true center is struck.)*
*   **Game Over Logic:** The `body_entered` signal of the "Core Area" `Area2D` is connected to a function in `hexagon.gd`. This function checks if the colliding body is a projectile. If it is, it emits the `game_over` signal (listened to by `main_scene.gd` to pause the tree) and the game over logic is executed (e.g., displaying the game over screen, resetting the game).

**7. Open Issues and Future Considerations**

*   **Power-Up Design:** Specific power-up mechanics need further design.
*   **UI/UX Refinement:** More detailed UI mockups should be created.
*   **Procedural Music Algorithms:** The precise algorithms for procedural music generation need to be finalized.
