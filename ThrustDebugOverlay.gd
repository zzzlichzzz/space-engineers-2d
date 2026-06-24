extends Node2D

### ThrustDebugOverlay
### Dedicated high-z child for thrust debug drawing (red vectors with power labels, CoMs, ideal line, net force).
### Attached at runtime from TiledBody when debug_draw_thrust_vectors is true.
### This ensures debug renders above all body children (tiles, structures, decor, collisions)
### without affecting the body's own z_index or structure vs shadow layering.
### Red vector labels show current_power (0..1) so small balance deviations are visible even if arrow lengths look similar.
### Added (stage 1): gray CoM cross (rotation exclusion lines), green "ROT" crosses + purple own net vector
### for rotation-classified engines (after linear balancer). Same style, different colors.
### Stage 2: linear engines excluded from rot list; near engines zeroed; rotation engines get ranked max_p caps (shown as "max XX%").

var _debug_font: Font = null

func _draw() -> void:
	var body = get_parent()
	if not body or not body.debug_draw_thrust_vectors:
		return

	# Layered CoMs (local to body)
	var coms = body.get_layered_coms() if body.has_method("get_layered_coms") else {}
	var fg: Vector2 = coms.get("fg", Vector2.ZERO)
	var bg: Vector2 = coms.get("bg", Vector2.ZERO)
	var uni: Vector2 = coms.get("unified", Vector2.ZERO)

	# Debug directions from manager are in world space.
	# Convert to body-local so the ideal line and net arrow stay correct relative to the ship.
	var desired_dir: Vector2 = Vector2.ZERO
	if body.thrust_manager and body.thrust_manager.has_method("get_debug_desired_dir"):
		desired_dir = body.thrust_manager.get_debug_desired_dir()
	var net_force: Vector2 = Vector2.ZERO
	if body.thrust_manager and body.thrust_manager.has_method("get_debug_net_force"):
		net_force = body.thrust_manager.get_debug_net_force()
	var net_torque: float = 0.0
	if body.thrust_manager and body.thrust_manager.has_method("get_debug_net_torque"):
		net_torque = body.thrust_manager.get_debug_net_torque()
	var on_line_engines: Array = []
	if body.thrust_manager and body.thrust_manager.has_method("get_debug_on_line_engines"):
		on_line_engines = body.thrust_manager.get_debug_on_line_engines()
	var to_balance_engines: Array = []
	if body.thrust_manager and body.thrust_manager.has_method("get_debug_to_balance_engines"):
		to_balance_engines = body.thrust_manager.get_debug_to_balance_engines()
	var reduction_limits: Dictionary = {}
	if body.thrust_manager and body.thrust_manager.has_method("get_debug_reduction_limits"):
		reduction_limits = body.thrust_manager.get_debug_reduction_limits()
	var rotation_engines: Array = []
	if body.thrust_manager and body.thrust_manager.has_method("get_debug_rotation_engines"):
		rotation_engines = body.thrust_manager.get_debug_rotation_engines()
	var rotation_net_force: Vector2 = Vector2.ZERO
	if body.thrust_manager and body.thrust_manager.has_method("get_debug_rotation_net_force"):
		rotation_net_force = body.thrust_manager.get_debug_rotation_net_force()
	var rotation_max_powers: Dictionary = {}
	if body.thrust_manager and body.thrust_manager.has_method("get_debug_rotation_max_powers"):
		rotation_max_powers = body.thrust_manager.get_debug_rotation_max_powers()

	var layered_impulses: Dictionary = {}
	if body.thrust_manager and body.thrust_manager.has_method("get_pending_layered_impulses"):
		layered_impulses = body.thrust_manager.get_pending_layered_impulses()

	var rot: float = body.rotation
	var local_desired_dir: Vector2 = desired_dir
	var local_net_force: Vector2 = net_force
	var local_rotation_net: Vector2 = rotation_net_force
	if rot != 0.0:
		#local_desired_dir = desired_dir.rotated(-rot)
		local_net_force = net_force.rotated(-rot)
		local_rotation_net = rotation_net_force.rotated(-rot)


