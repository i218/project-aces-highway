#version 330
in vec2 texCoords;
uniform sampler2D Texture;
uniform float Alpha = 1.0;
out vec4 fragColor;

void main() {
    fragColor = vec4(texture(Texture, texCoords).rgb, Alpha);
}
