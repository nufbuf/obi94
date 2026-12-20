extends Node

const I18nScript = preload("res://scripts/core/i18n.gd")

# ==============================================================================
# FPV Football Game Rules & Balance Constants (ДОК v0.2 + ТЗ)
# Единый конфиг баланса, таймингов и профилей режимов игры (9 логических секций).
# ==============================================================================

# ==============================================================================
# 1. Метаданные, режимы игры и фазы матча
# ==============================================================================
const GAME_NAME: String = "FPV Football"
const GAME_VERSION: String = "0.8.0"
const RAID_MULTIPLIER: float = 1.75

const MAP_PATH: String = "res://maps/test_arena/map.tscn"
const ARENA_LENGTH: float = 100.0

# Геометрия дрона (базовая константа размещена здесь, т.к. PIXEL_SIZE зависит от неё)
const DRONE_DIAMETER: float = 0.35              # Диаметр дрона ~0.35 м (5.1" винты на раме 225 мм)

# Константы пиксельной покраски объектов (фиксированный размер пикселя)
const PIXEL_SIZE: float = DRONE_DIAMETER / 10.0 # 0.035 м (3.5 см на пиксель — 1/10 от размера дрона)
const PIXEL_DENSITY: float = 1.0 / PIXEL_SIZE   # ~28.5714 пикселей на метр
const MIN_MAP_OBJECT_SIZE: float = 0.11         # 1/4 диаметра дрона (0.44 м / 4)
const MIN_MAP_OBJECT_THICKNESS: float = 0.04    # Минимальная толщина плоских элементов (стенки, плиты)

# Режимы игры (ДОК §3, §15)
enum GameMode { MODE_1V1, MODE_2V2, MODE_4V4 }
enum PlayMode { FOOTBALL, DUEL, FREE_FLIGHT, FREEZE_TAG }

# Фазы матча (ДОК §4.4, §5.7)
enum MatchPhase {
	LOBBY,               # 0 — Сбор игроков в лобби
	READY_CHECK,         # 1 — WARMUP: разминка без мяча, ожидание готовности управления
	PRE_MATCH_COUNTDOWN, # 2 — 15 с предматчевый отсчёт на спавнах (управление заблокировано, мяч в центре)
	PLAYING,             # 3 — Активный матч (таймер 5/7/10 минут)
	GOAL_PAUSED,         # 4 — Пауза и отсчёт после гола
	OVERTIME,            # 5 — Овертайм до первого гола (Golden Goal)
	ENDED,               # 6 — Итоговый свисток, показ статистики
	WARMUP = 1           # Алиас для фазы разминки
}

static var play_mode: PlayMode = PlayMode.FOOTBALL
static var current_mode: GameMode = GameMode.MODE_4V4
static var current_phase: MatchPhase = MatchPhase.LOBBY
static var exploding_ball_enabled: bool = false
static var knockout_ball_enabled: bool = true

enum GoalScoringMode { BOTH = 0, ONLY_DRONE = 1, ONLY_THROW = 2 }
static var goal_scoring_mode: int = GoalScoringMode.BOTH

static func clamp_goal_scoring_mode(value: int) -> int:
	return clampi(value, GoalScoringMode.BOTH, GoalScoringMode.ONLY_THROW)

static func is_drone_goal_allowed() -> bool:
	return clamp_goal_scoring_mode(goal_scoring_mode) != GoalScoringMode.ONLY_THROW

static func is_throw_goal_allowed() -> bool:
	return clamp_goal_scoring_mode(goal_scoring_mode) != GoalScoringMode.ONLY_DRONE

# Аудит расхождений таймингов:
# - Канонические активные значения для Футбола 4 на 4: BALL_WARNING_TIME = 7.0,
#   BALL_HOLD_TIME = 10.0, RESPAWN_DELAY_SEC = 10.0 (2 с экран смерти + 8 с реплей).
# - Каноническое время возрождения для Дуэли: get_duel_respawn_delay() (1..10 с, дефолт 5 с).
# - Значения hot_ball_warn/hot_ball_drop в MODE_1V1/MODE_2V2 и respawn_delay = 3.0 в MODE_CONFIGS
#   сохранены без изменений для обратной совместимости со старыми тестами (test_proxy_ball_authority,
#   test_football_mechanics).
const MODE_CONFIGS = {
	GameMode.MODE_1V1: {
		"name": "1v1 (legacy)",
		"team_size": 1,
		"match_duration": 300.0,       # 5 минут
		"match_duration_sec": 300.0,
		"goal_limit": 5,               # Лимит 5 голов
		"overtime_duration": 120.0,    # 2 минуты (до 1-го гола)
		"carrier_slowdown": 0.15,      # 15% замедление
		"hot_ball_warn": 14.0,         # 14 с предупреждение
		"hot_ball_drop": 20.0,         # 20 с максимум удержания (выбивание)
		"respawn_delay": 3.0,          # 3 с респавн
		"pass_enabled": false,         # Передач нет (устарело)
		"throw_enabled": true,         # Бросок доступен
	},
	GameMode.MODE_2V2: {
		"name": "2v2 (legacy)",
		"team_size": 2,
		"match_duration": 300.0,       # 5 минут
		"match_duration_sec": 300.0,
		"goal_limit": 7,               # Лимит 7 голов
		"overtime_duration": 120.0,    # 2 минуты
		"carrier_slowdown": 0.15,      # 15% замедление
		"hot_ball_warn": 25.0,         # 25 с предупреждение
		"hot_ball_drop": 35.0,         # 35 с максимум удержания (выбивание)
		"respawn_delay": 3.0,          # 3 с респавн
		"pass_enabled": true,          # Для совместимости со старыми тестами
		"throw_enabled": true,         # Бросок доступен
	},
	GameMode.MODE_4V4: {
		"name": "4v4",
		"team_size": 4,
		"match_duration": 300.0,       # 5 минут
		"match_duration_sec": 300.0,
		"goal_limit": 10,              # Лимит 10 голов
		"overtime_duration": 180.0,    # 3 минуты
		"carrier_slowdown": 0.15,      # 15% замедление
		"hot_ball_warn": 7.0,          # 7 с предупреждение (за 3 с до сброса)
		"hot_ball_drop": 10.0,         # 10 с максимум удержания (выбивание)
		"respawn_delay": 3.0,          # 3 с респавн
		"pass_enabled": true,          # Для совместимости
		"throw_enabled": true,         # Бросок доступен
	}
}

## Получение настроек для указанного или текущего режима (всегда 4 на 4)
static func get_mode_cfg(mode: GameMode = GameMode.MODE_4V4) -> Dictionary:
	return MODE_CONFIGS.get(mode, MODE_CONFIGS[GameMode.MODE_4V4])

