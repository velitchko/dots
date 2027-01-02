# SPDX-License-Identifier: GPL-3.0-or-later
# Frozen window/region picker for screenshot.sh. Exit 2 means cancelled.
import io
import json
import subprocess
import sys
from pathlib import Path

import cairo
import gi

gi.require_version('Gdk', '3.0')
gi.require_version('Gtk', '3.0')
gi.require_version('GtkLayerShell', '0.1')
from gi.repository import Gdk, Gtk, GtkLayerShell as Layer


def hypr(query):
    return json.loads(subprocess.check_output(['hyprctl', '-j', query]))


def windows(bounds):
    # Hyprland's visible flag alone includes clients on inactive workspaces.
    active = {m[key]['name'] for m in hypr('monitors')
              for key in ('activeWorkspace', 'specialWorkspace')} - {''}
    left, top, right, bottom = bounds
    result = []
    clients = hypr('clients')
    covered = {c['workspace']['name'] for c in clients if c['fullscreen'] and not c['hidden']}
    for c in sorted(clients, key=lambda c: (not c['floating'], c['focusHistoryID'])):
        if not c['mapped'] or c['hidden'] or not c.get('visible', True):
            continue
        if not c['pinned'] and c['workspace']['name'] not in active:
            continue
        if c['workspace']['name'] in covered and not (c['fullscreen'] or c['floating']):
            continue
        x, y = c['at']
        w, h = c['size']
        box = max(left, x), max(top, y), min(right, x+w), min(bottom, y+h)
        if box[2] > box[0] and box[3] > box[1] and box not in result:
            result.append(box)
    return result


def neighbor(boxes, current, dx, dy):
    if not current:
        return next(iter(boxes), None)
    x, y, r, b = current
    candidates = []
    for box in boxes:
        a, t, u, v = box
        horizontal, vertical = a+u-x-r, t+v-y-b
        forward = horizontal*dx + vertical*dy
        if forward > 0:
            sideways = abs(horizontal*dy - vertical*dx)
            candidates.append((forward + 2*sideways, box))
    return min(candidates, default=(0, current))[1]


