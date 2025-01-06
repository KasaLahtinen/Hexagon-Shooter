# Hexagon Shooter: Game Design Document

**1. Introduction**

Hexagon Shooter is a fast-paced, skill-based arcade game where players control a rotating hexagon to defend against incoming projectiles of varying colors. The objective is to align the hexagon's faces with the projectiles' colors to destroy them and earn points. Mismatched projectiles damage the hexagon, and the game ends when its core is exposed and hit.

**2. Core Gameplay Mechanics**

*   **Hexagon Control:** The player controls a central hexagon with six faces. Rotation is controlled via touch input (swiping or tapping).
*   **Projectile Spawning:** Projectiles spawn randomly from different directions around the hexagon, following defined patterns (see Gameplay Details).
*   **Color Matching:** Aligning a hexagon face with a projectile of the same color destroys the projectile and awards points.
*   **Damage System:** Incorrectly aligned projectiles damage the corresponding hexagon face, reducing its health layers.
*   **Game Over:** The game ends when a projectile hits the exposed core of the hexagon (after all health layers of a face are depleted).
*   **Scoring and Combos:** Consecutive correct hits build up combo bonuses, significantly increasing score multipliers.

**3. Development Milestones**

*   **Milestone 1: Core Gameplay Mechanics:**
    *   Implement touch controls for hexagon rotation.
    *   Implement projectile spawning, movement, and collision detection.
    *   Implement a basic scoring system.
*   **Milestone 2: Visual Elements:**
    *   Implement visual representation of face health (e.g., depleting bars, color changes).
    *   Create distinct visual effects for correct/incorrect projectile interactions (e.g., particle effects, flashes).
    *   Design the game arena's aesthetics (backgrounds, lighting, etc.).
*   **Milestone 3: Dynamic Music System (In-Godot Implementation):**
    *   Implement dynamic background music using Godot's built-in audio tools (AudioStreamPlayer, Timers).
    *   Implement music changes based on gameplay events (combo streaks, game speed, near-death situations).
*   **Milestone 4: User Interface (UI) Design:**
    *   Create a clear and informative score display.
    *   Design visual health indicators for each hexagon face.
    *   Design and implement main menu, pause menu, and game over screen.
*   **Milestone 5: Difficulty Balancing & Game Progression:**
    *   Implement increasing projectile speed and frequency over time.
    *   Introduce more complex projectile patterns as the player progresses (e.g., curves, homing projectiles).
    *   Consider reducing the initial health of hexagon faces as difficulty increases.
*   **Milestone 6: Highscore and Networking:**
    *   Implement local and global high score tracking.
    *   Implement server-side validation and security measures to prevent cheating.
*   **Milestone 7: Polish and Final Touches:**
    *   Add polished visual effects, animations, and camera transitions.
    *   Implement sound effects for projectiles, damage, scoring, and UI interactions.
    *   Consider implementing power-ups (e.g., temporary shield, slow motion, color change).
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

*   **Hexagon Face and Layer Mechanics:** Each face has multiple health layers, represented visually. A hit removes a layer; when all layers are gone, the core is exposed.
*   **Projectile Behavior:**
    *   Projectiles spawn randomly from different directions.
    *   Projectile patterns:
        *   Straight lines (varying speeds).
        *   Curves (varying curvature).
        *   Homing projectiles (tracking the hexagon).
    *   Projectile speed and frequency increase with game progression.
*   **Losing Condition:** A projectile hitting the exposed core results in game over.
*   **Scoring and Combo Bonuses:** Consecutive correct hits increase a combo multiplier, awarding more points. The multiplier resets upon a missed hit.

**6. Project Structure and Core Nodes**

This section outlines the proposed project structure within Godot and the core nodes that will be used.

**6.1 Project File Structure (Godot's File System)**

```
HexagonShooter/
├── scenes/
│   ├── main_scene.tscn        # Main game scene
│   ├── hexagon.tscn           # Hexagon player scene
│   ├── projectile.tscn        # Projectile scene
│   ├── ui.tscn                # User interface scene
│   ├── menu.tscn              # Menu scenes (main menu, pause menu, etc.)
│   └── game_over.tscn       # Game over scene
├── scripts/
│   ├── main_scene.gd        # Script for the main game logic
│   ├── hexagon.gd           # Script for hexagon controls and logic
│   ├── projectile.gd        # Script for projectile behavior
│   ├── ui.gd                # Script for UI elements
│   ├── music_manager.gd     # Script for procedural music
│   └── highscore_manager.gd # Script for high score management
├── assets/
│   ├── sprites/            # Sprites for hexagon, projectiles, backgrounds
│   ├── audio/              # Sound effects and music samples
│   └── fonts/              # Fonts for UI
└── project.godot           # Godot project file
```

**6.2 Core Nodes and Scene Structure**

*   **`main_scene.tscn` (Main Game Scene):**

    *   `Node2D` (Root)
        *   `Camera2D` (For camera control)
        *   `ParallaxBackground` (For background scrolling/effects)
        *   `Hexagon` (Instance of the hexagon scene)
        *   `Node2D` (Projectiles - Parent node to manage projectiles)
        *   `UI` (Instance of the UI scene)
        *   `MusicManager` (Node to manage procedural music)
        *   `Timer` (For spawning projectiles)

*   **`hexagon.tscn` (Hexagon Scene):**

    *   `Area2D` (Root - For collision detection)
        *   `Sprite` (For the hexagon's visual representation)
        *   `CollisionPolygon2D` (For precise collision detection)
        *   `Node2D` (Faces - Parent node for the hexagon faces)
            *   `Sprite` (For each face of the hexagon; could be children of Area2D for face-specific collision)

*   **`projectile.tscn` (Projectile Scene):**

    *   `Area2D` (Root - For collision detection)
        *   `Sprite` (For the projectile's visual representation)
        *   `CollisionShape2D` (For collision detection)

*   **`ui.tscn` (UI Scene):**

    *   `CanvasLayer` (Root)
        *   `Label` (For score display)
        *   `TextureProgress` or custom UI elements (For health indicators)
        *   Other UI elements as needed

*   **`MusicManager` Node:**

    *   `Node` (Root)
        *   `AudioStreamPlayer` (Multiple instances for different music layers/samples)
        *   `Timer` (For triggering music events)

**6.3 Key Scripts and Their Responsibilities:**

*   **`main_scene.gd`:** Manages game state, spawns projectiles, handles collisions between projectiles and the hexagon, updates the score, manages game over conditions.
*   **`hexagon.gd`:** Handles hexagon rotation based on touch input, manages hexagon face health, detects collisions with projectiles.
*   **`projectile.gd`:** Controls projectile movement, handles collision with the hexagon.
*   **`ui.gd`:** Updates UI elements (score, health).
*   **`music_manager.gd`:** Triggers music loops/samples based on game events, manages music intensity.
*   **`highscore_manager.gd`:** Manages local and online high scores.

**7. Open Issues and Future Considerations**

*   **Power-Up Design:** Specific power-up mechanics need further design.
*   **UI/UX Refinement:** More detailed UI mockups should be created.
*   **Procedural Music Algorithms:** The precise algorithms for procedural music generation need to be finalized.
