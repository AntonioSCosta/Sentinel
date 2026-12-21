shader_type canvas_item;
// Canvas lights may illuminate the existing grade.
#include "res://assets/vau/grade.gdshaderinc"
uniform int sky;
uniform float time;
uniform bool ruin_grade = false;
varying vec2 world;

void vertex() {
 world = (MODEL_MATRIX * vec4(VERTEX,0.,1.)).xy;
}

void fragment() {
 COLOR.rgb = grade(COLOR.rgb,world,time,sky,ruin_grade);
}