func get_current_mode_cfg() -> Dictionary:
	return MODE_CONFIGS[GameMode.MODE_4V4]


# ==============================================================================
# 2. Физика, геометрия и управление дрона (GEPRC MARK5 6S)
# ==============================================================================
const DRONE_MASS: float = 0.65                  # Полётная масса 650 г (дрон 400 г + LiPo 6S 250 г)
const DRONE_WHEELBASE: float = 0.225            # Колёсная база 225 мм (GEPRC MARK5 Wide X)
const DRONE_RADIUS: float = 0.22                # Радиус коллизии дрона (боты, карман ворот, редактор карт)
const DRONE_HULL_RADIUS: float = 0.16           # Внешний радиус плоского скруглённого корпуса локального дрона (~32 см)
const DRONE_HULL_HEIGHT: float = 0.064          # Высота (толщина) плоского корпуса локального дрона (~6.4 см, по модели манекена)
const DRONE_HULL_CAP_RADIUS: float = 0.11       # Радиус плоских верхней и нижней граней для устойчивой посадки
const DRONE_SAFE_MARGIN: float = 0.005          # Запас коллизии CharacterBody3D (5 мм)

const MAX_HP: float = 100.0                     # 100 HP у каждого дрона
const BASE_MAX_THRUST: float = 42.0             # Базовая тяга моторов для тестов совместимости (м/с²)
const SPEED_LIMIT_CEILING: float = 35.0         # Базовый потолок скорости для старых тестов (м/с)

# Характеристики силовой установки GEPRC MARK5 6S (4x SPEEDX2 2107.5 1960KV, Gemfan 5136)
const FLIGHT_MAX_THRUST: float = 102.6          # Пиковая тяга дрона: 66.7 Н / 0.65 кг ≈ 10.5g (м/с²)
const FLIGHT_DRAG_LINEAR: float = 0.03          # Линейное сопротивление воздуха (реальная аэродинамика 5" 6S, 650 г)
const FLIGHT_DRAG_QUAD: float = 0.012           # Квадратичное сопротивление (0.5*rho*Cd*A/m; свободное падение ~27 м/с)
const FLIGHT_AXIAL_THRUST_LOSS: float = 0.0175  # Осевая потеря тяги винтов 1 / v_pitch (v_pitch ≈ 57.1 м/с; макс. ~43.7 м/с)
const FLIGHT_THRUST_EXP: float = 1.8            # Нелинейная тяга пропеллеров (T ~ throttle^1.8, висение ~27%)
const FLIGHT_ROTOR_PLANE_DRAG: float = 0.90     # Поперечное сопротивление диска вращающихся винтов (H-force)
const FLIGHT_DRAG_SCALE: float = 0.55           # Множитель лобового сопротивления
const FLIGHT_MOTOR_RESPONSE: float = 0.030      # Время отклика моторов 30 мс
const FLIGHT_SPEED_LIMIT: float = 50.0          # Физический потолок скорости в дайве 50 м/с (180 км/ч)
const FLIGHT_HOVER_THROTTLE: float = 0.27       # Точка висения 6S фристайл-дрона (~27% стика при T ~ thr^1.8)
const FLIGHT_GRAVITY: float = 9.81              # Земная гравитация для естественного выбега и инерции (м/с²)
const FLIGHT_FALL_DRAG_SCALE: float = 1.0       # Изотропное сопротивление воздуха при падении (терминальная ~27 м/с = 97 км/ч)

# Поведение дрона в паузе, на полу и звук пролёта мимо (flyby)
const DRONE_PAUSE_DAMPING_RATE: float = 2.424   # Экспоненциальное затухание скорости в паузе (1/с)
const DRONE_DISARMED_FLOOR_DECEL: float = 20.0  # Торможение по горизонтали при DISARMED (м/с²)
const DRONE_FLOOR_BRAKE_THROTTLE: float = 0.05  # Порог газа для удержания на полу без скольжения
const DRONE_FLOOR_NORMAL_MIN_Y: float = 0.7     # Мин. Y-компонента нормали, считающаяся полом
const DRONE_FLOOR_BRAKE_DECEL: float = 18.0     # Торможение на полу при нулевом газе (м/с²)
const DRONE_FLOOR_STOP_SPEED: float = 0.25      # Скорость полной остановки на полу (м/с)
const DRONE_FLYBY_CHECK_INTERVAL: float = 0.10  # Интервал проверки пролёта мимо (с)
const DRONE_FLYBY_ENTER_DIST: float = 10.0      # Радиус срабатывания звука flyby (м)
const DRONE_FLYBY_EXIT_DIST: float = 16.0       # Радиус сброса гистерезиса flyby (м)
const DRONE_FLYBY_MIN_REL_SPEED: float = 16.0   # Мин. относительная скорость для звука flyby (м/с)
const DRONE_FLYBY_COOLDOWN_SEC: float = 2.5     # Кулдаун звука flyby на одного игрока (с)

# Шлейф дрона (ДОК §7, §15)
const TRAIL_LIFETIME_SEC: float = 0.85          # Время жизни шлейфа (0.7 - 1.0 с)


# ==============================================================================
# 3. Коллизии, урон и плазменные барьеры
# ==============================================================================
const DRONE_BOUNCE: float = 0.30                 # Коэффициент упругости отскока
const DRONE_BOUNCE_THRESHOLD_SPEED: float = 1.8  # Порог нормальной скорости для отскока (ниже — плавное скольжение)
const DRONE_WALL_FRICTION: float = 0.55          # Сохранение касательной скорости (гашение трением)
const DRONE_SAFE_TOUCH_SPEED: float = 4.0        # Безопасная скорость касания/посадки (ДОК §8: 4.0 м/с)
const COLLISION_REACT_COOLDOWN_SEC: float = 0.08 # Кулдаун повторной реакции на столкновение (с)

# Плазменный барьер открытых карт
const PLASMA_BARRIER_COOLDOWN_SEC: float = 0.25      # Кулдаун звука/лога удара о барьер (с)
const PLASMA_BARRIER_MIN_BOUNCE_SPEED: float = 3.0   # Мин. скорость отталкивания от плазменного барьера (м/с)
const PLASMA_BARRIER_BOUNCE_FACTOR: float = 0.55     # Доля входящей скорости при отскоке от барьера
const PLASMA_BARRIER_TANGENTIAL_DAMP: float = 0.85   # Сохранение касательной скорости вдоль барьера
const PLASMA_BARRIER_CHECK_MARGIN: float = 0.25      # Запас проверки нахождения внутри границ (м)
const PLASMA_BARRIER_CLAMP_MARGIN: float = 0.30      # Запас возврата внутрь границ при страховке (м)

