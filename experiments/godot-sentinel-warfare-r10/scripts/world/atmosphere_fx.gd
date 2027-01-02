extends Node2D
## Weather and ambient animation for Eagles' Road, ported from the "O Vau" study: river glitter, the cascade foam,
## camp-fire flames and smoke, lit house windows at night, rain, drifting dust and pollen. Pure presentation: it only
## reads the map renderer's clock and sky.

var map_renderer: MapRenderer2D
var stream_only := false

func _draw() -> void:
	if map_renderer == null or map_renderer.map == null:
		return
	var t := map_renderer.get_time()
	var sky := map_renderer.sky
	var night := sky == VauArt.SKY_NIGHT
	var rain := sky == VauArt.SKY_RAIN
	var sun := Color("fff3cc")
	var w := float(map_renderer.map.width_px)
	var h := float(map_renderer.map.height_px)
	var art = map_renderer.landscape

	if stream_only:
		_draw_o3_stream(t)
		return
	if not map_renderer._o3_ruins:
		# river glitter, following the water mask
		for i in 70:
			var y := fposmod(float(i) * 113.0 + t * (7.0 + float(i % 4)), h + 40.0) - 20.0
			var span:Vector2 = art.channel(y)
			if span.y-span.x<12 or art.bridge.grow(10).has_point(Vector2(span.x,y)):
				continue
			var x = lerpf(span.x+1,span.y-10,.5+.48*sin(float(i)*29.12+t*.3))
			var alpha := (0.5 + 0.5 * sin(float(i) + t * 2.0)) * 0.8
			var p := Vector2(x, y).round()
			draw_rect(Rect2(p, Vector2(3 + i % 6, 1)), Color(0.76, 1, 0.96, alpha))
			draw_rect(Rect2(p + Vector2(4, 1), Vector2(3, 1)), Color(0.76, 1, 0.96, alpha * 0.5))

		# Small wakes attached to the same stones that split the current
		for k in range(0,art.bank_rocks.size(),2):
			var base:Vector2=art.bank_rocks[k]
			var u = fposmod(t*.92+k*.31,1.0)
			var p2 = (base+Vector2(-3+sin(t*3+k)*2,2+u*5)).round()
			draw_rect(Rect2(p2, Vector2(3+k%5,1)), Color(.82,1,.95,(1-u)*.86))

		# hamlet fire and chimney smoke
		var fire := map_renderer.hearth() - Vector2(0,7) if not map_renderer.house_positions().is_empty() else Vector2(-500,-500)
		for j in 4:
			var fy := fposmod(t * 14.0 + float(j) * 3.0, 11.0)
			draw_rect(Rect2(fire + Vector2(sin(float(j) + t * 8.0) * 3.0, -fy), Vector2(2, 4)), Color("ff7c15") if j % 2 else sun)
		for j in 8:
			var u2 := fposmod(t * 0.42 + float(j) * 0.125, 1.0)
			var at := fire + Vector2(u2 * 19.0 + sin(float(j) + t * 3.0) * u2 * 6.0, -15.0 - u2 * 32.0)
			draw_circle(at, 1.0 + u2 * 5.0, Color(0.76, 0.79, 0.78, 0.28 * (1.0 - u2)))

		if night:
			for house in map_renderer.house_positions():
				var win: Vector2 = house + Vector2(10, -6)
				draw_rect(Rect2(win - Vector2(4, 13), Vector2(9, 14)), Color("a64316"))
				draw_rect(Rect2(win - Vector2(3, 10), Vector2(6, 11)), Color("ed7521"))
				draw_line(win, win - Vector2(0, 7.0 + sin(11.0 * t)), Color("ffbc58"), 3.0)

	if rain:
		for i in 520:
			var speed := 224.0 + float(i % 97)
			var p3 := Vector2(fposmod(float(i) * 757.0 - t * speed * 0.33, w + 320.0) - 160.0,
				fposmod(float(i) * 113.0 + t * speed, h + 260.0) - 130.0)
			draw_line(p3, p3 + Vector2(-3, 8 + i % 6), Color(0.71, 0.86, 1, 0.34))
		for i in 110:
			var a := fposmod(t * 2.7 + float(i) * 0.41, 1.0)
			var p4 := Vector2(fposmod(float(i) * 427.0, w + 320.0) - 160.0, fposmod(float(i) * 93.0, h + 260.0) - 130.0)
			draw_line(p4 - Vector2(a * 4.0, 0), p4 + Vector2(a * 4.0, 0), Color(0.84, 0.9, 1, 0.54 * (1.0 - a)))
	elif not map_renderer._o3_ruins:
		for i in 70:
			var p5 := Vector2(fposmod(float(i) * 659.0 + t * 6.0, w + 320.0) - 160.0,
				fposmod(float(i) * 231.0 + sin(float(i) + t) * 4.0, h + 260.0) - 130.0)
			draw_rect(Rect2(p5, Vector2(2, 1)), Color(1, 0.87, 0.43, (0.5 + 0.5 * sin(t * 2.0 + float(i))) * (0.96 if night else 0.5)))



# Sample the SAME authored channel as the ground bake. Fraction is a signed
# across-stream coordinate, not a random screen-space particle.
func stream_point(y: float, across: float) -> Vector2:
	var samples := map_renderer.map.authored_stream
	if samples.size() < 2:
		return Vector2(-10000, -10000)
	var step := samples[1].y - samples[0].y
	var i := clampi(floori(y / maxf(step, 1.0)), 0, samples.size() - 2)
	var fraction := clampf((y - samples[i].y) / maxf(samples[i+1].y-samples[i].y, 1.0), 0.0, 1.0)
	var c := samples[i].lerp(samples[i+1], fraction)
	return Vector2(c.x + clampf(across, -.79, .79) * c.z, y)


func _draw_o3_stream(t: float) -> void:
	var samples := map_renderer.map.authored_stream
	if samples.size() < 2:
		return
	var end_y := samples[samples.size()-1].y
	# Muted, short flowing highlights. Their paths bend along the current;
	# the phase is continuous and strokes remain within the wet bed.
	for i in 156:
		var speed := 9.0 + float(i % 5) * 2.8
		var y := fposmod(float(i) * 47.31 + t * speed, end_y - 10.0)
		var across := sin(float(i) * 22.17) * .68
		var length := 3.0 + float(i % 6)
		var a := stream_point(y, across)
		var b := stream_point(y + length * .53, across + .036)
		var c := stream_point(y + length, across)
		var opacity := (.13 + .22 * (.5+.5*sin(t * 1.6 + float(i)*2.1)))
		if absf(y-map_renderer.map.authored_ford_y)<28.0:
			opacity *= .56
		draw_polyline(PackedVector2Array([a,b,c]), Color(.73,.85,.77,opacity), 1.15, true)
