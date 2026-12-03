extends SceneTree
## 헤드리스 점검: godot --headless -s tests/smoke.gd

func _init() -> void:
	var t0 := Time.get_ticks_msec()
	var refer := 0
	var n := 0
	for day in [1, 3, 5, 7, 11, 15, 19, 23, 27, 31]:
		for i in 40:
			var p := PatientGen.make(day * 1000 + i, day, DB.stage_of(day))
			n += 1
			if p["refer"]:
				refer += 1
	print("patients ", n, " refer ", refer, " ms ", Time.get_ticks_msec() - t0)
	var p := PatientGen.make(77, 27, 8)
	print(p["name"], " ", p["sex"], " ", p["history"], " reasons ", p["reasons"], " cards ", p["cards"])
	t0 = Time.get_ticks_msec()
	var b := VoxelBody.new(p)
	var bc := b.body_cells()
	print("body cells ", bc.size(), " ms ", Time.get_ticks_msec() - t0)
	print("top ", b.street_top_cells().size(), " bottom ", b.street_bottom_cells().size(), " gown ", b.gown_cells().size())
	for it in p["items"]:
		print(it["name"], " -> ", b.item_cells(it, true).size())
	var m := VoxelMesh.build(bc)
	print("mesh surfaces ", m.get_surface_count(), " ms ", Time.get_ticks_msec() - t0)
	quit()