# Урон от столкновений с препятствиями (ДОК §11, v0.6)
const IMPACT_DAMAGE_THRESHOLD_SPEED: float = 4.0   # Ниже 4 м/с урон = 0
const IMPACT_DAMAGE_BASE_DIVISOR: float = 18.0     # 18 м/с прибавки до смертельных 22 м/с
const IMPACT_DAMAGE_EXPONENT: float = 1.3          # было 1.5
const IMPACT_DAMAGE_MIN: float = 1.0               # минимальный урон от любого удара выше порога

## Расчёт урона от удара о поверхность по нормальной составляющей скорости
static func calculate_impact_damage(normal_speed: float) -> float:
	if normal_speed <= IMPACT_DAMAGE_THRESHOLD_SPEED:
		return 0.0
	var speed_excess: float = normal_speed - IMPACT_DAMAGE_THRESHOLD_SPEED
	var ratio: float = speed_excess / IMPACT_DAMAGE_BASE_DIVISOR
	return maxf(IMPACT_DAMAGE_MIN, 100.0 * pow(ratio, IMPACT_DAMAGE_EXPONENT))


# ==============================================================================
# 4. Тайминги матча, респауна и реплея
# ==============================================================================
const MATCH_DEFAULT_DURATION_SEC: float = 600.0  # Дефолт длительности матча (10 минут)
const INFINITE_SWAP_INTERVAL_SEC: float = 300.0  # Интервал смены сторон в бесконечном режиме (5 минут)
const HP_REPAIR_BASE_SEC: float = 0.0            # На базе HP не чинится во время матча (v0.5)
const PRE_MATCH_FREE_FLIGHT_SEC: float = 15.0    # ТЗ v12: 15 с предстартовый отсчет перед матчем
const PRE_MATCH_COUNTDOWN_SEC: float = 15.0      # ТЗ v12: 15 с предстартовый отсчет
const WARMUP_MAX_WAIT_SEC: float = 60.0          # Максимальное ожидание разминки (до готовности управления)
const READY_CHECK_TIMEOUT_SEC: float = 60.0      # Таймаут ожидания готовности
const WARMUP_COUNTDOWN_SEC: float = 60.0         # Разминка
const POST_GOAL_PAUSE_SEC: float = 5.0           # 5 с пауза после гола (сеть, отсчёт ПОСЛЕ телепорта до подачи)
const POST_GOAL_PAUSE_SOLO_SEC: float = 5.0      # соло: 5 с отсчёт после телепорта до подачи
const GOAL_CELEBRATION_SEC: float = 3.0          # TZ v0.9 §13.6 / ТЗ v0.10 §2: баннер гола показывается 3 секунды
const GOAL_CELEBRATION_SOLO_SEC: float = 3.0     # соло: баннер гола 3 секунды до телепорта
const GOAL_FADE_SEC: float = 0.4                 # полное затемнение: 0.2 в чёрный + 0.2 обратно
const GOAL_BANNER_SEC: float = 3.0               # Длительность баннера с результатом гола
const GOAL_COUNTDOWN_SEC: float = 5.0            # Длительность отсчёта 5-4-3-2-1 "ПОЕХАЛИ!"

# Возрождение (футбол)
const RESPAWN_DELAY_SEC: float = 10.0            # Футбол: 2 с экран смерти + 8 с реплей
const RESPAWN_INVULNERABILITY_SEC: float = 1.5   # Неуязвимость после спавна/респауна (с)

# Реплей гола и аварии
const REPLAY_RECORD_SEC: float = 10.0            # длина записи реплея
const REPLAY_POST_RECORD_SEC: float = 2.0        # дозапись после смерти/гола (с)
const REPLAY_MAX_SEC: float = 8.0                # макс. длительность фазы реплея на хосте
const REPLAY_TOTAL_SEC: float = 8.0              # полная длительность реплея на экране
const REPLAY_SLOW_FACTOR: float = 0.5            # множитель скорости в слоумо (в 2 раза замедление)
const REPLAY_NORMAL_PRE_SEC: float = 1.5         # нормальная скорость до слоумо
const REPLAY_POST_EVENT_SEC: float = 1.5         # показ после события (гол/удар)
const REPLAY_SLICE_PRE_SEC: float = 4.0          # буфер до события при нарезке реплея (с)
const REPLAY_SLOWMO_END_SEC: float = 6.5         # момент окончания слоумо на таймлайне реплея (с)
const REPLAY_CAM_DIST: float = 5.6               # дистанция камеры реплея (м)
const REPLAY_CAM_HEIGHT: float = 2.2             # высота камеры реплея (м)


# ==============================================================================
# 5. Мяч и механики футбола
# ==============================================================================
const BALL_HOLD_TIME: float = 10.0               # Канонический лимит удержания мяча в 4v4 (с)
const BALL_WARNING_TIME: float = 7.0             # Каноническое предупреждение горячего мяча в 4v4 (с)
const BALL_CENTER_Y: float = 7.5                 # Высота центрального мяча / пьедесталов
const BALL_RADIUS: float = 0.25                  # Радиус мяча 0.25 м (диаметр 0.50 м)
const PICKUP_RADIUS: float = 1.50                # TZ v0.9 §13.16: удвоен с 0.75 м (×2 хитбокс захвата)
const TOUCH_RADIUS: float = 1.50                 # TZ v0.9 §13.16: удвоен с 0.75 м (×2 хитбокс перехвата)

# Настраиваемый радиус касания между игроками (отбор/выбивание мяча в Футболе и касание в Дуэли)
const PLAYER_TOUCH_RADIUS_MIN: float = 0.40
const PLAYER_TOUCH_RADIUS_MAX: float = 3.00
const PLAYER_TOUCH_RADIUS_STEP: float = 0.10
const PLAYER_TOUCH_RADIUS_DEFAULT: float = 1.50
static var player_touch_radius: float = PLAYER_TOUCH_RADIUS_DEFAULT

static func clamp_player_touch_radius(value: float) -> float:
	return snappedf(clampf(value, PLAYER_TOUCH_RADIUS_MIN, PLAYER_TOUCH_RADIUS_MAX), PLAYER_TOUCH_RADIUS_STEP)

static func get_player_touch_radius() -> float:
	return clamp_player_touch_radius(player_touch_radius)

