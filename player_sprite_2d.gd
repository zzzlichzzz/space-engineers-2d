### скрипт player_sprite_2d.gd ### управляет внешностью

extends Sprite2D

# Текстуры для четырёх направлений (настраиваются в редакторе)
@export var texture_up_right: Texture2D
@export var texture_down_right: Texture2D
@export var texture_down_left: Texture2D
@export var texture_up_left: Texture2D

# Настройки анимации
@export var frame_duration: float = 0.2  # Длительность одного кадра (в секундах)

var player = get_parent()
var current_frame: int = 0  # Текущий индекс кадра
var animation_timer: float = 0.0  # Таймер для смены кадров

func _ready():
	# Устанавливаем начальную текстуру
	if texture_down_right:
		texture = texture_down_right
	#else:
		#print("PlayerSprite: _ready: Текстура texture_down_right не задана")

func _process(delta):
	if player and not player.visible:  # Не обновляем текстуру, если игрок невидим
		return
	# Получаем ввод игрока
	var input = Vector2.ZERO
	input.x = Input.get_axis("move_left", "move_right")
	input.y = Input.get_axis("move_up", "move_down")
	
	# Если нет ввода, сохраняем текущий кадр
	if input == Vector2.ZERO:
		return
	
	# Обновляем таймер анимации
	animation_timer += delta
	if animation_timer < frame_duration:
		return
	animation_timer = 0.0
	
	# Определяем кадр на основе ввода
	var new_frame: int = current_frame  # Сохраняем текущий, если не изменился
	if input.x > 0.1 and abs(input.y) < 0.1:  # Вправо
		new_frame = 2  # Вниз-вправо
	elif input.x < -0.1 and abs(input.y) < 0.1:  # Влево
		new_frame = 3  # Вниз-лево
	elif input.y > 0.1 and input.x > 0.1:  # Вниз+вправо
		new_frame = 2  # Вниз-вправо
	elif input.y > 0.1 and input.x < -0.1:  # Вниз+влево
		new_frame = 3  # Вниз-лево
	elif input.y < -0.1 and input.x > 0.1:  # Вверх+вправо
		new_frame = 1  # Вверх-вправо
	elif input.y < -0.1 and input.x < -0.1:  # Вверх+влево
		new_frame = 0  # Вверх-лево
	elif input.y > 0.1:  # Только вниз
		new_frame = 3 if current_frame in [0, 3] else 2  # Приоритет вниз-лево или вниз-вправо
	elif input.y < -0.1:  # Только вверх
		new_frame = 0 if current_frame in [0, 3] else 1  # Приоритет вверх-лево или вверх-вправо
	
	# Обновляем текстуру, если кадр изменился
	if new_frame != current_frame:
		current_frame = new_frame
		match current_frame:
			0:
				if texture_up_left:
					texture = texture_up_left
			1:
				if texture_up_right:
					texture = texture_up_right
			2:
				if texture_down_right:
					texture = texture_down_right
			3:
				if texture_down_left:
					texture = texture_down_left
		#print("PlayerSprite: Обновлён кадр:", current_frame, "Ввод:", input)



###____________________КОНЕЦ СКРИПТА____________________###
