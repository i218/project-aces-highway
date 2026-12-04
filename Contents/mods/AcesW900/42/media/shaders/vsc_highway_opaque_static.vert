#version 330
layout(location=0) in vec3 vertex;
layout(location=1) in vec3 normal;
// Imported static meshes bind their first UV channel immediately after the normal.
layout(location=2) in vec2 uv;
uniform mat4 ModelViewProjection;
uniform mat4 transform;
uniform float targetDepth = 0.5;
out vec2 texCoords;
out vec3 surfaceNormal;

void main() {
    texCoords = uv;
    surfaceNormal = mat3(transform) * normal;
    vec4 position = ModelViewProjection * transform * vec4(vertex, 1.0);
    position.z += (targetDepth - 0.5) * 2.0;
    gl_Position = position;
}
