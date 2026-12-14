# reviewed
extends RefCounted
## Moves a point smoothly to a destination, as if a spring were pulling it there.
##
## Used to animate a card's position. Call [method advance] every frame with the place the card should
## end up, then put the card at [member value]. The card speeds up, slows down as it arrives, and can
## overshoot a little before it settles.
##
## Unlike a [Tween], the destination can change at any moment. The card keeps its current speed and
## curves towards the new place. The motion is the same at any frame rate.

var value := Vector3.ZERO
var velocity := Vector3.ZERO


## Takes about [param settle_time] seconds to arrive. [param bounce] is how far it overshoots, as a
## fraction of the distance travelled.
func advance(goal: Vector3, settle_time: float, bounce: float, delta: float) -> void:
	if settle_time <= 0.0:
		value = goal
		velocity = Vector3.ZERO
		return

	var offset := value - goal
	if bounce < 0.001:  # critically damped
		var rate := 5.83 / settle_time
		var decay := exp(-rate * delta)
		var push := velocity + offset * rate
		value = goal + (offset + push * delta) * decay
		velocity = (velocity - push * rate * delta) * decay
		return

	var log_bounce := log(minf(bounce, 0.9))
	var damping := -log_bounce / sqrt(PI * PI + log_bounce * log_bounce)
	var rate := 4.0 / (damping * settle_time)
	var swing := rate * sqrt(1.0 - damping * damping)
	var decay := exp(-damping * rate * delta)
	var push := (velocity + offset * damping * rate) / swing
	var c := cos(swing * delta)
	var s := sin(swing * delta)
	value = goal + (offset * c + push * s) * decay
	velocity = (
		(velocity * c - (velocity * damping * rate + offset * rate * rate) / swing * s) * decay
	)
