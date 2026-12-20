class_name UI
extends Object
## Токены стиля интерфейса «Acid Volt» (единственный источник значений из docs/STYLE.md).

# --- Палитра (раздел 2) ---
const BG_MAIN := Color("#09090A")
const BG_PANEL := Color("#151517")
const BG_PANEL_ALT := Color("#1D1D20")
const BORDER_DEFAULT := Color("#44464C")
const BORDER_HOVER := Color("#C9CBD2")
const ACCENT_PRIMARY := Color("#C8FF1A")
const ACCENT_SECONDARY := Color("#D5D7DC")
const TEXT_PRIMARY := Color("#F7F7F2")
const TEXT_SECONDARY := Color("#9C9EA6")
const TEXT_ON_ACCENT := Color("#0A0A0A")
const TEXT_DISABLED := Color("#55575E")
const STATE_DANGER := Color("#FF3B30")
const STATE_SUCCESS := Color("#C8FF1A")
const STATE_WARNING := Color("#FFB830")
const STATE_FREEZE := Color("#42D9FF")
const AXIS_ROLL := Color("#FF5A5F")
const AXIS_PITCH := Color("#42D9FF")
const AXIS_YAW := Color("#C8FF1A")
const AXIS_THROTTLE := Color("#FFB830")
const OVERLAY_DIM := Color(0.0, 0.0, 0.0, 0.65)
const GHOST_DECOR := Color(1.0, 1.0, 1.0, 0.06)
const SHADOW_COLOR := Color(0.0, 0.0, 0.0, 0.45)
const HUD_PLATE_BG := Color(0.082, 0.082, 0.090, 0.55)
const HUD_PLATE_BG_SOLID := Color(0.082, 0.082, 0.090, 1.0)

# Производные цвета состояний (раздел 6.1)
const ACCENT_PRIMARY_HOVER := Color("#D2FF40") # +8% яркости
const ACCENT_PRIMARY_PRESSED := Color("#B4E617") # -10% яркости
const ACCENT_PRIMARY_EDGE := Color("#96BF14") # кромка темнее на 25%
const STATE_DANGER_HOVER := Color("#FF5349") # +8% яркости
const STATE_DANGER_PRESSED := Color("#E6352B") # -10% яркости
const STATE_DANGER_EDGE := Color("#BF2C24") # кромка темнее на 25%

# --- Типографика (раздел 3) ---
const FONT_TITLE := 56
const FONT_SECTION := 32
const FONT_MENU_BTN := 40
const FONT_BTN := 24
const FONT_BODY := 20
const FONT_CAPTION := 16
const FONT_VALUE := 24
const FONT_HUD_NUMBER := 48
const FONT_HUD_CAPTION := 20

# --- Сетка, отступы, размеры (раздел 4) ---
const SPACE_4 := 4
const SPACE_8 := 8
const SPACE_16 := 16
const SPACE_24 := 24
const SPACE_32 := 32
const SPACE_48 := 48
const SPACE_64 := 64

const BTN_PAD_X := 24
const BTN_PAD_Y := 12
const BTN_GAP := 16
const GROUP_GAP := 32
const PANEL_PAD := 24
const SAFE_MARGIN := 48
const HUD_SAFE_MARGIN := 32

const MIN_CLICK_H := 44
const BTN_H := 56
const BTN_MIN_W := 160
const MENU_BTN_H := 72
const MENU_BTN_W := 360
const ICON_BTN_SIZE := 56
const ICON_CLOSE_SIZE := 40
const ICON_GLYPH_SIZE := 28

const TOGGLE_W := 112
const TOGGLE_H := 40
const CHECKBOX_SIZE := 28
const INPUT_H := 48
const TAB_H := 48
const ROW_H := 48
const SLIDER_TRACK_H := 14
const SLIDER_HANDLE_W := 24
const SLIDER_HANDLE_H := 32
const SCROLLBAR_W := 10
const MODAL_SMALL_W := 560
const MODAL_LARGE_W := 840

# --- Формы и эффекты (раздел 5) ---
const CUT_XS := 3.0
const CUT_TRACK := 4.0
const CUT_TOOLTIP := 6.0
const CUT_SM := 8.0
const CUT_BTN := 10.0
const CUT_MENU_BTN := 14.0
const CUT_PANEL := 16.0

const BORDER_W := 2.0
const BORDER_PANEL_W := 3.0
const EDGE_BOTTOM_H := 4.0
const SHADOW_OFFSET := Vector2(0.0, 4.0)

# --- Анимации (раздел 8, в секундах) ---
const ANIM_FAST := 0.08
const ANIM_PRESS := 0.06
const ANIM_OPEN := 0.14
const ANIM_CLOSE := 0.10
const ANIM_SCREEN := 0.18
const PRESS_SCALE := 0.97
const HOVER_SCALE := 1.02
const TOOLTIP_DELAY := 0.40
