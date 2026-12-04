#version 330
in vec2 texCoords;
in vec3 surfaceNormal;
uniform sampler2D Texture;
uniform vec3 AmbientColour;
uniform vec3 Light0Direction;
uniform vec3 Light0Colour;
uniform vec3 Light1Direction;
uniform vec3 Light1Colour;
uniform vec3 Light2Direction;
uniform vec3 Light2Colour;
uniform vec3 Light3Direction;
uniform vec3 Light3Colour;
uniform vec3 Light4Direction;
uniform vec3 Light4Colour;
uniform float Alpha = 1.0;
out vec4 fragColor;

vec3 directLight(vec3 normal, vec3 direction, vec3 colour) {
    float lengthSquared = dot(direction, direction);
    return colour * max(0.0, dot(normal, direction) * inversesqrt(max(lengthSquared, 0.0001)));
}

void main() {
    vec3 normal = normalize(surfaceNormal);
    vec3 light = max(AmbientColour, vec3(0.10));
    light += directLight(normal, Light0Direction, Light0Colour);
    light += directLight(normal, Light1Direction, Light1Colour);
    light += directLight(normal, Light2Direction, Light2Colour);
    light += directLight(normal, Light3Direction, Light3Colour);
    light += directLight(normal, Light4Direction, Light4Colour);
    fragColor = vec4(texture(Texture, texCoords).rgb * min(light, vec3(1.0)), Alpha);
}
