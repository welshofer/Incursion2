extends SceneTree
func _initialize():
	var benchmark=preload("res://playable_benchmark.gd")
	var config={"width":1920,"height":1080,"span":36,"duration":600,"warmup":30,"workload":"normal","effects_per_second":0}
	assert(benchmark.validate_config(config).is_empty())
	for key in ["width","height","span","duration"]:
		var bad=config.duplicate();bad[key]=0
		assert(not benchmark.validate_config(bad).is_empty())
	var bad=config.duplicate();bad.workload="fake"
	assert(not benchmark.validate_config(bad).is_empty())
	bad=config.duplicate();bad.width=1920.5
	assert(not benchmark.validate_config(bad).is_empty())
	bad=config.duplicate();bad.field_cache="unknown"
	assert(not benchmark.validate_config(bad).is_empty())
	bad=config.duplicate();bad.reduced=3
	assert(not benchmark.validate_config(bad).is_empty())
	bad=config.duplicate();bad.complete_round=true
	assert(not benchmark.validate_config(bad).is_empty())
	bad.warmup=0
	assert(benchmark.validate_config(bad).is_empty())
	bad.map_cycles=4
	assert(not benchmark.validate_config(bad).is_empty())
	print("Benchmark configuration checks passed")
	quit()
