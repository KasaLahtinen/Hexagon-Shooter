shader_type canvas_item;

void fragment() {
    // 1. Scrolling scanlines using screen coordinates
    float scanline = sin(SCREEN_UV.y * 400.0 - TIME * 8.0) * 0.08;
    
    // 2. High-frequency static noise
    float noise = fract(sin(dot(SCREEN_UV, vec2(12.9898, 78.233))) * 43758.5453);
    noise = (noise - 0.5) * 0.08;
    
    // 3. Diagonal glass/gloss reflection sweeping across
    float highlight_wave = sin(SCREEN_UV.x * 20.0 + SCREEN_UV.y * 20.0 + TIME * 3.0);
    // Sharpen the wave to a small band
    float highlight = pow(max(0.0, highlight_wave), 20.0) * 0.3;
    
    vec4 base_color = COLOR;
    
    // Apply all effects to the RGB channels
    base_color.rgb += scanline;
    base_color.rgb += noise;
    base_color.rgb += highlight;
    
    COLOR = base_color;
}
