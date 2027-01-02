shader_type canvas_item;
// Canvas lights may illuminate the existing grade.
#include "res://assets/vau/grade.gdshaderinc"
uniform int sky;
uniform float time;
uniform bool ruin_grade = false;
uniform float dapple = 0.; // R10-A: how much darker than its neighbour a tree may be, by where it stands
varying float dark;
varying vec2 world;

void vertex() {
 world = (MODEL_MATRIX * vec4(VERTEX,0.,1.)).xy;
 dark = 1. - dapple*fract(sin(dot(floor(MODEL_MATRIX[3].xy),vec2(12.9898,78.233)))*43758.5453);
}

void fragment() {
 COLOR.rgb = dark*grade(COLOR.rgb,world,time,sky,ruin_grade);
}

