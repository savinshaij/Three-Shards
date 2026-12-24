@tool
class_name CaveSilhouette
extends Node2D
## Non-colliding dark Limbo cave silhouettes (pillars, arches, stalactites, hanging roots).
## Pure geometric shapes with zero outlines, giving depth without blocking movement.
##
## PLACEHOLDER ART: procedural shapes drawn in _draw(). Replace with Sprite2D props later.

@export_enum("Pillar", "Stalactite", "RootCluster", "ArchRib") var kind: int = 0:
	set(value):
		kind = value
		if is_inside_tree():
			queue_redraw()
@export var size: Vector2 = Vector2(48.0, 220.0):
	set(value):
		size = value
		if is_inside_tree():
			queue_redraw()
@export var silhouette_color: Color = Color(0.018, 0.020, 0.024, 1.0):
	set(value):
		silhouette_color = value
		if is_inside_tree():
			queue_redraw()


func _ready() -> void:
	queue_redraw()


func _draw() -> void:
	match kind:
		0: # Pillar (wide base & top, slightly narrow waist like Hollow Knight cave columns)
			var w := size.x
			var h := size.y
			draw_colored_polygon(PackedVector2Array([
				Vector2(-w * 0.65, 0.0),
				Vector2(w * 0.65, 0.0),
				Vector2(w * 0.36, h * 0.25),
				Vector2(w * 0.30, h * 0.55),
				Vector2(w * 0.42, h * 0.80),
				Vector2(w * 0.72, h),
				Vector2(-w * 0.72, h),
				Vector2(-w * 0.40, h * 0.80),
				Vector2(-w * 0.32, h * 0.52),
				Vector2(-w * 0.38, h * 0.25),
			]), silhouette_color)
		1: # Stalactite cluster hanging down from origin
			var w := size.x
			var h := size.y
			draw_colored_polygon(PackedVector2Array([
				Vector2(-w * 0.5, 0.0),
				Vector2(w * 0.5, 0.0),
				Vector2(w * 0.18, h * 0.45),
				Vector2(w * 0.04, h),
				Vector2(-w * 0.14, h * 0.52),
				Vector2(-w * 0.34, h * 0.72),
				Vector2(-w * 0.44, h * 0.25),
			]), silhouette_color)
		2: # Hanging root / tendril strands
			var strands := 4
			for i in range(strands):
				var frac := float(i) / float(strands - 1) - 0.5
				var sx := frac * size.x
				var len_mul := 0.55 + 0.45 * absf(sin(float(i) * 2.1 + position.x * 0.03))
				var sh := size.y * len_mul
				var sw := 3.0 + float((i + 1) % 2) * 2.0
				draw_colored_polygon(PackedVector2Array([
					Vector2(sx - sw * 0.5, 0.0),
					Vector2(sx + sw * 0.5, 0.0),
					Vector2(sx + sw * 0.2 + 5.0, sh * 0.5),
					Vector2(sx + 2.0, sh),
					Vector2(sx - 2.0, sh * 0.88),
					Vector2(sx - sw * 0.3 + 4.0, sh * 0.45),
				]), silhouette_color)
		3: # Curved cave arch rib flanking a cavern passage
			var w := size.x
			var h := size.y
			draw_colored_polygon(PackedVector2Array([
				Vector2(0.0, 0.0),
				Vector2(w, 0.0),
				Vector2(w * 0.65, h * 0.20),
				Vector2(w * 0.32, h * 0.48),
				Vector2(w * 0.18, h),
				Vector2(0.0, h),
			]), silhouette_color)
