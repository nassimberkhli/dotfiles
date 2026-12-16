#!/usr/bin/env python3
"""Bassin de carpes koï vu de dessus, en pixels (demi-blocs ▀), fond gris/noir.

  aquarium.py                       -> anime dans le terminal courant (Ctrl+C pour quitter)
  aquarium.py --png OUT L C SEC     -> écrit UNE image PNG (test), après SEC secondes simulées
                                       (L lignes, C colonnes de terminal)
"""
import math, os, random, re, select, signal, sys, termios, time, tty

FPS = 15
SHADOW = (3, 4)

# ------------------------------------------------------------------ outils
def clamp(v, a, b):
    return a if v < a else b if v > b else v

def wrap(a):
    return (a + math.pi) % (2 * math.pi) - math.pi

def mix(a, b, t):
    return (int(a[0] + (b[0] - a[0]) * t), int(a[1] + (b[1] - a[1]) * t), int(a[2] + (b[2] - a[2]) * t))

def shade(c, f):
    return (min(255, int(c[0] * f)), min(255, int(c[1] * f)), min(255, int(c[2] * f)))

def cell(top, bot):
    return "\x1b[38;2;%d;%d;%d;48;2;%d;%d;%dm▀" % (top + bot)

# ------------------------------------------------------------------ robes de koï
WHITE = (238, 234, 226)
RED = (208, 60, 42)
ORANGE = (236, 122, 50)
GOLD = (224, 176, 74)
SLATE = (58, 60, 68)
BLUE = (118, 146, 172)

def patches(rng, color, n, big=(0.5, 0.9)):
    out = []
    for i in range(n):
        uc = (i + 0.5) / n * 0.9 + rng.uniform(-0.05, 0.05) + 0.05
        out.append((uc, rng.uniform(0.09, 0.2), rng.uniform(-0.5, 0.5), rng.uniform(*big), color))
    return out

def make_robe(rng):
    kind = rng.choices(["kohaku", "sanke", "showa", "ogon", "yamabuki", "benigoi", "shusui", "tancho"],
                       weights=[5, 4, 3, 3, 3, 2, 2, 2])[0]
    if kind == "kohaku":
        return WHITE, patches(rng, RED, rng.randint(2, 4)) + [(0.04, 0.1, 0, 0.7, RED)] * rng.randint(0, 1)
    if kind == "sanke":
        return WHITE, patches(rng, RED, rng.randint(2, 3)) + patches(rng, (36, 36, 42), 3, (0.2, 0.4))
    if kind == "showa":
        return SLATE, patches(rng, RED, 3) + patches(rng, WHITE, 2, (0.4, 0.7)) + [(0.05, 0.1, 0, 0.7, WHITE)]
    if kind == "ogon":
        return GOLD, patches(rng, (240, 206, 118), 2, (0.3, 0.6))
    if kind == "yamabuki":
        return ORANGE, patches(rng, WHITE, rng.randint(1, 2), (0.3, 0.6))
    if kind == "benigoi":
        return RED, patches(rng, (170, 40, 30), 2, (0.3, 0.6))
    if kind == "shusui":
        return BLUE, patches(rng, ORANGE, 3, (0.35, 0.6))
    return WHITE, [(0.06, 0.11, 0, 0.75, RED)]

PROFILE = [(0.0, 0.40), (0.08, 0.70), (0.30, 1.0), (0.60, 0.74), (0.85, 0.34), (1.0, 0.20)]

def width_at(u):
    for (a, wa), (b, wb) in zip(PROFILE, PROFILE[1:]):
        if u <= b:
            return wa + (wb - wa) * (u - a) / (b - a)
    return PROFILE[-1][1]