const THROW_SPEED: float = 20.0                  # Скорость броска 20 м/с
const BALL_MAX_SPEED: float = 45.0               # Максимальная скорость мяча 45 м/с
const BALL_DRAG: float = 0.45                    # Коэффициент экспоненциального сопротивления
const BALL_RESTITUTION: float = 0.55             # Коэффициент отскока от стен
const BALL_THROW_LOCKOUT: float = 0.35           # Запрет повторного подбора после броска (с)
const THROW_PICKUP_COOLDOWN_SEC: float = 5.0     # 5 с кулдаун подбора выброшенного мяча для бросившего
const STEAL_COOLDOWN: float = 2.0                # 2.0 с кулдаун на отбор между противниками в обе стороны
const BALL_PICKUP_PROTECTION: float = 1.5        # 1.5 с защиты после взятия свободного мяча
const BALL_STEAL_PROTECTION: float = 2.0         # 2.0 с защиты после отбора мяча у врага
const HOT_BALL_PICKUP_COOLDOWN: float = 3.0      # 3 с запрет подбора после сброса горячего мяча
const KNOCKOUT_PICKUP_COOLDOWN: float = 1.2      # 1.2 с запрет подбора после выбивания мяча для участников столкновения
const BALL_POCKET_RESCUE_SEC: float = 0.5        # мяч внутри кармана дольше этого времени возвращается в центр
const POST_GOAL_BALL_OFFSET_RATIO: float = 0.25  # Смещение мяча на 25% ближе к проигравшим

# Бросок, выбивание (knockout) и парная схватка за мяч (BallController)
const BALL_THROW_VEL_INHERIT: float = 0.35       # Доля скорости дрона, добавляемая к броску
const BALL_RELEASE_OFFSET: float = 0.55          # Вынос мяча перед дроном при броске/выбивании (м)
const BALL_KNOCKOUT_VEL_WEIGHT: float = 0.65     # Вес направления скорости атакующего при выбивании
const BALL_KNOCKOUT_PUSH_WEIGHT: float = 0.35    # Вес вектора от атакующего к жертве при выбивании
const BALL_KNOCKOUT_VEL_MULT: float = 0.75       # Множитель скорости атакующего при выбивании мяча
const BALL_KNOCKOUT_SPEED_BASE: float = 8.0      # Базовый импульс выбитого мяча (м/с)
const BALL_KNOCKOUT_SPEED_MIN: float = 12.0      # Мин. скорость выбитого мяча (м/с)
const BALL_KNOCKOUT_SPEED_MAX: float = 28.0      # Макс. скорость выбитого мяча (м/с)
const BALL_PAIR_RADIUS: float = 3.0              # Радиус парного столкновения за мяч (м)
const BALL_PAIR_RETAKE_RADIUS: float = 3.5       # Радиус ответного отбора в паре (м)
const BALL_PAIR_RETAKE_DELAY: float = 0.18       # Задержка окна парного перехвата (с)
const BALL_PAIR_LOCK_SEC: float = 2.5            # Блокировка повторной парной схватки (с)

# Спасение застрявшего мяча (BallRescueSystem)
const BALL_STUCK_SPEED: float = 0.3              # Скорость ниже порога считается неподвижностью (м/с)
const BALL_STUCK_RESCUE_SEC: float = 5.0         # Через сколько секунд неподвижности спасать мяч (с)
const BALL_STUCK_FREE_PATH: float = 3.0          # Мин. свободный проход для дрона к мячу (м)

# Устаревшие константы передачи (сохранены для совместимости со старыми вызовами)
const PASS_CONTACT_RADIUS: float = 0.70
const PASS_WINDOW_DURATION: float = 5.0
const PASS_BUTTON_COOLDOWN: float = 2.0
const PASS_RETAKE_COOLDOWN: float = 0.0          # 0.0 с: мгновенный обратный пас тиммейту
const PASS_PICKUP_COOLDOWN_SEC: float = 3.0      # 3 с кулдаун на повторный подбор отдавшему пас
const PASS_HOLD_TIME: float = 1.0
const PASS_REVERT_SPEED: float = 0.5


# ==============================================================================
# 6. Ворота, карман и анти-автобус (OO7)
# ==============================================================================
# Кольцо и ворота v0.6
const RING_CENTER_Y: float = 12.5               # Высота центра кольца (центр стены)
const RING_DIAMETER: float = 2.80               # Просвет кольца и отверстия (v0.8: удвоено с 1.40)
const RING_TUBE_RADIUS: float = 0.08            # Радиус сечения трубки кольца
const RING_FRONT_OFFSET: float = 0.12           # Вынос кольца от стены (больше RING_TUBE_RADIUS, без z-fighting)
const COLLAR_SIZE: float = 6.0                  # Сторона квадрата воротника (v0.8: удвоено с 3.0)
const GOAL_Z_FACE: float = 50.0
const END_WALL_T: float = 0.4

# Карман за отверстием v0.6/v0.8
const GOAL_POCKET_SIZE: Vector3 = Vector3(3.2, 3.2, 1.8)   # внутренний размер: X, Y, Z (глубина на 1.5 дрона с запасом)
const GOAL_POCKET_WALL_T: float = 0.3
# Алиасы старых имён, чтобы не ломать вызовы и тесты
const GOAL_ROOM_WIDTH: float = 3.2
const GOAL_ROOM_HEIGHT: float = 3.2
const GOAL_ROOM_DEPTH: float = 1.8

# Лимит нахождения в кармане без гола (анти-кемпинг)
const ROOM_MAX_STAY_SEC: float = 2.0
const ROOM_WARN_STAY_SEC: float = 1.0
const ROOM_REENTRY_COOLDOWN: float = 3.0

# Метка и визуал ворот в HUD (v0.7)
const GATE_MARKER_LIFT: float = 3.2             # на сколько выше центра кольца стоит якорь метки (v0.8: удвоено с 1.6)
const GATE_NEON_RING_ENABLED: bool = true
const GATE_NEON_RING_RADIUS: float = 4.8        # радиус декоративного кольца на торцевой стене (v0.8: удвоено с 2.4)
const GATE_NEON_RING_TUBE: float = 0.04
const GATE_NEON_RING_ENERGY: float = 2.0        # слабее основного кольца (у него 4.0)

static var active_goal_transforms: Dictionary = {}
static var active_goal_pocket_size: Vector3 = GOAL_POCKET_SIZE

static func register_goal_pocket(team: String, trans: Transform3D, pocket_size: Vector3 = GOAL_POCKET_SIZE) -> void:
	active_goal_transforms[team.to_lower()] = trans
	active_goal_pocket_size = pocket_size

static func unregister_goal_pockets() -> void:
	active_goal_transforms.clear()

