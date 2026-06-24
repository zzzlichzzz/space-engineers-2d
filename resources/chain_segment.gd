# chain_segment.gd
extends RigidBody2D

var player: RigidBody2D = null

# Накопитель импульсов — сюда будут приходить все силы натяжения
var pending_impulse: Vector2 = Vector2.ZERO

func _integrate_forces(state: PhysicsDirectBodyState2D):
	#var old_vel = state.linear_velocity
	

	
	if pending_impulse.length_squared() > 0.0001:
		var max_imp = player.MAX_IMPULSE
		
			# === ИСКЛЮЧЕНИЕ ДЛЯ КРЮКА ===
		#if name == "GrappleHook":
			#max_imp = player.MAX_GRAPPLE_IMPULSE
			
		# Жёсткий лимит, чтобы низкомассовые узлы не разлетались
		pending_impulse = pending_impulse.limit_length(max_imp)
		state.apply_central_impulse(pending_impulse * player.ROPE_DAMPING)
		
		## === ЛОГИРОВАНИЕ РЕАЛЬНО ПРИЛОЖЕННОЙ СИЛЫ ===
		#var applied = pending_impulse
		#var new_vel = state.linear_velocity
		#var delta_vel = new_vel - old_vel
		#
		#if Engine.get_physics_frames() % 1 == 0:
			#print("⚙️ %s | applied_impulse=%.2f,%.2f | delta_vel=%.2f,%.2f | new_vel=%.2f,%.2f" % [
				#name,
				#applied.x, applied.y,
				#delta_vel.x, delta_vel.y,
				#new_vel.x, new_vel.y
			#])
		
		pending_impulse = Vector2.ZERO
	
	# === ОДНОСТОРОННЯЯ КОЛЛИЗИЯ ===
	if state.get_contact_count() > 0:
		for i in range(state.get_contact_count()):
			var other = state.get_contact_collider_object(i)
			if other and other != player and not other.is_in_group("grapple_hook"):
				
				
				# === ИСКЛЮЧЕНИЕ ДЛЯ САМОГО КРЮКА ===
				if name == "GrappleHook" :
					# Крюк после зацепления — только сильно тормозится, но НЕ отталкивается
					state.linear_velocity *= 0.18
					state.angular_velocity *= 0.2

					# === ПРЕДЫДУЩАЯ ВЕРСИЯ ===
					# Зацепление происходило только через отдельный _check_hit() запрос
					# Крюк часто отскакивал до того, как запрос успевал сработать

					# === НОВАЯ ВЕРСИЯ ===
					# Пытаемся зацепиться в момент реального физического контакта
					if player and player.grapple_state == "shooting":
						for contact_count in range(state.get_contact_count()):
							var other_coll = state.get_contact_collider_object(contact_count)
							if other_coll and other_coll is RigidBody2D and other_coll != player:
								if other_coll.is_in_group("rigid_bodies") or other_coll.is_in_group("items") or other_coll.is_in_group("mobs"):
									player._on_grapple_contact(other_coll, state.get_contact_collider_position(contact_count))
									break
					break
				
				# Веревка сильно реагирует на удар (тормозится + отскакивает)
				state.linear_velocity *= 0.0      # ← подбирай (меньше = сильнее торможение)
				state.angular_velocity *= 0.0
				
				# Лёгкое отталкивание веревки от тела
				var normal = state.get_contact_local_normal(i)
				state.apply_central_impulse(-normal * 100)  # ← подбирай силу отталкивания
				break
