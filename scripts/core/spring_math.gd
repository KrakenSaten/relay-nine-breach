class_name SpringMath
## Closed-form damped springs.
##
## Each function advances a spring by `dt` using the exact solution of the
## spring equation, so the result is stable for ANY time step. An explicit
## integrator (v += f*dt; x += v*dt) diverges once omega*dt passes a bound of
## roughly 0.8-1.2, which a slow frame or a thinned-out update rate reaches
## easily; these do not. Use them for anything stepped by a variable frame
## delta. They cost one exp() (plus sin/cos for the under-damped form).


## Critically damped spring towards `target`. Returns Vector2(position, velocity).
static func critical(x: float, v: float, target: float, omega: float, dt: float) -> Vector2:
	if not (dt > 0.0) or not (omega > 0.0):
		return Vector2(x, v)
	var d := x - target
	var j := v + omega * d
	var e := exp(-omega * dt)
	return Vector2(target + (d + j * dt) * e, (v - omega * j * dt) * e)


## Coefficients for an under-damped spring (0 < zeta < 1) returning to zero.
## Compute once per step and reuse for every spring that shares omega/zeta:
##   x' = x * k.x + v * k.y      v' = x * k.z + v * k.w
static func underdamped_coeffs(omega: float, zeta: float, dt: float) -> Vector4:
	if not (dt > 0.0) or not (omega > 0.0) or zeta <= 0.0 or zeta >= 1.0:
		return Vector4(1.0, 0.0, 0.0, 1.0)
	var sigma := zeta * omega
	var wd := omega * sqrt(1.0 - zeta * zeta)
	var e := exp(-sigma * dt)
	var c := cos(wd * dt)
	var s := sin(wd * dt)
	return Vector4(
		e * (c + sigma / wd * s),
		e * (s / wd),
		-e * (omega * omega / wd) * s,
		e * (c - sigma / wd * s))


static func is_finite_v3(v: Vector3) -> bool:
	return is_finite(v.x) and is_finite(v.y) and is_finite(v.z)
