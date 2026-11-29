class_name GroundNoise
extends RefCounted

## The textures terrain.gdshader reads its noise from, drawn once: working it out for every pixel of
## the ground took longer than everything else the ground does. All of them repeat.
##
## Only the numbers are kept between matches, never a texture: nothing static may hold one.

const LATTICE := 256
## The layered noise and the stones: how many cells they go before repeating, and how finely.
const CELLS := 64
const CELL_TEXELS := 16
const SIZE := CELLS * CELL_TEXELS

## The painted grass the ground's grassy parts are drawn with (terrain.gdshader).
const GRASS := "res://art/ground/grass.png"

static var _layered := PackedByteArray()
static var _stones := PackedByteArray()
## The finished pictures, mipmaps and all, so that only the first world built pays for them.
## Pictures, not textures: those are made afresh for each world (see above).
static var _images: Dictionary = {}


## Draws whatever has not been drawn yet. Nothing here touches the scene or the renderer, so it
## can be done on a worker thread while the main one draws frames (GameWorld.build); apply() then
## only has to hand the pictures over.
static func prepare() -> void:
	if DisplayServer.get_name() == "headless":
		return
	_image("lattice")
	_image("layered")
	_image("stones")


static func _image(which: String) -> Image:
	if not _images.has(which):
		var image: Image
		match which:
			"lattice":
				image = _lattice_image()
			"layered":
				if _layered.is_empty():
					_layered = draw_layered().to_byte_array()
				image = _finished(_layered, Image.FORMAT_RF, Image.FORMAT_RH)
			_:
				if _stones.is_empty():
					_stones = draw_stones().to_byte_array()
				image = _finished(_stones, Image.FORMAT_RGBF, Image.FORMAT_RGBH)
		_images[which] = image
	return _images[which]


static func apply(material: ShaderMaterial) -> void:
	if DisplayServer.get_name() == "headless":
		return
	material.set_shader_parameter("lattice", lattice())
	material.set_shader_parameter("layered", layered())
	material.set_shader_parameter("stones", stones())
	var grass := load(GRASS) as Texture2D
	material.set_shader_parameter("grass_texture", grass)
	material.set_shader_parameter("grass_textured", grass != null)


static func clear(material: ShaderMaterial) -> void:
	for map: String in ["lattice", "layered", "stones", "grass_texture"]:
		material.set_shader_parameter(map, null)


## A random number at every texel. In half floats: in bytes the relief would come out in steps.
static func lattice() -> ImageTexture:
	return ImageTexture.create_from_image(_image("lattice"))


static func _lattice_image() -> Image:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7411
	var values := PackedFloat32Array()
	values.resize(LATTICE * LATTICE)
	for i in values.size():
		values[i] = rng.randf()
	var image := Image.create_from_data(LATTICE, LATTICE, false, Image.FORMAT_RF, values.to_byte_array())
	image.convert(Image.FORMAT_RH)
	return image


## Three layers of smooth noise, each half the size and weight of the last.
static func layered() -> ImageTexture:
	return ImageTexture.create_from_image(_image("layered"))


static func draw_layered() -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5023
	var lattices: Array[PackedFloat32Array] = []
	for layer in 3:
		var across := CELLS << layer
		var values := PackedFloat32Array()
		values.resize(across * across)
		for i in values.size():
			values[i] = rng.randf()
		lattices.append(values)
	var rows: Array[PackedFloat32Array] = []
	rows.resize(SIZE)
	var task := WorkerThreadPool.add_group_task(func(y: int) -> void:
		rows[y] = _layered_row(y, lattices), SIZE, -1, true)
	WorkerThreadPool.wait_for_group_task_completion(task)
	var all := PackedFloat32Array()
	for row in rows:
		all.append_array(row)
	return all


static func _layered_row(y: int, lattices: Array[PackedFloat32Array]) -> PackedFloat32Array:
	var row := PackedFloat32Array()
	row.resize(SIZE)
	for layer in 3:
		var values := lattices[layer]
		var across := CELLS << layer
		var texels := CELL_TEXELS >> layer
		var weight: float = [4.0, 2.0, 1.0][layer] / 7.0
		var down := smoothstep(0.0, 1.0, float(y % texels) / texels)
		var above := (y / texels) * across
		var below := (y / texels + 1) % across * across
		for cell in across:
			var next := (cell + 1) % across
			var left := lerpf(values[above + cell], values[below + cell], down) * weight
			var right := lerpf(values[above + next], values[below + next], down) * weight
			for i in texels:
				row[cell * texels + i] += lerpf(left, right, smoothstep(0.0, 1.0, float(i) / texels))
	return row


## Stones lying about: red how far outside the nearest one (less than 0 within it), in cells, green
## how big that one is, blue its shade. Distance, not a picture, so that its edge is sharp close to.
static func stones() -> ImageTexture:
	return ImageTexture.create_from_image(_image("stones"))


static func draw_stones() -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 911
	var map := PackedFloat32Array()
	map.resize(SIZE * SIZE * 3)
	for i in SIZE * SIZE:
		map[i * 3] = 0.3
		map[i * 3 + 1] = 0.25
	for z in CELLS:
		for x in CELLS:
			var at := Vector2(x + rng.randf_range(0.1, 0.9), z + rng.randf_range(0.1, 0.9)) * CELL_TEXELS
			var size := rng.randf_range(0.16, 0.38)
			var shade := rng.randf()
			if rng.randf() < 0.45:
				continue
			var reach := (size + 0.3) * CELL_TEXELS
			for py in range(ceili(at.y - reach), floori(at.y + reach) + 1):
				for px in range(ceili(at.x - reach), floori(at.x + reach) + 1):
					var off := Vector2(px - at.x, py - at.y).length() / CELL_TEXELS - size
					var index := (posmod(py, SIZE) * SIZE + posmod(px, SIZE)) * 3
					if off < map[index]:
						map[index] = off
						map[index + 1] = size
						map[index + 2] = shade
	return map


static func _finished(bytes: PackedByteArray, drawn: Image.Format, kept: Image.Format) -> Image:
	var image := Image.create_from_data(SIZE, SIZE, false, drawn, bytes)
	image.convert(kept)
	image.generate_mipmaps()
	return image