# ------------------------------------------------------------------ une carpe
class Koi:
    N = 9

    def __init__(self, rng, W, H, L, sc):
        self.rng = rng
        self.L = L
        self.sc = sc
        self.seg = L / self.N
        self.wmax = L * 0.17
        self.x = rng.uniform(W * 0.1, W * 0.9)
        self.y = rng.uniform(H * 0.1, H * 0.9)
        self.ang = rng.uniform(0, 2 * math.pi)
        self.v0 = rng.uniform(0.38, 0.62) * L
        self.phase = rng.random() * 6.28
        self.k = [rng.uniform(0.25, 0.5), rng.uniform(0.6, 1.2), rng.random() * 6.28, rng.random() * 6.28]
        self.pts = [(self.x - math.cos(self.ang) * self.seg * i,
                     self.y - math.sin(self.ang) * self.seg * i) for i in range(self.N + 1)]
        self.base, self.patches = make_robe(rng)
        self.dep = rng.uniform(0.8, 1.0) if L < 15 * sc else rng.uniform(0.92, 1.0)
        self.fin = mix(self.base, (255, 255, 255), 0.18)
        self.seed = rng.random() * 10
        self.flee_t = 0.0
        self.flee_dur = 1.0
        self.flee_ang = 0.0

    def color_at(self, u, side):
        c = self.base
        for uc, ur, sc, sr, col in self.patches:
            dx = (u - uc) / ur
            dy = (side - sc) / sr
            if dx * dx + dy * dy < 1 + 0.4 * math.sin(9 * u + 4 * side + self.seed):
                c = col
        f = 0.74 + 0.26 * (1 - side * side)
        if -0.18 < side < 0.18:
            f += 0.07
        return shade(c, f * self.dep)

    def update(self, dt, t, W, H, others):
        k = self.k
        turn = (math.sin(t * k[0] + k[2]) * 0.55 + math.sin(t * k[1] * 0.7 + k[3]) * 0.45) * 0.85
        self.ang += turn * dt
        m = self.L * 1.1 + 6
        pen = max(0.0, m - self.x, self.x - (W - m), m - self.y, self.y - (H - m)) / m
        if pen > 0:
            d = wrap(math.atan2(H / 2 - self.y, W / 2 - self.x) - self.ang)
            self.ang += clamp(d * 2.0, -1.4, 1.4) * min(1.0, pen * 2.0) * dt
        r2 = (self.L * 0.9) ** 2
        for o in others:
            if o is not self:
                dx, dy = self.x - o.x, self.y - o.y
                if dx * dx + dy * dy < r2:
                    self.ang += clamp(wrap(math.atan2(dy, dx) - self.ang), -0.8, 0.8) * dt
        v = self.v0 * (0.8 + 0.2 * math.sin(t * 0.4 + k[2]))
        if self.flee_t > 0:
            self.flee_t -= dt
            self.ang += clamp(wrap(self.flee_ang - self.ang) * 5, -5, 5) * dt
            v *= 1 + 3.0 * clamp(self.flee_t / self.flee_dur, 0, 1)
        self.x = clamp(self.x + math.cos(self.ang) * v * dt, 2, W - 3)
        self.y = clamp(self.y + math.sin(self.ang) * v * dt, 2, H - 3)
        self.phase += dt * (2.0 + v / self.L * 5.0)
        pts = self.pts
        pts[0] = (self.x, self.y)
        seg = self.seg
        for i in range(1, self.N + 1):
            px, py = pts[i]
            qx, qy = pts[i - 1]
            dx, dy = px - qx, py - qy
            d = math.hypot(dx, dy) or 1e-6
            pts[i] = (qx + dx / d * seg, qy + dy / d * seg)

    def paint(self, W, H):
        """-> (body{(x,y):color}, fins{(x,y):(alpha,color)})"""
        N, pts, L = self.N, self.pts, self.L
        amp = L * 0.065
        sp = []
        for i in range(N + 1):
            a = pts[max(i - 1, 0)]
            b = pts[min(i + 1, N)]
            tx, ty = a[0] - b[0], a[1] - b[1]
            d = math.hypot(tx, ty) or 1e-6
            tx, ty = tx / d, ty / d
            q = i / N
            off = math.sin(self.phase - q * 2.4) * amp * q ** 1.2
            sp.append((pts[i][0] - ty * off, pts[i][1] + tx * off, tx, ty))
        fins = {}

        def line(x, y, ang, ln, a0, a1, col):
            n = max(2, int(ln / 0.5))
            ca, sa = math.cos(ang), math.sin(ang)
            for j in range(n):
                f = j / n
                px, py = int(round(x + ca * ln * f)), int(round(y + sa * ln * f))
                if 0 <= px < W and 0 <= py < H:
                    al = a0 + (a1 - a0) * f
                    old = fins.get((px, py))
                    if old is None or old[0] < al:
                        fins[(px, py)] = (al, col)

        # nageoire caudale (fourchue, ondulante)
        ex, ey, _, _ = sp[N]
        px_, py_ = sp[N - 1][0], sp[N - 1][1]
        base_ang = math.atan2(ey - py_, ex - px_) + math.sin(self.phase - 2.7) * 0.5
        lt = L * 0.55
        K = 13
        for j in range(K):
            s = j / (K - 1) * 2 - 1
            ln = lt * (0.55 + 0.5 * abs(s))
            line(ex, ey, base_ang + s * 0.62 + math.sin(self.phase - 3.4) * 0.1 * s, ln, 0.7, 0.18, self.fin)
        # pectorales
        i = 2
        x, y, tx, ty = sp[i]
        w = width_at(i / N) * self.wmax
        back = math.atan2(-ty, -tx)
        flap = math.sin(self.phase * 0.5 + self.seed) * 0.18
        for sgn in (-1, 1):
            line(x - ty * sgn * w * 0.9, y + tx * sgn * w * 0.9, back + sgn * (0.75 + flap), L * 0.24,
                 0.7, 0.25, self.fin)
        # corps
        body = {}
        wm = self.wmax
        for i in range(N):
            x0, y0, tx0, ty0 = sp[i]
            x1, y1, tx1, ty1 = sp[i + 1]
            m = max(2, int(self.seg / 0.5))
            for j in range(m):
                f = j / m
                u = (i + f) / N
                x = x0 + (x1 - x0) * f
                y = y0 + (y1 - y0) * f
                tx = tx0 + (tx1 - tx0) * f
                ty = ty0 + (ty1 - ty0) * f
                d = math.hypot(tx, ty) or 1e-6
                nx, ny = -ty / d, tx / d
                w = width_at(u) * wm
                ns = int(w * 2 / 0.6) + 1
                for q in range(ns):
                    side = (-1 + 2 * q / (ns - 1)) if ns > 1 else 0.0
                    px = int(round(x + nx * side * w))
                    py = int(round(y + ny * side * w))
                    key = (px, py)
                    if key not in body and 0 <= px < W and 0 <= py < H:
                        body[key] = self.color_at(u, side)
        # yeux
        x, y, tx, ty = sp[0]
        w = width_at(0.1) * wm
        for sgn in (-1, 1):
            ex_ = int(round(x - tx * self.seg * 0.35 - ty * sgn * w * 0.8))
            ey_ = int(round(y - ty * self.seg * 0.35 + tx * sgn * w * 0.8))
            if 0 <= ex_ < W and 0 <= ey_ < H:
                body[(ex_, ey_)] = (16, 16, 18)
        return body, fins


