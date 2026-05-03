shader_type canvas_item;

void fragment() {
    // A rapid pulsating neon glow effect
    float pulse = sin(TIME * 12.0) * 0.2 + 0.9;
    
    // Sweeping energetic wave
    float highlight_wave = sin(SCREEN_UV.x * 30.0 + SCREEN_UV.y * 30.0 - TIME * 15.0);
    float highlight = pow(max(0.0, highlight_wave), 8.0) * 0.7;
    
    // High frequency energetic noise
    float noise = fract(sin(dot(SCREEN_UV, vec2(12.9898, 78.233))) * 43758.5453);
    noise = (noise - 0.5) * 0.15;
    
    vec4 base_color = COLOR;
    
    // Apply overdrive for WorldEnvironment glow
    base_color.rgb *= pulse;
    base_color.rgb += highlight;
    base_color.rgb += noise;
    
    // Ensure the color goes slightly out of bounds (HDR) to trigger Godot's Glow
    base_color.rgb *= 1.2;
    
    COLOR = base_color;
}