# Convert impulses to body-local for drawing (same as net_force / rotation_net)
	var local_fg_impulse: Vector2 = layered_impulses.get("fg_impulse", Vector2.ZERO)
	var local_bg_impulse: Vector2 = layered_impulses.get("bg_impulse", Vector2.ZERO)
	if rot != 0.0:
		local_fg_impulse = local_fg_impulse.rotated(-rot)
		local_bg_impulse = local_bg_impulse.rotated(-rot)
	var fg_torque_imp: float = layered_impulses.get("fg_torque_impulse", 0.0)
	var bg_torque_imp: float = layered_impulses.get("bg_torque_impulse", 0.0)


	# For positioning the yellow net vector at the "average origin" of the contributing engine vectors
	# (as requested: start point = average of the starting coordinates/nozzles of the active engine thrust vectors).
	# This way the total sum vector "emerges" from the engines, not magically from body center.
	var active_data: Array = []  # {start: Vector2, w: float}  -- collect for force-weighted avg

	# For rotation engines' own net vector (first stage): separate collection so its arrow can start
	# from *its own* engines' nozzle avg (exactly analogous to yellow, different subset).
	var rot_set := {}
	for e in rotation_engines:
		if e != null:
			rot_set[e] = true
	var rot_active_data: Array = []  # same struct, only for rotation-classified powered engines

	# === RED individual engine thrust vectors ===
	# Data comes from ThrustManager._debug_thrusts (world positions/forces after allocation).
	# Convert with body.to_local for this child's local draw space (same as body local).
	if body.thrust_manager and body.thrust_manager.has_method("get_debug_thrusts"):
		var thrusts: Array = body.thrust_manager.get_debug_thrusts()
		for t in thrusts:
			var nozzle: Vector2 = t.get("nozzle", Vector2.ZERO)
			var force: Vector2 = t.get("force", Vector2.ZERO)
			if force.length() < 1.0:
				continue

			var start_l: Vector2 = body.to_local(nozzle)
			var power: float = t.get("power", 0.0)
			var world_dir: Vector2 = force.normalized()
			var local_dir: Vector2 = world_dir.rotated(-body.rotation)
			var visual_len: float = clamp(power * 300.0, 5.0, 300.0)
			var end_l: Vector2 = start_l + local_dir * visual_len

			var w = force.length()
			active_data.append({"start": start_l, "w": w})
			var t_engine = t.get("engine")
			if t_engine != null and rot_set.has(t_engine):
				rot_active_data.append({"start": start_l, "w": w})
			draw_line(start_l, end_l, Color(1.0, 0.2, 0.2, 0.9), 3.0)

			# Arrow head (now uses local direction, consistent with everything else)
			var d: Vector2 = local_dir
			var al: float = 8.0
			draw_line(end_l, end_l - d.rotated(0.5) * al, Color(1.0, 0.4, 0.4), 2.0)
			draw_line(end_l, end_l - d.rotated(-0.5) * al, Color(1.0, 0.4, 0.4), 2.0)

			# Numerical label with power
			if power > 0.005:
				var mid: Vector2 = (start_l + end_l) / 2.0
				var dir_label: Vector2 = (end_l - start_l).normalized()
				var perp: Vector2 = dir_label.rotated(PI / 2.0) * 14.0
				var label_pos: Vector2 = mid + perp
				if _debug_font == null:
					_debug_font = ThemeDB.fallback_font
				var font_size: int = 9
				var text: String = "%.6f" % power
				draw_string(_debug_font, label_pos + Vector2(1, 1), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color.BLACK)
				draw_string(_debug_font, label_pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color.YELLOW)

	# Compute start position for the yellow net vector: *force-weighted* average of the (local)
	# starting points of active engine thrust vectors (weighted by each |f_i|).
	# This is the correct "center of thrust" so that the line of the yellow arrow coincides
	# with the actual line of application (LoA) of the net (for approx parallel thrusts after gimbal).
	# Unweighted avg would bias toward equal-count instead of stronger engines.
	var avg_start: Vector2 = uni
	var total_w = 0.0
	var sum_pos = Vector2.ZERO
	for d in active_data:
		var w = d.w
		if w > 0.0:
			sum_pos += d.start * w
			total_w += w
	if total_w > 0.0:
		avg_start = sum_pos / total_w

	# Same for rotation subset (own vector start)
	var rot_avg_start: Vector2 = uni
	var rot_total_w = 0.0
	var rot_sum_pos = Vector2.ZERO
	for d in rot_active_data:
		var w = d.w
		if w > 0.0:
			rot_sum_pos += d.start * w
			rot_total_w += w
	if rot_total_w > 0.0:
		rot_avg_start = rot_sum_pos / rot_total_w

	# Debug check for the query: distance between the (weighted) start of yellow sum vector
	# and the LoA line. With force-weighted avg it should be near 0 (the yellow line now lies
	# on the actual application line).
	
	#if local_net_force.length() > 10.0 and abs(net_torque) > 0.001:
		#var f = local_net_force
		#var fl = f.length()
		#var fu = f.normalized()
		#var o = net_torque / fl
		#var pr = Vector2(fu.y, -fu.x)
		#var lc = uni + pr * o
		#var dx = avg_start.x - lc.x
		#var dy = avg_start.y - lc.y
		#var cr = dx * fu.y - dy * fu.x
		#var ddist = abs(cr)
		# Throttle print
		#if int(Engine.get_frames_drawn()) % 60 == 0 or ddist > 1.0:
			#print("ThrustDebugOverlay: diagonal? yellow_start dist to LoA = ", ddist, " (0=perfect; unweighted was ~4.9)")

	# === CoM markers ===
	# fg/bg halved size, unified (sum) reduced 4x as requested.
	draw_circle(fg, 5.0, Color(0.2, 0.6, 1.0, 1.0))
	draw_circle(bg, 5.0, Color(1.0, 0.2, 0.6, 1.0))
	draw_circle(uni, 3.0, Color(0.2, 1.0, 0.4, 1.0))
	draw_line(uni - Vector2(5, 0), uni + Vector2(5, 0), Color(0.2, 1.0, 0.4, 1.0), 2.0)
	draw_line(uni - Vector2(0, 5), uni + Vector2(0, 5), Color(0.2, 1.0, 0.4, 1.0), 2.0)
	draw_circle(uni, 1.0, Color(0.0, 0.0, 0.0, 1.0))

	# === Gray reference cross: the two perpendicular lines thru CoM used for rotation classification ===
	# (local body X and Y axes centered on unified CoM). Engines within 16px of either are excluded
	# from the rotation engines list (first stage of rotation balancer). Drawn thin to not clutter.
	var ref_len := 320.0
	draw_line(uni - Vector2(ref_len, 0), uni + Vector2(ref_len, 0), Color(0.55, 0.55, 0.55, 0.45), 1.0)
	draw_line(uni - Vector2(0, ref_len), uni + Vector2(0, ref_len), Color(0.55, 0.55, 0.55, 0.45), 1.0)


	if local_fg_impulse.length() > 0.05:
		var sc: float = 0.002   # tuned for impulse magnitude (usually mass * small dv)
		var start = fg
		var end = start + local_fg_impulse * sc
		draw_line(start, end, Color(0.3, 0.7, 1.0, 0.95), 3.0)  # blue matching fg CoM
		var d: Vector2 = local_fg_impulse.normalized()
		var al: float = 10.0
		draw_line(end, end - d.rotated(0.5) * al, Color(0.3, 0.7, 1.0, 0.95), 2.0)
		draw_line(end, end - d.rotated(-0.5) * al, Color(0.3, 0.7, 1.0, 0.95), 2.0)
		if _debug_font == null:
			_debug_font = ThemeDB.fallback_font
		draw_string(_debug_font, end + Vector2(8, -4), "fg_imp", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(0.2, 0.5, 0.9))

	if local_bg_impulse.length() > 0.05:
		var sc: float = 0.002
		var start = bg
		var end = start + local_bg_impulse * sc
		draw_line(start, end, Color(1.0, 0.4, 0.7, 0.95), 3.0)  # pink matching bg CoM
		var d: Vector2 = local_bg_impulse.normalized()
		var al: float = 10.0
		draw_line(end, end - d.rotated(0.5) * al, Color(1.0, 0.4, 0.7, 0.95), 2.0)
		draw_line(end, end - d.rotated(-0.5) * al, Color(1.0, 0.4, 0.7, 0.95), 2.0)
		if _debug_font == null:
			_debug_font = ThemeDB.fallback_font
		draw_string(_debug_font, end + Vector2(8, -4), "bg_imp", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(0.9, 0.3, 0.6))

	# Torque impulse text labels (near respective CoMs)
	if abs(fg_torque_imp) > 0.01:
		if _debug_font == null:
			_debug_font = ThemeDB.fallback_font
		var tstr = "fg_tor=%.2f" % fg_torque_imp
		draw_string(_debug_font, fg + Vector2(20, 18), tstr, HORIZONTAL_ALIGNMENT_LEFT, -1, 7, Color(0.3, 0.7, 1.0))
	if abs(bg_torque_imp) > 0.01:
		if _debug_font == null:
			_debug_font = ThemeDB.fallback_font
		var tstr = "bg_tor=%.2f" % bg_torque_imp
		draw_string(_debug_font, bg + Vector2(20, 18), tstr, HORIZONTAL_ALIGNMENT_LEFT, -1, 7, Color(1.0, 0.4, 0.7))


	# === Cyan ideal thrust LINE ===
	# The line the virtual net thrust "should" follow to pass through unified CoM along the desired direction.
	var draw_dir: Vector2 = local_desired_dir
	if draw_dir.length() < 0.01 and local_net_force.length() > 0.01:
		draw_dir = local_net_force.normalized()
	if draw_dir.length() > 0.01:
		var ln: float = 450.0
		draw_line(uni - draw_dir * ln, uni + draw_dir * ln, Color(0.0, 0.85, 0.85, 0.65), 2.0)
		draw_circle(uni, 2.0, Color(0.0, 0.85, 0.85, 0.8))

	# === Actual line of application (LoA) of the current net thrust ===
	# This is the real line along which the summed force (yellow) is effectively applied.
	# Computed from net_torque / |F| offset from CoM, perpendicular to the force direction.
	# Compare this to the cyan ideal (must pass exactly through uni for zero torque).
	# Drawn as a long line so you can see the offset from CoM visually.
	if local_net_force.length() > 10.0 and abs(net_torque) > 0.001:
		var f = local_net_force
		var f_len = f.length()
		var off = net_torque / f_len
		var fu = f.normalized()
		# perp sign chosen to match r.cross(F) convention (same as in previous LoA code)
		var perp = Vector2(fu.y, -fu.x)
		var offset_v = perp * off
		var loa_center = uni + offset_v
		var ln: float = 450.0
		var loa_start = loa_center - fu * ln
		var loa_end = loa_center + fu * ln
		draw_line(loa_start, loa_end, Color(1.0, 0.6, 0.0, 0.7), 1.5)  # orange for actual LoA
		draw_circle(loa_center, 3.0, Color(1.0, 0.6, 0.0, 0.9))

	# === Cross markers (+) for engines within half a tile of the ideal center line ===
	# These are the "on_line" engines (lever arm |r × desired| <= half tile from the thrust line through CoM).
	# Restored from the balancer classification fragment. Cyan crosses to visualize which engines
	# the balancer considers "central" and does not power-adjust.
	if _debug_font == null:
		_debug_font = ThemeDB.fallback_font
	for eng in on_line_engines:
		if eng and "local_pos" in eng:
			var p: Vector2 = eng.local_pos  # body-local position of the engine
			var cs: float = 12.0  # cross arm length
			var color := Color(0.0, 1.0, 1.0, 0.95)  # bright cyan
			draw_line(p - Vector2(cs, 0), p + Vector2(cs, 0), color, 2.0)
			draw_line(p - Vector2(0, cs), p + Vector2(0, cs), color, 2.0)
			draw_circle(p, 2.5, color)

			# label the reduction limit for on_line (should be 0)
			var lim = reduction_limits.get(eng, 0.0)
			var txt = "red %d%%" % int(lim * 100)
			if _debug_font == null:
				_debug_font = ThemeDB.fallback_font
			var lp = p + Vector2(14, -8)
			draw_string(_debug_font, lp + Vector2(1,1), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color.BLACK)
			draw_string(_debug_font, lp, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(0,1,1))

	# === Different cross markers (magenta) for engines on the side to balance ===
	# These are selected from good_engines: the ones on the side where the net vector is shifted
	# (based on sign of initial_off / torque). Balancer will reduce their power (capped by distance rank
	# to the ideal line: far ones up to 100% red allowed, closer less; on_line within half-tile always full).
	for eng in to_balance_engines:
		if eng and "local_pos" in eng:
			var p: Vector2 = eng.local_pos
			var cs: float = 10.0
			var color := Color(1.0, 0.0, 1.0, 0.95)  # magenta
			draw_line(p - Vector2(cs, 0), p + Vector2(cs, 0), color, 2.5)
			draw_line(p - Vector2(0, cs), p + Vector2(0, cs), color, 2.5)
			draw_circle(p, 2.0, color)

			# label the reduction limit (max allowed red %)
			var lim = reduction_limits.get(eng, 0.0)
			var txt = "red %d%%" % int(lim * 100)
			if _debug_font == null:
				_debug_font = ThemeDB.fallback_font
			var lp = p + Vector2(14, -8)
			draw_string(_debug_font, lp + Vector2(1,1), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color.BLACK)
			draw_string(_debug_font, lp, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(1,0,1))

	# === Lime green crosses for rotation-classified engines (first stage rotation balancer) ===
	# Own list collected after linear balancer: powered engines whose local pos is >half-tile from *both*
	# CoM-centered perp axes (i.e. |dx|>16 and |dy|>16). These are the ones "used for rotation".
	# Drawn with different colors (green crosses + labels) per request. No reduction % yet (stage 1).
	for eng in rotation_engines:
		if eng and "local_pos" in eng:
			var p: Vector2 = eng.local_pos
			var cs: float = 11.0
			var color := Color(0.2, 0.95, 0.35, 0.92)  # lime green, distinct from cyan/magenta
			draw_line(p - Vector2(cs, 0), p + Vector2(cs, 0), color, 2.0)
			draw_line(p - Vector2(0, cs), p + Vector2(0, cs), color, 2.0)
			draw_circle(p, 2.2, color)

			var txt = "ROT"
			var lim = rotation_max_powers.get(eng, 1.0)
			var lim_txt = "max %d%%" % int(lim * 100)
			if _debug_font == null:
				_debug_font = ThemeDB.fallback_font
			var lp = p + Vector2(14, -8)
			draw_string(_debug_font, lp + Vector2(1,1), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color.BLACK)
			draw_string(_debug_font, lp, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, color)
			# show the max thrust limit (ranked by lever/distance, smaller for weaker rotation engines)
			var lp2 = p + Vector2(14, 6)
			draw_string(_debug_font, lp2 + Vector2(1,1), lim_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color.BLACK)
			draw_string(_debug_font, lp2, lim_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, color)

	# === Yellow current net thrust vector ===
	# Positioned by its mathematical sum: the vector (direction + magnitude) is exactly ΣF_i
	# (net_force from the per-engine sum in ThrustManager, recomputed on balancer steps too).
	# The *starting point* is the average of the starting coordinates (nozzles) of the active
	# engine vectors (from the same _debug_thrusts used for reds). 
	# For diagonals / mixed directions (non-parallel thrusts) the simple nozzle avg may not exactly
	# coincide with the torque-derived LoA point. To ensure the yellow *arrow line* lies on the
	# brown/orange LoA line (as required for the viz), we compute the math application point lc
	# from net_torque and use it as draw_start for the arrow. (The avg_start is still calculated
	# and can be used for other checks/markers.)
	if local_net_force.length() > 10.0:
		var sc: float = 0.05
		var f = local_net_force
		var draw_start = avg_start
		if abs(net_torque) > 0.001:
			var fl = f.length()
			var o = net_torque / fl
			var fu = f.normalized()
			var pr = Vector2(fu.y, -fu.x)
			var lc = uni + pr * o
			draw_start = lc  # force arrow to start on the LoA so the yellow line lies on brown
		var ae: Vector2 = draw_start + f * sc
		draw_line(draw_start, ae, Color(1.0, 0.9, 0.2, 1.0), 2.0)  # thinner
		var d: Vector2 = f.normalized()
		var hl: float = 8.0
		draw_line(ae, ae - d.rotated(0.4) * hl, Color(1.0, 0.9, 0.2, 1.0), 1.5)
		draw_line(ae, ae - d.rotated(-0.4) * hl, Color(1.0, 0.9, 0.2, 1.0), 1.5)
		# small marker at the nozzle-weighted avg (to see "engine thrust center" vs the math lc used for arrow)
		draw_circle(avg_start, 2.0, Color(1.0, 0.9, 0.2, 0.7))

	# === Purple own sum thrust vector for the rotation engines (stage 1) ===
	# Exactly analogous to the yellow net (force sum + force-weighted nozzle avg start),
	# but only over the rotation_engines subset collected by the rotation classification.
	# Different color (purple/violet). Starts from its own avg (or CoM if none).
	# This visualizes "свой собственный суммарный вектор тяги" for the rotation balancer path.
	if local_rotation_net.length() > 5.0:
		var sc: float = 0.05
		var f = local_rotation_net
		var draw_start = rot_avg_start if rot_active_data.size() > 0 else uni
		var ae: Vector2 = draw_start + f * sc
		var rcol := Color(0.65, 0.25, 0.95, 0.95)  # purple, distinct from yellow/orange/red
		draw_line(draw_start, ae, rcol, 2.5)
		var d: Vector2 = f.normalized()
		var hl: float = 8.0
		draw_line(ae, ae - d.rotated(0.4) * hl, rcol, 1.5)
		draw_line(ae, ae - d.rotated(-0.4) * hl, rcol, 1.5)
		# small label near head
		if _debug_font == null:
			_debug_font = ThemeDB.fallback_font
		draw_string(_debug_font, ae + Vector2(6, 4), "rot", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(0.3, 0.1, 0.4))