# ------------------------------------------------------------------ bassin
class Pond:
    def __init__(self, W, H, seed=None):
        self.W, self.H = W, H            # pixels (H = 2 × lignes)
        self.rows = H // 2
        self.rng = r = random.Random(seed)
        self.t = 0.0
        sc = self.sc = max(1.0, H / 110)
        self.pads = []
        self.base = self.make_base(r, sc)
        self.cells = [[cell(self.base[2 * cy * W + x], self.base[(2 * cy + 1) * W + x]) for x in range(W)]
                      for cy in range(self.rows)]
        n = int(clamp(round(W * H / 1900), 7, 14))
        sizes = sorted((r.uniform(10, 21) for _ in range(n)), reverse=True)
        self.fish = [Koi(r, W, H, s * sc, sc) for s in sizes]
        self.ripples = []
        self.next_ripple = 1.0
        self.canvas = self.base[:]
        self.dirty = set()
        self.prev = {}

    # ----- fond statique : pierre sombre, galets, nénuphars
    def make_base(self, r, sc):
        W, H = self.W, self.H
        gw, gh = W // 7 + 2, H // 7 + 2
        grid = [[r.uniform(-1, 1) for _ in range(gw)] for _ in range(gh)]
        base = []
        cx, cy = W / 2, H / 2
        for y in range(H):
            gy = y / 7
            y0 = int(gy)
            fy = gy - y0
            for x in range(W):
                gx = x / 7
                x0 = int(gx)
                fx = gx - x0
                lo = grid[y0][x0] * (1 - fx) + grid[y0][x0 + 1] * fx
                hi = grid[y0 + 1][x0] * (1 - fx) + grid[y0 + 1][x0 + 1] * fx
                n = lo * (1 - fy) + hi * fy
                dx, dy = (x - cx) / cx, (y - cy) / cy
                vig = 1.0 - 0.55 * min(1.0, (dx * dx + dy * dy) * 0.62)
                lum = (21 + n * 2.6 + r.uniform(-1.4, 1.4) + 1.5 * (1 - y / H)) * vig
                base.append((int(lum), int(lum * 1.02), int(lum * 1.08)))

        def darken(x, y, f):
            if 0 <= x < W and 0 <= y < H:
                base[y * W + x] = shade(base[y * W + x], f)

        def ellipse(x0, y0, rx, ry, fn, rot=0.0):
            cr, sr = math.cos(rot), math.sin(rot)
            R = int(max(rx, ry)) + 2
            for yy in range(int(y0) - R, int(y0) + R + 1):
                for xx in range(int(x0) - R, int(x0) + R + 1):
                    dx, dy = xx - x0, yy - y0
                    u = (dx * cr + dy * sr) / rx
                    v = (-dx * sr + dy * cr) / ry
                    d2 = u * u + v * v
                    if d2 <= 1 and 0 <= xx < W and 0 <= yy < H:
                        fn(xx, yy, u, v, d2)

        sx, sy = SHADOW
        # galets
        stones = [(0.07, 0.86, 8, 5, 0.3), (0.12, 0.92, 5, 3.5, -0.2), (0.93, 0.14, 7, 4.5, 0.5),
                  (0.88, 0.22, 4, 3, 0.0), (0.54, 0.95, 6, 4, 0.1)]
        for fx, fy, rx, ry, rot in stones:
            x0, y0, rx, ry = fx * W, fy * H, rx * sc, ry * sc
            ellipse(x0 + sx, y0 + sy, rx, ry, lambda x, y, u, v, d2: darken(x, y, 0.5), rot)

            def paint(x, y, u, v, d2):
                g = 52 + int(14 * (-u * 0.6 - v * 0.6)) - int(18 * d2) + r.randint(-2, 2)
                base[y * W + x] = (g, g, g + 3)
            ellipse(x0, y0, rx, ry, paint, rot)
        # nénuphars (repeints par-dessus les poissons)
        pads = [(0.17, 0.2, 11, 0.9, True), (0.24, 0.32, 7, 2.2, False), (0.82, 0.78, 12, 4.0, False),
                (0.9, 0.66, 6, 5.3, False)]
        for fx, fy, rad, notch, flower in pads:
            x0, y0, rad = fx * W, fy * H, rad * sc
            ellipse(x0 + sx, y0 + sy, rad, rad, lambda x, y, u, v, d2: darken(x, y, 0.5))

            def paint(x, y, u, v, d2, notch=notch):
                a = math.atan2(v, u)
                if abs(wrap(a - notch)) < 0.22 and d2 > 0.04:
                    return
                g = (30 + int(8 * (-u - v) * 0.5) - int(8 * d2), 52 + int(10 * (-u - v) * 0.5) - int(10 * d2), 44)
                if abs(math.sin((a - notch) * 7)) < 0.07 and d2 > 0.1:
                    g = (g[0] + 7, g[1] + 12, g[2] + 6)
                base[y * W + x] = g
                self.pads.append((y * W + x, g))
            ellipse(x0, y0, rad, rad, paint)
            if flower:
                def petal(x, y, u, v, d2):
                    c = (226, 190, 196) if d2 > 0.3 else (232, 204, 130)
                    base[y * W + x] = c
                    self.pads.append((y * W + x, c))
                ellipse(x0 + rad * 0.15, y0 - rad * 0.1, 2.6 * sc, 2.6 * sc, petal)
        return base

    # ----- simulation
    def step(self, dt):
        self.t += dt
        for f in self.fish:
            f.update(dt, self.t, self.W, self.H, self.fish)
        self.next_ripple -= dt
        if self.next_ripple <= 0:
            self.next_ripple = self.rng.uniform(3, 8)
            f = self.rng.choice(self.fish)
            self.ripples.append([f.x, f.y, 0.0, self.rng.uniform(3.5, 5.5), self.rng.uniform(5, 8) * self.sc, 1.0])
        for rp in self.ripples:
            rp[2] += dt
        self.ripples = [rp for rp in self.ripples if rp[2] < rp[3]]

    def click(self, x, y):
        """Flaque : trois ondes décalées, et les carpes proches s'enfuient."""
        sc, r = self.sc, self.rng
        for k in range(3):
            self.ripples.append([x, y, -0.22 * k, 3.2 + k * 0.4, (13 - k * 2) * sc, 2.4 - k * 0.5])
        radius = 55 * sc
        for f in self.fish:
            dx, dy = f.x - x, f.y - y
            d = math.hypot(dx, dy)
            if d < radius:
                f.flee_ang = math.atan2(dy, dx) + r.uniform(-0.35, 0.35)
                f.flee_dur = f.flee_t = 0.9 + 1.4 * (1 - d / radius)

    # ----- rendu -> self.canvas / self.dirty
    def render(self):
        W, H = self.W, self.H
        base = self.base
        cv = self.canvas = base[:]
        dirty = self.dirty = set()

        # ondes
        for cx, cy, age, life, sp, gain in self.ripples:
            if age < 0:
                continue
            fade = 1 - age / life
            for rr, amp in ((age * sp, 11 * gain), (age * sp * 0.72 - 2, 6 * gain)):
                if rr <= 1:
                    continue
                seen = set()
                for j in range(int(rr * 7) + 8):
                    a = j / (rr * 7 + 8) * 2 * math.pi
                    x, y = int(round(cx + math.cos(a) * rr)), int(round(cy + math.sin(a) * rr))
                    if 0 <= x < W and 0 <= y < H and (x, y) not in seen:
                        seen.add((x, y))
                        i = y * W + x
                        v = int(amp * fade * fade) + 1
                        c = cv[i]
                        cv[i] = (min(255, c[0] + v), min(255, c[1] + v), min(255, c[2] + v + 1))
                        dirty.add((y >> 1) * W + x)
        parts = [f.paint(W, H) for f in self.fish]
        # ombres
        sx, sy = SHADOW
        sx, sy = int(round(sx * self.sc)), int(round(sy * self.sc))
        for body, fins in parts:
            for (x, y) in body:
                self._shadow(x + sx, y + sy, 0.45)
            for (x, y), (al, _) in fins.items():
                if al > 0.45:
                    self._shadow(x + sx, y + sy, 0.62)
        # poissons : petits d'abord, gros dessus
        for f, (body, fins) in reversed(list(zip(self.fish, parts))):
            for (x, y), (al, col) in fins.items():
                i = y * W + x
                cv[i] = mix(cv[i], shade(col, f.dep), al)
                dirty.add((y >> 1) * W + x)
            for (x, y), col in body.items():
                cv[y * W + x] = col
                dirty.add((y >> 1) * W + x)
        # nénuphars au-dessus
        for i, g in self.pads:
            if cv[i] is not base[i]:
                cv[i] = g
        return cv

    def _shadow(self, x, y, f):
        if 0 <= x < self.W and 0 <= y < self.H:
            i = y * self.W + x
            if self.canvas[i] is self.base[i]:
                self.canvas[i] = shade(self.base[i], f)
                self.dirty.add((y >> 1) * self.W + x)

    # ----- sortie terminal (différentielle)
    def full(self):
        self.prev = {}
        return "".join("\x1b[%d;1H%s" % (cy + 1, "".join(row)) for cy, row in enumerate(self.cells)) + "\x1b[0m"

    def diff(self):
        W, cv, cells = self.W, self.canvas, self.cells
        cur = {}
        for c in self.dirty:
            cy, x = divmod(c, W)
            if cy < self.rows:
                cur[c] = cell(cv[2 * cy * W + x], cv[(2 * cy + 1) * W + x])
        prev = self.prev
        changes = []
        for c in cur.keys() | prev.keys():
            cy, x = divmod(c, W)
            new = cur.get(c) or cells[cy][x]
            old = prev.get(c) or cells[cy][x]
            if new != old:
                changes.append((c, new))
        self.prev = cur
        changes.sort()
        out, last = [], -2
        for c, s in changes:
            if c != last + 1 or c % W == 0:
                out.append("\x1b[%d;%dH" % (c // W + 1, c % W + 1))
            out.append(s)
            last = c
        out.append("\x1b[0m")
        return "".join(out)


def save_png(pond, path, zoom=5):
    from PIL import Image
    im = Image.new("RGB", (pond.W, pond.H))
    im.putdata(pond.canvas)
    im.resize((pond.W * zoom, pond.H * zoom), Image.NEAREST).save(path)


def main():
    if len(sys.argv) >= 6 and sys.argv[1] == "--png":
        rows, cols, secs = int(sys.argv[3]), int(sys.argv[4]), float(sys.argv[5])
        p = Pond(cols, rows * 2, seed=11)
        for _ in range(int(secs * FPS)):
            p.step(1.0 / FPS)
        p.render()
        save_png(p, sys.argv[2])
        return

    state = {"run": True, "resize": True}
    signal.signal(signal.SIGTERM, lambda *_: state.update(run=False))
    signal.signal(signal.SIGINT, lambda *_: state.update(run=False))
    signal.signal(signal.SIGWINCH, lambda *_: state.update(resize=True))
    w = sys.stdout.buffer
    fd = sys.stdin.fileno() if sys.stdin.isatty() else None
    old = None
    if fd is not None:
        old = termios.tcgetattr(fd)
        tty.setcbreak(fd)
    mouse = re.compile(rb"\x1b\[<(\d+);(\d+);(\d+)([Mm])")
    w.write(b"\x1b[?25l\x1b[?7l\x1b[?1000h\x1b[?1006h\x1b[2J")
    pond = None
    last = time.monotonic()
    try:
        while state["run"]:
            if state["resize"]:
                state["resize"] = False
                try:
                    sz = os.get_terminal_size()
                    pond = Pond(max(40, sz.columns), max(14, sz.lines) * 2)
                    w.write(b"\x1b[2J")
                    w.write(pond.full().encode())
                except OSError:
                    pass
            if pond is None:
                time.sleep(0.2)
                continue
            if fd is not None and select.select([fd], [], [], 0)[0]:
                for b, cx, cy, kind in mouse.findall(os.read(fd, 4096)):
                    if kind == b"M" and int(b) == 0:
                        pond.click(int(cx) - 1, (int(cy) - 1) * 2 + 1)
            now = time.monotonic()
            dt = min(0.25, now - last)
            last = now
            pond.step(dt)
            pond.render()
            w.write(pond.diff().encode())
            w.flush()
            spent = time.monotonic() - now
            time.sleep(max(0.0, 1.0 / FPS - spent))
    finally:
        w.write(b"\x1b[?1006l\x1b[?1000l\x1b[0m\x1b[?7h\x1b[?25h\x1b[2J\x1b[H")
        if old is not None:
            termios.tcsetattr(fd, termios.TCSANOW, old)
        w.flush()


if __name__ == "__main__":
    main()