## ЕДИНСТВЕННОЕ место, где определена граница кармана ворот команды
static func goal_pocket_aabb(team: String) -> AABB:
	var t = team.to_lower()
	var s: Vector3 = active_goal_pocket_size
	if active_goal_transforms.has(t):
		var xf: Transform3D = active_goal_transforms[t]
		var center = xf * Vector3(0.0, 0.0, s.z * 0.5)
		return AABB(center - s * 0.5, s)
	var y_min: float = RING_CENTER_Y - s.y * 0.5
	match t:
		"blue":    # за торцом z = -50: от -52.0 до -50.4
			return AABB(Vector3(-s.x * 0.5, y_min, -(GOAL_Z_FACE + END_WALL_T + s.z)), s)
		"orange":  # за торцом z = +50: от +50.4 до +52.0
			return AABB(Vector3(-s.x * 0.5, y_min, GOAL_Z_FACE + END_WALL_T), s)
	return AABB()

## Дрон целиком внутри кармана (с учётом радиуса дрона и формы отверстия ворот)
static func is_point_in_goal_pocket(pos: Vector3, team: String, margin: float = DRONE_RADIUS) -> bool:
	var t = team.to_lower()
	if active_goal_transforms.has(t):
		var xf: Transform3D = active_goal_transforms[t]
		var local_p: Vector3 = xf.affine_inverse() * pos
		var s: Vector3 = active_goal_pocket_size
		# Круглое сечение туннеля ворот: радиус отверстия кольца RING_DIAMETER * 0.5 = 1.40м
		var ring_r: float = RING_DIAMETER * 0.5 - margin
		var rad_sq: float = local_p.x * local_p.x + local_p.y * local_p.y
		if rad_sq > (ring_r * ring_r):
			return false
		# По Z дрон должен быть за плоскостью кольца внутри кармана
		return local_p.z >= maxf(margin, 0.22) and local_p.z <= (s.z - margin)
	var box: AABB = goal_pocket_aabb(team)
	if box.size == Vector3.ZERO:
		return false
	return box.grow(-margin).has_point(pos)

## Мгновенная фиксация взятия ворот при пересечении кольца с мячом
static func is_goal_scored(pos: Vector3, team: String) -> bool:
	var t = team.to_lower()
	if active_goal_transforms.has(t):
		var xf: Transform3D = active_goal_transforms[t]
		var local_p: Vector3 = xf.affine_inverse() * pos
		var s: Vector3 = active_goal_pocket_size
		# Полный радиус кольца (1.40 м)
		var ring_r: float = RING_DIAMETER * 0.5
		var rad_sq: float = local_p.x * local_p.x + local_p.y * local_p.y
		if rad_sq > (ring_r * ring_r):
			return false
		# Влёт фиксируется строго внутри кармана от плоскости кольца до задней стенки
		return local_p.z >= 0.0 and local_p.z <= (s.z - 0.05)
	var box: AABB = goal_pocket_aabb(team)
	if box.size == Vector3.ZERO:
		return false
	return box.has_point(pos)

# Защита от тактики «автобус» (OO7)
enum AntiBusMode { LIMIT_ONE_GK = 0, FOUR_SEC_RULE = 1, SHRINK_TACKLE = 2 }
enum AntiBusStatus { NONE = 0, GK_OK = 1, PAUSED_BALL = 2, WARNING = 3, SHRUNK = 4, FOUL = 5 }
static var anti_bus_mode: int = AntiBusMode.LIMIT_ONE_GK

const ANTI_BUS_ZONE_RADIUS_LIMIT_GK: float = 6.5
const ANTI_BUS_ZONE_RADIUS_FOUR_SEC: float = 5.5
const ANTI_BUS_ZONE_RADIUS_SHRINK: float = 7.0
const ANTI_BUS_HYSTERESIS_EXIT_EXTRA: float = 0.75
const ANTI_BUS_TACKLE_SHRINK_RADIUS: float = 0.55
const ANTI_BUS_SPAWN_GRACE_SEC: float = 4.0
const ANTI_BUS_LIMIT_GK_BUILD_SEC: float = 3.0
const ANTI_BUS_LIMIT_GK_FOUL_SEC: float = 3.5
const ANTI_BUS_FOUR_SEC_BUILD_SEC: float = 4.0
const ANTI_BUS_FOUR_SEC_FOUL_SEC: float = 2.5
const ANTI_BUS_FOUR_SEC_BALL_PAUSE_DIST: float = 10.0
const ANTI_BUS_LEAKY_DECAY_RATE: float = 0.65
const ANTI_BUS_PUSH_SPEED: float = 11.0

static func clamp_anti_bus_mode(value: int) -> int:
	return clampi(value, AntiBusMode.LIMIT_ONE_GK, AntiBusMode.SHRINK_TACKLE)

static func get_anti_bus_mode_title(mode: int) -> String:
	match clamp_anti_bus_mode(mode):
		AntiBusMode.FOUR_SEC_RULE:
			return I18nScript.t("4-second rule")
		AntiBusMode.SHRINK_TACKLE:
			return I18nScript.t("Steal shrink")
		_:
			return I18nScript.t("1 GK limit")

static func get_anti_bus_mode_desc(mode: int) -> String:
	match clamp_anti_bus_mode(mode):
		AntiBusMode.FOUR_SEC_RULE:
			return I18nScript.t("You cannot stay within 5.5 m of the goal for more than 4 s even alone\n(paused when the ball is within 10 m).\nFoul: pushback and 2.5 s steal disable.")
		AntiBusMode.SHRINK_TACKLE:
			return I18nScript.t("Soft mode: with 2+ defenders within 7.0 m of the goal,\nthe steal radius shrinks to 0.55 m,\nno fouls or pushbacks.")
		_:
			return I18nScript.t("1 goalkeeper allowed within 6.5 m of the goal.\nWith 2+ defenders steal shrinks (0.55 m);\nextra defender gets a foul after 3 s (steal disabled 3.5 s + pushback).")

static func get_anti_bus_zone_enter_radius(mode: int = -1) -> float:
	var m: int = clamp_anti_bus_mode(anti_bus_mode if mode < 0 else mode)
	match m:
		AntiBusMode.FOUR_SEC_RULE:
			return ANTI_BUS_ZONE_RADIUS_FOUR_SEC
		AntiBusMode.SHRINK_TACKLE:
			return ANTI_BUS_ZONE_RADIUS_SHRINK
		_:
			return ANTI_BUS_ZONE_RADIUS_LIMIT_GK

static func get_goal_reference_transform(team: String) -> Transform3D:
	var t: String = team.to_lower()
	if active_goal_transforms.has(t):
		return active_goal_transforms[t]
	if t == "blue":
		return Transform3D(Basis.from_euler(Vector3(0.0, PI, 0.0)), Vector3(0.0, RING_CENTER_Y, -40.0))
	return Transform3D(Basis.IDENTITY, Vector3(0.0, RING_CENTER_Y, 40.0))

static func get_goal_zone_distance(pos: Vector3, team: String) -> float:
	var xf: Transform3D = get_goal_reference_transform(team)
	return (xf.affine_inverse() * pos).length()