class Picker:
    def __init__(self):
        display = Gdk.Display.get_default()
        monitors = [display.get_monitor(i) for i in range(display.get_n_monitors())]
        rects = [m.get_geometry() for m in monitors]
        self.x = min(r.x for r in rects)
        self.y = min(r.y for r in rects)
        right = max(r.x + r.width for r in rects)
        bottom = max(r.y + r.height for r in rects)
        w, h = right-self.x, bottom-self.y
        self.boxes = windows((self.x, self.y, right, bottom))
        self.selected = next(iter(self.boxes), None)
        self.start = self.drag = self.result = None
        # One frame, in memory only. Map logical coordinates to actual pixels
        # rather than GTK's rounded integer scale (e.g. on a 150% display).
        data = subprocess.check_output(['grim', '-l', '0', '-g', f'{self.x},{self.y} {w}x{h}', '-'])
        self.frame = cairo.ImageSurface.create_from_png(io.BytesIO(data))
        self.sx, self.sy = self.frame.get_width()/w, self.frame.get_height()/h
        self.accent = Gdk.RGBA(.4, .9, 1, 1)
        try:
            theme = Path.home() / '.local/state/kessel/theme/colors.json'
            self.accent.parse(json.loads(theme.read_text())['accent'])
        except (OSError, ValueError, KeyError):
            pass
        self.views = []
        for monitor, rect in zip(monitors, rects):
            view = Gtk.Window()
            Layer.init_for_window(view)
            Layer.set_namespace(view, 'screenshot-picker')
            Layer.set_monitor(view, monitor)
            Layer.set_layer(view, Layer.Layer.OVERLAY)
            Layer.set_exclusive_zone(view, -1)
            Layer.set_keyboard_mode(view, Layer.KeyboardMode.EXCLUSIVE)
            for edge in (Layer.Edge.TOP, Layer.Edge.BOTTOM, Layer.Edge.LEFT, Layer.Edge.RIGHT):
                Layer.set_anchor(view, edge, True)
            view.add_events(Gdk.EventMask.POINTER_MOTION_MASK | Gdk.EventMask.BUTTON_PRESS_MASK |
                            Gdk.EventMask.BUTTON_RELEASE_MASK)
            view.connect('draw', self.draw, rect)
            view.connect('key-press-event', self.key)
            view.connect('motion-notify-event', self.pointer, rect)
            view.connect('button-press-event', self.pointer, rect)
            view.connect('button-release-event', self.pointer, rect)
            view.connect('destroy', lambda *_: Gtk.main_quit())
            self.views.append(view)
            view.show_all()
            view.get_window().set_cursor(Gdk.Cursor.new_from_name(display, 'crosshair'))

    def refresh(self):
        for view in self.views:
            view.queue_draw()

    def key(self, view, event):
        key = Gdk.keyval_name(event.keyval)
        directions = {'Left': (-1, 0), 'Right': (1, 0), 'Up': (0, -1), 'Down': (0, 1)}
        if key == 'Escape':
            Gtk.main_quit()
        elif key in directions and not self.start:
            self.selected = neighbor(self.boxes, self.selected, *directions[key])
            self.refresh()
        elif key in ('Return', 'KP_Enter') and self.selected and not self.start:
            self.result = self.selected
            Gtk.main_quit()
        return True

    def pointer(self, view, event, rect):
        x, y = round(rect.x + event.x), round(rect.y + event.y)
        if event.type == Gdk.EventType.BUTTON_PRESS:
            if event.button == 3:
                Gtk.main_quit()
            elif event.button == 1:
                self.start = x, y
            return True
        previous = self.drag or self.selected
        if self.start:
            a, b = self.start
            if max(abs(x-a), abs(y-b)) >= 3:
                self.drag = min(a, x), min(b, y), max(a, x), max(b, y)
            else:
                self.drag = None
        if not self.drag:
            self.selected = next((box for box in self.boxes if box[0] <= x < box[2]
                                  and box[1] <= y < box[3]), None)
        if event.type == Gdk.EventType.BUTTON_RELEASE and event.button == 1 and self.start:
            self.result = self.drag or self.selected
            self.start = None
            if self.result:
                Gtk.main_quit()
        if previous != (self.drag or self.selected):
            self.refresh()
        return True

    def draw(self, view, cr, rect):
        cr.translate(-rect.x, -rect.y)
        cr.save()
        cr.scale(1/self.sx, 1/self.sy)
        cr.set_source_surface(self.frame, self.x*self.sx, self.y*self.sy)
        cr.paint()
        cr.restore()
        box = self.drag or self.selected
        cr.rectangle(rect.x, rect.y, rect.width, rect.height)
        if box:
            x, y, r, b = box
            cr.rectangle(x, y, r-x, b-y)
        cr.set_fill_rule(cairo.FILL_RULE_EVEN_ODD)
        cr.set_source_rgba(0, 0, 0, .48)
        cr.fill()
        if not self.drag:
            cr.set_source_rgba(1, 1, 1, .6)
            cr.set_line_width(1)
            for a, t, u, v in self.boxes:
                cr.rectangle(a+.5, t+.5, u-a-1, v-t-1)
                cr.stroke()
        if box:
            cr.rectangle(x, y, r-x, b-y)
            cr.set_line_width(4)
            cr.set_source_rgba(0, 0, 0, .7)
            cr.stroke_preserve()
            cr.set_line_width(2)
            Gdk.cairo_set_source_rgba(cr, self.accent)
            cr.stroke()
        hint = (f'{r-x} × {b-y}' if self.drag else
                'Arrows + Enter or click: window     Drag: region     Esc: cancel')
        cr.set_font_size(15)
        width = cr.text_extents(hint).width
        left, top = rect.x + (rect.width-width)/2, rect.y + 32
        cr.rectangle(left-14, top-20, width+28, 30)
        cr.set_source_rgba(0, 0, 0, .85)
        cr.fill()
        cr.set_source_rgb(1, 1, 1)
        cr.move_to(left, top)
        cr.show_text(hint)
        return True

    def save(self, path):
        x, y, r, b = self.result
        left = max(0, round((x-self.x)*self.sx))
        top = max(0, round((y-self.y)*self.sy))
        right = min(self.frame.get_width(), round((r-self.x)*self.sx))
        bottom = min(self.frame.get_height(), round((b-self.y)*self.sy))
        if right <= left or bottom <= top:
            sys.exit(2)
        crop = cairo.ImageSurface(cairo.FORMAT_RGB24, right-left, bottom-top)
        cr = cairo.Context(crop)
        cr.set_source_surface(self.frame, -left, -top)
        cr.paint()
        crop.write_to_png(path)


if __name__ == '__main__':
    picker = Picker()
    Gtk.main()
    if not picker.result:
        sys.exit(2)
    picker.save(sys.argv[1])
