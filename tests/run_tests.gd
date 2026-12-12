extends SceneTree
## Runs every test_*.gd file in this folder and exits with 1 if anything fails.
##
##     godot --headless --path . --import
##     godot --headless --path . --script res://tests/run_tests.gd
##
## A script error inside a test does not stop the run, so CI also searches the output for them.

const FOLDER := "res://tests"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1152, 648)  # headless windows start at 64x64
	var passed := 0
	var failed := 0

	for file in DirAccess.get_files_at(FOLDER):
		if not file.begins_with("test_") or not file.ends_with(".gd") or file == "test_case.gd":
			continue
		var script: GDScript = load(FOLDER.path_join(file))
		if not script or not script.can_instantiate():
			print("%s does not load, so nothing was tested" % file)
			quit(1)
			return
		for method in script.get_script_method_list():
			var test_name: String = method.name
			if not test_name.begins_with("test_"):
				continue
			var test: Node = script.new()
			root.add_child(test)
			await test.set_up()
			await test.call(test_name)
			await test.tear_down()
			if test.failures.is_empty():
				passed += 1
			else:
				failed += 1
				print("FAIL  %s  %s" % [file.get_basename(), test_name])
				for failure in test.failures:
					print("        ", failure)
			test.free()

	print("%d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 or passed == 0 else 0)