static func is_behind_goal_backwall(pos: Vector3, team: String) -> bool:
	var xf: Transform3D = get_goal_reference_transform(team)
	var local_p: Vector3 = xf.affine_inverse() * pos
	return local_p.z > (active_goal_pocket_size.z + 0.6)

static func get_goal_push_direction(pos: Vector3, team: String) -> Vector3:
	var xf: Transform3D = get_goal_reference_transform(team)
	var local_p: Vector3 = xf.affine_inverse() * pos
	var local_dir := Vector3(clampf(local_p.x * 0.25, -0.45, 0.45), clampf(local_p.y * 0.15, -0.25, 0.25), -1.0).normalized()
	return (xf.basis * local_dir).normalized()


# ==============================================================================
# 7. Режим «Дуэль» (догонялки 1 на 1)
# ==============================================================================
const DUEL_START_SCORE: int = 10000
const DUEL_MAX_SCORE: int = 999999
const DUEL_DEFAULT_DURATION_SEC: float = 300.0
const DUEL_RATE_MIN: float = 20.0
const DUEL_RATE_MAX: float = 300.0
const DUEL_RATE_MIN_DIST: float = 1.0
const DUEL_RATE_MAX_DIST: float = 50.0
const DUEL_RATE_CURVE: float = 2.5
const DUEL_TAG_COOLDOWN: float = 3.0
const DUEL_RESPAWN_DELAY_MIN: int = 1
const DUEL_RESPAWN_DELAY_MAX: int = 10
const DUEL_RESPAWN_DELAY_DEFAULT: int = 5
const DUEL_RESPAWN_DELAY_SEC: float = 5.0
static var duel_respawn_delay_sec: int = DUEL_RESPAWN_DELAY_DEFAULT
const DUEL_PENALTY_MIN: float = 30.0
const DUEL_PENALTY_MAX: float = 600.0
const DUEL_PENALTY_MAX_DEPTH: float = 25.0
const DUEL_PENALTY_CURVE: float = 1.3
const DUEL_RUNNER_SLOWDOWN_DEFAULT_PCT: int = 10
const DUEL_RUNNER_SLOWDOWN_MAX_PCT: int = 30
const DUEL_BOUNTY_RATE_PER_SEC: float = 65.0
const DUEL_BOUNTY_MAX: int = 8000
const DUEL_BOUNTY_STEAL_RATIO: float = 0.40
const DUEL_BOUNTY_FAST_MAX: float = 300.0
const DUEL_BOUNTY_FAST_WINDOW_SEC: float = 15.0
const DUEL_ZONE_MIN_RADIUS: float = 8.0
const DUEL_CHASER_OUT_PENALTY_MULT: float = 0.35

# Параметры и формулы прогрессивного замедления добычи в дуэли
const DUEL_SLOWDOWN_MAX_PCT_MIN: int = 0
const DUEL_SLOWDOWN_MAX_PCT_MAX: int = 60
const DUEL_SLOWDOWN_MAX_PCT_DEFAULT: int = 50
const DUEL_SLOWDOWN_MAX_PCT_STEP: int = 5
const DUEL_SLOWDOWN_RAMP_SEC_MIN: int = 5
const DUEL_SLOWDOWN_RAMP_SEC_MAX: int = 120
const DUEL_SLOWDOWN_RAMP_SEC_DEFAULT: int = 30
const DUEL_SLOWDOWN_RAMP_SEC_STEP: int = 5
const DUEL_SLOWDOWN_THRUST_BLEND: float = 0.45
const DUEL_SLOWDOWN_SPEED_LIMIT_MIN_MULT: float = 0.35

# Параметры усталости и восстановления (отдыха) добычи в дуэли
enum DuelFatigueState { PAUSED = 0, BUILDING = 1, REST_DELAY = 2, RECOVERING = 3 }
const DUEL_FATIGUE_REST_SPEED_ENTER: float = 3.0
const DUEL_FATIGUE_REST_SPEED_EXIT: float = 4.0
const DUEL_FATIGUE_REST_DELAY_SEC: float = 3.0
const DUEL_FATIGUE_RECOVERY_PCT_PER_SEC: float = 5.0

# Устаревшие константы замедления (сохранены для совместимости)
const DUEL_FATIGUE_START_SEC: float = 10.0
const DUEL_FATIGUE_RAMP_SEC: float = 45.0
const DUEL_FATIGUE_MAX_EXTRA_PCT: float = 30.0

static func is_duel() -> bool:
	return play_mode == PlayMode.DUEL

static func is_football() -> bool:
	return play_mode == PlayMode.FOOTBALL

static func is_free_flight() -> bool:
	return play_mode == PlayMode.FREE_FLIGHT

## Правило: в сетевой игре «Свободный полёт» не может быть с типом «Серьёзная игра».
static func is_serious_allowed_for_mode(pm: PlayMode = play_mode) -> bool:
	return pm != PlayMode.FREE_FLIGHT

static func is_freeze_tag() -> bool:
	return play_mode == PlayMode.FREEZE_TAG

static func has_ball_and_goals() -> bool:
	return play_mode == PlayMode.FOOTBALL

static func clamp_duel_respawn_delay(value: int) -> int:
	return clampi(value, DUEL_RESPAWN_DELAY_MIN, DUEL_RESPAWN_DELAY_MAX)

static func get_duel_respawn_delay() -> float:
	return float(clamp_duel_respawn_delay(duel_respawn_delay_sec))

static func clamp_duel_slowdown_max_pct(value: int) -> int:
	var clamped: int = clampi(value, DUEL_SLOWDOWN_MAX_PCT_MIN, DUEL_SLOWDOWN_MAX_PCT_MAX)
	return int(round(float(clamped) / float(DUEL_SLOWDOWN_MAX_PCT_STEP))) * DUEL_SLOWDOWN_MAX_PCT_STEP

static func clamp_duel_slowdown_ramp_sec(value: int) -> int:
	var clamped: int = clampi(value, DUEL_SLOWDOWN_RAMP_SEC_MIN, DUEL_SLOWDOWN_RAMP_SEC_MAX)
	return int(round(float(clamped) / float(DUEL_SLOWDOWN_RAMP_SEC_STEP))) * DUEL_SLOWDOWN_RAMP_SEC_STEP

static func calculate_duel_slowdown_progress(
		chase_elapsed_after_cd: float,
		max_pct: int = DUEL_SLOWDOWN_MAX_PCT_DEFAULT,
		ramp_sec: int = DUEL_SLOWDOWN_RAMP_SEC_DEFAULT) -> float:
	if clamp_duel_slowdown_max_pct(max_pct) <= 0:
		return 0.0
	var ramp: int = clamp_duel_slowdown_ramp_sec(ramp_sec)
	return clampf(maxf(0.0, chase_elapsed_after_cd) / float(ramp), 0.0, 1.0)

