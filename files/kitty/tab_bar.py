"""Barre d'onglets sobre : titres seuls, l'actif en clair, les autres en ardoise."""
from kitty.tab_bar import DrawData, ExtraData, Screen, TabBarData, as_rgb, draw_title

FG = 0xeeeae2
ORANGE = 0xec7a32
SLATE = 0x5c5f69
RED = 0xd03c2a


def draw_tab(draw_data: DrawData, screen: Screen, tab: TabBarData, before: int,
             max_title_length: int, index: int, is_last: bool, extra_data: ExtraData) -> int:
    screen.cursor.bg = 0
    screen.cursor.bold = tab.is_active
    screen.cursor.fg = as_rgb(RED if tab.needs_attention else (FG if tab.is_active else SLATE))
    screen.draw('  ')
    draw_title(draw_data, screen, tab, index, max(0, max_title_length - 4))
    screen.cursor.bold = False
    screen.draw('  ')
    return screen.cursor.x
