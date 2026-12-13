# FleeCheck: a troop that loses half its soldiers to one attack may flee; Leadership lowers the
# chance along a curve (50% at 0, 33% at 50, 25% at 100, 12.5% at 300), never under 5%.
extends GdUnitTestSuite


func test_the_chance_curve() -> void:
	assert_float(FleeCheck.chance(0)).is_equal_approx(0.5, 1e-9)
	assert_float(FleeCheck.chance(50)).is_equal_approx(1.0 / 3.0, 1e-9)
	assert_float(FleeCheck.chance(100)).is_equal_approx(0.25, 1e-9)
	assert_float(FleeCheck.chance(300)).is_equal_approx(0.125, 1e-9)
	assert_float(FleeCheck.chance(100000)).is_equal_approx(0.05, 1e-9)


func test_only_a_heavy_loss_calls_for_a_check() -> void:
	assert_bool(FleeCheck.is_heavy_loss(40, 80)).is_true()
	assert_bool(FleeCheck.is_heavy_loss(39, 80)).is_false()
	# A light loss uses no dice at all (an empty scripted stream would complain).
	assert_bool(FleeCheck.roll(10, 80, 0, GameRng.scripted([]))).is_false()


func test_the_roll_against_the_chance() -> void:
	assert_bool(FleeCheck.roll(50, 80, 0, GameRng.scripted([0.49]))).is_true()
	assert_bool(FleeCheck.roll(50, 80, 0, GameRng.scripted([0.5]))).is_false()
	assert_bool(FleeCheck.roll(50, 80, 100, GameRng.scripted([0.3]))).is_false()