static func calculate_duel_slowdown_pct(
		chase_elapsed_after_cd: float,
		max_pct: int = DUEL_SLOWDOWN_MAX_PCT_DEFAULT,
		ramp_sec: int = DUEL_SLOWDOWN_RAMP_SEC_DEFAULT) -> float:
	var clamped_max: int = clamp_duel_slowdown_max_pct(max_pct)
	if clamped_max <= 0:
		return 0.0
	var progress: float = calculate_duel_slowdown_progress(chase_elapsed_after_cd, clamped_max, ramp_sec)
	return progress * float(clamped_max)

static func calculate_duel_slowdown_physics(slowdown_pct: float) -> Dictionary:
	var p: float = clampf(slowdown_pct / 100.0, 0.0, float(DUEL_SLOWDOWN_MAX_PCT_MAX) / 100.0)
	if p <= 0.0001:
		return {
			"pct": 0.0,
			"p": 0.0,
			"k": 1.0,
			"thrust_mult": 1.0,
			"drag_linear_mult": 1.0,
			"drag_quad_mult": 1.0,
			"axial_loss_mult": 1.0,
			"speed_limit_mult": 1.0,
		}
	var k: float = maxf(1.0 - p, 0.01)
	var thrust_mult: float = lerpf(1.0, k, DUEL_SLOWDOWN_THRUST_BLEND)
	return {
		"pct": p * 100.0,
		"p": p,
		"k": k,
		"thrust_mult": thrust_mult,
		"drag_linear_mult": thrust_mult / k,
		"drag_quad_mult": thrust_mult / (k * k),
		"axial_loss_mult": 1.0 / k,
		"speed_limit_mult": maxf(k, DUEL_SLOWDOWN_SPEED_LIMIT_MIN_MULT),
	}

static func step_duel_fatigue(
		current_pct: float,
		rest_hold_sec: float,
		was_resting: bool,
		runner_speed: float,
		in_safe_zone: bool,
		active: bool,
		delta: float,
		max_pct: int = DUEL_SLOWDOWN_MAX_PCT_DEFAULT,
		ramp_sec: int = DUEL_SLOWDOWN_RAMP_SEC_DEFAULT) -> Dictionary:
	var clamped_max: int = clamp_duel_slowdown_max_pct(max_pct)
	var clamped_ramp: int = clamp_duel_slowdown_ramp_sec(ramp_sec)
	var dt: float = maxf(0.0, delta)
	if clamped_max <= 0:
		return {
			"pct": 0.0,
			"progress": 0.0,
			"rest_hold_sec": 0.0,
			"is_resting": false,
			"state": DuelFatigueState.PAUSED,
		}
	var pct: float = clampf(current_pct, 0.0, float(clamped_max))
	var hold: float = maxf(0.0, rest_hold_sec)
	if not active:
		return {
			"pct": pct,
			"progress": clampf(pct / float(clamped_max), 0.0, 1.0),
			"rest_hold_sec": 0.0,
			"is_resting": false,
			"state": DuelFatigueState.PAUSED,
		}
	var is_resting: bool = false
	if in_safe_zone:
		if was_resting:
			is_resting = runner_speed <= DUEL_FATIGUE_REST_SPEED_EXIT
		else:
			is_resting = runner_speed <= DUEL_FATIGUE_REST_SPEED_ENTER
	var state: int = DuelFatigueState.BUILDING
	if not is_resting:
		hold = 0.0
		var build_rate: float = float(clamped_max) / float(clamped_ramp)
		pct = minf(float(clamped_max), pct + build_rate * dt)
		state = DuelFatigueState.BUILDING
	else:
		if pct <= 0.0001:
			pct = 0.0
			hold = minf(DUEL_FATIGUE_REST_DELAY_SEC, hold + dt)
			state = DuelFatigueState.PAUSED
		else:
			var prev_hold: float = hold
			hold = minf(DUEL_FATIGUE_REST_DELAY_SEC, hold + dt)
			if prev_hold + dt >= DUEL_FATIGUE_REST_DELAY_SEC:
				var rec_dt: float = maxf(0.0, (prev_hold + dt) - DUEL_FATIGUE_REST_DELAY_SEC) if prev_hold < DUEL_FATIGUE_REST_DELAY_SEC else dt
				pct = maxf(0.0, pct - DUEL_FATIGUE_RECOVERY_PCT_PER_SEC * rec_dt)
				state = DuelFatigueState.RECOVERING if pct > 0.0001 else DuelFatigueState.PAUSED
			else:
				state = DuelFatigueState.REST_DELAY
	return {
		"pct": pct,
		"progress": clampf(pct / float(clamped_max), 0.0, 1.0),
		"rest_hold_sec": hold,
		"is_resting": is_resting,
		"state": state,
	}

static func get_duel_runner_drag_mult(extra_pct: float = 0.0) -> float:
	var p: float = clampf(extra_pct / 100.0, 0.0, 0.30)
	if p <= 0.0:
		return 1.0
	return 1.0 / ((1.0 - p) * (1.0 - p))

static func calculate_duel_rate(dist: float) -> float:
	var t: float = clampf((dist - DUEL_RATE_MIN_DIST) / (DUEL_RATE_MAX_DIST - DUEL_RATE_MIN_DIST), 0.0, 1.0)
	return lerpf(DUEL_RATE_MIN, DUEL_RATE_MAX, pow(1.0 - t, DUEL_RATE_CURVE))

static func calculate_duel_bounty(chase_elapsed_after_cd: float, runner_earned_pts: float, allow_fast_bonus: bool = true) -> int:
	var fast_bonus: float = 0.0
	if allow_fast_bonus:
		var fast_t: float = clampf(1.0 - (maxf(0.0, chase_elapsed_after_cd) / DUEL_BOUNTY_FAST_WINDOW_SEC), 0.0, 1.0)
		fast_bonus = DUEL_BOUNTY_FAST_MAX * fast_t
	var steal_bonus: float = maxf(0.0, runner_earned_pts) * DUEL_BOUNTY_STEAL_RATIO
	return clampi(int(round(fast_bonus + steal_bonus)), 0, DUEL_BOUNTY_MAX)

static func calculate_duel_zone_penalty(depth: float) -> float:
	if depth <= 0.0:
		return 0.0
	var t: float = clampf(depth / DUEL_PENALTY_MAX_DEPTH, 0.0, 1.0)
	return lerpf(DUEL_PENALTY_MIN, DUEL_PENALTY_MAX, pow(t, DUEL_PENALTY_CURVE))


# ==============================================================================
# 8. Боты (ИИ)
# ==============================================================================
const BOT_DIFF: Array = [
	{
		"speed": 16.0, "accel": 24.0, "think": 0.25, "noise": 0.20, "lead": 0.0,
		"adapt": 0, "ray": 5.0, "door_sense": 0, "panic_time": 8.7
	},
	{
		"speed": 24.0, "accel": 42.0, "think": 0.12, "noise": 0.05, "lead": 0.35,
		"adapt": 1, "ray": 7.0, "door_sense": 1, "panic_time": 6.8
	},
	{
		"speed": 32.0, "accel": 65.0, "think": 0.06, "noise": 0.005, "lead": 0.60,
		"adapt": 2, "ray": 9.0, "door_sense": 2, "panic_time": 7.4
	},
]
const BOT_INTERCEPT_CD_SEC: float = 9.0           # Кулдаун командного перехвата бота (с)
const BOT_PERSONAL_SPACE: float = 4.0             # Дистанция отталкивания ботов друг от друга (м)
const BOT_PRESS_MAX_BOTS: int = 2                 # Максимум ботов в прессинге носителя
const BOT_MAX_SPEED_CEILING: float = 33.0         # Жёсткий потолок скорости бота (м/с)
const BOT_DUEL_PRO_MAX_SPEED: float = 28.5        # Потолок скорости Профи-бота в дуэли (м/с)
const BOT_DUEL_PRO_MAX_ACCEL: float = 42.0        # Потолок ускорения Профи-бота в дуэли (м/с²)
const BOT_DUEL_HP_REGEN_PER_SEC: float = 3.0      # Регенерация HP бота в дуэли (HP/с)
const BOT_DUEL_HIT_COOLDOWN_SEC: float = 0.5      # Кулдаун урона от удара бота о стену в дуэли (с)
const BOT_DUEL_HIT_SPEED_THRESHOLD: float = 16.0  # Мин. скорость удара для урона боту в дуэли (м/с)
const BOT_DUEL_HIT_DAMAGE_BASE_SPEED: float = 15.0 # Базовая скорость расчёта урона бота в дуэли (м/с)
const BOT_DUEL_HIT_DAMAGE_MULT: float = 4.0       # Множитель урона сверх базовой скорости в дуэли
const BOT_STUCK_SPEED_THRESHOLD: float = 1.5      # Порог скорости для детектора застревания бота (м/с)
const BOT_STUCK_DIST_THRESHOLD: float = 3.0       # Мин. дистанция до цели для застревания бота (м)
const BOT_STUCK_RECOVERY_SEC: float = 1.2         # Время до рывка антизастревания бота (с)
const BOT_STUCK_RECOVERY_SPEED_MULT: float = 0.6  # Доля скорости бота при рывке антизастревания


# ==============================================================================
# 9. Сеть и синхронизация
# ==============================================================================
const DEFAULT_NETWORK_PORT: int = 7777
const NETWORK_CONNECT_TIMEOUT_SEC: float = 8.0
const NET_BALL_SYNC_INTERVAL: float = 0.033          # Синхронизация мяча хостом (~30 Гц)
const NET_MATCH_SYNC_INTERVAL: float = 0.5           # Синхронизация таймера матча хостом (2 Гц)
const NET_DUEL_SLOWDOWN_SYNC_INTERVAL: float = 0.25  # Синхронизация замедления/награды в дуэли (4 Гц)
const NET_DUEL_SCORE_SYNC_INTERVAL: float = 0.15     # Синхронизация счёта дуэли хостом (с)


# ==============================================================================
# 10. Режим Заморозка и Свободный полёт
# ==============================================================================
const FREE_FLIGHT_RESPAWN_SEC: float = 2.0

const FREEZE_ROUNDS_DEFAULT: int = 6
const FREEZE_ROUNDS_MIN: int = 2
const FREEZE_ROUNDS_MAX: int = 12
const FREEZE_ROUND_TIME_DEFAULT: float = 120.0
const FREEZE_ROUND_TIME_MIN: float = 60.0
const FREEZE_ROUND_TIME_MAX: float = 240.0
const FREEZE_COUNTDOWN_SEC: float = 5.0
const FREEZE_RUNNER_HEADSTART_SEC: float = 3.0
const FREEZE_UNFREEZE_SEC_DEFAULT: float = 4.0
const FREEZE_UNFREEZE_SEC_MIN: float = 3.0
const FREEZE_UNFREEZE_SEC_MAX: float = 8.0
const FREEZE_UNFREEZE_RADIUS: float = 2.8
const FREEZE_FLYBY_RADIUS: float = 3.8
const FREEZE_ICE_SPHERE_RADIUS: float = 1.15
const FREEZE_UNFREEZE_GRACE_SEC: float = 0.5
const FREEZE_UNFREEZE_DECAY_MULT: float = 0.5
const FREEZE_MULTI_RESCUER_BONUS: float = 0.65
const FREEZE_POST_UNFREEZE_IMMUNITY_SEC: float = 1.0
const FREEZE_UNFREEZE_CHECKPOINTS: Array[float] = [0.333, 0.667]
const FREEZE_FLYBY_BOOST: float = 0.22
const FREEZE_FLYBY_MIN_SPEED: float = 8.0
const FREEZE_FLYBY_COOLDOWN_SEC: float = 2.5
const FREEZE_FLYBY_MAX_TICK_DT: float = 0.25
const FREEZE_CAMP_RADIUS: float = 7.5
const FREEZE_CAMP_DELAY_SEC: float = 3.5
const FREEZE_CAMP_CHASE_IGNORE_RADIUS: float = 13.0
const FREEZE_CAMP_WARMTH_MULT: float = 0.35
const FREEZE_RESPAWN_ENABLED_DEFAULT: bool = true
const FREEZE_RESPAWN_SEC_DEFAULT: float = 15.0
const FREEZE_RESPAWN_SEC_MIN: float = 5.0
const FREEZE_RESPAWN_SEC_MAX: float = 45.0
const FREEZE_RESPAWN_IMMUNITY_SEC: float = 2.5
const FREEZE_RUNNER_MAX_RESPAWNS_PER_ROUND: int = 1
const FREEZE_HP_REGEN_DELAY_SEC: float = 5.0
const FREEZE_HP_REGEN_RATE: float = 2.5
const FREEZE_ROUND_END_PAUSE_SEC: float = 4.0
const FREEZE_MINIMAP_SHOW_ENEMIES: bool = true
const FREEZE_MINIMAP_ENEMY_RANGE: float = 120.0

static func clamp_freeze_respawn_sec(sec: float) -> float:
	return clampf(sec, FREEZE_RESPAWN_SEC_MIN, FREEZE_RESPAWN_SEC_MAX)
